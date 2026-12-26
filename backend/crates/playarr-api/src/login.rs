//! `POST /api/v1/auth/login` -- session login for browser/mobile/desktop
//! clients: resolves one inbound login attempt against the operator's
//! configured `playarr_auth::AuthMode` (trusted-network auto-login,
//! managed-profile PIN, or full username+password -- see that enum's doc
//! comment for what each tier requires) via
//! `playarr_auth::login::evaluate_login`, and on success issues a real
//! access + refresh token pair through the same `JwtIssuer`/
//! `RefreshTokenService` the RFC 8628 device flow (`oauth.rs`) already
//! issues tokens through -- this is a second entry point into the same
//! token-issuance machinery, not a parallel implementation of it.
//!
//! Unlike the device flow (which has no source IP to reason about -- the
//! polling device and the approving human are different connections), this
//! endpoint reads the caller's source IP straight off the TCP connection
//! via Axum's [`ConnectInfo`] extractor, which is what
//! `AuthMode::TrustedNetwork` needs to auto-login without credentials.
//!
//! **Streaming-access gate**: once `evaluate_login` resolves a real user,
//! and unless the request declares `client_platform: "playarr-admin"`
//! (see [`ClientPlatform::PlayarrAdmin`]'s doc comment), this handler
//! additionally requires that user's `Policy::can_stream` before issuing a
//! token -- the same grant [`crate::auth_extractor::StreamingUser`]
//! enforces on every catalog/playback request. This used to be enforced
//! only downstream (login would succeed for any valid account, then the
//! first catalog/playback call would 403), which is a confusing dead end
//! for an operator-provisioned account with no streaming access: login
//! itself now fails fast with a real, specific 403 instead of a token that
//! can't actually do anything in Playarr. Deliberately skipped for
//! `client_platform: "playarr-admin"` logins -- an admin-only account
//! (e.g. the bootstrap admin, which never has `can_stream`) must still be
//! able to sign in to Playarr Server's own admin UI.

use std::net::{IpAddr, SocketAddr};

use axum::extract::{ConnectInfo, State};
use axum::http::{HeaderMap, StatusCode};
use axum::Json;
use chrono::Utc;
use playarr_auth::{
    check_session_policy, evaluate_login, Argon2PasswordVerifier, AuthMode, Credentials,
    DenyReason, IpNet, LoginContext, LoginError, PinAttempt, PolicyDecision,
};
use playarr_model::{ClientPlatform, Device};
use serde::{Deserialize, Serialize};
use utoipa::ToSchema;
use uuid::Uuid;

use crate::admin_peer::{peer_addresses_for_response, PeerAddressBundle};
use crate::auth_extractor::{forbidden, resolve_policy};
use crate::error::ApiError;
use crate::AppState;

#[derive(Debug, Deserialize, ToSchema)]
pub struct LoginRequest {
    /// `AuthMode::FullAccount` only; ignored by every other tier.
    pub username: Option<String>,
    pub password: Option<String>,
    /// `AuthMode::ManagedProfiles` only; ignored by every other tier.
    pub profile_user_id: Option<Uuid>,
    pub pin: Option<String>,
    /// Client-generated, stable-per-install device id -- the same id the
    /// caller should resend on every subsequent login/refresh from this
    /// install, so `Policy::device_allow`/`max_concurrent_sessions` reason
    /// about one `Device`, not a fresh one per login.
    pub device_id: Uuid,
    pub device_name: String,
    pub client_platform: ClientPlatform,
    pub client_version: String,
}

#[derive(Debug, Serialize, Deserialize, ToSchema)]
pub struct LoginResponse {
    pub access_token: String,
    pub refresh_token: String,
    pub token_type: String,
    pub expires_in: i64,
    pub user_id: Uuid,
    /// `docs/architecture/peer-groups.md` §7.1's self-healing address
    /// book: this node's current [`PeerAddressBundle`], so the client can
    /// pick up newly added/removed peers without a separate round trip.
    /// `null`/absent for a standalone (never grouped) node -- see
    /// `admin_peer::peer_addresses_for_response`'s doc comment for why
    /// that lookup is skipped rather than always attached.
    #[serde(default)]
    pub peer_addresses: Option<PeerAddressBundle>,
}

/// Resolves the effective client IP for login.
///
/// Under `AuthMode::TrustedNetwork`, forwarding headers (`X-Forwarded-For`,
/// `Forwarded`, `X-Real-IP`) are a strong signal that a reverse proxy sits in
/// front of Playarr (so the TCP peer IP is the proxy's loopback/container IP,
/// not the real client). If `remote_ip` is not listed in `trusted_proxies`,
/// any forwarding header fails closed with `LoginError::UntrustedNetwork`
/// instead of trusting the proxy's local address. When `remote_ip` IS in
/// `trusted_proxies`, the client IP is taken from the right-most hop outside
/// `trusted_proxies` (failing closed if malformed or missing).
fn resolve_login_source_ip(
    auth_mode: &AuthMode,
    remote_ip: IpAddr,
    headers: &HeaderMap,
    trusted_proxies: &[IpNet],
) -> Result<IpAddr, LoginError> {
    let has_xff = headers.contains_key("x-forwarded-for");
    let has_forwarded = headers.contains_key("forwarded");
    let has_x_real_ip = headers.contains_key("x-real-ip");
    let has_forwarding_headers = has_xff || has_forwarded || has_x_real_ip;

    if !has_forwarding_headers {
        return Ok(remote_ip);
    }

    let from_trusted_proxy = trusted_proxies.iter().any(|net| net.contains(&remote_ip));
    if !from_trusted_proxy {
        if matches!(auth_mode, AuthMode::TrustedNetwork { .. }) {
            tracing::warn!(
                remote_ip = %remote_ip,
                "trusted-network login rejected: forwarding headers present from untrusted peer; \
                 configure PLAYARR_TRUSTED_PROXY_CIDRS or switch to PLAYARR_AUTH_MODE=full-account"
            );
            return Err(LoginError::UntrustedNetwork);
        }
        // In credential-based modes, ignore untrusted forwarding headers so
        // callers cannot spoof source IPs for rate limiting.
        return Ok(remote_ip);
    }

    let fail_closed = || {
        if matches!(auth_mode, AuthMode::TrustedNetwork { .. }) {
            Err(LoginError::UntrustedNetwork)
        } else {
            Ok(remote_ip)
        }
    };

    if has_xff {
        let mut hops: Vec<IpAddr> = Vec::new();
        for value in headers.get_all("x-forwarded-for") {
            let Ok(text) = value.to_str() else {
                return fail_closed();
            };
            for part in text.split(',') {
                let trimmed = part.trim();
                if trimmed.is_empty() {
                    continue;
                }
                let Ok(ip) = trimmed.parse::<IpAddr>() else {
                    return fail_closed();
                };
                hops.push(ip);
            }
        }
        if hops.is_empty() {
            return fail_closed();
        }
        return Ok(hops
            .iter()
            .rev()
            .copied()
            .find(|ip| !trusted_proxies.iter().any(|net| net.contains(ip)))
            .unwrap_or(hops[0]));
    }

    if has_x_real_ip {
        let Some(ip) = headers
            .get("x-real-ip")
            .and_then(|v| v.to_str().ok())
            .and_then(|s| s.trim().parse::<IpAddr>().ok())
        else {
            return fail_closed();
        };
        return Ok(ip);
    }

    // RFC 7239 `Forwarded: for=...`
    let mut hops: Vec<IpAddr> = Vec::new();
    for value in headers.get_all("forwarded") {
        let Ok(text) = value.to_str() else {
            return fail_closed();
        };
        for element in text.split(',') {
            for param in element.split(';') {
                let mut kv = param.splitn(2, '=');
                let Some(key) = kv.next() else {
                    continue;
                };
                if !key.trim().eq_ignore_ascii_case("for") {
                    continue;
                }
                let Some(raw_val) = kv.next() else {
                    return fail_closed();
                };
                let stripped = raw_val.trim().trim_matches('"');
                let ip_str = if let Some(rest) = stripped.strip_prefix('[') {
                    let Some((addr, _)) = rest.split_once(']') else {
                        return fail_closed();
                    };
                    addr
                } else if let Some((addr, _port)) = stripped.rsplit_once(':') {
                    // Distinguish IPv4:port from bare IPv6 (which has >= 2 colons).
                    if addr.contains(':') {
                        stripped
                    } else {
                        addr
                    }
                } else {
                    stripped
                };
                let Ok(ip) = ip_str.parse::<IpAddr>() else {
                    return fail_closed();
                };
                hops.push(ip);
            }
        }
    }
    if hops.is_empty() {
        return fail_closed();
    }
    Ok(hops
        .iter()
        .rev()
        .copied()
        .find(|ip| !trusted_proxies.iter().any(|net| net.contains(ip)))
        .unwrap_or(hops[0]))
}

/// The client address for per-IP limits on unauthenticated routes: the
/// right-most untrusted hop when the peer is a trusted proxy, otherwise the
/// peer itself. Unlike a trusted-network login, it never rejects a request.
/// IPv6 addresses are reduced to their /64, the smallest block one client is
/// normally given, so rotating addresses inside it does not reset the limit.
pub(crate) fn rate_limit_client_ip(
    remote_ip: IpAddr,
    headers: &HeaderMap,
    trusted_proxies: &[IpNet],
) -> IpAddr {
    let ip = resolve_login_source_ip(&AuthMode::FullAccount, remote_ip, headers, trusted_proxies)
        .unwrap_or(remote_ip)
        .to_canonical();
    match ip {
        IpAddr::V4(_) => ip,
        IpAddr::V6(v6) => IpAddr::V6(std::net::Ipv6Addr::from_bits(
            v6.to_bits() & (u128::MAX << 64),
        )),
    }
}

#[cfg(test)]
mod rate_limit_client_ip_tests {
    use super::*;

    #[test]
    fn ipv6_clients_share_a_limit_per_64_and_mapped_ipv4_is_unwrapped() {
        let key = |ip: &str| rate_limit_client_ip(ip.parse().unwrap(), &HeaderMap::new(), &[]);
        assert_eq!(key("2001:db8:0:1::1"), key("2001:db8:0:1:ffff::2"));
        assert_ne!(key("2001:db8:0:1::1"), key("2001:db8:0:2::1"));
        assert_eq!(key("::ffff:203.0.113.10"), key("203.0.113.10"));
        assert_ne!(key("203.0.113.10"), key("203.0.113.11"));
    }
}

#[utoipa::path(
    post,
    path = "/api/v1/auth/login",
    tag = "auth",
    request_body(content = LoginRequest, example = json!({
        "username": "jsmith",
        "password": "correct-horse-battery-staple",
        "profile_user_id": null,
        "pin": null,
        "device_id": "b3f2c9a4-6e1d-4f8a-9c2b-1a7e5d3f6b90",
        "device_name": "Thomas's iPhone",
        "client_platform": "ios",
        "client_version": "1.4.2"
    })),
    responses(
        (status = 200, description = "Access + refresh token pair", body = LoginResponse, example = json!({
            "access_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiI5ZjhkN2E2Yi0xMjM0LTQ1NjctODlhYi1jZGVmMDEyMzQ1NjciLCJkZXZpY2VfaWQiOiJiM2YyYzlhNC02ZTFkLTRmOGEtOWMyYi0xYTdlNWQzZjZiOTAiLCJzZXNzaW9uX2lkIjoiN2E5ZDNlMWYtOGI0Yy00ZDJhLTliM2UtNWY2YTdiOGM5ZDBlIiwiaXNzIjoic3RyZWFtYXJyIiwiaWF0IjoxNzE2MjM5MDIyLCJleHAiOjE3MTYyNDI2MjJ9.dGhpcyBpcyBhIGZha2Ugc2lnbmF0dXJl",
            "refresh_token": "rt_9f8d7a6b1234456789abcdef01234567",
            "token_type": "Bearer",
            "expires_in": 3600,
            "user_id": "9f8d7a6b-1234-4567-89ab-cdef01234567",
            "peer_addresses": null
        })),
        (status = 400, description = "credentials_required | pin_required"),
        (status = 401, description = "untrusted_network | invalid_credentials | invalid_pin | account_disabled"),
        (status = 403, description = "authenticated, but this account has no Playarr streaming access"),
        (status = 429, description = "Too many failed login attempts (with Retry-After)")
    )
)]
pub async fn login_handler(
    State(state): State<AppState>,
    ConnectInfo(remote_addr): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    Json(body): Json<LoginRequest>,
) -> Result<Json<LoginResponse>, ApiError> {
    let source_ip = resolve_login_source_ip(
        &state.auth_mode,
        remote_addr.ip(),
        &headers,
        &state.trusted_proxies,
    )?;
    let client_platform = body.client_platform;
    let device = Device {
        id: body.device_id,
        user_id: Uuid::nil(),
        name: body.device_name.clone(),
        platform: body.client_platform,
        client_version: body.client_version.clone(),
        last_seen_at: None,
        trusted: false,
    };

    let credentials = match (body.username.as_deref(), body.password.as_deref()) {
        (Some(username), Some(password)) => Some(Credentials { username, password }),
        _ => None,
    };
    let pin = match (body.profile_user_id, body.pin.as_deref()) {
        (Some(profile_user_id), Some(pin)) => Some(PinAttempt {
            profile_user_id,
            pin,
        }),
        _ => None,
    };

    let full_account_username = matches!(*state.auth_mode, AuthMode::FullAccount)
        .then_some(body.username.as_deref())
        .flatten();
    if let Some(username) = full_account_username {
        state
            .household
            .ensure_login_not_locked(source_ip, username)
            .await?;
    }

    let ctx = LoginContext {
        source_ip,
        credentials,
        pin,
        device,
        now: Utc::now(),
    };

    let verifier = Argon2PasswordVerifier;
    let outcome = match evaluate_login(
        &state.auth_mode,
        ctx,
        state.user_directory.as_ref(),
        &verifier,
        &state.sessions,
        state.refresh_ttl,
    )
    .await
    {
        Ok(outcome) => {
            if let Some(username) = full_account_username {
                state
                    .household
                    .reset_login_failures(source_ip, username)
                    .await;
            }
            outcome
        }
        Err(err) => {
            if let (Some(username), LoginError::InvalidCredentials) = (full_account_username, &err)
            {
                state
                    .household
                    .record_login_failure(source_ip, username)
                    .await;
            }
            return Err(err.into());
        }
    };

    // See the module doc comment's "Streaming-access gate" section. Runs
    // after `evaluate_login` (which already minted a real session/refresh
    // token) rather than before it, since resolving a user is itself
    // auth-mode-specific logic `evaluate_login` owns -- duplicating it here
    // just to check first isn't worth it. A rejected attempt leaves one
    // unused session row behind; it expires with the rest via
    // `refresh_ttl`, same as any other refresh token nobody ever redeems.
    if client_platform != ClientPlatform::PlayarrAdmin {
        let policy = resolve_policy(
            &state,
            outcome.user.id,
            "streaming",
            forbidden("this account does not have Playarr streaming access"),
        )
        .await?;
        if !policy.can_stream {
            let _ = state.sessions.revoke_device(body.device_id).await;
            return Err(forbidden(
                "this account does not have Playarr streaming access",
            ));
        }

        let other_active = state
            .sessions
            .list_active_for_user(outcome.user.id)
            .await
            .map_err(|err| ApiError::internal(format!("failed to list active sessions: {err}")))?
            .into_iter()
            .filter(|record| record.device_id != body.device_id)
            .count() as u32;
        match check_session_policy(&policy, client_platform, other_active) {
            PolicyDecision::Allow => {}
            PolicyDecision::Deny(DenyReason::DeviceNotAllowed) => {
                let _ = state.sessions.revoke_device(body.device_id).await;
                return Err(ApiError::new(
                    StatusCode::FORBIDDEN,
                    "device_not_allowed",
                    "this device platform is not allowed by your account policy",
                ));
            }
            PolicyDecision::Deny(DenyReason::ConcurrentSessionLimitReached) => {
                let _ = state.sessions.revoke_device(body.device_id).await;
                return Err(ApiError::new(
                    StatusCode::FORBIDDEN,
                    "concurrent_session_limit_reached",
                    "maximum concurrent sessions reached for this account",
                ));
            }
            PolicyDecision::Deny(_) => {
                let _ = state.sessions.revoke_device(body.device_id).await;
                return Err(forbidden("login denied by account policy"));
            }
        }
    }

    let peer_addresses = peer_addresses_for_response(&state).await?;

    Ok(Json(LoginResponse {
        access_token: outcome.access_token,
        refresh_token: outcome.session.refresh_token.expose_secret().clone(),
        token_type: "Bearer".to_string(),
        expires_in: state.jwt.access_ttl().num_seconds(),
        user_id: outcome.user.id,
        peer_addresses,
    }))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_support::{seed_admin_user, seed_streaming_user, test_state};
    use crate::version_gate::{ClientCompatibilityTable, VersionGateLayer};
    use axum::body::Body;
    use axum::http::{Request, StatusCode};
    use tower::ServiceExt;

    /// Same minimal table `test_support::test_state`'s router is built
    /// with -- duplicated here (rather than made `pub(crate)` there) since
    /// this is the only test module that needs a *second*, differently-
    /// configured router built from a mutated clone of `TestState::app`.
    fn test_version_gate() -> VersionGateLayer {
        VersionGateLayer::new(
            ClientCompatibilityTable::from_toml_str(
                r#"
[server]
version = "0.1.0"
apiVersion = "1"
"#,
            )
            .unwrap(),
        )
    }

    fn request_from(addr: SocketAddr, body: serde_json::Value) -> Request<Body> {
        let mut request = Request::builder()
            .method("POST")
            .uri("/api/v1/auth/login")
            .header("content-type", "application/json")
            .body(Body::from(serde_json::to_vec(&body).unwrap()))
            .unwrap();
        request.extensions_mut().insert(ConnectInfo(addr));
        request
    }

    #[tokio::test]
    async fn trusted_network_login_issues_real_tokens_for_the_default_user() {
        let (router, state) = test_state().await;
        let body = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "test browser",
            "client_platform": "web",
            "client_version": "1.0.0",
        });
        let response = router
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                body,
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);

        let bytes = axum::body::to_bytes(response.into_body(), usize::MAX)
            .await
            .unwrap();
        let login: LoginResponse = serde_json::from_slice(&bytes).unwrap();
        assert_eq!(login.user_id, state.default_user_id);
        assert!(!login.access_token.is_empty());
        assert!(!login.refresh_token.is_empty());
        assert_eq!(login.token_type, "Bearer");
        // A standalone (never grouped) node's login response carries no
        // address bundle -- see `peer_addresses_for_response`'s doc
        // comment for why.
        assert!(login.peer_addresses.is_none());

        // The issued access token is real -- it verifies and carries the
        // same user id straight through `AppState::jwt`.
        let claims = state
            .app
            .jwt
            .verify_access_token(&login.access_token)
            .await
            .unwrap();
        assert_eq!(claims.sub, state.default_user_id);
    }

    /// `docs/architecture/peer-groups.md` §7.1's self-healing: once this
    /// node has founded/joined a group, every login response carries the
    /// current [`crate::admin_peer::PeerAddressBundle`].
    #[tokio::test]
    async fn login_response_carries_the_address_bundle_once_grouped() {
        let (router, state) = test_state().await;

        let group_id = Uuid::new_v4();
        state
            .app
            .peer_group_repo
            .create(&playarr_model::PeerGroup {
                id: group_id,
                name: "Home Group".to_string(),
                created_at: Utc::now(),
            })
            .await
            .unwrap();
        let peer_id = Uuid::new_v4();
        state
            .app
            .node_identity_repo
            .put(&playarr_model::NodeIdentity {
                peer_id,
                private_key: playarr_model::Sensitive::new("unused-in-this-test".to_string()),
                group_id: Some(group_id),
                created_at: Utc::now(),
            })
            .await
            .unwrap();
        let now = Utc::now();
        state
            .app
            .peer_node_repo
            .upsert(&playarr_model::PeerNode {
                id: peer_id,
                group_id,
                name: "home".to_string(),
                addresses: vec![playarr_model::PeerAddress {
                    url: "https://home.example.com".to_string(),
                    priority: 0,
                    label: "wan".to_string(),
                    client_reachable: true,
                }],
                public_key: "home-pubkey".to_string(),
                is_self: true,
                status: playarr_model::PeerNodeStatus::Active,
                last_seen_at: Some(now),
                last_sync_error: None,
                joined_at: now,
                updated_at: now,
            })
            .await
            .unwrap();

        let body = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "test browser",
            "client_platform": "web",
            "client_version": "1.0.0",
        });
        let response = router
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                body,
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
        let bytes = axum::body::to_bytes(response.into_body(), usize::MAX)
            .await
            .unwrap();
        let login: LoginResponse = serde_json::from_slice(&bytes).unwrap();
        let bundle = login
            .peer_addresses
            .expect("grouped node must carry a bundle");
        assert_eq!(bundle.group_id, Some(group_id));
        assert_eq!(
            bundle.addresses,
            vec![crate::admin_peer::PeerAddressEntry {
                peer_node_id: peer_id,
                url: "https://home.example.com".to_string(),
            }]
        );
    }

    #[tokio::test]
    async fn login_without_connect_info_is_rejected() {
        // No `ConnectInfo` extension inserted -- mirrors what would happen
        // if this endpoint were ever served without
        // `into_make_service_with_connect_info`, which would be a real bug.
        let (router, _state) = test_state().await;
        let body = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "test browser",
            "client_platform": "web",
            "client_version": "1.0.0",
        });
        let request = Request::builder()
            .method("POST")
            .uri("/api/v1/auth/login")
            .header("content-type", "application/json")
            .body(Body::from(serde_json::to_vec(&body).unwrap()))
            .unwrap();
        let response = router.oneshot(request).await.unwrap();
        assert!(!response.status().is_success());
    }

    /// The exact scenario this gate exists for: an admin account (which
    /// deliberately never carries `can_stream`, see `Policy::can_stream`'s
    /// doc comment and `main.rs`'s bootstrap policy) trying to log in to
    /// Playarr is rejected at login, not silently issued a token that
    /// would just 403 on the first catalog request -- but the exact same
    /// account logging in as `client_platform: "playarr-admin"` still
    /// succeeds, since Playarr Server's own admin UI doesn't need `can_stream`.
    #[tokio::test]
    async fn login_without_streaming_access_is_rejected_unless_admin_platform() {
        let (_router, state) = test_state().await;
        let admin_id = Uuid::new_v4();
        seed_admin_user(&state, admin_id).await;

        let mut app = state.app.clone();
        app.auth_mode = std::sync::Arc::new(playarr_auth::AuthMode::TrustedNetwork {
            allowlist: vec![playarr_auth::TrustedNetwork {
                network: "0.0.0.0/0".parse().unwrap(),
                auto_login_user_id: admin_id,
            }],
        });
        let (custom_router, _api) = crate::build_router(app, test_version_gate(), None);

        let playarr_body = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "test browser",
            "client_platform": "web",
            "client_version": "1.0.0",
        });
        let response = custom_router
            .clone()
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                playarr_body,
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::FORBIDDEN);

        let admin_body = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "test browser",
            "client_platform": "playarr-admin",
            "client_version": "1.0.0",
        });
        let response = custom_router
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                admin_body,
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
    }

    /// The mirror-image case: a real streaming user (not an admin) logging
    /// in with `client_platform: "web"` succeeds normally.
    #[tokio::test]
    async fn login_with_streaming_access_succeeds_for_playarr_platform() {
        let (_router, state) = test_state().await;
        let user_id = Uuid::new_v4();
        seed_streaming_user(&state, user_id).await;

        let mut app = state.app.clone();
        app.auth_mode = std::sync::Arc::new(playarr_auth::AuthMode::TrustedNetwork {
            allowlist: vec![playarr_auth::TrustedNetwork {
                network: "0.0.0.0/0".parse().unwrap(),
                auto_login_user_id: user_id,
            }],
        });
        let (custom_router, _api) = crate::build_router(app, test_version_gate(), None);

        let body = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "test browser",
            "client_platform": "web",
            "client_version": "1.0.0",
        });
        let response = custom_router
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                body,
            ))
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn trusted_network_rejects_forwarding_headers_without_trusted_proxy() {
        let (_router, state) = test_state().await;
        let user_id = Uuid::new_v4();
        seed_streaming_user(&state, user_id).await;

        let mut app = state.app.clone();
        app.auth_mode = std::sync::Arc::new(playarr_auth::AuthMode::TrustedNetwork {
            allowlist: vec![playarr_auth::TrustedNetwork {
                network: "127.0.0.1/32".parse().unwrap(),
                auto_login_user_id: user_id,
            }],
        });
        app.trusted_proxies = std::sync::Arc::new(Vec::new());
        let (custom_router, _api) = crate::build_router(app, test_version_gate(), None);

        for (header_name, header_val) in [
            ("x-forwarded-for", "203.0.113.5"),
            ("x-real-ip", "203.0.113.5"),
            ("forwarded", "for=203.0.113.5"),
        ] {
            let body = serde_json::json!({
                "device_id": Uuid::new_v4(),
                "device_name": "test browser",
                "client_platform": "web",
                "client_version": "1.0.0",
            });
            let mut req = request_from(SocketAddr::from(([127, 0, 0, 1], 51234)), body);
            req.headers_mut().insert(
                axum::http::header::HeaderName::from_static(header_name),
                axum::http::HeaderValue::from_static(header_val),
            );
            let response = custom_router.clone().oneshot(req).await.unwrap();
            assert_eq!(
                response.status(),
                StatusCode::UNAUTHORIZED,
                "expected 401 when {header_name} is present without PLAYARR_TRUSTED_PROXY_CIDRS"
            );
        }
    }

    #[tokio::test]
    async fn trusted_network_uses_rightmost_untrusted_hop_from_trusted_proxy() {
        let (_router, state) = test_state().await;
        let user_id = Uuid::new_v4();
        seed_streaming_user(&state, user_id).await;

        let mut app = state.app.clone();
        app.auth_mode = std::sync::Arc::new(playarr_auth::AuthMode::TrustedNetwork {
            allowlist: vec![playarr_auth::TrustedNetwork {
                network: "192.0.2.0/24".parse().unwrap(),
                auto_login_user_id: user_id,
            }],
        });
        app.trusted_proxies = std::sync::Arc::new(vec!["127.0.0.1/32".parse().unwrap()]);
        let (custom_router, _api) = crate::build_router(app, test_version_gate(), None);

        let mk_body = || {
            serde_json::json!({
                "device_id": Uuid::new_v4(),
                "device_name": "test browser",
                "client_platform": "web",
                "client_version": "1.0.0",
            })
        };

        // Public client behind trusted proxy -> rejected.
        let mut req = request_from(SocketAddr::from(([127, 0, 0, 1], 51234)), mk_body());
        req.headers_mut().insert(
            "x-forwarded-for",
            axum::http::HeaderValue::from_static("203.0.113.5"),
        );
        let resp = custom_router.clone().oneshot(req).await.unwrap();
        assert_eq!(resp.status(), StatusCode::UNAUTHORIZED);

        // Spoofed LAN hop + real public hop appended by trusted proxy -> rejected.
        let mut req = request_from(SocketAddr::from(([127, 0, 0, 1], 51234)), mk_body());
        req.headers_mut().insert(
            "x-forwarded-for",
            axum::http::HeaderValue::from_static("192.0.2.50, 203.0.113.9"),
        );
        let resp = custom_router.clone().oneshot(req).await.unwrap();
        assert_eq!(resp.status(), StatusCode::UNAUTHORIZED);

        // Real LAN client behind trusted proxy -> allowed.
        let mut req = request_from(SocketAddr::from(([127, 0, 0, 1], 51234)), mk_body());
        req.headers_mut().insert(
            "x-forwarded-for",
            axum::http::HeaderValue::from_static("192.0.2.50"),
        );
        let resp = custom_router.clone().oneshot(req).await.unwrap();
        assert_eq!(resp.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn full_account_login_throttles_repeated_failures_with_429_and_retry_after() {
        let (_router, state) = test_state().await;
        let user_id = Uuid::new_v4();
        let policy_id = Uuid::new_v4();
        let policy = playarr_model::Policy {
            id: policy_id,
            name: "stream".to_string(),
            library_allow: vec![],
            group_library_allow: vec![],
            blocked_folders: vec![],
            max_rating: None,
            blocked_tags: vec![],
            allowed_tags: vec![],
            can_stream: true,
            can_request: false,
            can_transcode: true,
            can_download: false,
            can_delete: false,
            can_share_public: false,
            device_allow: vec![],
            max_concurrent_sessions: None,
            access_schedule: None,
            household: Default::default(),
            is_admin: false,
        };
        state.app.policy_repo.upsert(&policy).await.unwrap();
        let user = playarr_model::User {
            id: user_id,
            username: "throttled-user".to_string(),
            display_name: "Throttled User".to_string(),
            email: None,
            password_hash: playarr_model::Sensitive::new(playarr_auth::login::hash_password(
                "correct-password",
            )),
            policy_id,
            created_at: Utc::now(),
            disabled: false,
            preferred_audio_language: playarr_model::DEFAULT_PREFERRED_AUDIO_LANGUAGE.to_string(),
        };
        state.app.user_repo.upsert(&user).await.unwrap();

        let mut app = state.app.clone();
        app.auth_mode = std::sync::Arc::new(playarr_auth::AuthMode::FullAccount);
        let (custom_router, _api) = crate::build_router(app, test_version_gate(), None);

        let peer = SocketAddr::from(([198, 51, 100, 42], 51234));
        for attempt in 1..=5 {
            let body = serde_json::json!({
                "username": "throttled-user",
                "password": "wrong-password",
                "device_id": Uuid::new_v4(),
                "device_name": "test browser",
                "client_platform": "web",
                "client_version": "1.0.0",
            });
            let resp = custom_router
                .clone()
                .oneshot(request_from(peer, body))
                .await
                .unwrap();
            assert_eq!(
                resp.status(),
                StatusCode::UNAUTHORIZED,
                "attempt {attempt} should return 401 before threshold lockout triggers"
            );
        }

        // 6th attempt is throttled with 429 + Retry-After header.
        let body = serde_json::json!({
            "username": "throttled-user",
            "password": "correct-password",
            "device_id": Uuid::new_v4(),
            "device_name": "test browser",
            "client_platform": "web",
            "client_version": "1.0.0",
        });
        let resp = custom_router
            .clone()
            .oneshot(request_from(peer, body))
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::TOO_MANY_REQUESTS);
        assert!(
            resp.headers()
                .get(axum::http::header::RETRY_AFTER)
                .is_some(),
            "429 login throttle response must include Retry-After header"
        );
    }

    #[tokio::test]
    async fn full_account_login_returns_identical_generic_error_for_unknown_wrong_password_and_disabled(
    ) {
        let (_router, state) = test_state().await;
        let policy_id = Uuid::new_v4();
        let policy = playarr_model::Policy {
            id: policy_id,
            name: "stream".to_string(),
            library_allow: vec![],
            group_library_allow: vec![],
            blocked_folders: vec![],
            max_rating: None,
            blocked_tags: vec![],
            allowed_tags: vec![],
            can_stream: true,
            can_request: false,
            can_transcode: true,
            can_download: false,
            can_delete: false,
            can_share_public: false,
            device_allow: vec![],
            max_concurrent_sessions: None,
            access_schedule: None,
            household: Default::default(),
            is_admin: false,
        };
        state.app.policy_repo.upsert(&policy).await.unwrap();
        for (username, disabled) in [("active-user", false), ("disabled-user", true)] {
            let user = playarr_model::User {
                id: Uuid::new_v4(),
                username: username.to_string(),
                display_name: username.to_string(),
                email: None,
                password_hash: playarr_model::Sensitive::new(playarr_auth::login::hash_password(
                    "shared-secret",
                )),
                policy_id,
                created_at: Utc::now(),
                disabled,
                preferred_audio_language: playarr_model::DEFAULT_PREFERRED_AUDIO_LANGUAGE
                    .to_string(),
            };
            state.app.user_repo.upsert(&user).await.unwrap();
        }

        let mut app = state.app.clone();
        app.auth_mode = std::sync::Arc::new(playarr_auth::AuthMode::FullAccount);
        let (custom_router, _api) = crate::build_router(app, test_version_gate(), None);

        let mut bodies = Vec::new();
        for (idx, (username, password)) in [
            ("unknown-user", "anything"),
            ("active-user", "wrong-secret"),
            ("disabled-user", "shared-secret"),
        ]
        .into_iter()
        .enumerate()
        {
            let body = serde_json::json!({
                "username": username,
                "password": password,
                "device_id": Uuid::new_v4(),
                "device_name": "test browser",
                "client_platform": "web",
                "client_version": "1.0.0",
            });
            let resp = custom_router
                .clone()
                .oneshot(request_from(
                    SocketAddr::from(([198, 51, 100, 10 + idx as u8], 51234)),
                    body,
                ))
                .await
                .unwrap();
            assert_eq!(resp.status(), StatusCode::UNAUTHORIZED);
            let bytes = axum::body::to_bytes(resp.into_body(), usize::MAX)
                .await
                .unwrap();
            let json: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
            bodies.push(json);
        }

        assert_eq!(bodies[0], bodies[1]);
        assert_eq!(bodies[1], bodies[2]);
    }

    #[tokio::test]
    async fn login_enforces_device_allow_and_max_concurrent_sessions() {
        let (router, state) = test_state().await;
        let user_id = state.default_user_id;

        // Restrict the default user to iOS only, max 1 concurrent session.
        let user = state
            .app
            .user_repo
            .find_by_id(user_id)
            .await
            .unwrap()
            .unwrap();
        let mut policy = state
            .app
            .policy_repo
            .find_by_id(user.policy_id)
            .await
            .unwrap()
            .unwrap();
        policy.is_admin = false;
        policy.can_stream = true;
        policy.device_allow = vec![ClientPlatform::Ios];
        policy.max_concurrent_sessions = Some(1);
        state.app.policy_repo.upsert(&policy).await.unwrap();

        // Disallowed platform (`web`) must be rejected with 403 `device_not_allowed`.
        let web_body = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "browser",
            "client_platform": "web",
            "client_version": "1.0.0",
        });
        let resp = router
            .clone()
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                web_body,
            ))
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::FORBIDDEN);

        // Allowed platform (`ios`) on device 1 succeeds.
        let device_1 = Uuid::new_v4();
        let ios_1 = serde_json::json!({
            "device_id": device_1,
            "device_name": "phone-1",
            "client_platform": "ios",
            "client_version": "1.0.0",
        });
        let resp = router
            .clone()
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                ios_1.clone(),
            ))
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::OK);

        // Re-logging in on the SAME device_1 still succeeds (does not count against itself).
        let resp = router
            .clone()
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                ios_1,
            ))
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::OK);

        // A second distinct iOS device exceeds `max_concurrent_sessions = 1` -> 403.
        let ios_2 = serde_json::json!({
            "device_id": Uuid::new_v4(),
            "device_name": "phone-2",
            "client_platform": "ios",
            "client_version": "1.0.0",
        });
        let resp = router
            .oneshot(request_from(
                SocketAddr::from(([127, 0, 0, 1], 51234)),
                ios_2,
            ))
            .await
            .unwrap();
        assert_eq!(resp.status(), StatusCode::FORBIDDEN);
    }
}
