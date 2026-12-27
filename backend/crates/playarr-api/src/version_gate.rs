//! Version-enforcement middleware: reads the `X-Playarr-Client-Platform`
//! and `X-Playarr-Client-Version` headers a client sends on every
//! request, and rejects requests from a client build older than that
//! platform's configured floor with `426 Upgrade Required`, loaded from
//! `backend/config/client-compatibility.toml`.
//!
//! Missing headers, unknown or unconfigured platforms, and unparseable dev
//! version strings pass so browsers, health probes, and local builds are
//! never unexpectedly blocked. System version and health endpoints bypass
//! the gate so outdated clients can always inspect `/api/system/version`.

use std::future::Future;
use std::pin::Pin;
use std::sync::Arc;
use std::task::{Context, Poll};

use axum::body::Body;
use axum::http::{HeaderMap, HeaderValue, Request, Response, StatusCode};
use serde::Deserialize;
use tower::{Layer, Service};

pub const CLIENT_PLATFORM_HEADER: &str = "x-playarr-client-platform";
pub const CLIENT_VERSION_HEADER: &str = "x-playarr-client-version";

/// Mirrors `backend/config/client-compatibility.toml`'s schema. Android
/// platforms gate on an integer `versionCode` (Android's own monotonic
/// build counter); every other platform gates on a semver-shaped version
/// string — hence the two-variant [`ClientEntry`] rather than one shape
/// forced onto both.
#[derive(Debug, Clone, Deserialize)]
pub struct ClientCompatibilityTable {
    pub server: ServerSection,
    #[serde(rename = "android-mobile")]
    pub android_mobile: Option<ClientEntry>,
    #[serde(rename = "android-tv")]
    pub android_tv: Option<ClientEntry>,
    pub ios: Option<ClientEntry>,
    pub web: Option<ClientEntry>,
    #[serde(rename = "tv-webos")]
    pub tv_webos: Option<ClientEntry>,
    #[serde(rename = "tv-tizen")]
    pub tv_tizen: Option<ClientEntry>,
    #[serde(rename = "tv-vidaa")]
    pub tv_vidaa: Option<ClientEntry>,
    pub cast: Option<ClientEntry>,
    #[serde(rename = "tv-fire")]
    pub tv_fire: Option<ClientEntry>,
    pub xbox: Option<ClientEntry>,
    #[serde(rename = "harmony-mobile")]
    pub harmony_mobile: Option<ClientEntry>,
    #[serde(rename = "harmony-tv")]
    pub harmony_tv: Option<ClientEntry>,
    pub roku: Option<ClientEntry>,
    #[serde(rename = "linux-phone")]
    pub linux_phone: Option<ClientEntry>,
    pub sailfish: Option<ClientEntry>,
    #[serde(rename = "tizen-native")]
    pub tizen_native: Option<ClientEntry>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ServerSection {
    pub version: String,
    #[serde(rename = "apiVersion")]
    pub api_version: String,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(untagged)]
pub enum ClientEntry {
    VersionCode {
        #[serde(rename = "latestVersionCode")]
        latest_version_code: i64,
        #[serde(rename = "minSupportedVersionCode")]
        min_supported_version_code: i64,
        #[serde(rename = "deprecatedBelowVersionCode")]
        deprecated_below_version_code: Option<i64>,
        sunset: Option<String>,
    },
    Semver {
        #[serde(rename = "latestVersion")]
        latest_version: String,
        #[serde(rename = "minSupported")]
        min_supported: String,
        #[serde(rename = "deprecatedBelow")]
        deprecated_below: Option<String>,
        sunset: Option<String>,
    },
}

#[derive(Debug, thiserror::Error)]
pub enum ClientCompatibilityError {
    #[error("failed to parse client-compatibility.toml: {0}")]
    Parse(#[from] toml::de::Error),
}

impl ClientCompatibilityTable {
    pub fn from_toml_str(raw: &str) -> Result<Self, ClientCompatibilityError> {
        Ok(toml::from_str(raw)?)
    }

    pub fn entry_for_platform(&self, platform: &str) -> Option<&ClientEntry> {
        match platform {
            "android-mobile" => self.android_mobile.as_ref(),
            "android-tv" => self.android_tv.as_ref(),
            "ios" => self.ios.as_ref(),
            "web" => self.web.as_ref(),
            "tv-webos" => self.tv_webos.as_ref(),
            "tv-tizen" => self.tv_tizen.as_ref(),
            "tv-vidaa" => self.tv_vidaa.as_ref(),
            "cast" => self.cast.as_ref(),
            "tv-fire" => self.tv_fire.as_ref(),
            "xbox" => self.xbox.as_ref(),
            "harmony-mobile" => self.harmony_mobile.as_ref(),
            "harmony-tv" => self.harmony_tv.as_ref(),
            "roku" => self.roku.as_ref(),
            "linux-phone" => self.linux_phone.as_ref(),
            "sailfish" => self.sailfish.as_ref(),
            "tizen-native" => self.tizen_native.as_ref(),
            _ => None,
        }
    }
}

#[derive(Debug, PartialEq, Eq)]
enum VersionGateDecision {
    Pass,
    Reject { minimum_version: String },
}

#[derive(Debug, PartialEq, Eq)]
struct ParsedSemver {
    major: u64,
    minor: u64,
    patch: u64,
    is_prerelease: bool,
}

fn parse_semver(raw: &str) -> Option<ParsedSemver> {
    let trimmed = raw.trim().strip_prefix('v').unwrap_or(raw.trim());
    if trimmed.is_empty() {
        return None;
    }
    let without_build = trimmed.split('+').next().unwrap_or(trimmed);
    let (core, is_prerelease) = match without_build.split_once('-') {
        Some((core, pre)) => (core, !pre.is_empty()),
        None => (without_build, false),
    };
    let mut parts = core.split('.');
    let major = parts.next()?.parse::<u64>().ok()?;
    let minor = parts.next()?.parse::<u64>().ok()?;
    let patch = match parts.next() {
        Some(p) => p.parse::<u64>().ok()?,
        None => 0,
    };
    if parts.next().is_some() {
        return None;
    }
    Some(ParsedSemver {
        major,
        minor,
        patch,
        is_prerelease,
    })
}

fn semver_below_floor(client: &ParsedSemver, floor: &ParsedSemver) -> bool {
    match (client.major, client.minor, client.patch).cmp(&(floor.major, floor.minor, floor.patch)) {
        std::cmp::Ordering::Less => true,
        std::cmp::Ordering::Greater => false,
        std::cmp::Ordering::Equal => client.is_prerelease && !floor.is_prerelease,
    }
}

fn is_bypass_path(path: &str) -> bool {
    matches!(
        path,
        "/api/system/version" | "/healthz" | "/readyz" | "/metrics"
    )
}

/// Evaluates the configured minimum client version floor for the request's
/// platform and version headers. Missing headers, unknown/unconfigured
/// platforms, and unparseable version strings pass.
fn evaluate(table: &ClientCompatibilityTable, headers: &HeaderMap) -> VersionGateDecision {
    let Some(platform) = headers
        .get(CLIENT_PLATFORM_HEADER)
        .and_then(|v| v.to_str().ok())
        .map(str::trim)
        .filter(|s| !s.is_empty())
    else {
        return VersionGateDecision::Pass;
    };
    let Some(client_version) = headers
        .get(CLIENT_VERSION_HEADER)
        .and_then(|v| v.to_str().ok())
        .map(str::trim)
        .filter(|s| !s.is_empty())
    else {
        return VersionGateDecision::Pass;
    };
    let platform_lc = platform.to_ascii_lowercase();
    let Some(entry) = table.entry_for_platform(&platform_lc) else {
        return VersionGateDecision::Pass;
    };

    match entry {
        ClientEntry::VersionCode {
            min_supported_version_code,
            ..
        } => {
            let Ok(code) = client_version.parse::<i64>() else {
                return VersionGateDecision::Pass;
            };
            if code < *min_supported_version_code {
                VersionGateDecision::Reject {
                    minimum_version: min_supported_version_code.to_string(),
                }
            } else {
                VersionGateDecision::Pass
            }
        }
        ClientEntry::Semver { min_supported, .. } => {
            let (Some(client_sv), Some(floor_sv)) =
                (parse_semver(client_version), parse_semver(min_supported))
            else {
                return VersionGateDecision::Pass;
            };
            if semver_below_floor(&client_sv, &floor_sv) {
                VersionGateDecision::Reject {
                    minimum_version: min_supported.clone(),
                }
            } else {
                VersionGateDecision::Pass
            }
        }
    }
}

fn upgrade_required_response(minimum_version: &str) -> Response<Body> {
    let body = serde_json::json!({
        "error": "client_upgrade_required",
        "minimum_version": minimum_version,
    })
    .to_string();

    let mut response = Response::new(Body::from(body));
    *response.status_mut() = StatusCode::UPGRADE_REQUIRED;
    response.headers_mut().insert(
        axum::http::header::CONTENT_TYPE,
        HeaderValue::from_static("application/json"),
    );
    // RFC 7231 §6.5.15 requires a 426 response to carry an `Upgrade`
    // header naming what the client should upgrade to; we repurpose that
    // exact mechanism for "upgrade your app build" rather than a
    // protocol-level upgrade (HTTP/WebSocket), since it's the header RFC
    // 426 responses are specified to carry.
    if let Ok(value) = HeaderValue::from_str(&format!("playarr-client/{minimum_version}")) {
        response
            .headers_mut()
            .insert(axum::http::header::UPGRADE, value);
    }
    response
}

#[derive(Clone)]
pub struct VersionGateLayer {
    table: Arc<ClientCompatibilityTable>,
}

impl VersionGateLayer {
    pub fn new(table: ClientCompatibilityTable) -> Self {
        Self {
            table: Arc::new(table),
        }
    }
}

impl<S> Layer<S> for VersionGateLayer {
    type Service = VersionGateService<S>;

    fn layer(&self, inner: S) -> Self::Service {
        VersionGateService {
            inner,
            table: self.table.clone(),
        }
    }
}

#[derive(Clone)]
pub struct VersionGateService<S> {
    inner: S,
    table: Arc<ClientCompatibilityTable>,
}

impl<S> Service<Request<Body>> for VersionGateService<S>
where
    S: Service<Request<Body>, Response = Response<Body>> + Clone + Send + 'static,
    S::Future: Send + 'static,
{
    type Response = S::Response;
    type Error = S::Error;
    type Future = Pin<Box<dyn Future<Output = Result<Self::Response, Self::Error>> + Send>>;

    fn poll_ready(&mut self, cx: &mut Context<'_>) -> Poll<Result<(), Self::Error>> {
        self.inner.poll_ready(cx)
    }

    fn call(&mut self, request: Request<Body>) -> Self::Future {
        let table = self.table.clone();
        // tower::Service::call requires `&mut self` but returns a future
        // that must not borrow `self` — clone the inner service (Axum
        // services are cheaply `Clone`, typically an `Arc` handle
        // underneath) and move the clone into the async block instead.
        let mut inner = self.inner.clone();

        Box::pin(async move {
            if is_bypass_path(request.uri().path()) {
                return inner.call(request).await;
            }
            match evaluate(&table, request.headers()) {
                VersionGateDecision::Pass => inner.call(request).await,
                VersionGateDecision::Reject { minimum_version } => {
                    Ok(upgrade_required_response(&minimum_version))
                }
            }
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const SAMPLE_TOML: &str = r#"
[server]
version = "1.4.0"
apiVersion = "1"

[android-mobile]
latestVersionCode = 140
minSupportedVersionCode = 120
deprecatedBelowVersionCode = 130
sunset = "2026-12-01"

[web]
latestVersion = "1.4.0"
minSupported = "1.2.0"
deprecatedBelow = "1.3.0"
"#;

    #[test]
    fn parses_mixed_version_code_and_semver_sections() {
        let table = ClientCompatibilityTable::from_toml_str(SAMPLE_TOML).unwrap();
        assert_eq!(table.server.version, "1.4.0");

        match table.android_mobile.unwrap() {
            ClientEntry::VersionCode {
                latest_version_code,
                min_supported_version_code,
                ..
            } => {
                assert_eq!(latest_version_code, 140);
                assert_eq!(min_supported_version_code, 120);
            }
            ClientEntry::Semver { .. } => panic!("expected VersionCode variant for android-mobile"),
        }

        match table.web.unwrap() {
            ClientEntry::Semver { latest_version, .. } => assert_eq!(latest_version, "1.4.0"),
            ClientEntry::VersionCode { .. } => panic!("expected Semver variant for web"),
        }

        assert!(table.ios.is_none());
    }

    /// The checked-in config file has to actually parse against the
    /// struct it's documented to match — this is the test that would
    /// break if the two drifted apart.
    #[test]
    fn shipped_client_compatibility_toml_parses() {
        let raw = include_str!("../../../config/client-compatibility.toml");
        let table = ClientCompatibilityTable::from_toml_str(raw).unwrap();
        // The served server version is the release version: keep it equal to the workspace version.
        assert_eq!(table.server.version, env!("CARGO_PKG_VERSION"));
        assert!(table.android_mobile.is_some());
        assert!(table.android_tv.is_some());
        assert!(table.ios.is_some());
        assert!(table.web.is_some());
        assert!(table.tv_webos.is_some());
        assert!(table.tv_tizen.is_some());
        assert!(table.tv_vidaa.is_some());
        assert!(table.cast.is_some());
        assert!(table.tv_fire.is_some());
        assert!(table.xbox.is_some());
        assert!(table.harmony_mobile.is_some());
        assert!(table.harmony_tv.is_some());
        assert!(table.roku.is_some());
        assert!(table.linux_phone.is_some());
        assert!(table.sailfish.is_some());
        assert!(table.tizen_native.is_some());
    }

    /// Release packages are stamped with the server's own version, so a semver platform whose floor is above it
    /// locks every shipped build out with 426.
    #[test]
    fn shipped_floors_admit_the_current_release() {
        let raw = include_str!("../../../config/client-compatibility.toml");
        let table = ClientCompatibilityTable::from_toml_str(raw).unwrap();
        for platform in [
            "ios",
            "web",
            "tv-webos",
            "tv-tizen",
            "tv-vidaa",
            "cast",
            "tv-fire",
            "xbox",
            "harmony-mobile",
            "harmony-tv",
            "roku",
            "linux-phone",
            "sailfish",
            "tizen-native",
        ] {
            assert!(table.entry_for_platform(platform).is_some(), "{platform}");
            assert_eq!(
                evaluate(
                    &table,
                    &headers_with(Some(platform), Some(table.server.version.as_str()))
                ),
                VersionGateDecision::Pass,
                "{platform}"
            );
        }
    }

    fn headers_with(platform: Option<&str>, version: Option<&str>) -> HeaderMap {
        let mut headers = HeaderMap::new();
        if let Some(p) = platform {
            headers.insert(CLIENT_PLATFORM_HEADER, HeaderValue::from_str(p).unwrap());
        }
        if let Some(v) = version {
            headers.insert(CLIENT_VERSION_HEADER, HeaderValue::from_str(v).unwrap());
        }
        headers
    }

    #[test]
    fn enforces_semver_and_version_code_floors_and_allows_missing_or_unknown() {
        let table = ClientCompatibilityTable::from_toml_str(SAMPLE_TOML).unwrap();

        // Android versionCode floor: 120
        assert_eq!(
            evaluate(&table, &headers_with(Some("android-mobile"), Some("119"))),
            VersionGateDecision::Reject {
                minimum_version: "120".to_string()
            }
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("android-mobile"), Some("120"))),
            VersionGateDecision::Pass
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("android-mobile"), Some("3000"))),
            VersionGateDecision::Pass
        );

        // Web semver floor: 1.2.0
        assert_eq!(
            evaluate(&table, &headers_with(Some("web"), Some("1.1.9"))),
            VersionGateDecision::Reject {
                minimum_version: "1.2.0".to_string()
            }
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("web"), Some("1.2.0-beta.1"))),
            VersionGateDecision::Reject {
                minimum_version: "1.2.0".to_string()
            }
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("web"), Some("1.2.0"))),
            VersionGateDecision::Pass
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("web"), Some("v1.4.0+build1"))),
            VersionGateDecision::Pass
        );

        // Missing headers, unknown platform, unconfigured platform, and dev strings pass.
        assert_eq!(
            evaluate(&table, &headers_with(None, None)),
            VersionGateDecision::Pass
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("web"), None)),
            VersionGateDecision::Pass
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("ios"), Some("0.1.0"))),
            VersionGateDecision::Pass
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("unknown-client"), Some("0.0.1"))),
            VersionGateDecision::Pass
        );
        assert_eq!(
            evaluate(&table, &headers_with(Some("web"), Some("dev"))),
            VersionGateDecision::Pass
        );
    }

    /// The shipped floors must let every client that exists today through.
    /// Versions are what the clients put in `X-Playarr-Client-Version`: the
    /// version that the release workflows stamp, and the unstamped default.
    #[test]
    fn shipped_floors_accept_the_versions_that_clients_send() {
        let raw = include_str!("../../../config/client-compatibility.toml");
        let table = ClientCompatibilityTable::from_toml_str(raw).unwrap();
        for (platform, versions) in [
            // Android sends its versionName, which the versionCode gate ignores.
            ("android-mobile", &["0.3.0"][..]),
            ("android-tv", &["0.3.0"]),
            // Apple TV and macOS identify as `ios` too.
            ("ios", &["0.3.0", "0.1.0", "1.0.0"]),
            ("web", &["0.1.0"]),
            ("tv-webos", &["0.3.0", "0.1.0"]),
            ("tv-tizen", &["0.3.0", "0.1.0"]),
            ("tv-vidaa", &["0.1.0"]),
            ("cast", &["0.1.0"]),
            ("tv-fire", &["0.3.0", "0.1.0"]),
            ("xbox", &["0.3.0", "0.1.0"]),
            ("harmony-mobile", &["0.3.0", "0.1.0"]),
            ("harmony-tv", &["0.3.0", "0.1.0"]),
            ("roku", &["0.3.0", "0.1.0"]),
            ("sailfish", &["0.1.0"]),
        ] {
            assert!(table.entry_for_platform(platform).is_some(), "{platform}");
            for version in versions {
                assert_eq!(
                    evaluate(&table, &headers_with(Some(platform), Some(version))),
                    VersionGateDecision::Pass,
                    "{platform} {version} must not be rejected"
                );
            }
        }
    }

    #[tokio::test]
    async fn middleware_returns_426_below_floor_and_bypasses_system_version() {
        use axum::{routing::get, Router};
        use tower::ServiceExt;

        let table = ClientCompatibilityTable::from_toml_str(SAMPLE_TOML).unwrap();
        let app = Router::new()
            .route("/api/v1/catalog", get(|| async { StatusCode::OK }))
            .route("/api/system/version", get(|| async { StatusCode::OK }))
            .layer(VersionGateLayer::new(table));

        // Below floor -> 426 with Upgrade header and JSON payload.
        let rejected = app
            .clone()
            .oneshot(
                Request::builder()
                    .uri("/api/v1/catalog")
                    .header(CLIENT_PLATFORM_HEADER, "web")
                    .header(CLIENT_VERSION_HEADER, "0.9.0")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(rejected.status(), StatusCode::UPGRADE_REQUIRED);
        assert_eq!(
            rejected.headers().get(axum::http::header::UPGRADE).unwrap(),
            "playarr-client/1.2.0"
        );
        let bytes = axum::body::to_bytes(rejected.into_body(), usize::MAX)
            .await
            .unwrap();
        let json: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
        assert_eq!(json["error"], "client_upgrade_required");
        assert_eq!(json["minimum_version"], "1.2.0");

        // /api/system/version always passes even for outdated clients.
        let bypass = app
            .clone()
            .oneshot(
                Request::builder()
                    .uri("/api/system/version")
                    .header(CLIENT_PLATFORM_HEADER, "web")
                    .header(CLIENT_VERSION_HEADER, "0.9.0")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(bypass.status(), StatusCode::OK);

        // Meeting floor -> 200.
        let ok = app
            .oneshot(
                Request::builder()
                    .uri("/api/v1/catalog")
                    .header(CLIENT_PLATFORM_HEADER, "android-mobile")
                    .header(CLIENT_VERSION_HEADER, "120")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(ok.status(), StatusCode::OK);
    }
}
