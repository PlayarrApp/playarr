import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const script = path.join(path.dirname(new URL(import.meta.url).pathname), 'fold-fragments.mjs');
const baseChangelog = '# Changelog\n\n## [Unreleased]\n\n## [1.0.0]\n';

function run(fragments, { check = false, extraFiles = {} } = {}) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'fold-'));
  fs.mkdirSync(path.join(root, 'changelog.d'));
  fs.writeFileSync(path.join(root, 'CHANGELOG.md'), baseChangelog);
  for (const [name, body] of Object.entries(fragments)) {
    fs.writeFileSync(path.join(root, 'changelog.d', name), body);
  }
  for (const [rel, body] of Object.entries(extraFiles)) {
    const dest = path.join(root, rel);
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.writeFileSync(dest, body);
  }
  const r = spawnSync(process.execPath, [script, ...(check ? ['--check'] : []), root], { encoding: 'utf8' });
  return { r, root, changelog: fs.readFileSync(path.join(root, 'CHANGELOG.md'), 'utf8') };
}

test('folds valid changelog fragments into Unreleased and deletes them', () => {
  const { r, root, changelog } = run({
    'alpha.added.md': '- Added alpha.\n',
    'beta.fixed.md': '- Fixed beta.\n',
  });
  assert.equal(r.status, 0, r.stderr);
  assert.match(changelog, /### Added\n\n- Added alpha\./);
  assert.match(changelog, /### Fixed\n\n- Fixed beta\./);
  assert.ok(!fs.existsSync(path.join(root, 'changelog.d', 'alpha.added.md')));
  assert.ok(!fs.existsSync(path.join(root, 'changelog.d', 'beta.fixed.md')));
});

test('check mode validates without modifying files', () => {
  const { r, root, changelog } = run({ 'alpha.added.md': '- Added alpha.\n' }, { check: true });
  assert.equal(r.status, 0, r.stderr);
  assert.equal(changelog, baseChangelog);
  assert.ok(fs.existsSync(path.join(root, 'changelog.d', 'alpha.added.md')));
});

test('rejects invalid changelog category or missing bullet', () => {
  const badCat = run({ 'alpha.unknown.md': '- Added alpha.\n' }, { check: true });
  assert.notEqual(badCat.r.status, 0);
  assert.match(badCat.r.stderr, /category/);

  const noBullet = run({ 'alpha.added.md': 'Not a bullet\n' }, { check: true });
  assert.notEqual(noBullet.r.status, 0);
  assert.match(noBullet.r.stderr, /bullet/);
});

test('rejects retired root TASKS.md and tasks.d/ files', () => {
  const withBoard = run({}, { check: true, extraFiles: { 'TASKS.md': '# Tasks\n' } });
  assert.notEqual(withBoard.r.status, 0);
  assert.match(withBoard.r.stderr, /TASKS\.md is retired/);

  const withTasksDir = run({}, { check: true, extraFiles: { 'tasks.d/1.md': '| 1 | One | todo |\n' } });
  assert.notEqual(withTasksDir.r.status, 0);
  assert.match(withTasksDir.r.stderr, /tasks\.d\/ is retired/);
});
