//! Peer-to-peer request authentication -- `docs/architecture/peer-groups.md`
//! §3.3. Every inbound `/api/v1/peer/*` sync endpoint (Phase 2 onward --
//! see `crate::peer`'s own module doc comment for which ones exist today)
//! is gated by [`PeerSignedRequest`] instead of a bearer JWT: the caller
//! signs `method|path|sha256(body)|timestamp|nonce` with its own
//! `node_identity.private_key` (Ed25519), and names itself via the
//! `X-Playarr-Peer-Id` header. This extractor looks that id up in
//! `AppState::peer_node_repo`, verifies the signature against the stored
//! `public_key`, and rejects with 401 -- before the handler body ever runs
//! -- on any failure: missing/malformed headers, an unknown peer id, a
//! peer whose `status` is `Left` (see §3.3's revocation model: no secret
//! rotation needed group-wide, just flipping this one row), or a signature
//! that doesn't verify.
//!
//! Structurally parallel to `auth_extractor.rs`'s bearer-JWT extractors,
//! but implemented via `FromRequest` (not `FromRequestParts`): the
//! signature covers the request body, so this extractor has to consume and
//! hash it, then hand the already-read [`Bytes`] back to the handler via
//! [`PeerSignedRequest::body`] rather than let a second extractor try to
//! read the body again (Axum request bodies are single-consume).
//!
//! **Replay protection:** the signed string includes a per-request `nonce`
//! and `X-Playarr-Timestamp`. Requests outside [`TIMESTAMP_TOLERANCE_SECS`]
//! of this node's clock are rejected, and every verified `(peer_id, nonce)`
//! pair is recorded in a bounded, TTL-evicted [`PeerReplayCache`] covering
//! the full tolerance window so replayed requests are rejected with `401`.
//! Peer playback, media, and sync routes are wired to this extractor in
//! production.

use axum::body::{to_bytes, Bytes};
use axum::extract::{FromRequest, Request};
use axum::http::{HeaderMap, StatusCode};
use base64::Engine;
use chrono::Utc;
use dashmap::DashMap;
use ed25519_dalek::{Signature, Verifier, VerifyingKey};
use playarr_model::{PeerNode, PeerNodeStatus};
use sha2::{Digest, Sha256};
use uuid::Uuid;

use crate::error::ApiError;
use crate::AppState;

pub const PEER_ID_HEADER: &str = "x-playarr-peer-id";
pub const SIGNATURE_HEADER: &str = "x-playarr-signature";
pub const TIMESTAMP_HEADER: &str = "x-playarr-timestamp";
pub const NONCE_HEADER: &str = "x-playarr-nonce";

/// Signed timestamps must be within this many seconds of the receiver's
/// own clock; [`PeerReplayCache`] retains a seen nonce for as long as its
/// signed timestamp stays acceptable (see [`replay_ttl_secs`]).
const TIMESTAMP_TOLERANCE_SECS: i64 = 300;

/// How long a nonce must be remembered. A timestamp ahead of this node's
/// clock stays acceptable until `timestamp + TIMESTAMP_TOLERANCE_SECS`
/// inclusive, which is later than `now + TIMESTAMP_TOLERANCE_SECS`.
fn replay_ttl_secs(timestamp: i64, now_unix: i64) -> i64 {
    (timestamp - now_unix).max(0) + TIMESTAMP_TOLERANCE_SECS + 1
}

/// Initial peer convergence can carry a complete availability page containing
/// thousands of media rows. Keep a finite, peer-specific ceiling rather than
/// inheriting Axum's 2 MiB default limit.
const MAX_SIGNED_PEER_BODY_BYTES: usize = 64 * 1024 * 1024;

/// Maximum number of `(peer_id, nonce)` entries retained in [`PeerReplayCache`].
const DEFAULT_MAX_REPLAY_ENTRIES: usize = 65_536;

/// Bounded, TTL-evicted in-memory replay cache keyed by `(peer_id, nonce)`.
pub struct PeerReplayCache {
    seen: DashMap<(Uuid, String), i64>,
    max_entries: usize,
}

impl Default for PeerReplayCache {
    fn default() -> Self {
        Self::with_max_entries(DEFAULT_MAX_REPLAY_ENTRIES)
    }
}

impl PeerReplayCache {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn with_max_entries(max_entries: usize) -> Self {
        Self {
            seen: DashMap::new(),
            max_entries: max_entries.max(1),
        }
    }

    /// Fast-path read check before reading the request body: returns `true`
    /// if `(peer_id, nonce)` is already recorded and unexpired.
    pub fn is_seen(&self, peer_id: Uuid, nonce: &str, now_unix: i64) -> bool {
        self.seen
            .get(&(peer_id, nonce.to_string()))
            .is_some_and(|expires_at| *expires_at > now_unix)
    }

    /// Atomically records `(peer_id, nonce)` if not already active. Returns
    /// `true` if newly recorded, or `false` if this is a replay.
    pub fn record_once(&self, peer_id: Uuid, nonce: String, now_unix: i64, ttl_secs: i64) -> bool {
        if self.seen.len() >= self.max_entries {
            self.evict_expired(now_unix);
        }
        if self.seen.len() >= self.max_entries {
            // Still at capacity with unexpired entries: evict the earliest-expiring ones.
            let mut entries: Vec<(i64, (Uuid, String))> = self
                .seen
                .iter()
                .map(|entry| (*entry.value(), entry.key().clone()))
                .collect();
            entries.sort_by_key(|(expires_at, _)| *expires_at);
            let to_evict = self.seen.len() - self.max_entries + 1;
            for (_, key) in entries.into_iter().take(to_evict) {
                self.seen.remove(&key);
            }
        }
        let expires_at = now_unix + ttl_secs;
        match self.seen.entry((peer_id, nonce)) {
            dashmap::mapref::entry::Entry::Occupied(mut occupied) => {
                if *occupied.get() > now_unix {
                    false
                } else {
                    occupied.insert(expires_at);
                    true
                }
            }
            dashmap::mapref::entry::Entry::Vacant(vacant) => {
                vacant.insert(expires_at);
                true
            }
        }
    }

    pub fn evict_expired(&self, now_unix: i64) -> usize {
        let expired: Vec<(Uuid, String)> = self
            .seen
            .iter()
            .filter(|entry| *entry.value() <= now_unix)
            .map(|entry| entry.key().clone())
            .collect();
        let count = expired.len();
        for key in expired {
            self.seen.remove(&key);
        }
        count
    }

    #[cfg(test)]
    pub fn len(&self) -> usize {
        self.seen.len()
    }

    #[cfg(test)]
    pub fn is_empty(&self) -> bool {
        self.seen.is_empty()
    }
}

fn unauthorized(message: impl Into<String>) -> ApiError {
    ApiError::new(StatusCode::UNAUTHORIZED, "unauthorized", message)
}

fn required_header<'a>(headers: &'a HeaderMap, name: &str) -> Result<&'a str, ApiError> {
    headers
        .get(name)
        .ok_or_else(|| unauthorized(format!("missing {name} header")))?
        .to_str()
        .map_err(|_| unauthorized(format!("{name} header is not valid UTF-8")))
}

/// The exact string signed by the caller -- `method|path|sha256(body)|
/// timestamp|nonce`, per §3.3. `body_hash` is the lowercase hex SHA-256
/// digest of the raw request body (`""` hashes the same as any other empty
/// input, matching a bodyless `GET`).
fn canonical_string(
    method: &str,
    path: &str,
    body_hash: &str,
    timestamp: &str,
    nonce: &str,
) -> String {
    format!("{method}|{path}|{body_hash}|{timestamp}|{nonce}")
}

/// A request whose `X-Playarr-Peer-Id`/`X-Playarr-Signature`/
/// `X-Playarr-Timestamp`/`X-Playarr-Nonce` headers verified
/// successfully against a known, non-`Left` [`PeerNode`]'s `public_key`.
/// `body` is the already-consumed raw request body -- a handler that needs
/// a typed body parses `body` itself (e.g. via `serde_json::from_slice`)
/// rather than taking a second `Json<T>` extractor, which would try to
/// read an already-drained body and fail.
#[derive(Debug, Clone)]
pub struct PeerSignedRequest {
    pub peer: PeerNode,
    pub body: Bytes,
}

impl FromRequest<AppState> for PeerSignedRequest {
    type Rejection = ApiError;

    async fn from_request(req: Request, state: &AppState) -> Result<Self, Self::Rejection> {
        let method = req.method().to_string();
        // `path_and_query()`, not bare `path()`: `playarr_peer_sync::
        // peer_client::PeerClient::signed_request` signs over exactly the
        // `path` string its caller passed it, and every `?since=`-cursored
        // sync module (`account_sync`/`availability_sync`) passes a path
        // that already carries the `?since=<cursor>` query string once a
        // cursor exists (e.g. `format!("/api/v1/peer/accounts?since=
        // {cursor}")`). Verifying against the query-stripped `path()` alone
        // would make every such request fail signature verification the
        // moment a peer's cursor becomes non-empty -- i.e. every sync pass
        // after the first successful one. Falls back to `path()` alone in
        // the (never-actually-reachable, `Uri` always has at least a path)
        // case `path_and_query()` returns `None`.
        let path = req
            .uri()
            .path_and_query()
            .map(|pq| pq.as_str().to_string())
            .unwrap_or_else(|| req.uri().path().to_string());

        let peer_id_raw = required_header(req.headers(), PEER_ID_HEADER)?.to_string();
        let signature_b64 = required_header(req.headers(), SIGNATURE_HEADER)?.to_string();
        let timestamp_raw = required_header(req.headers(), TIMESTAMP_HEADER)?.to_string();
        let nonce = required_header(req.headers(), NONCE_HEADER)?.to_string();

        let peer_id = Uuid::parse_str(&peer_id_raw)
            .map_err(|_| unauthorized("X-Playarr-Peer-Id header is not a valid UUID"))?;
        if nonce.trim().is_empty() {
            return Err(unauthorized("X-Playarr-Nonce header must not be empty"));
        }
        let timestamp: i64 = timestamp_raw.parse().map_err(|_| {
            unauthorized("X-Playarr-Timestamp header is not a valid unix timestamp")
        })?;
        let now_unix = Utc::now().timestamp();
        if (now_unix - timestamp).abs() > TIMESTAMP_TOLERANCE_SECS {
            return Err(unauthorized(
                "X-Playarr-Timestamp is outside the accepted window",
            ));
        }
        if state.peer_replay_cache.is_seen(peer_id, &nonce, now_unix) {
            return Err(unauthorized("replayed peer request nonce"));
        }

        // Fails closed the same way `auth_extractor::resolve_policy` does:
        // an unknown peer id, a real lookup error, and an explicit `Left`
        // status all reject with the same 401 rather than leaking which
        // case applied.
        let peer = state
            .peer_node_repo
            .get(peer_id)
            .await
            .map_err(|err| {
                tracing::warn!(
                    %peer_id,
                    error = %err,
                    "peer signature check: peer lookup failed; denying"
                );
                unauthorized("unknown peer")
            })?
            .ok_or_else(|| unauthorized("unknown peer"))?;
        if peer.status == PeerNodeStatus::Left {
            return Err(unauthorized("peer has left the group"));
        }

        let public_key_bytes = base64::engine::general_purpose::STANDARD
            .decode(&peer.public_key)
            .map_err(|_| unauthorized("stored public key is not valid base64"))?;
        let public_key_bytes: [u8; 32] = public_key_bytes
            .try_into()
            .map_err(|_| unauthorized("stored public key has the wrong length"))?;
        let verifying_key = VerifyingKey::from_bytes(&public_key_bytes)
            .map_err(|_| unauthorized("stored public key is invalid"))?;

        let signature_bytes = base64::engine::general_purpose::STANDARD
            .decode(&signature_b64)
            .map_err(|_| unauthorized("X-Playarr-Signature is not valid base64"))?;
        let signature_bytes: [u8; 64] = signature_bytes
            .try_into()
            .map_err(|_| unauthorized("X-Playarr-Signature has the wrong length"))?;
        let signature = Signature::from_bytes(&signature_bytes);

        // The body has to be consumed to hash it -- do this last, so every
        // header-shaped failure above rejects without touching the body at
        // all.
        let body = to_bytes(req.into_body(), MAX_SIGNED_PEER_BODY_BYTES)
            .await
            .map_err(|_| unauthorized("failed to read request body"))?;
        let body_hash = hex::encode(Sha256::digest(&body));
        let signed = canonical_string(&method, &path, &body_hash, &timestamp_raw, &nonce);

        verifying_key
            .verify(signed.as_bytes(), &signature)
            .map_err(|_| unauthorized("signature verification failed"))?;

        // Only record the nonce after signature verification succeeds so an
        // unauthenticated caller cannot pollute the cache with bogus nonces.
        if !state.peer_replay_cache.record_once(
            peer_id,
            nonce,
            now_unix,
            replay_ttl_secs(timestamp, now_unix),
        ) {
            return Err(unauthorized("replayed peer request nonce"));
        }

        Ok(PeerSignedRequest { peer, body })
    }
}

#[cfg(test)]
mod tests {
    use axum::body::Body;
    use axum::http::Request as HttpRequest;
    use base64::Engine;
    use chrono::Utc;
    use ed25519_dalek::{Signer, SigningKey};
    use playarr_model::{PeerAddress, PeerNode, PeerNodeStatus};
    use tower::ServiceExt;
    use uuid::Uuid;

    use super::*;
    use crate::test_support::test_state;

    fn signing_key() -> SigningKey {
        SigningKey::from_bytes(&[7u8; 32])
    }

    async fn seed_peer(state: &crate::test_support::TestState, peer_id: Uuid, key: &SigningKey) {
        // `peer_nodes.group_id` is a real `REFERENCES peer_groups (id)`
        // foreign key -- needs a real parent row first, same as
        // `playarr_db::repo::peer_node`'s own tests.
        let group = playarr_model::PeerGroup {
            id: Uuid::new_v4(),
            name: "test group".to_string(),
            created_at: Utc::now(),
        };
        state.app.peer_group_repo.create(&group).await.unwrap();

        let now = Utc::now();
        let node = PeerNode {
            id: peer_id,
            group_id: group.id,
            name: "east".to_string(),
            addresses: vec![PeerAddress {
                url: "https://east.example.com".to_string(),
                priority: 0,
                label: "wan".to_string(),
                client_reachable: true,
            }],
            public_key: base64::engine::general_purpose::STANDARD
                .encode(key.verifying_key().to_bytes()),
            is_self: false,
            status: PeerNodeStatus::Active,
            last_seen_at: Some(now),
            last_sync_error: None,
            joined_at: now,
            updated_at: now,
        };
        state.app.peer_node_repo.upsert(&node).await.unwrap();
    }

    fn signed_request(
        method: &str,
        path: &str,
        body: &[u8],
        peer_id: Uuid,
        key: &SigningKey,
        timestamp: i64,
    ) -> HttpRequest<Body> {
        let body_hash = hex::encode(Sha256::digest(body));
        let nonce = "test-nonce";
        let signed = canonical_string(method, path, &body_hash, &timestamp.to_string(), nonce);
        let signature = key.sign(signed.as_bytes());

        HttpRequest::builder()
            .method(method)
            .uri(path)
            .header(PEER_ID_HEADER, peer_id.to_string())
            .header(
                SIGNATURE_HEADER,
                base64::engine::general_purpose::STANDARD.encode(signature.to_bytes()),
            )
            .header(TIMESTAMP_HEADER, timestamp.to_string())
            .header(NONCE_HEADER, nonce)
            .body(Body::from(body.to_vec()))
            .unwrap()
    }

    /// Minimal router exercising the real extractor end-to-end, mirroring
    /// how `auth_extractor.rs`'s own tests would if it needed a live
    /// `AppState` (most of that module tests pure functions instead --
    /// this one can't, since verification depends on `AppState::
    /// peer_node_repo`).
    fn test_router(state: AppState) -> axum::Router {
        async fn handler(_req: PeerSignedRequest) -> StatusCode {
            StatusCode::OK
        }
        axum::Router::new()
            .route("/probe", axum::routing::post(handler))
            .with_state(state)
    }

    #[tokio::test]
    async fn accepts_a_correctly_signed_request() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST",
                "/probe",
                b"{}",
                peer_id,
                &key,
                Utc::now().timestamp(),
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn accepts_a_signed_body_larger_than_axums_default_limit() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;
        let body = vec![b'x'; 2 * 1024 * 1024 + 1];

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST",
                "/probe",
                &body,
                peer_id,
                &key,
                Utc::now().timestamp(),
            ))
            .await
            .unwrap();

        assert_eq!(response.status(), StatusCode::OK);
    }

    /// Regression test: `playarr_peer_sync::peer_client::PeerClient`
    /// signs over the exact `path` string its caller passes it, and every
    /// `?since=`-cursored sync module includes the query string in that
    /// `path` once a cursor exists -- verification must cover the same
    /// request-target (path *and* query), not `Uri::path()` alone, or every
    /// such request would 401 the moment a peer's cursor becomes non-empty.
    #[tokio::test]
    async fn accepts_a_correctly_signed_request_whose_path_carries_a_query_string() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST",
                "/probe?since=1700000000000",
                b"{}",
                peer_id,
                &key,
                Utc::now().timestamp(),
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn rejects_an_unknown_peer_id() {
        let (_router, state) = test_state().await;
        let key = signing_key();

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST",
                "/probe",
                b"{}",
                Uuid::new_v4(),
                &key,
                Utc::now().timestamp(),
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
    }

    #[tokio::test]
    async fn rejects_a_peer_that_has_left() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;
        let mut node = state
            .app
            .peer_node_repo
            .get(peer_id)
            .await
            .unwrap()
            .unwrap();
        node.status = PeerNodeStatus::Left;
        state.app.peer_node_repo.upsert(&node).await.unwrap();

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST",
                "/probe",
                b"{}",
                peer_id,
                &key,
                Utc::now().timestamp(),
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
    }

    #[tokio::test]
    async fn rejects_a_tampered_body() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;

        let mut request = signed_request(
            "POST",
            "/probe",
            b"{}",
            peer_id,
            &key,
            Utc::now().timestamp(),
        );
        *request.body_mut() = Body::from(&b"{\"tampered\":true}"[..]);

        let app = test_router(state.app.clone());
        let response = app.oneshot(request).await.unwrap();
        assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
    }

    #[tokio::test]
    async fn rejects_a_stale_timestamp() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST",
                "/probe",
                b"{}",
                peer_id,
                &key,
                Utc::now().timestamp() - 3600,
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
    }

    #[tokio::test]
    async fn remembers_a_nonce_until_a_future_timestamp_expires() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;
        // The sender's clock is ahead, but inside the tolerance.
        let timestamp = Utc::now().timestamp() + 240;

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST", "/probe", b"{}", peer_id, &key, timestamp,
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);

        let last_accepted = timestamp + TIMESTAMP_TOLERANCE_SECS;
        let cache = &state.app.peer_replay_cache;
        assert!(cache.is_seen(peer_id, "test-nonce", last_accepted));
        assert!(!cache.is_seen(peer_id, "test-nonce", last_accepted + 1));
    }

    #[tokio::test]
    async fn rejects_a_wrong_signature() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;
        let wrong_key = SigningKey::from_bytes(&[9u8; 32]);

        let app = test_router(state.app.clone());
        let response = app
            .oneshot(signed_request(
                "POST",
                "/probe",
                b"{}",
                peer_id,
                &wrong_key,
                Utc::now().timestamp(),
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
    }

    #[tokio::test]
    async fn rejects_missing_headers() {
        let (_router, state) = test_state().await;
        let app = test_router(state.app.clone());
        let response = app
            .oneshot(
                HttpRequest::builder()
                    .method("POST")
                    .uri("/probe")
                    .body(Body::from(&b"{}"[..]))
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::UNAUTHORIZED);
    }

    #[tokio::test]
    async fn rejects_replayed_peer_request_nonce_within_window() {
        let (_router, state) = test_state().await;
        let peer_id = Uuid::new_v4();
        let key = signing_key();
        seed_peer(&state, peer_id, &key).await;

        let app = test_router(state.app.clone());
        let ts = Utc::now().timestamp();

        let first = app
            .clone()
            .oneshot(signed_request("POST", "/probe", b"{}", peer_id, &key, ts))
            .await
            .unwrap();
        assert_eq!(first.status(), StatusCode::OK);

        // Exact same signed request (same peer_id + nonce) must be rejected as a replay.
        let replay = app
            .oneshot(signed_request("POST", "/probe", b"{}", peer_id, &key, ts))
            .await
            .unwrap();
        assert_eq!(replay.status(), StatusCode::UNAUTHORIZED);
    }

    #[test]
    fn replay_cache_evicts_expired_and_stays_bounded() {
        let cache = PeerReplayCache::with_max_entries(2);
        let peer = Uuid::new_v4();
        assert!(cache.record_once(peer, "n1".to_string(), 100, 300));
        assert!(!cache.record_once(peer, "n1".to_string(), 150, 300));
        assert!(cache.record_once(peer, "n2".to_string(), 100, 300));
        assert_eq!(cache.len(), 2);

        // Third entry within capacity forces eviction so len stays <= 2.
        assert!(cache.record_once(peer, "n3".to_string(), 101, 300));
        assert!(cache.len() <= 2);

        // After TTL expires, old nonce is evicted and accepted again.
        assert_eq!(cache.evict_expired(500), cache.len().max(2));
        assert_eq!(cache.len(), 0);
        assert!(cache.record_once(peer, "n1".to_string(), 500, 300));
    }
}
