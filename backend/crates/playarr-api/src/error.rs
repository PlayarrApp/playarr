//! A single `IntoResponse`-implementing error type every new (non-system)
//! handler in this crate maps its service-layer error into, so the wire
//! shape of an error response (`{"error": "<code>", "message": "<...>"}`)
//! and the status-code-per-failure-mode decisions live in one place rather
//! than being re-invented per handler.

use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use axum::Json;
use serde::Serialize;
use utoipa::ToSchema;

#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct ErrorBody {
    /// A short, stable, machine-matchable code -- e.g. `"not_found"`,
    /// `"invalid_transition"`. Deliberately not the `Display` text of the
    /// underlying error (which can change wording without that being a
    /// breaking API change); `message` carries that instead.
    pub error: String,
    pub message: String,
    /// Optional machine-readable context, e.g. `{"reason":"outside_schedule",
    /// "next_start_at":"..."}` on a `household_blocked` response. Omitted
    /// when empty so existing error bodies are unchanged.
    #[serde(skip_serializing_if = "Option::is_none")]
    #[schema(value_type = Option<Object>)]
    pub details: Option<serde_json::Value>,
}

#[derive(Debug, Clone)]
pub struct ApiError {
    pub status: StatusCode,
    pub body: ErrorBody,
}

impl ApiError {
    pub fn new(status: StatusCode, code: impl Into<String>, message: impl Into<String>) -> Self {
        Self {
            status,
            body: ErrorBody {
                error: code.into(),
                message: message.into(),
                details: None,
            },
        }
    }

    pub fn with_details(mut self, details: serde_json::Value) -> Self {
        self.body.details = Some(details);
        self
    }

    pub fn not_found(message: impl Into<String>) -> Self {
        Self::new(StatusCode::NOT_FOUND, "not_found", message)
    }

    pub fn bad_request(message: impl Into<String>) -> Self {
        Self::new(StatusCode::BAD_REQUEST, "bad_request", message)
    }

    pub fn conflict(message: impl Into<String>) -> Self {
        Self::new(StatusCode::CONFLICT, "conflict", message)
    }

    /// Safe generic message returned to clients for 500 internal errors so
    /// ffmpeg stderr, filesystem paths, and database/SQL details are logged
    /// server-side only and never leaked over HTTP.
    pub const INTERNAL_ERROR_MESSAGE: &'static str = "An internal server error occurred.";

    pub fn internal(detail: impl Into<String>) -> Self {
        let detail = detail.into();
        tracing::error!(detail = %detail, "internal API error");
        Self::new(
            StatusCode::INTERNAL_SERVER_ERROR,
            "internal_error",
            Self::INTERNAL_ERROR_MESSAGE,
        )
    }

    pub fn bad_gateway(message: impl Into<String>) -> Self {
        Self::new(
            StatusCode::BAD_GATEWAY,
            "source_instance_unreachable",
            message,
        )
    }

    /// §5.2 step 5 (`docs/architecture/peer-groups.md`): every explicitly
    /// preferred peer, the entry node itself, and every other known active
    /// peer all failed to report this leaf available. Deliberately a
    /// distinct code/status from [`Self::not_found`] -- the content isn't
    /// unknown to the group, it's just not reachable *right now* on any
    /// member, which a client should render as "not currently available on
    /// any server" rather than a confusing not-found.
    /// A full node: 503 `no_transcode_capacity`, which `into_response` sends with `Retry-After`.
    pub fn no_transcode_capacity(message: impl Into<String>) -> Self {
        Self::new(
            StatusCode::SERVICE_UNAVAILABLE,
            "no_transcode_capacity",
            message,
        )
    }

    /// 422 `unsupported_colour_format`: the title's colours depend on Dolby Vision metadata this
    /// node cannot apply in real time, so it is refused instead of streamed with wrong colours.
    pub fn unsupported_colour_format() -> Self {
        Self::new(
            StatusCode::UNPROCESSABLE_ENTITY,
            "unsupported_colour_format",
            "This title's colour format can't be converted for this device.",
        )
    }

    pub fn no_peer_available(message: impl Into<String>) -> Self {
        Self::new(
            StatusCode::SERVICE_UNAVAILABLE,
            "no_peer_available",
            message,
        )
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        // A full node frees a slot within seconds as clients stop or the idle
        // reaper runs, so tell clients when to come back. Rate-limited 429
        // responses carrying `details.retry_after_seconds` also emit a standard
        // `Retry-After` header.
        let retry_after_value = if self.body.error == "no_transcode_capacity" {
            Some("5".to_string())
        } else if self.status == StatusCode::TOO_MANY_REQUESTS {
            self.body
                .details
                .as_ref()
                .and_then(|d| d.get("retry_after_seconds"))
                .and_then(|v| v.as_i64())
                .map(|secs| secs.max(1).to_string())
        } else {
            None
        };
        let mut response = (self.status, Json(self.body)).into_response();
        if let Some(secs) = retry_after_value {
            if let Ok(val) = axum::http::HeaderValue::from_str(&secs) {
                response
                    .headers_mut()
                    .insert(axum::http::header::RETRY_AFTER, val);
            }
        }
        response
    }
}

impl From<playarr_db::DbError> for ApiError {
    fn from(err: playarr_db::DbError) -> Self {
        match err {
            playarr_db::DbError::NotFound => Self::not_found("record not found"),
            other => Self::internal(other.to_string()),
        }
    }
}

impl From<playarr_catalog::CatalogError> for ApiError {
    fn from(err: playarr_catalog::CatalogError) -> Self {
        match err {
            playarr_catalog::CatalogError::NotFound => Self::not_found("work not found"),
            other => Self::internal(other.to_string()),
        }
    }
}

impl From<playarr_transcode::TranscodeError> for ApiError {
    fn from(err: playarr_transcode::TranscodeError) -> Self {
        use playarr_transcode::TranscodeError;
        match err {
            TranscodeError::NoCapacity => Self::no_transcode_capacity(
                "no on-demand transcode capacity available on this node",
            ),
            TranscodeError::UnsupportedColour => Self::unsupported_colour_format(),
            TranscodeError::Db(playarr_db::DbError::NotFound) => {
                Self::not_found("rendition not found")
            }
            other => Self::internal(other.to_string()),
        }
    }
}

impl From<playarr_auth::device_flow::DeviceFlowError> for ApiError {
    fn from(err: playarr_auth::device_flow::DeviceFlowError) -> Self {
        use playarr_auth::device_flow::DeviceFlowError;
        match err {
            DeviceFlowError::NotFound => Self::not_found("unknown or expired user code"),
            DeviceFlowError::Db(inner) => inner.into(),
        }
    }
}

impl From<crate::source_registry::SyncTriggerError> for ApiError {
    fn from(err: crate::source_registry::SyncTriggerError) -> Self {
        use crate::source_registry::SyncTriggerError;
        match err {
            SyncTriggerError::NotFound => Self::not_found("source instance not found"),
            SyncTriggerError::PollerNotRunning => Self::new(
                StatusCode::SERVICE_UNAVAILABLE,
                "poller_not_running",
                "no reconciliation poller is currently running for this source instance yet -- \
                 it may still be starting up (checked every 10s after registration)",
            ),
        }
    }
}

impl From<playarr_auth::RefreshError> for ApiError {
    fn from(err: playarr_auth::RefreshError) -> Self {
        use playarr_auth::RefreshError;
        match err {
            // Every "this refresh token doesn't work anymore" reason maps
            // to the same 401 -- same "don't leak which part was wrong"
            // rationale as `LoginError`'s mapping just below. A caller
            // whose refresh token is dead (expired, reused, family
            // revoked, or simply unknown) has one correct next step either
            // way: send the user through a real login again.
            RefreshError::UnknownToken
            | RefreshError::Expired
            | RefreshError::ReuseDetected
            | RefreshError::FamilyRevoked => Self::new(
                StatusCode::UNAUTHORIZED,
                "unauthorized",
                "refresh token is invalid or expired",
            ),
            RefreshError::PinRequired => Self::new(
                StatusCode::FORBIDDEN,
                "pin_required",
                "this profile is PIN-locked; unlock it with the profile PIN",
            ),
            RefreshError::Db(inner) => inner.into(),
            RefreshError::Jwt(err) => Self::internal(err.to_string()),
        }
    }
}

impl From<playarr_auth::LoginError> for ApiError {
    fn from(err: playarr_auth::LoginError) -> Self {
        use playarr_auth::LoginError;
        match err {
            // The caller's request was malformed for the operator's
            // configured trust tier (e.g. no credentials at all under
            // `AuthMode::FullAccount`) -- a client bug, not a failed auth
            // attempt, so `400` fits better than `401`.
            LoginError::CredentialsRequired | LoginError::PinRequired => {
                Self::bad_request(err.to_string())
            }
            // A real, failed authentication attempt -- deliberately mapped
            // to the same `401`/`unauthorized` code regardless of which
            // specific reason it was, so a response never tells an
            // attacker which part of a guess was wrong (matches
            // `evaluate_login`'s own "without leaking which part was
            // wrong" behavior for unknown-username vs. wrong-password).
            LoginError::UntrustedNetwork
            | LoginError::InvalidCredentials
            | LoginError::InvalidPin
            | LoginError::AccountDisabled => {
                Self::new(StatusCode::UNAUTHORIZED, "unauthorized", err.to_string())
            }
            LoginError::Directory(message) => Self::internal(message),
            LoginError::Session(inner) => Self::internal(inner.to_string()),
        }
    }
}

#[cfg(test)]
mod unsupported_colour_tests {
    use super::*;

    #[test]
    fn a_refused_colour_format_is_a_422_with_a_stable_code_and_message() {
        for err in [
            ApiError::unsupported_colour_format(),
            ApiError::from(playarr_transcode::TranscodeError::UnsupportedColour),
        ] {
            assert_eq!(err.status, StatusCode::UNPROCESSABLE_ENTITY);
            assert_eq!(err.body.error, "unsupported_colour_format");
            assert_eq!(
                err.body.message,
                "This title's colour format can't be converted for this device."
            );
        }
    }

    #[tokio::test]
    async fn internal_errors_redact_paths_ffmpeg_and_db_details() {
        let cases = [
            ApiError::internal(
                "ffmpeg thumbnail extraction failed: /srv/media/private/clip.mkv: Invalid data",
            ),
            ApiError::from(playarr_db::DbError::Conflict(
                "UNIQUE constraint failed: users.username".to_string(),
            )),
            ApiError::from(playarr_transcode::TranscodeError::ExternalAudio(
                "/srv/media/private/clip.mkv: encoder error".to_string(),
            )),
        ];
        for err in cases {
            let response = err.into_response();
            assert_eq!(response.status(), StatusCode::INTERNAL_SERVER_ERROR);
            let bytes = axum::body::to_bytes(response.into_body(), usize::MAX)
                .await
                .unwrap();
            let body = String::from_utf8(bytes.to_vec()).unwrap();
            assert!(body.contains("internal_error"));
            assert!(body.contains(ApiError::INTERNAL_ERROR_MESSAGE));
            assert!(!body.contains("/srv/media"));
            assert!(!body.contains("ffmpeg"));
            assert!(!body.contains("UNIQUE constraint"));
            assert!(!body.contains("encoder error"));
        }

        // 4xx validation messages remain intact.
        let bad = ApiError::bad_request("invalid field value");
        assert_eq!(bad.status, StatusCode::BAD_REQUEST);
        assert_eq!(bad.body.message, "invalid field value");
    }
}
