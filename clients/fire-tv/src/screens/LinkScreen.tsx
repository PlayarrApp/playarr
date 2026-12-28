/**
 * The very first screen a freshly-installed Fire TV shows: hosted,
 * first-contact device linking (design doc §5.1/§5.3). Structural port of
 * tv-web's `DeviceLogin.tsx` -- one effect, `AbortController` teardown, an
 * `attempt` counter driving retry, three render states -- adapted for RN/TV
 * rather than re-derived: the wire protocol lives in `../auth/hostedLink`,
 * the server-claim/session-persistence steps live in `../auth/session`,
 * both already fully tested on their own; this file's job is purely to
 * drive that state machine and render it.
 *
 * There is no "operator-configured server, skip hosted linking" branch here
 * the way tv-web's `DeviceLogin` has (`shouldUseHostedDeviceLink`): Fire TV
 * has no build-time-baked server address concept at all (`appConfig.ts`
 * carries no such field), so this screen always takes the hosted-link path.
 *
 * Wire protocol lives in `../auth/hostedLink`, server-claim and session
 * persistence live in `../auth/session`; this file drives that state
 * machine and renders localised copy via `useLanguage()`.
 */
import * as React from 'react';
import {useCallback, useEffect, useState} from 'react';
import {ActivityIndicator, Text, TouchableOpacity, View} from 'react-native';
import {useNavigation} from '@amazon-devices/react-navigation__native';
import {useApiBaseUrl} from '../api/ApiClientProvider';
import {requestFireTvHostedLinkCode, pollHostedDeviceLink, type HostedLinkCode} from '../auth/hostedLink';
import {classifyPairingFailure, retryTransientPairing} from '../auth/pairingRetry';
import {commitLinkedSession, completeServerDeviceLink} from '../auth/session';
import {QrCode} from '../components/QrCode';
import {useLanguage} from '../i18n/LanguageProvider';
import {ROUTES} from '../navigation/routes';
import {TvFocusScope, useBackHandler} from '../platform';
import {colour, spacing} from '../theme/tokens';
import {layout, text} from '../theme/styles';
import {sh, sw} from '../theme/scale';

/**
 * The one navigation capability this screen needs. Typed this narrowly,
 * rather than importing a `RootParamList` that does not exist yet
 * (`navigation/RootNavigator.tsx` -- the file that would declare one -- is a
 * later, Features-phase step per design doc's build order), so this screen
 * neither invents that contract early nor leaves `navigation` typed as
 * `any` everywhere it's touched.
 */
interface LinkScreenNavigation {
  reset: (state: {index: number; routes: Array<{name: string}>}) => void;
}

type LinkState =
  | {status: 'creating'}
  | {status: 'ready'; code: HostedLinkCode}
  | {status: 'error'; message: string};

/** tv-web `DeviceLogin`: an expired code renews silently instead of showing an error. */
export function isExpiredCodeError(reason: unknown): boolean {
  return classifyPairingFailure(reason) === 'expired';
}

function errorMessage(reason: unknown): string {
  return reason instanceof Error ? reason.message : String(reason);
}

export function LinkScreen(): React.ReactElement {
  const {t} = useLanguage();
  const navigation = useNavigation<LinkScreenNavigation>();
  const [, setApiBaseUrl] = useApiBaseUrl();
  const [state, setState] = useState<LinkState>({status: 'creating'});
  const [attempt, setAttempt] = useState(0);

  // Back has nowhere to go from here -- this is the very first screen a
  // freshly-installed Fire TV shows, before any session exists. Returning
  // `false` lets Vega's own default back behaviour proceed (exiting the
  // app), rather than this screen swallowing the press and leaving the
  // viewer stuck looking at a QR code with no way out.
  useBackHandler(() => false);

  useEffect(() => {
    const controller = new AbortController();
    let cancelled = false;
    setState({status: 'creating'});

    void (async () => {
      const code = await retryTransientPairing(() => requestFireTvHostedLinkCode(), {
        signal: controller.signal,
      });
      if (cancelled) return;
      setState({status: 'ready', code});

      // Network blips and 5xx answers retry quietly against the same code (its own deadline still applies).
      const claim = await retryTransientPairing(
        () => pollHostedDeviceLink(code, {signal: controller.signal}),
        {signal: controller.signal}
      );
      if (cancelled) return;

      const token = await retryTransientPairing(
        () => completeServerDeviceLink(claim, code, {signal: controller.signal}),
        {signal: controller.signal}
      );
      if (cancelled) return;

      commitLinkedSession({token, claim, setApiBaseUrl});
      navigation.reset({index: 0, routes: [{name: ROUTES.profiles}]});
    })().catch((reason: unknown) => {
      if (cancelled) return;
      if (isExpiredCodeError(reason)) {
        // Same as tv-web: fetch a fresh code and re-render the QR, no error, no button press.
        cancelled = true;
        controller.abort();
        setAttempt((value) => value + 1);
        return;
      }
      setState({status: 'error', message: errorMessage(reason)});
    });

    return () => {
      cancelled = true;
      controller.abort();
    };
    // `navigation`/`setApiBaseUrl` are stable across renders for the real
    // `useNavigation()`/`useApiBaseUrl()` implementations this screen is
    // actually mounted with; re-running this effect only on `attempt`
    // (the Retry button's own signal) matches tv-web's `DeviceLogin`
    // exactly, which keys its identical effect on `[attempt, client]`.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [attempt]);

  const retry = useCallback(() => setAttempt((value) => value + 1), []);

  return (
    <View style={[layout.appScreen, styles.centered]}>
      <Text style={[text.subtitle, styles.kicker]}>{t('components.deviceLogin.kicker')}</Text>
      <Text style={text.display}>
        <Text style={styles.brandAccent}>Play</Text>arr
      </Text>

      {state.status === 'creating' && (
        <View style={styles.statusBlock}>
          <ActivityIndicator color={colour.focusRing} size="large" />
          <Text style={[text.body, styles.statusText]}>{t('components.deviceLogin.creatingCode')}</Text>
        </View>
      )}

      {state.status === 'ready' && (
        <View style={styles.linkBlock}>
          <QrCode
            value={state.code.verificationUriComplete}
            size={220}
            accessibilityLabel={t('components.deviceLogin.title')}
          />
          <View style={styles.linkInstructions}>
            <Text style={[text.body, styles.mutedText]}>{t('components.deviceLogin.scanQr')}</Text>
            <Text style={[text.bodyEmphasis, styles.linkUrl]}>{state.code.verificationUri}</Text>
            <Text style={[text.body, styles.mutedText]}>{t('components.deviceLogin.enterCode')}</Text>
            <Text
              style={[text.display, styles.userCode]}
              accessibilityLabel={t('components.deviceLogin.pairingCode', {code: state.code.userCode})}
            >
              {state.code.userCode}
            </Text>
            <Text style={[text.caption, styles.mutedText]}>{t('components.deviceLogin.waitingApproval')}</Text>
          </View>
        </View>
      )}

      {state.status === 'error' && (
        <View style={styles.statusBlock}>
          <Text style={[text.body, styles.errorText]}>{state.message}</Text>
          <TvFocusScope autoFocus>
            <TouchableOpacity accessibilityRole="button" onPress={retry} style={styles.retryButton}>
              <Text style={[text.bodyEmphasis, styles.retryButtonText]} ellipsizeMode="tail">
                {t('components.deviceLogin.tryAgain')}
              </Text>
            </TouchableOpacity>
          </TvFocusScope>
        </View>
      )}
    </View>
  );
}

const styles = {
  centered: {
    alignItems: 'center' as const,
    justifyContent: 'center' as const,
  },
  kicker: {
    color: colour.inkMuted,
    letterSpacing: 2,
    lineHeight: Math.round((text.subtitle.fontSize ?? 16) * 1.4),
    marginBottom: sh(spacing.xs),
  },
  brandAccent: {
    color: colour.navAccent,
  },
  statusBlock: {
    marginTop: sh(spacing.xl),
    alignItems: 'center' as const,
    gap: sh(spacing.md),
  },
  statusText: {
    color: colour.inkSoft,
    lineHeight: Math.round((text.body.fontSize ?? 16) * 1.4),
  },
  linkBlock: {
    marginTop: sh(spacing.xl),
    flexDirection: 'row' as const,
    alignItems: 'center' as const,
    gap: sw(spacing.xl),
  },
  linkInstructions: {
    maxWidth: sw(560),
    flexShrink: 1,
    gap: sh(spacing.xs),
  },
  mutedText: {
    color: colour.inkSoft,
    lineHeight: Math.round((text.body.fontSize ?? 16) * 1.4),
  },
  linkUrl: {
    color: colour.ink,
    lineHeight: Math.round((text.bodyEmphasis.fontSize ?? 16) * 1.4),
  },
  userCode: {
    color: colour.ink,
    letterSpacing: 4,
  },
  errorText: {
    color: colour.danger,
    textAlign: 'center' as const,
    lineHeight: Math.round((text.body.fontSize ?? 16) * 1.4),
    maxWidth: sw(640),
  },
  retryButton: {
    marginTop: sh(spacing.md),
    paddingHorizontal: sw(spacing.lg),
    paddingVertical: sh(spacing.sm),
    borderRadius: 8,
    backgroundColor: colour.accentSoft,
  },
  retryButtonText: {
    color: colour.onAccent,
    lineHeight: Math.round((text.bodyEmphasis.fontSize ?? 16) * 1.4),
  },
};
