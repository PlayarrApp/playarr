//! Login-time resolution of Playarr Server's three trust tiers into a resolved
//! `User`/`Session`, given the operator's configured [`AuthMode`] and the
//! specifics of one inbound login attempt ([`LoginContext`]).
//!
//! This is a different concern from [`crate::policy`]: that module judges
//! *authorization* (can an already-identified user do X); this module
//! judges *authentication* (who, if anyone, does this request get to
//! become). Like `crate::policy::AccessContext`, `LoginContext` is
//! gathered by the caller (an HTTP handler in `playarr-api`) -- this
//! module only judges it, plus mints the resulting session.

use std::net::IpAddr;
use std::sync::LazyLock;

use async_trait::async_trait;
use chrono::{DateTime, Duration, Utc};
use dashmap::DashMap;
use ipnet::IpNet;
use playarr_model::{Device, Session, User};
use tokio::sync::Semaphore;
use uuid::Uuid;

use crate::refresh::{RefreshError, RefreshTokenService};

/// One CIDR range that qualifies for tier-1 (trusted-network) auto-login,
/// and the single account any connection from it resolves to.
#[derive(Debug, Clone)]
pub struct TrustedNetwork {
    pub network: IpNet,
    pub auto_login_user_id: Uuid,
}

/// The operator's server-wide login mode. A Playarr Server instance runs in
/// exactly one of these at a time (set at deployment/config time, not
/// per-request) -- e.g. `FullAccount` for an internet-facing deployment,
/// or `TrustedNetwork` for a home LAN box nothing outside the house can
/// reach.
#[derive(Debug, Clone)]
pub enum AuthMode {
    /// Tier 1: any connection whose source IP falls inside one of
    /// `allowlist`'s ranges is auto-logged-in as that range's bound user,
    /// no credentials required. A source IP outside every range is denied
    /// outright -- this mode does not fall back to a password prompt.
    ///
    /// `trusted_proxies` lists the CIDR ranges of reverse proxies whose
    /// forwarding headers may be inspected to recover the real client IP.
    /// When a request carries forwarding headers from a peer outside
    /// `trusted_proxies` (including when `trusted_proxies` is empty),
    /// trusted-network login fails closed with `UntrustedNetwork`.
    TrustedNetwork {
        allowlist: Vec<TrustedNetwork>,
        trusted_proxies: Vec<IpNet>,
    },
    /// Tier 2: a fixed set of "managed" profiles, switched between with a
    /// short PIN rather than a password (a "who's watching" style flow).
    /// `User` has no separate PIN field -- a managed profile's PIN *is*
    /// its `password_hash`, just deliberately short; provisioning such
    /// users with a short numeric secret is an admin-tool concern outside
    /// this crate.
    ManagedProfiles,
    /// Tier 3: ordinary username + password login.
    FullAccount,
}

#[derive(Debug, Clone, Copy)]
pub struct Credentials<'a> {
    pub username: &'a str,
    pub password: &'a str,
}

#[derive(Debug, Clone, Copy)]
pub struct PinAttempt<'a> {
    pub profile_user_id: Uuid,
    pub pin: &'a str,
}

/// Everything one login attempt needs.
pub struct LoginContext<'a> {
    pub source_ip: IpAddr,
    pub credentials: Option<Credentials<'a>>,
    pub pin: Option<PinAttempt<'a>>,
    /// The device attempting to establish a session. `user_id` is
    /// overwritten by [`evaluate_login`] on success; the caller only needs
    /// to fill in `id`/`platform`/`name`/`client_version` (and can leave
    /// `trusted`/`last_seen_at` at their defaults -- `RefreshTokenService`
    /// sets them).
    pub device: Device,
    pub now: DateTime<Utc>,
}

pub struct LoginOutcome {
    pub user: User,
    pub session: Session,
    pub access_token: String,
}

#[derive(Debug, thiserror::Error)]
pub enum LoginError {
    #[error("credentials required for full-account login")]
    CredentialsRequired,
    #[error("a pin is required for managed-profile login")]
    PinRequired,
    #[error("source ip is not within any trusted network")]
    UntrustedNetwork,
    #[error("invalid username or password")]
    InvalidCredentials,
    #[error("invalid pin")]
    InvalidPin,
    #[error("account is disabled")]
    AccountDisabled,
    #[error("user directory lookup failed: {0}")]
    Directory(String),
    #[error(transparent)]
    Session(#[from] RefreshError),
}

/// Looks up the `User`s that participate in login. Owned by this crate
/// (rather than `playarr-db`, which has no `UserRepo` yet) so
/// `evaluate_login` stays testable behind an in-memory double without
/// pulling in a real database; a real deployment backs this with a
/// `UserRepo`-shaped implementation once one exists.
#[async_trait]
pub trait UserDirectory: Send + Sync {
    async fn find_by_username(&self, username: &str) -> Result<Option<User>, LoginError>;
    async fn find_by_id(&self, id: Uuid) -> Result<Option<User>, LoginError>;
}

/// Upper bound on concurrent Argon2 password/PIN verifications so a burst of
/// login attempts cannot exhaust the blocking thread pool or starve streaming
/// and health requests.
const ARGON2_CONCURRENCY_LIMIT: usize = 4;

static ARGON2_SEMAPHORE: LazyLock<Semaphore> =
    LazyLock::new(|| Semaphore::new(ARGON2_CONCURRENCY_LIMIT));

/// Fixed Argon2id hash verified against when an incoming username or profile
/// id does not exist, equalising work so login latency does not reveal valid
/// usernames.
static DUMMY_PASSWORD_HASH: LazyLock<String> =
    LazyLock::new(|| hash_password("playarr-dummy-timing-equalisation-secret"));

fn verify_argon2_blocking(candidate: &str, phc_hash: &str) -> bool {
    use argon2::password_hash::PasswordHash;
    use argon2::{Argon2, PasswordVerifier as _};

    let Ok(parsed) = PasswordHash::new(phc_hash) else {
        return false;
    };
    Argon2::default()
        .verify_password(candidate.as_bytes(), &parsed)
        .is_ok()
}

/// Verifies a plaintext secret (a password, or a managed-profile PIN)
/// against a stored hash. A trait so tests aren't forced to pay Argon2's
/// deliberately-slow cost and so the hashing algorithm can evolve without
/// touching `evaluate_login`.
#[async_trait]
pub trait PasswordVerifier: Send + Sync {
    fn verify(&self, candidate: &str, phc_hash: &str) -> bool;

    /// Async verification entry point used by HTTP handlers. CPU-bound
    /// verifiers offload work to `spawn_blocking` behind a bounded semaphore
    /// so Tokio async workers stay responsive.
    async fn verify_async(&self, candidate: &str, phc_hash: &str) -> bool {
        self.verify(candidate, phc_hash)
    }
}

/// The real verifier: `password_hash`/PIN values are Argon2id PHC strings.
pub struct Argon2PasswordVerifier;

#[async_trait]
impl PasswordVerifier for Argon2PasswordVerifier {
    fn verify(&self, candidate: &str, phc_hash: &str) -> bool {
        verify_argon2_blocking(candidate, phc_hash)
    }

    async fn verify_async(&self, candidate: &str, phc_hash: &str) -> bool {
        let Ok(_permit) = ARGON2_SEMAPHORE.acquire().await else {
            return false;
        };
        let candidate = candidate.to_string();
        let phc_hash = phc_hash.to_string();
        tokio::task::spawn_blocking(move || verify_argon2_blocking(&candidate, &phc_hash))
            .await
            .unwrap_or(false)
    }
}

/// Real (not a mock), thread-safe, in-process [`UserDirectory`] -- the same
/// "in-memory is a legitimate choice pending real persistence" idiom as
/// [`crate::refresh::InMemoryRefreshTokenStore`] and
/// [`crate::device_flow::InMemoryDeviceAuthorizationStore`]. There is no
/// `UserRepo`/`users` table anywhere in this workspace yet (see this
/// module's doc comment); the composition root (`playarr-bin`'s
/// `boot_api`) seeds one of these with whatever `User`s a fresh
/// single-node deployment needs (today: exactly one, the default/admin
/// user backing `AuthMode::TrustedNetwork`'s auto-login) rather than
/// leaving [`evaluate_login`] with no `UserDirectory` to resolve a `User`
/// against at all.
///
/// TODO(persistence): once a real `UserRepo`/`users` table exists, replace
/// this with a repo-backed `UserDirectory` implementation; `evaluate_login`
/// itself doesn't need to change, it only depends on the trait.
#[derive(Default)]
pub struct InMemoryUserDirectory {
    by_id: DashMap<Uuid, User>,
    by_username: DashMap<String, Uuid>,
}

impl InMemoryUserDirectory {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn from_users(users: impl IntoIterator<Item = User>) -> Self {
        let directory = Self::default();
        for user in users {
            directory.insert(user);
        }
        directory
    }

    pub fn insert(&self, user: User) {
        self.by_username.insert(user.username.clone(), user.id);
        self.by_id.insert(user.id, user);
    }
}

#[async_trait]
impl UserDirectory for InMemoryUserDirectory {
    async fn find_by_username(&self, username: &str) -> Result<Option<User>, LoginError> {
        Ok(self
            .by_username
            .get(username)
            .and_then(|id| self.by_id.get(&id).map(|entry| entry.clone())))
    }

    async fn find_by_id(&self, id: Uuid) -> Result<Option<User>, LoginError> {
        Ok(self.by_id.get(&id).map(|entry| entry.clone()))
    }
}

/// Hashes a plaintext password/PIN into the Argon2id PHC string format
/// `User::password_hash` stores. Exposed for tests and for the (currently
/// out-of-scope) user-provisioning code that will eventually call it.
pub fn hash_password(password: &str) -> String {
    use argon2::password_hash::rand_core::OsRng;
    use argon2::password_hash::SaltString;
    use argon2::{Argon2, PasswordHasher};

    let salt = SaltString::generate(&mut OsRng);
    Argon2::default()
        .hash_password(password.as_bytes(), &salt)
        .expect("argon2 hashing with a freshly generated salt does not fail")
        .to_string()
}

/// Normalises IPv4-mapped IPv6 addresses (e.g. `::ffff:192.168.1.5`) to their
/// IPv4 form so IPv4 CIDR checks behave consistently on dual-stack sockets.
pub fn normalize_ip(ip: IpAddr) -> IpAddr {
    match ip {
        IpAddr::V6(v6) => v6
            .to_ipv4_mapped()
            .map(IpAddr::V4)
            .unwrap_or(IpAddr::V6(v6)),
        IpAddr::V4(v4) => IpAddr::V4(v4),
    }
}

fn ip_in_nets(ip: IpAddr, nets: &[IpNet]) -> bool {
    let normalized = normalize_ip(ip);
    nets.iter().any(|net| net.contains(&normalized))
}

fn parse_forwarded_for_token(raw: &str) -> Option<IpAddr> {
    let trimmed = raw.trim().trim_matches('"').trim();
    if trimmed.is_empty() {
        return None;
    }
    if let Some(rest) = trimmed.strip_prefix('[') {
        let (addr_part, _) = rest.split_once(']')?;
        return addr_part.parse::<IpAddr>().ok().map(normalize_ip);
    }
    if let Ok(ip) = trimmed.parse::<IpAddr>() {
        return Some(normalize_ip(ip));
    }
    // IPv4 with optional :port (e.g. `203.0.113.10:443`).
    if let Some((host, port)) = trimmed.rsplit_once(':') {
        if port.chars().all(|c| c.is_ascii_digit()) && !port.is_empty() {
            return host.parse::<IpAddr>().ok().map(normalize_ip);
        }
    }
    None
}

fn extract_from_xff(values: &[&str], trusted_proxies: &[IpNet]) -> Result<IpAddr, LoginError> {
    let mut hops = Vec::new();
    for value in values {
        for part in value.split(',') {
            let token = part.trim();
            if token.is_empty() {
                return Err(LoginError::UntrustedNetwork);
            }
            let ip = token
                .parse::<IpAddr>()
                .map(normalize_ip)
                .map_err(|_| LoginError::UntrustedNetwork)?;
            hops.push(ip);
        }
    }
    if hops.is_empty() {
        return Err(LoginError::UntrustedNetwork);
    }
    // Walk right-to-left skipping trusted proxy hops so client-injected
    // left-most entries cannot spoof an internal LAN address.
    for ip in hops.into_iter().rev() {
        if !ip_in_nets(ip, trusted_proxies) {
            return Ok(ip);
        }
    }
    Err(LoginError::UntrustedNetwork)
}

fn extract_from_forwarded(
    values: &[&str],
    trusted_proxies: &[IpNet],
) -> Result<IpAddr, LoginError> {
    let mut hops = Vec::new();
    for value in values {
        for element in value.split(',') {
            let mut found_for = None;
            for param in element.split(';') {
                let param = param.trim();
                if let Some((key, val)) = param.split_once('=') {
                    if key.trim().eq_ignore_ascii_case("for") {
                        found_for = Some(val);
                        break;
                    }
                }
            }
            let raw_for = found_for.ok_or(LoginError::UntrustedNetwork)?;
            let ip = parse_forwarded_for_token(raw_for).ok_or(LoginError::UntrustedNetwork)?;
            hops.push(ip);
        }
    }
    if hops.is_empty() {
        return Err(LoginError::UntrustedNetwork);
    }
    for ip in hops.into_iter().rev() {
        if !ip_in_nets(ip, trusted_proxies) {
            return Ok(ip);
        }
    }
    Err(LoginError::UntrustedNetwork)
}

/// Resolves the effective client IP for `AuthMode::TrustedNetwork`.
///
/// If no forwarding headers are present, returns the normalised TCP peer IP.
/// If any forwarding header is present:
/// - Rejects with [`LoginError::UntrustedNetwork`] unless `peer_ip` falls
///   inside `trusted_proxies`.
/// - When `peer_ip` is a trusted proxy, derives the client IP from the
///   right-most untrusted hop in `X-Forwarded-For`, or `Forwarded`, or a
///   single-IP proxy header (`X-Real-IP`, `CF-Connecting-IP`, `True-Client-IP`).
///   Malformed or ambiguous headers fail closed with `UntrustedNetwork`.
pub fn resolve_trusted_client_ip(
    peer_ip: IpAddr,
    trusted_proxies: &[IpNet],
    x_forwarded_for: &[&str],
    forwarded: &[&str],
    single_ip_headers: &[&str],
) -> Result<IpAddr, LoginError> {
    let peer = normalize_ip(peer_ip);
    let has_forwarding =
        !x_forwarded_for.is_empty() || !forwarded.is_empty() || !single_ip_headers.is_empty();
    if !has_forwarding {
        return Ok(peer);
    }
    if !ip_in_nets(peer, trusted_proxies) {
        tracing::warn!(
            peer_ip = %peer,
            "trusted-network login rejected: forwarding headers received from an untrusted peer"
        );
        return Err(LoginError::UntrustedNetwork);
    }
    if !x_forwarded_for.is_empty() {
        return extract_from_xff(x_forwarded_for, trusted_proxies);
    }
    if !forwarded.is_empty() {
        return extract_from_forwarded(forwarded, trusted_proxies);
    }
    if single_ip_headers.len() != 1 {
        return Err(LoginError::UntrustedNetwork);
    }
    single_ip_headers[0]
        .trim()
        .parse::<IpAddr>()
        .map(normalize_ip)
        .map_err(|_| LoginError::UntrustedNetwork)
}

/// Resolves one login attempt: picks the trust tier from `mode`, verifies
/// whatever that tier requires, and -- on success -- mints a real session
/// via `sessions` (the same [`RefreshTokenService`] shared with the
/// device-authorization flow and the refresh grant, so all three paths
/// agree on how a `Session`/access token are produced and on
/// `Device::trusted` bookkeeping).
pub async fn evaluate_login(
    mode: &AuthMode,
    ctx: LoginContext<'_>,
    directory: &dyn UserDirectory,
    verifier: &dyn PasswordVerifier,
    sessions: &RefreshTokenService,
    refresh_ttl: Duration,
) -> Result<LoginOutcome, LoginError> {
    let user = match mode {
        AuthMode::TrustedNetwork { allowlist, .. } => {
            let source_ip = normalize_ip(ctx.source_ip);
            let entry = allowlist
                .iter()
                .find(|network| network.network.contains(&source_ip))
                .ok_or_else(|| {
                    tracing::warn!(
                        source_ip = %source_ip,
                        allowlist = ?allowlist.iter().map(|n| n.network.to_string()).collect::<Vec<_>>(),
                        "login rejected: source ip is not within any trusted network"
                    );
                    LoginError::UntrustedNetwork
                })?;
            directory
                .find_by_id(entry.auto_login_user_id)
                .await?
                .ok_or_else(|| {
                    LoginError::Directory(format!(
                        "trusted network's auto-login user {} does not exist",
                        entry.auto_login_user_id
                    ))
                })?
        }
        AuthMode::ManagedProfiles => {
            let pin = ctx.pin.ok_or(LoginError::PinRequired)?;
            match directory.find_by_id(pin.profile_user_id).await? {
                Some(user) => {
                    if !verifier
                        .verify_async(pin.pin, user.password_hash.expose_secret())
                        .await
                    {
                        return Err(LoginError::InvalidPin);
                    }
                    user
                }
                None => {
                    let _ = verifier
                        .verify_async(pin.pin, DUMMY_PASSWORD_HASH.as_str())
                        .await;
                    return Err(LoginError::InvalidPin);
                }
            }
        }
        AuthMode::FullAccount => {
            let credentials = ctx.credentials.ok_or(LoginError::CredentialsRequired)?;
            match directory.find_by_username(credentials.username).await? {
                Some(user) => {
                    if !verifier
                        .verify_async(credentials.password, user.password_hash.expose_secret())
                        .await
                    {
                        return Err(LoginError::InvalidCredentials);
                    }
                    user
                }
                None => {
                    let _ = verifier
                        .verify_async(credentials.password, DUMMY_PASSWORD_HASH.as_str())
                        .await;
                    return Err(LoginError::InvalidCredentials);
                }
            }
        }
    };

    if user.disabled {
        return Err(LoginError::AccountDisabled);
    }

    let mut device = ctx.device;
    device.user_id = user.id;

    let (session, token) = sessions.issue(device, refresh_ttl).await?;

    Ok(LoginOutcome {
        user,
        session,
        access_token: token.access_token,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::jwt::JwtIssuer;
    use crate::refresh::InMemoryRefreshTokenStore;
    use crate::test_support::{FakeDeviceRepo, FakeUserDirectory};
    use playarr_db::DeviceRepo;
    use playarr_model::ClientPlatform;
    use playarr_model::Sensitive;
    use std::sync::Arc;

    fn user(username: &str, password: &str, disabled: bool) -> User {
        User {
            id: Uuid::new_v4(),
            username: username.to_string(),
            display_name: username.to_string(),
            email: None,
            password_hash: Sensitive::new(hash_password(password)),
            policy_id: Uuid::new_v4(),
            created_at: Utc::now(),
            disabled,
            preferred_audio_language: playarr_model::DEFAULT_PREFERRED_AUDIO_LANGUAGE.to_string(),
        }
    }

    fn device() -> Device {
        Device {
            id: Uuid::new_v4(),
            user_id: Uuid::nil(),
            name: "test device".to_string(),
            platform: ClientPlatform::Web,
            client_version: "1.0.0".to_string(),
            last_seen_at: None,
            trusted: false,
        }
    }

    fn sessions() -> RefreshTokenService {
        let jwt = Arc::new(JwtIssuer::new(
            b"test-secret-key-at-least-32-bytes!!",
            "playarr",
            Duration::minutes(15),
        ));
        let devices: Arc<dyn DeviceRepo> = Arc::new(FakeDeviceRepo::default());
        let store = Arc::new(InMemoryRefreshTokenStore::new());
        RefreshTokenService::new(store, devices, jwt, Duration::days(30))
    }

    fn ctx(source_ip: IpAddr) -> LoginContext<'static> {
        LoginContext {
            source_ip,
            credentials: None,
            pin: None,
            device: device(),
            now: Utc::now(),
        }
    }

    #[tokio::test]
    async fn trusted_network_auto_logs_in_matching_source_ip() {
        let directory = FakeUserDirectory::default();
        let auto_user = user("household", "unused", false);
        let auto_user_id = auto_user.id;
        directory.insert(auto_user);

        let mode = AuthMode::TrustedNetwork {
            allowlist: vec![TrustedNetwork {
                network: "10.0.0.0/8".parse().unwrap(),
                auto_login_user_id: auto_user_id,
            }],
            trusted_proxies: Vec::new(),
        };

        let sessions = sessions();
        let outcome = evaluate_login(
            &mode,
            ctx("10.1.2.3".parse().unwrap()),
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await
        .unwrap();

        assert_eq!(outcome.user.id, auto_user_id);
        assert!(!outcome.access_token.is_empty());
    }

    #[tokio::test]
    async fn trusted_network_denies_source_ip_outside_allowlist() {
        let directory = FakeUserDirectory::default();
        let mode = AuthMode::TrustedNetwork {
            allowlist: vec![TrustedNetwork {
                network: "10.0.0.0/8".parse().unwrap(),
                auto_login_user_id: Uuid::new_v4(),
            }],
            trusted_proxies: Vec::new(),
        };

        let sessions = sessions();
        let result = evaluate_login(
            &mode,
            ctx("203.0.113.5".parse().unwrap()),
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await;

        assert!(matches!(result, Err(LoginError::UntrustedNetwork)));
    }

    #[tokio::test]
    async fn managed_profile_accepts_correct_pin_and_rejects_wrong_one() {
        let directory = FakeUserDirectory::default();
        let profile = user("kid-profile", "4821", false);
        let profile_id = profile.id;
        directory.insert(profile);
        let sessions = sessions();

        let mut good_ctx = ctx("127.0.0.1".parse().unwrap());
        good_ctx.pin = Some(PinAttempt {
            profile_user_id: profile_id,
            pin: "4821",
        });
        let ok = evaluate_login(
            &AuthMode::ManagedProfiles,
            good_ctx,
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await
        .unwrap();
        assert_eq!(ok.user.id, profile_id);

        let mut bad_ctx = ctx("127.0.0.1".parse().unwrap());
        bad_ctx.pin = Some(PinAttempt {
            profile_user_id: profile_id,
            pin: "0000",
        });
        let err = evaluate_login(
            &AuthMode::ManagedProfiles,
            bad_ctx,
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await;
        assert!(matches!(err, Err(LoginError::InvalidPin)));
    }

    #[tokio::test]
    async fn managed_profile_requires_a_pin() {
        let directory = FakeUserDirectory::default();
        let sessions = sessions();
        let result = evaluate_login(
            &AuthMode::ManagedProfiles,
            ctx("127.0.0.1".parse().unwrap()),
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await;
        assert!(matches!(result, Err(LoginError::PinRequired)));
    }

    #[tokio::test]
    async fn full_account_accepts_correct_password_and_rejects_wrong_one() {
        let directory = FakeUserDirectory::default();
        directory.insert(user("alice", "correct horse battery staple", false));
        let sessions = sessions();

        let mut good_ctx = ctx("198.51.100.1".parse().unwrap());
        good_ctx.credentials = Some(Credentials {
            username: "alice",
            password: "correct horse battery staple",
        });
        let ok = evaluate_login(
            &AuthMode::FullAccount,
            good_ctx,
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await
        .unwrap();
        assert_eq!(ok.user.username, "alice");
        assert_eq!(ok.session.user_id, ok.user.id);
        assert_ne!(ok.session.device_id, Uuid::nil());

        let mut bad_ctx = ctx("198.51.100.1".parse().unwrap());
        bad_ctx.credentials = Some(Credentials {
            username: "alice",
            password: "wrong password",
        });
        let err = evaluate_login(
            &AuthMode::FullAccount,
            bad_ctx,
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await;
        assert!(matches!(err, Err(LoginError::InvalidCredentials)));
    }

    #[tokio::test]
    async fn full_account_rejects_unknown_username_without_leaking_which_part_was_wrong() {
        let directory = FakeUserDirectory::default();
        let sessions = sessions();
        let mut c = ctx("198.51.100.1".parse().unwrap());
        c.credentials = Some(Credentials {
            username: "ghost",
            password: "whatever",
        });
        let err = evaluate_login(
            &AuthMode::FullAccount,
            c,
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await;
        assert!(matches!(err, Err(LoginError::InvalidCredentials)));
    }

    #[tokio::test]
    async fn disabled_account_is_denied_even_with_correct_password() {
        let directory = FakeUserDirectory::default();
        directory.insert(user("suspended", "hunter2", true));
        let sessions = sessions();
        let mut c = ctx("198.51.100.1".parse().unwrap());
        c.credentials = Some(Credentials {
            username: "suspended",
            password: "hunter2",
        });
        let err = evaluate_login(
            &AuthMode::FullAccount,
            c,
            &directory,
            &Argon2PasswordVerifier,
            &sessions,
            Duration::days(30),
        )
        .await;
        assert!(matches!(err, Err(LoginError::AccountDisabled)));
    }

    #[tokio::test]
    async fn in_memory_user_directory_finds_by_id_and_username() {
        let directory = InMemoryUserDirectory::new();
        let alice = user("alice", "hunter2", false);
        let alice_id = alice.id;
        directory.insert(alice);

        assert_eq!(
            directory.find_by_id(alice_id).await.unwrap().map(|u| u.id),
            Some(alice_id)
        );
        assert_eq!(
            directory
                .find_by_username("alice")
                .await
                .unwrap()
                .map(|u| u.id),
            Some(alice_id)
        );
        assert!(directory
            .find_by_id(Uuid::new_v4())
            .await
            .unwrap()
            .is_none());
        assert!(directory.find_by_username("ghost").await.unwrap().is_none());
    }

    #[test]
    fn resolve_trusted_client_ip_handles_proxies_ipv4_mapped_and_malformed_headers() {
        let proxies: Vec<IpNet> = vec![
            "127.0.0.1/32".parse().unwrap(),
            "10.0.0.0/8".parse().unwrap(),
        ];

        // Direct request normalises IPv4-mapped IPv6 to IPv4.
        let direct =
            resolve_trusted_client_ip("::ffff:192.168.1.42".parse().unwrap(), &[], &[], &[], &[])
                .unwrap();
        assert_eq!(direct, "192.168.1.42".parse::<IpAddr>().unwrap());

        // Forwarded header from untrusted peer fails closed.
        assert!(matches!(
            resolve_trusted_client_ip(
                "192.168.1.50".parse().unwrap(),
                &proxies,
                &["192.168.1.10"],
                &[],
                &[],
            ),
            Err(LoginError::UntrustedNetwork)
        ));

        // RFC 7239 Forwarded with port and IPv6 brackets from trusted proxy.
        let from_fwd = resolve_trusted_client_ip(
            "127.0.0.1".parse().unwrap(),
            &proxies,
            &[],
            &["for=\"[2001:db8::5]:443\", for=10.1.2.3"],
            &[],
        )
        .unwrap();
        assert_eq!(from_fwd, "2001:db8::5".parse::<IpAddr>().unwrap());

        // Single-IP header from trusted proxy works; malformed or conflicting fails closed.
        let from_single = resolve_trusted_client_ip(
            "127.0.0.1".parse().unwrap(),
            &proxies,
            &[],
            &[],
            &["203.0.113.25"],
        )
        .unwrap();
        assert_eq!(from_single, "203.0.113.25".parse::<IpAddr>().unwrap());
        assert!(matches!(
            resolve_trusted_client_ip(
                "127.0.0.1".parse().unwrap(),
                &proxies,
                &["not-an-ip"],
                &[],
                &[],
            ),
            Err(LoginError::UntrustedNetwork)
        ));
        assert!(matches!(
            resolve_trusted_client_ip(
                "127.0.0.1".parse().unwrap(),
                &proxies,
                &[],
                &[],
                &["192.168.1.1", "203.0.113.25"],
            ),
            Err(LoginError::UntrustedNetwork)
        ));
    }

    #[tokio::test]
    async fn unknown_username_still_runs_password_verifier_against_dummy_hash() {
        use std::sync::atomic::{AtomicUsize, Ordering};

        struct CountingVerifier {
            calls: AtomicUsize,
            saw_argon2_hash: std::sync::Mutex<bool>,
        }

        #[async_trait]
        impl PasswordVerifier for CountingVerifier {
            fn verify(&self, _candidate: &str, phc_hash: &str) -> bool {
                self.calls.fetch_add(1, Ordering::SeqCst);
                if phc_hash.starts_with("$argon2") {
                    *self.saw_argon2_hash.lock().unwrap() = true;
                }
                false
            }
        }

        let directory = FakeUserDirectory::default();
        let sessions = sessions();
        let verifier = CountingVerifier {
            calls: AtomicUsize::new(0),
            saw_argon2_hash: std::sync::Mutex::new(false),
        };
        let mut c = ctx("198.51.100.1".parse().unwrap());
        c.credentials = Some(Credentials {
            username: "nonexistent-user",
            password: "wrong-password",
        });

        let err = evaluate_login(
            &AuthMode::FullAccount,
            c,
            &directory,
            &verifier,
            &sessions,
            Duration::days(30),
        )
        .await;
        assert!(matches!(err, Err(LoginError::InvalidCredentials)));
        assert_eq!(
            verifier.calls.load(Ordering::SeqCst),
            1,
            "unknown username must still invoke the password verifier against a dummy hash"
        );
        assert!(
            *verifier.saw_argon2_hash.lock().unwrap(),
            "dummy hash passed to verifier must be a valid Argon2 PHC string"
        );
    }

    #[tokio::test(flavor = "current_thread")]
    async fn argon2_verify_async_offloads_off_async_worker_and_checks_passwords() {
        let hash = hash_password("correct-horse");
        let verifier = Argon2PasswordVerifier;

        // Spawn an async verification while concurrently advancing a yielded
        // task on the single-threaded runtime; if Argon2 ran inline on the
        // executor thread, the sibling task could not run concurrently while
        // the verification is in flight.
        let verify_ok = tokio::spawn({
            let hash = hash.clone();
            async move {
                Argon2PasswordVerifier
                    .verify_async("correct-horse", &hash)
                    .await
            }
        });
        let tick = tokio::spawn(async {
            tokio::task::yield_now().await;
            42_u32
        });

        assert_eq!(tick.await.unwrap(), 42);
        assert!(verify_ok.await.unwrap());
        assert!(!verifier.verify_async("wrong-horse", &hash).await);
    }
}
