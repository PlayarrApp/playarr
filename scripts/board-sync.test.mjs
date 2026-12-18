import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const repoRoot = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');

test('legacy TASKS.md board and board-sync workflow remain retired (Momento is source of truth)', () => {
  assert.ok(!fs.existsSync(path.join(repoRoot, 'TASKS.md')), 'root TASKS.md must stay retired');
  assert.ok(!fs.existsSync(path.join(repoRoot, 'tasks.d')), 'tasks.d/ must stay retired');
  assert.ok(!fs.existsSync(path.join(repoRoot, '.github/workflows/board-sync.yml')), 'board-sync.yml must stay retired');
});
