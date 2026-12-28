/**
 * Composition root for Playarr on HarmonyOS NEXT (brief section 3.2's
 * layer diagram: `net/` and `auth/` sit above `core/`; `pages/` built in
 * later slices consume the singletons below rather than constructing their
 * own `PlayarrClient` / `SessionManager` / `ServerDirectory` instances).
 *
 * `bootstrapAppContainer` must be called exactly once, from
 * `entryability/EntryAbility.ets#onWindowStageCreate`, before any page
 * reads the getters below. In order, it:
 *
 * 1. Wires `auth/SettingsStore.ets` to the ability context
 *    (`initSettingsStore`) -- every `SettingsStore` getter/setter throws if
 *    called before this.
 * 2. Installs `device/DeviceProfileService.ets` on the window stage. Its
 *    initial `DeviceProfile` publish into `AppStorage` happens
 *    SYNCHRONOUSLY, inline, before `installDeviceProfileService` returns
 *    (see that file's own header comment) -- so it is safe to read back
 *    immediately afterwards, no `await` needed.
 * 3. Reads that just-published `DeviceProfile.platformWireName` as the ONE
 *    `clientPlatform` value used for the rest of the process's lifetime
 *    (brief section 6.1: this must never change mid-session, even across a
 *    later window resize) -- falling back to
 *    `core/AppConfig.ts#resolveClientPlatform` only in the defensive case
 *    where step 2 failed and left `AppStorage` empty (that function never
 *    throws back to its own caller, so a failure there is otherwise silent).
 * 4. Constructs one `ServerDirectory`, one `SessionManager` (wired to that
 *    `ServerDirectory`), one `PlayarrClient` (wired to both, as its
 *    `ActiveServerProvider` / `AccessTokenProvider` respectively) and one
 *    `DeviceAuthService` (wired to all three, for the pairing screen).
 *    `net/HttpTransport.ets` is a plain function module, not a class --
 *    there is nothing to instantiate for it; `PlayarrClient` and
 *    `SessionManager` each import and call it directly.
 * 5. Hydrates `ServerDirectory` and `SessionManager` from persisted state
 *    (`SettingsStore` / `SecretStore`) and starts `SessionManager`'s
 *    proactive-refresh timer.
 *
 * Deliberately NOT a DI framework: a few module-level variables, one async
 * setup function, and a getter per singleton that fails loudly if called
 * before `bootstrapAppContainer` has run -- consistent with
 * `SettingsStore.ets`'s own "call init first, or throw" discipline.
 *
 * `getDeviceAuthService()` exists for exactly one reason: `checks/arkts.mjs`
 * (offline validator Check 4) forbids any file under `pages/` from
 * importing `net/` or `auth/` directly (brief section 3.1's layer rule), so
 * `pages/Pairing.ets` cannot construct or import `auth/DeviceAuthService.ets`
 * itself. Routing it through this composition root, exactly like the three
 * getters above, keeps that page's only import path clean while still
 * handing it the one shared instance rather than a fresh, disconnected one.
 */

import { common } from '@kit.AbilityKit';
import { i18n } from '@kit.LocalizationKit';
import { normaliseLanguagePreference, resolveLanguage, setCurrentLanguage } from './core/Language';
import type { ResolvedLanguage } from './core/Language';
import { window } from '@kit.ArkUI';

import { resolveClientPlatform } from './core/AppConfig.ts';
import { DeviceProfile } from './core/DeviceProfile.ts';
import { LiveEventsGate } from './core/LiveEvents.ts';

import {
  getCalendarLink,
  getLibraryView,
  getHomeView,
  setHomeView,
  getArtworkSize,
  setArtworkSize,
  getPlayerDefaultQuality,
  getPlayerSubtitleLanguage,
  getPlayerSubtitleMode,
  getThemeOverride,
  getLanguagePreference,
  setLanguagePreference,
  initSettingsStore,
  setCalendarLink,
  setLibraryView,
  setPlayerDefaultQuality,
  setPlayerSubtitleLanguage,
  setPlayerSubtitleMode,
  setThemeOverride,
} from './auth/SettingsStore';
import type { ThemeOverride } from './auth/SettingsStore';
import { ServerDirectory } from './auth/ServerDirectory';
import { SessionManager } from './auth/SessionManager';
import { PlayarrClient } from './net/PlayarrClient';
import { LiveEventsService } from './net/LiveEventsService';
import { DeviceAuthService } from './auth/DeviceAuthService';
import { installDeviceProfileService, DEVICE_PROFILE_STORAGE_KEY } from './device/DeviceProfileService';

let serverDirectoryInstance: ServerDirectory | null = null;
let sessionManagerInstance: SessionManager | null = null;
let playarrClientInstance: PlayarrClient | null = null;
let deviceAuthServiceInstance: DeviceAuthService | null = null;
let liveEventsServiceInstance: LiveEventsService | null = null;
let liveEventsGate: LiveEventsGate | null = null;
const sessionChangeListeners: (() => void)[] = [];

/**
 * The `clientPlatform` wire name to boot with: the `DeviceProfile`
 * `device/DeviceProfileService.ets` just published into `AppStorage`, or
 * (defensively, if nothing was published) `resolveClientPlatform('phone')`
 * -- never the TV identity by accident.
 */
function resolveBootClientPlatform(): string {
  const profile = AppStorage.get<DeviceProfile>(DEVICE_PROFILE_STORAGE_KEY);
  if (profile !== undefined) {
    return profile.platformWireName;
  }
  return resolveClientPlatform('phone');
}

/**
 * Wires up and hydrates every singleton this composition root owns -- see
 * the file header for the exact order of operations. Call exactly once,
 * from `EntryAbility#onWindowStageCreate`.
 */
export async function bootstrapAppContainer(context: common.Context, windowStage: window.WindowStage): Promise<void> {
  initSettingsStore(context);
  installDeviceProfileService(windowStage);

  const clientPlatform = resolveBootClientPlatform();

  const directory = new ServerDirectory();
  const session = new SessionManager(directory, clientPlatform);
  const client = new PlayarrClient(directory, session, clientPlatform);
  const deviceAuth = new DeviceAuthService(client, directory, session);
  const liveEvents = new LiveEventsService(directory, session, clientPlatform, clientPlatform.indexOf('tv') !== -1);

  serverDirectoryInstance = directory;
  sessionManagerInstance = session;
  playarrClientInstance = client;
  deviceAuthServiceInstance = deviceAuth;
  liveEventsServiceInstance = liveEvents;
  const gate = new LiveEventsGate(liveEvents);
  liveEventsGate = gate;
  session.setSessionChangeListener((): void => {
    gate.sessionChanged(session.getAccessToken() !== null);
    for (const listener of sessionChangeListeners) {
      listener();
    }
  });

  await directory.initialize();
  await session.initialize();
  session.startProactiveRefreshTimer();
  gate.sessionChanged(session.getAccessToken() !== null);
}

function requireInstance<T>(instance: T | null, accessorName: string): T {
  if (instance === null) {
    throw new Error('AppContainer: bootstrapAppContainer(...) must run before ' + accessorName + '() is called');
  }
  return instance;
}

/** The single `ServerDirectory` instance every page/repository built in a later slice must use. */
export function getServerDirectory(): ServerDirectory {
  return requireInstance(serverDirectoryInstance, 'getServerDirectory');
}

/** The single `SessionManager` instance every page/repository built in a later slice must use. */
export function getSessionManager(): SessionManager {
  return requireInstance(sessionManagerInstance, 'getSessionManager');
}

/** The single `PlayarrClient` instance every page/repository built in a later slice must use. */
export function getPlayarrClient(): PlayarrClient {
  return requireInstance(playarrClientInstance, 'getPlayarrClient');
}

/** The single `DeviceAuthService` instance `pages/Pairing.ets` must use --
 * see this file's header comment for why a page cannot import
 * `auth/DeviceAuthService.ets` itself. */
export function getDeviceAuthService(): DeviceAuthService {
  return requireInstance(deviceAuthServiceInstance, 'getDeviceAuthService');
}

/** The single `LiveEventsService` instance used for `/api/v1/events` push updates. */
export function getLiveEventsService(): LiveEventsService {
  return requireInstance(liveEventsServiceInstance, 'getLiveEventsService');
}

/** Safe lifecycle hook for `EntryAbility#onForeground` / `onBackground`. Live events also need a session (`LiveEventsGate`). */
export function setLiveEventsActive(active: boolean): void {
  if (liveEventsGate !== null) {
    liveEventsGate.setForeground(active);
  }
}

/** Registers a listener invoked after a session is established, switched, signed out or definitively rejected. */
export function onSessionChange(listener: () => void): void {
  sessionChangeListeners.push(listener);
}

/** Settings > Appearance > Colour theme, kept for the next start (web keeps it in storage). Pages may not
 * import `auth/`, so the persistence goes through here. This module must not import `design/Theme`: it loads
 * before the UI exists, and Theme's `Environment.envProp` would then miss the live colour mode. */
export async function saveThemeChoice(mode: ThemeOverride): Promise<void> {
  await setThemeOverride(mode);
}

/** The saved colour theme choice (`'system'` until one is saved). */
export function savedThemeChoice(): Promise<ThemeOverride> {
  return getThemeOverride();
}

/** Settings > Language: the saved choice ('system' until one is saved). Pages may not import `auth/`. */
export async function savedLanguageChoice(): Promise<string> {
  return normaliseLanguagePreference(await getLanguagePreference());
}

export async function saveLanguageChoice(value: string): Promise<void> {
  await setLanguagePreference(normaliseLanguagePreference(value));
}

/** The device language tag (`th-TH`), '' when the system cannot say. */
export function deviceLanguageTag(): string {
  try {
    return i18n.System.getSystemLanguage();
  } catch (error) {
    return '';
  }
}

/** Resolves the saved choice against the device language and makes it the language `t()` answers in. */
export async function applySavedLanguage(): Promise<ResolvedLanguage> {
  const language: ResolvedLanguage = resolveLanguage(await savedLanguageChoice(), deviceLanguageTag());
  setCurrentLanguage(language);
  return language;
}

/** Settings > Player: the device-local playback defaults (quality, subtitle mode and language). Pages may not
 * import `auth/`, so the store goes through here. */
export async function loadPlayerDefaults(): Promise<string[]> {
  return [await getPlayerDefaultQuality(), await getPlayerSubtitleMode(), await getPlayerSubtitleLanguage()];
}

export async function savePlayerDefault(which: string, value: string): Promise<void> {
  if (which === 'quality') {
    await setPlayerDefaultQuality(value);
  } else if (which === 'subtitleMode') {
    await setPlayerSubtitleMode(value);
  } else {
    await setPlayerSubtitleLanguage(value);
  }
}

/** The remembered calendar link for this server and profile ('' when none). Pages may not import `auth/`. */
export async function loadStoredCalendarLink(scope: string): Promise<string> {
  return getCalendarLink(scope);
}

export async function storeCalendarLink(scope: string, url: string): Promise<void> {
  await setCalendarLink(scope, url);
}

/** The Library's saved View for a kind ('screen' when none). Pages may not import `auth/`. */
export async function loadLibraryView(kind: string): Promise<string> {
  return getLibraryView(kind);
}

export async function saveLibraryView(kind: string, view: string): Promise<void> {
  await setLibraryView(kind, view);
}

/** Settings > Appearance: Home screen artwork and artwork size, kept on this device. Pages may not import `auth/`. */
export async function loadAppearance(): Promise<string[]> {
  return [await getHomeView(), await getArtworkSize()];
}

export async function saveAppearance(which: string, value: string): Promise<void> {
  if (which === 'homeView') {
    await setHomeView(value);
  } else {
    await setArtworkSize(value);
  }
}
