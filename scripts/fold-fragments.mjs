#!/usr/bin/env node
// Folds per-PR changelog.d/ fragment files into CHANGELOG.md, then deletes them.
//
// Why: every PR used to edit the same top-of-file lines of CHANGELOG.md, so almost every pair of
// PRs conflicted. PRs add small, uniquely named fragment files under changelog.d/ instead and the
// Fold board workflow runs this script on main to fold them into CHANGELOG.md.
//
//   changelog.d/<slug>.<category>.md   bullets ("- ...") appended to `### <Category>` under
//                                      `## [Unreleased]`. Categories: added changed fixed removed
//                                      security deprecated documentation performance testing.
//
// Task tracking moved to Momento (PlayarrApp/playarr). Root TASKS.md and tasks.d/ are retired and
// rejected by `--check`.
//
// Usage: fold-fragments.mjs [--check] [repo-root]   (--check validates only; writes nothing)
import fs from 'node:fs';
import path from 'node:path';

const args = process.argv.slice(2);
const check = args.includes('--check');
const root = path.resolve(args.find((a) => !a.startsWith('--')) ?? '.');
const CATS = ['added', 'changed', 'fixed', 'removed', 'security', 'deprecated', 'documentation', 'performance', 'testing'];
const errors = [];
const err = (m) => errors.push(m);

const listFragments = (dir) => {
  const d = path.join(root, dir);
  if (!fs.existsSync(d)) return [];
  return fs.readdirSync(d).filter((f) => f.endsWith('.md') && f.toLowerCase() !== 'readme.md').sort();
};

// ---- changelog -------------------------------------------------------------------------------
const clFiles = listFragments('changelog.d');
const clFrags = [];
for (const f of clFiles) {
  const m = /^(.+)\.([a-z]+)\.md$/.exec(f);
  if (!m || !CATS.includes(m[2])) { err(`changelog.d/${f}: name must be <slug>.<category>.md with category in ${CATS.join(', ')}`); continue; }
  const body = fs.readFileSync(path.join(root, 'changelog.d', f), 'utf8').replace(/\s+$/, '');
  if (!body) { err(`changelog.d/${f}: empty`); continue; }
  if (!body.split('\n').some((l) => l.startsWith('- '))) { err(`changelog.d/${f}: must contain at least one "- " bullet`); continue; }
  if (/^(<<<<<<<|>>>>>>>)/m.test(body)) { err(`changelog.d/${f}: conflict markers`); continue; }
  clFrags.push({ f, cat: m[2], body });
}

// ---- retired legacy board guard --------------------------------------------------------------
if (fs.existsSync(path.join(root, 'TASKS.md'))) {
  err('TASKS.md is retired; task tracking lives in Momento for PlayarrApp/playarr. Remove TASKS.md.');
}
const retiredTaskFiles = listFragments('tasks.d');
if (retiredTaskFiles.length || fs.existsSync(path.join(root, 'tasks.d'))) {
  err('tasks.d/ is retired; task tracking lives in Momento for PlayarrApp/playarr. Remove tasks.d/.');
}

if (errors.length) { console.error(errors.join('\n')); process.exit(1); }
if (check) { console.log(`ok: ${clFrags.length} changelog fragment(s)`); process.exit(0); }
if (!clFrags.length) { console.log('no fragments'); process.exit(0); }

// ---- apply: changelog ------------------------------------------------------------------------
const p = path.join(root, 'CHANGELOG.md');
let lines = fs.readFileSync(p, 'utf8').split('\n');
const start = lines.findIndex((l) => /^## \[Unreleased\]/.test(l));
if (start < 0) throw new Error('CHANGELOG.md has no Unreleased section');
const cap = (c) => c[0].toUpperCase() + c.slice(1);
// Later fragments end up above earlier ones inside a category; iterate in reverse for stable order.
for (const { cat, body } of [...clFrags].reverse()) {
  let end = lines.findIndex((l, i) => i > start && /^## /.test(l));
  if (end < 0) end = lines.length;
  let h = lines.findIndex((l, i) => i > start && i < end && l.trim() === `### ${cap(cat)}`);
  if (h < 0) { lines.splice(start + 1, 0, '', `### ${cap(cat)}`, ''); h = start + 2; }
  lines.splice(h + 2, 0, ...body.split('\n'));
}
fs.writeFileSync(p, lines.join('\n'));

for (const f of clFiles) fs.unlinkSync(path.join(root, 'changelog.d', f));
console.log(`folded ${clFrags.length} changelog fragment(s)`);
