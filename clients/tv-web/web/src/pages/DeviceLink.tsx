import { useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { ApiClient, ApiError } from "@playarr-tv/api-client";
import { authorizeDeviceAcrossServers, parseServersParam } from "@playarr-tv/device-auth";
import { normaliseApiBaseUrl, readKnownServers, type KnownServerGroup } from "@playarr-tv/domain";
import {
  useApiBaseUrl,
  useApiClient,
  useAuth,
  usePrimaryApiClient,
} from "../lib/ApiClientProvider";
import { PLAYARR_CLIENT_PLATFORM } from "../lib/clientPlatform";
import { publicIpv4RelayUrl } from "../lib/loginServerUrl";
import { serverHostedEntryUrl } from "../lib/serverHostedEntry";
import { isCompleteDeviceCode, normaliseDeviceCode } from "../lib/deviceCode";
import { authoriseHostedLink, inspectHostedLink } from "../lib/hostedDeviceLink";
import { createLocalNetworkFetch } from "../lib/localNetworkFetch";
import { useDocumentTitle } from "../lib/useDocumentTitle";
import { useLanguage } from "../lib/i18n/LanguageProvider";
import type { TranslationKey } from "../lib/i18n/translations";
import { ProfileAuthLayout } from "../components/ProfileAuthLayout";
import { Button } from "../components/ui";

// Matches `ApiClientProvider.tsx`'s own module-scoped instance: stateless
// (just routes each request through the Local Network Access exemption its
// target address needs), so a second instance here is equivalent, not a
// duplicated cache.
const browserFetch = createLocalNetworkFetch();

function canonicalServerUrl(url: string): string {
  return normaliseApiBaseUrl(publicIpv4RelayUrl(url));
}

function hostLabel(url: string): string {
  try {
    return new URL(url).host;
  } catch {
    return url;
  }
}

/**
 * Splits a link's `servers=` bundle into addresses trusted for the current
 * session (the current `apiBaseUrl` or any address in a remembered peer group
 * that contains `apiBaseUrl`) and untrusted foreign addresses. Never attach a
 * bearer token to an untrusted address.
 */
export function partitionDeviceLinkServers(
  bundledServers: readonly string[],
  currentApiBaseUrl: string,
  knownGroup: KnownServerGroup | undefined
): { trusted: string[]; untrusted: string[] } {
  const current = canonicalServerUrl(currentApiBaseUrl);
  const trustedSet = new Set<string>([current]);
  if (knownGroup) {
    const groupUrls = knownGroup.servers.map((entry) => canonicalServerUrl(entry.url));
    if (knownGroup.lastGoodUrl) {
      groupUrls.push(canonicalServerUrl(knownGroup.lastGoodUrl));
    }
    if (groupUrls.includes(current)) {
      for (const url of groupUrls) trustedSet.add(url);
    }
  }
  const trusted: string[] = [];
  const untrusted: string[] = [];
  for (const url of bundledServers) {
    if (trustedSet.has(canonicalServerUrl(url))) {
      trusted.push(url);
    } else {
      untrusted.push(url);
    }
  }
  return { trusted, untrusted };
}

export function DeviceLinkPage() {
  const { t } = useLanguage();
  useDocumentTitle(t("pages.deviceLink.title"));
  const client = useApiClient();
  const primaryClient = usePrimaryApiClient();
  const [apiBaseUrl] = useApiBaseUrl();
  const { currentUserId } = useAuth();
  const location = useLocation();
  const navigate = useNavigate();
  const queryCode = new URLSearchParams(location.search).get("user_code") ?? "";
  const [userCode, setUserCode] = useState(() => normaliseDeviceCode(queryCode));
  const [submitting, setSubmitting] = useState(false);
  const [linked, setLinked] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const bundledServers = parseServersParam(location.search);
  const serverPartition = bundledServers
    ? partitionDeviceLinkServers(bundledServers, apiBaseUrl, readKnownServers())
    : null;
  const requiresUnknownServerSignIn =
    serverPartition !== null && serverPartition.trusted.length === 0 && serverPartition.untrusted.length > 0;
  const unknownHosts = requiresUnknownServerSignIn
    ? [...new Set(serverPartition.untrusted.map(hostLabel))]
    : [];

  // This (https) page cannot call an http:// server: approve on the server's own /tv/link page instead,
  // which is same-origin with the server and reports the approval back to playarr.app.
  const serverHostedLinkUrl = serverHostedEntryUrl(
    apiBaseUrl,
    window.location.protocol,
    PLAYARR_CLIENT_PLATFORM,
    `link?user_code=${encodeURIComponent(normaliseDeviceCode(userCode))}`
  );

  function handleSignInOnUnknownServer() {
    if (!serverPartition || serverPartition.untrusted.length === 0) return;
    const code = normaliseDeviceCode(userCode);
    const params = new URLSearchParams(location.search);
    if (code) params.set("user_code", code);
    navigate("/login", {
      replace: true,
      state: {
        initialServerUrl: serverPartition.untrusted[0],
        loginFrom: `/link?${params.toString()}`,
      },
    });
  }

  async function handleSubmit(event: React.FormEvent) {
    event.preventDefault();
    const code = normaliseDeviceCode(userCode);
    if (!isCompleteDeviceCode(code)) {
      setError(t("pages.deviceLink.errorIncompleteCode"));
      return;
    }

    if (requiresUnknownServerSignIn) {
      setError(
        t("pages.deviceLink.unknownServerNotice", { hosts: unknownHosts.join(", ") })
      );
      return;
    }

    setSubmitting(true);
    setError(null);
    try {
      const hostedSession = await inspectHostedLink(code);
      if (hostedSession) {
        if (hostedSession.linked) {
          setLinked(true);
          return;
        }
        if (!currentUserId) {
          navigate("/profiles", {
            replace: true,
            state: { loginFrom: `/link?user_code=${encodeURIComponent(code)}` },
          });
          return;
        }
        await authoriseHostedLink({
          userCode: code,
          session: hostedSession,
          serverUrl: apiBaseUrl,
          client: primaryClient,
        });
        setLinked(true);
        return;
      }
      // `docs/architecture/peer-groups.md` §6.3: only fan out the viewer's
      // bearer token to addresses that belong to the current server or its
      // remembered peer group. Unknown addresses in an untrusted `servers=`
      // link parameter never receive an `Authorization` header.
      if (serverPartition) {
        await authorizeDeviceAcrossServers(serverPartition.trusted, code, {
          buildClient: (url) =>
            new ApiClient({
              baseUrl: url,
              fetchImpl: browserFetch,
              getAccessToken: (request) => client.getAccessToken(request),
            }),
        });
      } else {
        await client.authorizeDevice({ user_code: code });
      }
      setLinked(true);
    } catch (reason) {
      if (!currentUserId) {
        navigate("/profiles", {
          replace: true,
          state: { loginFrom: `/link?user_code=${encodeURIComponent(code)}` },
        });
        return;
      }
      setError(deviceLinkErrorMessage(reason, t));
      setSubmitting(false);
    }
  }

  return (
    <ProfileAuthLayout className="device-link-profile-page">
      <p className="page-kicker">{t("pages.deviceLink.kicker")}</p>
      <h1 className="auth-title">{t("pages.deviceLink.title")}</h1>

      {linked ? (
        <div className="device-link-success" role="status">
          <p className="device-link-success-mark" aria-hidden="true">✓</p>
          <h2>{t("pages.deviceLink.linkedHeading")}</h2>
          <p className="muted">{t("pages.deviceLink.linkedBody")}</p>
        </div>
      ) : (
        <form onSubmit={(event) => void handleSubmit(event)}>
          <p className="muted auth-description">
            {t("pages.deviceLink.description")}
          </p>
          <label className="auth-label" htmlFor="device-user-code">{t("pages.deviceLink.codeLabel")}</label>
          <input
            id="device-user-code"
            className={`input auth-input device-link-input${error ? " is-error" : ""}`}
            name="user-code"
            autoComplete="one-time-code"
            autoCapitalize="characters"
            spellCheck={false}
            inputMode="text"
            maxLength={9}
            autoFocus
            required
            value={userCode}
            onChange={(event) => setUserCode(normaliseDeviceCode(event.target.value))}
            placeholder={t("pages.deviceLink.codePlaceholder")}
          />
          {requiresUnknownServerSignIn ? (
            <>
              <p className="error-text auth-error">
                {t("pages.deviceLink.unknownServerNotice", {
                  hosts: unknownHosts.join(", "),
                })}
              </p>
              <Button
                type="button"
                variant="primary"
                className="auth-submit"
                onClick={handleSignInOnUnknownServer}
              >
                {t("pages.deviceLink.signInOnServer", {
                  host: unknownHosts[0] ?? "",
                })}
              </Button>
            </>
          ) : (
            <>
              {serverHostedLinkUrl ? (
                <p className="hint auth-server-hint" role="status">
                  {t("pages.deviceLink.openOnServer")}{" "}
                  <a href={serverHostedLinkUrl}>{t("pages.deviceLink.openOnServerLink")}</a>
                </p>
              ) : null}
              {error && <p className="error-text auth-error">{error}</p>}
              <Button
                type="submit" variant="primary" className="auth-submit"
                disabled={submitting || !isCompleteDeviceCode(userCode)}
              >
                {submitting ? t("pages.deviceLink.linking") : t("pages.deviceLink.linkButton")}
              </Button>
            </>
          )}
        </form>
      )}
    </ProfileAuthLayout>
  );
}

function deviceLinkErrorMessage(reason: unknown, t: (key: TranslationKey) => string): string {
  if (reason instanceof ApiError && reason.status === 404) {
    return t("pages.deviceLink.errorInvalidCode");
  }
  return reason instanceof Error ? reason.message : String(reason);
}
