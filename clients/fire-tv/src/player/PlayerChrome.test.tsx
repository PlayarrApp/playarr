jest.mock('@amazon-devices/react-linear-gradient', () => ({
  __esModule: true,
  default: 'LinearGradient',
}));

jest.mock('@amazon-devices/react-native-svg', () => ({
  __esModule: true,
  default: 'Svg',
  Path: 'Path',
  Circle: 'Circle',
  Rect: 'Rect',
  Line: 'Line',
  Polyline: 'Polyline',
  Polygon: 'Polygon',
}));

import React from 'react';
import {act, create, type ReactTestRenderer} from 'react-test-renderer';
import {LanguageProvider} from '../i18n/LanguageProvider';
import {PlayerChrome, type PlayerChromeProps} from './PlayerChrome';

function baseProps(overrides: Partial<PlayerChromeProps> = {}): PlayerChromeProps {
  return {
    visible: true,
    playing: true,
    positionSeconds: 120,
    durationSeconds: 3600,
    bufferedSeconds: 240,
    seekTargetSeconds: null,
    qualityLabel: '1080p',
    hasSubtitles: true,
    subtitlesOn: false,
    focused: 'play',
    onFocusControl: jest.fn(),
    onTogglePlay: jest.fn(),
    onClose: jest.fn(),
    onOpenQuality: jest.fn(),
    onOpenSubtitles: jest.fn(),
    volume: 0.8,
    muted: false,
    hasPrev: true,
    hasNext: true,
    onPrev: jest.fn(),
    onNext: jest.fn(),
    onToggleMute: jest.fn(),
    audioLabel: null,
    onOpenAudio: jest.fn(),
    queueCount: 3,
    onOpenPlaylist: jest.fn(),
    onOpenInfo: jest.fn(),
    onOpenCast: jest.fn(),
    onToggleFullscreen: jest.fn(),
    ...overrides,
  };
}

describe('PlayerChrome i18n', () => {
  const originalStorage = (globalThis as {localStorage?: Storage}).localStorage;

  afterEach(() => {
    (globalThis as {localStorage?: Storage}).localStorage = originalStorage;
  });

  it('announces Thai accessibility labels and does not override them with English lx() fallbacks', () => {
    const store = new Map<string, string>([['playarr.language', 'th']]);
    (globalThis as {localStorage?: unknown}).localStorage = {
      getItem: (key: string) => store.get(key) ?? null,
      setItem: (key: string, value: string) => {
        store.set(key, value);
      },
      removeItem: (key: string) => {
        store.delete(key);
      },
    };

    let renderer!: ReactTestRenderer;
    act(() => {
      renderer = create(
        <LanguageProvider>
          <PlayerChrome {...baseProps()} />
        </LanguageProvider>
      );
    });

    const labels = renderer.root
      .findAll((node) => typeof node.props.accessibilityLabel === 'string')
      .map((node) => node.props.accessibilityLabel as string);

    // Controls that previously had English lx() overrides
    expect(labels).toContain('ปิดเครื่องเล่น');
    expect(labels).toContain('หยุดชั่วคราว');
    expect(labels).toContain('ปิดเสียง');
    expect(labels).toContain('เลื่อนตำแหน่ง');
    expect(labels).toContain('ระดับเสียง');
    expect(labels).toContain('คุณภาพ: 1080p');
    expect(labels).toContain('คำบรรยาย: ปิด');
    // Disabled RoundButton (focusable={false} when audioLabel is null)
    expect(labels).toContain('เสียง: ไม่พร้อมใช้งาน');

    // None of the overridden English fallbacks should remain
    expect(labels).not.toContain('Close player');
    expect(labels).not.toContain('Pause');
    expect(labels).not.toContain('Mute');
    expect(labels).not.toContain('Seek');
    expect(labels).not.toContain('Volume');
    expect(labels).not.toContain('Quality: 1080p');
    expect(labels).not.toContain('Subtitles: Off');

    act(() => {
      renderer.unmount();
    });
  });
});
