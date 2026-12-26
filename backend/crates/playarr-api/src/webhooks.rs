//! The *arr webhook receiver: `POST /webhooks/{instance_id}` -- looks up
//! `instance_id` against [`crate::source_registry::SourceInstanceRegistry`]
//! to learn which `SourceKind` (and therefore which payload shape) it is,
//! then hands the raw body to [`playarr_arr_sync::WebhookReceiver`],
//! which defensively extracts a [`playarr_arr_sync::RefetchRequest`] and
//! enqueues it for the reconciliation poller -- see that crate's docs for
//! why the webhook body itself is never trusted as authoritative.

use std::sync::Arc;
use std::time::{Duration, Instant};

use axum::extract::{Path, State};
use axum::http::{HeaderMap, StatusCode};
use axum::Json;
use dashmap::DashMap;
use serde_json::Value;
use uuid::Uuid;

use crate::error::ApiError;
use crate::AppState;

/// Header accepted as an alternative to `Authorization: Bearer <secret>` for
/// *arr webhook authentication.
pub const WEBHOOK_SECRET_HEADER: &str = "x-playarr-webhook-secret";

/// Minimum interval between webhook-triggered calendar refreshes per source
/// instance, preventing repeated webhook deliveries from flooding the source.
const WEBHOOK_REFRESH_MIN_INTERVAL: Duration = Duration::from_secs(10);

/// Per-instance rate limiter for webhook-triggered calendar refreshes. A
/// webhook inside the interval is not dropped: one trailing refresh covers
/// every webhook that arrives before the interval ends.
pub struct WebhookRefreshLimiter {
    instances: DashMap<Uuid, RefreshSlot>,
    min_interval: Duration,
}

struct RefreshSlot {
    last_refresh: Instant,
    trailing_pending: bool,
}

/// What to do about the calendar refresh for one webhook.
#[derive(Debug, PartialEq, Eq)]
enum RefreshAdmission {
    Now,
    /// Refresh after this wait, then call `WebhookRefreshLimiter::trailing_done`.
    After(Duration),
    /// A trailing refresh that is already scheduled covers this webhook.
    Covered,
}

impl Default for WebhookRefreshLimiter {
    fn default() -> Self {
        Self::with_min_interval(WEBHOOK_REFRESH_MIN_INTERVAL)
    }
}

impl WebhookRefreshLimiter {
    pub fn new() -> Self {
        Self::default()
    }

    fn with_min_interval(min_interval: Duration) -> Self {
        Self {
            instances: DashMap::new(),
            min_interval,
        }
    }

    fn admit(&self, instance_id: Uuid) -> RefreshAdmission {
        let now = Instant::now();
        // The entry guard makes the check and the update one atomic step.
        match self.instances.entry(instance_id) {
            dashmap::mapref::entry::Entry::Vacant(vacant) => {
                vacant.insert(RefreshSlot {
                    last_refresh: now,
                    trailing_pending: false,
                });
                RefreshAdmission::Now
            }
            dashmap::mapref::entry::Entry::Occupied(mut occupied) => {
                let slot = occupied.get_mut();
                if slot.trailing_pending {
                    return RefreshAdmission::Covered;
                }
                let elapsed = now.saturating_duration_since(slot.last_refresh);
                if elapsed >= self.min_interval {
                    slot.last_refresh = now;
                    RefreshAdmission::Now
                } else {
                    slot.trailing_pending = true;
                    RefreshAdmission::After(self.min_interval - elapsed)
                }
            }
        }
    }

    /// Marks the trailing refresh as started. Call it before the refresh, so
    /// that a webhook that arrives during the refresh schedules another one.
    fn trailing_done(&self, instance_id: Uuid) {
        if let Some(mut slot) = self.instances.get_mut(&instance_id) {
            slot.last_refresh = Instant::now();
            slot.trailing_pending = false;
        }
    }

    /// Calls `refresh` now, or once at the end of the current interval.
    fn request(self: &Arc<Self>, instance_id: Uuid, refresh: impl FnOnce() + Send + 'static) {
        match self.admit(instance_id) {
            RefreshAdmission::Now => refresh(),
            RefreshAdmission::Covered => {}
            RefreshAdmission::After(wait) => {
                let limiter = self.clone();
                tokio::spawn(async move {
                    tokio::time::sleep(wait).await;
                    limiter.trailing_done(instance_id);
                    refresh();
                });
            }
        }
    }
}

fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (&x, &y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

fn extract_webhook_secret(headers: &HeaderMap) -> Option<&str> {
    if let Some(auth) = headers
        .get(axum::http::header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
    {
        if let Some(token) = auth
            .strip_prefix("Bearer ")
            .or_else(|| auth.strip_prefix("bearer "))
        {
            let trimmed = token.trim();
            if !trimmed.is_empty() {
                return Some(trimmed);
            }
        }
    }
    headers
        .get(WEBHOOK_SECRET_HEADER)
        .and_then(|v| v.to_str().ok())
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

#[utoipa::path(
    post,
    path = "/webhooks/{instance_id}",
    tag = "webhooks",
    params(("instance_id" = Uuid, Path, description = "Configured SourceInstance id")),
    request_body(
        content = Value,
        example = json!({
            "eventType": "SeriesAdd",
            "series": {
                "id": 42,
                "title": "Test Series D",
                "tvdbId": 275908
            }
        })
    ),
    responses(
        (status = 202, description = "Signal parsed and enqueued for the reconciliation poller"),
        (status = 400, description = "Payload has no recognizable eventType"),
        (status = 401, description = "Missing or invalid webhook secret"),
        (status = 404, description = "Unknown source_instance_id"),
        (status = 503, description = "Webhook secret is not configured on the server")
    )
)]
pub async fn arr_webhook_handler(
    State(state): State<AppState>,
    Path(instance_id): Path<Uuid>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> Result<StatusCode, ApiError> {
    let expected = state
        .webhook_secret
        .as_ref()
        .map(|s| s.expose_secret().as_str())
        .filter(|s| !s.is_empty())
        .ok_or_else(|| {
            ApiError::new(
                StatusCode::SERVICE_UNAVAILABLE,
                "webhook_secret_not_configured",
                "library manager webhook secret is not configured",
            )
        })?;
    let given = extract_webhook_secret(&headers).unwrap_or_default();
    if !constant_time_eq(given.as_bytes(), expected.as_bytes()) {
        return Err(ApiError::new(
            StatusCode::UNAUTHORIZED,
            "unauthorized",
            "invalid webhook secret",
        ));
    }

    let instance = state
        .source_instances
        .get(instance_id)
        .ok_or_else(|| ApiError::not_found(format!("unknown source instance {instance_id}")))?;

    // Real grab/import events feed the availability-lag statistic. A
    // storage failure must never reject the webhook: the poller still reconciles.
    for event in playarr_arr_sync::availability::extract_availability_events(
        instance_id,
        instance.kind,
        &body,
        chrono::Utc::now(),
    ) {
        if let Err(err) = state.availability_event_repo.record(&event).await {
            tracing::warn!(%instance_id, error = %err, "failed to record availability event");
        }
    }

    state
        .webhook
        .handle(instance_id, instance.kind, body)
        .await
        .map_err(|err| ApiError::bad_request(err.to_string()))?;

    // Something changed at the source: refresh its calendar data soon
    // (rate-limited per instance to avoid flooding the source).
    let calendar_cache = state.calendar_cache.clone();
    state.webhook_refresh_limiter.request(instance_id, move || {
        calendar_cache.request_refresh(Some(instance_id));
    });

    Ok(StatusCode::ACCEPTED)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_support::test_state;
    use axum::body::Body;
    use axum::http::Request;
    use playarr_model::{Sensitive, SourceKind};
    use tower::ServiceExt;

    fn source_instance(id: Uuid, kind: SourceKind) -> playarr_model::SourceInstance {
        playarr_model::SourceInstance {
            id,
            kind,
            name: "test".to_string(),
            base_url: "http://localhost".to_string(),
            api_key_encrypted: Sensitive::new("key".to_string()),
            priority: 0,
            default_root_folder_id: None,
            folder_mappings: Default::default(),
            default_quality_profile_id: None,
            best_effort: false,
            group_library_id: None,
        }
    }

    #[tokio::test]
    async fn webhooks_inside_the_interval_get_one_trailing_refresh() {
        use std::sync::atomic::{AtomicUsize, Ordering};

        let interval = Duration::from_millis(300);
        let limiter = Arc::new(WebhookRefreshLimiter::with_min_interval(interval));
        let refreshes = Arc::new(AtomicUsize::new(0));
        let instance_id = Uuid::new_v4();
        let webhook = |id: Uuid| {
            let refreshes = refreshes.clone();
            limiter.request(id, move || {
                refreshes.fetch_add(1, Ordering::SeqCst);
            });
        };

        webhook(instance_id);
        assert_eq!(refreshes.load(Ordering::SeqCst), 1);
        webhook(instance_id);
        webhook(instance_id);
        assert_eq!(refreshes.load(Ordering::SeqCst), 1);
        // Another instance has its own interval.
        webhook(Uuid::new_v4());
        assert_eq!(refreshes.load(Ordering::SeqCst), 2);

        tokio::time::sleep(interval * 2).await;
        assert_eq!(
            refreshes.load(Ordering::SeqCst),
            3,
            "the later webhooks must cause exactly one more refresh"
        );

        // The mark is cleared: a later webhook refreshes again.
        tokio::time::sleep(interval).await;
        webhook(instance_id);
        assert_eq!(refreshes.load(Ordering::SeqCst), 4);
    }

    #[tokio::test]
    async fn unknown_instance_is_404() {
        let (router, _state) = test_state().await;
        let response = router
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/webhooks/{}", Uuid::new_v4()))
                    .header("content-type", "application/json")
                    .header(
                        "authorization",
                        format!("Bearer {}", crate::test_support::TEST_WEBHOOK_SECRET),
                    )
                    .body(Body::from(r#"{"eventType":"Download"}"#))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::NOT_FOUND);
    }

    #[tokio::test]
    async fn known_instance_with_valid_payload_is_accepted() {
        let (router, state) = test_state().await;
        let instance_id = Uuid::new_v4();
        state
            .source_instances
            .upsert(source_instance(instance_id, SourceKind::Sonarr));

        let response = router
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/webhooks/{instance_id}"))
                    .header("content-type", "application/json")
                    .header(
                        "authorization",
                        format!("Bearer {}", crate::test_support::TEST_WEBHOOK_SECRET),
                    )
                    .body(Body::from(r#"{"eventType":"SeriesAdd","series":{"id":1}}"#))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::ACCEPTED);
    }

    #[tokio::test]
    async fn missing_event_type_is_bad_request() {
        let (router, state) = test_state().await;
        let instance_id = Uuid::new_v4();
        state
            .source_instances
            .upsert(source_instance(instance_id, SourceKind::Radarr));

        let response = router
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/webhooks/{instance_id}"))
                    .header("content-type", "application/json")
                    .header(
                        "authorization",
                        format!("Bearer {}", crate::test_support::TEST_WEBHOOK_SECRET),
                    )
                    .body(Body::from(r#"{"movie":{"id":1}}"#))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::BAD_REQUEST);
    }

    #[tokio::test]
    async fn missing_or_wrong_webhook_secret_is_unauthorized() {
        let (router, state) = test_state().await;
        let instance_id = Uuid::new_v4();
        state
            .source_instances
            .upsert(source_instance(instance_id, SourceKind::Sonarr));

        let missing = router
            .clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/webhooks/{instance_id}"))
                    .header("content-type", "application/json")
                    .body(Body::from(r#"{"eventType":"SeriesAdd","series":{"id":1}}"#))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(missing.status(), StatusCode::UNAUTHORIZED);

        let wrong = router
            .clone()
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/webhooks/{instance_id}"))
                    .header("content-type", "application/json")
                    .header("authorization", "Bearer wrong-secret")
                    .body(Body::from(r#"{"eventType":"SeriesAdd","series":{"id":1}}"#))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(wrong.status(), StatusCode::UNAUTHORIZED);

        // X-Playarr-Webhook-Secret header is also accepted.
        let custom_header = router
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/webhooks/{instance_id}"))
                    .header("content-type", "application/json")
                    .header(
                        WEBHOOK_SECRET_HEADER,
                        crate::test_support::TEST_WEBHOOK_SECRET,
                    )
                    .body(Body::from(r#"{"eventType":"SeriesAdd","series":{"id":1}}"#))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(custom_header.status(), StatusCode::ACCEPTED);
    }

    #[tokio::test]
    async fn unconfigured_webhook_secret_fails_closed_with_503() {
        let (_router, state) = test_state().await;
        let instance_id = Uuid::new_v4();
        state
            .source_instances
            .upsert(source_instance(instance_id, SourceKind::Sonarr));

        let mut unconfigured_app = state.app.clone();
        unconfigured_app.webhook_secret = None;
        let router = axum::Router::new()
            .route(
                "/webhooks/{instance_id}",
                axum::routing::post(arr_webhook_handler),
            )
            .with_state(unconfigured_app);

        let response = router
            .oneshot(
                Request::builder()
                    .method("POST")
                    .uri(format!("/webhooks/{instance_id}"))
                    .header("content-type", "application/json")
                    .body(Body::from(r#"{"eventType":"SeriesAdd","series":{"id":1}}"#))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::SERVICE_UNAVAILABLE);
    }
}
