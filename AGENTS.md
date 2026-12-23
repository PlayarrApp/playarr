# Repository working agreement

These instructions apply to the entire repository.

## Client product bar (native, parity, performance)

Canonical policy: [`docs/architecture/client-principles.md`](docs/architecture/client-principles.md).
It overrides weaker or older wording elsewhere in the tree.

- **Every Playarr app is fully native** for its platform (Compose, SwiftUI,
  SceneGraph, UWP/XAML, ArkUI, vendor TV package + native player plane, or a
  first-class browser app on Web). Do not introduce WebView shells of Playarr
  Web as the signed-in product on native-capable OS targets.
- **Android TV especially:** fully native Compose + Media3 only. Never use a
  WebView of Playarr Web, Chromium freezes, or SPA residual AE=0 gates as the
  television product or as the parity success path. Binding detail:
  `clients/android/AGENTS.md` and `docs/architecture/clients/android-tv.md`.
- **Full product parity** across complete clients: same tasks, hierarchy, and
  server contract. Do not thin a client because another surface already has
  the UI.
- **Native-class performance**: prefer direct play and the platform media
  pipeline; use real scroll and focus systems; do not accept a browser-engine
  tax where a native toolkit exists.
- **Graceful degradation only for missing capability** (for example offline
  downloads on platforms that cannot support them). Hide or disable with an
  honest reason; never crash or pretend success.
- Temporary fallbacks (browser on Xbox, hosted Web on VIDAA, transitional TV
  web packages) stay labelled as fallbacks until the native path matches.
  Known deviations are listed in the principles doc; do not extend them.

## No media titles or real media assets

This repository is public. **Never write the name of a real film, series, episode, album, track, artist or
studio franchise anywhere in it**: not in code, tests, fixtures, comments, docs, `TASKS.md`, `tasks.d/`,
`CHANGELOG.md`, `changelog.d/`, scripts, branch names, commit messages or PR text. Use neutral references
(`Test Movie A`, `Sample Series 1`, "a 4K Dolby Vision remux at about 64 Mbps", "a test series with three seasons").
Likewise never commit real posters, backdrops, stills, album art, cast photos, video clips or screenshots that show
real titles or artwork; generate placeholders instead (solid colours, gradients, procedural art). Openly licensed
demo media that the product genuinely needs is the only exception and must be justified where it is used.
That exception covers the public screenshots (README, Play listing): they show the openly licensed
open-movie demo library with attribution, never the parity fixture. Produce them only with `scripts/showcase`
(see `clients/android/fastlane/README.md`); `scripts/ci/check-public-screenshots.sh` enforces it. Keep the film
names out of code, tests, fragments, commits and PR text, except for the attribution in the README
"Third-party media" section and the showcase catalogue under `scripts/showcase`.
Do not keep a list of forbidden titles in the repository: such a list would itself leak them.

## Delivery

- Do not leave completed work only in the working tree. Commit and push each logical change as
  soon as its relevant validation passes.
- Never add a `Co-authored-by:` trailer (for example "Co-authored-by: Claude ...") to any commit,
  squash message or PR merge body. Commits are authored by Thomas McFarlane alone. CI
  (`scripts/ci/check-no-coauthor.sh`) fails a PR that contains one.
- Keep commits small and atomic: one intent per commit, with its directly related tests,
  documentation, generated contracts, and migration files.
- Use Conventional Commits in the form `type(scope): imperative summary`. Prefer `feat`, `fix`,
  `docs`, `test`, `refactor`, `perf`, `build`, `ci`, or `chore`; keep the subject concise and do
  not end it with a full stop.
- Push each completed commit to the current branch's configured upstream. Never force-push unless
  the user explicitly requests it.
- Before and after every push, verify the branch, upstream, and repository status. Report the real
  pushed commit hash rather than assuming the push succeeded.

## Deployment configuration (this repository is public)

- Never commit environment data: real hostnames or domains, node names, LAN, tailnet or public
  host addresses, hostPaths, registry hosts, image pins, cluster Secret names or personal paths.
  Use placeholders in code, tests and docs (`example.com`, `<node>`, RFC 5737 addresses such as
  `203.0.113.10`, `/srv/...`). `scripts/ci/check-env-data.sh` enforces this in CI; genuinely
  generic IPv4 examples go in `scripts/ci/env-data-allowlist.txt`.
- Kubernetes manifests and Helm charts here are generic templates with neutral defaults
  (`infra/kubernetes/helm/playarr-dev` renders nothing on its own; its README lists the values).
  Deployment of the server (values, image pins, rollouts) is out of scope of this repository.
- The `regional-image` workflow (release and manual runs only) publishes `ghcr.io/<owner>/playarr:<sha8>`. Consumers pin an image tag in their own deployment configuration; never move a
  pin to an older image.

## Runners

This repository is public: every workflow job runs on a GitHub-hosted runner (`ubuntu-latest`,
`windows-latest` or `macos-latest`). Never add a self-hosted runner, a runner group or a
`runs-on` expression. `scripts/ci/check-hosted-runners.sh` enforces this in CI.

## Merging

PRs target `main` directly. The `ci-required` ruleset protects `main` and must pass before a merge. The `integration/parity` branch is retired. Agents do not merge PRs, and this repository uses no `ready` label.

## Changelog

- **Do not edit `CHANGELOG.md` in a PR** (it is a merge-conflict hotspot; CI rejects such PRs).
  Add one fragment file per change under `changelog.d/`, named `<slug>.<category>.md`
  (categories: added, changed, fixed, removed, security, deprecated, documentation, performance,
  testing), containing one or more `- ...` bullets. The `Fold board` workflow folds fragments into
  `## [Unreleased]` and deletes them after they land on `main`. See `changelog.d/README.md`.
- Include user-visible behaviour, fixes, security changes, operational changes, tests,
  documentation, generated contracts, and developer workflow changes.
- A change whose only purpose is to maintain the changelog or task board does not need to describe itself.

## Task tracking

- Live Momento (`PlayarrApp/playarr` via `ais-mcp`) is the single source of truth for task tracking.
  Root `TASKS.md` and `tasks.d/` are retired after full migration to Momento; never recreate or restore them.
  CI (`scripts/ci/check-fragments.sh` and `scripts/fold-fragments.mjs --check`) rejects `TASKS.md` and `tasks.d/`.
- A task's reference is `<epic>.<task>` (for example `3.9926`, or its Momento ID `mo-...`). Agents name
  tasks by reference in commit messages, PR titles and bodies, chat and reports.
- Every `in_progress` and `in_review` issue in Momento carries an owner and an ETA (`YYYY-MM-DD HH:MM ICT` / UTC ISO-8601).
  Revise the ETA as soon as it slips. Work nobody is doing stays `todo`, `blocked`, `blocked_on_owner` or `parked`, never a stale `in_progress`.
- Record owner actions as `blocked_on_owner` in Momento with the exact decision or command needed, and clear when done.
- Add every newly discovered unit of work, blocker, follow-up or bug to Momento immediately. Do not leave
  work only in chat, logs or hand-off notes.
- Update each active Momento issue's status, owner, PR URL, notes and concrete evidence as work starts,
  progresses, becomes blocked or completes. Keep Momento current during the work rather than reconciling it only at the end.
- Any agent working in this repository must read and maintain the live Momento board; when delegating work,
  include the relevant task reference (`<epic>.<task>`) and require status/evidence to be returned for Momento.
- The `Fold board` workflow (`fold-board.yml`, `scripts/fold-main.sh`) folds pending `changelog.d/` fragments into
  `CHANGELOG.md` on every push to `main`, committing with a `Board-Fold: yes` trailer (exempt in `check-fragments.sh`).

## Safety before committing or pushing

- Inspect the complete staged diff with `git diff --cached` and run `git diff --cached --check`.
- Scan every staged change with `gitleaks git --staged --redact`.
- Never commit secrets, credentials, tokens, private keys, personal data, local databases,
  downloaded models, caches, browser-automation state, build outputs, or environment-specific
  scratch files.
- Use placeholders in examples and documentation. Do not publish private hosts, private media
  identifiers, personal absolute paths, or real account details.
- If a safety check finds a possible exposure, stop and remove or sanitise it before committing.

## Validation

- Run the narrowest relevant checks before each commit, then run the repository's broader
  validation before the final push.
- Do not claim a test passed unless its command completed successfully in the current worktree.
- Preserve unrelated user changes and never use destructive Git cleanup commands to make a commit
  easier.

## Scrolling and directional navigation

- Use a real browser scroll container (`overflow: auto` or an axis-specific equivalent) for every
  viewport that can overflow. Do not make content reachable only through focus-driven or
  arrow-driven JavaScript scrolling; mouse wheels, scrollbars, touch dragging, and trackpads must
  work without focus.
- Mark shared and nested scroll viewports with `data-tv-scroll-container`, their
  `data-tv-scroll-axis`, and a stable `data-navigation-scroll-key` when their position must be
  restored. Fullscreen surfaces may lock the page root only when every overflowing panel owns a
  native scroll viewport.
- In spatial navigation, single-line text inputs must release ArrowUp and ArrowDown so focus can
  leave the field after an on-screen keyboard closes. Preserve Left and Right for caret movement,
  and preserve native arrow behaviour for textareas, selects, number inputs, and range inputs.
- Add regression coverage whenever the shared scroll-root or form-control arrow policy changes.

## React — prefer derived state over effects

Follow [You Might Not Need an Effect](https://react.dev/learn/you-might-not-need-an-effect). This is a
performance rule as well as a correctness rule: every `useEffect` → `setState` pair is an extra
render (and under TV remote navigation, often a long task).

- If a value can be computed from props or existing state, **derive it during render** (or with
  `useMemo` when expensive). Do not store it in `useState` and sync it from an effect.
- `useEffect` is for **synchronising with external systems** only (network, subscriptions, DOM
  measurement APIs, timers, imperative third-party widgets). It is not for chaining React state.
- Event handlers (and focus/scroll handlers), not effects, should drive state that changes because
  the user did something.
- When props reset local UI (e.g. route `kind` changes), adjust state **during render** with the
  “store previous prop” pattern, or remount with `key={...}`. Do not `useEffect(() => setX(...), [prop])`.
- Prefer one source of truth (focused index, selected id, filter) and derive windows, labels,
  “is-selected”, empty/loading flags, and secondary chrome from it.
- Reach for `useEffect` only after ruling out: derived value, `useMemo`, event handler, `key` reset,
  or lifting state up.
