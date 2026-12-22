import * as QRCode from "qrcode/lib/core/qrcode.js";
import { isAppRequest } from "./appSignal.js";
import { handleRelayRequest, runCleanup } from "./relay.js";

// Every client download is served from GitHub Releases only: the single
// all-platform release (tag vX.Y.Z, .github/workflows/release.yml) or, for
// Android and the server, a per-platform one (android-v*, backend-v*). The
// stable /downloads/... paths resolve the newest stable release that carries
// the asset and redirect to it (small JSON manifests are proxied); versioned
// paths redirect to the vX.Y.Z release when it has the asset and to the
// per-platform tag otherwise. A path with no published asset is a 404.
const DEFAULT_RELEASES_REPO = "PlayarrApp/playarr";

function releasesRepo(env) {
  return typeof env?.RELEASES_REPO === "string" && env.RELEASES_REPO.trim()
    ? env.RELEASES_REPO.trim()
    : DEFAULT_RELEASES_REPO;
}

function releasesBaseUrl(repo) {
  return `https://github.com/${repo}/releases`;
}

function releasesApiUrl(repo) {
  return `https://api.github.com/repos/${repo}/releases?per_page=50`;
}

const CSP_REPORT_ONLY = [
  "default-src 'self'",
  "script-src 'self' https://www.gstatic.com https://apis.google.com",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: http: https:",
  "media-src 'self' blob: http: https:",
  "font-src 'self' data:",
  "connect-src 'self' http: https: ws: wss:",
  "worker-src 'self' blob:",
  "frame-ancestors 'none'",
  "base-uri 'self'",
  "object-src 'none'",
].join("; ");

function withSecurityHeaders(response, requestUrl) {
  const headers = new Headers(response.headers);
  if (!headers.has("X-Content-Type-Options")) {
    headers.set("X-Content-Type-Options", "nosniff");
  }
  if (!headers.has("Referrer-Policy")) {
    headers.set("Referrer-Policy", "no-referrer");
  }
  if (
    requestUrl.protocol === "https:" &&
    requestUrl.hostname === "playarr.app" &&
    !headers.has("Strict-Transport-Security")
  ) {
    headers.set("Strict-Transport-Security", "max-age=31536000; includeSubDomains");
  }
  const contentType = (headers.get("Content-Type") ?? "").toLowerCase();
  if (contentType.startsWith("text/html")) {
    const isStorybook =
      requestUrl.pathname === "/storybook" || requestUrl.pathname.startsWith("/storybook/");
    if (!headers.has("X-Frame-Options")) {
      headers.set("X-Frame-Options", isStorybook ? "SAMEORIGIN" : "DENY");
    }
    if (!headers.has("Content-Security-Policy")) {
      headers.set(
        "Content-Security-Policy",
        isStorybook ? "frame-ancestors 'self'" : "frame-ancestors 'none'"
      );
    }
    if (!isStorybook && !headers.has("Content-Security-Policy-Report-Only")) {
      headers.set("Content-Security-Policy-Report-Only", CSP_REPORT_ONLY);
    }
  }
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

class UpstreamReleaseError extends Error {
  constructor(message) {
    super(message);
    this.name = "UpstreamReleaseError";
  }
}

// Stable TV package paths and their versioned asset names in a vX.Y.Z release.
const LATEST_TV_DOWNLOADS = new Map([
  ["/downloads/roku/playarr-roku.zip", (version) => `playarr-roku-${version}.zip`],
  ["/downloads/webos/playarr-webos.ipk", (version) => `playarr-webos-${version}.ipk`],
  ["/downloads/tizen/playarr-tizen.wgt", (version) => `playarr-tizen-${version}.wgt`],
]);

const LATEST_ANDROID_DOWNLOADS = new Map([
  ["/downloads/android/playarr-android.apk", "playarr-android.apk"],
  ["/downloads/android/playarr-android.json", "playarr-android.json"],
]);

const LATEST_SERVER_DOWNLOAD =
  /^\/downloads\/server\/(latest\.json|playarr-server-linux-(?:amd64|arm64)\.tar\.gz(?:\.sha256)?)$/;

// /downloads/server/playarr-server-<version>-linux-<arch>.tar.gz (and its
// .sha256, plus playarr-server-<version>-SHA256SUMS) is immutable per version.
const VERSIONED_SERVER_DOWNLOAD =
  /^\/downloads\/server\/(playarr-server-(\d+\.\d+\.\d+(?:-[0-9A-Za-z.]+)?)-(?:linux-(?:amd64|arm64)\.tar\.gz(?:\.sha256)?|SHA256SUMS))$/;

const VERSIONED_ANDROID_DOWNLOAD =
  /^\/downloads\/android\/releases\/(\d+\.\d+\.\d+)\/(playarr-android\.apk|SHA256SUMS)$/;

const LINK_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const LINK_CODE_TTL_MS = 5 * 60 * 1000;
const LINK_CLAIM_REDEMPTION_GRACE_MS = 30 * 1000;
const LINK_CODE_POLL_SECONDS = 2;
const LINK_CLIENT_PLATFORMS = new Set([
  "android-mobile",
  "android-tv",
  "ios",
  "web",
  "tv-webos",
  "tv-tizen",
  "tv-vidaa",
  "tv-roku",
  "harmony-tv",
  "harmony-mobile",
  "harmony-phone",
  "roku",
  "linux-phone",
  "sailfish",
  "tizen-native",
  "tv-fire",
  "xbox",
]);

// Marketing routes owned by the playarr-site Worker (service binding SITE). Keep in step with run_worker_first in wrangler.jsonc.
const SITE_PATH_PATTERN =
  /^\/(?:(?:docs|legal|features|faq|apps|integrations|clients)(?:\/.*)?|_site\/.*|robots\.txt|sitemap-[^/]+\.xml)$/;

function isSitePath(pathname) {
  return SITE_PATH_PATTERN.test(pathname);
}

/**
 * The public Storybook (static build under /storybook/, see .github/workflows/web-ci.yml). HTML and index.json are
 * never cached (a deploy must show at once); hashed files under /storybook/assets/ are immutable. A request that would
 * fall through to the SPA fallback (a missing file) is a real 404, never the app's index.html.
 */
async function storybookResponse(url, env, request) {
  if (url.pathname === "/storybook") {
    return new Response(null, { status: 301, headers: { Location: "/storybook/" } });
  }
  // Cloudflare redirects an explicit "*.html" request (307) to the extensionless form; serve the form directly.
  const target = new URL(url);
  if (target.pathname.endsWith("/index.html")) target.pathname = target.pathname.slice(0, -"index.html".length);
  else if (target.pathname.endsWith(".html")) target.pathname = target.pathname.slice(0, -".html".length);
  const response = await env.ASSETS.fetch(new Request(target, request));
  if (response.status >= 300) return response;
  const contentType = response.headers.get("Content-Type") ?? "";
  const isHtml = contentType.startsWith("text/html");
  const hasExtension = /\.[^./]+$/.test(url.pathname);
  if (isHtml && hasExtension && !url.pathname.endsWith(".html")) {
    return new Response("Not found", { status: 404, headers: { "Cache-Control": "no-store" } });
  }
  const headers = new Headers(response.headers);
  if (isHtml || url.pathname.endsWith("/index.json")) headers.set("Cache-Control", "no-cache");
  else if (url.pathname.startsWith("/storybook/assets/")) headers.set("Cache-Control", "public, max-age=31536000, immutable");
  return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
}

function json(body, init = {}) {
  const headers = new Headers(init.headers);
  headers.set("Content-Type", "application/json; charset=utf-8");
  headers.set("Cache-Control", "no-store");
  return new Response(JSON.stringify(body), { ...init, headers });
}

function withLinkCors(response) {
  const headers = new Headers(response.headers);
  headers.set("Access-Control-Allow-Origin", "*");
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

function linkCorsPreflight() {
  return new Response(null, {
    status: 204,
    headers: {
      "Access-Control-Allow-Headers": "Content-Type",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Max-Age": "86400",
    },
  });
}

function randomToken(byteLength = 32) {
  const bytes = crypto.getRandomValues(new Uint8Array(byteLength));
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function randomUserCode() {
  const bytes = crypto.getRandomValues(new Uint8Array(8));
  const compact = Array.from(bytes, (byte) => LINK_CODE_ALPHABET[byte % LINK_CODE_ALPHABET.length]).join("");
  return `${compact.slice(0, 4)}-${compact.slice(4)}`;
}

function normaliseUserCode(value) {
  const compact = String(value ?? "")
    .replace(/[^a-z0-9]/gi, "")
    .toUpperCase();
  return compact.length === 8 ? `${compact.slice(0, 4)}-${compact.slice(4)}` : compact;
}

/**
 * Playarr device-login QR tokens — lockstep with `@playarr-tv/device-auth`
 * `PLAYARR_QR_STYLE` and live `/login/qr` `.device-login-qr`:
 * black modules on white, margin 2, ECC M. Outer rounded white plate
 * (240 / r=18 / 12px edge + soft shadow) is applied by each client chrome;
 * this PNG is only the module field inside that plate (content 216 CSS px,
 * rendered at 2× → 432 px for crisp TV scale).
 */
const PLAYARR_QR_STYLE = {
  tileSize: 240,
  borderPx: 12,
  /** Content-box width of `.device-login-qr` after the 12px white border. */
  contentSize: 216,
  radiusPx: 18,
  marginModules: 2,
  errorCorrectionLevel: "M",
  dark: "#000000ff",
  light: "#ffffffff",
  renderScale: 2,
};

/**
 * Renders the device-link QR as a PNG for platforms whose native UI toolkit
 * can't display SVG (Roku's Poster node only accepts JPEG/PNG/WebP). Matches
 * the module field browsers draw inside `.device-login-qr`. Scoped to
 * `https://playarr.app/link?...` so this can't become a general-purpose QR
 * generator for arbitrary caller-supplied text.
 */
async function linkQrPng(value) {
  if (typeof value !== "string" || !value.startsWith("https://playarr.app/link?")) {
    return json({ error: "invalid_value" }, { status: 400 });
  }
  const width = PLAYARR_QR_STYLE.contentSize * PLAYARR_QR_STYLE.renderScale;
  const qr = QRCode.create(value, {
    errorCorrectionLevel: PLAYARR_QR_STYLE.errorCorrectionLevel,
  });
  const png = await renderQrPng(qr.modules, width, PLAYARR_QR_STYLE.marginModules);
  return new Response(png, {
    headers: {
      "Content-Type": "image/png",
      "Cache-Control": "no-store",
    },
  });
}

function pngCrc32(bytes) {
  let crc = 0xffffffff;
  for (const byte of bytes) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit += 1) {
      crc = (crc >>> 1) ^ (crc & 1 ? 0xedb88320 : 0);
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function writeUint32(bytes, offset, value) {
  new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength).setUint32(offset, value);
}

function pngChunk(type, data = new Uint8Array()) {
  const typeBytes = new TextEncoder().encode(type);
  const chunk = new Uint8Array(12 + data.length);
  writeUint32(chunk, 0, data.length);
  chunk.set(typeBytes, 4);
  chunk.set(data, 8);
  writeUint32(chunk, 8 + data.length, pngCrc32(chunk.subarray(4, 8 + data.length)));
  return chunk;
}

async function renderQrPng(modules, width, margin) {
  const scanlines = new Uint8Array((width + 1) * width);
  const moduleCount = modules.size + margin * 2;
  const scale = Math.floor(width / moduleCount);
  const symbolWidth = modules.size * scale;
  const symbolOffset = Math.floor((width - symbolWidth) / 2);

  scanlines.fill(255);
  for (let y = 0; y < width; y += 1) {
    const rowOffset = y * (width + 1);
    scanlines[rowOffset] = 0;
    const moduleY = Math.floor((y - symbolOffset) / scale);
    if (moduleY < 0 || moduleY >= modules.size) continue;
    for (let x = 0; x < width; x += 1) {
      const moduleX = Math.floor((x - symbolOffset) / scale);
      if (moduleX >= 0 && moduleX < modules.size && modules.get(moduleY, moduleX)) {
        scanlines[rowOffset + x + 1] = 0;
      }
    }
  }

  const compressed = new Uint8Array(
    await new Response(
      new Blob([scanlines]).stream().pipeThrough(new CompressionStream("deflate")),
    ).arrayBuffer(),
  );
  const header = new Uint8Array(13);
  writeUint32(header, 0, width);
  writeUint32(header, 4, width);
  header.set([8, 0, 0, 0, 0], 8);

  const parts = [
    new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    pngChunk("IHDR", header),
    pngChunk("IDAT", compressed),
    pngChunk("IEND"),
  ];
  const png = new Uint8Array(parts.reduce((size, part) => size + part.length, 0));
  let offset = 0;
  for (const part of parts) {
    png.set(part, offset);
    offset += part.length;
  }
  return png;
}

function isHttpUrl(value) {
  if (typeof value !== "string" || value.length > 2048) return false;
  try {
    const url = new URL(value);
    return (
      (url.protocol === "http:" || url.protocol === "https:") &&
      !url.username &&
      !url.password
    );
  } catch {
    return false;
  }
}

function linkObject(env, userCode) {
  const id = env.LINK_SESSIONS.idFromName(normaliseUserCode(userCode));
  return env.LINK_SESSIONS.get(id);
}

async function createLinkSession(request, env) {
  const body = await request.json().catch(() => ({}));
  if (!LINK_CLIENT_PLATFORMS.has(body?.client_platform)) {
    return json({ error: "invalid_request" }, { status: 400 });
  }
  const clientPlatform = body.client_platform;
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const userCode = randomUserCode();
    const deviceSecret = `${userCode.replace("-", "")}.${randomToken()}`;
    const expiresAt = Date.now() + LINK_CODE_TTL_MS;
    const response = await linkObject(env, userCode).fetch("https://link.internal/init", {
      method: "POST",
      body: JSON.stringify({ user_code: userCode, device_secret: deviceSecret, client_platform: clientPlatform, expires_at: expiresAt }),
    });
    if (response.status === 409) continue;
    if (!response.ok) return response;
    return json({
      device_code: deviceSecret,
      user_code: userCode,
      verification_uri: "https://playarr.app/link",
      verification_uri_complete: `https://playarr.app/link?user_code=${encodeURIComponent(userCode)}`,
      expires_in: LINK_CODE_TTL_MS / 1000,
      interval: LINK_CODE_POLL_SECONDS,
    });
  }
  return json({ error: "temporarily_unavailable" }, { status: 503 });
}

async function pollLinkSession(deviceSecret, env) {
  const compactCode = deviceSecret.split(".", 1)[0];
  if (!/^[A-Z2-9]{8}$/.test(compactCode)) return json({ error: "expired_token" }, { status: 404 });
  return linkObject(env, compactCode).fetch(
    `https://link.internal/status?device_secret=${encodeURIComponent(deviceSecret)}`
  );
}

async function inspectLinkSession(userCode, env) {
  const code = normaliseUserCode(userCode);
  if (!/^[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(code)) return json({ error: "not_found" }, { status: 404 });
  return linkObject(env, code).fetch("https://link.internal/inspect");
}

async function authoriseLinkSession(request, env) {
  const body = await request.json().catch(() => null);
  const userCode = normaliseUserCode(body?.user_code);
  if (!body || !/^[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(userCode)) {
    return json({ error: "invalid_request" }, { status: 400 });
  }
  return linkObject(env, userCode).fetch("https://link.internal/authorize", {
    method: "POST",
    body: JSON.stringify({ ...body, user_code: userCode }),
  });
}

export class LinkSession {
  constructor(state) {
    this.state = state;
  }

  async fetch(request) {
    const url = new URL(request.url);
    const current = await this.state.storage.get("session");
    if (url.pathname === "/init" && request.method === "POST") {
      if (current && current.expires_at > Date.now()) return json({ error: "code_collision" }, { status: 409 });
      const session = await request.json();
      await this.state.storage.put("session", session);
      await this.state.storage.setAlarm(session.expires_at);
      return json({ ok: true }, { status: 201 });
    }
    if (!current) return json({ error: "not_found" }, { status: 404 });
    const now = Date.now();
    const isClaimRedemption =
      url.pathname === "/status" &&
      request.method === "GET" &&
      current.claim &&
      now < current.expires_at + LINK_CLAIM_REDEMPTION_GRACE_MS;
    if (current.expires_at <= now && !isClaimRedemption) {
      return json({ error: "not_found" }, { status: 404 });
    }
    if (url.pathname === "/inspect" && request.method === "GET") {
      return json({
        client_platform: current.client_platform,
        expires_at: current.expires_at,
        linked: Boolean(current.claim),
      });
    }
    if (url.pathname === "/authorize" && request.method === "POST") {
      if (current.claim) return json({ error: "already_authorized" }, { status: 409 });
      const claim = await request.json();
      if (
        !isHttpUrl(claim.server_url) ||
        typeof claim.server_device_code !== "string" ||
        claim.server_device_code.length < 16 ||
        claim.server_device_code.length > 512 ||
        !Array.isArray(claim.server_urls) ||
        claim.server_urls.length > 32 ||
        claim.server_urls.some((value) => !isHttpUrl(value))
      ) {
        return json({ error: "invalid_request" }, { status: 400 });
      }
      await this.state.storage.put("session", { ...current, claim });
      await this.state.storage.setAlarm(
        current.expires_at + LINK_CLAIM_REDEMPTION_GRACE_MS
      );
      return json({ linked: true });
    }
    if (url.pathname === "/status" && request.method === "GET") {
      if (url.searchParams.get("device_secret") !== current.device_secret) {
        return json({ error: "expired_token" }, { status: 404 });
      }
      return current.claim
        ? json(current.claim)
        : json({ error: "authorization_pending" }, { status: 202 });
    }
    return json({ error: "not_found" }, { status: 404 });
  }

  async alarm() {
    await this.state.storage.deleteAll();
  }
}

const ANDROID_TAG = /^(?:android-)?v(\d+\.\d+\.\d+)$/;
const SERVER_TAG = /^(?:backend-)?v(\d+\.\d+\.\d+(?:-[0-9A-Za-z.]+)?)$/;
const UNIFIED_TAG = /^v(\d+\.\d+\.\d+)$/;

// The newest stable release whose tag matches `family` and which carries the
// asset `assetFor(version)`. Releases are listed newest first. A release
// listed without its assets (never the case for the GitHub API) is assumed to
// carry it, and the asset is still probed before redirecting. Throws
// `UpstreamReleaseError` when GitHub returns a non-OK status or cannot be
// reached so callers can distinguish upstream outages (502) from missing
// packages (404).
async function latestRelease(repo, family, assetFor) {
  const response = await fetch(releasesApiUrl(repo), {
    headers: { Accept: "application/vnd.github+json", "User-Agent": "playarr-downloads" },
    cf: { cacheTtl: 300, cacheEverything: true },
  });
  if (!response.ok) {
    throw new UpstreamReleaseError(`GitHub releases API returned HTTP ${response.status} for ${repo}`);
  }
  const releases = await response.json();
  if (!Array.isArray(releases)) {
    throw new UpstreamReleaseError(`GitHub releases API returned a non-array payload for ${repo}`);
  }
  for (const release of releases) {
    if (release.draft || release.prerelease || typeof release.tag_name !== "string") continue;
    const match = release.tag_name.match(family);
    if (!match) continue;
    const asset = assetFor(match[1]);
    if (Array.isArray(release.assets) && !release.assets.some((item) => item?.name === asset)) continue;
    return { tag: release.tag_name, asset };
  }
  return undefined;
}

// Returns a download target for a GitHub Releases download path, or undefined
// when the path is not one: either `candidates` (versioned paths: tags tried in
// order) or `resolve` (stable paths: the newest matching release).
function releaseDownload(pathname, repo) {
  const tvAsset = LATEST_TV_DOWNLOADS.get(pathname);
  if (tvAsset) return { resolve: () => latestRelease(repo, UNIFIED_TAG, tvAsset) };
  const androidAsset = LATEST_ANDROID_DOWNLOADS.get(pathname);
  if (androidAsset) return { resolve: () => latestRelease(repo, ANDROID_TAG, () => androidAsset) };
  const androidVersioned = pathname.match(VERSIONED_ANDROID_DOWNLOAD);
  if (androidVersioned) {
    const [, version, asset] = androidVersioned;
    return {
      immutable: true,
      candidates: [`v${version}`, `android-v${version}`].map((tag) => ({ tag, asset })),
    };
  }
  const serverVersioned = pathname.match(VERSIONED_SERVER_DOWNLOAD);
  if (serverVersioned) {
    const [, asset, version] = serverVersioned;
    return {
      immutable: true,
      candidates: [`v${version}`, `backend-v${version}`].map((tag) => ({ tag, asset })),
    };
  }
  const serverLatest = pathname.match(LATEST_SERVER_DOWNLOAD);
  if (serverLatest) {
    const name = serverLatest[1];
    return {
      resolve: () =>
        latestRelease(repo, SERVER_TAG, (version) =>
          name === "latest.json" ? name : name.replace("playarr-server-", `playarr-server-${version}-`)
        ),
    };
  }
  return undefined;
}

// Resolves a GitHub Release response for the path. Returns a 302/200 Response
// on success, a 502 Response when GitHub fails, or undefined only when GitHub
// answered cleanly and no matching release or asset exists.
async function serveReleaseDownload(request, target, repo) {
  let upstreamFailure;
  try {
    const candidates = target.candidates ?? [await target.resolve()].filter(Boolean);
    const cacheControl = target.immutable ? "public, max-age=86400" : "public, max-age=300";
    const baseUrl = releasesBaseUrl(repo);
    for (const { tag, asset } of candidates) {
      const location = `${baseUrl}/download/${tag}/${asset}`;
      // Small JSON manifests are proxied so browsers and the Android updater read
      // them same-origin; everything else is a redirect to the release asset.
      if (asset.endsWith(".json")) {
        const upstream = await fetch(location, { cf: { cacheTtl: 300, cacheEverything: true } });
        if (upstream.status === 404) continue;
        if (!upstream.ok) {
          upstreamFailure = `GitHub release asset ${location} returned HTTP ${upstream.status}`;
          continue;
        }
        return new Response(request.method === "HEAD" ? null : upstream.body, {
          headers: {
            "Content-Type": "application/json; charset=utf-8",
            "Cache-Control": cacheControl,
            "X-Content-Type-Options": "nosniff",
          },
        });
      }
      // Confirm the asset exists without following the redirect to storage.
      const probe = await fetch(location, {
        method: "HEAD",
        redirect: "manual",
        cf: { cacheTtl: 300, cacheEverything: true },
      });
      if (probe.status === 404) continue;
      if (probe.status >= 500 || probe.status === 403 || probe.status === 429) {
        upstreamFailure = `GitHub release probe ${location} returned HTTP ${probe.status}`;
        continue;
      }
      return new Response(null, {
        status: 302,
        headers: { Location: location, "Cache-Control": cacheControl },
      });
    }
    if (upstreamFailure) {
      console.error(`Release download upstream failure: ${upstreamFailure}`);
      return new Response("Upstream release lookup failed.", {
        status: 502,
        headers: { "Cache-Control": "no-store" },
      });
    }
    return undefined;
  } catch (error) {
    console.error("Release download upstream failure:", error);
    return new Response("Upstream release lookup failed.", {
      status: 502,
      headers: { "Cache-Control": "no-store" },
    });
  }
}

async function handleRequest(request, env, url) {
  if (url.pathname.startsWith("/api/relay/")) {
    return handleRelayRequest(request, env);
  }
  if (url.pathname.startsWith("/api/link/")) {
    // CORS is open on every link endpoint. Packaged TV webviews need `code`/`qr`;
    // `session` and `authorize` are also called from the web client that a
    // plain-http Playarr Server serves itself at /tv/ (an http:// page cannot
    // be same-origin with https://playarr.app, and the https page cannot call
    // the http server, so the approval has to run on the server's page and
    // report back here). No credentials are involved: the one-time user code
    // is the secret, exactly as for any non-browser caller.
    const packagedLinkEndpoint =
      url.pathname === "/api/link/code" ||
      url.pathname.startsWith("/api/link/code/") ||
      url.pathname === "/api/link/qr" ||
      url.pathname === "/api/link/session" ||
      url.pathname === "/api/link/authorize";
    if (request.method === "OPTIONS") {
      return packagedLinkEndpoint
        ? linkCorsPreflight()
        : json({ error: "not_found" }, { status: 404 });
    }

    let response;
    if (url.pathname === "/api/link/code" && request.method === "POST") {
      response = await createLinkSession(request, env);
    } else if (url.pathname.startsWith("/api/link/code/") && request.method === "GET") {
      response = await pollLinkSession(
        decodeURIComponent(url.pathname.slice("/api/link/code/".length)),
        env
      );
    } else if (url.pathname === "/api/link/session" && request.method === "GET") {
      response = await inspectLinkSession(url.searchParams.get("user_code"), env);
    } else if (url.pathname === "/api/link/authorize" && request.method === "POST") {
      response = await authoriseLinkSession(request, env);
    } else if (url.pathname === "/api/link/qr" && request.method === "GET") {
      response = await linkQrPng(url.searchParams.get("value"));
    } else {
      response = json({ error: "not_found" }, { status: 404 });
    }
    return packagedLinkEndpoint ? withLinkCors(response) : response;
  }
  if (url.pathname === "/storybook" || url.pathname.startsWith("/storybook/")) {
    return storybookResponse(url, env, request);
  }
  if (url.pathname === "/download" || url.pathname === "/install") {
    return new Response(null, { status: 301, headers: { Location: "/clients" } });
  }
  if (url.pathname === "/") {
    // The marketing site is for signed-out browser visitors only: any app signal (appSignal.js) gets the app.
    const upstream = env.SITE && !isAppRequest(request) ? env.SITE : env.ASSETS;
    const response = await upstream.fetch(request);
    const headers = new Headers(response.headers);
    headers.append("Vary", "Cookie, User-Agent");
    headers.set("Cache-Control", "no-cache");
    return new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers,
    });
  }
  if (env.SITE && isSitePath(url.pathname)) return env.SITE.fetch(request);
  if (url.pathname === "/cast") {
    return new Response(null, {
      status: 301,
      headers: { Location: "/cast/" },
    });
  }
  if (url.pathname === "/cast/") {
    return env.ASSETS.fetch(new Request(new URL("/cast/index.html", url), request));
  }
  if (url.pathname.startsWith("/cast/") && /\.[^./]+$/.test(url.pathname)) {
    const response = await env.ASSETS.fetch(request);
    const contentType = response.headers.get("Content-Type") ?? "";
    if (contentType.startsWith("text/html")) {
      return new Response("Not found", {
        status: 404,
        headers: { "Cache-Control": "no-store" },
      });
    }
    return response;
  }

  const repo = releasesRepo(env);
  const releaseTarget = releaseDownload(url.pathname, repo);
  if (!releaseTarget) return env.ASSETS.fetch(request);

  if (request.method !== "GET" && request.method !== "HEAD") {
    return new Response("Method not allowed", {
      status: 405,
      headers: { Allow: "GET, HEAD" },
    });
  }

  const release = await serveReleaseDownload(request, releaseTarget, repo);
  if (release) return release;
  return new Response("This Playarr client package has not been published yet.", {
    status: 404,
    headers: { "Cache-Control": "no-store" },
  });
}

export default {
  async scheduled(_controller, env, ctx) {
    ctx.waitUntil(runCleanup(env));
  },

  async fetch(request, env) {
    const url = new URL(request.url);
    const response = await handleRequest(request, env, url);
    return withSecurityHeaders(response, url);
  },
};
