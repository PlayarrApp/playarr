import React from 'react';
import {act, create, type ReactTestRenderer} from 'react-test-renderer';
import {
  LANGUAGE_NAMES,
  LanguageProvider,
  localeTagFor,
  SUPPORTED_LANGUAGES,
  useLanguage,
} from './LanguageProvider';

function createMemoryStorage() {
  const backing = new Map<string, string>();
  return {
    getItem: (key: string) => backing.get(key) ?? null,
    setItem: (key: string, value: string) => {
      backing.set(key, value);
    },
    removeItem: (key: string) => {
      backing.delete(key);
    },
  };
}

function Probe({onValue}: {onValue: (value: ReturnType<typeof useLanguage>) => void}): null {
  onValue(useLanguage());
  return null;
}

describe('LanguageProvider', () => {
  const originalStorage = (globalThis as {localStorage?: Storage}).localStorage;

  afterEach(() => {
    (globalThis as {localStorage?: Storage}).localStorage = originalStorage;
  });

  it('exports supported languages, names, and BCP 47 locale tags', () => {
    expect(SUPPORTED_LANGUAGES).toEqual(['en', 'th', 'ja']);
    expect(LANGUAGE_NAMES.en).toBe('English');
    expect(LANGUAGE_NAMES.th).toBe('ไทย');
    expect(LANGUAGE_NAMES.ja).toBe('日本語');
    expect(localeTagFor('en')).toBe('en-GB');
    expect(localeTagFor('th')).toBe('th-TH');
    expect(localeTagFor('ja')).toBe('ja-JP');
  });

  it('persists playarr.language across system, en, th, and ja', () => {
    const storage = createMemoryStorage();
    (globalThis as {localStorage?: unknown}).localStorage = storage;

    let latest!: ReturnType<typeof useLanguage>;
    let renderer!: ReactTestRenderer;
    act(() => {
      renderer = create(
        <LanguageProvider>
          <Probe onValue={(value) => { latest = value; }} />
        </LanguageProvider>
      );
    });

    expect(latest.preference).toBe('system');
    expect(storage.getItem('playarr.language')).toBeNull();

    act(() => {
      latest.setPreference('th');
    });
    expect(latest.preference).toBe('th');
    expect(latest.language).toBe('th');
    expect(storage.getItem('playarr.language')).toBe('th');
    expect(latest.t('shell.nav.home')).toBe('หน้าแรก');

    act(() => {
      latest.setPreference('ja');
    });
    expect(latest.language).toBe('ja');
    expect(storage.getItem('playarr.language')).toBe('ja');
    expect(latest.t('shell.nav.home')).toBe('ホーム');

    act(() => {
      latest.setPreference('en');
    });
    expect(latest.language).toBe('en');
    expect(storage.getItem('playarr.language')).toBe('en');
    expect(latest.t('shell.nav.home')).toBe('Home');

    act(() => {
      latest.setPreference('system');
    });
    expect(latest.preference).toBe('system');
    expect(storage.getItem('playarr.language')).toBeNull();

    act(() => {
      renderer.unmount();
    });
  });
});
