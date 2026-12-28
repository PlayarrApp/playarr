import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { localeTagFor, SUPPORTED_LANGUAGES } from "./languages";
import { en } from "./translations/en";
import { th } from "./translations/th";

/**
 * Keys whose Thai value intentionally matches English verbatim because they are
 * universal technical units, abbreviations, format templates, or brand/platform names.
 */
const ALLOWED_IDENTICAL_TH_KEYS = new Set<string>([
  "components.player.controls.bitrateMbps",
  "components.player.controls.hdBadge",
  "components.player.surface.seasonEpisodeLabel",
  "pages.calendar.sourceLine",
  "pages.clients.android.name",
  "pages.clients.androidMobile.name",
  "pages.clients.androidPage.kicker",
  "pages.clients.androidTv.name",
  "pages.clients.apple.name",
  "pages.clients.appleTv.name",
  "pages.clients.appleTv.platform",
  "pages.clients.chromecast.name",
  "pages.clients.firetv.name",
  "pages.clients.harmony.name",
  "pages.clients.ios.name",
  "pages.clients.roku.name",
  "pages.clients.server.name",
  "pages.clients.serverPage.composeTitle",
  "pages.clients.serverPage.dockerTitle",
  "pages.clients.tizen.name",
  "pages.clients.vidaa.name",
  "pages.clients.vidaaPage.kicker",
  "pages.clients.webos.name",
  "pages.clients.xbox.name",
  "pages.deviceLink.codePlaceholder",
  "pages.home.episodeProvider",
  "pages.home.kindGenre",
  "pages.library.sortAscAlpha",
  "pages.library.sortDescAlpha",
  "pages.playlists.orderAscending",
  "pages.playlists.orderDescending",
  "pages.profiles.avatarLabel",
  "pages.profiles.initialsFallback",
  "pages.search.libraryFilterNamed",
  "pages.workDetail.bitrateMbps",
  "pages.workDetail.seriesTitleSeparator",
  "quality.tier.fhd",
  "quality.tier.hd",
  "quality.tier.sd",
  "quality.tier.uhd",
  "settings.requestLatency.columnP50",
  "settings.requestLatency.columnP95",
  "settings.requestLatency.columnP99",
]);

const TOKEN_PATTERN = /\{\{(\w+)\}\}/g;

function tokensOf(text: string): string[] {
  return [...text.matchAll(TOKEN_PATTERN)].map((m) => m[1]!).sort();
}

describe("i18n locale tags", () => {
  it("resolves en-GB, th-TH, and ja-JP from base and full BCP 47 tags", () => {
    expect(SUPPORTED_LANGUAGES).toEqual(["en", "th", "ja"]);
    expect(localeTagFor("en")).toBe("en-GB");
    expect(localeTagFor("en-GB")).toBe("en-GB");
    expect(localeTagFor("th")).toBe("th-TH");
    expect(localeTagFor("th-TH")).toBe("th-TH");
    expect(localeTagFor("ja")).toBe("ja-JP");
    expect(localeTagFor("ja_JP")).toBe("ja-JP");
    expect(localeTagFor("unknown")).toBe("en-GB");
  });
});

describe("i18n Thai translation parity", () => {
  it("has 100% key parity between en and th with no empty values", () => {
    const enKeys = Object.keys(en).sort();
    const thKeys = Object.keys(th).sort();

    expect(thKeys.filter((k) => !(k in en))).toEqual([]);
    expect(enKeys.filter((k) => !(k in th))).toEqual([]);

    for (const key of enKeys) {
      const enVal = en[key as keyof typeof en];
      const thVal = th[key as keyof typeof th];
      expect(enVal.trim().length, `en.${key} is empty`).toBeGreaterThan(0);
      expect(thVal.trim().length, `th.${key} is empty`).toBeGreaterThan(0);
    }
  });

  it("preserves interpolation tokens between en and th", () => {
    for (const key of Object.keys(en) as Array<keyof typeof en>) {
      expect(tokensOf(th[key]), `th.${key} interpolation tokens mismatch`).toEqual(tokensOf(en[key]));
    }
  });

  it("only leaves universal units, abbreviations, templates, or brands identical to English", () => {
    const identical = (Object.keys(en) as Array<keyof typeof en>).filter((key) => th[key] === en[key]);
    const unexpected = identical.filter((key) => !ALLOWED_IDENTICAL_TH_KEYS.has(key));
    expect(unexpected, `Untranslated Thai keys: ${unexpected.join(", ")}`).toEqual([]);
  });

  it("keeps Thai typography CSS imported by LanguageProvider", () => {
    const provider = readFileSync(resolve(__dirname, "LanguageProvider.tsx"), "utf8");
    const css = readFileSync(resolve(__dirname, "thaiTypography.css"), "utf8");
    expect(provider).toContain('import "./thaiTypography.css";');
    expect(provider).toContain("document.documentElement.lang = localeTagFor(language);");
    expect(css).toContain('html[lang^="th"]');
    expect(css).toContain("line-height:");
    expect(css).toContain("overflow-wrap: break-word;");
    expect(css).toContain("word-break: normal;");
  });
});
