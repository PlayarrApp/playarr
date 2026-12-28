// Source checks for ArkUI wiring that has no runtime outside a device. The rules themselves are tested in core/.
import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import { fileURLToPath } from "node:url";

const read = (file) => fs.readFileSync(fileURLToPath(new URL(`../entry/src/main/ets/${file}`, import.meta.url)), "utf8");
const between = (source, from, to) => {
  const start = source.indexOf(from);
  const end = source.indexOf(to, start + from.length);
  assert.ok(start >= 0 && end > start, `${from} ... ${to}`);
  return source.slice(start, end);
};

test("the resume chooser is drawn by both Detail layouts", () => {
  const detail = read("pages/Detail.ets");
  assert.match(between(detail, "private tvLayout(): void {", "private resumeChooserOverlay("), /this\.resumeChooserOverlay\(/);
  assert.match(between(detail, "private touchLayout(): void {", "private busyOrErrorState("), /this\.resumeChooserOverlay\(/);
});

test("Index polls the household status from the start and never covers the profile choice", () => {
  const index = read("pages/Index.ets");
  const boot = between(index, "private async runBoot(): Promise<void> {", "ROUTES.Pairing");
  assert.match(boot, /this\.startHouseholdPolling\(\)/);
  assert.match(index, /this\.householdBlocked && householdAppliesToRoute\(this\.topRoute\)/);
  assert.match(index, /this\.householdRemainingMin >= 0 && householdAppliesToRoute\(this\.topRoute\)/);
  assert.match(index, /setBeforeSessionChange\(\(\): Promise<void> => playerSessionStore\.stopForSessionChange\(\)\)/);
  const routes = read("navigation/Routes.ets");
  for (const name of ["Profiles", "Pairing", "ServerSetup"]) {
    assert.match(routes, new RegExp(`: string = '${name}';`));
  }
});

test("the blocked screen formats the end of the block", () => {
  assert.match(read("design/components/HouseholdOverlay.ets"), /formatHouseholdUntil\(this\.currentBlock\(\)\.until, currentLanguage\(\)\)/);
});

test("live events follow the session and the foreground through the gate only", () => {
  const container = read("AppContainer.ets");
  assert.match(container, /setSessionChangeListener\(\(\): void => \{\s*gate\.sessionChanged\(session\.getAccessToken\(\) !== null\);/);
  assert.match(container, /for \(const listener of sessionChangeListeners\) \{\s*listener\(\);/);
  assert.match(container, /liveEventsGate\.setForeground\(active\)/);
  assert.doesNotMatch(container, /\.setActive\(/);
  const downloads = read("download/DownloadEngine.ets");
  assert.match(downloads, /onSessionChange\(\(\): void => \{\s*this\.clearForSessionChange\(\);/);
});

test("the player uses the shared minimise, renegotiation and capability rules", () => {
  const player = read("pages/Player.ets");
  assert.match(between(player, "private handleMinimise(): void {", "handedOffToMiniPlayer = true"), /resolveMinimise\(this\.phase, this\.renegotiating,/);
  assert.match(between(player, "private async performSeek(", "// -- Transport"), /renegotiationOptions\(targetMs, info\.selected_quality_id, this\.userAudioStreamIndex\)/);
  assert.match(player, /registerRemoteTarget\(deviceLabel, platform, harmonySourceCapabilities\(\)\)/);
  for (const method of ["stopCasting", "closeCastPicker", "aboutToDisappear"]) {
    assert.match(between(player, `${method}(): void {`, "\n  }\n"), /this\.releaseCastTarget\(\)/, method);
  }
});
