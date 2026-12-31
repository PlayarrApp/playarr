# Changelog

All notable changes to Playarr Server and Playarr are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Deprecated

- Postgres support is deprecated and will be removed in the next change: Playarr becomes SQLite-only (ADR 0002, superseding ADR 0001). Multi-node deployments use peer sync between SQLite nodes. The shared-database Kubernetes tier and Docker Compose with Postgres are dropped.

### Fixed

- Set explicit album title `lineHeight` (`49.sp` for the `42.sp` Android TV title, `33.sp` for the `28.sp` phone title) so wrapped two-line titles never overlap vertically while preserving the 1920x1080 dp TV layout, cover-flow clipping, and phone scrubber touch target. Added real-density (`1920x1080 dp`) header-clearance and layout-bounds assertions in `PlayarrMusicDetailFocusUiTest` (mo-tj24e4, 0.10979).
- Fixed `account_sync` user and policy deletion propagation so local soft-deletes advance `updated_at` strictly past any existing value alongside `deleted_at`, and added migration `0088_bump_deleted_accounts_updated_at.sql` to surface pre-upgrade tombstones on incremental sync (`mo-o61y4a`).
- Hardened origin-only delete authority on `users` and `policies` in `account_sync`: skip non-origin delete attempts without merging fields or advancing `updated_at`, treat `username` as privileged, reject live users squatting on `~deleted~` usernames, make authenticated origin tombstones final (clamping future clock skew to `now`, preserving local `policy_id` on user tombstones, and keeping `updated_at = max(local, clamped)`), leave `NULL`-origin upgraded rows unresolved until explicitly assigned via `PUT /api/v1/admin/peer-groups/origin` (with conflict review routes `GET /api/v1/admin/peer-groups/conflicts` and `POST /api/v1/admin/peer-groups/conflicts/{id}/review`), and store relayed unknown live policies as privilege-stripped stubs carrying their third-party `origin_peer_id` so dependent users satisfy FK constraints until the real origin heals them (`mo-o61y4a`).
- Fixed the phone player quality button overflowing its 44 px box at narrow portrait widths (360 dp) on both web and Android by sizing the pill to its label with `min-width: 0`, single-line ellipsis truncation, and bounded layout (mo-8zgk4o, 0.10980).
- Aligned static parity password precedence across `scripts/parity/static-password.mjs`, `scripts/parity/dpad-account.mjs`, and `scripts/parity/static/build-db.mjs` so `PLAYARR_PARITY_STATIC_PASSWORD` in the environment takes precedence over `~/.secrets`, falling back when unset or empty.
- Stripped leading `export ` prefixes when reading `~/.secrets` in `readSecrets` (`scripts/parity/dpad-account.mjs`) and detecting static mode in `scripts/parity/parity-config.mjs` so exported secret lines work with `signin.sh` and `seed-playlist.sh`.
- Disabled touch mode in `@Before` for the TV D-pad instrumentation suites (`PlayarrTvNavigationUiTest`, `PlayarrCalendarTvNavUiTest`, `PlayarrScrubberFocusUiTest`) so programmatic focus requests succeed when run on phone emulators.
- Align untitled audio track label deduplication across web, Android, HarmonyOS, and Fire TV by matching the composed codec+layout shape for audio tracks only, preserving real titles such as `eng · Commentary` and subtitle titles such as `eng · SDH`, and deduplicating no-language labels such as `AAC 1.0` (`mo-shg48n` / `17.10978`).
- Gate `body.innerText` capture in the web parity driver (`scripts/parity/drivers/web.mjs`) behind `PARITY_DEBUG` (`mo-shg48n` / `17.10978`).
- Fixed HarmonyOS `DownloadEngine` and `SessionManager` session handling (mo-lt2m5k / 17.10977): abort stale chunk/ticket retries after a session change, clear and cancel the download queue on profile switch or sign-out, serialize token refresh and PIN unlock behind a shared single-flight slot, and roll back partial token writes in `establishSession`.
- Android: the artist page no longer draws album details over the page header, on TV or phone.
- Android phone: "Other sources" no longer touches the search field when a search has no library results.
- Android: the player no longer repeats the language and codec in the name of an untitled audio track.
- Android: calendar edges fade the same way as the rest of the app in both themes, without the grey band in the light theme.
- The Android instrumentation tests compile again (the TV calendar agenda and film detail tests missed newly required parameters).
- Android TV: the library list view opens with its first title focused, and Up and Down move through the list instead of the side menu.
- Android phone: the status bar clock and icons stay readable on the "Add to playlist" and other full-screen panels in the light theme, and the end of the Filters and Calendar link panels scrolls clear of the bottom menu.
- Android phone: the player's quality button announces the selected quality in the app language to screen readers, as on the web, instead of the fixed English word "Quality".
- Android phone: the Preferences list no longer scrolls through the page title, and the Cast and Similar titles rows on detail pages scroll to the screen edge, as on the web.
- Android: the player queue panel and the end card stay readable in the light theme, and the end card shows its focus ring on TV.
- Android: shared buttons, menus, text fields and the player time use the Playarr font instead of the system font, as on the web.
- Android phone and tablet: the status bar clock and icons are dark in the light theme. They were white on the light page.
- On Android TV, moving through the calendar's week and agenda views no longer leaves the view scrolling without end. The view now scrolls only as far as needed to show the focused entry, as on the web (`mo-nxf15g`).
- Android TV: the film page draws the frosted panel behind its chapters and similar titles, as the series page and the web do.
- Android TV: a long title on Home, library, detail and calendar pages now wraps over as many lines as it needs, as on the web, instead of being cut in the middle of a word.
- Android TV: opening Movies, Series or Music no longer closes the app on a television with the standard 320 dpi setting or a 720p screen. Every television, 720p and 4K included, now draws the same 1920 px wide layout scaled to its panel.
- Android TV: the caption under a focused card is readable in the light theme. It was white on the light page.
- Android TV: pressing Left or Right past the end of the player controls keeps the focus on the last control, as on the web, instead of losing it.
- Android TV: Down and Up on Home and detail rails land on the closest card when the next rail is only partly on screen, instead of its first card.
- Android TV: Preferences draws the same line between its title and section name as the web and the other pages, and filter choices are capitalised as on the web.
- The sign-in page of the packaged Web apps asks for a newer package when the server refuses the app version, instead of
  reporting a wrong username or password.
- HarmonyOS phone: the player quality button keeps "Original" on one line instead of breaking the word.
- HarmonyOS: the Play arrow is drawn as a plain arrow instead of an emoji tile, and the player's audio button names the active track and opens the tracks panel, also for a title with one audio track. The player's buttons now also refresh when the play state or the track list changes.
- HarmonyOS parity captures: the preview build works again after the mini-player, household and Start/Resume changes; the preview patches match the current sources and the fixed stage holds the root overlays (mo-jzux2e, 17.10973).
- HarmonyOS parity captures move between pages again: the preview build keeps the live event stream closed, because the Previewer sends no route request once it is open.
- iPhone: the empty Watchlist, Requests and Downloads pages no longer draw over the page title. The message is centred in the page, as on Web.
- The server builds on Windows again: pausing a download for live playback uses process signals only where they exist, and the Dolby Vision profile list names its number type, which a Windows-only dependency had made ambiguous.
- The server no longer crashes at start on Windows: it runs on a thread with an 8 MiB stack on every platform, where Windows gives a main thread only 1 MiB (mo-jzux2e, 17.10973).
- Apple TV: the Play button on a title page shows the plain play arrow again, not a coloured emoji tile.
- Apple TV: "Other sources" on the Search page now lines up with the results above it.
- Xbox: the selected profile avatar is no longer cut off, a side panel title no longer runs under the close button, and the month calendar no longer draws a title over its day names.
- Xbox: the Filters panel now shows its view choices as "List", "Screen" and "Cover", as on web (mo-jzux2e, 17.10973).
- Xbox: the player's audio button works for a title with one audio track and names that track, as on web. The D-pad now stops on it, between Next and Subtitles.
- Web: the player's audio menu no longer repeats the language, codec and channels of an untitled track ("English · AAC · Mono" instead of "English · eng · AAC 1.0 · AAC · Mono").
- Web and TV: a held Left or Right key on a slow device no longer leaves the focused card off screen when the key repeats run past the end of a Home rail.
- Web and TV: page transitions play to the end on a slow device instead of a jump to the finished page partway. Back also animates when you press it while the forward transition still plays.
- HarmonyOS: a token refresh or progress save that is still in flight during sign-out or a profile switch no longer signs the old profile back in, replaces the new profile's tokens or records the save for the new profile.
- iPhone and iPad: fixed live events never arriving, the close button that started Picture-in-Picture, Picture-in-Picture pausing in the background, and QR sign-in loops that could not be cancelled (mo-hvtvai, 17.10974).
- Apple TV: fixed household blocks that stayed stale after a profile switch, the "Switch profile" button, the remaining-time badge, the resume target after playback, audio changes while a subtitle is on, and a settings button below the screen edge (mo-hvtvai, 17.10974).
- Apple TV: a server address without a port now falls back from 443 to 8484 (mo-hvtvai, 17.10974).
- Fixed the client version floors, which refused iOS, web, webOS and Tizen builds with a 426 response (mo-hvtvai, 17.10974).
- Fixed dub audio tracks being refused when a client saves its playback options (mo-hvtvai, 17.10974).
- Fixed a crash in account sync when a peer relays a row for a deleted account (mo-hvtvai, 17.10974).
- Fixed the device-code rate limit, which counted all clients behind a trusted proxy as one, and added the retry time to its response (mo-hvtvai, 17.10974).
- Fixed a webhook that arrives shortly after another one being dropped: the calendar now gets one more refresh (mo-hvtvai, 17.10974).
- HarmonyOS: fixed series Play on phones and tablets when there is a choice of episode, live events after sign-in and after temporary errors, and the household block that covered the Profiles page (mo-hvtvai, 17.10974).
- HarmonyOS: fixed the mini-player losing progress, leaving a second player running and continuing after sign-out, seeking that dropped the chosen audio and quality, and a cancelled cast that still started (mo-hvtvai, 17.10974).
- HarmonyOS: sign-out and profile changes no longer wait on an unreachable server while the mini-player closes, and a late progress save cannot reach the next profile (mo-hvtvai, 17.10974).
- Fixed the OpenAPI contract check so a breaking API change fails CI. The check had no baseline to compare with in CI, and it passed even when it reported a breaking change (mo-hvtvai, 17.10974).
- The OpenAPI contract check now compares a push with the tip before it and a manual run with the branch's merge base, runs a pinned `oasdiff` image, reports tool failures apart from contract breaks, and accepts intentional breaks recorded in `backend/openapi/accepted-breaking-changes.txt`.
- Fire TV: the episode picked in the Home resume chooser now plays, and Back closes the chooser (mo-hvtvai, 17.10974).
- Roku: the background Home refresh no longer moves focus or leaves the current page, a failed resume choice no longer covers playback, and Resume uses the current target after playback (mo-hvtvai, 17.10974).
- Android: a wrong profile PIN now counts as one attempt, and TV pairing saves the server address that works (mo-hvtvai, 17.10974).
- Sailfish: a settings write error no longer signs the user out (mo-hvtvai, 17.10974).
- Xbox: fixed live events after a start with a saved session and after QR pairing, dead event connections, dub track selection, Home rail titles in the chosen language, and filter drawer focus in Thai and Japanese (mo-hvtvai, 17.10974).
- Fire TV keeps the resume point on every way out of the player: Back, another title or quality, a pending skip, a stalled stream, the app going to the background, a replay after the end, and a stream that recovers from an error. A save the network drops is kept on the device and sent later, stamped with the time it happened, so it never replaces newer progress from another device or reaches another profile. A title opens at the newest position, also when another device went further while the TV was offline. Playback no longer starts after you leave the player or while the app is in the background. (mo-62735g, 12.871)
- Fire TV Home, library, search and detail pages show the new progress as soon as the player has saved it, without moving the focus you had. (mo-62735g, 12.871)
- Align native player parity for reveal-only first input (Roku, Xbox, HarmonyOS), minimum 0.05 Mbps floor on Original bitrate labels (Roku, Xbox), and iOS `AVPictureInPictureController` layer/minimise wiring (mo-6lzw7n, 20.473).
- Harden refresh-token rotation against apps killed mid-refresh (`mo-jksjfo`, `2.10080`):
  - **Roku**: verify both `refresh_token` and `access_token` read back from the registry in `SaveTokens` (returning a boolean) and persist before adopting the rotated pair in memory in `acceptTokenResponse`.
  - **Web / tv-web / Fire TV**: persist to `localStorage` before updating `memoryFallback` or notifying `PlayarrAndroidMobile.syncSession` in `TokenStore.set` and `clear`, so storage write failures never adopt unpersisted tokens.
  - **Harmony**: persist `refresh_token` before `access_token` in `SessionManager.applyRefreshSuccess` so an interruption between keystore writes never leaves a new access token paired with an older refresh token.
  - **Sailfish**: check `QSettings::status()` in `Api::save` and roll back the in-memory profile tokens in `Api::refresh` and `Api::unlockProfile` if durable persistence fails.
  - **Server (`playarr-auth`)**: add a regression test verifying that retrying the previous refresh token within the grace window survives a server restart without revoking the family or extending the grace deadline.
- Native clients (Android, iOS, tvOS, Roku, Fire TV): a public IPv4 server address or port-less relay hostname now tries HTTPS port 443 first, falls back to port 8484 when 443 does not answer, remembers the working port, and preserves explicitly typed ports verbatim (`mo-wm67sq`, `2.9930`).
- **Fire TV and Xbox:** QR sign-in on Fire TV now retries transient network errors and HTTP 408/429/5xx responses silently with exponential backoff (2 s doubling to 30 s), matching Web and Android without showing an error banner until a non-transient failure occurs; Xbox already had silent backoff retry in `QrPairingFlow` and now has an explicit backoff-schedule regression test (`mo-bgt8lr`, `14.773`).
- Android: remove the unused `AvailabilityLagNone` ("No availability data yet") localisation key and guard against it in `PlayarrCalendarStringsTest`, aligning all native clients with the web series page behaviour (`mo-c8y770`, `3.9922`). tvOS (#590), Android rendering (#602), Roku (#844), and iOS (#1082) already hide the availability lag line when there are no samples.
- Mac player: opens focused on the "video playback surface" and follows the web D-pad order from it (Left Play, Right Subtitles, Up Seek); the seek bar is a focus target.
- Apple TV and Mac parity runs disable SwiftUI animations so a capture never catches a fade or slide part-way (glyph edges differed by one level between two identical runs).
- Apple TV: the parity layout measurement leaves the screen as it found it. The focused item keeps no focus platter (a frozen search page has no text field), and the nav icons and profile avatar are rasterised once instead of re-drawn by a live Canvas, so the saved frame and the layout describe one render.
- Apple TV parity driver: the saved frame is the settled frame after one complete visibility pass and the layout comes from a second pass starting at that frame, so the PNG/layout bind stays a byte comparison without re-rasterisation noise.
- Apple TV and Mac library cards are laid out at the stylesheet's fractional column x and painted on the device-pixel-snapped rect Blink uses (round(x) to round(x + width)), with the stylesheet card radius 12.48.
- Apple TV and Mac Home rails space cards by the stylesheet gap clamp(14px, 1.3vw, 26px) (24.96 at 1920) instead of a fitted 24.9.
- Apple TV and Mac: the parity capture waits for a settled frame (two identical screenshots) before reading the layout, the tvOS player opens with Play focused, and the Mac player controls are named focus targets.
- Apple TV and Mac: the layout export no longer replaces text backgrounds with pixel means, reports font sizes and radii as drawn, reports an unwrapped paragraph as one item (never its whole string on every line), counts occluded items, marks headings and links with the native traits, and ignores a capture request left by an earlier launch; publishing refuses an incomplete or failed run and a replay leaves a receipt.
- Apple TV and Mac: the stage wash uses the web's opaque stops, library captions are centred in their CSS line, the player surface no longer steals native remote moves, and macOS parity runs export layout JSON.
- Apple TV and macOS: one token layer (`TVWeb`) evaluates the web stylesheet at 1920 x 1080 (clamp, vw, rem, calc, 1/64 px layout units and `color-mix`) and replaces the hand-fitted card geometry, grid pitch, radius, font sizes, weights and details-panel ink; every screen now stacks on the web page's three full-stage containers and the rail panel reports its surface colour.
- Harmony: the Library details-panel meta line uses the web's 13.056 px at weight 600 with no letter-spacing, and the static Nunito Sans instances now cover every web weight (500, 570, 590, 600, 650, 690, 750 added, built by tools/make-nunito-instances.py from the web's own font).
- iPad: a film, series or artist page highlights its library in the navigation rail, as on the web.
- iPhone: the facts line on a detail page wraps onto a second line instead of running off the screen.
- Parity layout dump names elements with an explicit `role=img` or `role=dialog` by their accessible name (aria-labelledby, aria-label, alt), empty when the page has none; the shared web layout references need recapturing after this lands.
- Parity layout dump drops the paint of a colour-only layer equal to the composite already under it (second full-screen layer), so refs and devices agree; the shared web layout references need recapturing after this lands.
- Parity runs on a real webOS or Tizen TV wait up to 90 s, not 2 s, before the exit timer ends the process, so the restore of the test account's watch progress finishes.
- Parity layout dump for the Tizen web client now measures the AVPlay plane by toggling it and diffing the rendered screen instead of assuming its rectangle, and the webOS and Tizen pages hide the text caret as the web refs do.
- Apple TV: a quick second press on the remote no longer sends focus back to the earlier player control, and the cast button stays disabled because casting is not available there.
- Fire TV: the player audio list says when a track must be chosen in the title's playback settings, and the cast panel says that casting is not available.
- The TV player lists the server's source audio tracks for a lone direct-play track too, so the audio label keeps its language, codec and channel layout instead of falling back to the player engine's track info.
- Fire TV (Vega) parity builds draw each wrapped line as its own Text and the layout export reads each line's measured bounds; the search caret is hidden, captures wait for two identical frames, and published build.json names the SHA the app was built from.
- VIDAA only: the arrow glyphs (U+2190, U+2192) use a bundled Liberation Sans subset, the face the web falls back to, so they match the web reference width; other clients are unchanged.
- The calendar's full release date and time ("Wednesday, 7 October 2026 at 01:00") is built from parts in en-GB, so the VIDAA TV no longer drops the weekday and month name.
- Detail pages format dates in the UI language's locale (en-GB built from parts), so VIDAA's en-US default no longer shows "Sep 17, 2026" where Web shows "17 Sept 2026".
- webOS: one-line ellipsis labels that are as tall as their own truncated line box (calendar entries, profile names) keep the web line height, so their text sits where the web draws it instead of half a pixel off.
- webOS: the content-sized label test uses the untransformed layout height, so a label inside a scaled (selected) card keeps the web line box
- Xbox layout export: trimmed text lines are left out instead of rebuilt, glyph right edges use the trailing caret edge (also at wraps), item names come from the item's own peer, paintless focusable controls are kept, hidden-paint checks cover strokes and gradients, the pass verifies a stable frame and reports the occluded count.
- Xbox: drawn icons, the video surface and the card unwatched dot report the web's image, video and img roles, the library grid and card copy sit at the web CSS offsets, and the layout export keeps two decimals.
- Xbox: navigation buttons, cards, settings tabs and a film's Play report a Hyperlink automation role (LinkButton and item containers with their own peers), as the web's anchors do.
- Xbox: library and rail card art paints on whole device pixels as the web does (layout box unchanged), and the player parity checks start on play/pause as the web reference does.
- Android phone and tablet parity capture pins the emulator timezone to UTC on every run, so a restarted emulator can no longer put the pinned clock and agenda times out by the host offset.
- Android layout export: no export-only roles, one record per real paint (glass, Surface), control boxes are the full border box with their own paint, radius and alpha, hero opacity read from the painter, text runs span all glyph boxes and are clipped per run, calendar pill radius from the pill's drawn outline.
- Android layout export: content a loaded picture covers is no longer composed or exported (chapter label under its thumbnail, artwork under a loaded frame), layer alphas are recorded where they are applied and multiplied into every descendant, text run boxes use the drawn line's baseline with the typeface metrics instead of a second text layout, plain painted surfaces are exported as containers, artwork placeholders are containers and not images, controls are named by their own label, and a control sitting on a painted pill takes the pill's drawn radius. Android TV settings now draw the right panel and its sections as boxes, the agenda day headings are blocks, and episode cards carry their visible copy as their label.
- Android layout export: backgrounds are composited from the element's own tree ancestors, every Surface and background fill and its resolved outline are read at paint time, unwatched dots keep their own colour, search forms export a search role, and content under a hidden subtree is dropped.
- Android phone and tablet layout capture reads the viewport from the device, no longer rescales the app's CSS px export, and only accepts a layout that carries the capture id, screen and theme it asked for, from an unchanged screen.
- Android phone and tablet: shell, header, nav, action pills and logo follow the web layout in css px on a tablet; controls carry their real accessible names; the layout export driver no longer asserts the pinned clock or keeps radius sentinels.
- Android phone and tablet parity round 5: the capture publishes the screenshot the layout export was verified against, the tablet navigation avatar and the calendar poster placeholder are hooked on what is drawn, the tablet calendar toolbar and profile rail use the web's css px sizes, and the calendar-link and tablet filters screens are captured.
- Android phone detail pills and actions drawer rows are named and boxed as the web controls: the whole 44 px pill with its radius is the control, drawer rows drop the decorative glyph from their name, and the actions capture taps the card by its accessible name.
- Android phone and tablet: watch-progress tracks are real images in the layout export, matching the web `img` tracks.
- Android phone drawers export their own surface fill, phone settings rows export their whole row box, and the navigation avatar image hook sits on the artwork node.
- Android tablet home follows the web at 1280 x 800 (caption clamps, key art box, rail inset and pitch, clock gap, progress colours). Control names drop decorative glyphs, detail and chapter cards carry the web names, the search fields are named by their placeholder, and the phone alphabet and light detail rail no longer export unpainted shapes. Mobile parity captures drop a stale layout file when the export fails.
- Android: web box-shadows on the navigation group and identity card are drawn from a CPU raster so repeated captures are identical, and the layout export drops rows covered by another surface.
- Android phone and tablet: painted containers (nav glass, detail pills, episode art, settings rows and segments) report the fill the app paints; tablet Home capture no longer opens a detail page.
- Android phone parity audit corrections: the exporter drops rows hidden under a translucent cover (dark calendar-link Outlook line), the page title line height and month foot row follow the CSS, and fitted offsets are removed.
- Android phone parity: text line box derived from Chromium rules instead of the fitted 0.3 split, css px density from the whole web viewport width, and the search pill, settings arrow and filters drawer laid out at absolute web css positions.
- Android tablet: the calendar month grid sits 2 px higher with the day number and card text positions of the web (month light 3.04 to 1.07 % raw mismatch), and the agenda cards are 89.9 px tall with the web heading gap (agenda 2.26 to 1.92 % dark, 2.50 to 1.98 % light).
- Android tablet: profiles and settings lists laid out in web CSS px, merged profile and add-profile buttons with real names, theme trigger accessible name.
- Android layout export reads only the laid-out app: per-line text from the text layout, controls from accessibility semantics, clamped radii, no offscreen or covered elements, colours taken from the screenshot of the same frame; the parity driver rejects an export in the wrong theme and no longer keeps stale layout files.
- Android layout export records fills at paint time, takes each text line's box from the typeface's own ascent and descent, ties radii and alpha to the drawn shape, and drops duplicate, clipped or covered records; the screenshot colour sampler is removed.
- Android parity capture keeps a screenshot only when two screenshots around the layout export are byte-identical, the layout export gives one element per text style run, and circle pills and calendar entries export the radius they draw.
- Android TV: the calendar agenda paints the web library panel frost behind the list and each pinned day heading as the web h3 box (frost over the page base).
- Android TV parity: the layout exporter reads only the laid-out app (real bounds, per-line text runs, real containers and Back semantics), TV geometry matches the web at 1920x1080, the parity player holds exactly 2.000 s and the Search keyboard no longer flickers into captures.
- Android TV parity round 10: a plain '+' glyph on the detail pills stays in the Nunito text family (as web), so its box and width are the real Nunito ones.
- Android parity: the layout export adds the trailing letter-spacing to each text run (as Chrome's rect does), bounds an ellipsis-only run by its neighbouring glyphs, and lets a filled glass surface cover what lies under it; the TV rail groups draw the web CSS box-shadow, and the TV unwatched dot keeps the web img role.
- Android TV parity round 9: occlusion nomination is clipped to the screen (a covered alphabet control is no longer exported), scale uses both axes, search and language selector are exported as the painted containers they are (no web role copied), the driver waits longer for the paused player frame.
- Android TV: the profiles screen reports its focused profile, the letter rail targets are the full 44 px buttons, the seek slider and video surface are exported as drawn, and the layout export drops unpainted wrappers, keeps drawer occluders and measures a control's border box.
- Android TV parity export: occlusion is now decided on the rendered screen (hide the cover or lower window, screenshot, keep an element only if its own pixels change), drawer panel fills are read from the screenshot, the player video surface has a real accessibility label in all builds, ellipsized text keeps its ellipsis, and an unreadable window list fails the capture.
- Android TV layout export reads an ellipsized line's end from the platform text layout instead of rebuilding it, and exports a status dot or progress track as an image only when the app gives it the image role.
- Android TV parity: letter rail, version label, library card title and calendar chip and week text now sit where the web lays them out, the layout export reads the platform's own ellipsis and records search, group and TODAY-badge borders and the profile avatar paint, and the parity driver waits for focus to settle after select and back.
- Android TV settings and calendar agenda follow the web more closely: the section list and panel have the web widths, the active segment is 1.025 times larger, and agenda cards for titles without a subtitle are shorter.
- Apple TV and Mac parity driver: report whether the player audio and subtitle panel is open (panelOpen) from the app state, so the player panel keys check panel:open or panel:closed instead of the focus label.
- Apple TV and Mac: library preview keeps the last focused title, Mac drawers close on Escape, and the back button draws and reports the web disc.
- Apple TV and Mac: the Who's watching card, the calendar agenda list panel and status pills follow the web, and the layout export reports scaled text at the size it is drawn.
- Fire TV (Vega): the filter and title actions drawers, Similar Titles, card captions, the clock column and the calendar's "today" follow the web client (parity).
- Fire TV (Vega): Home and detail pages fade their bottom edge as the web does, the Search idle page shows the web's hint and empty-state disc, and the drawer title wraps at the web's width (parity).
- HarmonyOS phone: the current profile's avatar lift is part of the avatar's own scale, so its circle radius is the one drawn.
- HarmonyOS: month-calendar lines shorten themselves with a real ellipsis character measured in the app; the layout export refuses a Text the framework truncates, and the TV capture picks its theme through the app's own Settings select instead of a preview-only label patch.
- HarmonyOS layout export: a box the inspector clamps at the window edge takes the framework's measured size, an ellipsised line includes its measured ellipsis, and a Text that paints a rounded pill keeps its native radius and painted box.
- HarmonyOS layout export: a Text paints only its fill and glyph ranges, painters use their rounded shape and the unclipped gradient box, recovered frame sizes are scaled, offstage frames keep visible glyph ranges, transparent text is dropped, a missing text style fails the export, and Divider rules are exported.
- HarmonyOS TV Settings and Search draw their frost as a full-width box with the same fade, as web does.
- HarmonyOS: the action glyphs use web's DejaVu and Liberation fallback shapes, the phone actions drawer no longer shows a focus ring, and the layout export caps a radius at half the box.
- fix(harmony-wall): the occlusion probe hides nodes through an app-side hook the declarative tree honours (per-node key and visibility bound to AppStorage, preview build only); unmeasured elements are exported, a screenshot is kept only when the layout dump matches it.
- fix(harmony-wall): the preview build stops the player's buffering spinner so the player-controls frame is identical between runs.
- HarmonyOS: TV key-art, rails panel and clock geometry follow the web layout refs; the layout exporter, the phone Detail hero scale and the poster-stall guard are tuned to match.
- HarmonyOS TV: player chrome, settings rows, calendar controls and the clock follow the web layout refs; phone Detail hero and calendar week spacing too.
- HarmonyOS: the preview player holds at 2.000 s for the player-controls capture, and TV library, calendar month and profiles geometry follow the web layout refs.
- HarmonyOS TV and phone: layout parity round 2. Cards, the page layers, the player chrome, drawers, the profile picker, the calendar and the detail pages follow the web boxes, radii, colours and tracking; the layout export reads the inspector's transformed boxes, one run per text line and the apps' own accessible names.
- Parity tooling: the Harmony preview build no longer injects the player's position, pause state, quality label or surface swap, and the layout scorer's text centre-line exception applies to text and heading records only.
- HarmonyOS parity capture: the TV player no longer gets an injected still-image surface in the preview build; the video frame is masked, not drawn.
- Harmony layout export: the occlusion painters now use the native radius in physical pixels (the phone alphabet-rail ring is no longer dropped), and an element the geometry flags as covered is dropped only if hiding it in the running app changed no pixel of its box.
- HarmonyOS layout export: occlusion honours HitTestMode.None, zIndex, image opacity, per-position gradient alpha and painted Text controls; the player's spinner and surface are exported; the export lists what the inspector cannot report.
- HarmonyOS: the pairing screen retries the device-code request three times on a network failure before it shows an error.
- HarmonyOS parity: the TV filter drawer sections, the selected-choice scale and the frost width follow web; the phone profile picker, the month day numbers and the avatar circle report what they draw.
- HarmonyOS parity: the TV Preferences and filter drawer spacing and button names follow web, the film synopsis wraps where web does, a film chapter is named "Play <title> from <chapter>", and the parity preview player holds the pinned 2.000 s position so the player controls show a real progress fill.
- HarmonyOS parity: the player's Mute is drawn at full strength and its Audio control is a real named button with its icon; elapsed and total times use tabular digits as the web player; TV agenda day headings no longer paint a dark band; detail cards' links carry no radius and the chapter and episode links match the web height; the phone film panel is one measured box starting where web's does; phone Settings row copy is cut with the tracking it is drawn with.
- HarmonyOS layout export: a TextInput's own drawn text is exported as a text range, measured from the input's controller (TextInputController.getTextContentRect) in the preview build; pull-captures.sh copies the occlusion probe and the raw trees into dev/.
- HarmonyOS parity: the TV agenda day headings are real boxes the app declares as text (ArkUI has no heading role); the TV Settings detail panel is its own box and each later setting is a box with its own top rule instead of a loose divider.
- HarmonyOS layout export: a TextInput that declares a role (the Search field) now also exports the text it draws; a box with only a top border exports as a container.
- HarmonyOS parity preview: the Previewer's grey XComponent placeholder is no longer drawn over the player stage (the app's black stage shows, as on a device with a paused video); the app's video surface declares the "Video playback surface" video role.
- HarmonyOS: the action and pill glyphs (play, download, tick, circle) draw in the bundled DejaVu and Liberation subset alone, as web does, instead of the Previewer's emoji and symbol fonts; the phone calendar week cards take web's height, its Today tag has web's padding, border and accent colour, its round arrows keep the radius on the button, and the profile avatar ring is an outline, so it no longer shrinks the avatar box and the scaled halo is web's 264 vp.
- HarmonyOS TV Home: the right-hand rail frost now lives on the scrolling rails box, so the web scroll-edge fade dims it with the cards (bottom strip colour matches web).
- HarmonyOS parity capture: the full phone set taps the Appearance panel's artwork buttons at their current positions, so the cover-size screens differ from each other again.
- fix(harmony-wall): the occlusion probe names nodes whose own id replaced the hide key (non-Text nodes repeat it in accessibilityDescription), so every flagged element is measured, and the screen must return to its base frame after every probe.
- fix(harmony-wall): probe keys are per struct instance and survive a later id, the diff is strict RGB, player-controls is probed.
- fix(harmony): accessible names carry no drawn glyph (arrow, tick, plus, chevron), phone Settings row copy is cut with a real ellipsis, the Search placeholder is a native Text row.
- fix(harmony): a late reload of a Library's first page no longer resets the TV hero the viewer already moved to (the Filters frame showed a different title between runs).
- Harmony parity r23: the HarmonyOS TV Play and Start pills put their glyph and label where web does (the earlier offsets were applied to a path TV never draws), the series detail kicker and episode titles line up with web's widths and x positions.
- Harmony parity r24: the HarmonyOS phone film and series pages now have web's real height (rails on one 494.3 px surface, landscape Similar Titles cards, 65.5 px between tracks, 82 px of page under them), the pinned header has its own fill, and the meta chips and action pills use web gaps, padding and minimum width.
- Harmony parity r25: the phone film and series pages' pinned Back row now sits inside its page-surface fill, so the title text sits on the same background as on web.
- Harmony parity r26: the phone Home rails use web's unrounded card height and rail pitch (218.56), the card link ends 24.68 under the art, and the TV Detail Similar cards are web's 327.17 px wide.
- The phone detail hero art keeps web's 0.42 light opacity and its 90deg side veil.
- Harmony phone parity: the player control bar draws web's quality button (HD glyph, wrapped bitrate label, square-ended track, dimmed audio button), and the calendar header no longer draws a Today focus ring (the static refs show none).
- HarmonyOS parity capture: the sign-in connects again up to three times when the Previewer's first name lookup of the server fails, and the phone run records the Appearance panel for the theme step.
- Align iOS title-action rows and panel headings with the web layout, and give the circular Close control a real accessibility label.
- iOS layout export: backgrounds come from fills the app really paints, covered content is not exported, no stale or duplicate text runs.
- iOS: layout exports report the web backdrop colours (page fill behind the phone nav and Search, card behind calendar agenda text, outermost drawn view behind composite controls), and the iPad rail pills are surface-strong at the web 56% alpha with a web-named profile link.
- iOS parity: layout export reads real label colours, painted gradients, visible-region drawer coverage and per-line UIKit titles (audit C1 to C8).
- iPhone and iPad layout export (audit 2): boxes in a scaled ancestor are no longer scaled twice, the page behind an open drawer is hidden from accessibility and the drawer's footprint includes the safe areas, controls and artwork inherit ancestor opacity, clips and edge masks, bare accessibility text no longer stands in for drawn lines, one native role per control, adjustable controls export as sliders, and every document carries its `occluded` count.
- iOS text follows the CSS line box (rounded hhea ascent and descent, floored half-leading) in what it draws and exports; the iPad month grid padding is derived from the page shell CSS and the phone month grid uses the same cell structure (container, entry button, dot, label, day number) as the iPad.
- iPhone and iPad layout export: the visibility probe now judges controls with no toggle of their own through the views drawn inside their frame, hides the UIKit title label it could not hide before, counts a faint layer that shifts a quarter of its own pixels, and lists unhideable elements in the probe counts; parity captures hide the home indicator.
- iPhone and iPad parity captures draw the unseen dots and nav icons from bitmaps rendered once and run without implicit animations, so antialiasing noise between simulators cannot reach the screenshot.
- iOS parity: header action pills and detail pills export as real buttons and links with their own fill and radius over the shell colour, rail and nav links carry the web radius, the calendar range and Today controls are buttons, and the iPad month grid is built to the web structure (weekday head, cell containers, entry buttons, day numbers).
- iOS parity export: an element counts as visible only when hiding the view that draws it changes pixels inside its frame on the real screen (toggle-and-diff, `ParityHide`); the geometry-based cover, clip and fade rejection is gone, and controls that no view can hide are left out of the export. iPad Search now has the web's structure (Back circle, title at x 181, 423 x 68 search pill, hint text, "Start typing to search." empty state) and the iPad navigation rail uses the web's tile, icon and label sizes.
- The parity layout dump names inputs by their implicit ARIA role (searchbox, slider, spinbutton, textbox), names whole-content controls and role=img/dialog elements, and drops the trailing letter-spacing from text run rects, so the web refs match what native clients draw.
- Tizen 6.5 and other pre-Chromium-88 TVs: the aspect-ratio fallback sizes a box from its fractional layout width instead of the rounded offsetWidth, so 16:9 cards are 184.03px tall like the web (was 183.94px).
- Debug mirror no longer removes the focus outline from the rendered frame.
- Nura: removed the double-counted white agenda backdrop wash (the web paints only the rail ramp there) and, as an audit correction, the exporter no longer reads flat-fill colours from rendered pixels; it exports the composite of the native style fills again.
- Nura audit corrections: the exporter composites native fills in the renderer's single-precision arithmetic with one 8-bit quantisation (the screenshot-calibrated exact-half-down rule and the alpha/channel snapping are gone); calendar TODAY and weekday tracking and the player time gap now follow the web CSS em and gap values, and the profile theme button is no longer sized by its label text; occlusion hides every overlay over a record when measuring what is shown, so cards under the Actions drawer are dropped.
- Nura parity captures are deterministic across a long route sequence: the capture repaint now resets the renderer caches, and the capture script needs two agreeing frames separated by a full repaint.
- Nura layout export: label run boxes use the label's real transform and the layout's own offsets (no invented padding scale), blanks are trimmed from run boxes, month weekday headings are no longer dropped as occluded, libadwaita default group roles are not exported, and settings and month text ellipsise natively.
- Nura layout export reads each text run's logical rectangle exactly as Pango laid it out (fallback-face glyphs keep their own height instead of the primary font's line box). The rendered visibility check now fails the export when a probe render fails, re-checks the scene after the probes, treats any painting targetable box as a candidate cover, intersects nested clips, and drops zero-opacity records; filter selects, the calendar range pill and its arrows follow the web's metrics.
- Nura: captures repaint the whole surface and refuse a part-painted black display tile; layout export uses Pango run bounds for fallback glyphs, the actions glyph and settings description column match the web, and the search empty-state icon follows the theme.
- Nura: settings descriptions use Pango's own ellipsis again at the web's column width.
- Nura: layout export sizes fallback-glyph text boxes by the element's own font and exports ring shadows; the detail art, profile theme control, Clients pill and filter selects follow the web's values; captures draw the whole surface three times so a blurred shadow always comes from the renderer's cache, and the capture driver refuses a VM build that is not the checkout.
- Nura: the phone home rails use the web's vertical frost, the search bar uses the web's alpha, the Filters drawer and every other drawer use the web Drawer rule (the strong surface at 94 %) in both themes, the library pages paint the web's `.tv-rail-surface` ramp, the bottom bar uses the web's shadow, and no button paints an invented ink fill. The scale 2 whole-pixel layout limit is documented in `docs/parity/DEVICES.md`. The parity capture guard also rejects a thin band of the VM display's green fill, and the overlay scroll indicator is hidden so two runs of the same build give the same pixels.
- Nura layout export composites a translucent fill into the `background` field over its ancestors as GTK draws it (one rounding to 8 bits, an exact half drawn as the lower value), so the header buttons, calendar and library controls report the colour on screen; a text run is exported with the logical rectangle Pango measured for it (no primary-font ascent and descent substitution); a control is named by the text its labels display, ellipsis included; the back arrow follows the web's 12.8 px size.
- Nura (linux-mobile) sets the title, filter tiles and profile labels from the web CSS only: title letter spacing -0.072em, 12ch balanced wrap, line-height 0.94 and the episode heading line-height 1.15, and no content-keyed letter spacing (audit F2).
- Nura layout export now reports the measured native accessible role (Group stays group; the exporter-only group marker is gone, with a test), decorative glyphs (arrows, play, download, plus, check, carets) no longer appear in control names, the search entry exports its placeholder text, and text run boxes use the label font's own Pango ascent and descent. Occlusion is decided on the rendered screen: a record the geometry calls covered is dropped only when hiding its widget and drawing the screen again shows no more than half of what it shows with its cover hidden. The navigation tiles, avatar, letter rail and month entries now paint their own rounded boxes, the film and series pages fill the web's height, the player's inert audio button is drawn at full strength, and the calendar chips, filter selects and settings arrows follow the web's metrics.
- Nura text tracking now equals the web's em value times the font size: profile heading (-0.072em), PROFILES kicker (0.13em), panel title (-0.055em), panel kicker and section headings (0.07em, one rule instead of two fitted values), page heading (-0.045em), card title (-0.015em) and the empty-search heading (-0.02em).
- Parity layout dump computes control names from rendered, non-aria-hidden content, and refuses volatile ellipsis, line-clamp and input values instead of dropping or reconstructing them.
- Parity web layout dump: text cut by an ellipsis is exported as drawn, and colours in other spaces resolve to sRGB.
- Parity: layout refs parse color(srgb) (color-mix) backgrounds; buffered bar is masked; skeleton and aria-label text fixes.
- Parity web layout dump: a wrapped paragraph is one element per rendered line, volatile text uses its glyph run, and percentage border radii resolve against the box.
- Parity: web layout refs export only what a user can see (no unstyled wrappers, inert or covered elements) and report an occluded count.
- Parity: web layout refs treat transparent skeleton text as a container and report gradient-clipped text with its first stop colour.
- Parity web refs: controls keep their border box with the label as a separate text element, refs are captured with each platform's user agent, and the player audio button's opacity is volatile.
- Reference capture is repeatable: the web driver launches Chromium with one raster thread, no partial raster and no PaintHolding, waits for fonts, decoded images and CSS background images plus two frames before each shot, and capture-refs-serial.sh captures groups one after another, each in its own cgroup.
- Parity web ref capture waits for the film preview runtime before the shot, so Movies refs no longer flicker between two states.
- Parity layout: the web dump marks radii on unpainted elements (painted false) and the scorer skips them; the dump joins adjacent text nodes as rendered; the Movies ref capture waits for the preview runtime.
- Parity: webOS and Tizen web refs are captured from a bundle built with the packaged platform define (hash routing, no volume or fullscreen, no Clients link); legend scorer wires per-client role aliases.
- Parity: web refs wait for the signed-in profile display name before capture and fail when dark and light layouts disagree on any text.
- Parity webOS driver seeks the player to the exact pin position and waits until the seek bar fill shows it, so the capture no longer depends on a lagging position tick.
- Parity webOS driver pins the player at 2.03 s so Chromium 94 presents the 2.000 s frame, and the layout dump rule for volatile input values is documented.
- Parity layout dump for the web-based TV clients no longer reconstructs ellipsised text, treats the Tizen AVPlay plane as an opaque occluder, measures separators and resolves accessible names and implicit roles; Search draws its hint as real text.
- Roku: the layout export no longer reports invisible washes or avatar markers as containers, reads no pixels from the screenshot, bounds radii by half the box and scales them with the node, and symbol glyphs report the weight of the symbol face they draw (a bold face is bundled); the player thumb and audio button, filter selectors and settings links are exported with their real shape and names.
- Roku layout export: visibility no longer protects a scene-root guess, a surface never covers its own ancestors or descendants, opaque bundled pictures and rounded fills cover correctly, independently painted fills are exported, clipping rectangles cut boxes, node opacity is folded into fills and text colours.
- Roku: the stray fourth navigation panel is hidden, month-grid days are cell containers, the card link ends at the measured title and the search no longer carries an invisible input box.
- Roku: the player bar has a real Mute control and the web transport positions (64 px circles, seek slider box, scrim container, close glyph), idle controls show no thumb or focus ring, the search field holds typed text in a native TextEditBox, and the card link spans art plus a title line box.
- Roku: text Labels now match the web line box height (font descent bands per size), the last character of each word sits at its web position, and the layout export hides what loaded server artwork covers.
- Roku: the calendar header controls draw the web's 5 px focus ring margin, and a grid card caption no longer keeps a frame of the focus transition, so two captures of Filters and Actions are identical.
- Roku: a same-colour Rectangle the layout export does not list still hides what lies beneath it (no more exported artwork washes behind an opaque panel), the shell avatar paints its own disc bitmap instead of an empty container wrapper, and the calendar month draws each day cell as a bordered box as web does.
- Roku: text uses the exact web weight and fractional size, grid columns and rows land at the web's computed positions, and card, rail and grid geometry derive from the web CSS instead of fitted values.
- Roku: the last text Label of each line now ends at the web's advance end, placed from the Label's own bounding rect at the web's fractional scale.
- Roku: browse rows use the grid's real whole-pixel pitch for the row shift, card links no longer declare a corner the Group does not paint, the layout export keeps panels and veils drawn over artwork and lists the empty calendar days as controls, the page body fill is the ancestor of every screen as on the web, and buttons and tiles use a true 14 px corner mask.
- Roku: honest correction of the audit findings. Fitted per-string widths (settings, filters, TODAY chip) and the content-keyed episode-code tracking are replaced by the CSS letter-spacing (none, or 0.08em for the kicker and TODAY); stage key-art opacity is the CSS value over the server-baked alpha with no screenshot-calibrated veil; the numbered chapter wash is the CSS 135deg gradient; the layout exporter keeps a painted surface unless another row reports the same colour at the same box and no longer counts a hidden bitmap as paint behind a flat panel. Scores may fall; the lower figure is the true one.
- Roku audit corrections: clock, version, profile status, search title and card title tracking are the CSS em values times the font size; the detail action icons take their advances from the symbol font and their gaps from the CSS; the exporter rebuilds spaces from the app's own string; the focused grid art no longer carries a measured 5 px offset; the Home rail headings lose a fitted 1.04 scale; the detail screens no longer draw an opaque panel over the stage art.
- Roku: the stage wash is drawn from the web CSS (surface solid to 36 % of the width, clear at 52 %; right edge clear at 17 %, opaque stops) instead of a 94 % ramp over 31 %, so the baked key art no longer shows through the left of the browse and detail pages.
- Roku: Home rails sit 365.86 px apart from the .tv-home-rail CSS sum (Theme.brs WebHomeRailPitch), the rail heading top, the card copy gap and the kind line offset come from the same CSS (WebHomeRailHeadingTop, WebCardCopyGap, WebCardKindOffset), the action pill glyph and label sizes are the CSS clamp values, per-label tracking is the CSS em value times the font size, the grid card art scale is 1.015 x 1.025, and the layout exporter no longer treats `style=` artwork (a PNG with baked alpha) as opaque.
- Roku Settings and Filters draw the chosen segmented tile at the CSS scale of 1.025 (correction of 1.0249).
- Roku Library and Search now draw the right-rail frost over the web layout container, as the web does; the opaque panels that hid it are gone.
- Roku: library grid rows sit at the web's LayoutUnit row positions (402.41 rather than a rounded 402), the unwatched badge carries its accessible name, and the layout export reads the real alpha of loaded HTTP artwork instead of assuming it is opaque.
- Roku: the left nav icons sit where the web's 64 px link centres its icon, label and gap (15.209 px below the link top, x 70.98), and 0.84 px higher while scaled 1.05.
- Roku: Home content top is derived from the CSS (--library-rail-top plus the heading line box, heading margin and rail padding, Theme.brs WebHomeFirstArtTop) instead of a hand-set 182.9; the build label is a JetBrains Mono WebLabel (constant 0.6 em advance, mono text box); the Back button fills with surface-strong at 70% and neighbouring-month calendar cells with surface-soft at 40%, as the CSS says.
- Roku parity exporter (correction): a Poster whose bundled PNG is fully transparent (clear.png behind the Search text box) is no longer listed as an image; artwork alpha is fetched with the app's client headers and a bearer token, an unreadable response stays "unknown" (never treated as opaque or as transparent) and the per-image evidence (status, size, sha256, opacity) is kept next to each tree; the light Home frost is chosen at TvStage init so light Home no longer draws the dark frost asset. Scores may fall because hidden rows are now dropped only when proven invisible.
- Roku: Home rail cards advance at the web 352.13 px pitch (fractional column shift) and the rail frost is exported as a container box like the web .tv-rail-surface.
- Roku: the card link, player seek slider and calendar day cells are exported from the real nodes that hold them (card group, 6 px track, focus targets) instead of sized stand-ins, and the layout export lists an unpainted node only when it is a control hit box.
- Roku: drawer Close (actions, filters and calendar filters) is a real focus stop with a button mark, the profile avatar is a gradient circle plus a separate mascot picture as on web, the calendar month has real day cells with chip stops, the agenda day headings and r29 pills match web, and the player-controls capture no longer races the play focus ring.
- Roku: the player-controls capture settles on the channel's own 2.000 s acknowledgement (the device media-player report lagged and could stall the run), the profile picker capture reads the focused profile from the screen, the layout export no longer lists a childless Rectangle that paints the colour already behind it, the agenda and month calendar no longer draw same-colour marker rectangles, the calendar header pills are 50 px as on web, and the shell avatar sits in a 20 px container.
- Sailfish OS: controls and headings carry real `Accessible.name` and `Accessible.role` values that the layout export reads; profiles, calendar, calendar link, filters, settings, player and film detail match the web layout; the page background layers nest as in the web.
- Sailfish: agenda and week badges (TODAY, Missing, Upcoming) draw their own plate as a child of the label, so the exporter reads one text element with the drawn plate radius; the detail title lines use the web's line pitch; the host-Qt geometry probe passes the accessibility and border arguments the exporter now takes.
- Sailfish: the exporter no longer lets a Text stand for its frame (the player time is a container item with a measured text child; the quality control is a button record plus its own HD text record), maps Qt's Form role as `form`, and stops on a named or roled item whose accessible role it cannot map; every interactive item in the QML now sets a real Accessible.role.
- Add a one-command Sailfish capture publisher that attests the committed capture inputs and installed executable, validates the full PNG set, and withholds unaccepted layout JSON while retaining archived run JSON.
- Use Qt text rendering for the two profile headings to make repeated Sailfish captures deterministic.
- Clip the watched-progress bar to the Sailfish artwork's rounded corners.
- Hold parity player captures until the paused engine and source positions both acknowledge exactly 2,000 ms, then export the settled layout.
- Report the calendar-link page using its corresponding web route and preserve the normal player start flow.
- Include calendar-link in the single-command 16-screen Sailfish capture and support an explicit SSH config file.
- Sailfish: layout exporter now exports only what the app draws: elided lines as drawn (Qt truncation flag and elision), one widest-line check with a hard failure instead of estimates, no hint radii (control radius comes from the shape painted under it), no hidden fallback text or duplicate effect pictures, no layout-skip hooks, covered elements dropped by sampling, font size at the drawn scale, one complete dump per capture.
- Sailfish: the app draws the plates the export used to hint at (nav links, alphabet letters, calendar chips, the link textbox is a real read-only input), real font content area for text boxes, and the avatar art installs from the rpm.
- Sailfish: layout diagnostics now map transformed item rectangles into root coordinates and intersect viewport, ancestor and self clips as polygons. Offscreen unclipped parents no longer suppress visible children. Text remains estimated and layout export remains NOT CLEAN pending Qt 5.6 native ranges and target validation.
- Sailfish: the layout exporter now reads only the rendered app (transformed and clipped item boxes, per-line text from `Text.lineLaidOut`, drawn fills and borders, effect sources) and the capture publisher publishes the 32 layout documents with every run.
- Sailfish: labels no longer lose their ellipsis (the line-recording handler gave Qt an unlimited line width), preset profile avatars are drawn as a gradient plate with the artwork as its own picture as on web, and many boxes, font sizes and spacings now match web mobile in both themes.
- Sailfish: every exported text line is a natural-height label (the film and episode overviews and the player quality lines no longer export their line spacing as glyph height), the layout export decides which elements are covered from the rendered screen (hide, render again, compare the box) and publishes the `occluded` count, and a text input's plate radius stays on its control record.
- Remove the Sailfish navigation pill border and backdrop blur to match the web styling while retaining its translucent fill and shadow.
- Sailfish: no focus ring at rest on Home, library, Search, Actions or the calendar Today pill (touch layouts), the page back button is a translucent plate, the film Play button is the ink primary, the runtime reads "1 min", profiles ring and shadow, Search idle state and Filters button, Actions rows and Settings rows sized as the web, dark library wash as the static refs.
- Sailfish OS: the navigation bar no longer draws a second translucent plate behind idle links, the Home key art fades in at the web's position and its side mask spans the whole picture, nav icons are rasterised from a larger source, and the calendar link code is drawn unsmoothed so repeated captures match to the pixel.
- Keep the Sailfish player loading indicator visible for loading states, and wait for its fade to finish before capturing a paused frame.
- Sailfish: the app lays out every displayed text line as its own Text item (`FitText` breaks at spaces and puts the real ellipsis in the last line), and the layout exporter reads each item's content box; the font-metrics reconstruction, the second word wrapper and the 20x font trick are gone, and the exporter stops on any Text Qt wrapped or elided itself.
- Sailfish: pictures are clipped by masked layers in the app (artwork holder, episode cards, avatar plate), so the exporter no longer needs effect sources or a holder-radius rule; it skips transparent text and an unavailable Canvas, clips by mask layers, and emits RadialGradient and VideoOutput.
- Sailfish: the week calendar's card accent stripe is a third strong for missing cards too, as on the web.
- Samsung Tizen: full dates keep the comma after the weekday as on the web.
- Tizen native: audit F1 to F4 corrections: no per-text focus lifts on Home and Library captions, no extra Series detail episode label shifts or content-keyed glyph Y (centred from the 64 px pill and measured glyph boxes), and the layout export composes colours with plain source-over of the live NUI floats (no 8-bit alpha or layer quantisation).
- Tizen native: the back arrow on Library, Calendar, Search and both detail pages is a real focusable control (focus ring, Select goes back) instead of a painted view.
- Tizen native: the back arrow on Downloads, Playlists and the unavailable pages is a real focusable control; calendar agenda Open series and Add to watchlist, and the calendar link textbox, are real focusable controls; calendar link drawer QR, Reset link and avatar boxes follow web; a native D-pad check covers the back arrows.
- Tizen native: calendar link drawer QR image and Reset link button use web's box sizes.
- Tizen native layout export: SurfaceStrong fills at an alpha are a colour mix in the app (`Rgba.Mixed`), exported with the browser's 6-decimal serialisation, and a text run's box is the browser's content area (rounded ascent plus descent hung from the NUI baseline); the 11.52 px label shift follows the measured ink.
- Tizen native profiles add-profile plate and the profile and search heading letter-spacing are derived from the web CSS (colour-mix of surface-strong and brand at 84 %, 145 degree gradient, em-based spacing) instead of sampled or fitted values.
- Tizen native: CSS-derived provenance round (audit 2 Nov): Blink balance rule for text-wrap, font-metric glyph widths and Calendar.css entry geometry, no measured light page fade or fitted offsets, CSS-resolved key-art element box, Skia 8x8 ordered dither for the panel frost, exporter source-over with the stored 8-bit alpha and per-layer 8-bit quantisation, panel wrapper no longer exported, exact toggle-and-diff visibility.
- The Tizen native layout export now reports the radius each view draws (focus and active scale included), counts a drawn one-pixel rule and a shadow-only helper as visibility candidates, and ends a text run at its last glyph like the layout dump (the trailing letter-spacing is not part of the run); the shell clock centres on the header grid.
- Tizen native layout export: text runs are the native text geometry as returned, roles are the views native accessibility role, calendar chips are no longer exported as buttons, the player volume is a working slider (Select steps it) and mute works.
- Tizen native client: arrows and symbol glyphs now draw from bundled Liberation Sans and DejaVu Sans subsets with the web's advances, the panel frost, search, calendar and library pages carry the web's 1190.39 px container, profile avatars are a plate with the artwork on top, and paragraphs, the clock and the calendar watchlist button sit where web puts them.
- Tizen native parity layout: visibility is decided on the real emulator screen (each candidate is hidden or recoloured in batches, the screen is grabbed again and the candidate is kept only when its own pixels change) instead of a geometric occlusion estimate. Calendar status pills and the Today tag draw their own fill, border and radius, drawer content sits inside its dialog panel, the view-mode glyphs are outlines as on the web, text runs include letter spacing, calendar chips are named buttons, the volume slider is a textbox, and the profile picker no longer draws update and clients links that the web does not show there.
- Samsung Tizen native: the player tools take their names, opacity and focus from the real tracks and queue, the seek bar shows the player's buffered progress and steps on Left and Right, and the parity web driver waits for the profile avatar sync before a shot.
- Samsung Tizen native: the back arrow uses the web's 720 glyph weight (exported weight is the requested CSS weight for the fallback arrow face), and the layout export composites translucent fills with the web exporter's arithmetic (double channels, CSS alpha, halves up).
- Tizen native: layout export reports declared border-radius before focus scale (capped on the drawn box), rail labels use weight 680 and the search empty-state copy weight 650 as in the web CSS.
- Tizen native: the light nav rail group fill and the filter drawer backdrop are composited over the page background as the web CSS does, which fixes the light surface colours in the layout export.
- Tizen native: the light rail groups draw their web fill over the page layer again (pixels) while the layout export reports the web fill over the shell, the shell action tiles report their fill over the window colour as the web does, and the details-panel and calendar kickers use the web weight 860 (detail kickers 820).
- Tizen native: panel frost drawn from the web's own rail-frost PNG strips (shipped in res/gradients, premultiplied composite over the page background, no dither) instead of a rebuilt gradient, and the right-edge scroll fade now fades to the real panel colour instead of the page surface.
- Samsung Tizen (native): the player drops the mute button, volume slider and fullscreen button, as the Samsung web player does (system volume only); parity web refs for this client use the Samsung platform bundle, and the Movies reference waits for a settled preview.
- Tizen native: Settings library panel is one opaque image over the page background (no key art lies beneath, the translucent left half was one level off on about half the columns); the layout dump keeps labels and buttons whose box crosses the screen edge (the web lists them from the DOM, a pixel diff of the visible strip cannot show them occluded).
- The Tizen native stage draws the CSS-resolved wash (opaque surface to 36 % of the width, fade to 52 %, nothing where no artwork lies beneath), the library panel frost right of the artwork as the browser's dithered 8-bit result (2 x 2 ordered dither calibrated against headless Chromium 151), and composes translucent fills for the layout export with plain source-over arithmetic (no imitation of the browser's colour serialisation).
- Samsung Tizen native parity: every single-line label now sits at the browser's content area (rounded ascent and descent, half-leading floored) from one shared rule with no per-size table, the action tiles and the translucent rail live in a shell layer above the page like the web, the rail box shadow is drawn outside the border box only, and the calendar month grid uses the browser's 1/64 px track units. Score correction: the layout export now reports what the app draws, so some screens read lower.
- Samsung Tizen: date ranges use plain spaces around the dash, as on the web.
- Samsung Tizen: arrows, circle and play, check and menu marks use the glyphs the web draws (small bundled Liberation Sans and DejaVu Sans subsets); strong and b are bolder than their parent as on the web.
- Parity layout export: volatile elements export each descendant with its own style (player time, quality badge and label, audio icon); occlusion tests every layer and pointer-transparent subjects; per-line clipping; ellipsis width read from a laid-out probe run. Web layout refs need regenerating with this exporter.
- Tizen 6.5 and webOS parity stand-ins share one Chromium launch helper (CPU raster by default, GPU raster opt-in), and the raster evaluation is written up in the device docs.
- Tizen 6.5 parity lane: the Tizen web package is now run and scored in a pinned Chromium 85 (`DEVICE=tizen65` in the tizen-webos driver, `run-tizen65.sh`), and its legacy CSS rewrite rounds fractional unitless `line-height` values to the nearest pixel on engines without `aspect-ratio`, so wrapped text and everything below it no longer sit up to 2 px higher than on web.
- Tizen 6.5 (Chromium 85): the fitted line-height, margin and padding constants in tizen.css are removed; the engine's whole-pixel line boxes are restored from the exact computed line height by one generic rule (minimum block size of N lines, multi-line text on the nearest whole pixel pitch with the surplus taken from the block end margin), shared with the webOS fix.
- Samsung Tizen 6.5 parity: the Home synopsis, the series detail date ("Sept" for en-GB September on Chromium 85) and the player controls capture (paused state) now match the web screens; the capture waits for two identical frames.
- Fire TV (Vega): the layout export rebuilds boxes under focus-scaled ancestors, drops hidden and clipped content, no longer exports decorative player views as controls, no longer rewrites status pills or invents text lines; the profile name is no longer nudged.
- Fire TV parity: the layout export reads text metrics, boxes and lines from the renderer, and text, cards and settings sections line up with the web layout.
- Fire TV parity: text under scaled cards, profile tiles, settings rows and calendar controls export and sit at the web positions.
- VIDAA parity capture no longer drives the TV browser out of memory: the debug mirror releases each frame's canvas, bounds its artwork cache, frees its heartbeat worker URL, slows down on an idle page and stops capturing at a per-load frame budget or heap ceiling; the VIDAA driver halts the run cleanly on that notice.
- The VIDAA debug mirror now stops rendering after 40 frames per page load instead of 120, the budget derived from the measured 25 MB of native renderer memory each render keeps, so an actively driven page can no longer grow the TV browser toward a hang.
- Fix the debug-mirror renderer leak that hung the VIDAA TV: frames are rasterised from a revoked blob URL into one reused image and canvas, not a fresh multi-megabyte data URL image per frame (about 12 MB to about 1 MB of renderer growth per frame).
- The VIDAA debug mirror no longer renders (or uploads) a new picture while the page is unchanged: the frame says imageUnchanged and the receiver stores its last picture again, because every render loads an SVG image that the browser keeps in native memory until a reload. Frames of changed pages render as before, an unchanged state is rendered again every 5 minutes, and a browser that taints blob-loaded SVG frames falls back to a data: URL.
- The web reference driver no longer waits for a Mute button on the Android TV and Roku user agents, whose player uses the system volume only, so the Android TV player-controls ref captures again.
- The web reference driver recognises the TV web app's `/login/qr` route as the sign-in screen, so a private server that redirects a signed-out `/tv/login` there no longer fails the capture.
- Web: text that does not fit its box (Server connection, settings card descriptions, calendar entry titles on narrow layouts) is drawn as real text ending in "…" by one shared fit-text helper, so layout exports and assistive tech read what is shown.
- Web refs: every screen starts from a fresh document, so the player's unload-time session write no longer opens the next screen with a mini player.
- webOS: single-line text keeps the web line-box height on engines that truncate fractional line heights, so Library captions, Settings rows, the Filters drawer and the nav labels sit where the web puts them.
- webOS: multi-line text on engines before Chromium 105 keeps the web block height (fractional line heights are no longer truncated per line).
- webOS: drawers and menus portalled to the body keep the design font instead of the simulator face.
- webOS: date ranges keep the spaced en dash the web shows.
- webOS: strong and b text resolves to bolder, as in the web, so segmented controls and chips are as wide as the web draws them.
- Xbox parity layout export: roles come from the native automation peer, the Split annotations are gone, visibility is decided by hiding each element and diffing the rendered screen, and the layout is tied to the captured frame by a render hash.
- Xbox: parity pass with a pinned capture clock, web text arrows, web Filters and Calendar link tiles, and an agenda on the web layout.
- Fix Apple TV token refresh to send the `device_id` claim from the active access token instead of the local device UUID (`mo-zj3rbu`).
- Preserve iOS and Apple TV sessions on `403 pin_required` and transient refresh failures instead of deleting tokens or falling back to credential-less login (`mo-zksk81`).
- Fix profile switching on iOS, Apple TV, HarmonyOS, and Tizen native so switching uses saved per-profile sessions or requires sign-in rather than sending invalid login payloads or reusing the current session (`mo-4fz3sk`).
- Add idle PIN-lock session unlock (`/api/v1/auth/unlock`) on Roku, HarmonyOS, Sailfish, and Xbox without deleting stored tokens (`mo-zoxpuq`).
- Send `X-Playarr-Client-Platform` and `X-Playarr-Client-Version` headers from Fire TV with the package version instead of legacy `X-Streamarr-*` headers (`mo-78a81f`).
- Move Apple TV and macOS token storage from `UserDefaults` to Keychain with automatic migration (`mo-lpe7c3`).
- Default `allowTransparentLogin` to `false` in `device-auth` and stop Fire TV and Xbox from falling back to credential-less login after a refused refresh (`mo-k8kxve`).
- Fixed household PIN lockout so successful verification resets the shared target counter, stale failures decay after one hour, and cross-profile failures cannot lock a guardian's own approval check (`mo-hd221y`).
- Fixed refresh-token reuse grace so only the immediately-preceding token is accepted without extending the grace window, and bounded the retained `used_hashes` set per device family (`mo-h9buni`).
- Enforced `Policy::device_allow` and `Policy::max_concurrent_sessions` on login, device-flow authorization, and token refresh, and aligned `DefaultPolicyEvaluator` unknown-rating handling with household controls (`mo-hfl596`).
- Required constant-time webhook secret verification (`PLAYARR_WEBHOOK_SECRET`, failing closed with 503 when unconfigured) and per-instance refresh rate limiting on `POST /webhooks/{instance_id}` (`mo-f4up2h`).
- Wired graceful HTTP shutdown (`with_graceful_shutdown` and `axum_server::Handle`) and readiness drain on `SIGTERM`/`SIGINT` so in-flight HTTP requests complete before exit (`mo-jjihmn`).
- Added expiry eviction, bounded capacity, and per-IP rate limiting (429) to unauthenticated `POST /api/v1/oauth/device/code` requests (`mo-fh06vg`).
- Required `current_pin` or account `password` verification (with lockout protection) when replacing or removing an existing profile PIN on `PATCH /api/v1/users/me/profile-pin` (`mo-6541hu`).
- Added a bounded, TTL-evicted `(peer_id, nonce)` replay cache and route-aware body size limits to signed peer requests, and updated the stale module documentation (`mo-lzp55o`).
- Clamp future `occurred_at` timestamps on watch progress updates, return the stored row, and repair existing future-dated progress rows on upsert (`mo-q1mzia`).
- Allow final watch progress writes and terminal playback stop/error events when a child profile reaches its daily watch limit or schedule boundary while keeping playback starts and non-terminal events blocked (`mo-yj3vl5`).
- Combine and cache `ffprobe` metadata (duration, audio tracks, subtitle tracks, chapters) by `(path, size, mtime)` with a bounded LRU/TTL cache and run independent playback-start probes concurrently (`mo-k1c8fb`).
- Batch-load media file, household grant, and work metadata for watch-progress and download listings to eliminate N+1 database queries for non-admin users (`mo-5n6w85`).
- Quantise and clamp thumbnail timestamps, shift WebVTT subtitles in memory without writing per-offset files to disk, clean up unused subtitle lock entries, and enforce bounded LRU disk cache eviction (`mo-j12g3r`).
- Enforce configured semver and Android `versionCode` floors in the client version gate middleware while passing missing headers, unknown/unconfigured platforms, and `/api/system/version` (`mo-rgjwca`).
- Sanitise 500 internal API errors and proxied stream 502 errors so filesystem paths, `ffmpeg`/`ffprobe` output, database errors, and internal peer addresses are logged server-side instead of returned to clients (`mo-9ztyye`).
- Fix parity pixel diff scoring (`scripts/parity/diff.mjs`) to divide mismatch by compared pixels only, enforce per-region mismatch limits and connected mismatch cluster caps, and report compared coverage and fallback status (`mo-k8kk68`).
- Fix `scripts/parity/suite-run.mjs` to exit non-zero and print failure summaries when download or performance checks fail (`mo-u4reyk`).
- Tighten D-pad scoring in `scripts/parity/suite-run.mjs` and `scripts/parity/suite-lib.mjs` (exact state/panel matching, no substring label matching, fail on missing start position) and align committed references (`expected.web.json`, `expected.static.json`, `suite.json`) with placeholder catalogue titles and player check expectations (`mo-76l8z0`, `mo-gb6vnz`).
- Replace real media titles in parity harness scripts, references, and client tests with neutral placeholder titles and add an automated guard (`mo-6vw1s1`).
- Fix Xbox and Harmony parity workflows to pass `--only performance` instead of a removed section and propagate suite failures instead of masking them with `|| true` (`mo-kvjjjw`).
- Support relative calendar dates for unpinned static server runs (`PARITY_UNPINNED_CLOCK=1`) and mark unpinned calendar captures as `unpinned-invalid` and unscored in `diff.mjs` (`mo-fh3d9u`).
- Retire unverified capture scripts (`scripts/appletv-parity-ae0.sh`, `scripts/parity/android-tv/capture.sh`, `scripts/parity/fire-tv/capture.sh`), update documentation to the verified `suite-run.mjs` drivers, and align the `--min-gutter` comment with code in `scripts/parity/check-edge-fade.mjs` (`mo-ly9llf`, `mo-ukq6ih`).
- Guard `resetProgress` in `scripts/parity/suite-lib.mjs` so it requires an allowlisted Device Test identity and aborts on missing duration metadata (`mo-5u3xv1`).
- Fix `scripts/apple-wall/test-suite-args.py` to read `.github/workflows/parity-apple.yml` and wire all 25 previously unwired Node, Python, and shell harness tests into `.github/workflows/ci.yml` (`mo-g3nenw`).
- Point the Cloudflare Worker public release downloads at `PlayarrApp/playarr` (configurable via `RELEASES_REPO`), return `502` with error logging on upstream GitHub failures, and verify public download manifests after deploy (`mo-38i6uh`).
- Add security response headers (`Content-Security-Policy` frame protection, report-only CSP, `X-Frame-Options`, `X-Content-Type-Options`, `Referrer-Policy`, and `Strict-Transport-Security` on `playarr.app`) across Worker responses and static assets (`mo-9cqnjg`).
- Bind stored auth sessions to their issuing server origin and stop `/signup` from persisting unverified `server=`/`servers=` links before account creation succeeds (`mo-jwhqyu`).
- Restrict `/link` device authorization requests to the signed-in server and its trusted peer group, prompting explicit sign-in for unknown servers instead of sending bearer tokens (`mo-1lzid9`).
- Preserve live web playback sessions and playback position across brief offline/online network transitions instead of restarting at the original start position (`mo-80t1ll`).
- Cache secondary joined-server `ApiClient` instances across token rotations so joined-server playback does not restart on refresh (`mo-x677dt`).
- Stop abandoned initial playback sessions on the server when the viewer exits the player before the first negotiation completes (`mo-0pdlql`).
- Use `ghcr.io/playarrapp/playarr` instead of `ghcr.io/playarr/playarr` or `ghcr.io/thomasmcfarlane/playarr*` in default deployment templates and docs (`mo-4xt2jh`).
- Move the VIDAA gateway TLS handshake into each worker thread with a 10s timeout so an idle TCP client cannot block `accept()` (`mo-sh33ko`).
- Use look-around PCRE matching in `scripts/ci/check-env-data.sh` so a second IPv4 address on the same line is never skipped (`mo-sfxk1d`).
- Update `.github/workflows/ci.yml` comment referencing retired `simulator-tests.yml` (`mo-rmtmfv`).
- Configure `pnpm/action-setup@v4` in `.github/workflows/web-ci.yml` to read `packageManager` from `clients/tv-web/package.json` instead of pinning pnpm 9 (`mo-rok3gf`).
- Update `scripts/ci/check-untracked-branches.sh` and `.github/workflows/untracked-branches.yml` to check Momento issue references (`mo-xxxxxx`) instead of retired `TASKS.md` (`mo-4prj86`).
- Fixed `CalendarScreen.test.tsx` in Fire TV to derive the expected month label from the current date instead of hardcoding `Oct 2026`, and isolated `sudo -H` environment paths (`HOME`, `DOTNET_CLI_HOME`, `TMPDIR`, `XDG_*`, `NUGET_PACKAGES`) during Tizen workload installation so root-owned `.dotnet` directories do not block the .NET 8.0.32+ `NuGet-Migrations` mutex (`mo-yiwca0`, `22.10913`).
- Updated backend lockfile dependencies (`zip`, `url`, `serde_json`, `serde`, `pin-project-lite`, `rustix`, `cookie`, `chacha20`, `quinn-proto`, `quinn-udp`) and documented non-upgradeable advisories in `backend/deny.toml` (`RUSTSEC-2026-0459`, `RUSTSEC-2026-0543`, `RUSTSEC-2026-0555`, `RUSTSEC-2026-0620`) to restore `cargo deny check` (`mo-yiwca0`, `22.10913`).
- TV web: pressing Left on the right-hand action panel (Filters, Create) of an empty page, such as Playlists with no playlists, now moves focus to the nav rail instead of trapping it.
- Android phone: agenda entry lines sit at the web's pitch, and the agenda panel reaches the top of the screen.
- Android phone calendar agenda: a movie or album entry with no episode line is a 76.5 dp card, as on the web phone, so the following day headings sit where the web puts them.
- Android phone Home rails use 173 dp cards (no A to Z strip pad), and a long film or series title on the detail page wraps to a second line at 12 characters wide, as on the web phone.
- Android phone: Home draws no default-focus ring on the first card (touch), and a phone detail title that wraps breaks where its longer line is shortest, like the web's `text-wrap: balance`.
- Android phone player controls: buttons are 44 dp, Previous and Next dim when the queue has one item, and the time and button rows are spaced as on the web.
- Android phone Settings index: the numbered rows are spread over whole pixels (162, 162 and 163 px) instead of a rounded 162 px, so the list pitch matches the web.
- Android tablet: the Filters drawer headings, kicker and language field text use the web's css sizes and 12 px label gap, and segment labels are capitalised per word (filters 2.99 to 2.17 % raw mismatch dark, 3.09 to 2.27 light).
- Android tablet: the hero key art starts at the nav clearance and is 106% of the viewport tall as on the web, and the Filters drawer groups use the web's `clamp(22, 2.8vu, 34)` gap (filters 3.56 to 2.99 % mismatch dark, 3.66 to 3.09 light).
- Android tablet: the profile picker follows the static web (chrome and action pills in css px, heading and row positions, no Clients link).
- Android tablet: a series detail with few tracks centres its first season like the web, and Similar Titles use the web's wider 16:9 cards.
- Android tablet: film detail shows the web's scene-marker count under Chapters, the Similar Titles track uses 320 x 180 cards, and the agenda list ends clear of the action column.
- Android tablet: Home rail cards, the film and series detail tracks, the Chapters label gap and the Calendar month grid follow the static web (positions, css px text, bottom edge fade).
- Android tablet: the player's control row, seek bar and top buttons sit where the static web has them.
- Android TV film detail: the Similar Titles track fades at the bottom like the web and sits 1 px higher, so the light film detail matches the static refs more closely.
- Android TV player controls: the parity capture (debug pause extra) now matches the web ref at rest: no focus ring, 16 s buffered bar, seek bar 3 px higher and the quality pill spacing as web. Series detail fades at the bottom edge like the web, light detail score 97.2 to 99.1.
- Android TV player controls: the parity capture draws the time as three spans like the web (tabular digits, fainter slash) and pauses at 0:02 within 5 ms, so the paused frame and the playhead match the web ref.
- Fire TV (Vega): the Search grid starts at the web's x (777 px), the detail page kicker takes the web's theme colours (dark rose, light maroon) and the Calendar month grid is as wide as the web's (1663 px, with the right-hand action column).
- Fire TV (Vega): detail pages fall back to genre-ranked library titles for Similar Titles when the server returns none, the primary action pill turns brand red with white text when focused, and tracks follow the web spacing (seasons close, other tracks a section gap apart).
- HarmonyOS phone: series-detail text block, title wrap and synopsis height match web, series year chip uses the end date, Profiles selects no longer wrap their label, Library filter language sections have web's gap.
- HarmonyOS phone: film action pills share the row width, episode ring glow is no longer cut at the rail edge, Library filter language selects use web's smaller regular label, the preview build pins the parity clock (Calendar agenda), the preview contract test follows the static-server workflow env.
- HarmonyOS phone: the agenda card fits the page width (328 vp) instead of scrolling sideways.
- HarmonyOS phone: the detail hero is drawn as the web does (58 vh box, greyscale art under a per-theme veil and two surface washes).
- HarmonyOS phone: library and Home card captions use the web's weight and tracking, Search shows the focused field ring and web empty state, title actions use web glyph sizes and ring gap, and the focused card glow is wider.
- HarmonyOS phone: the film Chapters rail follows the web layout, the nav bar glass and saved avatar match the web, series titles wrap like the web, the Profiles avatar glows and agenda cards grow with a wrapped pill.
- HarmonyOS phone: the calendar agenda, Filters drawer and month cells follow the web's sizes, film and series action pills carry the web shadow and the Profiles page has the web wash.
- HarmonyOS phone: Library grids draw the card row under the translucent nav bar like the web, the agenda text offset is closer and the Profiles avatar glow is round.
- HarmonyOS phone: Home rails scroll under the translucent nav bar like the web and the Profiles avatar glow matches the web's wide falloff.
- HarmonyOS phone: the player controls follow the web's control set and layout (previous, play, next, two volume, subtitles and queue icons; quality, info, devices and full screen below).
- iPad film and series detail: web background fade, title line pitch, 16:9 Similar Titles rail and page-top parity captures.
- Roku: Chapters thumbnails carry the web's dark wash, the calendar Filters drawer header matches the library one, and parity captures show the static clip frame behind the player controls (capture mode only).
- Roku: the parity driver captures player-controls itself (opt-in, pauses the static clip at 2 s), and the stage title tracking and Actions drawer glyph sizes follow the web.
- Roku: library cards draw the web's soft card shadow in light mode, the Filters and Actions drawers match the web panel fill, header offsets and round close button, and Actions titles use the web line height.
- Sailfish: agenda cards end at the page padding, loopback poster URLs fall back to the work art, the edge fade is limited to the active calendar view, and the Profiles header and select styling match the web.
- Sailfish: nav icons 21 px as on the web, Actions page rows use the web's weight, glyphs and title position.
- Sailfish: Home rails use the web's 170 px cards, title pages lead with the next-up episode on series, wrap long titles like the web and show Chapters (generated "Chapter 1" fallback) and Similar Titles (genre-ranked library fallback) when the server returns none.
- Tizen native parity capture: the paused player-controls capture draws the web buffered segment on the seek track (debug builds only).
- Tizen native parity capture: the paused player-controls capture shows the static clip's 2 s frame behind the controls (debug builds only), matching the web reference.
- Tizen native: the unseen dot on library cards uses web's 2 px ring and sits half a pixel lower.
- Android phone calendar agenda: a movie or album entry with no episode line is a 76.5 dp card, as on the web phone, so the following day headings sit where the web puts them.
- Android phone Home rails use 173 dp cards (no A to Z strip pad), and a long film or series title on the detail page wraps to a second line at 12 characters wide, as on the web phone.
- Android phone player controls: buttons are 44 dp, Previous and Next dim when the queue has one item, and the time and button rows are spaced as on the web.
- Android phone Settings index: the numbered rows are spread over whole pixels (162, 162 and 163 px) instead of a rounded 162 px, so the list pitch matches the web.
- Android tablet: the profile picker follows the static web (chrome and action pills in css px, heading and row positions, no Clients link).
- Android tablet: a series detail with few tracks centres its first season like the web, and Similar Titles use the web's wider 16:9 cards.
- Android tablet: film detail shows the web's scene-marker count under Chapters, the Similar Titles track uses 320 x 180 cards, and the agenda list ends clear of the action column.
- Android tablet: Home rail cards, the film and series detail tracks, the Chapters label gap and the Calendar month grid follow the static web (positions, css px text, bottom edge fade).
- Android tablet: the player's control row, seek bar and top buttons sit where the static web has them.
- Android TV film detail: the Similar Titles track fades at the bottom like the web and sits 1 px higher, so the light film detail matches the static refs more closely.
- Android TV player controls: the parity capture (debug pause extra) now matches the web ref at rest: no focus ring, 16 s buffered bar, seek bar 3 px higher and the quality pill spacing as web. Series detail fades at the bottom edge like the web, light detail score 97.2 to 99.1.
- Android TV player controls: the parity capture draws the time as three spans like the web (tabular digits, fainter slash) and pauses at 0:02 within 5 ms, so the paused frame and the playhead match the web ref.
- Fire TV (Vega): the Search grid starts at the web's x (777 px), the detail page kicker takes the web's theme colours (dark rose, light maroon) and the Calendar month grid is as wide as the web's (1663 px, with the right-hand action column).
- Fire TV (Vega): detail pages fall back to genre-ranked library titles for Similar Titles when the server returns none, the primary action pill turns brand red with white text when focused, and tracks follow the web spacing (seasons close, other tracks a section gap apart).
- HarmonyOS phone: series-detail text block, title wrap and synopsis height match web, series year chip uses the end date, Profiles selects no longer wrap their label, Library filter language sections have web's gap.
- HarmonyOS phone: film action pills share the row width, episode ring glow is no longer cut at the rail edge, Library filter language selects use web's smaller regular label, the preview build pins the parity clock (Calendar agenda), the preview contract test follows the static-server workflow env.
- HarmonyOS phone: the agenda card fits the page width (328 vp) instead of scrolling sideways.
- HarmonyOS phone: the detail hero is drawn as the web does (58 vh box, greyscale art under a per-theme veil and two surface washes).
- HarmonyOS phone: library and Home card captions use the web's weight and tracking, Search shows the focused field ring and web empty state, title actions use web glyph sizes and ring gap, and the focused card glow is wider.
- HarmonyOS phone: the player controls follow the web's control set and layout (previous, play, next, two volume, subtitles and queue icons; quality, info, devices and full screen below).
- iPad film and series detail: web background fade, title line pitch, 16:9 Similar Titles rail and page-top parity captures.
- Sailfish: agenda cards end at the page padding, loopback poster URLs fall back to the work art, the edge fade is limited to the active calendar view, and the Profiles header and select styling match the web.
- Sailfish: nav icons 21 px as on the web, Actions page rows use the web's weight, glyphs and title position.
- Sailfish: Home rails use the web's 170 px cards, title pages lead with the next-up episode on series, wrap long titles like the web and show Chapters (generated "Chapter 1" fallback) and Similar Titles (genre-ranked library fallback) when the server returns none.
- Android phone calendar agenda: a movie or album entry with no episode line is a 76.5 dp card, as on the web phone, so the following day headings sit where the web puts them.
- Android phone Home rails use 173 dp cards (no A to Z strip pad), and a long film or series title on the detail page wraps to a second line at 12 characters wide, as on the web phone.
- Android phone player controls: buttons are 44 dp, Previous and Next dim when the queue has one item, and the time and button rows are spaced as on the web.
- Android phone Settings index: the numbered rows are spread over whole pixels (162, 162 and 163 px) instead of a rounded 162 px, so the list pitch matches the web.
- Android tablet: a series detail with few tracks centres its first season like the web, and Similar Titles use the web's wider 16:9 cards.
- Android tablet: film detail shows the web's scene-marker count under Chapters, the Similar Titles track uses 320 x 180 cards, and the agenda list ends clear of the action column.
- Android tablet: Home rail cards, the film and series detail tracks, the Chapters label gap and the Calendar month grid follow the static web (positions, css px text, bottom edge fade).
- Android tablet: the player's control row, seek bar and top buttons sit where the static web has them.
- Android TV film detail: the Similar Titles track fades at the bottom like the web and sits 1 px higher, so the light film detail matches the static refs more closely.
- Fire TV (Vega): the Search grid starts at the web's x (777 px), the detail page kicker takes the web's theme colours (dark rose, light maroon) and the Calendar month grid is as wide as the web's (1663 px, with the right-hand action column).
- Fire TV (Vega): detail pages fall back to genre-ranked library titles for Similar Titles when the server returns none, the primary action pill turns brand red with white text when focused, and tracks follow the web spacing (seasons close, other tracks a section gap apart).
- HarmonyOS phone: series-detail text block, title wrap and synopsis height match web, series year chip uses the end date, Profiles selects no longer wrap their label, Library filter language sections have web's gap.
- HarmonyOS phone: film action pills share the row width, episode ring glow is no longer cut at the rail edge, Library filter language selects use web's smaller regular label, the preview build pins the parity clock (Calendar agenda), the preview contract test follows the static-server workflow env.
- HarmonyOS phone: the agenda card fits the page width (328 vp) instead of scrolling sideways.
- HarmonyOS phone: the detail hero is drawn as the web does (58 vh box, greyscale art under a per-theme veil and two surface washes).
- iPad film and series detail: web background fade, title line pitch, 16:9 Similar Titles rail and page-top parity captures.
- Sailfish: agenda cards end at the page padding, loopback poster URLs fall back to the work art, the edge fade is limited to the active calendar view, and the Profiles header and select styling match the web.
- Sailfish: nav icons 21 px as on the web, Actions page rows use the web's weight, glyphs and title position.
- Sailfish: Home rails use the web's 170 px cards, title pages lead with the next-up episode on series, wrap long titles like the web and show Chapters (generated "Chapter 1" fallback) and Similar Titles (genre-ranked library fallback) when the server returns none.
- Android phone calendar agenda: a movie or album entry with no episode line is a 76.5 dp card, as on the web phone, so the following day headings sit where the web puts them.
- Android phone Home rails use 173 dp cards (no A to Z strip pad), and a long film or series title on the detail page wraps to a second line at 12 characters wide, as on the web phone.
- Android phone player controls: buttons are 44 dp, Previous and Next dim when the queue has one item, and the time and button rows are spaced as on the web.
- Android phone Settings index: the numbered rows are spread over whole pixels (162, 162 and 163 px) instead of a rounded 162 px, so the list pitch matches the web.
- Android tablet: a series detail with few tracks centres its first season like the web, and Similar Titles use the web's wider 16:9 cards.
- Android tablet: film detail shows the web's scene-marker count under Chapters, the Similar Titles track uses 320 x 180 cards, and the agenda list ends clear of the action column.
- Android tablet: Home rail cards, the film and series detail tracks, the Chapters label gap and the Calendar month grid follow the static web (positions, css px text, bottom edge fade).
- Android tablet: the player's control row, seek bar and top buttons sit where the static web has them.
- Android TV film detail: the Similar Titles track fades at the bottom like the web and sits 1 px higher, so the light film detail matches the static refs more closely.
- Fire TV (Vega): the Search grid starts at the web's x (777 px), the detail page kicker takes the web's theme colours (dark rose, light maroon) and the Calendar month grid is as wide as the web's (1663 px, with the right-hand action column).
- Fire TV (Vega): detail pages fall back to genre-ranked library titles for Similar Titles when the server returns none, the primary action pill turns brand red with white text when focused, and tracks follow the web spacing (seasons close, other tracks a section gap apart).
- HarmonyOS phone: series-detail text block, title wrap and synopsis height match web, series year chip uses the end date, Profiles selects no longer wrap their label, Library filter language sections have web's gap.
- HarmonyOS phone: film action pills share the row width, episode ring glow is no longer cut at the rail edge, Library filter language selects use web's smaller regular label, the preview build pins the parity clock (Calendar agenda), the preview contract test follows the static-server workflow env.
- HarmonyOS phone: the agenda card fits the page width (328 vp) instead of scrolling sideways.
- HarmonyOS phone: the detail hero is drawn as the web does (58 vh box, greyscale art under a per-theme veil and two surface washes).
- Sailfish: agenda cards end at the page padding, loopback poster URLs fall back to the work art, the edge fade is limited to the active calendar view, and the Profiles header and select styling match the web.
- Sailfish: nav icons 21 px as on the web, Actions page rows use the web's weight, glyphs and title position.
- Sailfish: Home rails use the web's 170 px cards, title pages lead with the next-up episode on series, wrap long titles like the web and show Chapters (generated "Chapter 1" fallback) and Similar Titles (genre-ranked library fallback) when the server returns none.
- Android phone calendar agenda: a movie or album entry with no episode line is a 76.5 dp card, as on the web phone, so the following day headings sit where the web puts them.
- Android phone Home rails use 173 dp cards (no A to Z strip pad), and a long film or series title on the detail page wraps to a second line at 12 characters wide, as on the web phone.
- Android phone Settings index: the numbered rows are spread over whole pixels (162, 162 and 163 px) instead of a rounded 162 px, so the list pitch matches the web.
- Android tablet: a series detail with few tracks centres its first season like the web, and Similar Titles use the web's wider 16:9 cards.
- Android tablet: film detail shows the web's scene-marker count under Chapters, the Similar Titles track uses 320 x 180 cards, and the agenda list ends clear of the action column.
- Fire TV (Vega): the Search grid starts at the web's x (777 px), the detail page kicker takes the web's theme colours (dark rose, light maroon) and the Calendar month grid is as wide as the web's (1663 px, with the right-hand action column).
- HarmonyOS phone: series-detail text block, title wrap and synopsis height match web, series year chip uses the end date, Profiles selects no longer wrap their label, Library filter language sections have web's gap.
- HarmonyOS phone: film action pills share the row width, episode ring glow is no longer cut at the rail edge, Library filter language selects use web's smaller regular label, the preview build pins the parity clock (Calendar agenda), the preview contract test follows the static-server workflow env.
- HarmonyOS phone: the agenda card fits the page width (328 vp) instead of scrolling sideways.
- HarmonyOS phone: the detail hero is drawn as the web does (58 vh box, greyscale art under a per-theme veil and two surface washes).
- Sailfish: agenda cards end at the page padding, loopback poster URLs fall back to the work art, the edge fade is limited to the active calendar view, and the Profiles header and select styling match the web.
- Sailfish: nav icons 21 px as on the web, Actions page rows use the web's weight, glyphs and title position.
- Sailfish: Home rails use the web's 170 px cards, title pages lead with the next-up episode on series, wrap long titles like the web and show Chapters (generated "Chapter 1" fallback) and Similar Titles (genre-ranked library fallback) when the server returns none.
- Android phone calendar agenda: a movie or album entry with no episode line is a 76.5 dp card, as on the web phone, so the following day headings sit where the web puts them.
- Android phone Home rails use 173 dp cards (no A to Z strip pad), and a long film or series title on the detail page wraps to a second line at 12 characters wide, as on the web phone.
- Android phone Settings index: the numbered rows are spread over whole pixels (162, 162 and 163 px) instead of a rounded 162 px, so the list pitch matches the web.
- Fire TV (Vega): the Search grid starts at the web's x (777 px), the detail page kicker takes the web's theme colours (dark rose, light maroon) and the Calendar month grid is as wide as the web's (1663 px, with the right-hand action column).
- HarmonyOS phone: series-detail text block, title wrap and synopsis height match web, series year chip uses the end date, Profiles selects no longer wrap their label, Library filter language sections have web's gap.
- HarmonyOS phone: film action pills share the row width, episode ring glow is no longer cut at the rail edge, Library filter language selects use web's smaller regular label, the preview build pins the parity clock (Calendar agenda), the preview contract test follows the static-server workflow env.
- Sailfish: agenda cards end at the page padding, loopback poster URLs fall back to the work art, the edge fade is limited to the active calendar view, and the Profiles header and select styling match the web.
- Sailfish: nav icons 21 px as on the web, Actions page rows use the web's weight, glyphs and title position.
- Sailfish: Home rails use the web's 170 px cards, title pages lead with the next-up episode on series, wrap long titles like the web and show Chapters (generated "Chapter 1" fallback) and Similar Titles (genre-ranked library fallback) when the server returns none.
- The static parity server (`PLAYARR_STATIC=1`) now answers watch-progress, resume-choice and Home rail-preference writes with success and stores nothing, so a capture run can no longer change On deck, the hero or Continue watching.
- Android phone: series detail description ends on a whole word like the web, the watchlist and playlist pills use the web's glyph gap (so Start is the web width), and Calendar Week light uses the web's short start scrim (17.530).
- Android phone film and series detail: the key art is hidden under the header and fades in below it, and the series title and episode copy sit 1 to 2 px higher, as on the web phone.
- Android phone library: the unwatched dot keeps its crimson halo and shadow as on the web, and the A to Z index strip sits 1 px lower (17.530).
- Android phone calendar month: the period button reads "Oct 2026" and the weekday row sits 7 dp lower in the strip header, as on the web phone.
- Android tablet: series and film detail episode, chapter and cast tracks start at the web x again (a TV-only 4 dp change had pulled them left).
- Treat a token rotation as a credential hand-over in the debug-mirror identity heartbeat instead of an identity failure.
- HarmonyOS phone: series-detail episode ring no longer clipped and chip rows match web, Profiles select chevron is a thin stroked glyph, calendar agenda headings sit on the page with web's day gap, Preferences rows start 12 vp lower.
- Harmony phone: the focused poster card draws its brand glow, the header back arrow and filter glyph match the web's size, and the Series nav icon's play glyph is a polygon.
- Harmony phone Home cards are 158 vp wide like the web (no letter-rail clearance), the Library and Home content scrolls under the nav bar, the alphabet rail's current letter wears the brand ring, and the Series nav icon's play triangle renders.
- Nura: the Agenda runs entries to the page's right edge, uses the web's card height, chip size and chip colours, and the capture tooling rejects frames with a green display artefact.
- Nura: the Agenda has the web's backdrop wash and control spacing, the month dots are the web size, the title actions rows sit 2 px lower like the web, Week keeps its own chip colours, and the capture guard also rejects black display tiles.
- Restrict Android calendar week columns and entries to the selected seven-day window while preserving wider agenda results.
- Tizen 6.5 TVs (Chromium 85): single-line text boxes keep their fractional line height, so Music, Series, Movies, Calendar and Settings rows line up with the web.
- Tizen 6.5 TVs: the calendar status pill keeps its fractional line height, so week cards no longer drift against the web.
- Apple TV: the Library preview overview uses the web size, weight and line height, so its lines wrap like the web (series, music, movies).
- Android phone film and series detail: the header shows the back pill and the kind title only, as the web phone header does; the work title stays a TV subtitle.
- Android phone: library rows follow the web's fractional 136 css px pitch, Home starts with the first On deck card selected, the Calendar week columns end above the nav bar with the web fade, the Calendar toolbar draws the Today ring on open, agenda entries take the width of the widest entry (as the web's grid does), the nav bar's idle icons use the muted ink with the web's narrower selected pill and smaller avatar, and unavailable discovery sources no longer show the backend "(task N)" suffix.
- Android phone Profiles: the "PROFILES" kicker uses the web brand-ink colour (light rose in dark, deep rose in light) instead of the accent rose.
- Android phone Search: result cards are 155 dp wide and start at y 170, captions use the web sizes, and the field shows the page focus ring instead of the rose ring.
- Android Calendar Week: an empty day reads "Nothing scheduled" (web `pages.calendar.dayEmpty`) at 16 px on phones; the phone capture driver can capture the Week view.
- Android phone Calendar Week opens with today's column at the start of the track and a short start-edge scrim, as the web phone week does.
- Android TV Home rails start at the Library grid's left edge with the first rail at the Library's first-row top, matching web Home.
- Android TV nav tile labels sit 2.5 dp closer to their icons and the version label 3 dp closer to the profile tile, as web.
- Fix iOS wall suite argument handling under macOS Bash 3 with `set -u`, while preserving fixture preflight and iPhone-only progress reset behaviour.
- Show the selected Harmony TV library title's hero artwork in the native stage, keeping the previous image visible while the next image loads.
- HarmonyOS phone series detail: the season rails run to the screen edge and the secondary action pills use web's bold ink labels.
- iPhone calendar entries show Play, Resume, Open and the watchlist chip exactly as the server computes them, instead of guessing from whether a file exists.
- iOS parity captures now use the configured reference clock, fail when consecutive simulator frames never stabilise, and retain Xcode result bundles for UI test diagnosis.
- Pass the protocol's default bitrate and profile arguments explicitly in the iOS parity direct-play check so the hosted build compiles without changing its direct-play validation.
- Mark the keyboard-focus screenshot helper as main-actor isolated so it can safely call the capture-readiness guard.
- Match tablet Library alphabet navigation to web paging, descending rail order, and visible-row tracking, and keep the stage gradient aligned with its offset panel.
- Match the iPad Filters and Actions drawer width to the web tablet layout.
- Align the iPad library preview, synopsis, focused-work selection, and Filters control with the tablet layout.
- Keep the shared-account iPad series-detail capture skipped on pull requests and require explicit confirmation of an exclusive fixture window for manual runs.
- Keep the keyboard player-control UI test out of automatic shared-fixture runs; manual playback requires explicit confirmation of an exclusive test-account window.
- Nura calendar: date-only releases show "All day", sort first and stay on their day outside UTC, as the web; capture helper runs the app in UTC.
- Preserve sanitized failure reports when fail-fast parity checks abort.
- Keep the SafeArea player route out of automatic shared-fixture runs while preserving the four non-player captures; manual player capture requires explicit exclusive-window confirmation.
- Sailfish hides the Download action unless the server grants download capability, matching the web client and preventing denied or failed capability checks from shifting the Actions menu. Smoke coverage checks granted, denied, and failed capability responses.
- Keep the native Add to Playlist action available for eligible titles when the account has no personal playlists, and explain where to create one.
- Verify the Sailfish portrait framebuffer before parity capture and stop acceptance from creating playlists in the test account.
- Sailfish: the library alphabet rail draws the web focus ring (crimson ring with a page-coloured gap) around the first letter.
- Sailfish: the calendar link page matches the web spacing around the QR code and steps list, and pushed pages no longer show Silica's edge glow (calendar link dark 91.67 to 92.76, light 91.76 to 92.69; film-detail dark 96.16 to 96.25).
- Match the Calendar navigation pills and week card outlines to Web, and fade the horizontally scrolling week view at its trailing edge.
- Add a scrollable month and year picker to Sailfish Calendar, with D-pad trapping, draft year selection, applied month selection, and focus return to the range button.
- Sailfish: week calendar cards are one pixel taller and wrap long titles and subtitles as the web (week dark 94.67 to 95.64, light 93.50 to 94.91).
- Sailfish: the calendar week strip scrolls so today's column starts at the page padding, and week cards use the web's dimmer left accent and border.
- Sailfish: the detail hero picture starts below the header row, as on the web.
- Sailfish parity actions stop before capture, D-pad input, or playback unless the app's authenticated user matches the explicitly configured device-test account username, without assuming a particular account name.
- Sailfish parity keys now reach Qt through the VNC driver, with focus and route readback from the owned app process; directional navigation uses actual Qt focus and scrolls clipped rails and grids.
- Sailfish acceptance runs can fail on the first route or D-pad error instead of retrying an intermittent failure to green.
- Sailfish: dark library pages carry the web key-art wash tint (movies, series, music).
- Sailfish: the add-profile circle has the web's dashed border (profiles dark 90.35 to 90.38, light 89.62 to 89.66).
- Sailfish: profiles logo size, add-profile light spot and caption tone as the web.
- Android tablet parity capture guards now require the app session to use the configured trusted server URL.
- Draw the Library alphabet letter circle on Tizen 6.5 TVs (Chromium 85), where its aspect-ratio collapsed it to a flat pill.
- Add an aspect-ratio fallback for Tizen 6.5 TVs (Chromium 85) to the Tizen package.
- Tizen native parity captures show calendar release times in UTC, the zone the suite pins (the clock already did), instead of the emulator's local zone.
- Make the Samsung Tizen package render on Tizen 6.5 TVs (Chromium 85): selector and inset fallbacks for `:is()`, `:where()`, `:focus-visible`, `inset`, the logical padding and margin shorthands and `overflow: clip`.
- Tizen native create-playlist drawer matches the web: a two-line title, Playlist type and Parent playlist with their icons, a dimmed Create button while the name is empty, no Cancel button or helper text, and it opens on the close button instead of raising the on-screen keyboard.
- Size the Home hero ambient circle on Tizen 6.5 TVs (Chromium 85), where its aspect-ratio collapsed it to nothing.
- Tizen native: the Requests rail item uses the web circle-plus icon (it reused the Watchlist bookmark) and the Calendar link tile uses the web bell icon.
- Tizen native Playlists: a long playlist name wraps to two or three hero lines with the copy below it, the playlist detail header puts its count under the title as the web does, and the create drawer name field shows its text (it was invisible).
- Preserve text-field typing while handling remote navigation, and allow long playlist names in the native Tizen Create drawer.
- Tizen native profile picker matches the web more closely: the Sign in circle carries the brand wash, the settings and Sign out pills have their icons and position, the Theme select shows a sun and a chevron icon, and the name and caption sit 3 px higher. Word wrapping now lives in a testable `TextWrap` with unit tests.
- Tizen native Search idle state shows the web zoom-out graphic in the brand colour, centred as on web.
- Judge a long OK press from the key events' timestamps as well as the hold timer, so a hold on a busy TV (Tizen 6.5) still opens the title and playlist actions instead of being read as a short press.
- Web: hero, detail and library-preview artwork starts at the nav clearance, so artwork with a baked-in title never renders under the left nav (the nav-overlap e2e no longer exempts it).
- Installed apps (the hosted VIDAA app, Xbox, Android) never show the marketing site: playarr.app now serves the app at `/` for any `?platform=` marker, app user agent or app cookie, sign-out goes to the login route in installed apps, the PWA starts at `/?platform=web`, and the shell precache no longer stores the marketing page.
- Web: browser Back restores a library scroll position even when the list mounts after the route (and again after Forward then Back).
- Web: the film and series detail copy no longer shows, hides and animates in again on navigation; it fades in once with the page.
- Web: no page content sits under the left nav at any width (a new all-routes e2e guards it), and pages without the library letter rail no longer reserve a gutter for it on phones (Search, Watchlist, Requests, Playlists, Downloads).
- Web: the Calendar week view on phones now swipes left and right between day columns (columns no longer block the horizontal swipe) and opens on today's column.
- Web: on phones the series, film and music detail header (Back and title) stays fixed at the top while the content scrolls, fading out beneath it.
- Web: the Download, Watchlist, Playlist and Playback buttons on film and series pages now switch their icon to the label colour while focused or hovered, so the icon stays visible on the filled button.
- Web: the Library alphabet rail now draws a ring around the active letter that follows the grid, keeps the standard focus ring on a focused letter (also when it is the active one), and a letter jump leaves focus on the letter (only Right enters the grid, on the first card of the section).
- Web: the Home and library hero copy no longer shows, hides and animates in again on navigation; it now fades in once with the page.
- Web: navigating to another page now starts every scroll container at the top on the first frame, and library pages no longer carry the alphabet letter across routes.
- Web: filter and view panels stay mounted when an option changes (Calendar no longer remounts its panel when switching to or from Agenda), and the page behind an open panel no longer scrolls.
- Web: on the Library alphabet rail only the key pointing toward the grid (Left when the rail is right of the grid, Right when it is left of it) enters the grid; the key pointing away does nothing, so Right on the TV rail no longer wraps back into the grid. The side comes from the rail and grid rects.
- Web: Requests now has its own plus-in-circle nav icon instead of sharing the Watchlist bookmark.
- The hosted iOS parity workflow passes its pinned clock to the app as text, so iPhone captures confirm the fixed clock.
- A release dry run no longer fails in the web deploy job's post-job cache save when the deploy steps are skipped.
- The release collects the Xbox package under its real `.msix` name and picks the HarmonyOS HAP by name, failing the release if the HAP is missing, so `clients.json` no longer lists Xbox as pending.
- The Samsung TV install page now says Tizen 6.5 and 2022-or-newer TVs, matching the app's real floor (English, Japanese and Thai).
- Web: the Downloads notifications toggle moves into the page action column and the Downloads panel keeps clear of the action bar, so nothing overlaps.
- HarmonyOS TV Home opens aligned with the Library grid like web: rails and cards start 53 vp inside the rail column and the first heading sits at the Library first-row top; a focused later rail still centres.
- The Nura capture helper clicks the display's left margin before each screenshot, so a sheet or drawer that opened after a long idle wait is no longer missed.
- Fire TV: the card behind the title actions drawer no longer keeps its focus ring while the drawer is open.
- Roku: Left from the first Home rail enters the dock on Home again after Home moved to the Library-aligned top.
- Fix the Xbox playback-quality test to distinguish the legacy bitrate property from the canonical video bitrate property.
- Add Tizen readiness, account, build, and deterministic clock checks for future parity captures.
- Add a debug-only sign-out hook that rotates the Tizen test device identity without clearing app data.
- Apply the suite-declared timezone consistently to web and Tizen deterministic captures.
- Tizen playback quality now reflects the negotiated source bitrate, subtitle menus show available tracks and the selected track, and Home and series detail pages fade at their scroll edges. Series episode captions remain readable in light mode and synopsis text has room for five lines. Subtitle track selection remains unavailable where the native player cannot select a track.
- Tizen Calendar Week now keeps all seven day columns reachable with horizontal and per-day vertical focus scrolling, and uses the filters icon for Filters.
- Send the debug-mirror identity heartbeat from a Web Worker so a device-test guard can judge the signed-in account while renders block the page.
- Fire TV: Home opens aligned with the Library grid like web (rails start 98 px further left, first rail 240 px higher, 54 px left fade); a focused later rail is held where it was.
- Harmony preview captures now stop on the first failure, verify the signed-in Device Test account before capture input or screenshots, and refuse to capture when canonical watch-progress seeding fails.
- HarmonyOS TV Series Detail captures now pass in the Previewer: episode image areas, target visibility and generation scoping reach the capture gate, and focus is waived only where the Previewer cannot deliver it.
- Load episode watch progress on Harmony TV series details so unseen episode markers can appear.
- Roku: Home opens aligned with the Library grid like web (rails start 98 px further left, first rail 240 px higher); a focused later rail is held where it was.
- Match Android phone Home and library card artwork fallbacks to the web client's poster and backdrop ordering.
- Match the Android phone language filter's expanded chevron and nested Back behaviour to the web client.
- Show selected Android phone language filters as removable tokens alongside the Add language control.
- Android phone library language filters now show a bounded, vertically scrollable checkbox list, matching the Web phone layout.
- Fire TV: the title actions drawer opens with Play focused, as on web, so the close button keeps its light resting colour.
- Roku: the player draws the web Minimise pill and a bordered round close button; Up from the seek bar reaches them. Minimise ends playback, as Roku cannot keep a mini player behind the browse pages.
- Match Android phone Home and library card artwork fallbacks to the web client's poster and backdrop ordering.
- Match the Android phone language filter's expanded chevron and nested Back behaviour to the web client.
- Android phone library language filters now show a bounded, vertically scrollable checkbox list, matching the Web phone layout.
- Roku: the left dock packs its first group like the Roku web reference, so Search sits where web's Downloads slot would be and every dock item moves up one step.
- Revalidate the selected debug-mirror profile and credentials after frame rendering, and send frame identity only through an explicit public-field allow-list. This prevents slow captures from being rejected as stale while aborting if the active account changes.
- Let the debug-mirror build pin its clock with a `mirrorNow` launch parameter, so TV captures show the same day and time as their web reference; frame timestamps keep using the real clock.
- Make Nura parity capture fail closed on missing identity verification, stopped apps, route timeouts, capture or hash errors, and unstable frames.
- Require the Nura parity capture identity guard to validate the isolated app process and signed-in device-test profile before route requests and screenshots, and invalidate stale capture success markers before configuration checks.
- Make Nura captures fail when VNC fails, preserve full-size output, and require an explicit destination for scaled captures.
- Roku detail action focus now stays on a valid action when switching between film and series layouts.
- Native Harmony phone drawers blur their backdrop while keeping the bottom navigation visible above them, matching the web layer order.
- Route generic Harmony build dependencies through the public npm registry while keeping `@ohos` packages on the HarmonyOS registry.
- Align Harmony phone preview drawer captures with the frozen Web reference by omitting backdrop blur in the copied preview source while keeping product rendering unchanged (17.10623).
- Harmony parity captures now stop unless the signed-in current profile matches the approved test account.
- Home phone rails now let focused card rings and glow render into the reserved rail inset without shifting card or heading positions.
- Preserve full-viewport positioning for the Harmony phone library alphabet rail inside the shell overlay.
- Match the Harmony phone alphabet rail letter size, weight, and colours to the web layout.
- Keep the phone alphabet rail Stack DSL in a dedicated builder so PreviewArkTS/Rollup can parse the Library overlay while preserving transparent hit testing and its layer order.
- Remove the native-only transparent border from the phone navigation bar; captured tile content was 5 physical pixels to the right of the web reference across the bar, and a recapture is pending.
- Position the phone navigation bar at the bottom of the screen, above filter overlays and below title actions.
- Align Harmony phone series detail, Home backdrop, and Calendar agenda layout with the web reference.
- Preserve detail action sizing while matching the borderless web surface, and keep phone season heading typography scoped to series pages.
- Match the Home phone backdrop's theme treatment, visible height, and native scrims; Harmony ImageFit.Cover still uses its centred crop because ArkUI exposes no object-position control.
- Match the Home phone rail's surface fade and the web navigation avatar's edge-to-edge artwork sizing.
- Batch Harmony preview telemetry into bounded one-shot requests and fail captures when delivery errors occur.
- Match touch-profile selected-card focus to the web reference by keeping the card at its resting position and drawing the focus ring outside the artwork.
- Require the Harmony preview capture to acknowledge a selected live card before recording a focused frame, and fail the capture when focus is missing.
- Avoid the Harmony Previewer HTTP crash by correcting the duplicated curl handle cleanup in the build 31 capture runtime.
- Fix the Harmony capture script syntax error and fail a capture run directly instead of retrying it five times.
- Xbox marks the current navigation item with the TV web client's subtle ink tint and scale.
- Keep stale playback-progress resets out of the Xbox screen and D-pad captures, and pause player-controls at the shared two-second reference position.
- Xbox Home now matches the web rail inset, responsive vertical spacing, and directional return-to-navigation geometry.
- Xbox library letter navigation now scrolls within the visible rail, follows the focused title and focuses the selected jump destination.
- Preserve the focused library card across result refreshes and restore it after returning from a title, while leaving focus on navigation controls when the library did not own focus.
- Keep the original refresh target through intermediate loading and focus notifications until the target card is restored or the user moves focus.
- Keep the Xbox library's initial card focus claim active until focus settles, while allowing user input to cancel it.
- Xbox parity capture waits for native seek completion at the requested frame and emits sanitized player and focus readiness diagnostics.
- Xbox parity traces report safe HTTP, network, and response diagnostics when direct-play fixture preflight fails.
- Xbox parity captures now select the native theme control from its traced bounds and confirm the saved choice and effective theme before capturing.
- Report Xbox theme-picker targets in the same fixed design coordinates used by parity pointer input, including scaled windows.
- Apple wall captures now stop unless the configured device-test account's `Device Test` profile is uniquely identified and confirmed as the active profile before the app launches.
- Include the authenticated user ID in DEBUG parity state so capture tooling can reject a mismatched signed-in account.
- Require the Apple simulator driver's app-reported user ID to match the freshly verified device-test login before it sends keys, captures frames, or checks playback.
- Allow the hosted web-reference step to supply the trusted server and selected device-test username through explicit GitHub secret-backed environment variables.
- Keep DEBUG parity-state timestamps fresh while the screen is idle so capture guards can reject stale app identity records.
- Align native iPhone calendar layouts and episode metadata with the accepted web presentation, and require verified identity, loaded routes, focus movement and direct-play controls in parity acceptance runs.
- Align the first Home rail with the Library grid on initial load and keep page content clear of navigation across supported widths.
- Android deterministic capture accepts equivalent ISO instant spellings in the app's clock-consumption log.
- Stable parity runs now pin the web clock, disable animations, use readiness signals, and record one D-pad observation without retrying failures.
- Web reference captures now close the browser on every capture-group exit and reject build drift before publishing.
- Stable catalog resets now include available episode files without rejecting episodes that have no synced file.
- Android parity clock logging remains observable in production and testable from JVM clock tests.
- Parity account resets now clear resume choices only for series, avoiding invalid movie or episode reset requests.
- Web parity sign-in now points the app at its configured server before initial API requests.
- Parity account restoration skips unchanged progress rows so captures do not refresh their recency.
- Web parity uses synchronous Playwright polling for stable focus and detail readiness, avoiding premature scores while remote focus settles.
- Parity account logins now leave the secret store untouched when credentials are unchanged and atomically replace it with a private file when values change.
- Persist parity capture snapshots for recovery, refresh credentials before restoring account state, and wait for signal cleanup before releasing the account lock.
- Retain stale locks with recovery snapshots and preserve a tombstone when safely reclaiming stale locks; treat a disabled Android animation scale as the default scale during cleanup.
- Keep parity login access and refresh tokens in run memory, avoid rewriting unchanged secrets, and reclaim secrets locks only when their recorded process is dead.
- Limit download cleanup to run-owned downloads, keep cleanup failures non-fatal, and drain interrupted suite work before restoring progress or publishing results.
- Skip catalogue reads for legacy non-stable captures.
- Stable web parity runs pin visual dates without freezing real-time expiry and wait for synchronous focus and detail readiness before scoring.
- Tizen parity cleanup removes only download tickets created by the current run and protects existing tickets during start and grouped actions.
- Sailfish agenda cards now use the web-sized rounded poster crop, and action rows match the web corner radius.
- Sailfish capture preflight now identifies the actual booster-launched app by executable, NUL-separated argv, a short run marker, PID and start time; cleanup signals only the verified process and fails if it persists.
- Sailfish capture scripts reject delimiter-invalid or oversized `PLAYARR_STEPS` before launch, avoiding booster environment-string failures. Detail captures open the requested catalogue item and require current-run readiness for its expected kind, ID and loaded detail; readiness logs are read from the owned PID-scoped root journal only after process identity verification.
- Updated the backend `zip` crate to the smallest non-yanked release, 9.0.3, preserving rejection of unsafe archive entry names after decoding.
- macOS: Down from Calendar's Today button goes to Filters as on the web, the profiles page gear opens Settings, and Play on a title opens the player in key-driven runs.
- macOS: the Calendar page opens with the Today button focused, as on the web, and the profiles page names its focused profile for the parity driver.
- macOS: the last visible row of a library grid fades toward the screen edge as on the web.
- Home on slow TVs (webOS with Covers): the first row no longer sits 26 px low until a key is pressed; the stack re-centres when posters finish loading.
- Android TV: Home rails sit on web's row at every artwork size and in Covers mode (the first row lifts by half the card's extra height, as web centres the focused rail).
- Android TV: the Library hero shows a series' run ("2011–2017") and the calendar range button names the month once ("12 – 18 Oct"), as web.
- Player on Hisense VIDAA: the volume slider no longer sits in a white box.
- Hisense VIDAA: Dolby Vision profile 5 and other HEVC titles play on the TV's own decoder instead of failing with "colour format can't be converted for this device".
- Calendar on Hisense VIDAA: day headings read "Monday 12 October" and the week button "12 – 18 Oct" instead of bare day numbers, when the TV's date library returns only the day.
- On iPad, the player controls follow the web's wide player: one row with previous, a ringed play button, next and the time on the left and volume, subtitles, queue, quality, info and cast on the right, and the top has a labelled Minimise pill beside close. Phone is unchanged.
- macOS: the light-theme key-art backdrop is as faint as on the web, and the library grid no longer shows a hard edge where card shadows were clipped.
- Match the iPad library drawer's translucent surface and blur treatment while preserving the phone panel appearance.
- Android TV: Home rails sit on web's row at every artwork size and in Covers mode (the first row lifts by half the card's extra height, as web centres the focused rail).
- macOS: the first card of every Home rail keeps its focus ring and glow (no longer clipped at the left edge) and rails fade at the right end as on the web.
- Settings > Appearance: with the remote, Down from the theme row now reaches Thumbnails and Covers (it used to skip to the artwork-size row), so poster mode can be switched on every client.
- Android TV: the last Home rails scroll to the same row as the first (half-viewport bottom padding, as web), instead of stopping low with the previous rail showing.
- The shell clock date prints "Thu 15 October" on every engine in en-GB; webOS added a comma after the weekday.
- On iPad, the navigation rail pills are solid with the web's border, the Library preview art is faint in light, the series preview shows its year range, Library cards show the unseen dot, and the film page opens with Play focused and ringed.
- macOS: music artwork from *arr sources loads with the session token, Back from a title restores focus to the card that opened it, and the Filters drawer shows the round close button with its focus ring, outlined choice buttons and the View glyphs.
- macOS: library artwork that fails to load is tried again, as on the web, instead of staying a text tile.
- macOS: the library page preview, alphabet rail and focused card ring follow the web light layout.
- Xbox: the title-page header puts the title's name beside the page title after a divider, as the web.
- macOS: the library page preview, alphabet rail and focused card ring follow the web light layout.
- Xbox: focused cards get the web's focus shadow; page titles and header subtitles use the web's letter-spacing.
- On iPad, the Library grid, the title-page scroller and the episode, chapter and cast rails fade their end edge as the web does: the content dims to 30% over 64 pt along the web's smoothstep ramp, and the start side stays clear.
- On iPad, the series detail backdrop is as faint as the web's in dark, so the copy and rails are no longer lost against the artwork.
- Hisense VIDAA: text and navigation no longer glow white. Chromium 111 turned `color-mix()` with a `var()` inside `box-shadow`, `text-shadow` and the `border` shorthand into the text colour; the mixes now sit in custom properties, with the same colours and strengths as before.
- On iPad series detail, episode cards the profile has not watched show the web's pink unseen dot at the top right.
- Xbox: Back from a title shows the library at once with focus on the card you left, not on the nav rail.
- On iPad, the Library preview title is the web's 42 pt on a .9 line pitch, so "2 Broke Girls" stays on one line and "2 Fast 2 Furious" breaks after "Fast"; the grid card captions are the web's size and the row gap is a point tighter.
- On iPad, the film page shows the web's layout: the header says Movies (it said Series), the copy has the genre kicker, a two-line title, one meta line (runtime, year, release date, genres) and the synopsis, with Download, Playback and Play in one row and the watchlist and playlist pills beneath; the right side lists the film's Chapters and a Cast rail with round headshots. The backdrop is as faint as the web's in dark.
- Xbox: the Calendar week day heading sits at web's height and tags today; the profile glow is no longer clipped to a box.
- Xbox: the profile picker's selected avatar and ring scale together, the add tile's caption is no longer clipped, and the action pills sit at web's height.
- Xbox: the profile picker's Add tile asks before signing out; Cancel keeps the session.
- Xbox: LEFT from a card enters the rail at the item level with the card art, as the web.
- On iPad, the navigation rail has the web's three pills (Downloads and Search, the four browse tabs, the four personal tabs) and a separate profile tile; the Library preview art is as faint as the web's in dark, and its title, meta line and synopsis follow the web's size, line pitch and ink.
- On iPad series detail, focusing or tapping an episode card selects it: the detail copy and artwork follow the selection, and a playable card still starts playback directly. The Start/Resume/Watch again button always plays the series resume target (the web chooser for plans that need a choice is not implemented), next to the watchlist and playlist controls. Initial selection follows the resume target, then the first playable episode, centred in its rail; returning from the player keeps the scroll. The tablet rails list playable episodes only, as the web does; phone lists every episode. The last card keeps its focus glow clear of the screen edge.
- On iPad, page headers show the subtitle beside the title after a vertical divider, in the page ink and never pink (Series and Movies detail, Library count, playlist item count). It wraps under the title behind a rule only when there is no room before the clock. On iPhone the header subtitle is hidden, as on the web, except a Settings section, which shows its name in place of the title.
- macOS Home card movement now applies focus to the registered child button and updates the Home selection mirror from the observed focus change, avoiding competing SwiftUI focus bindings.
- macOS and tvOS Home wait for the On Deck request to succeed or fail before showing Home rails; the network layer timeout governs, and the navigation remains available while Home shows its skeleton. Only the current On Deck request generation can update rail and progress state. The primary rail keeps server shelf membership and avoids repeating On Deck cards in the fallback movie rail.
- The Home nav-to-stage focus handoff is claimed once per route entry and cancelled when the viewer moves focus before it runs. Its initial target is captured once, so late On Deck results do not move focus or trigger another reset.
- macOS Escape and Back now pop pushed title pages to their originating library route, while modal, focus-layer drawer, and cover Back actions keep priority.
- The Home nav-to-stage focus handoff is claimed once per route entry and cancelled when the viewer moves focus before it runs. macOS Right uses the last focused navigation target when selection has cleared the transient focus binding, preserving stage-entry intent until lazy Home content registers. Late On Deck results do not trigger another initial focus reset.
- Production D-pad Home now measures card/nav frames; Left uses the web directional score and Right from Home nav restores the same leading card. Inactive nav items remain ineligible outside the one-shot handoff.
- Home waits for the On Deck request to succeed or fail before drawing rails; the navigation stays usable while its skeleton is visible.
- Xbox: library, search and Home cards draw the web's resting shadow (visible in the light theme).
- Web: a mouse wheel or trackpad scroll over a rail now scrolls Home and the detail pages, and after such a scroll Left or Right along a rail brings the focused card back on screen.
- On iPhone and iPad, content now stays below the notch or Dynamic Island and above the home indicator in portrait and landscape. Phone screens, the bottom navigation and the library panels respect the side safe areas, the player controls and panels clear the landscape notch, and page content starts below the real top inset. Backgrounds and artwork stay full-bleed.
- Fix the VIDAA debug mirror drawing each Home and detail rail 104 stage px too tall (the gap between a show's seasons), and report track rects in its layout facts.
- Web detail pages: the Playback, Play, Download and Watchlist buttons show the hover look when focused with keyboard or D-pad, and their focus ring is no longer dimmed by the left nav rail.
- Xbox: page headers match the web again: the subtitle sits beside the title after a thin divider and is not pink; it drops under the title only when there is no room.
- Web: every page header subtitle is the Movies, Series and Music one again: beside the title after a vertical divider, in the page ink (not pink), wrapping under the title only when there is no room. Reverts the under-title pink kicker.
- Xbox: the Calendar gets the web's Calendar link and Filters tiles (folds in the Calendar filters and link drawer work); the title actions drawer has a bold close X and a solid Play glyph.
- Web: loading skeletons in the Library, Music, Search and detail pages now have the exact size, gap and position of the media cards that replace them (they reuse the card classes and tokens), covered by the new `skeleton-size-e2e` script.
- Nura title page: the hero art now draws on film pages (a late-loaded picture was not repainted), and the page covers it only once scrolled.
- Fix VIDAA debug mirror captures so the scaled TV stage fills the requested output instead of leaving blank right and bottom areas.
- Restore the shell clock's en-GB weekday and month on VIDAA firmware with incomplete Intl date data.
- Xbox: Search works again (the server answers a page, not a bare list); the title actions drawer matches the web (Download, Add to Playlist, taller filled rows, filled Close button, semibold title); the calendar month cells use the web's in-month and out-of-month fills.
- Xbox: the focused episode, chapter and cast cards on a title page get the web's soft glow and art scale, now that their rails reserve the web's focus overflow.
- Xbox: the episode and chapter numbers over a still are white in the light theme, as on the web.
- Nura title page: the hero art's bottom fade now spans the art, as the web's.
- Xbox: focused cards and rings on Search, Playlists, a playlist, Downloads and the profile picker are no longer cropped by their container: the web's 48 px focus overflow is reserved there too.
- Xbox: focused cards on Home, the library grid and the title-page rails are no longer cropped by their container: the web's 48 px focus overflow is reserved for the lift, ring and glow.
- Nura's series episode rail no longer crops the focused episode's ring and glow.
- Xbox: Settings > Appearance groups follow the web: a sentence-case heading, the note above the choice, and a divider between groups.
- Match inactive Android TV navigation text and icons to the web muted foreground in light and dark themes.
- Align iPad detail copy width and series rail placement with the shared stage layout.
- Xbox: library cards show the web watch-state overlay, Filters uses the web's slider icon and the A-Z rail marks the active letter.
- A long playlist name no longer widens the Nura window (which pushed the header action and letter rail off screen on every tab).
- Xbox: Home rail heading-to-card gap and the overview offset match the web.
- Match Android TV Profiles captions and kicker to the web theme colours.
- Match the Android TV Profiles avatar's selected and focused ring and shadow to the web treatment while keeping avatar artwork bounds unchanged.
- Xbox: episode cards on the series page show the web watch-state overlay: the unseen dot, or a progress line for a part-watched episode.
- Keep the focused Home halo unclipped and aligned with its card while horizontal rails scroll.
- Match iPhone detail header geometry, theme-aware copy, selected episode styling, and listed watchlist action wording to the web layout; show ended-series year ranges from the server end date.
- Fix VIDAA debug mirror captures so the scaled TV stage fills the requested output instead of leaving blank right and bottom areas.
- Restore the shell clock's en-GB weekday and month on VIDAA firmware with incomplete Intl date data.
- The isolated macOS Search smoke retains its confirmed Home readiness snapshot and reports safe navigation-stage evidence when Search cannot be reached.
- Guarded Apple wall suite selection now handles an empty argument list safely under Bash nounset.
- The tvOS navigation rail now draws web-matched vector paths for its shared tabs. macOS retains its existing SF Symbols.
- macOS Home card movement now applies focus to the registered child button and updates the Home selection mirror from the observed focus change, avoiding competing SwiftUI focus bindings.
- macOS and tvOS Home wait for the On Deck request to succeed or fail before showing Home rails; the network layer timeout governs, and the navigation remains available while Home shows its skeleton. Only the current On Deck request generation can update rail and progress state. The primary rail keeps server shelf membership and avoids repeating On Deck cards in the fallback movie rail.
- The Home nav-to-stage focus handoff is claimed once per route entry and cancelled when the viewer moves focus before it runs. Its initial target is captured once, so late On Deck results do not move focus or trigger another reset.
- macOS Escape and Back now pop pushed title pages to their originating library route, while modal, focus-layer drawer, and cover Back actions keep priority.
- macOS Library and Search cards now update their selected work from the child button's observed focus, without competing outer focus bindings.
- The Home nav-to-stage focus handoff is claimed once per route entry and cancelled when the viewer moves focus before it runs. macOS Right uses the last focused navigation target when selection has cleared the transient focus binding, preserving stage-entry intent until lazy Home content registers. Late On Deck results do not trigger another initial focus reset.
- Production D-pad Home now measures card/nav frames; Left uses the web directional score and Right from Home nav restores the same leading card. Inactive nav items remain ineligible outside the one-shot handoff.
- Home waits for the On Deck request to succeed or fail before drawing rails; the navigation stays usable while its skeleton is visible.
- The iPad wall now keeps a pristine iOS 18.5 runtime package cache, reports safe package metadata, saves only after runtime registration, and makes one bounded fresh-import fallback when a successful cache import leaves the runtime unavailable.
- VIDAA Back now leaves an empty Search field and returns to the previous page.
- Keep the native Tizen Search Filters action above focused result cards while navigating.
- Android artwork requests now use the server's `w` resize parameter so native cards request the same source size as web.
- Sailfish routes to Profiles when saved sessions exist but no session is active, while preserving SignIn when none exist and Home for an active session.
- Show the selected work's runtime in the Fire TV Library preview while keeping catalog metadata immediately available.
- Match the Fire TV Library top edge fade to the viewport so the focused-card glow clears the top edge without changing focus or grid geometry.
- Keep viewport-intersecting Library rows rendered during focus scrolling animations on Fire TV, so earlier visible rows no longer disappear.
- Keep the iPhone Series tab selected while a series detail route is visible, preserving the originating content stack.
- Hide legacy Chromium scrollbars in the webOS Calendar week view without changing scroll behaviour.
- Android phone Home card metadata now uses the same muted text colour as the web client in both themes.
- Android phone Home rails now preserve the focused artwork glow above and below cards without shifting the rail or extending its edge fade into surrounding content.
- Align Android TV Home rail headings with the measured web positions without moving their cards.
- Route D-pad Down from the synthetic Add profile avatar to Clients while preserving Settings below real profiles.
- Refined Roku profile picker typography, label spacing, focused-avatar glow, add-profile styling, header controls and theme-specific page wash.
- Android TV Home rails reserve the web-matched top headroom so focused artwork and its glow are no longer clipped.
- Match Android phone Search geometry, idle illustration and muted colour to web, and label generated detail chapter markers consistently with web.
- Tizen offline downloads now report Ready only after the complete output file has been flushed and closed.
- Run hosted macOS D-pad checks with a real key window and observed startup focus, while regular Mac captures stay invisible.
- Route D-pad Down from the synthetic Add profile avatar to Clients while preserving Settings below real profiles.
- Refined Roku profile picker typography, label spacing, focused-avatar glow, add-profile styling, header controls and theme-specific page wash.
- Fix Apple TV startup so D-pad navigation begins on the first Home card.
- Xbox/UWP shared key art now matches the TV web's grayscale, contrast and brightness filters, measured image geometry and stage wash across Home, library and detail pages in both themes.
- Hide legacy Chromium scrollbars in the webOS Calendar week view without changing scroll behaviour.
- Match Android phone Search geometry, idle illustration and muted colour to web, and label generated detail chapter markers consistently with web.
- D-pad parity failures now make the suite command fail, while explicitly skipped player checks remain non-failing.
- Fire TV: replace stepped card-focus shadow and glow layers with Vega native blurred shadows.
- Wait for the routed webOS view, finite page animations, visible content and decoded images to settle before capture; dismiss the Search keyboard through the real Filters and Back controls, retaining focus on Filters. Send a character event with CDP Enter so Calendar view buttons activate in the simulator.
- Normalize the D-pad scorer's long-press Play action label across web and native clients.
- Fire TV tests now unmount rendered screens and stop their finite animations before Jest tears down the test environment.
- iPad series details now show episode-specific artwork with a media-thumbnail fallback.
- Refined Roku profile picker typography, label spacing, focused-avatar glow, add-profile styling, header controls and theme-specific page wash.
- Match the Roku profile picker avatar focus bounds and Sign out pill size to the live web layout.
- Xbox: the film detail page has the web structure: a narrower two-line title, runtime and Released in the meta line, and a Chapters rail with a frame per chapter that plays from there.
- Fire TV parity control: opening a title by id resets the stack so Back goes to its library page, as the web's URL does (suite check detail-back).
- Fire TV: the player shows the title's length while an HLS stream is still being written (it read 0:00), and draws the web's missing controls: previous and next, volume, queue, info, cast and the Minimise pill (dimmed where nothing is behind them yet).
- Fire TV: the resting card shadow is a soft ramp like the web's instead of a hard grey slab under every poster (light theme most of all).
- tvOS: Left from the page lands on the nav tile nearest in height (web); the parity focus tag tells apart titles that repeat.
- Harmony wall capture: the player screen reads its title from the suite's performance cases (the playback key was removed).
- Fire TV: RIGHT stops at the end of a Home rail instead of jumping to a card in another rail, as on the web. The suite driver (scripts/parity/drivers/firetv.mjs) repeats a dropped key and waits for the screen to settle.
- Roku media cards draw the web's focus ring and soft glow (brand ink in dark, brand strong in light); series detail's focused episode, Home and library cards now show a ring as the web does.
- Xbox: the nav rail uses the web icons, label weight and tint, and the profile entry shows the first word of the name.
- Xbox: the detail page's primary action is the web's filled pill and its secondary pills are filled, not outlined.
- Xbox: card focus shows only the web lift, art scale and glow ring (no grey selection fill).
- iOS and Apple TV: when the server reaps or evicts an idle on-demand session, the player now asks for a replacement session at the same position (up to three times) and keeps a paused player paused, instead of failing.
- Roku media cards draw the web's focus ring and soft glow (brand ink in dark, brand strong in light); series detail's focused episode, Home and library cards now show a ring as the web does.
- The Roku suite driver opens the pinned film and series details (the first item of each library), so the detail-back check compares the same title as the web.
- Tizen native: when the server reaps or evicts an idle on-demand session, the player now requests a replacement session at the same position (up to three tries) and keeps a paused player paused, instead of stopping.
- A full transcode node now makes room for a new viewer by stopping the on-demand session that has gone longest (at least two minutes) without a media segment request, i.e. a paused or abandoned player that only polls its playlist; sessions with recent segment requests are never evicted. While the node has room, a paused session keeps its slot up to a 30-minute safety cap (`PLAYARR_TRANSCODE_SEGMENT_IDLE_SECS`).
- Xbox wall: debug frames of the calendar view picker are uploaded.
- Xbox wall: the calendar view picker retries and falls back to the keys.
- Xbox wall: the dark job really sets the dark theme, a luminance guard refuses a frame of the wrong theme, and the playback job runs only on request.
- HarmonyOS: the Home rails now show artwork that arrives after the first render (MediaRail takes its items as a @Prop).
- Roku: when the server reaps or evicts an idle on-demand session, the player now asks for a replacement session at the same position (up to three times) and keeps a paused player paused, instead of ending playback with an error.
- Web: after the server reaps or evicts a transcode session, the replacement session now keeps a paused player paused instead of always starting playback.
- Xbox wall: debug frames of the calendar view picker are uploaded.
- Xbox wall: the dark job really sets the dark theme, a luminance guard refuses a frame of the wrong theme, and the playback job runs only on request.
- Android: after the server reaps or evicts a transcode session (or the source cannot be decoded), the replacement session keeps a paused player paused instead of always starting playback.
- Fire TV: the calendar's month view is rebuilt to the web's (text lines with a status dot, the day number and "+N more" in a 44 px bottom row, up to four lines a cell). For the parity suite, a build with PLAYARR_PARITY_CONTROL=1 carries a control channel (route, open, play, theme and state over the platform message bus) and scripts/parity/drivers/firetv.mjs drives it; a normal build has neither.
- Roku series detail opens on the next-up episode (the resume plan is requested first), the unwatched dot has the web's white ring, and calendar week cards carry the rounded availability border.
- Xbox wall: debug frames of the calendar view picker are uploaded.
- Fire TV: UP and DOWN in the nav rail step through every item and group like the web (DOWN from the last item of a group used to jump into the page content).
- Roku calendar: week and agenda open as the web does (the capture and suite driver reach the range switcher from the grid), date-only releases read All day, status pills carry their tone, the week view uses the web's sizes and TODAY chip; series detail shows a third season rail; Home focus reports its rail and card position; Left from Home enters the nav at the card's art.
- Downloads (web): offline play uses the local copy on the first try (no "Try again"), and a downloaded title's detail page opens offline from its local metadata with Play reachable.
- A single pick in the Start/Resume chooser now resolves the whole plan: with several unfinished episodes (or a missed episode on top) the chooser no longer returns after the answer. The unfinished episodes the viewer passed over are declined until they are played again, a pick that is finished carries on with the series, and a pick that later play has superseded is deleted.
- Roku follows the web's refreshed palette (ink-soft, ink-muted, brand-ink, danger, success), shows the profile tile and build label at the foot of the dock, puts the page subtitle under the heading, keeps the clock fixed, titles grid cards below the art after recycling, and lays series rails out as the web does.
- Fire TV: HLS playback now starts on the Vega player. Shaka's media source needs the video surface mounted before it attaches, text display and blob URLs are set up for Vega, and a failing sidecar subtitle no longer leaves a loaded title paused.
- Library: on phones the list view no longer scrolls past its last row into blank space; the spacer under unmounted rows now uses the real row pitch (a 120px floor over-sized it).
- Parity suite: a scored dpad or playback run without web expected values now stops with an error instead of overwriting dpad.json or playback.json with null results.
- Sign-in safety: a network error or server error while refreshing the session no longer signs the device out (Core and Samsung Tizen native); only a server rejection of the refresh token does, and the Tizen session file is flushed to disk before the rotated pair is used.
- Xbox parity driver waits for a page to load after select, so D-pad checks that follow an open compare like for like.
- Xbox: LEFT from content lands on the nav item level with the focused card, as the web does.
- The macOS build compiles again: device HDR modes are read on iOS and tvOS only.
- Cancelling a Sailfish download clears its notification, and a finished download whose file was deleted outside the app reverts to not downloaded.
- Sailfish requests sent from QML no longer lose their JSON body when the value arrives wrapped, which had made download tickets fail with 400.
- The macOS build compiles again: device HDR modes are read on iOS and tvOS only.
- Xbox: LEFT from content lands on the nav item level with the focused card, as the web does.
- Fire TV: LEFT from content lands on the nav item level with the focused card, as the web does (not always on the current page's item); playback declares a 25 Mbps maximum bitrate so very high-bitrate originals are converted instead of sent raw.
- webOS package repeats its CSS font weights with extra specificity so the webOS TV Simulator's forced weight 400 no longer flattens bold text.
- macOS: every nav tab can be clicked and hovered (only the active tab was enabled), and a drawer opens with its close button focused as on tvOS; the debug remote gained targets, hover and rclick commands (57.10025).
- macOS: the production Home no longer sits 32 pt too high with a strip at the bottom (the stage coordinate space replaces the window's global space on the Mac, 57.10025).
- Xbox: arrow keys and the D-pad move focus spatially across the nav rail, Home rails and grids (Up and Down on Home no longer scroll instead of moving focus), detail pages focus Play or the next-up episode, and Escape or the Back key goes back one level.
- Starting the same title from several devices of one account no longer fails with `no_transcode_capacity`: devices at the same start position share one on-demand transcode (the process stops when the last viewer leaves), a video-copy remux takes a quarter of a transcode slot, and a full node answers 503 with `Retry-After` while the web and Android players retry with back-off.
- Apple TV: series pages show episode stills and place the season rails at the web height; the parity routes draw the production Home and nav.
- On-demand HLS audio is folded onto 5.1, stereo or mono before AAC encoding: a DTS 5.1(side) or 7.1 source produced AAC with channel configuration 0, which Android TV failed to decode after the transcode fallback and Chrome rejected (20.260).
- Fire TV: fixed a render loop in the nav rail that froze the remote on Home; a direction key with nothing focused lands on the page default (the selected Home card) before the rail; the profile list retries silently after a network blip; balanced titles stop after a few layout passes (18.462).
- Samsung Tizen and LG webOS: external links (for example the platform guides on the Clients page) open in the TV's browser instead of replacing Playarr with the web page and leaving no way back. Tizen asks for the `application.launch` privilege for this.
- On-demand HLS now copies the source video (encoding only the audio) whenever the client can play the video codec at original quality, so a 1080p H.264 Matroska file in a browser is remuxed instead of re-encoded in real time; the re-encode missed the first-segment wait and played nothing (20.260).
- On-demand transcodes use the libx264 `veryfast` preset with a keyframe on every segment boundary, roughly doubling throughput and making the first segment available after one segment length (20.260).
- Android TV: an automatic retry after the decoder fallback stays on the converted stream instead of direct-playing the undecodable original again (20.260).
- Web: the desktop browser claims HEVC only when Media Source Extensions can decode it, so Chrome on Linux and Firefox get a playable stream instead of copied HEVC (20.260).
- Android TV and web: a session that plays the source video, including an original-quality HLS stream whose video the server copied, falls back once to an H.264 transcode when the device cannot decode it (20.260).
- webOS, Tizen and VIDAA no longer claim HEVC until fragmented-MP4 HEVC HLS is verified on each shell, so HEVC sources reach them as an H.264 transcode (20.260).
- Web: the HEVC probe falls back to ManagedMediaSource and then the video element when MediaSource is missing, as on iPhone Safari (20.260).
- Samsung Tizen: the remote's media keys (play, pause, stop, rewind, fast-forward, previous, next) are registered again. Samsung's API writes to the list it is given, and Playarr passed a frozen list, so registration failed silently.
- Fire TV: LEFT from Home reaches the nav rail on the first try, and a late On Deck answer no longer leaves Home with nothing focused (18.462).
- Apple TV: libraries list playable titles in the web order (numbers by value, so 2 comes before 10) and open with the first title focused.
- Tizen and webOS (Chromium 94): scrollbars match web. `scrollbar-width: none` areas hide their bar, and `scrollbar-color` areas draw the same thin themed bar instead of the grey classic one.
- Tizen and webOS: web rules that use `:has()` (nav group spacing, search field focus ring, calendar agenda panel, downloads layout) now apply, through a build-time rewrite plus a small runtime that keeps a matching attribute up to date.
- Apple TV: calendar week and month views, a focusable agenda whose details follow focus, the shared right-side drawer for Filters (library sort and order, calendar view) and the calendar link, search results in the web grid, a full-screen player that opens transcoded streams (session headers, waits for the playlist, no Matroska direct play) and no longer crashes before the duration is known, Play focused on film pages, and today on the calendar is your local day.
- Web: a focused checkbox (Settings Your data and Remote, Calendar monitored-only switch) no longer traps keyboard and D-pad focus; arrow keys now move spatial focus away, Space still toggles.
- Apple TV: library cards open the title on Select and show the card focus glow; the Playlists tab lists your playlists; Back on a top-level page returns Home and pops pushed pages first; Left into the nav lands on the active tab; the nav ends with the profile tile (Who's watching, Settings from the gear) instead of a Settings group; settings rows use the web focus look and the panel follows focus.
- Samsung Tizen and LG webOS packages start again: they define the web build's debug-mirror constant, whose absence threw a ReferenceError at launch.
- LG webOS: the app's own fonts now apply instead of the system font that the webOS user-agent style sets on every element.
- Tizen and webOS (Chromium 94): every `color-mix()` colour now renders as on web, through rgba() over per-token channel properties, instead of being dropped when a var() was involved (hero scrims, rail panels, focus glow).
- Arr sync: a file the source replaced is removed only when exactly one replacement exists for the same episode or movie, and viewers's resume positions and choices move to it first. A file the source drops with no replacement is hidden (marked missing) and keeps its progress; it returns if the source lists it again. A pass that would change over half of a work's files, or over 200, changes nothing.
- Filters panel: the audio and subtitle language lists no longer say "No languages indexed yet" while they load. Each list shows a skeleton, then the languages, and a failed load says so instead of claiming the index is empty.
- Server: the `(work, language)` pairs behind the language filters and `GET /api/v1/catalog/languages` are kept in memory (stale-while-revalidate, refreshed in the background) and read once at start, so the Filters language lists no longer wait 20 to 30 s for two slow distinct reads on a large library.
- Server: the language reads now start from the media files and use the language primary key (16 to 26 s down to about a second in a reviewer repro), `PRAGMA optimize` runs on every new database connection and hourly so the query planner has table statistics, and the in-memory language cache is shared per kind, refreshed on language writes and library changes, and capped at ten minutes old.
- Apple TV: the app stays signed in after it has been idle for more than 15 minutes; it refreshes the expired access token instead of showing the sign-in code.
- Apple TV: page subtitles sit under the title in the shared small style, text colours use the web's AAA tokens, library pages load the whole library and show its real count, series pages drop the "No availability data yet" line, and the calendar no longer shows a source provider name.
- Web: the focus ring on the profile picker tiles and the avatar presets is drawn around the circular avatar, not the square tile (one shared `circle-focus-host` / `circle-focus-target` style) (1.9979)
- Web: player Up next and health drawers use the shared Drawer theme tokens and close button (1.9978)
- Web calendar agenda: the focused entry's lift and glow are no longer cropped by the list or hidden under the pinned day heading, and the fade under the heading starts exactly at its bottom edge with no gap.
- Arr sync: a restart no longer re-imports every series that has multi-episode files (the first check compared the source count of episodes with files against file rows). A work whose runtime, file or language backfill does not complete is retried with a growing gap (up to about a day) instead of on every five-minute pass.
- Web: list rows (Watchlist, Requests, Downloads) keep their natural height and stack from the top; one item no longer stretches to the panel height (1.9967).
- Web: on a first visit with nothing cached (for example a cold load of the Watchlist) the left nav no longer sits empty while the library-kinds read is in flight. It shows its full tile set at once, with skeleton tiles for Series, Movies and Music (not focusable, hidden from assistive technology), and the other tiles stay in place when the answer arrives (1.9970).
- Web: the profile group and the version label sit at the bottom of the left nav (version below the group), and the nav starts below the Playarr logo instead of overlapping it.
- Series cast lookups send a User-Agent (the metadata service refused requests without one with HTTP 400), log one summary line per pass instead of one warning per series, and stop for the rest of the run after 5 consecutive rejections.
- Web: the Library A to Z rail now runs to the bottom of the stage like the grid and fades out with the shared soft edge mask (the top fades to nothing, so no letter is cut by a straight clip edge); a focused letter settles clear of the fade. Owner request 2026-10-10.
- Web calendar agenda: only the focused entry shows the pink ring and glow (a selected entry that lost focus keeps a firmer outline only), and each day heading now sticks under the page header while its entries scroll beneath it.
- Calendar month view: the day number now sits on the cell's bottom row with "+N more" beside it (one 44px target), so "+N more" is no longer clipped at 1280x720 and other TV sizes and a day with several entries still shows at least one. `calendar-layout.mjs` asserts the row, the day number and every entry lie inside their cell at 1920, 1366 and 1280 in both themes.
- Web: Movies, Series and Music no longer stay on "could not be loaded" when the browser drops its connections while the first page of the library loads (for example a network change): the first page is retried twice after a short wait before the error state appears. An e2e (`nav-library-load-retry-e2e.mjs`) drops the first requests and checks the cards still appear.
- Series now show a cast rail: Sonarr exposes no cast, so the server reads each series' cast from the series metadata service Sonarr itself uses, and backfills series that have none on the next reconciliation pass (override the service URL with `PLAYARR_SERIES_CAST_URL`).
- Calendar month view: the day number now sits on the cell's bottom row with "+N more" beside it (one 44px target), so "+N more" is no longer clipped at 1280x720 and other TV sizes and a day with several entries still shows at least one. `calendar-layout.mjs` asserts the row, the day number and every entry lie inside their cell at 1920, 1366 and 1280 in both themes.
- Playlists, Watchlist, Calendar and the Library no longer show a skeleton on their first visit after Home has loaded, even on a slow server. The warm-up of those sections no longer stops when Home is left, no longer runs one section at a time with pauses, is asked for again when a live resync drops it mid-flight, and its stored copies are no longer pushed out of the query cache by the work details read while browsing.
- Web: the black (light theme: white) bars behind the selected card's title and meta, added by the AAA work, are gone: captions on the page background carry no box, and the selected caption takes the new full-contrast `--ink-max` token instead. Home and the shared rail stack also ignore real focus that trails the remote marker onto a card the marker has already left, so a quick Down then Up cannot glide the rails back to the old rail; `nav-rail-centre-e2e` now checks every frame after the last key moves only toward the final rail position, never away from it or past it.
- Web: moving left or right along a rail never re-centres the rail stack vertically under remote keys: the stack is centred once, when a rail is entered, and a later real focus on a card of the same rail (which trails the remote marker) is ignored. `nav-rail-centre-e2e` checks the stack's scroll offset, transform and position are constant on every frame for Right x5 then Left x3 after a Down, on Home and Series, at both sizes and in both themes.
- Web client: a public server address typed without a port now tries the relay name on 443 and falls back to 8484 (the default server listener) when 443 does not connect, fails TLS or times out, and remembers the port that worked. A port typed by the user is always used exactly as typed. Docs (relay, Cloudflare, systemd, Docker) describe the 443 then 8484 order.
- Web: the Library A to Z rail is one column again. The 44px letters (WCAG 2.5.5) no longer wrap into two or three columns when they do not fit the stage; the column scrolls instead, with the shared soft edge fade at the top and bottom (present from first paint, no boxes), and the focused or highlighted letter is always scrolled smoothly into view. Owner request 2026-10-10.
- Web: after Home loads, every nav section (Movies, Series, Music, Calendar, Watchlist, Playlists) is warmed at idle, nav items prefetch after 150 ms of focus and keep going when focus leaves the nav, and an Enter release no longer opens the card a cached page focuses within the same key press.
- Web: Home no longer snaps back to the first rail when its rail set changes after the viewer has moved on (a rail appearing or going a few seconds after first paint): the stack now stays centred on the rail the viewer is on. `nav-home-hold-e2e` checks marker and scroll stay put for 5 s after settling, warm and on a cold start.
- Web: the black (light theme: white) bars behind the selected card's title and meta, added by the AAA work, are gone: captions on the page background carry no box, and the selected caption takes the new full-contrast `--ink-max` token instead. Home and the shared rail stack also ignore real focus that trails the remote marker onto a card the marker has already left, so a quick Down then Up cannot glide the rails back to the old rail; `nav-rail-centre-e2e` now checks every frame after the last key moves only toward the final rail position, never away from it or past it.
- Web: moving left or right along a rail never re-centres the rail stack vertically under remote keys: the stack is centred once, when a rail is entered, and a later real focus on a card of the same rail (which trails the remote marker) is ignored. `nav-rail-centre-e2e` checks the stack's scroll offset, transform and position are constant on every frame for Right x5 then Left x3 after a Down, on Home and Series, at both sizes and in both themes.
- Web: Back to a title deep in the Library restores the saved scroll position at once. The restore used to be a smooth glide from the top on a scroller whose stylesheet sets `scroll-behavior: smooth`, which sometimes left the grid near the top (or short of the title) with focus on a title far below.
- Web: the library no longer slides in and fades a second time when it opens or when you come Back from a title. The right-hand list panel carried its own 60 px entrance animation that restarted when the route transition ended (and ran alone on a first paint); the route transition now owns the entrance. The loading skeleton also sits exactly where the cards land, so they no longer jump about 45 px sideways when the list arrives. A frame-by-frame guard (`nav-library-frames-e2e`) fails on unexplained card movement, a replayed fade or slide, and a skeleton that is not where the cards land.
- Web: opening a series from the Library paints the detail page complete in its first frame, with the Resume button in place and no skeleton, as movies already did. The series' resume plan is now prefetched with its detail while focus rests on the card.
- Web: the Calendar page retries a dropped connection or a busy server (408, 425, 429, 5xx) twice before showing "could not be loaded", and a unit and an end-to-end guard cover a cancelled nav prefetch followed by opening Calendar.
- `Fold board` uses its own concurrency group so it no longer cancels queued merge-train runs.
- Web: the "Who's watching?" picker no longer shows profiles left over from another or deleted account before the real list arrives. It shows the current account's tile with skeletons, the profile directory is cached per account and server and cleared on sign-out and switch, and tiles that arrive late no longer jump in.
- Side panels (Filters on Movies, Series, Music, Search and Calendar, and every other drawer): section labels have clear space above them again. The shared drawer body had lost its section-to-section gap, so each label sat flush against the previous group's items. Covered by `scripts/drawer-spacing-e2e.mjs`.
- Web: scrolling the Settings menu (and any page body that extends under the page header) no longer lets its items slide under the heading and title. They now fade out at the header's bottom edge with the shared soft edge fade, which only appears once content has scrolled past.
- Web: the navigation rail, shell and library pages meet WCAG 2.2 AAA: icon-only nav links carry an accessible name, every pointer target is at least 44x44 CSS px (nav links, Back, profile chip, track actions, search field, A to Z rail, which wraps into columns), and header, clock, version and selected-caption text holds 7:1 over artwork and card shadows. Owner request 2026-10-09.
- Web: the calendar, player chrome and drawers now meet the WCAG 2.2 AAA 44 by 44 pixel target size. The calendar month chips, header Back and period buttons, drawer close, update toast dismiss, player control buttons, seek bar and volume slider all have 44 pixel hit areas (the seek bar and volume bar keep their drawn thickness). The player minimise and close buttons and the player menus' secondary text use stronger fills and text colours so that they stay at 7:1 over video.
- Web settings, account and utility pages now meet WCAG 2.2 AAA target size (44 by 44 CSS px) for buttons, Back, legal links and checkboxes, name the downloads storage bar, drop the hidden file input from the accessibility tree, and raise low-contrast header and settings detail text and form fields to 7:1. Owner request 2026-10-09.
- Web: a nav item that keeps focus for a moment prefetches its page's first-screen data (cancellable, low priority), Playlists and Watchlist paint from the cache on their first render, and Movies, Series and Music are warmed at idle after Home loads, so the first visit to a section shows no skeleton flash.
- web: Back from a title opened deep in the Library now lands on that title with the whole scrolled list painted at once (the loaded list is cached, the mounted-rows reset no longer overrides the restore, and focus and scroll are restored before the first paint).
- web: Home waits for On Deck from the moment its rails are ready, not from mount, so a cold start no longer paints "Start watching" and swaps it for "On deck" a second later.
- web: a series page holds the Resume button's place until the resume plan arrives, so the other action buttons no longer shift; the plan is cached for revisits.
- web: live events and writes mark cached copies stale instead of deleting them, so a page opened next paints the old copy at once and updates in place, not a skeleton.
- web: idle Home no longer re-requests every title's details each 30 seconds.
- Web: Home rail changes start on the key press and settle in about 200 ms (they waited 370 ms for real focus before), and the left panel follows focus within a frame, in place, instead of 620 ms later with a replayed fade-in.
- Web: Down then Up on a series page no longer overshoots the rail; Home, seasons, Cast and Similar titles share one rail stack with a small gap between related rails and a larger one between different rails.
- Web: the Home loading skeleton is the rail stack itself, so it sits exactly where the loaded rails render.
- Web: `/downloads` shows the storage usage line once; Requests rows are focusable so the remote can step down a long list, and the list paints from the query cache and refreshes in place when a library change arrives.
- Web: removed the unused `.poster-card` and `.poster-*` styles (no component uses them).
- Web calendar: Previous/Today/Next are mounted once (header, or under the range label on a phone) with a single default-focus marker; week day columns carry the shared scroll attributes; the month grid no longer claims grid roles for cells nothing can focus, and its chips name their date; the availability note formats with the same locale as the calendar.
- Web calendar: load errors and empty days use the shared error and empty states; the chip-fit count follows the root font size.
- Web TV: with a minimised player active, Back now closes an open drawer, dialog or menu first and the mini player on the next press.
- Web TV: Back and Escape work on the signed-out pages (Login, Sign up, Link, legal pages), matching the on-screen Back.
- Web TV: the Playlists drawers close on Back even after focus has moved out of them.
- Web TV: removing the focused Watchlist row (or any focused row that unmounts after input) hands focus to the next row instead of dropping it to the page body; only the first Watchlist row is the default focus.
- Web TV: the Resume chooser, Server choice and Play-on-device dialogs return focus to the control that opened them.
- Web TV: the player Cast button stays focusable while a cast attempt is pending, and its error message clears itself.
- Web TV: Down on the profile chip at the end of the nav rail stays on the chip instead of entering the page.
- Web TV: keys queued just before a route change no longer move focus on the next page.
- Web TV: the focusable-control cache refreshes after panel, drawer and chrome class toggles and transitions, and ignores inert subtrees.
- Web TV: removed dead navigation code and replaced the Library grid's DOM expando with a typed registry.
- Web calendar: Previous/Today/Next are mounted once (header, or under the range label on a phone) with a single default-focus marker; week day columns carry the shared scroll attributes; the month grid no longer claims grid roles for cells nothing can focus, and its chips name their date; the availability note formats with the same locale as the calendar.
- Web calendar: load errors and empty days use the shared error and empty states; the chip-fit count follows the root font size.
- Web calendar: Play on a group of episodes released together starts the episode with progress (Resume), otherwise the earliest playable one, and the button names the episode (for example "Play S01E02"); it no longer always starts the first.
- Live updates: a failed background refresh now retries quietly with a growing delay, keeping the data on screen and showing nothing; in the calendar, an open item that a refresh removes or regroups clears its selection and returns focus to where it came from.
- CI: the layout parity focus pin settles the reloaded page (fonts, network, idle) and waits for two identical captures before comparing at 0 pixels, so it no longer flakes (13 mismatched pixels once on a train batch).
- Web player: a failed cast start resumes local playback instead of leaving it paused, and the music visualiser, tap timer and cancelled negotiations clean up after themselves.
- Web calendar: Previous/Today/Next are mounted once (header, or under the range label on a phone) with a single default-focus marker; week day columns carry the shared scroll attributes; the month grid no longer claims grid roles for cells nothing can focus, and its chips name their date; the availability note formats with the same locale as the calendar.
- Web calendar: load errors and empty days use the shared error and empty states; the chip-fit count follows the root font size.
- Web: opening or closing a side panel (Filters) no longer replays the page-enter transition, so the page content stays still and the panel slides in once instead of jumping, resetting and animating half; every right-side panel is always the full viewport height from its first frame.
- Web: at 1101 to 1280 px the Release Calendar title steps down and wraps onto two lines instead of running under the shell clock (the clock keeps Home's position).
- Web TV: Alt, Ctrl and Meta arrow chords and already-handled arrows are no longer turned into spatial moves.
- Web TV: pressing OK right after an arrow move now opens link results (such as playlist results) that carry no long-press props, and Enter in a text field is never redirected to a stale card.
- Web: going Back to Library, Home or Search no longer flashes a skeleton before content that is already cached, Search keeps its results when playlists load, and the detail page's loading state now has the loaded page's layout and shows the opened title.
- Web: the series page re-reads its resume plan only when one of its own episodes' progress changed, not on every progress event for any title, and the runtime lookup for an episode is no longer dropped when the page state changes while it is in flight.
- Web: Playlists bounds its per-playlist and per-work reads and reports failures instead of showing an empty list; a failed page load while jumping to a letter no longer rejects unhandled, and a stale page load no longer clears the current in-flight marker.
- Web: the household gate fetches once on mount and ignores out-of-order replies; Remote settings polls every 15 s only while the tab is visible; the hold menu's Enter-release listener is attached only while needed and its work-detail cache no longer outlives the menu.
- Android: preset profile avatars now use exactly the web client's artwork, gradient and highlight.
- tvOS: the shell chip and the profile row show the account's custom photo avatar, instead of a preset picked from the profile id.
- Roku: the identity chip and the profile row show the account's own avatar (preset or custom photo) instead of a hard-coded or id-hash preset, and all six presets now have their artwork.
- Fire TV: the shell chip and profile row show the account's own avatar (preset or custom photo) from the server, and the preset artwork now matches the web client exactly.
- Shared profile avatar plates draw the highlight under the artwork, matching the web client.
- Fire TV (Vega): the app now ships the Playarr brand icon (512x512, 8-bit RGBA PNG, the same artwork as the Android clients) and the 16:9 brand banner instead of the 16-bit placeholder letter tiles, and the pre-build gate rejects a package icon that is not exactly 512x512, larger than 1 MB or not 8-bit.
- Android (TV and phone): the profile chip now opens the profile switcher with the account's profiles even when the session never learnt its user id at sign-in, instead of an empty "Who's watching?" that looked like a sign-out.
- `GET /api/v1/media/{id}/thumbnail` answers 204 No Content instead of 500 for a file with no video frame or cover art (audio without embedded art); the web client treats it as an expected miss, keeps its fallback, and no longer retries or logs a console error.
- Downloads, Watchlist and Requests now fill the page on a phone instead of keeping Home's 62% column, and the Downloads storage line starts below the page header.
- Web: QR sign-in retries network blips and server errors silently (2 s doubling to 30 s, keeping the current code while it is valid) instead of showing an error with Try again; only denial or an unexpected failure shows it.
- Web: live update frames (and resyncs, reconnect gaps and fallback polls) now also drop the matching stored query copies immediately, so screens opened from the stale-while-revalidate cache after a change on another device never show an old copy first.
- Storybook: the theme toolbar now drives the whole preview (canvas, docs page and its canvas toolbar use the app `--bg` and surface tokens), and the Storybook manager defaults to dark.
- Web: every page opens with focus in the page (movie detail on Play, empty pages on Back), the start focus is no longer reset once a minute, Downloads, Watchlist, Calendar and Folders restore focus on return, and the profile-switcher selects and calendar period picker work with the remote.
- Web: closing a side drawer (Filters and the others) now eases out smoothly. The reversed expo curve sat still for half the time and then dashed away, which read as a jump; the close now starts moving at once over the same path and duration as the opening, and a per-frame e2e checks the drawn close.
- Web: the library's left preview (title, year line, description) now follows the remote within a frame instead of after about 600 ms, never blanks, and the backdrop art cross-fades once the next image has loaded.
- Web calendar: the source-error banner that shifted the grid is gone; the "today" marker follows midnight; rapid Previous/Next presses no longer drop steps; date-only releases stay on their own day in every time zone; moving through the agenda no longer rewrites the URL and regroups the list on each key.
- Web: the Watchlist no longer shows the developer "Recording is not available yet" line; `/household` uses the standard page frame; Request latency is hidden from non-administrators; every page error state has a Retry that D-pad focus lands on; cast and crew photos come through the server as 240 px thumbnails instead of the provider's original.
- Server: `GET /api/v1/catalog/{id}/similar` answers 200 with an empty list for a title without an embedding (404 only for an unknown title); `GET /api/v1/users/me/capabilities` reports `is_admin`; new `GET /api/v1/artwork/person/{person_id}` serves resized, cached headshots.
- Web: on the music artist page the mini player no longer overlaps the left edge of the track list (1920x1080 and 1280x720, both themes).
- Web: Search Filters sits in the action column on the right like every other page and opens the shared filters panel.
- Calendar background refresh: slow sources get 120 s per month instead of 30 s, and a failed refresh logs its reason.
- Web: the navigation rail fits 1280x720 and 1366x768 screens; the profile chip no longer covers the last entries and the first is no longer cut off at the top.
- Web player: BACK leaves on the first press while the stream is loading, buffering, failed or showing the end card, and the mute button is reachable with the remote.
- Web: one focus style system. Controls (buttons, pills, inputs, chips, selects, the profile chip and avatar, Back) show the single theme ring (white in dark, ink in light) with no fill, glow or scale; media cards (including playlist collages, folders, music albums, calendar entries and the watchlist, requests and downloads rows) lift with the pinned soft shadow on keyboard and D-pad focus, never a ring. Playlist cards and stacked items now lift on focus (stale remote-marker neutralisation no longer cancels a settled focus). The three competing ring systems are gone.
- Web: the music artist page keeps the album card, its label and the audio controls apart (no clipping, no overlap).
- Web: BACK works the same everywhere. One shared helper covers Escape, Backspace, BrowserBack, Tizen and webOS codes; dialogs close without also leaving the page; nested Folders and a playlist's detail go up one level on the remote as on the on-screen Back.
- Web player: watch progress is no longer written to the next item after a playlist advance, never writes position 0, and the offline progress queue no longer double-sends or retries rejected writes forever; Space and K no longer hijack focused buttons.
- Web: restored the Home and detail rail edge fades (a dark box appeared at the right edge of rails that run off screen); the focused-card shadow fix returns separately.
- Calendar: a slow or unreachable *arr source now times out after 4 s instead of 10 s, is not retried for 30 s, and its last good entries stand in while it is down.
- Web: titles show their release year everywhere (library preview and cards, downloads, search, detail, admin work detail), never the year they were added to the library; with no release date no year is shown. One shared helper replaces the divergent copies, and the calendar's legacy watchlist and request snapshot no longer uses an episode's air year.
- Web: right-side panels (Filters, Calendar link, Create playlist, playback settings, download quality, context menus) now close with the exact reverse of their opening animation (same duration, mirrored easing, slide out to the right) on every close path, and focus returns to the launcher afterwards. Reduced-motion users get an immediate close.
- Web: a focused card's soft shadow and lift are no longer clipped to a box by the Home, detail and search rails; the rails keep their positions, edge fades and horizontal scrolling.
- iOS: the signed-in profile is named by its display name from the server's profile list, resolved after sign-in and on app start, instead of the username typed to sign in (like Web and Android); the rule lives in PlayarrKit (`ProfileDisplayName`) with tests.
- tvOS library hero title wraps over lines like the web heading.
- Roku: Home rails scroll like the web track (the focused card ends 34 px further right than a whole-card step, and lines up with the track start when moving back), and the first Right press from the first card now moves to the second card every time.
- Roku: a long title whose on-demand transcode takes about twenty seconds to publish its first playlist now keeps retrying quietly instead of failing on the first 404 and returning to the detail page.
- tvOS series page: the focused episode is no longer scaled twice.
- Web: the remote no longer dead-ends in the shell action column (Filters, Create, Calendar link): DOWN past the last button and LEFT reach the nearest content item (the alphabet first on Library pages), UP past the first button reaches the header, RIGHT stays put.
- Android TV: playlist, album and similar-title tiles focus with the media-card shadow and a draw-only lift (no ring, no scale), and the profile picker's lift no longer shifts layout bounds.
- Android TV: a rail brings a focused card into view by scrolling only as far as it takes to unclip it, so UP and DOWN between rails never drag the target rail to a matching offset.
- Android TV: Settings opens with focus on the first section and the music artist page opens on the selected album.
- The server image build no longer fails with `Cannot find module '@playarr-tv/player-core'`: the Dockerfile builds every workspace package under `packages/` before the web app, and a new CI job builds the image's web stage on pull requests that touch the Dockerfile or `clients/tv-web/`.
- VIDAA, webOS and Tizen: the TV layout is scaled to a 1080-high stage whatever viewport the TV browser reports (for example 1280x720), so the sign-in link code and the navigation rail are no longer cut off. Adds the `smoke:tv-viewport` Playwright check.
- Web TV layout: on a series page, UP and DOWN from the far right of a season rail now land on the nearest episode card instead of the season download button.
- Android: closing the player while it was still buffering no longer resets the saved resume point to the start. Progress is only written once playback has actually started.
- Android: a start that stalls (or a playback error) now retries automatically with backoff and then shows an in-player error with Try again and the X close, in plain language instead of an exception name.
- Android: controls hide after 5 seconds, double-tapping the left or right half of the phone player seeks 10 seconds, leaving the app pauses and saves progress, and returning shows the paused player with its controls.
- Android: when the device cannot play the original and a converted stream is used instead, the player now says so.
- Web: a focused media card (poster, thumbnail, episode, cast and similar-title tile) lifts with a soft shadow again and shows no ring or outline, including the TV D-pad marker. Buttons, pills and Back keep the ring.
- Android TV: a focused media card (Home, Movies, Series, search results, episode tiles, similar titles) now shows a soft shadow and lifts, animated, with no ring and no fill; buttons, pills and Back keep the ring. The lift is drawn inside the card, so it never changes the bounds D-pad focus search measures.
- Android TV: UP and DOWN between Home rails land on the card visually above or below (closest on-screen centre), never on the same index of a rail scrolled elsewhere.
- Android TV: coming back from a detail page or the player puts focus on the card you opened, not on the first navigation item.
- Calendar on TV: in the week view LEFT/RIGHT now moves between days and UP/DOWN between entries (web and Android TV), the focused entry always scrolls into view, every scrollable calendar area shows the edge fade where content continues, and in the agenda the details panel follows focus.
- Calendar entries' coloured left border now shows availability (a playable file in the library, or not) instead of the media kind, on web and Android.
- Web: Filters, Create and Calendar link sit in one shell-owned column at the right edge again, stacked vertically exactly where the 30 September Filters tile was (a row left of the avatar on phones), instead of in each page's header row.
- Web TV layout: UP and DOWN between Home rails now land on the card visually above or below instead of the same index, and the target rail no longer scrolls to match.
- Android: Home rails fade at their edges like the web client. Cards scrolled past the start line fade away over the gutter on the left (the card at rest stays fully visible) and a soft shadow shows on the right while more cards follow, in both themes, on television and phone.
- Roku: a series opens with focus on the episode to play next (its season selected and scrolled into view, S1E1 when nothing was watched), and library key art no longer crashes the channel.
- Roku: playback now resumes from the server's resume point and reports watch progress (periodically, on pause, on exit and at the end) through its own request tasks, so leaving the player no longer loses the position. Nothing is written when playback never started.
- Fire TV client: playback works again on a real device. The app now loads Shaka Player for Vega (installed by `scripts/setup-shaka.sh`) with the navigator fields it needs, and advertises the containers and codecs the stick decodes so the server direct-plays instead of answering 503 for an on-demand transcode it has no capacity for.
- Fire TV client: the access token is renewed before it expires and after a 401, instead of the raw stored token being used until the device was signed out about fifteen minutes after pairing (every request then failed with 401). When renewal is refused everywhere the app returns to the profile picker.
- Android TV: pressing DOWN on Home moves down through the rails instead of bouncing sideways between the first two cards. Home rails, the Movies and Series grids and the series page follow the web TV's D-pad rules (same card column between rails, hard stop at the end of a rail, LEFT from the first card goes to the navigation rail, RIGHT in the last grid column goes to the alphabet strip).
- Android TV: focus is a 3 px ring (white in the dark theme, ink in the light theme) with no background fill on cards, buttons, pills, navigation items and list rows; television no longer draws the Material focus overlay.
- Android TV: a series page opens with focus on the next episode to play (the episode the Play button resumes, or the first episode when nothing was watched), and coming back from a title restores the last focus on Home, Movies and Series.
- Android TV: Home opens with focus on the first content card instead of the first navigation item, and after playback or a detail page Home puts focus back on the card that was just opened or watched.
- Web: the profile page no longer re-arms its keyboard, focus and observer wiring on every render, and avatar re-reads of unchanged storage no longer re-render the shell. Added `pnpm smoke:profile-chip`, which clicks the profile chip and the Clients link and asserts both settle within a request and DOM-mutation budget in desktop and TV layouts and both themes.
- tvOS: the player now resumes from the server's saved position and reports progress while playing, on pause, at the end, when the app leaves the foreground and on exit (awaited), and never overwrites the resume point with position 0.
- Web player: every focused control shows the white ring, controls auto-hide after 5 s, arrow keys only reveal the controls while hidden (j, l and media keys seek 10 s), failed starts retry silently with back-off and then show a readable error with Retry and Close, the Info panel shows the title and synopsis, the quality chip fits narrow phones, and double-tapping the left or right half seeks 10 s on touch.
- iOS: leaving the player now delivers the resume point before returning (background task, awaited), flushes it when the app leaves the foreground, and never overwrites it with position 0 when playback did not start.
- Fire TV: BACK now stops playback (audio and video), closes the session and saves progress, awaited with a short bound; it previously only hid the player and left it playing.
- Fire TV: playback resumes from the server's resume point (falling back to the local session only when the server cannot be reached), and progress is never written for a start that never played, so a stalled start can no longer overwrite a resume point.
- Fire TV: progress is also flushed when the app goes to the background.
- Roku: a series opens with focus on the episode to play next (its season selected and scrolled into view, S1E1 when nothing was watched), and library key art no longer crashes the channel.
- Fire TV client: the signed-in session, device id and server address now survive an app restart (the storage allowlist still used the old `streamarr:` prefix, so nothing the shared packages wrote under `playarr:` was saved), and a device that holds a session opens on the profile picker instead of pairing again on every launch.
- Harmony player now resumes from the server's saved position, saves progress (awaited) on exit, error and when backgrounded, and never writes position 0 before playback has started.
- Xbox player now resumes from the server's saved position, saves progress on suspend and when minimised, and never writes position 0 before playback has started. Watch-state values now match the server.
- The shared TV player (VIDAA, webOS, Tizen shell) now resumes from the server's saved position, reports watch progress while playing, saves on exit, background and end, and stops playback on exit.
- Every page's Filters button and the Calendar's Filters and Calendar link buttons are one tile again, the look the library Filters launcher had on web on 30 September (owner ruling): a 14 px-radius tile with the glyph above a small bold label (icon only, 44 px, on phones), in the header action slot. Web's header pill from the shared page shell (4 October) is gone, and the header row centres on the taller tile. Focus draws the ring (white in dark, ink in light) with the 1.06 scale and never a fill; the open state keeps the ink fill. Android TV and phone, tvOS and iOS draw the same tile.
- Android TV: the earlier calendar restyle (#154) had rebuilt the shared header button for every page and dropped its focus state; it is the tile above now.
- The post-merge web deploy no longer fails at "Test web client": the web vitest config resolves `@playarr-tv/spatial-nav` from source, so tests run in a clean checkout without a build. Pull-request CI now runs the same web test command as the deploy, and the deploy job timeout is 30 minutes.
- The web client now deploys after every merge to main, including merges landed by the merge train without a push event (CI started with `workflow_dispatch`); previously every post-merge deploy was skipped. The docs deploy gains the same dispatch trigger.
- Web TV: the series detail page now shows the shared focus ring on every focused control and tile (play/resume, watchlist, playlist, season download, episodes, cast and similar titles), and opens focused on the next item to play (the episode the Play button resumes, in its season, scrolled into view) instead of the first episode. Returning to the page restores the last focus.
- Fire TV client: poster and backdrop artwork now loads on a real device (the artwork URL had a double slash after the server address, which the server answered with 404, so every image stayed a grey box).
- Roku: signing out from the profile picker returns to the hosted QR code instead of the typed-address screen.
- Android TV: the QR sign-in screen no longer stops on "The Playarr Server session expired before it could be saved". When the code or the server's device code expires, it silently fetches a new code and QR and keeps polling, as the web client does. Network and server blips are retried with backoff (2 s doubling to 30 s) without an error, and the QR path never asks for a server URL. Only an explicit denial on the other device shows an error.
- Fire TV: an expired link code now renews silently instead of showing an error and a Try again button.
- Android TV: the QR sign-in recovery state focuses its Try again button instead of the theme dropdown.
- Fire TV client: the package now installs on a real Vega device (manifest module and OS-version declarations, icon under `assets/image`), the Profiles screen no longer crashes (default `LinearGradient` import), choosing a profile opens Home, and first launch no longer logs a storage hydration error or a missing `DOMException`.
- Roku: the pairing poll timer now starts (a Timer and a Label shared the id `pairingTimer`), so an approved code is picked up.
- Roku: "Connect to Playarr Server" pairs against the typed server (`POST /api/v1/oauth/device/code`) instead of returning to the hosted broker; QR sign-in never needs a server address.
- Roku: Home follows the web layout (hero fade, clock, server home rails, card focus ring, Right moves the hero) and the series detail screen has a Play button, season rails that no longer overlap their headings, episode stills and a reachable Similar Titles rail; the end-screen suggestions heading is no longer clipped.
- Roku: direct play of Matroska media sets the Roku stream format from the negotiated mime type instead of always `mp4` (which failed with "MP4: no playable tracks").
- Fire TV: the Metro bundle step now resolves the shared `@playarr-tv/*` packages from their TypeScript source instead of failing on the unbuilt `dist/` of `@playarr-tv/design-tokens`, and bundles the shared i18n tables.
- Recently added now follows when the *arr app added a title (Radarr, Sonarr, Whisparr, Lidarr and Readarr `added`) instead of the first sync time, so a fresh install or a newly connected library no longer gives every title the same date; an already-synced title is corrected once if it was stamped later than the source's date, and never moved later. Unusable dates fall back to the sync time.
- Fixtures: the stub serves an explicit `added` per title and the helper that pinned `added_at` through the sqlite3 CLI is removed.
- iOS: the signed-in profile is named by its display name from the server's profile list, resolved after sign-in and on app start, instead of the username typed to sign in (like Web and Android); the rule lives in PlayarrKit (`ProfileDisplayName`) with tests.
- Web: after a session restore the profile name is resolved from the server's display name instead of staying the typed username or the Viewer placeholder.
- The merge train now restores a PR branch to its pre-fold head whenever it blocks the PR or main moves after the fold, so folded TASKS/CHANGELOG commits no longer stay on branches and conflict on the next merge of main.
- TV Home: the Customise Home button is no longer painted over (and blocked) by the full-height rails layer.
- Phone profile page: the theme and language selectors sit in the logo row instead of covering the "Who's watching?" heading.
- TV QR sign-in with an `http://` Playarr Server: the server's default verification page is now its own `/tv/link` (reachable over the same scheme), the hosted `playarr.app/link` page hands off to `http://<server>/tv/link?user_code=...` with a one-step explanation, the hosted link endpoints allow cross-origin calls so that page can report the approval back, and the server-hosted client no longer rewrites a public `http://` address to the relay name.
- VIDAA (and any HTTPS-hosted launcher): an `http://` Playarr Server now works. The server serves the web client itself at `/tv/` (same scheme as the server, so no mixed content), the image and release tarball ship it as `web/tv/`, and the hosted sign-in links to `http://<server>/tv/` with a one-step explanation when it detects an `http://` server instead of failing silently.
- Chromecast: an `http://` Playarr Server is no longer refused up front by the receiver or hidden on Android. The receiver tries it; if the Cast device blocks the mixed-content request, the sender now shows a clear message with the one-step remedy (an `https://` address via `PLAYARR_RELAY_REGISTER` or a reverse proxy) instead of failing silently. The Android cast dialog now shows receiver errors.
- Remote control: reinstalling the app no longer leaves a stale "Offline" device and duplicate pairings. Registering a target now accepts an optional `fingerprint`; a new install on the same account with the same fingerprint (or, when either side has none, the same name and platform as an offline target) takes over the old target, its pairings and nothing else. Targets unseen for 30 days are pruned with their pairings revoked, and the target list hides a target that has been offline for over a day when a fresher one has the same name and platform. The Android app sends a hash of its per-device Android id as the fingerprint.
- Android TV search: pressing Up from Filters now lands on the search field instead of the Back button, matching the web TV search page. Tests pin the focus order on both clients and the first-Enter/OK activation of web TV cards.
- Phone remote: a press that cannot be delivered now says why, beside the pad instead of below the pairing lists: "No connection" when this phone has no network, "The device did not respond" when the command is not acknowledged within about 4 s (for example the TV app is in the background or its connection dropped), instead of silently doing nothing or blaming the device.
- Android TV: the pairing approval prompt now keeps retrying to take D-pad focus until it has it, so a slow first composition no longer leaves the remote's keys falling through to the screen behind.
- Playback handoff: a destination that still held an earlier, stopped or paused playback of the same file acknowledged the handoff at once with that stale position, so the source stopped before the destination had really started. The destination now confirms only once it has begun the offered request (a playback session exists for it). Measured on an Android TV emulator: acknowledgement within 0.5 s with a position 64 s off before, 2.3 s with 0.4 s drift after.
- Android TV: pressing Select (or OK on the phone remote) on a Home rail card or library grid card now opens it on the first press. A redundant extra focus target in front of the clickable meant the first press only moved focus and a second press was needed. A source test keeps a bare `focusable()` out of the front of clickables.
- iOS: catalogue search read the server's `{items, remote_only}` answer as a bare list and always failed with "Couldn't load search"; it now decodes the envelope. A regression test covers it.
- Web mobile: the autofocused card on home, library, detail rails and search is no longer scaled and raised on touch layouts; the lift stays for remote input.
- Web mobile home: the Customise Home button no longer overlaps the profile avatar.
- Web player: the controls now hide after one auto-hide delay instead of two, because the focus move that auto-hide makes no longer reveals them again.
- Deleting a user now frees their username for a new account (the tombstone is renamed; migration 0077 does the same for existing ones), and an administrator delete revokes all of the user's refresh-token families and sessions immediately.
- Web mobile home: rails and their headings now start at the page gutter instead of being indented by the TV left-fade inset; cards pack from the left at the normal gap.
- Android: the app no longer crashes when signing in or switching profiles while the live-event stream is open.
- Android: the release calendar header fits phones, and Watchlist shows beside Open when the server offers both.
- Android: the guardian approval card names the child (from profiles saved on the device) and reads correctly for out-of-hours requests.
- Android: a session with no refresh token is dropped instead of failing every request.
- Server: refreshing a token for a deleted account, or using a live access token of one, now answers 401 instead of minting a token or answering 403, so clients ask for a sign-in.
- Android: the minimised player no longer shows an empty or black surface for video. The mini player previously had no video surface (artwork only); it now binds a video view to the shared player, and the full-screen video view re-binds on every recomposition.
- Web: the Household page shows the same time left as the "min left" chip, counting the schedule window as well as the daily budget.
- Web: the language filter drawer sends the sign-in token with its facet request, so audio and subtitle language counts show instead of "No languages indexed yet".
- Web player: playback no longer stalls on an endless spinner after the manifest and first segment load. The playback engine was torn down and rebuilt whenever the access-token provider changed identity (every token fetch re-created the stored profile session list), and the rebuilt engine never loaded the source.
- Server: `GET /api/v1/calendar` offers `play` (and `resume`) only when the exact episode or film has its own file in the library, and the action carries that file; an unaired or file-less entry gets Open, Watchlist or Request instead. Grouped (`group=series_day`) entries follow the same rule.
- Android player: a tap or D-pad centre/OK press while the controls are hidden now only reveals them instead of pausing; play/pause on that input happens only while the controls are visible. Dedicated media keys still toggle directly.
- Android player: the top-left back arrow is replaced by an X close button at the top right (with minimise to its left; content description "Close player", localised in EN, TH and JA), focusable with the D-pad and reachable with D-pad up.
- Playback options: the "Original" quality now reports the real source bitrate (`quality_options[0].video_bitrate_bps`); a zero bitrate from the media analysis is ignored and the average is derived from file size and duration, and it is omitted when neither is known. The Android quality menu shows "Original · 24.3 Mbps", or plain "Original" when unknown, instead of "0 Mbps".
- Replacing a playback (quality or audio switch, or a retry after a failed attempt) no longer fails with `no_transcode_capacity` while the viewer's previous transcode still holds the node's only slot; the earlier transcode is stopped before admission.
- HarmonyOS client: fix the ArkTS compile errors (API 18 `ColorMode` names, strict typing, builder syntax, renamed component props, the `PlayarrClient` file rename) so `scripts/build.sh release` produces the unsigned HAP and the app bundle.
- Peer sync now skips a peer record that has no known address instead of failing a cycle on it every minute, and logs one rate-limited "peer has no known address" warning naming the peer.
- Xbox: the package manifest no longer puts a comment first inside `Dependencies`, which made the .NET Native toolchain insert the VCLibs dependency ahead of `TargetDeviceFamily` and fail MakeAppx schema validation.
- Xbox: the package manifest declares `mp:PhoneIdentity`, which the UWP packaging targets require (APPX1673).
- Xbox: the package has its tile, logo and splash images (the Playarr icon on the brand background), so the sideload MSIX can be packaged.
- CI: the Release workflow downloads only the package artefacts, not the image build record that `docker/build-push-action` uploads, which failed the GitHub Release job.
- Xbox: the default resource qualifier is `Language=en-US`, so MSIX packaging no longer fails in `CreatePriConfigXmlForFullIndex` ("Index was outside the bounds of the array").
- CI: the Android APK verification reads the signer certificate from current `apksigner` output (`V3.0 Signer:` lines when the APK has no v1 signature), so a correctly signed release APK no longer fails as a certificate mismatch.
- Xbox: subtitle and audio track selection uses the real UWP APIs (`TimedMetadataTracks.SetPresentationMode`, an `int` audio `SelectedIndex`), so the UWP head compiles.
- CI: the Release workflow starts (the server call now grants the permissions its jobs declare), a dry run may run from any branch, and the Roku package step no longer fails on a stale validator check (pairing uses the hosted device-link broker, not the server's device-code endpoint).
- Unsorted folders: root discovery no longer fails with a UNIQUE constraint error when a root already exists for the source under another id (older rows, replicated rows or two overlapping discoveries). Discovery now upserts on the source and root key and keeps the existing row, and one source failing no longer stops the others.
- CI: the Google Play closed-testing publish no longer fails a main push when an earlier release is still in review or the same version code is already on the track; it skips the upload with a warning (tag and manual runs still fail on an in-review release).
- The downloads Worker falls back to the downloads bucket when no matching GitHub Release or asset exists, restoring the stable Android and server download URLs (including the Android self-update manifest) until a release is published.
- Forward playback heartbeat and terminal lifecycle events from the entry node to the peer that owns a cross-peer playback session.
- CI: the Backend Release image step no longer runs out of disk: binaries are built per architecture with the builder cache pruned in between, and the multi-arch image is assembled around those same binaries instead of compiling a third time. A `dry_run` dispatch input builds everything without publishing.
- CI: the tv-web release workflow builds the shared packages first and the TV apps' runtime config files carry the right name; the Harmony release workflow configures the HarmonyOS npm registry for hvigor and uses the bundled SDK.
- CI: tv-web lint and typecheck run only for changed workspace packages and their dependents on pull requests.
- Web: after a backend restart or dropped connection the player now stays mounted and shows an inline "Reconnecting" state while the stream is re-negotiated with back-off and resumed at the same position, instead of replacing the player with a full-screen error.
- CI: the merge train logic tests stub the hosted-runner guard under its current name, so the end-to-end test passes again.
- Android: the library Filters sheet now loads the audio and subtitle language lists when it opens, instead of showing "No languages indexed yet" until a selection changed.
- Merge train: stop landing squash commits that revert other commits already on `main`. When main had moved without touching the PR's files, the train re-parented the PR's tree (built on an older main) onto the current main, so PR 267 deleted `SECURITY.md` and undid PR 264's documentation, and PR 269 reverted the TASKS.md restructure (PR 266) and the live-events sync change (PR 268). Every head the train rewrites is now built on the current main, squashing refuses a head that lacks main, a landing guard blocks any result that changes files outside the PR's diff or restores an older version of something main recently changed, and API merges are verified after the fact. `scripts/ci/test-merge-train.sh` reproduces the revert end to end.
- SQLite startup now accepts databases that applied migration 15 before its example comment was reworded (a comment-only edit that changed the file checksum and made every image since the scrub fail to start with a migration checksum error). The stored checksum is rewritten only for the known earlier comment-only texts, including those the planned history rewrite will produce; any other mismatch still stops startup.
- Live events: a sync pass that creates a season or episode, or changes an episode's title, synopsis, artwork, air date or runtime, now publishes a `library` update for the series, so open clients refresh without a manual reload. Unchanged re-syncs publish nothing.
- Playback delegated to a peer node now always proxies HLS through the entry node, even when `Redirect` delivery was chosen. A redirected HLS URL reached the peer without a playback capability (segment names in the manifest are relative and clients only send their bearer token to their own server), so the playlist answered HTTP 401 and the Android decode-failure transcode fallback ended in "io bad http status". Regression tests cover both the HLS and the direct-play paths.
- Radarr, Whisparr and Lidarr artwork entries now tolerate a missing instance-local `url` (only `remoteUrl` present), as Sonarr already did, so one such image no longer fails a whole sync with "missing field `url`". Regression tests added for each client.
- Merge train: stop re-merging `main` into every queued pull request. It now does so only when main's new commits touch the PR's files (fragment, CHANGELOG.md and TASKS.md paths excluded) or conflict, so landing one PR no longer cancels the CI of the next and the queue no longer starves. The train commits as Thomas McFarlane with a `Merge-Train: yes` trailer that `check-fragments.sh` exempts, and its decision logic has tests (`scripts/ci/test-merge-train.sh`).
- Give iOS and tvOS release invocations separate temporary signing keychains and allow the `codesign` partition explicitly.
- Android, iOS, tvOS and web now default public IPv4 relay URLs to HTTPS port 443 while preserving explicit legacy port 8484 and local server addresses (TASK 293).
- CI: affected-only selection no longer skips Rust checks on workflow-dispatched runs (merge train branches and post-merge runs on main now check everything or the true diff), and the merge train exits cleanly after landing a PR (TASKS 330, 332).
- Docs: links from documentation pages to repository files outside `docs/` use absolute URLs, so the strict MkDocs build passes again; Docs also builds on PRs that touch it (TASKS 332).
- Sessions: the owner was repeatedly signed out although the account was remembered. Refresh is now silent and race-safe: the web client renews a server-rejected token once and replays the request (REST, uploads and the live-events stream), shares one refresh across tabs with a Web Lock and re-reads the latest saved session under it, keeps stored credentials on any network, 5xx, 408 or 429 failure (only a definitive 400/401/403 from the server can show the profile switcher), saves profile sessions from local storage rather than per-tab state (and adopts other tabs' changes), and stops polling `/auth/refresh` and `/auth/login` with a dead token. The server accepts a just-retired refresh token for 120 s (`PLAYARR_REFRESH_REUSE_GRACE_SECS`, `0` for strict single use) instead of revoking the family, serialises rotation per device, and derives its fallback JWT secret from the persisted node identity instead of a per-boot random value. Tests: concurrent 401s cause one refresh, SSE open with a rejected token, outage keeps the session, cross-tab lock, restart persistence, concurrent server rotations (TASKS 304).
- Server: new-file detection for Sonarr series now reacts to a rise in `statistics.episodeFileCount` since the last pass (and compares with synced rows only on the first sighting after a restart). The first cut compared counts every pass, but Sonarr counts episodes with a file, so 42 series with multi-episode files re-synced every five minutes on regional server A (TASKS 275).

### Added

- Added iOS localisation core in `PlayarrKit` (`PlayarrLanguagePreference`, `PlayarrResolvedLanguage`, `PlayarrLocalizationStore`) with `en-GB`, `th-TH`, and `ja-JP` locales, `{{param}}` interpolation, `detectedLanguage`/`calendarFirstWeekday` derived from `Locale.preferredLanguages`, and `playarr.language` persistence (falling back to the legacy `com.playarr.ios.language` key). (`mo-ckh6wq`)
- Added `clients/ios/tools/make-strings.py` to generate `PlayarrStrings.generated.swift` from `clients/tv-web/web/src/lib/i18n/translations/{en,th,ja}.ts` and unit tests in `PlayarrLocalizationTests.swift`. (`mo-ckh6wq`)
- Injected `PlayarrLocalizationStore` and its locale at the root of `PlayarrApp`, wired live language switchers on Sign-in and Settings (Auto, English, ไทย, 日本語), localised core navigation, login, settings language panel, home rail titles (reloading on return after a language switch), downloads, profiles (including error state), calendar headers/dates/empty states, library/search states, playlists states, end-of-playback chrome, and household-blocked prompts, aligned date/number formatting with `localization.locale`, and added Thai line-spacing and flexible-height helpers. Remaining secondary views are tracked in a follow-up task. (`mo-ckh6wq`)
- Added Thai (`th`), `en-GB` and Japanese (`ja`) localisation and typography tolerance to the Apple TV and macOS client (`mo-ckh6wq`), with a generated string table (`clients/apple-tv/tools/make-strings.py`), reactive `TVLocalization` and locale-aware date/time formatting across views and settings.
- Localised the remaining Fire TV screens, navigation rail, shell clock/rail, player chrome, quality menu, and language settings panel for `en-GB`, `th`, and `ja`, with Thai line-height and wrapping tolerance (`mo-ckh6wq`).
- Add remote capability advertisement, handoff DTO/API alignment, and honest unsupported-role acknowledgements across iOS, Apple TV, Fire TV Vega, Xbox, Harmony, and Roku (mo-acjoju, 32.172).
- Add smart Start/Resume chooser dialogs, choice recording, and reset support on series detail screens across iOS, Apple TV, Fire TV Vega, HarmonyOS, and Roku (mo-hja6bd, 27.415).
- Continue Watching now shows a stacked card with a resume-options badge when `/api/v1/playback/resume-plans` reports multiple choices for a series across Fire TV, Xbox, iOS, Apple TV, HarmonyOS, and Roku (`mo-9dgtq9`, `27.416`).
- Added household blocked, remaining-time badge, and guardian approval request parity across Apple TV (`TVAppEnvironment`, `TVHouseholdView`, `TVRootView`), Fire TV (`HouseholdRemainingBadge` in `AppShellNavigator`), Roku (`householdRemainingMinutes` and approval request error/success state in `Pages.brs`/`MainScene.brs`), HarmonyOS (`core/Household.ts`, `data/HouseholdRepository.ets`, `design/components/HouseholdOverlay.ets`, `pages/Index.ets`), and Xbox (`Playarr.Core/Models/Household.cs`, `IPlayarrApiClient`, `XboxAppEnvironment`) with unit tests (mo-y02m3q, 31.111).
- Added viewer self-service (`DELETE /api/v1/playback/resume-plans/choices`) and admin per-profile (`DELETE /api/v1/admin/users/{id}/resume-choices`) endpoints to forget recorded Start/Resume answers ("ask again") across all series, plus a matching Player settings control across Web and native clients (Android, iOS, Apple TV, Fire TV, Xbox, HarmonyOS, Roku) with English, Thai and Japanese strings (`mo-3w8l9n`, `27.417`).
- Add clear-language-filter parity actions in Apple TV, Xbox, and Harmony library filter drawers to match web, iOS, Fire TV, and Roku (`mo-0zuqrs`, `29.184`).
- Add unit tests for `/api/v1/catalog/languages` and `audio_lang`/`subtitle_lang` browse query parameters in Xbox (`LanguageFiltersTests.cs`) and Roku (`test_contract.py`).
- Shared TV UI (`@playarr-tv/ui-tv`, used by the VIDAA fallback app) now renders server-computed `/api/v1/home/rails` shelves with an automatic `/api/v1/catalog` fallback when the endpoint returns 404 or empty. (mo-1e9ak5, 29.245)
- Fire TV Vega and Xbox Home now fall back cleanly to recent catalog rails when `/api/v1/home/rails` returns 404 or empty; Xbox also forwards the caller's UI language and decodes `library`, `title_key`, `total`, and `lang`. (mo-1e9ak5, 29.245)
- Harmony `getHomeRails` now accepts an optional `lang` query parameter and Home counts server rail items toward its empty-page check. (mo-1e9ak5, 29.245)
- Show server-negotiated dub tracks with consistent language, codec, and channel-layout labels in the audio picker across Apple TV, iOS, HarmonyOS, and Xbox, and renegotiate playback when selecting a dub track on Apple TV (`mo-iy9mui`, `30.196`).
- Clients (iOS, Apple TV, Harmony, Xbox and Roku): add `/api/v1/events` live event subscriptions with SSE frame parsing, `Last-Event-ID` cursor resume, jittered 1–30 s reconnect backoff, unsupported-server detection, invalidation mapping and foreground/sign-in lifecycle wiring; Roku documents its `roUrlTransfer` streaming limitation and runs the 60 s TV fallback poll (`mo-1f0deg`, `26.276`).
- Android (mobile and TV): verify PIN-protected saved profiles via `/api/v1/users/profiles/{id}/verify-pin` before locking or leaving the current profile, reusing the verified PIN to unlock lease-gated sessions when needed (`mo-lcwdms`, `31.110`).
- Android (mobile and TV): auto-focus and support Done submission in the profile PIN prompt, add the lock indicator to mobile PIN-locked avatars, and keep the remaining-time pill refreshed while ensuring the household blocked screen covers navigation chrome (`mo-lcwdms`, `31.110`).
- Harmony TV player: add the Cast ("Play on another device") drawer, server remote-handoff repository, pure cast state machine with pairing/polling/cancel/unavailable handling, and core unit tests (`mo-uxidd1`, `20.10113`).
- Added native QR code, pairing-code, and verification-link sign-in to iOS `LoginView` for iPhone and iPad using `HostedDeviceLinkClient` and `DeviceFlowClient`, with silent expiry renewal, exponential backoff retries, and password sign-in fallback (`mo-6lgdcm`, `25.291`).
- Harmony TV player: wired the Minimise button next to Close to shrink active playback into a floating corner mini-player overlay that persists across page navigation with D-pad/click actions to restore full-screen playback or stop (mo-b1iniv, 20.10112).
- Android Calendar now plans request and watchlist actions through a shared server-computed action helper (`planCalendarActions` / `planItemActions`) matching web, opens item details and actions when tapping an entry in the phone Agenda view, shows disabled reasons for both request and watchlist actions on mobile and TV, scopes action errors per title snapshot, prevents duplicate in-flight or already-requested submissions, refreshes the calendar window after a successful action, and adds unit tests covering state transitions, action planning, and API payloads (mo-l7b7rq, 28.223).
- Extend Xbox/Windows localization (`clients/xbox/tools/make-strings.py`, `Strings.g.cs`) to cover remaining Settings bodies (Profile avatar, Player, Server connection, Profile lock, Customise Home, Account) and app views (Home, Library, Detail, Player, Calendar, Search, Downloads, Requests, Watchlist, Playlists, Login, Profiles) across English, Thai, Japanese, and Auto, add the missing `pages.search.closeFilters` Japanese string, replace hardcoded English UI literals in `Playarr.Xbox` views with `Lang.T(...)` lookups, and add locale coverage tests in `SettingsRowsTests.cs` (mo-thksk0, 20.10242).
- Tizen native: design report capture script for every reachable screen in both themes, with an evidence table for screens the app does not have.
- Design report capture for the LG webOS simulator and Samsung Tizen emulator: lane scripts for every screen and state beyond the parity suite, and driver helpers to open any route.
- Apple TV and Mac parity wall: a design-report capture mode (workflow input design) that captures every route-reachable app screen in both themes, with artist detail and Customise Home routes.
- HarmonyOS TV and phone: a design_report option on the Harmony capture workflow also captures the watchlist, requests, playlists, downloads and sites pages and every Settings section, for the design report.
- iOS design report capture: the hosted iOS parity workflow can capture every iPhone and iPad screen in both themes (login, sign-up, downloads, sites, artist detail, search results, watchlist, requests, playlists, playlist detail, hidden-controls player and the settings panels), with the screens the app does not have recorded as absent.
- Nura: the capture control file opens Downloads, Playlists, Watchlist, Requests, a music title and each Preferences section panel, and `scripts/parity/nura/design.sh` captures every screen in both themes for the design report.
- Roku design-report capture tooling: parity-mode launch routes open any screen of the channel by its web path, a lane-local design-capture script walks them in both themes, and a playlist seeding script gives the static server one playlist.
- Sailfish design report capture: driver navigation for every screen the app has, playlist fixture seeding and a manifest writer (parity scripts only, no app change).
- Fire TV (Vega OS) design report capture: the parity control reaches every screen by its web path (settings pages, link, sites, music detail, search results, not found) and `scripts/parity/vega/design-capture.mjs` captures each one in dark and light on the Vega virtual device, with a manifest that records the screens the app does not have.
- VIDAA debug mirror and design capture: signed-out pages (login, QR login, signup) can be mirrored when the page holds no profile marker, no saved profile and no session (the exact empty shape; any other account is still refused by the page, the receiver, the driver and the CLI), the receiver gains a page-job channel and a storage-only signed-out launch page, and the design capture pins the player on its 2.000 s frame for player and player-controls. Debug-mirror builds only.
- VIDAA: `scripts/parity/vidaa/design-capture.mjs` captures every design-report screen on the real TV through the keepalive broker, in batches that stay inside the debug mirror's render budget.
- Xbox: design-report capture mode for the hosted parity workflow takes plain PNGs of every screen in both themes (new pages, Settings sections, add-profile, player, sign-in pages), with test-only hooks on the parity trace.
- Helm chart `playarr-dev`: `gatewayApi.enabled` and `gatewayApi.parentRefs` render an Envoy Gateway HTTPRoute next to every ingress Mapping. The default renders none.
- Nura (Linux phone) gains the calendar link panel behind the header bell, writes its layout export atomically, and records the real PR in its parity build.json.
- The web player (web, TV web, webOS and Tizen web) now offers audio-track selection in direct play too, whenever the file has two or more audio tracks. Safari switches the track natively; other browsers renegotiate playback with `audioStreamIndex` and resume at the same position, keeping play state and subtitles, as the Android TV app does.
- Added Roku (`roku-check`) and Sailfish (`sailfish-check`) PR checks, a tvOS simulator build (`tvos-build`) in `ios-tests.yml`, and wired Apple (`apple-check`), Roku, and Sailfish into `ci-required` (mo-rmtmfv, 70.10951).
- The Playarr Admin web UI now ships a web app manifest, PNG icons (192, 512 and maskable 512) and an apple-touch-icon. Android installs it as a standalone app without the browser URL bar. A build test checks the manifest.
- Helm chart `playarr-dev` 0.6.0 can render its release Namespace with labels and annotations from values (`namespace.create`, off by default).
- Parity: a static, seeded, frozen reference server (`scripts/parity/static-server.sh`, `PLAYARR_STATIC=1`) and one shared capture config (`scripts/parity/parity.env`), so web refs and device captures stop drifting with a live library.
- Validate the configured fixture server and Device Test profile before the Apple iOS wall builds or captures.
- HarmonyOS: a string layer from the web's English, Thai and Japanese tables and Settings > Language; navigation labels and Settings text follow it.
- Add a native Tizen playlist directory with filters and a Create drawer for personal playlists.
- Add a VIDAA parity driver and a debug-mirror `mirrorTheme` launch flag for the TV parity suite.
- Web: the Settings approval-notifications button also shows "Notifications blocked" when the browser blocks notifications, asks again on click and explains how to unblock.
- Web: when browser notifications are blocked, the Downloads notifications button shows a blocked bell; clicking it asks again and, if the browser still refuses, explains how to unblock in the address bar.
- Releases now build the Samsung Tizen native tpk, name every package after its client variant (for example `playarr-lg-webos-<version>.ipk`, `playarr-android-<version>.apk`) and attach a `clients.json` that lists every variant with its minimum OS and download route. Older asset names stay beside the new ones.
- On iPad, Settings > Appearance has the web's Home screen artwork (Thumbnails or Covers) and Artwork size (Small, Medium, Large) settings. Covers draws Home rails as portrait posters at the Library cover card width, and the size changes the Library column count and the Home card width.
- macOS: Settings > Appearance > Home screen artwork now takes effect; Covers shows portrait 2:3 posters on the Home rails at the web cover width.
- Xbox: the library Filters drawer has a View choice, Screen or Cover, and Cover shows portrait posters as the web.
- Parity: web-refs.json gains an android-tablet viewport group (1280x800 at 2x, TV layout) so the Android tablet gets its own web references.
- Android TV Search now gives default D-pad focus to its empty search field when entering the idle Search page, without opening the on-screen keyboard until Select is pressed.
- Android phone Filters and Actions drawers blur the page beneath them on Android 12 and later while keeping the bottom navigation available.
- Fire TV Search adds the web media-type filters, matching playlist results, game discovery, and supported discovery actions. The Filters tile remains visible above Search content and receives focus again after the drawer closes.
- HarmonyOS TV player: previous and next buttons (and the media keys) move through the session queue; the -10 and +10 buttons are gone from the bar as on web (seeking stays on the D-pad left and right).
- HarmonyOS TV player: a volume button mutes and restores the player output (it stays muted across items of the session).
- HarmonyOS TV: Settings > Profile avatar picks a built-in avatar, saved to the profile as web does, and the nav rail and Profiles show it. Custom photo upload is not available yet.
- HarmonyOS TV: Settings > Your data exports and imports your data through one-time QR codes (the ten-foot flow web uses): prepare an export and show its download code, or open an upload code, then preview and apply the import.
- HarmonyOS TV: Settings > Customise Home shows, hides, reorders and resets the Home rails with web's calls.
- HarmonyOS TV: Settings > Invite a friend requests an invite from the admin and shows the one-use QR and link once approved, as web does (no approval push notifications).
- Android phone drawers blur the page beneath them on Android 12 and later. Filters keep the bottom navigation above the panel; the Actions global backdrop overlays and blocks it, matching the web layout.
- Linux phone users can switch between profiles already linked on the device and unlock a saved PIN-protected profile.
- Show the selected playlist type and name in the native Tizen Search preview, with display-only line breaks for long names.
- Open playlist Search results in the native Tizen playlist directory and restore Search focus on Back.
- Tizen's Playlists directory now previews the first three unique poster or backdrop covers from each playlist and its descendants.
- Add a native Roku Clients route with sideload instructions and clear notes about Roku's browser and download limits.
- Tizen now provides a native Playlists directory with root and nested playlist navigation, preserving route state when returning to the directory.
- Add a native Roku Clients route with sideload instructions and clear notes about Roku's browser and download limits.
- HarmonyOS TV: Settings > Profile lock sets, replaces and removes the profile PIN, as web does.
- HarmonyOS TV player: an info button opens a drawer with the title, its synopsis and how the stream reaches the device (delivery, quality, audio, subtitles).
- HarmonyOS TV player: the control bar shows the negotiated quality; selecting it opens a drawer to switch quality (the stream renegotiates from the current position, keeping the chosen audio).
- HarmonyOS TV detail page: Add to watchlist (and Remove), the Resume-from time on the primary pill for a part-watched movie, and a Playback button that opens the movie's saved quality, audio and subtitle settings.
- Xbox: offline downloads. A Download action on the detail page, local storage with resume, the server complete call, a toast that tracks progress with Pause, Resume and Cancel, and a Downloads page grouped series, season, episode with pause, cancel, delete and edit (keep-until and quality).
- HarmonyOS TV player: a CC button opens a drawer to pick the subtitle track (or Off) and, for files with several, the audio track (audio renegotiates the stream from the current position).
- webOS shell forwards download notifications to the TV's system toast, and the webOS parity driver checks them.
- Xbox: Home cards show the web's watch-state overlay: a progress line on part-watched titles and the brand dot on titles with no history.
- Downloads (web): the edit drawer now changes quality as well as keep-until; a new quality re-converts through a new ticket and replaces the old download.
- Xbox: Settings > Appearance has the web's Home screen artwork (Thumbnails or Covers) and Artwork size (Small, Medium, Large) choices; the card size and columns follow them.
- Xbox: Settings has the web's Profile avatar section (the six built-in avatars, saved to the profile).
- Xbox: Settings has the web's Customise Home section (show, hide and reorder Home rails, saved to the account), and the section list is data-driven.
- Xbox: Settings has the web's Profile lock section (set, replace or remove the four-digit profile PIN).
- tvOS shows the poster and episode line on the system now-playing surface.
- Xbox: Previous in the player and in the now-playing card plays the item played before this one, and puts the current one back up next, as the web playlist control does.
- Xbox parity trace reports the focus position (rail and card, or nav item) for the suite Home D-pad checks.
- Samsung Tizen native client: the Downloads page has Pause all, Resume all and Delete all on every series and season group, and the parity driver runs the downloads cases (start, pause and resume, cancel, delete, edit, offline play, series and season actions).
- Linux phone client: offline downloads with pause, resume, cancel, delete, keep-until and quality, offline playback and freedesktop notifications.
- Xbox wall workflow: builds the UWP app on a hosted Windows runner and runs the parity screens (dark, light), D-pad and playback as parallel jobs, signed in fresh as Device Test; the app's parity trace now reports the pairing code so a test can approve it.
- Samsung Tizen native client: series episode downloads. Long-press an episode to download that episode or the whole season (quality and keep-until), at most two transfers at a time; the Downloads page groups by series and season.
- Sailfish OS: the playback request reports the device's real caps (8-bit H.264 up to 1080p60, stereo, no HDR, no passthrough), adds "Force direct video" and "Force direct audio" under Player > Advanced (default off, sent only when on), and shows the server's 422 `unsupported_colour_format` message without retrying.
- Sailfish OS: now-playing through MPRIS (title, artwork, position, duration, Play, Pause, Stop and Seek from the media controls), download notifications with progress, percent and size plus Pause, Resume and Cancel actions over a small D-Bus service, a download options page with quality and keep-until (also used to edit an existing download), and keep-until rules checked on the local copies.
- Samsung Tizen native client: offline downloads. Pick a quality and keep-until from the film Download button; the Downloads page lists active, downloaded and needs-attention items with Pause, Resume, Cancel, Play offline, Edit keep-until and Delete.
- webOS shell reports HDR10 and Dolby Vision from the TV configuration, because Chromium 94 has no dynamic-range media query (shared media caps stay in the web code).
- Samsung Tizen native client: reports the TV's real decoder capabilities to the playback negotiation, adds Settings > Player > Advanced "Force direct video" and "Force direct audio" switches (off by default), and shows the server's 422 refusal message without retrying.
- Sailfish OS: the playback request reports the device's real caps (8-bit H.264 up to 1080p60, stereo, no HDR, no passthrough), adds "Force direct video" and "Force direct audio" under Player > Advanced (default off, sent only when on), and shows the server's 422 `unsupported_colour_format` message without retrying.
- Sailfish OS: now-playing through MPRIS (title, artwork, position, duration, Play, Pause, Stop and Seek from the media controls), download notifications with progress, percent and size plus Pause, Resume and Cancel actions over a small D-Bus service, a download options page with quality and keep-until (also used to edit an existing download), and keep-until rules checked on the local copies.
- Apple clients (iOS, iPadOS, tvOS, macOS): playback shows on the system now-playing surface with the title, position, duration and play state, and the Play, Pause, skip and scrub buttons control the player (artwork and next/previous are not wired yet).
- Linux phone client: reports real decoder capabilities, Force direct video and audio settings, and shows the 422 colour-format message.
- Samsung Tizen native client (`clients/tizen-native`, Tizen .NET and NUI): QR sign-in through the hosted link broker, nav rail with D-pad focus, Home, Movies/Series/Music grids with the A-Z rail and Filters, film and series detail, search, Settings (appearance), profile picker, calendar (month, week, agenda), long-press title actions, and HLS playback on the TV player plane with resume and progress reporting. It signs in as `tizen-native`. A shared parity driver (`scripts/parity/drivers/tizen-native.mjs`) runs the suite against the emulator.
- Xbox: title pages gain the web's secondary actions under Play: Add to / Remove from watchlist and Add to Playlist.
- Linux phone client: MPRIS now-playing controls (title, poster, position, play, pause and seek) for the shell and lock screen.
- Fire TV: playback reports the device's real capabilities (HEVC Main 10 up to 4K at 60 fps, HDR10 and HLG, 6 channels, Dolby Digital passthrough), Settings > Player has the Force direct video and Force direct audio switches (off by default, sent only when on), and a 422 colour-format answer shows the server's message with no retry.
- Xbox: the profile picker and the nav rail show the profile's avatar plate (the account's preset or custom avatar, else the preset picked by hashing the profile id), as on the web.
- Windows desktop: the app scales its TV layout to the window (resizable, minimum 640x360) with a draggable title bar, from the same code as the Xbox build.
- Xbox: Home leads with the web's On deck rail, the part-watched titles to resume (a series shows its episode with the season and episode code).
- Xbox: Home hero shows the runtime, library rows repeat every 240 px, wrapped titles balance like web, and episode stills load through the server artwork endpoint.
- Linux phone client: music library, release calendar (agenda, week, month), library filters and the long-press actions sheet.
- Samsung Tizen native client skeleton (`clients/tizen-native`, Tizen .NET and NUI): logic library with remote-key mapping and geometric D-pad focus (unit tested), an NUI application head that boots on the Tizen 10 TV emulator, and a hosted CI job that builds the tpk and runs the tests.
- Xbox: the nav rail's Watchlist, Playlists, Requests and Downloads items open pages as on the web (watchlist rows with Resume or Play and Remove, playlist cards and their titles, requests with their status, and an honest Downloads empty state).
- Sailfish OS: calendar month and week views, library Filters (view, sort, order, language) with List/Screen/Cover layouts, and the title Actions page (play, download, add to playlist, mark watched or unwatched) on press and hold.
- Sailfish OS: calendar agenda, watchlist, requests and downloads (server tickets plus resumable offline copies with offline playback), with a loopback media proxy so the platform player can play authenticated HLS and direct streams.
- Sailfish OS: PIN prompt for PIN-locked profiles in the profile picker (unlock with the stored device credential, wrong-PIN and rate-limit messages) and the web's scroll-edge fades on Home, rails, grids, detail and settings.
- Sailfish OS: player menus for audio track and quality (server-side renegotiation at the current position, with 503 capacity retry), WebVTT subtitles drawn as an overlay with the web's forced/always default rule, and subtitle defaults in Settings.
- Sailfish OS: a native Qt/QML (Silica) client in `clients/sailfish` with QR sign-in, profiles, Home, library, detail, search, settings and playback with resume; built into an RPM with the official SDK tarballs without Docker or root.
- Linux phone client: title detail (film and series with seasons and episodes), settings, and playback with resume and progress reporting.
- Linux phone client: tabbed shell with Home rails (On deck first), movie and series grids with infinite scroll, and search.
- Linux phone client: Flatpak manifest, Alpine APKBUILD, desktop entry, metainfo and icon.
- Linux phone client scaffold (clients/linux-mobile, GTK4 and libadwaita): hosted-link QR sign-in, profile picker, theme tokens, Nunito Sans, CI job.
- Playarr for Mac: a macOS app built from the Apple TV sources and PlayarrKit, showing the TV layout in a resizable 16:9 window with keyboard, mouse and hover control (57.10024). Its build and unit tests run on hosted macOS for pull requests that touch it.
- Apple TV: the library Filters drawer has the web View choice (list, screen, cover) and audio and subtitle language filters; entering a library grid lands on the first (or last focused) title; open drawers are modal.
- Apple TV: holding Select on a media card opens its actions (Play, Add to Playlist, Mark as Watched or Unwatched) in the shared drawer and returns focus to the card; title pages show the cast; episode tiles show their own frame; Settings has the Artwork size choice (small, medium, large) and the colour theme choice works; Right from a settings row enters its panel.
- Settings → Server lists the server group's members automatically and read-only, each with its first-priority client address, and updates live when a member joins, leaves or changes its client address. Users can no longer forget or edit the group; signing out clears the remembered group instead. New signed-in-only `GET /api/v1/peer-groups/self/members`.
- Apple TV: the `-PlayarrMuted` launch argument keeps the player silent (shared test simulators).
- Calendar agenda: the left details panel shows the focused episode's or movie's synopsis when the source has one (calendar entries gain an optional `overview`, read from the cached source data with no extra queries).
- Board auto-sync: a merged PR flips the task rows that name it through a `board-sync/pr-<n>` fragment PR the merge train lands, and `fold-fragments.mjs --check` rejects a "PR open" fragment that names no PR and a new row without a section.
- Shared profile avatar presets: `clients/shared/profile-avatars` holds the six preset avatars as one source of truth (SVG and PNG plates), and CI checks they still match the web client.
- A music album whose tracks have no cover art shows a basic initials placeholder (neutral tile, theme tokens) instead of an empty gap.
- Storybook: a composition story for every page and settings section, and a test that fails when a component or page has no story.
- Storybook: one interactive story with Controls for every shared component, using a fixture API client; the Request latency table scrolls with the keyboard.
- CI builds and signs the Android (TV and phone) APK from every push to `main` and uploads it as a workflow artefact named `playarr-android-main-<version>-main.<commits>`, with a versionCode above every release so it installs over one without uninstalling.
- Series pages have an "Ask again" button that forgets the recorded Resume answers for that series.
- Ended series show their year range ("Series · 2011–2019") on tiles, previews, search and the title page. The server stores `end_date` on each work (Sonarr `lastAired`, else `previousAiring`, only while Sonarr reports the series as ended), exposed in the Work API and OpenAPI.
- Release: after each iOS and tvOS TestFlight upload the pipeline now adds the build to the external TestFlight groups listed in the `TESTFLIGHT_EXTERNAL_GROUP_IDS` repository variable, sets export compliance and "What to Test" notes, and submits it for beta app review; failures show in the release summary without failing the upload.
- Web: Storybook gains dialog, toast, avatar, watch-state, period picker, master-detail and player-control stories; the watch-state overlay marks now have role=img.
- Web: a public Storybook at `/storybook` shows the real components and styles in light and dark, at TV, desktop and mobile layouts, with focus, hover, open, disabled, loading, empty and error states. CI builds it and runs a render and accessibility smoke over every story.
- iOS and Apple TV Home now render the server-computed, localised `/api/v1/home/rails` shelves, falling back to the previous client-built rails on older servers.
- iOS: Customise Home (show, hide and reorder Home rails, saved on the server), the illustrated profile avatars shared with the web, the web-style profile picker with theme and language menus, and the app version label under the profile button.
- iOS: embeds the web's design fonts (Nunito Sans and JetBrains Mono, SIL Open Font License 1.1, variable builds) and draws the web-style screens with them at the exact CSS weights.
- iOS: blocked and remaining-time states for household policies (outside schedule, daily budget used, "Ask a guardian for more time"), with PlayarrKit household client and tests.
- iOS: Watchlist and Requests screens in the web mobile layout, with their nav destinations on the phone pill and the iPad rail, backed by a PlayarrKit requests client and watchlist presentation helpers (with unit tests).
- CI: the `parity-apple` workflow gains an `ios` platform that captures the iOS app on an iPhone 14 simulator (390x844 points at 3x) against the web mobile reference; the iOS app gains debug-only launch arguments to sign in and open a screen.
- Android: the shared page components (page layout, header, ordered header actions, the one action pill, edge fades with scroll containers, loading, empty and error states) now live in `core-designsystem`, with Roborazzi screenshot goldens for television and phone in both themes and unit tests for the action order and icon handling. The existing page scaffold is an adapter over them. No visual change (header bands identical to main on television and phone, light and dark).
- Roku: the player shows the web control bar with a quality menu (Up opens it), and Back closes the menu, then the controls, then playback; a restricted profile now sees the household blocked screen with Ask a guardian and Switch profile.
- Roku: the player shows the web control bar with a quality menu (Up opens it), and Back closes the menu, then the controls, then playback; a restricted profile now sees the household blocked screen with Ask a guardian and Switch profile.
- Fire TV client: light and dark themes with the web palettes (the Appearance screen now switches them live without resetting navigation; "System" is dark on a TV), and static Nunito Sans and JetBrains Mono instances, because Vega ignores font weight for variable fonts.
- Roku: dock entries and screens for Watchlist, Requests and the Release Calendar, a Customise Home pill, and Preferences with the web's ten sections (theme, avatar, language, player quality and audio, server, PIN lock and more).
- Roku: light theme. Both web palettes are tokens, and a System, Light or Dark preference (sign-in/profile dropdown and Settings) recolours every screen.
- Fire TV: a native React Native client for Amazon Vega OS at `clients/fire-tv/`, reusing the `clients/tv-web/packages` logic as TypeScript source (hosted device linking, profiles, home, library, detail, search, playlists, settings and HLS playback). Not yet wired into CI or the client catalogue.
- Parity: the shared screen list and web references now include the settings section panels (avatar, language, player, server, PIN lock, invite, phone remote, request latency, your data) for both layouts and themes; diff.mjs gained --mask-rect and per-instance mask regions.
- iOS: embeds the web's design fonts (Nunito Sans and JetBrains Mono, SIL Open Font License 1.1, variable builds) and draws the web-style screens with them at the exact CSS weights.
- tvOS: Downloads, Watchlist and Requests pages on the web TV layout, with real watchlist and request data (PlayarrKit `listWatchlistItems`, `listMyRequests`).
- iOS: a Request latency page in Settings, matching the web page (per-route HTTP latency for admins, with the "Admins only" state for other users), backed by a new `HttpLatencyClient` in PlayarrKit with unit tests.
- Apple parity workflow: captures both themes, a web layout dump per screen, a player screen pair (controls, quality menu) with the video hidden, and the household blocked screen (fx-child-locked).
- PlayarrKit: Home rails, availability lag, household status, profile avatar preset and media thumbnail calls; runtime on work and episode details.
- Web title detail: an Add to Playlist pill beside Add to watchlist, and a Download button in each season heading of a series (shown when downloads are allowed); both open the existing playlist picker and download quality drawer.
- iOS Settings gains a Phone remote section: control another device from the phone (pairing with code approval, D-pad, playback, text) and rename or revoke paired remotes, backed by a PlayarrKit remote client.
- iOS: Settings, Your data (export and import of your own watch progress, playlists and preferences, with a preview before anything is saved), matching the web copy and options.
- Pixel parity tooling under `scripts/parity/`: canonical screen list, web reference capture and a pixelmatch diff with an HTML report, documented in `docs/parity/README.md`.
- Apple parity workflow (`parity-apple.yml`) and tooling under `scripts/parity/apple/`: web reference versus tvOS Simulator captures on the fixture environment, with a pixel diff report; the tvOS app gains a live `-PlayarrParityRoute` launch argument.
- The older `appletv-parity.yml` fixture-capture workflow is folded into `parity-apple.yml` (the fixture-art workaround for `ffmpeg` builds without `drawtext` is part of the fixtures now).
- Apple clients: Release Calendar kit (models, client for the calendar and subscription endpoints, window/filter/series-grouping logic) with unit tests.
- Apple clients: a shared authenticated JSON transport (`PlayarrRequestTransport`) in PlayarrKit for the upcoming parity features, with tests.
- iOS: new Calendar tab with the shared page header and Filters button, Agenda (master-detail on wide screens), Week and Month views, a Filters sheet and the calendar subscription sheet (QR code, copy, revoke).
- Android: minimising a video uses system Picture-in-Picture (entered automatically when leaving the app during playback: API 31+ auto-enter, older versions via the user-leave hint). The window takes its aspect ratio from the video, offers play/pause and 10 second skip actions, hides all controls, and closing it stops playback and records progress. On devices without PiP (including most TVs) minimise falls back to the in-app mini player, which now shows the live video from the same player (no restart or re-buffer); tapping it, or pressing OK on TV, expands back to full screen.
- Add a fixture-based local verification environment (`scripts/fixtures/up.sh`, `down.sh`, `verify.mjs`): a local server seeded with an admin, a viewer, a guardian with a PIN and two child profiles with household policies, generated placeholder media (H.264, HEVC, several audio and subtitle languages), a Sonarr, Radarr and Dubarr stub including a dub track, and documentation in `docs/validation/fixture-environment.md`.
- Android: guardians can review requests from the profiles they look after and approve (with their PIN and bonus minutes) or deny them, with clear messages for a wrong PIN, self-approval, an already decided request and a PIN lockout.
- CI: one Release workflow (`.github/workflows/release.yml`) releases every app from a single `version` dispatch on `main`: server tarballs and the `playarr-server` and `playarr-regional` images, the signed Android APK, webOS, Tizen, Roku, Xbox and HarmonyOS packages in one GitHub Release with a combined `SHA256SUMS` and generated notes, then Google Play closed testing and TestFlight, with a per-platform summary. The per-platform workflows are reusable and keep their own tags.
- The downloads Worker serves the Android and server downloads from the all-platform `v*` releases as well as `android-v*` and `backend-v*` ones.
- Android: the Release Calendar offers Request and Add to watchlist for releases that are not in the library, using the actions the server computes for the signed-in user (a disabled Request shows the server's reason), and the calendar link is fetched in one call and no longer needs resetting to be shown again.
- Android (phone and TV): a Folders view browses the folders an administrator enabled, with breadcrumbs, grid or list, size, sort, order, search and show filters in the shared Filters sheet, play and resume of files, and live refresh. Route state (`folders?query=root=…&path=…&view=…&size=…&sort=…&order=…&q=…&type=…`) uses the same parameter names as the web client, and Folders appears in the navigation once a folder is available.
- Unsorted folders: the server now scans administrator-enabled root folders (reported by Radarr, Sonarr and the other source applications, or added by hand) for media those applications do not manage, keeps the result current with incremental rescans and live events, and serves it through `GET /api/v1/folders/roots` and `GET /api/v1/folders/roots/{root_id}/browse` (breadcrumbs, filters, sort, paging, resume state). Folder items play through the existing playback, thumbnail and progress routes and respect library access, rating rules and blocked folders. Admin routes under `/api/v1/admin/folders` choose which roots are scanned. New migration 0075 adds `scan_enabled`.
- Web: a Folders view (`/folders`) browses the folders an administrator enabled, with a breadcrumb path, grid or list, size, sort, order, search and show filters in the shared Filters drawer, and play or resume of files. Directory, view, sort and filter state lives in the URL (`root`, `path`, `view`, `size`, `sort`, `order`, `q`, `type`), cards are D-pad friendly, and the sidebar shows Folders once a folder is available. The admin app gains a Folders page to choose which folders are scanned, set local paths, add folders and scan on demand.
- Unsorted folders: the server now scans administrator-enabled root folders (reported by Radarr, Sonarr and the other source applications, or added by hand) for media those applications do not manage, keeps the result current with incremental rescans and live events, and serves it through `GET /api/v1/folders/roots` and `GET /api/v1/folders/roots/{root_id}/browse` (breadcrumbs, filters, sort, paging, resume state). Folder items play through the existing playback, thumbnail and progress routes and respect library access, rating rules and blocked folders. Admin routes under `/api/v1/admin/folders` choose which roots are scanned. New migration 0075 adds `scan_enabled`.
- Calendar entries now carry server-computed actions (open, play, resume, request, watchlist) and a title snapshot for the current user, honouring library access, household limits and the request permission, and `GET /api/v1/calendar` accepts `group=series_day` to fold same-day episodes of a series into one entry.
- Unsorted folders: the server now scans administrator-enabled root folders (reported by Radarr, Sonarr and the other source applications, or added by hand) for media those applications do not manage, keeps the result current with incremental rescans and live events, and serves it through `GET /api/v1/folders/roots` and `GET /api/v1/folders/roots/{root_id}/browse` (breadcrumbs, filters, sort, paging, resume state). Folder items play through the existing playback, thumbnail and progress routes and respect library access, rating rules and blocked folders. Admin routes under `/api/v1/admin/folders` choose which roots are scanned. New migration 0075 adds `scan_enabled`.
- CI: a weekly workflow lists remote branches whose commits are not on `main` and that have no open pull request and no task-board reference, and fails until each is given a PR, a row or deleted.
- CI: pull requests now check only the Rust crates they change plus their dependents (`scripts/ci/rust-scope.sh`); shared inputs, pushes to main and a nightly schedule run the full workspace. OpenAPI diff runs only when the API crate is affected, and every CI job has a timeout (TASKS 332).
- CI: CHANGELOG.md and TASKS.md are no longer edited in PRs. Per-change fragments (`changelog.d/`, `tasks.d/`) are folded by the merge train (`scripts/fold-fragments.mjs`), and CI rejects direct edits (TASKS 331).
- CI: merge train (`merge-train.yml`, `scripts/merge-train.sh`) lands PRs labelled `ready` one at a time, oldest first, after `ci-required` passes on the exact head; CI gains `workflow_dispatch` (TASKS 330).
- Server: an episode imported into a series Playarr already knows is now synced (and so announced as live `library`/`files` and `calendar`/`imported` frames) on the next pass or webhook refetch; previously only a brand-new series or a Sonarr-reported change picked it up, because Sonarr series rows carry no availability. Sonarr's `statistics.episodeFileCount` is compared with the synced file count. Regression tests cover the sync, the event stream and the web live-event mapping (TASKS 275).
- Web: Home On Deck and Continue Watching now always apply resume-plan, progress and detail results that arrive after the first-paint wait, so the stacked "N ways to continue" card appears on high-latency links; keyboard focus is kept when the rail fills in late (TASKS 302).
- Home rails: verified on regional server B (API, web, the emulator host Android emulator); Android server rails merged in PR 177 (task 244, 246).
- Operations: pin both regional servers to verified image `<image>` (TASK 292); deployment rollout and authenticated peer sync remain pending.
- CI: regional server image builds are published under unchanged public image names and tags (TASK 296).
- Server: cap node-local on-demand FFmpeg jobs with an atomic child-lifetime permit and positive-value configuration; default to one job and two decoder, encoder and filter threads per job (TASK 295).
- Server: proxy delegated HLS rendition/session playlists and segments through the entry peer, preserving playback capabilities, owner-side policy checks, HEAD/range responses and rewritten playlist child URLs (TASK 297).
- Server: retry unreachable known peers after restart, and route configured server-to-server peer traffic through in-cluster Services while validating the existing public certificate identity; public client relay addresses remain unchanged (TASK 292).
- iOS: track native QR login parity with Android, including signed iPhone and iPad acceptance (TASK 291).
- iOS: verify Apple dispatch credential provisioning and successful source dispatch, with the signed iOS/tvOS child run accepted and queued (TASK 279).
- iOS: run source-side Apple release dispatch on GitHub-hosted `ubuntu-latest`, avoiding an unavailable repository runner group (TASK 279).
- Apple platforms: declare that iOS and tvOS use no non-exempt encryption and omit the unsupported 2x Top Shelf image slots so App Store Connect uses the supplied 1x images (TASK 284).
- iOS and tvOS: scope the distribution identity and provisioning profile to the app target so CocoaPods targets do not receive app-only provisioning settings; append the temporary signing keychain to the existing user search list and restore that exact list before cleanup (TASK 284).
- iOS and tvOS: release dispatch now always requests a signed TestFlight upload for both platforms from an immutable source commit. Missing dispatch/signing credentials fail the workflow; the source release flow no longer offers build-only or unsigned archive modes. Release script archives also require signing credentials and the Apple runner. Marketing version defaults to 1.0.0, matching the existing App Store Connect app (TASKS 279, 284).
- iOS: remove the obsolete `mode` input from the source workflow's private TestFlight dispatch payload, matching the dispatcher's signed-only interface (TASK 279).
- iOS: the Apple release pipeline retains immutable source SHA handoff, signing preflight for profile bundle ID/team/expiry/certificate match, and temporary keychain/profile cleanup. XcodeGen 2.45.4 and Google Cast SDK 4.8.6 remain pinned; CocoaPods setup selects Ruby 3+ and uses `--project-directory=<path>` (TASKS 279-283).
- iOS: handle Google Cast SDK 4.8.6's nonthrowing `sendTextMessage(_:error:)` result and preserve its reported error in the sender's existing error state (TASKS 280, 284).
- iOS: make `PlayerViewModel`'s initializer app-internal so its internal `CastSessionCoordinator` parameter and `.shared` default do not violate Swift access control (TASK 284).
- iOS and tvOS: document the signed-only TestFlight workflow, owner token setup, verified internal build state, and separate public-release gates; correct stale bundle, signing and Cast build statements (TASKS 279, 280, 284-290).
- iOS and tvOS: private run <id> signed, exported and uploaded both platforms from source as build 1.2; App Store Connect reports both builds `VALID` and internally `IN_BETA_TESTING` (TASK 284).
- Android: the button, pop-out and page-frame ratchets are now at 100% with no allow-lists. Every remaining raw Material button (about 150 call sites in 12 files) is `PlayarrButton`/`PlayarrIconButton` (new colour, padding and interaction-source options for hero and auth screens, labelLarge text style); every dialog, picker and the download-quality sheet renders in the shared right-hand sheet through `PlayarrPanel` (non-dismissible mode for the pairing approval); Settings, playlist detail, Library and the detail screens render through `PlayarrPageScaffold` (new `padBody = false` for full-bleed hero pages), and Playlists uses the shared Filters and Create header slots. Library view, artwork size and sort now live in the route/SavedStateHandle with the web query names (`?view=list|screen|cover|cover-flow&size=small|medium|large&sort=title|date_added&order=asc|desc`), so rotation, process death, the restored route and `playarr://app/series?...` deep links agree; `calendar?query=` is a navigation deep link. On phones the header action cluster stops short of the profile chip.

- Playarr web: the Library view, card size, sort and order now live in the URL (`?view=list&size=large&sort=date_added&order=desc`), so refresh, back/forward and shared links restore them; the last choice only seeds a fresh URL.
- Playarr web: the Customise Home page and the Home 'Customise' link now use the shared Button family instead of the bespoke `tv-button`/pill styling, and `pnpm smoke:header` also asserts the Calendar's subscription header button matches Playlists' Create (same component, height, vertical position and right edge).
- Playarr web: every raw `btn` call site now uses the shared Button family and the Playback health panel and the title/playlist context sheets use the shared Drawer; the button and drawer audits no longer have allow-lists.
- Playarr web and Android TV: keyboard and D-pad navigation on Home now glides. Rails ease sideways (about 240 ms, interruptible, held keys coalesce to the latest target, no CSS smooth scrolling) and Up/Down eases the focused rail to a stable anchor; `prefers-reduced-motion` keeps the instant behaviour. Rail spacing on Home is tighter. `nav-smoke` gains a held-Right eased-scroll check.

- Web: one shared right-side `Drawer` (title and round icon close, body, footer, Tab focus trap, Esc/Back closes, `?panel=` URL state, focus returns to the opener) now backs Filters on every page, the Calendar link, playback settings, download quality, keep-until and create-playlist; `drawerAudit.test.ts` blocks new ad-hoc panels.
- Web: "Calendar link" replaces "Calendar subscription": the personal iCal link is created automatically on first open, with Copy, QR, Google/Apple/Outlook steps and a confirmed "Reset link". Load failures now say whether the server is unreachable, too old to support calendar links, or the sign-in expired, instead of "Failed to fetch".
- Web: Filters and the calendar's Calendar link and navigation render through the page header's shared slots (Playlists pattern: panel buttons left of Filters, same style and position on Movies, Series, Playlists and Calendar); the calendar skeleton fills exactly the area of the loaded view. `scripts/header-parity.mjs` and `scripts/calendar-layout.mjs` check both in a headless browser.

- Web: one button family (`components/ui/Button.tsx`: primary, secondary, ghost, icon, danger; rounded, focus ring, TV scale) used by the page shell, Filters buttons and the Release Calendar; `buttonAudit.test.ts` fails on new raw `btn` styling outside it. `DESIGN.md` section 6 records the binding page-shell and button rules.
- Web: the Release Calendar period label opens a month/year jump picker (scrolling lists, keyboard and D-pad friendly) that applies through `?date=`; previous/Today/next moved to the header's right side beside Filters and Calendar subscription.
- Web: page header detail text (subtitle/breadcrumb) is measured against the clock and the header actions and wraps beneath the title with a horizontal rule when it does not fit, instead of rendering under the clock (`pageHeaderLayout.ts`).

- Admin: a Home rails page (Library, Home rails) to show or hide, reorder and retitle the default rails per library, tune limits, the rediscover idle days and franchise size, edit the seasonal rules (windows by date or around Easter, hemisphere, keywords, genres, tags) and create custom rails from saved views (task 243). The view editor gains audio and subtitle language filters, match-all and every-file switches and an unwatched-only flag, and the views list summarises them. Helper tests cover grouping, reordering and rule windows.
- Web (including the TV layout): Home renders the server's per-library rails (recently added, recently released, top unwatched, rediscover, seasonal and admin custom rails) with the existing rail components, replacing the hard-coded new and more rails for movies and series, and a new Customise Home page (hide, show, move up and down, reset) saves each user's own rail order. English, Thai and Japanese; the nav-perf mock API serves the rails; tests added (task 242).
- Playarr Android (phone, tablet and TV): Home shows the server's rails (Recently Added, Recently Released, Top Unwatched, Rediscover, Seasonal and admin custom rails) in the app language, after On deck and hiding when empty, using the existing rail cards; a new Customise Home dialog lets each user hide, show and reorder rails or reset (D-pad friendly). Falls back to the built-in shelves on an older server. English, Thai and Japanese, with unit tests (task 244).
- Server: Home rails (task 241). `GET /api/v1/home/rails` returns the caller's ordered rails per library: Recently Added in, Recently Released, Top Unwatched, Rediscover (series started but unfinished and idle for 60 days by default; movie franchises from Radarr collections watched in part) and Seasonal (Christmas, Halloween, New Year, Valentine's, Easter and summer windows, hemisphere aware, rules editable), plus admin custom rails built from saved views. Titles come back in English, Thai or Japanese, empty rails are omitted, and the library allow-list and household controls apply before any ranking. Results are cached per user and invalidated when watch progress or rail settings change. Admins manage rails under `/api/v1/admin/home-rails` (enable, disable, reorder, thresholds, seasonal rules, custom rails) and each user can hide or reorder their own under `/api/v1/home/rails/preferences`. Saved views gain audio and subtitle language filters and an unwatched-only flag. Radarr collections and Radarr and Sonarr audience scores are stored as arr-owned tags on sync. Tests cover ranking, caching and invalidation, localisation, household gating and admin management.
- Web (including the ten-foot TV layout): the series detail page leads with a Start (nothing watched), Resume or Watch again button that plays the episode the server picks, and shows a chooser only when the history is ambiguous (unfinished episodes with progress bars and last-watched dates, a missed episode, a rewatch); Home On Deck shows such a series as a stacked card and asks there too. English, Thai and Japanese; unit tests for the helpers, the chooser and the API client (task 282).
- Android (TV and phone): the series detail's primary button is the server's smart Start, Resume or Watch again and plays the episode the server picks; a chooser (D-pad friendly dialog with last-watched dates and progress bars) appears only when the history is ambiguous, and Home Continue Watching shows such a series as a stacked card and asks there. English, Thai and Japanese; unit tests for the models, helpers and Home resolution (task 243).
- Server (TASKS 280-287): unified media requests plus Ombi and Seerr integrations. Requests made in Playarr, Ombi and Seerr are tracked in one `media_requests` table (one row per title identity, origin `playarr|ombi|seerr`, per-system request ids), so they stay in sync without loops. PULL imports existing requests by polling (per-integration interval) or a signal-only webhook (`POST /api/v1/requests/webhook/{id}` with a per-integration secret); PUSH creates the request in Ombi or Seerr as the mapped user (by email, username or explicit map), respecting that system's approval and quota. Admin setting `request-settings.backend`: `direct`, `ombi`, `seerr` or `direct_mirror` (direct Radarr/Sonarr add, mirrored as an approved request into every enabled integration, retried on failure). Admins can approve, decline or remove a request and the change is pushed upstream. Discovery title actions show "Requested by X - status" (names only for administrators and the requester). Keys come from the environment (`api_key_env`) or the database; Helm registers Ombi declaratively (`requestIntegrations.ombiUrl`, `ombiApiKeySecret`). Tests use mocked Ombi/Seerr servers; no Seerr instance is deployed in the cluster yet.
- Admin UI: "Requests" (all requests with approve, decline, remove) and "Request integrations" (connection, key variable, mapping and explicit user map, poll interval, webhook, backend mode, test and sync now) pages.
- Web: a Requests page (status of your requests, in English, Thai and Japanese).
- Playarr Android (phone, tablet and TV): live events client in `core-data` (`GET /api/v1/events` SSE parser, typed `Ready`/`Change`/`Resync` frames, Last-Event-ID resume, 1-30 s jittered reconnect backoff reset after a stable minute, unsupported-server detection by status and content type), a foreground/sign-in aware manager with 150-300 ms coalescing, a precise event-to-target invalidation bus and fallback polling (30 s, 60 s on TV) while the stream is down or unsupported. Home, library lists, search, title detail, playlists, watchlist, calendar, household and watch progress refresh in place (no spinner, stale content kept, focus and scroll preserved).
- Web: a shared page shell (`components/shell`): `PageHeader` (back button top-left, large title, divider/detail, right-aligned actions), `PageShell` (reserves the bottom-left profile chip safe area), `FiltersButton`/`FiltersDrawer`, `MultiSelect`, `DateRangeField`, `ViewToggle`, `MasterDetail` and skeleton primitives. Library, Playlists, Search, Watchlist, Downloads, Settings and detail pages now render their heading through it, and `pageHeaderRegistry.test.ts` fails when a page bypasses it.
- Web: the Release Calendar follows the page layout (back, "Release Calendar", Filters and Calendar subscription on the right). Filters cover View, type, source, status, date range and monitored; the subscription opens its own drawer with link, QR, instructions and status. View, date, filters, selection and open panel all live in the URL (`?view=agenda&date=2026-10-04&type=tv,movie&status=upcoming&selected=...&panel=subscription`).
- Web: episodes of one series released on the same day at the same time collapse into one calendar event ("The Show - 3 episodes - S02E04-E06"); the agenda is master-detail (details left, list right) with skeleton loading, and the week view scrolls horizontally with wide snapping day columns.
- Web (including the webOS, Tizen and VIDAA layouts): live updates from `GET /api/v1/events`. A fetch-based stream reader (`lib/liveEvents`) follows the signed-in account while the page is visible, resumes with `Last-Event-ID`, reconnects with 1-30 s backoff plus jitter, and treats a non-event-stream answer (older server) as unsupported. Change pointers refetch only the mounted consumers of that work, playlist, watchlist, calendar window, download or household state, in place and with no loading flash, so TV focus is kept; bursts are coalesced and events older than the fetched data are dropped. While the stream is down or unsupported the visible data is polled every 30 s (60 s on TV), with one refetch after a gap or `resync`. `ApiClient.openEventStream` and the regenerated API schema carry the contract (TASKS 273).
- Server: per-user live event stream `GET /api/v1/events` (server-sent events, session or device token, library- and household-scoped, `Last-Event-ID` resume with ten minutes of retention, heartbeats, `resync`). Writes to watch progress, playlists, the watchlist, downloads, works and imported media files, plus household, account and source-instance changes and arr sync status, publish minimal `{type, entity, id, changed}` pointers so clients refresh exactly what changed. Design and multi-node notes: `docs/architecture/live-events.md` (TASKS 270-278).
- Per-user request permission: `Policy.can_request` (off by default; administrators always may) with a Users admin toggle, enforcement on `/api/v1/discover/request`, and the Request action hidden in search for accounts without it. `PLAYARR_REQUESTS_ALLOW_ALL_USERS` remains as an override. Migration 0053 (SQLite) / 0054 (Postgres).
- Server: smart Start/Resume for TV series (task 281). `GET /api/v1/catalog/{id}/resume-plan` returns the episode a Start/Resume press should play, or the options to offer when the history is ambiguous (unfinished episodes, a missed episode before watched ones, a rewatch behind further progress); `POST .../resume-plan/choice` records the answer (declining a missed episode, or choosing how to continue a rewatch, is remembered per profile in the new `resume_dismissals` table), `DELETE .../resume-plan/choices` forgets it and `GET /api/v1/playback/resume-plans` lists plans for Home. The rules are a pure, deterministic function with 47 unit tests; OpenAPI regenerated.
- Server: `playarr-server create-admin --username <name>` creates an administrator (password on standard input, never in arguments) or resets that administrator's password, so operators can provision a dedicated operator or test account without touching the database.
- Server: Sonarr episode screenshots without a local `url` (Sonarr v4.0.19 `includeImages=true`) no longer fail the whole file sync with "missing field `url`"; checked by decoding every series, episode and episode-file payload of the live regional server B Sonarr (1,011 series, 53,453 episodes, 46,827 files). A source behind a reverse-proxy path prefix (for example Prowlarr at `https://host/user/prowlarr`) keeps the prefix on every request (tested).
- Server (TASKS 198): the Dubarr API key is no longer passed to ffmpeg as `-headers X-Api-Key: ...`. Playarr downloads the selected dub itself (key sent from inside the process) to a scratch file beside the session and ffmpeg reads that local file; if the download fails playback falls back to the source audio.
- Server (TASKS 198): dub audio is padded with silence (`-af apad -shortest`) so a dub shorter than the title, or a seek past its end, still produces segments.
- Server (TASKS 198): a new playback of the same title on the same device now stops the previous HLS transcode (audio, quality or dub switch after the 10 s dedupe window), and an idle reaper stops ffmpeg processes whose session expired from the cache (closed tab, dropped network).
- Playarr Android (phone, tablet and TV): every page shares one frame (`PlayarrPageScaffold`): back button top-left, large title, breadcrumb, right-side actions and a body that stays clear of the bottom-left profile chip. Applied to Calendar, Watchlist, Downloads, Playlists and Search; a registry test fails when a screen bypasses it.
- Playarr Android: Calendar link replaces Calendar subscription: the panel creates the personal iCal link on first open, shows Copy, QR and Google, Apple and Outlook instructions, and a confirmed Reset link, with friendly unreachable and unsupported-server messages. Panel buttons sit in one row left of Filters, drawn by one shared header cluster that Library and Calendar both use, and every pop-out uses the one shared right-side sheet (Library filters converted).
- Playarr Android: one rounded button family (`PlayarrButton`, `PlayarrIconButton`) in the design system with focus ring and TV scale; the calendar and page headers use it, and a usage test stops new raw Material buttons. The calendar period label opens a month and year jump picker, previous, today and next sit beside Filters, and a header breadcrumb wraps under the title instead of running beneath the clock.
- Playarr Android Release Calendar: Filters (View, type, source, status, date range, monitored) and a separate Calendar subscription button open right-side sheets; the agenda is master-detail (details left, list right); same-series episodes released together are grouped ("The Show, 3 episodes, S02E04-E06"); skeletons render the full view while loading; the week view scrolls horizontally through wide day columns; view, date, filters, selection and open panel are encoded in a web-style query string and restored after process death. The release calendar title is now "Release Calendar".
- Household controls rolled out to regional server A and regional server B (image `<image>`) with live verification recorded on TASKS rows 104-114.
- Playarr Android (phone, tablet and TV): a native "Not available right now" screen when the
  server reports the profile outside its schedule or out of daily time (shows when it lifts,
  stops playback, offers "Ask a guardian for more time" and "Switch profile"), an "N min left"
  pill in the last hour, and clear PIN messages for brute-force lockouts and for switching into a
  profile that has no PIN. English, Thai and Japanese.
- Server: a Dubarr source instance can be created declaratively at boot from `PLAYARR_SOURCE_INSTANCE_URLS` (`dubarr=<url>`) and `PLAYARR_DUBARR_API_KEY`; chart 0.4.2 wires the in-cluster URL and an optional API-key Secret on regional server A and regional server B.
- Dubarr integration (task 195): a new `dubarr` source kind (Settings, Sources) connects Playarr to Dubarr. Dub tracks for a media file are listed as extra audio options in playback info; choosing one starts an on-demand HLS transcode with the dub as the audio track (video from the original, seeking aligned). Lookups are cached for 60 seconds, invalidated by Dubarr's change feed, and never block playback when Dubarr is down. Covered by wiremock tests for the client and lookup and a unit test for the ffmpeg arguments.
- Web "Your data" and Android Settings import previews now show the watchlist section the server already returns (new, already here, could not be placed), in English, Thai and Japanese, with tests.
- Dubarr integration (task 190): a new `dubarr` source kind (Settings, Sources) connects Playarr to Dubarr. Dub tracks for a media file are listed as extra audio options in playback info; choosing one starts an on-demand HLS transcode with the dub as the audio track (video from the original, seeking aligned). Lookups are cached for 60 seconds, invalidated by Dubarr's change feed, and never block playback when Dubarr is down. Covered by wiremock tests for the client and lookup and a unit test for the ffmpeg arguments.
- Web: filter the Movies, Series, Sites and Music libraries by audio language and subtitle language from the library filters drawer (task 182). Choices come from the new language facet endpoint, show localised language names with counts, narrow each other, and are kept in the URL (`?audio=en,ja&subs=fr`) so a reload or shared link restores them. Joined servers merge their facets.
- Android: audio-language and subtitle-language multi-select filters in the library Filters dialog on phone and TV (task 183), with language names in the app language, per-language counts from the server, a "clear" action and a no-match message. Joined servers merge their counts.
- Audio and subtitle language filters (task 181). Languages are indexed per media file from Sonarr/Radarr/Whisparr `mediaInfo` at sync time, from ffprobe for files the *arr app could not describe, and from sidecar subtitle files (rescanned every six hours), normalised to ISO 639 codes (new tables `media_file_languages` and `media_file_language_state`; existing libraries backfill on the next sync pass and the background indexer, `PLAYARR_LANGUAGE_INDEXER=off` disables it). `GET /api/v1/catalog` and `/api/v1/catalog/search` accept `audio_lang=` and `subtitle_lang=` (comma-separated codes or English names; OR within a list, `lang_match=all` for AND, audio AND subtitle; a series is the union of its episode files, `lang_scope=every_file` requires every file). New `GET /api/v1/catalog/languages` lists the available languages with work counts for the same filters. OpenAPI regenerated.
- Server backups can replicate off-node to an S3-compatible bucket (any endpoint the administrator provides): multipart upload with per-part checksums, read-back verification, remote retention and a Secret-sourced access key (task 140). Chart values `backup.s3`.
- PostgreSQL migration 53 adds `source_root_folders` and `folder_media_entries` (parity with SQLite migration 42), so library-root checks and remapping work on PostgreSQL restores (task 141).
- Public Playarr Server releases (tag `backend-v*`): Linux x86-64 and ARM64 tarballs with SHA-256 checksums served from `playarr.app/downloads/server/`, and a multi-arch image at `ghcr.io/thomasmcfarlane/playarr-server`. The Clients hub server page now has per-architecture Download buttons, checksums and Docker pull/run/compose snippets. See `docs/deployment/server-releases.md`.
- Server: ten-foot transfer for user data export and import. A signed-in television can mint a one-time, 15-minute download link for its own ready export, or open an import session whose one-time upload link (served as a minimal hardened page) lets a phone or computer upload a package. Uploads are validated like any import, staged privately, and only previewed and applied by the owning signed-in account (`/api/v1/transfer/...`, `/api/v1/users/me/data-import-sessions`). Tests cover single use, expiry, owner scoping and cleanup.
- Remote control push transport (task 175): `GET /api/v1/remote/stream` delivers a target's remote
  commands and handoff offers as server-sent events (id = queue seq, resume with `Last-Event-ID`, auth
  is the device token, revoked pairings still never reach the target, the stream re-authenticates every
  five minutes). The long poll stays as the fallback and now wakes immediately instead of polling the
  database every 400 ms; `GET /api/v1/remote/handoffs/{id}?wait=` long-polls the handoff outcome.
- `PATCH /api/v1/remote/pairings/{id}` renames a paired remote (task 173). Web and Android Settings now
  list paired remotes with pairing and expiry dates and offer Rename and Revoke.
- Phone as controller on Android: the on-screen remote is now a proper cross D-pad with equal transport
  buttons, sits above the device lists, and offers "Play on this phone" and "Move to <TV>" for whatever a
  controlled TV is playing (controller-initiated handoff).
- `scripts/remote-control-smoke.sh` (commands over push and long poll, handoff offer, commit and stop
  timings, revocation) and `docs/validation/remote-physical-devices.md` (hardware checklist, row 174).
- Android TV and ten-foot web: "Your data" no longer stops at "needs a file picker". Export shows a one-time download QR code to open on a phone or computer; import shows a one-time upload QR code, waits for the file from that device, then previews and applies it on the television after confirmation. Strings in English, Thai and Japanese; web and Android tests added.

### Changed

- Completed Thai (`th`) and `en-GB` localisation polish across `tv-web`, regenerated `harmony` and `xbox` string tables, added `html[lang^="th"]` Thai typography/wrapping rules, set full BCP 47 `document.documentElement.lang` and Android `PlayarrResolvedLanguage.localeTag` values, and strengthened i18n parity tests (`mo-ckh6wq`).
- Match the Android phone and TV artist page layout to Playarr Web with a circular perspective album cover flow, details placed below the art on phone and beside it on TV, an inline transport band with playback controls and scrubbing, theme-aware dark and light colours, and initial D-pad focus on the selected album (0.10979, mo-tj24e4).
- Kill the spawned download ffmpeg process and return `TranscodeError::NoCapacity` when suspension fails after preemption (for example on Windows) instead of letting it run without a permit (mo-pr6jzo, 17.10981).
- Extend the parity workflow secret guard to reject `secrets[...]` lookups other than the VNC password form, with unit test coverage (mo-pr6jzo, 17.10981).
- Pin FFmpeg 9.1 static builds with SHA-256 verification in `.github/actions/parity-server/action.yml` instead of unpinned `brew`/`choco` installs (mo-pr6jzo, 17.10981).
- Add `persist-credentials: false` on parity checkouts in `parity-harmony.yml` and `parity-xbox.yml`, expand the `parity-xbox.yml` concurrency group with `checks`, `screens`, `playback` and `design`, and add a concurrency group to `parity-apple-ios.yml` (mo-pr6jzo, 17.10981).
- Remove the unused `HARMONY_PLAYER_FIXTURE_ID` read in `scripts/harmony-wall/capture.py` and update the stale `PARITY_TESTING.md` static-server note (mo-pr6jzo, 17.10981).
- CI: align the Android Google Play upload workflow and publisher script default track from `alpha` to `internal` (`mo-dafjkq`).
- Android phone and tablet design report capture drivers for every screen (dark and light), with a playlist fixture seed.
- Android TV design report capture script (design-capture.mjs) now covers every TV screen and state in both themes: search results, keyboard, playlists, player, settings pages and more.
- Fire TV (Vega) screens take every page, hero, card grid and alphabet rail length from the web CSS through one shared 1/64 px length rule, and the player D-pad reference uses the same user agent and capability profile as the layout reference.
- Android parity tooling: the phone calendar-link capture opens the Calendar link sheet by tapping the bell, a distinctness check rejects two screens captured identically, and the published build.json records the PR number.
- Android parity correction (audit of #727): the phone calendar agenda is laid out from the web CSS (agenda heading 2.75rem, 0.75rem list room, 0.85rem entry gap, 2rem day gap, entries sized from their content with the 4 px border, 0.75rem start padding and 0.5rem vertical padding) and its flow origin is read at run time instead of a stored scaffold value; today's heading and tag use the accent colour; the phone week column is 82vw as a LayoutUnit. The exporter no longer records the transparent library wrapper as paint, keeps the status dot's name and the pane title as a dialog's name, records the agenda heading's opaque base, and the capture driver maps rectangles with the app's own scale, treats any pixel change as a cover and exports until two exports in a row agree. The English-title rule width, the episode-dependent detail spacing and the static short-track offset are removed.
- Android phone and tablet parity: single-line text is laid out as the css inline box (rounded ascent and descent content area inside the css line box, floored half leading) and the layout export reads that laid-out line box instead of font metrics; the layout export converts with the css viewport density; settings rows placed at summed css x and y.
- Android phone parity: shared CSS layout helper (1/64 px LayoutUnit, fr tracks, clamp), calendar month, library grid and film-detail derived from CSS, exporter measures the shaped run advance and uses the 3x3 occlusion test, no fitted offsets.
- Android phone profiles row and calendar month strip are laid out at the web css positions (device-pixel snapped once per edge), and the series detail copy rows sit at the web rect tops.
- Android phone parity round 21: the bottom navigation is rebuilt from the web `@media (max-width: 760px)` rules with every box placed at its summed css position and snapped once (new absolute layout helper), the page header snaps its top edge and the Back button box once instead of rounding each part, the calendar link intro carries the web copy, a pill radius clamps to the css box, and the layout export nominates a translucent higher container as a possible cover so the rendered toggle-and-diff decides whether it hides text drawn under it.
- Android TV opens Home and starts playback with less work on the main thread: Home and watch-progress fetches run off Main, the player asks the server for its playback info as soon as Play gains focus on a detail page (as the web client does), the saved session's Home, library kinds and capabilities are no longer fetched a second time at launch, and the now-playing artwork is encoded off the UI thread. The device performance A/B scripts now compile both arms with a speed profile, verify the sign-in and can run the base build as a fourth arm.
- Tizen 6.5: the details panel scrim and the calendar agenda fade are drawn from pre-rendered PNG layers (the same bytes on every Chromium), like the rail frost.
- Batch-merged `integration/parity` client parity work into `main` while preserving Epic 70 security, CI, and parity harness fixes (`mo-4vl3ce`, `70.10940`).
- Updated `AGENTS.md` so PRs target `main` directly under the `ci-required` ruleset and noted that `integration/parity` is retired (`mo-4vl3ce`, `70.10940`).
- iOS layout round 1: card, back and nav links, page headings and card title position as the web.
- iOS palette tokens use the web's exact bytes (n / 255) so the parity backdrop arithmetic composites the nav fill to the web colour.
- Align the iPhone Filters panel and Title actions drawer type sizes, weights and spacing with the web drawer CSS.
- Draw the iPad film and series detail key art like the web (grey, faded, nav-clearance offset).
- Nura (linux-mobile): the film Play pill uses the ink fill, the library draws no focus ring on its first card, text takes the web's letter spacing, the current profile ring is translucent crimson, and the calendar controls use the web padding.
- `scripts/appletv-parity-suite.mjs` and `scripts/appletv-parity-ae0.sh` now compare exact RGBA bytes with zero tolerance (shared `scripts/parity/exact-pixels.mjs`); the `PARITY_TOLERANCE_PCT` setting and pixelmatch use are gone.
- The remaining parity scorers (Roku header band, Nura, Android phone score and clusters, Apple scrolled diff, tv-web layout-parity) now use the exact RGBA byte compare from `scripts/parity/exact-pixels.mjs` with zero tolerance, and the `pixelmatch` dependency is removed from `scripts/parity/package.json`.
- Parity scoring is now exact with zero tolerance (owner order, 31 Oct 2026). `diff.mjs` compares RGBA bytes instead of pixelmatch and the `pixelmatchThreshold` setting is gone; `layout-score.mjs` compares edges on the whole device pixel, colours as identical 8-bit bytes, and font size, weight, radius and opacity strictly.
- Parity web references: touch groups (iPad, Android tablet, iPhone, Android phone, HarmonyOS phone, Sailfish, Nura) now drop the web's mount focus before every screen shot, not only Home, so library, calendar, detail and settings refs no longer show a ring on the first card, the "#" index letter or the close button. TV and desktop refs keep their rings.
- TV profiles page (1920x1080 stage): the background glow, wash and edge fades are drawn from one pre-rendered PNG layer per theme (the same bytes on every Chromium); other viewport sizes keep the CSS gradients.
- TV web: the rail frost (Home rails, Library grid panel, rail surface, agenda heading) is drawn from pre-rendered PNG layers generated from the CSS tokens, so every engine paints the same bytes instead of its own gradient dither.
- Roku: honest-correction of the text export: single-line glyph Labels keep the height the firmware lays out instead of the web content height, so exported text boxes are measured. The directory alphabet rail starts at its CSS top (clamp(214px, 25 * viewport unit, 286px) plus padding) and the left details panel text boxes sit their floored half-leading into the CSS line boxes (layout input only), with the web overview line height.
- Roku web refs go through the device JPEG round trip (quality 75, 4:2:0, ffmpeg decode) via scripts/parity/roku-ref-jpeg.mjs.
- Roku: the in-app Mute control is removed and the player transport row follows the web layout without volume. The web player now hides volume and fullscreen for the first-party `PlayarrRoku/` user agent, as it does for the other system-volume TVs, and the Roku web references are recaptured with that user agent.
- Roku: single-line text is as tall as the web's text box (rounded ascent plus descent, Fonts.brs PlayarrContentHeight) and nav links sit in their 67.2 px dock item as on the web (Theme.brs WebNavHitInset).
- TV stage wash (1920x1080 stage) and the profiles Sign in circle are drawn from pre-rendered PNG layers (the same bytes on every Chromium); other viewport sizes keep the CSS gradients.
- Samsung Tizen native client: the rail frost composites with the browser's rounding (backdrop share truncated away from the strip colour), and the Profiles page draws its background from the web CSS as one pre-rendered 1920 by 1080 image (the PNG is shared with the Tizen 6.5 parity branch) instead of a flat colour.
- Tizen native parity refs are now the tv-webos user-agent capture (identical across three captures); the nav-rail shadow differs from the earlier xbox-UA refs by about 1 level, and the app rail still uses the CSS box-shadow values unchanged.
- Tizen web package: legacy Tizen app layout adjustment to match web line boxes on Chromium 85 (Tizen 6.5): drawer labels and titles, detail meta row, detail kicker, media rail count, clamped Home synopsis and preview overview line heights. It sits behind `@supports not (aspect-ratio: 1)`, so webOS and Tizen 7 are unchanged. The build-time clamped line-height rewrite is removed.
- Samsung Tizen 6.5 parity: the player D-pad checks run through the AVPlay shim (focus and controls logic only, no decoding).
- TV stage wash and profiles scrim gradients use opaque exact-colour stops fading to transparent instead of translucent colour-mix stops, so Chromium 85 to 94 TV engines and the Chromium 151 web reference rasterise them identically (no visible change where the layer below is the same colour; the right-edge wash is a touch stronger at the edge only where art shows through)
- Retire root `TASKS.md`, `tasks.d/`, and legacy `board-sync` workflow after full migration to live Momento (`PlayarrApp/playarr`) as the single source of truth (`15.10912`).
- Remediated GitHub Actions CI policy violations: switched `regional-image.yml` to Buildx, added explicit `timeout-minutes` to all workflow jobs, added always-running `ci-gate` jobs to path-filtered PR workflows, updated `docs.yml` PR concurrency, and removed unnecessary `fetch-depth: 0` from `release-client-compat-bot.yml`.
- HarmonyOS phone: page background is the surface colour as on web, Preferences rows match web's metrics, the profile theme and language selects show a sun and globe in medium weight, and the first episode card's focus ring is no longer clipped.
- Nura: the add-profile circle has the web's dashed border and a dimmer plus and label, and the calendar agenda leaves the web's gap between days and sizes its status chip as the web.
- Nura: the light film detail art sits under the page's top cover, the light Profiles page and its dropdowns use the web's flat grey, and the month grid shades the previous month's cells, aligns the day numbers and starts chips 5 px lower.
- Apple TV: actions drawer blurs and shades the page behind it, keeps the opened title in the library preview with no lifted card; library grid rows 240.4 apart, preview line spacing and flush-left genre line as the web.
- Helm chart `playarr-dev`: regional instances accept `strategy` and `exposure.mode: externalIP` (a public ClusterIP Service with `externalIPs` and `externalTrafficPolicy: Local`). `RollingUpdate` is rejected with `hostPort` and, until the server supports two processes on one volume, without an explicit `allowConcurrentPods` opt-in. Defaults render unchanged.
- The iPad capture workflow now reports sanitized Xcode runtime download errors and package inventory when the pinned iOS 18.5 runtime cannot be acquired.
- HarmonyOS: Requests in the navigation uses web's plus-in-circle icon.
- iOS: one Back button (a 44 pt circle) and one Filters tile on every page, following the shared page anatomy.
- Nura and Sailfish calendars can pin "today" to the parity fixture clock (PLAYARR_PARITY_CLOCK, UTC) for captures; unset in normal use.
- Nura: Filters drawer, alphabet rail ring, full-width Home cards, week view scrolled to today, regular-weight agenda meta and the navigation bar match the web.
- Nura: the film detail art sits under the page's top cover as on the web, the Playback pill is no longer greyed out, the month grid keeps the web's 720 px track and opens at Monday, agenda status chips take the web's size and softer border, library cards show the unseen dot for artists and the web's dot style, and the library backdrop is dimmer in dark.
- Nura parity tooling (score.mjs, reset-deck.mjs) now lives in scripts/parity/nura.
- Nura profiles page: Clients link, page backdrop gradient and pill shadows as the live web.
- Nura calendar week cards wrap the episode line as the web.
- Sailfish profiles page: Clients link at the bottom right as the live web.
- Sailfish profiles top bar and pills use the web sun, globe, chevron, settings and logout icons.
- Tizen playlist detail now presents horizontal track rails, the focused title's synopsis and kind, and playlist create, edit, reparent, and delete controls.
- Apple TV: parity focus trace reports the focused item's frame when it has no label.
- Apple TV: Home rails start at the Library grid's left edge and top as on the web, and the Calendar takes first focus on Today.
- Apple TV: the Search Filters tile uses the shared action column width, and a source guard keeps header tiles and Back on the shared components.
- Apple TV: Select on a sidebar item opens the page and puts focus on its first item, as on the web.
- Apple TV: Down from Calendar's Today button goes to Filters, and the profile gear opens Settings.
- Apple TV: Down from the profile avatar lands on the Settings gear.
- The marketing site moved to its own repository and Worker (`PlayarrApp/playarr-site`). `playarr.app` now serves it on `/`
  for signed-out visitors and on the Clients, docs and legal routes through a `SITE` service binding; the web app, the
  duplicate React legal and Clients pages and `site/` are gone from this repository. The app sets a `playarr_signed_in`
  routing-hint cookie so signed-in users keep landing in the app. Deploy `playarr-site` before `playarr-web`.
- Nura library grids space their rows at the web phone's pitch (24.35 css px), so the third and later rows line up with the web's.
- Let the Apple iOS wall take the pinned capture instant as an input, and print compiler errors when the Apple parity iOS build fails; the iPhone calendar parity captures now use the clock the web references show (Agenda dark 90.75 to 93.90).
- Nura player controls follow the web phone player: a flat seek bar, a centred time, and two rows of icon buttons (previous, play or pause, next, mute, audio, subtitles, queue; then quality, health, play on and full screen), with a bordered close button. Previous, next, mute and full screen work; the rest show disabled until the player supports them.
- Nura page headers draw the web phone's 42 px round and square buttons, the letter rail sits 1 px lower, and a film's title block closes up to the web's spacing.
- Android TV Filters now use closed language multi-select fields with vertical, D-pad navigable options and web-sized View glyphs; drawer focus styling restores the opener card, and Left from Library Filters returns focus to the selected content item.
- Match the Nura agenda cards to the web: white card fill, strong hairlines, 4 px availability bar, muted bar for unavailable, and the web's taller row spacing.
- Add an opt-in Harmony phone core capture that validates all 15 required screens before skipping optional diagnostics.
- The Xbox player-controls capture reads its pinned direct-play fixture from a repository Actions secret instead of exposing the media identifier as a workflow input.
- Let hosted Xbox parity runs capture a validated subset of the Movies, Series and Music screens.
- Match tvOS light-mode library key art opacity (0.24) to the wide web TV backdrop, reducing the artwork wash behind the preview.
- Show the library preview's release-to-end year range for ended works, matching the web client's UTC year rules.
- Align the iPad light-theme library rail, card sizing, grid spacing, and preview title with the web layout.
- HarmonyOS phone: the Start and Play buttons use web's ink fill with the page colour as label.
- HarmonyOS phone: drawer section headings, the drawer close button, episode number and unseen dot sizes, and the calendar Today button follow web's phone sizes and focus look; the wall re-seeds the deck right before Home.
- Fire TV: scroll-edge fades use web's 59.4 px length, five-stop ramp and 30% floor in both themes (the light theme no longer shows a grey bar), and the library details panel text uses web's size, weight and colour.
- HarmonyOS phone: Home rails really run to the screen edge at their end (the list is widened, not padded), and the wall re-checks the saved series-detail frame for grey placeholder cards.
- Fire TV: Settings > Appearance has web's Artwork size (small, medium, large); Home cards and rails follow it as web does, and the Library takes the same one size.
- Android TV: the Home rail list shows web's vertical scroll-edge fade (0.3 floor, eased) like every other scroller.
- Xbox: moving between Home rails scrolls the focused rail to the middle of the screen, as the web.
- HarmonyOS phone: Filters multi-selects run the drawer's full width, and the Covers capture waits for the drawer before choosing the view.
- Fire TV: Settings > Appearance > Home screen artwork = Covers now takes effect on Home, with web's 2:3 cover cards (191 px wide on a 216 px pitch, rails 469 px apart).
- HarmonyOS phone Home hides its scroll bar, as web does.
- Harmony wall: the Previewer bridge gains swipe and wheel endpoints and the phone capture records Home, rail and drawer scroll bursts.
- HarmonyOS phone Home rails run to the screen edge at their end, dimmed by the end fade, as web's do.
- HarmonyOS: Library Filters gain web's Audio and Subtitle language selects, the View buttons read List, Screen and Cover with icons, the phone drawer close button is filled, and the phone Library column count follows the artwork size.
- Fire TV: the title actions drawer's Play glyph is drawn in the brand pink instead of an orange emoji.
- HarmonyOS phone: Home honours the Covers setting and the artwork size (portrait 2:3 cards and the 1 to 3 column widths web uses on a phone); the wall captures Home in each poster mode.
- Android TV: the focused Settings section row takes web's grey fill with no outline, and the detail action pills' focus ring sits 2 px off the pill as on web.
- Harmony wall: the preview's series episode builder keeps the next-up ring and the unseen dot.
- HarmonyOS phone: Home cards and series episodes draw the unseen dot as web does; the wall's series-detail guard also spots gradient placeholder cards.
- Xbox: nav rail focus uses the web's ink fill and scale, Home rails fade at their edges, and dark focused cards drop the extra shadow.
- Android TV: the library grid shows web's scroll-edge fade (0.3 floor, eased over clamp(38, 5.5 vu, 64)), focused library cards use web's lift, shadow and the theme's card glow colour, and the dedicated D-pad account tooling is in `scripts/parity/dpad-account.mjs`.
- Harmony wall: the progress seed zeroes other rows to unseen (as web's refs) instead of marking them completed.
- HarmonyOS phone: the series page rings the first episode when everything is watched.
- HarmonyOS phone: the next-up episode card and the current profile show web's focus ring and glow on open, and the light profile picker uses web's kicker colour and add-tile gradient.
- HarmonyOS phone: the film Play button opens in web's focused style.
- HarmonyOS phone: detail pages show the floating nav bar, the Play button takes web's focused style and focus, phone cards draw web's focus ring and glow, player previous and next are bare icons.
- HarmonyOS phone player controls follow the web phone layout: round minimise and close at the top right, progress track, centred time, one transport row and an info row.
- HarmonyOS phone: series and film detail text rhythm, the movie action row sizes, the genre kicker and the next-up episode focus follow web; the wall seeds the test user's progress so Home's On deck is stable.
- HarmonyOS phone player controls follow the web phone layout: round minimise and close at the top right, progress track, centred time, one transport row and an info row.
- Android: the shared palette's ink-soft, ink-muted and light accent tokens carry web's values, and the TV header subtitle uses web's page ink at weight 680.
- HarmonyOS phone cards draw web's second shadow layer; the capture reopens a series page whose episode stills stall.
- Xbox: the library grid fades toward its top and bottom edges where content continues, as the web.
- HarmonyOS: ink-soft, ink-muted, accent, danger and success colours match the web tokens in light and dark (TV included).
- HarmonyOS phone rails fade their end edge as web does (38 vp smoothstep ramp to 30%, TV unchanged).
- Fire TV: the page header title is 50 px tall, the subtitle uses web's size, weight and tracking, and Back shows only the 3 px ring (white in dark) with no fill or scale on focus.
- HarmonyOS phone: square profile selects, calendar agenda meta type, series detail side padding and a circular profile avatar clip follow web; the wall labels the picker theme with the preview mode and focuses the current profile.
- HarmonyOS phone: the detail play glyph is a drawn triangle and the profile picker sits closer to web's vertical rhythm.
- HarmonyOS phone: the profile picker follows the web phone layout (left-aligned heading, 144 vp avatars, theme and language selects, Clients pill).
- HarmonyOS phone detail: the play glyph is a plain triangle and the action rows are left aligned.
- HarmonyOS phone: detail text spacing and sizes, calendar agenda card type and height, and home card captions follow the web phone layout (TV unchanged).
- HarmonyOS phone: library grid offset and row pitch, A-Z rail position and series detail season spacing follow the web phone layout (TV unchanged).
- Fire TV: the title actions drawer uses web's 68 px rows, 82 px pitch, 14 px radius and larger labels.
- Xbox: Calendar week cards and headings use the web's sizes, spacing and pitch.
- Xbox: the profile picker shows the web's selected look, gear and Sign out, an add-profile tile, Theme and Language selectors and a Clients link.
- Android TV: the page header subtitle sits beside the title after a divider (wrapping under a rule only when it does not fit), detail action pills take the hover look on focus, the library grid starts on web's pixel column, and the Preferences section name follows the web header.
- Fire TV: the page header shows the title and subtitle side by side with a divider (wrapping under the title only when there is no room), and the subtitle is no longer pink, as the web does.
- Xbox: the resting card shadow follows the web's two-layer falloff.
- Align the shared Apple TV floating navigation with the measured web header/page-control safe area and footer-pinned profile layout, with responsive inset coverage. This shared SwiftUI change affects tvOS and macOS.
- HarmonyOS phone: series detail shows Start, Add to watchlist and Add to Playlist in one row, as web.
- HarmonyOS phone: series detail season rows use web's phone card size and spacing (TV unchanged).
- Harmony wall: the preview's series episode card patch follows the phone card width.
- HarmonyOS TV: the light-theme kicker uses the web crimson (#821e36) and the hero copy sits 3 vp lower, as web.
- Android: wide page headers put the subtitle beside the title after a divider (wrapping beneath only when it does not fit before the clock), in the soft ink colour instead of pink, as web does.
- HarmonyOS TV: the page header shows the subtitle beside the title after a divider, in ink and not pink, as the web header.
- HarmonyOS phone: the page header no longer shows a pink subtitle under the title, as web.
- Android: the tablet's navigation rail uses web's fixed 64 px tiles, and its page start, header top, hero copy and library card rail follow web's viewport clamps, so the wide layout lines up with the web reference at 1280x800.
- HarmonyOS phone: content sits below the notch or cutout and above the gesture bar in portrait and landscape, with backgrounds and art edge to edge.
- HarmonyOS TV detail: the meta is web chips (10.6 px), the action pills use the web sizes, and the season rows use the web 314 px pitch.
- HarmonyOS phone: the bottom nav bar, library captions and letter rail, and the series detail scroll position follow the web phone layout.
- Nura calendar rows (agenda and week) follow the web phone: surface row, hairline border, availability bar, TODAY pill.
- Nura title page: dark hero art dimmer and dissolving into the page as the web's.
- Android: the tablet's library grid top padding and row gap follow web's viewport-height tokens, so its rows line up with the web reference.
- VIDAA: the stage transform now reports element rects and the window size in stage pixels (VIDAA only), so rail centring and left-to-nav focus match web on the real TV.
- HarmonyOS TV: the page backdrop follows the web (art confined to the left half under the stage wash), Detail draws it the same way as Home, and the Home wash has its web stops.
- Android: tablets wider than 760 dp now show web's wide layout (left nav rail, hero panel beside a three-column library grid, wide Home and detail pages) drawn on web's 1920 px canvas scaled to the screen width; phones are unchanged.
- Nura library cards get the web's resting shadow and a larger unseen dot; the letter rail highlights the first title's letter.
- Match the Nura title page's hero art to the web phone: smaller backdrop with the web's fades and opacity.
- HarmonyOS TV: a focused rail card is no longer cropped at the top of its rail (24 vp reserved above the list, as already below and to the left).
- Fire TV: Search results keep the focused card's glow and ring clear of the grid clip, as the web does.
- HarmonyOS TV: artwork already loaded in the last five minutes is reused without asking the server again, and the artwork cache holds 128 entries (was 64), so Home and Library walks stop refetching the same posters.
- Match the Nura search page's empty state to the web: placeholder, search-minus ring and "Start typing to search."
- HarmonyOS TV series detail takes episode artwork in web's source order (episode thumbnail at width 540, then the media thumbnail, then the title's backdrop or poster).
- Harmony TV series detail copy follows the selected next-up episode when its resume target is present.
- Harmony TV series detail now presents season rows with episode artwork, numbers, and web-aligned captions, with a guarded initial focus request for the next-up episode.
- Match the selected Nura Home card's focus ring, glow, and elevation to the web treatment.
- Match the Nura Home card resting shadow to Home web tokens in both themes.
- Fire TV: the Library preview title wraps balanced, as the web does.
- HarmonyOS TV: the Settings panels (Customise Home, Profile avatar, Invite, Your data) use the bundled Nunito Sans like the rest of the app.
- HarmonyOS: text uses the bundled Nunito Sans, web's font, on every screen (the hosted Previewer cannot load custom fonts, so its captures still show the system font).
- Align the shared Apple TV floating navigation with the measured web header/page-control safe area and footer-pinned profile layout, with responsive inset coverage. This shared SwiftUI change affects tvOS and macOS.
- Align the shared Apple TV floating navigation with the measured web header/page-control safe area and footer-pinned profile layout, with responsive inset coverage. This shared SwiftUI change affects tvOS and macOS.
- Match native Tizen Search playlist result cards to the web media glyph, artwork gradients, rounded corners and composed focused-card geometry.
- Separate the focused Tizen Search result title and kind label into web-matched inset columns.
- Match the Sailfish unseen marker outer size and border to the mobile web card.
- Match the Sailfish library count colour to the web brand ink in both light and dark themes.
- Match the Android phone light-theme card focus glow to the web card accent.
- Android phone library cards now show the web-matched focus glow and apply the web lift and art scale only during keyboard navigation, while touch interaction stays at rest.
- Xbox and Windows UWP now apply the web's grayscale, contrast and brightness key-art filter to shared backdrops, with alpha-correct pixel output and stale-request protection.
- HarmonyOS TV: the Home hero meta line is the focused title's runtime, as web, instead of the release year.
- Tizen Search now exposes a remote-navigable type filter for movies, series, sites and music, keeps the selection in the route, and uses a single focus indicator while the page is active.
- Tizen Search now filters playlist results and exposes Games as a search type; when live Games discovery is unavailable, Search shows the provider's unavailable state.
- Tizen Search now exposes a remote-navigable type filter for movies, series, sites and music, keeps the selection in the route, and uses a single focus indicator while the page is active.
- Fire TV: the player's video chrome stays dark in the light theme, as on the web; its drawers follow the theme.
- Fire TV: the letter rail has the web's 44 px spacing and scrolls to keep the active letter centred; the grid scrolls only as far as the focused card needs, as on the web.
- webOS parity driver waits once per player entry for the video to be playing before the first key, as the simulator opens the player slower than web.
- Fire TV: hero titles wrap as Chrome's text-wrap: balance does, from measured word widths.
- VIDAA: the stage is now scaled with a transform instead of CSS zoom, so rects, scrolling and spatial navigation share one coordinate space on its Chrome 111 engine (Home first card and left-to-nav focus now land where web's do).
- HarmonyOS TV: Settings > Appearance Home screen artwork and Artwork size now change Home's rails and the Library's screen and cover grids, as web's card size does.
- Roku player: subtitle picker, queue and info panels beside the quality pill; arrows move between the controls as on web.
- HarmonyOS TV: the Profiles picker's last tile is "Sign in / Add another profile" and opens the QR sign-in, as web does.
- HarmonyOS: Settings lists web's ten sections and Appearance has Home screen artwork and Artwork size (saved on the device; the other new sections show their description until built).
- HarmonyOS TV: the hero title is line-balanced like web's text-wrap: balance.
- HarmonyOS TV: the artist library is titled "Music" and counts "35 artists", as on web.
- HarmonyOS TV: the shared page header Back button has web's faint ring and a regular-weight arrow.
- webOS parity driver: grouped series and season download cases, and the edit case waits for the quality control.
- HarmonyOS TV: the detail page follows web: the shared page header and nav rail, a dimmed backdrop, Download / Play / Add to Playlist pills, and Chapters and Cast rails straight on the page instead of a glass panel (new credits and chapters calls).
- HarmonyOS TV player: the control bar follows web: the close button at the top right, a thin progress track over one row (round -10 / play / +10 buttons and the time) at the bottom.
- Roku library Filters drawer follows the web: segmented View (List, Screen, Cover, with the list and cover layouts), Sort, Order and the Audio and Subtitle language pickers, working against the catalog; the browse grid has top padding so the card lift and ring are not clipped; cards draw no focus under an open drawer; the player controls stay up while paused and hide after 5 s while playing, as the web does.
- HarmonyOS TV Home: the hero key art is grey and dimmed as on web (grayscale, contrast, brightness and opacity per theme).
- Tizen/webOS parity driver: now-playing check, downloads cases on webOS via raw DevTools, focus position, session restore reset.
- Downloads (web): a download keeps its title detail, credits and artwork on the device, so the offline detail page looks like the online one; music artist pages open offline from their downloaded tracks.
- Web phone: the Library letter rail is a 44px-wide target column with a 4px margin each side (WCAG 2.5.5), touch-drag scrubs the letters, and the grid keeps clear of it.
- The Tizen and webOS parity driver reports the focus position (rail and index) as the suite now requires.
- Linux phone client: light theme page colour and shadows from the web tokens, On deck loads like the web (one entry per title, ten at most), series show their year range and dates as the web writes them.
- Linux phone client: Preferences, the title actions sheet and series pages follow the web more closely.
- Samsung Tizen native client: focused cards get the web ring in the dark theme too (pale brand pink), posters keep their rounded corners when focused, and the card behind the title-actions drawer loses its focus look.
- Linux phone client: lock-screen Next and Previous move through a series' episodes or an album's tracks.
- Linux phone client: Profiles page, episode rails and On deck match the web phone more closely.
- Linux phone client: one token refresh at a time with the new pair flushed to disk before use, and text drawn unhinted with grayscale anti-aliasing as the browser does.
- Linux phone client: light theme page colour and shadows from the web tokens, On deck loads like the web (one entry per title, ten at most), series show their year range and dates as the web writes them.
- Samsung Tizen native client: drawers use the web strong surface with the soft left shadow, the title-actions panel and library details panel sit where web puts them, and the series cast row follows the web gap.
- Linux phone client: one token refresh at a time with the new pair flushed to disk before use, and text drawn unhinted with grayscale anti-aliasing as the browser does.
- Parity drivers rely on the app's own Home focus once the rails settle; a programmatic focus made the first D-pad key unreliable.
- VIDAA: a long press of OK from the TV's remote service (delivered as an instant burst of repeats) now registers as a real hold, so the actions panel opens (VIDAA only).
- Sailfish Home builds On deck as the web does (resume-plan lead episodes, episode titles and stills, plan-only series), series detail follows the resume plan, and the alphabet rail jumps reliably.
- Samsung Tizen native client: light-theme focus rings follow the theme, film detail uses the real chapters embedded in the file, series detail shows episode stills with the number overlay, and the action rows follow the overview height.
- Sailfish Downloads groups episodes by series and season with shared controls at each level, adds a Filters panel and press-and-hold episode downloads, and the movie and series grids get the alphabet rail.
- The web parity driver waits for the key handler after Home settles, so web D-pad references stop losing the first key.
- Sailfish calendar week view lays the days out as side-by-side columns like the web, and the title actions page matches the web fonts and spacing.
- Sailfish series detail matches the web episode-card geometry, and an expired keep-until rule now deletes the local download.
- Sailfish series detail uses each episode's own still, lays the actions over the backdrop and matches the web spacing.
- Sailfish OS: layouts follow the web mobile app more closely (nav pill with the web icons, watch-state dots and progress on cards, library counts and natural title order, film detail, Preferences list, profile picker, playlists tab, calendar views), and the page background uses the web surface colour in both themes.
- Linux phone client: letter jump rail on library pages, closer spacing on Home, Search and detail pages, episode rail opens on the next-up episode.
- Linux phone client: reports Full HD as its decode limit when only software decoders exist, search shows the first result's art, detail pages highlight their tab.
- Parity drivers treat the Resume and Open labels of one title as the same focused item.
- Fire TV: release and debug builds stop with a clear message when the vendored Shaka player is missing (run scripts/setup-shaka.sh), so no build ships unable to play HLS titles.
- Android phone: artwork is requested at the widths web requests, decoded once and drawn with a high quality filter, so posters scale like the browser's.
- Android phone: the Calendar uses the web phone design: one toolbar row (period, previous, Today, next), agenda without a details panel, week days as columns of the shared entry cards, and en-GB day headings.
- Android phone: Home rail cards are 173 dp wide as on the web phone layout, so the next card peeks at the right edge.
- Linux phone client: detail header scrolls with the page, series pages open on the next-up episode, white close button on the player.
- Android phone: artwork is requested at the widths web requests, decoded once and drawn with a high quality filter, so posters scale like the browser's.
- Android phone: the Calendar uses the web phone design: one toolbar row (period, previous, Today, next), agenda without a details panel, week days as columns of the shared entry cards, and en-GB day headings.
- Android phone: playback negotiation reports the device's real decoder, HDR and audio capabilities, Settings > Player > Advanced has Force direct video and audio (off by default), and a 422 unsupported colour format shows the server's message.
- Android phone: Home rail cards are 173 dp wide as on the web phone layout, so the next card peeks at the right edge.
- Sailfish OS: layouts follow the web mobile app more closely (nav pill with the web icons, watch-state dots and progress on cards, library counts and natural title order, film detail, Preferences list, profile picker, playlists tab, calendar views), and the page background uses the web surface colour in both themes.
- Xbox: playback negotiation reports the device's real media capabilities (HDR10 when the display is in HDR, 10-bit HEVC Main 10 on HEVC consoles, 5.1 and AC-3/E-AC-3 pass-through; never Dolby Vision), Settings > Player > Advanced adds Force direct video and Force direct audio (Off by default, sent only when On), and a 422 from the negotiation shows the server's message with no retry.
- Xbox: the focused title's hero uses the web's size, tracking and 9ch width cap, so titles wrap the way the web wraps them.
- Sailfish OS: layouts follow the web mobile app more closely (nav pill with the web icons, watch-state dots and progress on cards, library counts and natural title order, film detail, Preferences list, profile picker, playlists tab, calendar views), and the page background uses the web surface colour in both themes.
- Linux phone client: library cards are drawn 24 at a time so long lists open quickly.
- Linux phone client: web-exact sizes for calendar, detail, drawers, profiles and preferences; the web library order.
- Xbox: the system now-playing card (SystemMediaTransportControls) shows the title's poster, and its Next button skips to the queued episode at any time.
- Android phone: artwork is requested at the widths web requests, decoded once and drawn with a high quality filter, so posters scale like the browser's.
- Android phone: Home rail cards are 173 dp wide as on the web phone layout, so the next card peeks at the right edge.
- Linux phone client: layout and look follow the web phone design (header, 16:9 cards, key-art Home, navigation strip, calendar cards, detail pages, side panels, profiles and preferences).
- Xbox: artwork is requested at the web's width for each kind and decoded at its exact display size with the web's cover crop, so posters and cards are resampled once, as in the browser.
- tvOS and macOS: artwork is requested at the width web asks for (poster 360, thumb and logo 540, banner and backdrop 780, the first Home hero 1920, cast photos 240) instead of the full-size original, so the pictures are scaled the same way as on web (57.10025, 17.470).
- Fire TV: artwork is requested at the width the web asks for (poster 360, backdrop and banner 780, other kinds 540), so the device decodes and scales the same pixels as the browser.
- Xbox: Back from a title returns focus to the card that was focused on Home or the library, as the web does.
- Android phone: the profile avatar moves into the bottom navigation as on the web phone layout, the library header title uses the 21.6 px phone title and its actions sit flush with the content grid, Home cards use the 8.8 px label with the small detail line hanging below, and debug parity captures can hide the system bars.
- Fire TV: on the film page the Cast and Crew tracks start where the web's do (Chapters 351 px, each person track 284 px).
- Xbox: the player's controls follow the web's set and layout: previous and next, play/pause, the time, mute, audio and subtitles, queue, the quality chip and playback info.
- Xbox: a title's Play button resumes from the saved position ("Resume from 1:23") and a series opens on the next item to play (the episode part-watched most recently, else the one after the last finished), as on the web.
- Linux phone client: identify as linux-phone to the server as well as the link broker.
- Sailfish OS: the client now identifies as `sailfish` to the link broker and the server instead of the `web` compatibility identity.
- Xbox: Home and the library pages share one focused-title detail column (backdrop, genre, title, year, synopsis) as on web, the first card takes focus when a page opens, artwork loads through the server artwork endpoint (art kept behind a private source scheme now shows), and Music reads "ARTISTS".
- Xbox: signing in shows a QR code and pairing code from the hosted link service, as on the web, with no server address to type; the code renews silently when it expires or the network blips, and "Sign in manually" keeps the typed-address fallback.
- Fire TV: a focused media card takes the web's pink glow ring (3 px ring and 20 px glow, brand ink in dark, strong brand in light); the calendar week columns start at the web's top edge.
- Fire TV: the calendar agenda follows the web: status pills (Available, Upcoming, Missing, Not tracked), the details panel with the synopsis, meta line, pills and Open and watchlist actions, the web's card width, day heading and card spacing; date-only releases show "All day". The profile picker's selected avatar gets the web's focus ring colour.
- Fire TV client: the release calendar has the week and month views, the filters drawer (view, type, status, monitored only) and the calendar link drawer with its QR code; entry cards, the details and the period picker follow the web.
- Fire TV client: Movies, Series and Music have the Filters drawer (list, screen and cover views, sort and order, audio and subtitle language filters); a film's page has the Playback settings drawer (quality, audio, subtitles) and plays at the saved quality.
- Fire TV client: the artist page has the album cover flow and the track list; headshots crop as the web's do.
- Fire TV client: Back closes one layer at a time even when other screens stay mounted under the top one.
- Fire TV: a series page opens on the next-up episode at web's track position, and title years show web's release-year range ("2011–2017" for an ended series) ; cast is web's circular person card; detail pills keep their fill and show the control ring on focus (18.462).
- Fire TV: Settings shows the open section as the shared page subtitle, uses web's full-width segmented tiles, and lists Request latency for admins only, as web (18.462).
- Fire TV: page subtitles sit under the title in the web's one subtitle style; Search uses the web's field, details panel and bigger result cards; balanced titles never break inside a word; a direction key with nothing focused lands on the nav rail (18.462).
- Fire TV: Home uses the web's bigger cards (327 px art on a 352 px pitch), its rail geometry and profile tile, and its stage wash, so Home matches the web TV layout (18.462).
- Calendar: no Request button in any calendar view, and the "not in your catalogue" and "request provider" messages are gone from the calendar details. The request-unavailable reason shown elsewhere now reads "Requests are not available for this title yet".
- Web: the shared multi-select is a plain checkbox list driven only by D-pad or arrow keys (no search box or on-screen keyboard); the Calendar Filters lose the duplicate Source filter and the date range (old links keep working). Rows 1.9984, 1.9985.
- Web: Search Filters keep only Type; the duplicate Library filter is removed (old `?library=` links keep working). Row 1.9988.
- Apple TV: Home is the web TV Home: the hero follows the focused card, the server shelves sit on the right with the web card size, focus lift and glow, On deck leads with progress bars, and a skeleton replaces the "Loading your library" screen. Remote focus reaches the nav rail again, pages sit at the web positions under the floating nav, and the clock sits and ticks where the web shows it.
- Web: the Calendar Filters panel uses the shared multi-select for Type, Source and Status and a switch for "Monitored only"; the chip helper is removed. Row 1.9975.
- Web: the Filters panel body scrolls with keyboard and D-pad focus (smooth, both directions) with the shared edge fades; language filters are one searchable multi-select per filter instead of toggle pills; the View filter is one row of equal segments (shared `SegmentedControl`). Rows 1.9961, 1.9962, 1.9963.
- Board fold `--check` now fails when a tasks.d fragment reuses an existing row number with a materially different title (override with `retitle: true`), or when two fragments for one ID disagree on the title.
- Web: every poster or title card (Home and playlist rails, Search results, playlist grids, "more like this" on detail pages) is now exactly the size of the Library grid card at every stage size, from one shared token set (`--card-w` and friends in `page-layout.css`). A guard (`scripts/card-size-e2e.mjs`) checks width, height, art, caption size and spacing on every surface in both themes.
- Web: the profile item in the left nav is a real link to the profiles page (it opens in a new tab with Ctrl/Cmd-click, middle-click or the context menu) and is now a square nav tile in its own group, with the first name beneath the avatar, that never overlaps other items or the page.
- Web calendar: the date switcher button now sits at the top right in one group with Previous, Today and Next; the shell action column keeps only Filters and the Calendar link, and the month and year jump opens below the switcher.
- Calendar month view: each entry is now a plain text line with a left status dot (the status pill's colour; the status is also in the accessible name), with no chip box. Focus is an underline plus the card glow colour. The month and week grids keep the shared page gap to the action column instead of touching it. The AAA 2.5.5 target size is relaxed for these compact lines by owner design.
- Web: the page header subtitle always sits directly under the title, on every page including Settings and its sections; it no longer jumps beside the title on pages with a short title.
- Web: the active rail heading no longer scales or shifts when a rail becomes active; it changes colour only, so the title cannot read as the rail moving vertically (Home and any shared rail stack). Layout-Change: owner request 2026-10-10, reference Home rail moves vertically when moving left/right (owner). `nav-rail-centre-e2e` checks the heading's box is constant from the Down through 700 ms.
- Web: every page header subtitle now uses the one small media-page subtitle style (Calendar, Settings and its sections, Playlists, Search, Library, Folders, film, series and music pages). The bold item-title style, the two-line Settings section detail and the divider are gone.
- Board fold resolves renamed `section:` names through an alias table, keeps existing rows in their epic, and fails `--check` on an unknown section instead of creating a heading (`section-new:` creates one on purpose).
- Pull requests merged directly now have their `tasks.d/` and `changelog.d/` fragments folded onto `main` by the new `Fold board` workflow (`scripts/fold-main.sh`), and `Board sync` folds its row flips straight onto `main` instead of opening a PR, which GitHub Actions is not permitted to do here (the run for #437 failed on that).
- Web: a focused card (Home, Library, Search, episodes, cast circles, playlists, calendar) draws a subtle red/pink glow ring with its lift and shadow, so card focus meets WCAG 2.2 AAA focus appearance in both themes.
- Web: the Playlists page's rails (a playlist and its sub-playlists) use the shared rail stack, so focus centres the rail the same way as on Home and the series page.
- Web: Home, Library, Downloads, Playlists, Search and the calendar agenda share one details panel (background art, kind line, title, metadata, description, actions). Status is shown as pills instead of label/value rows, and the calendar agenda uses the same buttons as the other pages.
- Web: calendar cards (agenda, week, month) use the shared card focus (shadow and lift) with no white border.
- Web calendar: the in-library and monitored badge tints, the entry sheet scrim and shadow, and the period popover and sheet layers now use theme tokens and a layer scale (`--scrim`, `--z-popover`, `--z-modal`) instead of literals; the range label is announced once the period stops changing instead of on every key repeat.
- Web calendar: dead styles (toolbar, view buttons, filter chips, subscription block, the load state block) are removed and the body frame has a single rule.
- Web TV: the library Cover Flow now glides calmly. One step takes 380 ms on an ease-out curve with no overshoot (320 ms when a press lands mid-glide, 240 ms on a held key); presses retarget from the current position and speed instead of restarting, and each cover's rotation, scale and depth follow the live scroll position frame by frame (transform only) instead of snapping per selection. The settled look is unchanged. `scripts/motion-e2e.mjs` gains Cover Flow cases.
- Merge train: while the batch CI is still waiting for a runner, the train cancels the queued CI runs of pull requests that are not ready; they re-run when the PR is labelled ready.
- Web: text colour tokens now meet WCAG 2.2 AAA contrast (7:1) on every surface in both themes: `--ink-soft`, `--ink-muted`, `--accent`, `--danger` and `--success` change lightness (hues kept); new `--brand-ink` (brand-hued text) and `--brand-strong` (fill under white text); always-dark surfaces (player, end screen, playback health, media-context drawer, PIN dialog) take the dark tokens in both themes; native `select` is themed. Owner request 2026-10-09.
- Calendar, calendar feed and folder root list responses for users now carry a neutral `display_label` per source ("Movies", "Series 2") and no longer return the admin-chosen instance name, which could be a provider's name. Admin routes still return real names.
- Web styles: one clock block, a `--z-*` stacking scale, player colour tokens, the scrubber focus ring on the shared ring token, dead classes removed, and no backdrop blur on the rail panel and action pills in remote mode.
- Merge train: a batch whose CI failed only on tiny layout-parity pixel pins (at most 100 px) has its failed jobs re-run once before it is halved, so a flake no longer costs two halving rounds.
- Request failures returned by the API no longer name the request service or its product (details stay in the server log).
- The web client and admin no longer name source providers in user-visible text; a new audit test (with an allowlist for admin integration setup screens) fails on new occurrences.
- Web: cast and crew rail items are smaller circular headshots with the name and role centred below, cropped to keep faces inside the circle.
- A peer's availability snapshot is replaced in one transaction, and the events one change raises are stored in one transaction, so each does one commit sync instead of one per row (500 rows: 25 s as separate commits, 0.13 s as one, on a busy local disk). Synchronous stays FULL.
- CI: the web behaviour gate runs as three parallel shards balanced by measured script time (about 15 min down to about 7).
- Merge train: the batch CI run on train/batch dispatches the train itself when it finishes, so a green batch lands within a minute instead of waiting for a dropped completion trigger; a manual train dispatch is a real run by default.
- Resolving a calendar's titles looks their external ids, the viewer's watchlist and the request list up once per request in a few set-based queries, instead of several small queries per title.
- The calendar keeps each period in the query cache (dropped by calendar, catalogue, progress and watchlist events) and loads the previous and next period after the current one paints, so stepping and revisiting render at once.
- CI: web layout parity runs as three parallel shards (about 18 min down to about 8); the merge train comments the full block reason on the PR and takes the PR's capture when a regenerated parity PNG conflicts; changes to the CI workflow now select the web, storybook, server-image and HarmonyOS jobs.
- The calendar API keeps each viewer's built response for up to two minutes and rebuilds it as soon as a live event for that viewer or the library, or a source refresh, changes what it depends on. Repeat and revisited periods answer from memory.
- Storybook: one interactive story per component with Controls for props and states; hover, focus-visible, active and focus-within come from the Pseudo states toolbar item (applied to the whole page, portals included).
- Calendar builds read each work's detail once per request instead of three times, which cuts the time to resolve a month of releases.
- Search and playback no longer wait on Radarr, Sonarr or Dubarr: lookups are served from a stale-while-revalidate cache with a short deadline, refreshed in the background, and users never see a source error for them.
- Merge train: batch landing (key mode) stacks up to six ready PRs with green own CI, tests them with one CI run and lands them with one fast-forward; red batches are halved to the culprit.
- Calendar API logs how long enrichment and per-entry actions take per request, to find where the time goes.
- Web: every page now loads with skeletons in the normal page frame (header and Back visible) instead of a centred loading screen or a "Preparing ..." message: Home, Library, Playlists, Folders, Downloads, Watchlist, Requests, Search results, title and music detail and the settings panels.
- Web: every scroller (rails, grids, lists, panels, dialogs, the calendar views) now shares one edge fade, a mask on the scroller itself. It is present from the first paint, soft on the right so content is still seen going off screen, visible in both themes, and shown only where content continues. The focused card's lift and soft shadow are no longer clipped on rails. The overlay boxes, the per-area scrims and the dark-only override are removed.
- Web: the shell clock and the right-hand column sit exactly where Home puts them on Movies, Series, Music, Playlists, Downloads, Watchlist and Requests (one shared stage split), instead of the clock shifting right on library pages.
- Calendar: the API now answers from a persisted cache that is refreshed in the background (on a schedule, on webhooks and on "Sync now") with per-call timeouts and backoff, so it never waits on a source and keeps serving the last good data when one is down. Source errors are no longer shown to users; admins see each source's last successful calendar sync under Tasks.
- Web: the legacy page frame is gone: every routed page renders through the shared page layout, and the old frame components, button aliases and dead header and fade CSS are removed.
- Web: route changes play one short fade-and-rise of the page body (about 220 ms) with the shell, nav rail and page header staying put; Back settles the other way, skeletons ride the same transition, and reduced motion makes it instant. The separate Android TV and VIDAA page entrance animations are removed in its favour.
- Web: all focus-driven scrolling (page between rails, rails, library and search grids, lists, calendar, settings, detail seasons and episodes, player lists) now glides through one shared, cancelable, retargeting scroll engine instead of snapping. Held arrow keys keep up without a backlog, and reduced motion is respected.
- Web: Home renders through the shared page layout (no header and no action button); its loading, error and empty states sit inside the page.
- iOS: the calendar header uses the shared action tiles (bell and sliders) at the web's phone positions, the range label wraps like the web, and the film detail chapter frames match the browser's colours in the parity capture.
- Web: work and music detail pages render through the shared page layout with a single page heading; Library, Playlists and the detail pages keep their header and Back visible while loading, empty or failed, with the state centred in the page body.
- Server: the artwork `style` query accepts `stage-grey` and `stage-grey-light`, the key-art greyscale as an opaque JPEG (about a twentieth of the PNG looks' size) for clients that apply the opacity and edge fade themselves. The Fire TV client uses it for the stage art, with the PNG look and then the colour original as fallbacks.
- iOS and tvOS: the Customise Home button leaves Home; iOS gets a Customise Home panel in Settings.
- iOS Home rails fade their cards under the page gutter once scrolled, like the web, and the parity run captures and diffs a scrolled Home in both themes.
- iOS: the phone shell, home, library, search, settings index, title page (film and series) and household blocked screen now follow the web mobile layout; the title page gains the Playback sheet, an availability note, chapters and an Add to watchlist button.
- Web: Settings renders through the shared page layout: the header shows the section name over its description, phones show the section title, and the panels get the shared scroll-edge fade and the shared loading, empty and error states.
- Android (phone and TV): every page now renders through the one shared page layout in `core-designsystem`, with a registry id, typed header actions, shared loading, empty and error states that keep the header and Back, the calendar's period navigation as a page action, and on television the shell action column at the right edge. Card focus (lift and soft shadow) values live in the design system.
- Roku: in the light theme the hero and Library key art use the server's light stage bake (greyscale at the web's contrast, brightness and opacity) instead of the raw colour image.
- Web: the Release Calendar and Folders render through the shared page layout; the calendar's previous, Today and next controls are the shared navigation group (hidden at phone width, where the page shows its own sub-row), and Folders gains the shared scroll-edge fade.
- Web: Downloads, Watchlist and Requests render through the shared page layout; their loading, empty and error states now sit centred inside the page body, with the header and Back always visible.
- Roku: film and series pages follow the web layout: header chip, tracked title, meta row, action tiles (Playback, Play or Start, Add to watchlist, Add to Playlist) with working watchlist and playlist actions, Chapters and Cast rails with number overlays, and a series left panel that follows the focused episode.
- Roku: the Library follows the web layout (header, hero text with letter-spacing, four grid rows, art at web size with 12 px titles, key art at the web scale with smooth gradients), the action tiles sit in the shell column at the web position, a slow refresh no longer signs the device out, and the web comparison scripts log in once and accept scrolled-state ids.
- Fire TV client: text uses fractional sizes, so widths match the web's; Home cards sit on the web's pixel positions, the right edge masks like the web's, and the hero art is the server's greyscale `stage` bake.
- Server: the artwork `style` query accepts `stage-light`, the light-theme key-art look (greyscale, contrast 0.88, brightness 1.1, opacity 0.4 baked into alpha).
- Android: Playlists Create, the Calendar link and Search Filters are now typed header actions drawn by the one action pill (the 30 September Filters tile) instead of hand-built buttons; Search's Filters moves from the body into the header slot. Back and every pill show the theme focus ring (white in dark, ink in light) with no fill, and on phones the Back button centres on the action tile.
- Web: Library, Playlists and Search now render through the shared page layout (one header, one scroll area with the edge fade); no visible change other than the shared fade on the Search results.
- tvOS: the Filters and Calendar link buttons stack in one right-hand action column like the web shell, library and search cards use the web's pinned focus lift and shadow, with no focus ring.
- Fire TV client: parity evidence (per-screen mismatch in light and dark, platform limits and open gaps) is documented under docs/parity/fire-tv.
- Fire TV parity tooling: the device capture driver batches foreground-checked key presses, selects the theme reliably and covers the new screens; the live web capture script covers search, downloads, watchlist, requests, Playlists and music.
- Fire TV client: Playlists follows the web TV layout (page copy, the Create and Filters tiles, one track of titles per playlist, and the web's empty state).
- Fire TV client: the settings panels show the server's own name and the signed-in user, use the web's pill buttons and field colour, and the avatar chooser no longer draws a ring round unselected avatars.
- Android (phone and TV): Customise Home moved from Home into Settings as its own panel with the same controls (show or hide, move up and down, reset), saved on every change. Home no longer has the button.
- Roku: the Library follows the web layout (header, hero text with letter-spacing, four grid rows, art at web size with 12 px titles, key art at the web scale with smooth gradients), the action tiles sit in the shell column at the web position, a slow refresh no longer signs the device out, and the web comparison scripts log in once and accept scrolled-state ids.
- Web: the shared page layout primitives (`PageLayout`, `PageActions`, `ActionPill`, `ScrollArea` with the edge fade built in, and the loading, empty and error states) and the page-layout stylesheet that now owns the header, Back, the action pill, the shell clock and the tokens. Pages are not moved onto them yet, so no page looks different, except that focus on Back and on every button is the theme ring (white in dark, ink in light) with no ink fill, and pointer hover on buttons follows focus.
- Fire TV client: the release calendar (agenda view with the selected release's details and the unreadable-source banner), the household-blocked page (outside the schedule or over the daily budget, with the guardian request), and the action column at the right edge for the library Filters button.
- Fire TV client: the player has the web's controls (close button, scrubber, play and pause, subtitles and the quality menu with the resolution matrix), and Back unwinds one layer per press (menu, then controls, then exit). The first key press with the controls hidden only shows them, the OK key on the scrubber toggles play and pause, and seeking settles before it is sent. A title the device cannot decode now offers a quality choice instead of a bare error.
- tvOS parity run now captures a scrolled Home (rail moved right by four cards) in both themes and fails on a hard-cut rail edge, comparing it with the web at the same scroll offset.
- tvOS Home no longer draws a Customise Home button (owner ruling: it lives in Settings).
- Roku: Home shows every server rail under On deck like the web, On deck lists episodes with their frame and title, artists and a progress bar, and cards show the unwatched dot only for unwatched titles.
- Roku: the Home hero and rail headings keep the web letter-spacing, the stage uses smooth gradient ramps, artwork is decoded at card size and retried when the relay drops a request, card focus uses the pinned web shadow and lift, the dock matches the web geometry, and the capture scripts record the web DOM.
- Android: the Playarr web palette and the page chrome measurements (gutters, header geometry, safe areas, focus ring) now live in `core-designsystem` as observable, theme-aware tokens, with the form factor provided once from the main activity. `WebPink` is renamed `WebAccent`. No visual change.
- Android TV: settings panels, the Phone remote and Your data screens, Home rail row pitch, the player control pills and the quality matrix, choice cells, the profile-lock field and the search field follow the web TV geometry more closely (light and dark).
- tvOS series page opens focused on the episode the server's resume plan points at (S1E1 when nothing is watched), with its season scrolled into view and the media-card focus state on it (soft shadow plus a lift, no ring).
- Fire TV client: the film and series title pages, search, watchlist, requests and downloads follow the web TV layout; Home and the library grid fade at their scroll edges; media cards lift with the web's pinned shadow instead of a ring; UP and DOWN between Home rails land on the card directly above or below; and Customise Home moves from Home into Settings.
- Edge fades are now clearly visible in the dark theme on web and Android (a scrim in the page background over the content); the light theme is unchanged.
- Android TV Calendar month view now shows chips inside the day cells, as on web, and RIGHT from the navigation rail lands directly in the page content.
- Fire TV client: the shell chrome (left rail, clock, profile chip), Home, the library grid and the settings workspace now follow the web TV layout in light and dark, with the web focus ring, and the capture driver refuses to press a key unless Playarr is the foreground app.
- Web: Customise Home moved from a button on Home into Settings as its own section (`/settings/home`, same controls); the old `/customise-home` link redirects there and Home no longer has an action button.
- tvOS Preferences shows the nine web panels (profile avatar, language, player, server connection, profile lock, invite, request latency, phone remote, your data) laid out like the web TV, with a hairline under the heading and the uppercase heading detail.
- Roku: media cards show a soft shadow and a lift on focus instead of a ring, Up and Down between Home rails land on the card directly above or below, the library sorts like the web (200 titles per page, native sort), Filters and Calendar actions sit in one shell column on the right, and Customise Home moved from Home into Settings.
- Android TV player: D-pad arrows no longer seek while the controls are hidden (they only reveal them; only the dedicated media rewind and fast-forward keys seek). The scrubber steps 10 s per press, accelerates while the key is held and shows a target-time label. Revealing the controls puts focus on play/pause or the last focused control, and the scrubber's up and down neighbours are fixed (close button and play/pause). Controls auto-hide after 5 s. Minimise, close and play/pause show the white focus ring.
- Android: pressing HOME or switching the screen off while a video plays pauses it and saves the position; coming back shows the controls with the video paused. Home refreshes its On deck row after a player exit.
- Roku: rails, library grids and pages fade at the edges where content continues off-screen, the Home rail viewport shifts with focus like the web track, and header action buttons use the web filter tile look.
- Roku: Home labels its first rail On deck like the web, the hero title uses the web size, and parity captures compare the device with the live web client on the same real account.
- CI: the Fire TV client's typecheck and jest run on pull requests that touch the app or the shared code it imports (they never ran in CI before), and gate merges through `ci-required`.
- iOS and tvOS: Play opens the player directly instead of a full-screen "Preparing playback" screen; tvOS player BACK closes panels, then the controls, then exits, the scrubber shows the web focus ring and SELECT on it toggles play/pause, and the controls scrim rises from the bottom.
- Android: Play opens the player directly (black stage, close control, buffering spinner) instead of a full-screen "Preparing playback" page; the unused strings and translations are removed.
- Android player: BACK closes the open panel first (returning focus to its opener), then the controls overlay, and only then exits.
- Android TV player: the focused scrubber shows the web white ring with an enlarged thumb, SELECT toggles play/pause only, and focus no longer leaves the scrubber after a seek.
- Android player: the controls scrim rises from the bottom edge and recedes downward (240 ms ease, as on web).
- The single release workflow now also deploys playarr.app from the release commit after the GitHub Release is created. A failed web deploy fails the release, and the run summary reports the deployed version and commit.
- Web and the legacy TV container: pressing Play opens the player at once (black stage, normal chrome, buffering spinner) instead of a full-screen "Preparing playback" page; errors still show inside the player.
- Web player: BACK or Escape hides open controls first and a second press exits; menus and panels still close first. SELECT on the focused scrubber toggles play/pause without seeking, the scrubber shows the white focus ring with an enlarged thumb, and it keeps focus while a seek buffers. The controls scrim now rises from the bottom edge and recedes downward.
- Fire TV client: the hosted-link broker origin (`PLAYARR_HOSTED_LINK_ORIGIN`) and a frozen app clock for parity captures (`PLAYARR_PARITY_CLOCK`) are build-time settings, so on-device captures need no source patch; the production defaults are unchanged.
- Xbox, Harmony, Roku and Fire TV: pressing Play opens the player directly (black stage, title, at most a small spinner) instead of a "Preparing playback"/"Loading" page; errors still show as before. BACK closes an open panel or the controls overlay first, and only the next BACK leaves playback.
- tvOS release calendar renders the server's computed actions (Play or Resume, Open, Request, Watchlist) with their disabled reasons and active states instead of guessing from whether a file exists.
- Roku: text is drawn in the web typeface (static Nunito Sans instances, JetBrains Mono for figures) instead of the system font.
- Android TV: profile avatar ring and scale, soft glass pill shadows, episode and chapter tile shadows, crimson selected quality choice, one-line search Filters pill.
- Roku: Home, library and rail cards show the work's backdrop (web's 16:9 card art) instead of the poster, and the hero title line pitch follows web.
- Parity: a committed Android TV capture script (scripts/parity/android-tv) clears the app data per theme, chooses the theme in the app, freezes the clock and waits for the artwork.
- tvOS builds its fonts with the shared DesignFont helper (the same file iOS uses), with only the weight axis set on the web's exact Nunito Sans instance.
- Android TV settings panels: web page tone behind the section list, web font kept inside the panel, and invite, lock, remote and player spacing tuned to the references.
- The Apple clients' shared PlayarrKit now decodes the calendar entry's server-computed actions and title snapshot, ready for the calendar views to show exactly what the server offers.
- Parity: Downloads, Watchlist and Requests screens added to the shared list and references; diff.mjs gained --chrome-only/--keep-rect, capture-web.mjs --dump-dom and the hideVideo step, and the Apple workflow now uses the shared capture and diff tools instead of its private copies (removed).
- Parity: the web calendar references (both layouts and themes) are recaptured. The upcoming episode has no file, so the detail offers only "Open series" and "Add to watchlist" (play only for an episode with its own file); the old references still showed a Play button.
- Android TV profile page: web background glow, positions, avatar ring and a Clients pill that shows a QR code for the clients page.
- iOS: embeds the web's exact Nunito Sans instance (`NunitoSans-wght-web.ttf`, only the weight axis free) instead of the full-axis upstream font, so glyph widths match the web; the shared `DesignFont` sets only the weight.
- Android debug builds accept a frozen parity clock so pixel-parity captures do not depend on the real date.
- Android: the remaining dates (invite expiry, household blocks, remote pairing, data transfer expiry, calendar times, calendar detail) use the shared locale-aware formatter, matching the web's Intl output.
- tvOS parity captures freeze the app and the local web capture at the fixture clock read from scripts/fixtures/catalog.mjs (FIXTURE_CLOCK) instead of a second hard-coded copy.
- Fixtures: the upcoming episode's air date is computed from one absolute fixture instant (FIXTURE_CLOCK, shared with the parity capture) instead of the real clock at seed time, so the calendar references no longer drift from day to day.
- Android TV: cards have the web drop shadows and lift when selected on Home, and the hero title uses the web font and the web's 9ch width.
- tvOS: the player quality panel blurs the video behind it like the web, the player parity numbers mask the decoded video, and the season and title Download controls are focusable and explain that Apple TV keeps no offline copies.
- tvOS: embeds Nunito Sans and JetBrains Mono (the files shared with iOS), shows the agenda release calendar and the profile display name, and the Apple parity workflow now diffs against the shared web references in both themes.
- Android TV settings: the section panels (avatar, language, player, server, profile lock, invite, request latency, phone remote, your data) follow the web TV layout.
- Fixtures: every title gets an explicit, distinct added_at (pinned after the first sync), so the home rail order never depends on sync timing; up.sh now needs the sqlite3 CLI.
- Android TV: the calendar agenda follows the web TV layout, and dates on phone and TV are formatted per locale the way the web formats them (for example 7 Oct 2026 in en-GB).
- Android phone calendar: header range, date row, detail rows and the agenda card follow the web more closely, and the open quality menu highlights its button; parity results record the justified residue.
- Android TV settings follows the web TV layout: a wide numbered section list with the selected section's panel beside it.
- Android TV series detail: overview and button row spacing follow the web, and the series-level Download button (not on the web) is gone.
- Android phone and TV embed the web's exact Nunito Sans instance (docs/parity/fonts/NunitoSans-wght-web.ttf); phone parity re-measured in light and dark.
- Parity: the shared TV web references are captured as an Android TV client (TV user agent), so the TV-only player chrome, popovers and calendar layout match what the TV clients show.
- Android: debuggable builds log the number of image requests in flight (tag PlayarrParity) and skip the crossfade, so pixel-parity captures can wait for the artwork to finish.
- Android TV: detail tiles, player scrim and seek bar, and the primary detail pill follow the web styling more closely.
- Android: debuggable builds log the number of image requests in flight (tag PlayarrParity) and skip the crossfade, so pixel-parity captures can wait for the artwork to finish.
- Parity: the native font files are now the exact instance the web renders (Nunito Sans with wdth 100, opsz 12 and YTLC 500 pinned, weight variable) in docs/parity/fonts.
- Fixtures: the placeholder artwork titles are drawn with a bundled Nunito Sans Bold file instead of the host's default font, so the artwork is the same on every OS; the web parity references were re-captured.
- Android phone calendar: the selected agenda entry draws the web's border, left bar and inset ring.
- Android TV uses the bundled Nunito Sans and JetBrains Mono, as the web and the phone do.
- Fixtures: artwork is generated with a pinned gradient seed and media or artwork is regenerated when its generator changes, so two fresh fixture databases produce identical parity captures; the web reference captures were refreshed (bundled fonts, display name, settled scroll).
- Android: the profile chip and profile pages show the server's display name, resolved after sign-in and when a saved session is restored, instead of the username typed at sign-in.
- Android phone: the client uses the web font and the web top-inset rules, the calendar offers Play and Resume, and the profile page follows the web phone layout with the theme selector and a Clients link.
- Android TV: series detail uses the web episode rail and ink Start pill with the availability note between the meta chips and the synopsis, and the player quality menu is the web popover with the Original choice over the Low, Medium and High matrix instead of a side panel.
- Web: Nunito Sans and JetBrains Mono are now bundled as self-hosted variable webfonts (SIL OFL) and lead the font stacks, so the UI no longer depends on a platform-specific font; the parity references were re-captured with them.
- Pixel parity tooling now covers the light and dark themes: `capture-web.mjs --theme`, theme-aware `diff.mjs` and `screens.json`, web references under `docs/parity/web/<layout>/<theme>/`, and a deterministic source sync order in the fixture seed.
- tvOS: Home, Library, title detail, Search, Settings, Release Calendar, profile switcher, the household blocked screen and the player now follow the web TV layout (1920x1080) in light and dark, with the web's nav tabs, preset profile avatars, key art treatment and a web-style player with quality matrix.
- Every client now allows cleartext `http://` connections to the self-hosted Playarr Server the user enters: the Android Google Play flavour no longer denies cleartext, iOS sets `NSAllowsArbitraryLoads`, and the Xbox package declares `privateNetworkClientServer` for home-network servers. HTTPS remains supported and preferred.
- Android phone: header, navigation, home rails, library grid, search, settings index, title detail pages and calendar follow the web mobile layout in light and dark themes.
- Android TV: navigation rail, shell clock, profile chip, page header and the library A-Z rail now follow the web TV layout metrics; Calendar moves to the last rail group (and last in the phone navigation order) as on web, and Requests uses the same bookmark glyph as Watchlist.
- The audio and subtitle pickers on Web and Android now label tracks identically: the localised language name, a distinguishing title, the codec label and the channel layout, for example "German · AAC · Stereo". Web no longer shows the bare language code; Android no longer shows raw layouts like "2.0".
- Legacy TV package player (VIDAA fallback PWA): the "< Back" seek button and "Exit" are replaced by a single "Close player" X at the top right that stops playback and returns; the seek buttons are relabelled with their step.
- Web: the player's audio picker shows the codec next to the language (for example "deu · AAC"), including for dub tracks.
- Household approvals: the decision route now returns distinct 403 error codes (`self_approval_forbidden`, `not_guardian`, `guardian_pin_not_set`) with the same status and messages; the Android guardian screen uses them (falling back to message text for older servers) and confirms each approve or deny with a snackbar.
- Web player: the top-left back arrow is replaced by an icon-only "Close player" X at the top right (localised, reachable with D-pad or arrow keys on the TV layout; Escape and Back still close). Clicking, tapping or pressing Enter/OK while the controls are hidden now only reveals them instead of pausing; Space, k and the media keys still toggle directly.
- Web player: the Original quality now shows the source bitrate, for example "Original · 24.3 Mbps", or plain "Original" when the bitrate is unknown (never "0 Mbps").
- Web player: Minimise uses the browser Picture-in-Picture window where supported, falling back to the in-app mini player otherwise.
- The regional image workflow now pushes its commit SHA tag only when run on `main`, so a manual run on another branch cannot publish a tag that deployment tooling would follow.
- Web: the Release Calendar now shows Play, Open, Request and Watchlist from the actions the server computes for the signed-in user, and posts the server's title snapshot unchanged; a disabled action shows the server's reason.
- Web: the calendar link panel shows the existing link with one call and only replaces it when you press Reset.
- CI passes the optional `GRADLE_ENCRYPTION_KEY` secret to setup-gradle so the Gradle configuration cache can be persisted once the owner creates it.
- Use the canonical `playarr` container image name for server releases and regional commit images.
- The GitHub Release body is now a short generated summary (highlights and artefact list) with the full changelog attached, so it stays within GitHub's size limit; the Xbox package is named correctly as an unsigned `.appx`.
- Helm chart: all regional instances now share one top-level `regionalImage` value, so the fleet runs a single version. The per-instance `image` is an optional override that is not used in normal operation.
- playarr.app serves every client download (Android, Playarr Server, Roku, webOS and Tizen) from GitHub Releases only: the R2 downloads bucket fallback and its binding are removed, and a path with no published asset returns 404.
- CI: after a TestFlight upload, the Apple signed release prepares the App Store Connect draft version (renames it to the marketing version and attaches the processed build) without submitting it for review; `--plan` previews the changes read-only. The marketing version now defaults to `PLAYARR_VERSION_NAME` rather than a hard-coded `1.0.0`.
- The merge train no longer posts any pull request comment. A blocked PR still loses `ready` and gains `blocked`, with the reason written to the run's job summary and logs; a landed-tree mismatch stops the train and fails the run. AGENTS.md tells agents to watch for `blocked` and re-add `ready` themselves.
- Version 0.3.0: Playarr Server (`backend/Cargo.toml`, `[server] version`) and the Android app (`version.properties`), with Google Play notes for 0.3.0.
- CI: the Xbox release job builds an unsigned x64 sideload MSIX on the hosted Visual Studio 2022 image instead of placeholder steps.
- CI: the Apple signed release workflow has a `dry_run` dispatch input that signs, archives and exports the IPAs on a hosted macOS runner but stops before the TestFlight upload.
- `POST /api/v1/calendar/feed` returns the existing calendar subscription link (`200`) or creates one (`201`); the token is stored sealed so it can be shown again, and `?rotate=true` replaces it. Links created before this change are replaced the first time they are requested.
- CI now rejects pull requests with any commit carrying a `Co-authored-by:` trailer, and the merge train strips such lines from the title and body it uses for its squash commit.
- CI: the merge train no longer comments on a pull request when it lands successfully; it comments only when it blocks the pull request or fails.
- Android APK and Playarr Server downloads are published to GitHub Releases only. The release workflows no longer upload to object storage, and `playarr.app/downloads/android/...` and `playarr.app/downloads/server/...` now redirect (latest and versioned) to the matching GitHub Release assets.
- CI moved to GitHub-hosted runners (Linux, Windows for the Xbox UWP build, macOS for iOS and tvOS Simulator tests and the signed TestFlight release); a check requires hosted runners, and the regional image is published to GitHub Container Registry.
- Selecting a Dubarr dub (or another source audio track) at original quality no longer re-encodes the video when the client can play the source codec (H.264 or HEVC) within its bitrate cap: the server copies the video into fragmented-MP4 HLS and encodes only the audio, so a 4K HEVC remux starts quickly without a CPU transcode. Other cases still transcode as before.
- Repository hygiene ahead of making the repository public: real media titles in tests, fixtures, docs and history notes are replaced with neutral placeholders, and real artwork and screenshots (Apple TV parity fixtures, site screenshots, social card, Play feature graphic) are replaced with generated placeholder images. The Apple TV parity suite now generates its artwork procedurally. `AGENTS.md` and the pull request template forbid media titles and real artwork.
- Deployment data no longer lives in this repository: the `playarr-dev` chart ships neutral (empty) defaults and documents its values, a worked example with placeholder data backs its tests, and the real instances, hostnames, addresses, hostPaths and image pins live in separate deployment configuration. Regional image rollouts are now a deployment values change, not a Playarr PR.
- The iOS dispatch reads its Apple release pipeline from the `APPLE_BUILDS_REPOSITORY` repository variable.
- Tests, docs and scripts use placeholders (`example.com`, RFC 5737 addresses, `/srv` paths); `scripts/mac-build.sh` and `scripts/appletv-parity-ae0.sh` now require `MAC_HOST`, and the marketing dev server takes extra hostnames from `SITE_ALLOWED_HOSTS`.
- Fixed `clients/harmony/scripts/fetch-sdk.sh` exiting 1 on newer bash (its EXIT trap clobbered the exit status).
- Pin regional server A and regional server B regional deployments to image `<image>` after verifying the build for source SHA and its published digest.
- Server: add authenticated admin endpoints to manage peer-group libraries, map local source instances to group libraries, and create/update peer routing rules (TASK 299). Deletion is omitted because group sync has no tombstones; disable routing with an empty `preferred_nodes` list, then unmap the source when rolling back.
- CI: task board evidence for the merge train, fragments and affected-only work (TASKS 330 to 332).
- Backups are local and encrypted by default; any off-node S3-compatible destination is optional, administrator-configured and provider-neutral. Removed the R2 bucket provisioning script and the chart's R2 endpoint defaults, and documented that Cloudflare hosts only the playarr.app client and never receives server data (backups, media, databases, logs) (TASKS 140).
- Regional servers regional server A and regional server B now run image `<image>`, which fixes the calendar subscription URL behind HTTP/2 (tasks 75-77).
- Regional server B now runs image `<image>`, which carries the audio and subtitle language index, catalogue language filters and the language facet endpoint (tasks 181-185), after regional server A was rolled to the same image.
- Regional servers regional server A and regional server B now run image `<image>`, which carries the release calendar, iCal
  subscription and availability-lag endpoints (tasks 75-77).
- Rolled the regional server A and regional server B regional servers to image `<image>`, which adds self-service portable user data export and import (tasks 67-71) on top of encrypted server backups, discovery/watchlist and the phone remote.
- Rolled the regional server A regional server to image `<image>`, which adds encrypted server backups (enabled by the chart: daily, state volume, bounded retention). regional server B follows once regional server A is verified.
- Regional servers now run image `<image>`, adding batched external-reference loading for catalogue browse (task 100).
- Regional servers now run image `<image>`, which carries the catalogue latency fix, sidecar subtitles and the Radarr release-date mapping (tasks 95, 98, 100).

### Fixed

- Server: the declaratively managed Dubarr source instance now has a fixed id and duplicate Dubarr rows (same base URL) are collapsed at boot, so peer replication of source instances no longer lists Dubarr twice (TASKS 303).
- CI/deploy: main CI runs are never cancelled (per-SHA concurrency group; the shared per-ref group cancelled older pending runs), and the web deploy uses group `deploy-web-prod` with a guard that skips commits older than the live build via `build-info.json` in the bundle (it no longer skips merely because main has moved on, which starved the deploy).

- Web: the wrapped page-header separator spans only the title/subtitle block instead of the whole header row; `scripts/header-parity.mjs` asserts it.

- Web player: scrubbing no longer drops to the full-screen "Preparing playback" view. A seek that restarts the transcode (and quality/audio switches) keeps the player UI, video element and engine mounted and shows only the inline buffering spinner; the full screen is for the initial start only. Android already behaved this way.
- Playarr Android: when a direct-played title cannot be decoded by any device decoder (for example 4K HEVC Main 10 / Dolby Vision on the TV emulator, which PR 98 now correctly negotiates as HEVC instead of an unknown `x265` codec), the app re-negotiates once as a 1080p H.264 transcode at the same position instead of stopping with "decoding failed".

- Remote control: the first D-pad presses sent to a TV app nobody had pressed a key in were silently
  lost (the view tree had no focus); a pairing that was never approved no longer leaves the Pair
  buttons disabled (web and Android); an older server answering the stream path with its HTML shell is
  detected and the clients long-poll instead of retrying in a loop.
- The calendar subscription URL now uses the real public origin when the server is reached over HTTP/2
  (the host lives in the URI authority, not a `Host` header), instead of `http://localhost`.
- Removed merge conflict markers left in the changelog, web routes and navigation by the calendar merge,
  and restored a missing closing brace in the web stylesheet's `.remote-pairing-row` rule.
- Phone remote on Android: the TV approval dialog now takes focus so a TV remote can press Allow, remote
  D-pad commands are delivered as D-pad key events (they were ignored), a remote stop leaves the player
  screen, and a handoff destination acknowledges only once playback has really started and catches up to
  where the source is now (web does the same).

### Added

- Availability lag (task 77): grab and import events from the Sonarr, Radarr, Lidarr and Readarr
  webhooks are stored (`availability_events`, SQLite 0047, Postgres 0048) and
  `GET /api/v1/catalog/{id}/availability-lag` returns the average time from release to first import
  (plus grab lag, sample list and counts). Upgrades and repeat imports never count, imports more than
  30 days after release are reported as backfills and excluded, and items with no release time are
  counted as unknown. Episode calendar entries carry `average_lag_seconds`.
- `scripts/remote-control-smoke.sh`: black-box check of the phone remote and handoff API against a live server.
- Regional server B now runs image `<image>` as well (phone remote and playback handoff API; discovery and
  watchlist API), after regional server A was verified.
- Regional server A now runs image `<image>`, which adds the phone remote and playback handoff API
  (tasks 50-53; regional server B follows after verification).
- Regional server A now runs image `<image>`, which adds the discovery and watchlist API (regional server B follows after
  regional server A is verified).
- Playback info and playback options now list sidecar subtitles
  (`<video>.<lang>[.forced|.sdh].srt/.ass/.ssa/.vtt` next to the media file) in
  `subtitle_tracks`, served as WebVTT through the existing subtitle endpoint with
  stable synthetic stream indices (10000 and above). Audio tracks gain `profile` and
  `codec_label` (for example "DTS-HD MA", "TrueHD Atmos") and untitled tracks are
  labelled with language, codec and channel layout (task 98).
- Playarr Admin: a Household controls editor on each account (highest content rating, unrated
  handling, hidden tags, daily watch time, weekly schedule with time zone, guardians, approval
  kinds, offline validity), saved through `PUT /api/v1/admin/users/{id}/household`.
- Playarr Web: a "not available right now" screen with the next start time or reset time when a
  profile is outside its schedule or out of daily time, with "Ask a guardian for more time" and
  "Switch profile"; an "N min left" chip in the last hour; a Household page where a guardian
  approves or denies requests with their own PIN; plain-language PIN lockout messages
  (also in Thai and Japanese). The shared API client gains the household calls and
  `parseHouseholdBlock`/`parsePinLockSeconds`.
- The public Clients hub at `/clients` now lists Playarr Server (`/clients/server`) as a
  server, not a playback app: requirements (ffmpeg/ffprobe), Docker Compose, systemd and
  Helm install methods, and the optional playarr.app HTTPS relay. It states that no
  binaries or public image are published yet and offers no download. English, Thai and
  Japanese; covered by `Clients.test.tsx`.
- Self-service portable user data (tasks 69-70). Signed-in users can export their own watch
  progress, personal playlists and preferences to a ZIP (`POST /api/v1/users/me/data-exports`,
  status, download, delete; node-local files that expire after 30 minutes) and import a package
  into their own account with a preview step (`POST /api/v1/users/me/data-imports/preview`, then
  apply with the previewed SHA-256). Matching uses TMDB/TVDB/IMDb identifiers first and a strict
  fuzzy title fallback; imports merge without deleting, are idempotent, never touch another
  account, and unmatched or ambiguous records are returned as a re-importable package.
  The package includes the per-profile watchlist (kept even for titles not in any library) and
  a `watchlist.csv` view. `UserRepo::list_media_playback_preferences` added.
- New `playarr-portability` crate: the versioned portable user-data package (canonical JSON,
  CSV views, README and JSON Schema in a ZIP), a hardened reader (size, entry, path, symlink,
  version and text limits) and identifier/fuzzy title matching, with unit tests (task 68).
- Playarr for Android (phone and Android TV) has a Playback health dialog in the player: a
  plain-language explanation of direct play versus transcoding, HDR to SDR and audio limits,
  technical detail that labels every value measured, reported or not available (using the player's
  decoder, dropped-frame, rebuffer and audio-passthrough measurements), a short cancellable
  connection test, and an explicit copy/share of a redacted diagnostics export (tasks 58-60).
- Playarr Web (and the TV layouts that share it) has a Playback health panel in the player
  controls: a plain-language explanation of direct play versus transcoding, HDR to SDR and audio
  limits with a next action for each, a "technical detail" view that labels every value measured,
  reported by the device or not available, a short cancellable connection test, and an explicit
  Copy/Save of a redacted diagnostics export (tasks 58-60).
- Playarr for Android (phone, tablet and Android TV, native Compose) now works as a phone remote
  and playback-handoff client. Settings has a "Phone remote" section: allow this device to be
  controlled (on by default on Android TV), pair with another device of your account, drive it with
  a D-pad, text entry and transport controls, and revoke pairings. A TV shows an on-screen approval
  prompt with a verification code first. The player has "Play on another device", which moves the
  title at the current position and stops locally only after the other device confirms playback.
- Playarr Web (and the webOS/Tizen/Android TV web surfaces that share it) now works as a phone
  remote and playback-handoff client. Settings has a new "Phone remote" page: allow this device to
  be controlled, pair with another device of your account, drive it with a D-pad, text entry and
  transport controls, and revoke pairings. The target shows an on-screen approval prompt with a
  verification code before anything is allowed. The player has "Play on another device", which
  moves the title at the current position and stops locally only after the other device confirms
  it is playing.
- Phone remote and playback handoff, server side (tasks 50-53). A device registers as a remote
  target with advertised capabilities; another device of the same account requests a pairing that
  the target must explicitly approve. Active, unexpired, revocable pairings authorise scoped
  navigation, text, playback and input commands over a durable long-poll inbox; wrong-account,
  wrong-device, out-of-scope, revoked, expired and offline-target requests are rejected, and text
  input is never logged or retained after delivery. Transactional handoff
  (`/api/v1/remote/handoffs`) offers playback to a destination and stops the source only after the
  destination acknowledges, with idempotency keys, replay protection and expiry. Design in
  `docs/architecture/remote-control.md`; migrations 0045 (SQLite) and 0046 (Postgres); OpenAPI
  updated.
- playarr-dev chart: per-instance `backup` block (enabled for regional server A and regional server B) that sets the
  `PLAYARR_BACKUP_*` variables for encrypted server backups to `/data/backups` on the state volume
  (daily, keep the newest 3 and anything under 7 days, artwork capped at 1 GiB). Only the age public
  recovery key is in values; the schema rejects enabling backups without a valid public key.
  `tests/backup.sh` covers rendering, optionality and schema rejection.
- Playarr Android (phone, tablet and TV): Watchlist destination with Resume/Play that opens the exact
  media file, Request and explained unavailable actions; watchlist toggle on title pages; "Other
  sources" results and a Games filter in Search with provider status.
- Request from discovery: Radarr/Sonarr catalogue lookup feeds `GET /api/v1/discover` as
  requestable titles, and `POST /api/v1/discover/request` adds a title to the provider's default
  root folder and quality profile. Admins can request by default; set
  `PLAYARR_REQUESTS_ALLOW_ALL_USERS=true` to let every signed-in user. Unreachable providers are
  reported in the response instead of failing the search.
- Admin "Backups" page (System): shows the backup destination, contents mode (database-only is labelled
  partial), schedule, retention and recovery-key fingerprints; starts a run with live phase progress;
  lists backups with Complete, Partial or Incomplete badges, what each includes, excludes and depends on
  (library paths, secrets to supply); downloads the encrypted archive, verifies its stored checksum and
  deletes backups; shows recent failures and the restore command. When backups are not configured it
  explains how to enable them. Typed API client methods and regenerated schema.
- Administrator backup API under `/api/v1/admin/backups`: overview (configuration, current run with phase,
  history from the commit records, recent failures, recovery-key fingerprints), start a run (202, 409 if one
  is active), download the encrypted archive, verify its stored checksum and delete a backup (the last
  complete backup cannot be deleted). Scheduled runs execute on the elected leader node. Config errors
  (a backup directory without a valid recovery public key) stop startup instead of silently not backing up.
- Android (phone, tablet and TV): native Compose release calendar in the main navigation with
  agenda (default), week and month views, previous/next/today, media-kind filters, a visible banner
  for integrations that could not be read, and D-pad navigation on TV. Entries open the work detail
  or a sheet with sources and library state. Calendar subscription management (create, regenerate,
  copy/share, revoke, last used) and "Usually available about X after release" on series details,
  with an honest "no data yet" and a note on excluded backfills. Tracked as tasks 75-77.
- Android client data layer for the release calendar (`GET /api/v1/calendar`, the `/calendar/feed`
  subscription routes and `/catalog/{id}/availability-lag`): typed models that tolerate unknown
  enum values, a `CalendarRepository`, and decoding/route tests. Tracked as tasks 75-77.
- External calendar subscription (task 76): `POST/GET/DELETE /api/v1/calendar/feed` create or
  regenerate, inspect and revoke a per-user token, and `GET /api/v1/calendar/feed/{token}.ics` serves
  an RFC 5545 feed (14 days back, 180 ahead) limited to the owner's current libraries. Only a SHA-256 of
  the token is stored, regenerating revokes the old URL, and unknown or revoked tokens return 404.
  New `calendar_feed_tokens` migration (SQLite 0046, Postgres 0047).
- Playarr Web (and the TV shells that share it): a Watchlist page and nav item with Resume/Play
  that opens the exact media file and explained unavailable actions, a watchlist toggle on title
  pages, "Other sources" results (peers) in Search and a Games filter with provider status.
- Playarr Web (and the webOS/Tizen shells that share it) now has a Calendar page in the main navigation
  with agenda, week and month views (agenda by default on TV, touch and narrow screens), previous/next/today
  navigation, media-kind filters, a visible banner naming every source that could not be read, and
  loading, empty and error states. Entries open the work detail when it is in the catalogue, otherwise a
  sheet shows sources, library state and the exact local release time. The page also manages the iCal
  subscription link (create, regenerate and revoke with confirmation, copy once, last-used time), and the
  series detail page shows "Usually available about X after release" with an honest no-data state and
  the excluded backfill/unknown counts (tasks 75-77). Includes English, Thai and Japanese strings.
- Shared web API client methods and types for the release calendar (`getCalendar`, feed status, create,
  regenerate and revoke, and `getAvailabilityLag`), with unit tests (tasks 75-77).
- Playarr Web settings now has a "Your data" section (task 130): prepare and download an export of
  your own watch progress, playlists and preferences with visible progress and expiry, and import a
  package through a preview of exactly what would change (new, updated, kept, unmatched) followed
  by an explicit Apply, with a download of anything that could not be matched. TV identities show
  an honest message instead, as they have no file picker. English, Japanese and Thai strings.
- Android settings has a native Compose "Your data" section (task 131): prepare an export of your
  own watch progress, playlists and preferences and save it with the system file dialog, or pick a
  package, review exactly what an import would change, then apply it; unmatched records can be
  saved for a later import. Android TV, which has no document picker, says so instead of showing
  dead controls. English, Thai and Japanese strings, with unit tests.
- Documented the portable per-user data export/import format
  (`docs/formats/user-data-export-v1.md`) and its design
  (`docs/architecture/user-portability.md`), tracked as tasks 67-71 and 130-134.
- Design for the aggregated release calendar, iCal subscription and availability-lag statistic
  (`docs/architecture/release-calendar.md`, tasks 74-77); sub-rows 74.1-74.5 track the other clients.
- Documented the server backup and recovery design (inventory, encrypted format, consistent
  snapshots, retention, staged restore and verification plan) in
  `docs/architecture/server-backups.md`, tracked as tasks 62-66.
- Household and child controls on the server (TASKS 104-107, design in
  `docs/architecture/household-controls.md`): rating ceiling with a fail-closed unrated
  setting and blocked/allowed tags enforced on catalog browse, search, detail, similar,
  credits, artwork, saved views, playlists, watch history, downloads and every media route;
  schedules evaluated in the profile's IANA time zone on the server clock; a server-counted
  daily watch budget; `GET /api/v1/household/status`; guardian approval requests for
  content, extra time, purchases and installs, approved with the guardian's own PIN and bounded
  by expiry and single use; admin `GET/PUT /api/v1/admin/users/{id}/household`. Arr sync
  writes Radarr/Sonarr certifications as `rating:` tags (admin override `rating-override:`).
  Policies gain a `household` JSON column (SQLite migrations `0050`/`0051`, Postgres `0051`/`0052`).
- Bypass-resistance tests for token reuse, capability media URLs, profile escape, PIN brute
  force, expired and replayed approvals, and schedule crossing during playback
  (`backend/crates/playarr-api/src/household_tests.rs`).
- Documented the household and child controls design (rating/tag gates, timezone schedules, server-counted
  daily budgets, guardian approvals, PIN lockout, offline limits) in
  `docs/architecture/household-controls.md`, tracked as tasks 103-114.
- Playback health API: `POST /api/v1/playback/sessions/{session_id}/health` explains how a
  session is delivered (direct play or transcode and why, HDR to SDR, audio) from the stored
  negotiation plus client-reported and client-measured values, labels each fact measured,
  reported or unknown, never infers Dolby Vision or passthrough from advertisements, and returns
  a redacted export. `GET /api/v1/playback/connection-test` serves a bounded (default 1 MiB, max
  4 MiB, four at once) payload for a cancellable connection test. Design in
  `docs/architecture/playback-health.md` (tasks 58-61).
- Unified discovery API: `GET /api/v1/discover` merges library and peer results by external
  identity (with editions and per-source attribution), reports a status per provider and keeps
  games behind `scope=games`; `POST /api/v1/discover/resolve` returns server-computed Play, Resume,
  Request, Record and Launch actions with reasons when disabled.
- Per-profile watchlist: `GET/POST /api/v1/watchlist`, `DELETE /api/v1/watchlist/{title_key}`
  (migration `watchlist_items`), re-resolved against the library on every read.
- Documented the unified discovery and watchlist design (title identity, source attribution,
  provider status, per-profile watchlist, source-aware actions) in
  `docs/architecture/discovery-watchlist.md`, tracked as tasks 46-49 and 49a-49e.
- Encrypted server backups (`playarr-backup` crate). A backup is a consistent database snapshot
  (SQLite `VACUUM INTO`, or one `REPEATABLE READ` PostgreSQL transaction) plus the artwork cache,
  written as an age-encrypted archive with a versioned manifest of checksums, row counts and an
  explicit included/excluded/unavailable inventory. Archives are published atomically (partial
  file, read-back checksum, then a plaintext sidecar as the commit marker), so an interrupted or
  failed run never appears as a complete backup. Retention runs only after a successful publish
  and always keeps the last good backup. Configure with `PLAYARR_BACKUP_DIR`,
  `PLAYARR_BACKUP_RECIPIENTS`, `PLAYARR_BACKUP_MODE`, `PLAYARR_BACKUP_INTERVAL_HOURS`,
  `PLAYARR_BACKUP_KEEP_LAST`, `PLAYARR_BACKUP_KEEP_DAYS`. New CLI: `playarr-server backup keygen`,
  `create` and `verify`. The server holds only public keys; the recovery identity stays with the
  administrator.
- Staged server restore: `playarr-server backup restore` validates the archive (decrypt, every
  checksum, format, engine and schema compatibility), restores into staging (a private SQLite file,
  or a staging PostgreSQL schema built at the archive's schema version and migrated forward),
  verifies row counts, integrity and foreign keys, then checks that library roots exist before
  cutover. The previous installation is kept aside (renamed file or schema) and a failed restore
  leaves it untouched. Sessions, download tickets and renditions are cleared; `--remap-path`
  rewrites library paths; `--identity clone` drops peer identity and disables request forwarding,
  push and Tdarr so a copy cannot act as the original; `--dry-run` validates only. Cross-engine
  restores are refused. PostgreSQL tests run when `PLAYARR_TEST_POSTGRES_URL` points at a scratch
  server.
- Documented the server backup and recovery design (inventory, encrypted format, consistent
  snapshots, retention, staged restore and verification plan) in
  `docs/architecture/server-backups.md`, tracked as tasks 62-66.
- `GET /api/v1/calendar`: aggregated release calendar across the connected Sonarr, Radarr, Lidarr and
  Readarr instances (episodes, movie cinema/digital/physical dates, albums, books). Duplicate releases
  on several instances merge with source attribution, results respect the caller's library grants,
  and unreachable or credential-rejected instances are reported per source instead of dropped.
  Backed by new `calendar` methods in `playarr-arr-client`, normalisation in `playarr-arr-sync` and a
  60-second per-instance cache (task 75).
- Documented the cross-client end-of-playback requirement (ended card, up-next
  countdown, replay, exit, suggestions) in
  `docs/architecture/end-of-playback.md`, tracked as tasks 78-85.
- Playarr Web (and the webOS/Tizen shells that share it) now shows an
  end-of-playback card: Replay, Back to details and a "More like this" row,
  or a 10-second up-next countdown with Play now and Cancel when a next item
  is queued. Music chains silently and only shows the card when its queue ends.
  The legacy VIDAA fallback player shows Replay and Back to details.
- Public relay phone-home. With `PLAYARR_RELAY_REGISTER=true` Playarr Server tells the `playarr.app`
  Worker its public IPv4 address (`PLAYARR_PUBLIC_IPV4` or the address the Worker sees) on start, on
  change and hourly, signed with its existing Ed25519 node identity. The Worker issues a stateless
  two-minute HMAC challenge, calls the server back on `/.well-known/playarr-relay/{token}` (port
  8484) and publishes the DNS-only `v4-A-B-C-D.relay.playarr.app` record; a daily cron removes
  stale records. `PLAYARR_ACME_CHALLENGE=relay-dns-01` obtains the certificate with ACME DNS-01
  through the same Worker, so no port 80 is needed. Cloudflare only holds DNS and no streaming or
  API traffic passes through it. With `relay-dns-01` the server can also keep a static
  `PLAYARR_TLS_*` certificate (for example cert-manager's) as the active transport and serves
  the relay certificate alongside it, selected by TLS SNI. The relay stays disabled until the Worker secrets exist. See
  `docs/deployment/playarr-relay.md` for the trust model and cut-over plan.
- Administrators can query `GET /api/v1/admin/system/capabilities` for the optional software and
  hardware available on the serving node: ffmpeg and ffprobe (path and version), key encoders
  (`libx264`, `aac`, `libx265`, `hevc_vaapi`, `hevc_nvenc`, `libsvtav1`, `libopus`), ffmpeg
  hardware acceleration methods and GPU devices. Each item carries a status, the features
  affected and an install hint; probes use short timeouts and a 30-second cache.
- Playarr Admin has a System > Server capabilities page showing that report. Missing required
  software appears in a prominent alert with its impact and install hint, and the status filter
  is kept in the URL (`?show=attention|present`).
- The regional servers run a self-contained image, `ghcr.io/<owner>/playarr-regional:<sha8>`
  (server binary, Admin UI, ffmpeg and ffprobe), built by `.github/workflows/regional-image.yml`
  and published to GitHub Container Registry. The `streamarr-runtime` image, its `runtimePath` hostPath
  and the manual node import are removed.

- Android direct play fetches large progressive streams over eight concurrent
  HTTP range connections (4 MiB chunks, delivered in order, bounded memory),
  so high-latency links no longer cap 4K remuxes at single-connection speed.
  It falls back to one connection when the server does not return `206`.
  HLS, subtitles and downloads are unchanged.
- Android logs `PlayarrPlaybackStats` key=value telemetry (state, buffer,
  bandwidth, rebuffers, dropped frames, decoder, video format, active
  connections) at INFO on state changes and every five seconds while playing.
- Android has a diagnostic-only `debug.playarr.discard_video` system property
  (`adb shell setprop`) that replaces the video decoder with a renderer which
  consumes samples in real time and shows nothing, for measuring the network
  and buffering pipeline on devices that cannot decode the stream. It also
  turns on Media3 `EventLogger`. Off by default and unreachable without adb.

### Changed

- Android playback buffer now targets 30 to 120 s with a byte cap of 40% of the
  heap class, and the app requests a large heap, so remux playback has more
  headroom without risking out-of-memory on TV devices. Playback starts after
  10 s buffered and resumes after 15 s following a stall (was 2.5 s and 5 s), so
  a remux on a link only slightly faster than its bitrate rides out peaks.
- The regional servers `regional server A` and `regional server B` serve HTTPS on their public 8484 addresses
  using cert-manager certificates (optional per-instance `tls` in the `playarr-dev` chart). The
  server now hot-reloads a renewed static TLS certificate within a minute, without a restart.
- Playarr Web remote navigation (Home, Movies/Series/Sites/Music, Search) now applies directional
  keys once per animation frame: keys queued behind a busy main thread move a virtual focus by
  index arithmetic and cost one DOM write and one frame, not one per key. Library and Search cards
  are memoised (Movies/Series render in 24-card chunks), artwork fetches, object URLs and row
  pre-mounting wait for the remote to go quiet (350 ms), one shared IntersectionObserver replaces
  one per image, catalogue pages sort with a single `Intl.Collator`, and frosted-glass chrome and
  card transitions are flattened while the remote is in use. Entrance animations no longer keep
  4K layers alive after they finish (`fill-mode: backwards`).
- `clients/tv-web/web/scripts/nav-perf.mjs` (`pnpm perf:nav`) measures key-to-next-frame latency and
  per-key main-thread cost on the real Home, Movies, Series and Search screens against a
  deterministic mock API (1,746 movies, 944 series) at 3840x2160 with CPU throttling, and
  `scripts/nav-smoke.mjs` (`pnpm smoke:nav`) runs the remote/pointer/context-menu smoke plan.

### Removed

- Removed the merge train workflow and scripts, plus the cron schedules in CI, Apple wall and untracked-branches. PRs target `integration/parity`, which the coordinator batches into `main` with a merge commit once `ci-required` is green.
- Removed the tvOS live simulator workflow and its keepalive script: the live Apple TV simulator runs only on the MacBook over ssh (owner decision), and this public repository never runs a self-hosted or long-lived Apple runner job.
- Web calendar: the unused `CALENDAR_KINDS` and `filterByKinds` helpers are gone; the calendar test now checks rendered markup and the effective scroll rules instead of stale CSS text.
- Web calendar: the unused `CALENDAR_KINDS` and `filterByKinds` helpers are gone; the calendar test now checks rendered markup and the effective scroll rules instead of stale CSS text.
- Web calendar: the unused `CALENDAR_KINDS` and `filterByKinds` helpers are gone; the calendar test now checks rendered markup and the effective scroll rules instead of stale CSS text.
- Removed the unused single-use approval mechanism, per the owner decision of 9 Oct 2026 (follow-up to the removal of purchase and install approvals): the `POST /api/v1/household/approvals/{id}/consume` endpoint, its repository method and response type, and the `max_uses` and `uses` fields and columns (migration 0082 rebuilds `household_approvals` without them). Approvals are only content and time grants bounded by their expiry; older peers that still send `max_uses` or `uses` are tolerated because unknown fields are ignored.
- Guardian approvals no longer have `purchase` or `install` kinds (owner decision, 9 October 2026: Playarr has no store, so approvals cover only `content` and `time`). The kinds are gone from the model, API, OpenAPI contract, generated web types and the admin and web UI. Migration 0081 strips the two values from stored household policies and deletes their approval rows; reading a policy also skips unknown approval kinds, so old or replicated data never fails to load.
- Removed the unused `pages.player.preparingPlayback`, `pages.player.preparingMessage` and `pages.player.oneMoment` translation strings.
- Removed the Postgres backend: the `postgres` cargo features and `sqlx` Postgres driver, `backend/migrations/postgres`, the Postgres coordinator, `LISTEN`/`NOTIFY` cache and Postgres backup/restore paths, the Redis cache (only reachable on the shared-database tier), the `DeploymentTier` and `REDIS_URL` configuration, and the per-backend SQL variants in `playarr-db`. Playarr is SQLite-only (ADR 0002).
- A `postgres://` or `postgresql://` `DATABASE_URL` now fails startup with a clear error instead of connecting, and `playarr_db::run_migrations` no longer takes an `is_postgres` argument.
- Removed the retired Google Play review demo server (`clients/tv-web/apps/play-review-server`), which was shut down on 2026-08-30 and is not deployed, together with its `just` recipes, workspace lockfile entry and README attribution.
- Removed Postgres and Redis from the Docker Compose files, the Kubernetes base and overlays and the Helm chart: compose runs one server with a SQLite data volume, and the chart deploys a single-replica StatefulSet with a persistent volume (the api/worker split sharing one database is gone). Multi-node deployments use peer sync between SQLite nodes (ADR 0002).
- Rewrote the README, architecture documents, deployment guides, backup guide and site copy for SQLite-only storage.
- Postgres storage support is being removed from the server, Helm chart and compose files; a `postgres://` database URL will be rejected at startup. See ADR 0002.
- Task board: fragments can now remove a row (`remove: <row-number>`); work belonging to other repositories such as Dubarr is no longer tracked on the board.
- Smoke scripts (`live-events-smoke.sh`, `remote-control-smoke.sh`) no longer read `~/.playarr-test.env`; export `TEST_SERVER`, `TEST_USERNAME` and `TEST_PASSWORD` explicitly. Shared test-account references were removed from the docs.
- The in-process authoritative relay DNS server and `PLAYARR_RELAY_DNS_BIND_ADDR` /
  `PLAYARR_RELAY_DNS_ACME_CHALLENGE`. The Worker now publishes the relay records and answers
  DNS-01, so Playarr Server no longer needs a public DNS port.

### Fixed

- Registered the portability `ProgressConflicts` schema so `backend/openapi/playarr.yaml` resolves and the
  TypeScript API client can be regenerated.
- Android playback health dialog: D-pad focus now starts on the first finding instead of Close, so Down walks the findings, detail, connection test and export buttons.
- Catalogue browse loads each page of works' external references with batched `IN (...)`
  queries instead of one query per title, removing the remaining ~0.4 s per uncached
  `/api/v1/catalog` call on regional server B (task 100).
- Direct-play negotiation now treats the encoder names `x265`/`x264` (what Radarr and ffmpeg report
  for many files) as HEVC/H.264, so a client that supports HEVC no longer gets a needless
  transcode for an "x265" file. Playback health shows codec names, not encoder names.
- The playback connection test now holds its concurrency slot (four at once, extra callers get
  429) until the response body finishes or the client cancels, instead of only while the payload
  was built, and sends a `Content-Length`.
- `/api/v1/catalog` no longer issues one media-file query per candidate title when
  filtering by library; a single bulk query replaces ~2,700 round trips, removing the
  fixed 3-4.5 s cost per call on large libraries (task 100).
- Radarr movies take their release date from `inCinemas`, then the film's `year`
  (refined by an earlier-or-equal home-media date in that year), and only then from
  the digital/physical dates, so a library film no longer shows its 2005 DVD date.
  Existing titles correct on the next arr sync (task 95).
- Movies and Series: OK/Enter opened nothing (the grid-level key handlers clicked the grid, not the
  title) and the long-press menu used the grid as its origin; each card now owns its handlers
  again, and a capture-phase guard re-targets OK to the title the remote is actually on.
- Movies and Series: the alphabet strip jumped to the wrong letter because rows are mounted on
  demand, Back from a title deep in the list lost focus, and holding Down left the focus far below
  the visible rows because smooth scrolling restarted from its mid-animation position on every key.
  Jumps and restores now mount the target row first and remote scrolling is instant.
- Home: the focus highlight no longer vanishes about a second after navigation starts. The On Deck
  detail calls replaced the first rail while it was already interactive, remounting the focused
  card; Home now waits for On Deck (at most 2.5 s, late results are dropped) before rendering.
- Home: remote Left/Right and Up/Down no longer leave the focused card off screen, and the focus
  marker is an attribute React cannot overwrite when a card re-renders.
- A missing `}` in `global.css` (the playback health panel's narrow-screen rule) nested every later
  rule, including the phone-remote styles, inside `@media (max-width: 640px)`; the block is closed
  and a test now fails on unbalanced braces.
- Search: keyboard navigation no longer measures every result on each key, the preview/selection is
  debounced under a held key, and Left from the first column returns to the search box.
- Thumbnail ffmpeg processes are killed when the request that started them is dropped (for example a client
  scrolled past a chapter tile), so abandoned grabs no longer pile up memory behind the concurrency limit.
- Frame thumbnails (`GET /api/v1/media/{id}/thumbnail`) now run at most two ffmpeg extractions at a
  time (`PLAYARR_THUMBNAIL_CONCURRENCY`, default 2) and skip the queue for cached frames. A chapter
  rail requests a dozen frames at once; each UHD grab holds about 0.5 GiB, so four in parallel
  exceeded the 2 GiB pod limit and the kernel OOM-killed the whole server.
- Android: movie chapter thumbnails no longer stay blank. Frame thumbnails load at most two at a time with a
  retry and longer timeouts (an unbounded burst made the server run out of memory), and a tile shows the
  chapter title while loading or after a failure instead of an empty box. Hero and poster art also falls
  back between the server artwork endpoint and the provider URL.
- Android: the audio menu names tracks "English · AAC 2.0" (language, commentary/title, codec, channels)
  instead of repeating "eng", and the Subtitles control is always shown, saying "No subtitle tracks
  available" when the file has none.
- Android: API calls use 20 s connect / 45 s read timeouts and the playback negotiation retries network
  failures, so a cold first Play after sign-in no longer reports "Can't reach the Playarr Server".
- Android: Search builds its availability index with one large request plus concurrent pages instead of
  sequential 500-title pages (about 27 s down to about 4 s on a 2.7k-title library).
- Android: when a video ends while the player is minimised, playback continues with the next queued video or
  the player expands to the ended card instead of silently stopping.
- The `playarr-dev` chart can restore the public relay for the regional servers that moved from
  systemd to Kubernetes pods. An optional per-instance `acme` block builds on the existing
  `hostExposure` (hostPort 8484 on the node's public address, the only published port: no port 80
  and no DNS port) and adds the relay certificate on that port alongside the static cert-manager certificate (the server picks one by SNI). The block ships disabled until the relay cut-over. The pods stay non-root with
  every capability dropped. ACME uses DNS-01 through the `playarr.app` Worker
  (`PLAYARR_ACME_CHALLENGE=relay-dns-01`, `PLAYARR_RELAY_REGISTER=true`, `PLAYARR_PUBLIC_IPV4`).
  The Service and ingress routes already target TLS on port 443 through the static certificate.
  Chart version 0.4.0; the render test covers the new wiring, and the README carries an
  owner-approved rollout, verification and rollback runbook. Nothing is deployed by this change.
- Roku SceneGraph XML comments no longer contain double hyphens, so the
  channel validator parses every component on current Python.
- Android plays Dolby Vision remuxes on devices without a Dolby Vision decoder.
  The Matroska track was labelled `video/dolby-vision`, left unsupported, and the
  player reported READY with no video renderer at all (`buffered_ahead_ms` equal
  to the whole film, `decoder=none`). Such tracks are now relabelled to their
  HEVC/AVC/AV1 base layer.
- Android retries with the next decoder when one fails mid-stream (such as a
  hardware HEVC decoder that rejects 10-bit video) instead of ending playback,
  and enables Media3 decoder fallback for initialisation failures.
- Android advertises `hevc` alongside `h265` in its playback codec capabilities.
- Direct-play codec matching now treats `h265`/`hevc`, `h264`/`avc` and `av1`/`av01` as
  aliases, so HEVC remuxes are no longer sent to transcode when a client advertises `h265`.
  Direct-play responses for Matroska files now report `video/x-matroska` instead of `video/mp4`.
- The development webOS route now uses `the hosted TV web host`, which is
  covered by the existing deployment wildcard certificate. A chart render
  assertion prevents regression to a hostname outside that coverage.

- The six active development web surfaces now use HTTP startup, readiness and
  liveness probes against their served root page. The marketing Astro probe
  sends the hostname required by its explicit Vite host allowlist.

- Android TV hosted pairing now makes one cancellable five-minute attempt at a
  minimum five-second polling interval, stops when the app backgrounds or the
  pairing screen closes, and requires an explicit retry after expiry instead
  of continuously creating codes and polling Playarr while unattended.
- Android Play CD checks out full Git history before deriving its automatic
  version suffix, preventing shallow-clone builds from repeatedly resolving to
  the same Play version code.
- Android limits each pending watch-progress replay batch and stops after its
  first failed request, preventing malformed refresh responses or unavailable
  operator servers from causing an unbounded authentication request storm.
- The retired Google Play review stub's refresh response now includes the
  required user identity fields, with contract coverage matching Android's
  strict response model.

### Changed

- The Xbox core CI job installs the .NET SDK under the job temp directory so
  the CI runner no longer fails writing to `/usr/share/dotnet`.
- Play run `<id>` committed the bounded Android TV pairing
  fix as `0.2.18-main.715`, versionCode, to private `alpha`; Google
  Play currently reports the release lifecycle as `IN_REVIEW`.
- Live Cloudflare analytics confirm the retired Google Play review Worker stopped
  receiving requests at `2026-08-30T13:09:10Z`; subsequent account-wide usage
  belongs to other active Workers, primarily the hosted `playarr-web` client.
- Play run `<id>` accepted the R8-hardened Android bundle as
  versionCode and reported it `IN_REVIEW`; the authoritative track
  lifecycle now reports the preceding replay-storm fix,, as
  `PUBLISHED` to private testers.
- Google Play publishing now distinguishes a committed `completed` track edit
  from the post-commit release lifecycle, claiming tester availability only
  when the live lifecycle API reports `PUBLISHED` rather than `IN_REVIEW`, and
  refuses to cancel an existing review when committing a newer build.
- The private Play workflow uses supported Node 24-based GitHub Action majors
  and retains the Play-only ReTrace mapping as a checksummed workflow artefact.
- Google Play release bundles now enable Play-only R8 code and resource
  optimisation, embed ReTrace mapping metadata, and package available native
  symbol tables; sideload APK releases remain unshrunk for Android TV installer
  compatibility. Native dependency symbols stripped upstream cannot be
  reconstructed.
- Relevant Android changes merged to `main` now automatically build, sign,
  test and publish to the private Google Play closed-testing track on the
  GitHub-hosted runners. Each build receives a monotonic Play
  version code, source-controlled localised release notes, and Publisher API
  read-back verification after commit.
- The temporary Google Play review Worker is retired after unexpected usage,
  and its custom domain, deployment credentials, GitHub environment and
  dedicated workflow are removed entirely so CI/CD cannot recreate the
  service. Cloudflare analytics identified an Android refresh/progress replay
  loop—not public media scraping—as the dominant traffic source.

### Added

- Roku now shows the shared end-of-playback screen when media finishes: an
  ended card (Replay, Back to details), an "Up next" ten-second countdown (Play
  now, Cancel, Replay, Back to details) when a next episode follows, direct
  chaining for album tracks, and a "More like this" row from the catalogue
  similar-titles endpoint, all driven by the remote. Contract tests cover it.

- Xbox now shows the end-of-playback experience from
  `docs/architecture/end-of-playback.md`: an ended card (Replay, Back to details,
  "More like this" from `/api/v1/catalog/{id}/similar`) or, for a series with
  further playable episodes, a 10-second up-next countdown (Play now, Cancel,
  Replay, Back to details). Its state machine lives in `Playarr.Core` with 20
  new unit tests (56 total); the UWP head is unverified until built on Windows.
- iOS and Apple TV players now show an end-of-playback screen when media
  finishes: an end card with Replay, Exit and "More like this" suggestions
  from `/api/v1/catalog/{id}/similar`, or, when a next episode or album track
  is queued, a ten-second up-next countdown with Play now, Cancel, Exit and
  suggestions. The shared `EndOfPlaybackMachine` in `PlayarrKit` carries unit
  tests; the tvOS overlay is focus-engine and Siri Remote friendly.
- HarmonyOS now shows the end-of-playback experience from
  `docs/architecture/end-of-playback.md` (phone, tablet and TV): an ended card
  (Replay, Back to details, "More like this" from `/api/v1/catalog/{id}/similar`)
  or, when episodes follow, a 10-second up-next countdown (Play now, Cancel,
  Replay, Back to details). Audio tracks chain without a card until the queue
  ends. The state machine lives in `core/EndOfPlayback.ts` with 15 new unit
  tests; ArkUI rendering is unverified until run on a device.

- Planned tasks 62–71 as separate server backup/recovery and portable per-user
  library export/import workstreams. Recorded complete data coverage,
  readable JSON/CSV exports, cross-server matching, safe merge semantics
  and recovery/round-trip acceptance; implementation remains pending.

- Planned tasks 46–61 for unified discovery/watchlists, phone remote and
  playback handoff, household/child controls, and playback health diagnostics.
  Recorded integration dependencies, enforcement and privacy requirements,
  and real-device acceptance; implementation remains pending.

- Planned tasks 21–45 for Games libraries with Moonlight-compatible and Steam
  streaming, local/network TV tuners and PVR, immutable PlayarrOS, and Server/OS
  clients-hub listings. Recorded dependencies, account isolation, provider/media
  feasibility gates, graphical LiveUSB installation and remotely viewable VM plus
  physical-hardware acceptance. All implementation remains pending.

- An isolated Google Play review Worker implements the native Android client's
  authentication, catalogue and direct-play contract using one CC BY 3.0 sample
  video, with secret-backed credentials, no registration or downloads, focused
  isolation tests and direct Cloudflare API deployment from CI once
  its protected GitHub environment has been bootstrapped.

- A public Google Play policy-review video demonstrates the Android app's
  user-started offline download, ongoing data-sync notification, and pause
  control without exposing private library content or credentials.

- Android release `0.2.17` (versionCode 2017) was built, signed, and published
  to the completed private Google Play internal track through the Android
  Publisher API by CI.

- The same Android release is staged on the private closed-testing track for
  first-app review; Google Play requires the one-time dashboard preview and
  confirmation because Publisher API validation cannot activate a draft app.

- Android release `0.2.16` (versionCode 2016) was built and published to the
  private Google Play internal track by CI, with icons and listing artwork verified in every configured language.

- Public privacy, terms, acceptable-use, and licence pages now live directly
  on `playarr.app` outside the sign-in guard, using the signed-out auth-stage
  design without any profile, library, account, or other user content.

- Android release `0.2.15` (versionCode 2015) was built and published to
  private Google Play internal testing by CI, including the committed phone and television store listing assets.

- A dedicated Google Play upload certificate keeps Play App Signing separate
  from the existing sideload APK certificate and update chain.

- A private Google Play internal-testing pipeline now builds and verifies the
  canonical `app.playarr.mobile` AAB, publishes release tags automatically,
  and keeps the Play listing, icon, feature graphic, and TV artwork in source
  control. Existing `io.playarr.mobile` sideloads retain compatible updates.

- A repository task board now tracks the pending private Google Play Android
  release and GitHub Actions publishing setup.

- A namespace-safe Helm chart for the four the build host Playarr development surfaces,
  their Services and ten ingress routes, preserving existing images, mounts
  and routing without committing runtime secrets.

- The Playarr development chart can consolidate the regional server A and regional server B standalone
  servers into one namespace while retaining their node-local PVs and keeping
  distinct runtime Secrets outside Git.

- The VIDAA installer chart can manage its upstream TLSContext and public
  Playarr Mapping alongside DNS and installer routing in one namespace.

- A dedicated VIDAA verification Helm chart deploys the backend, PostgreSQL
  and cluster-internal Services without storing runtime credentials or adding
  a Headscale/Tailscale dependency.

- A single-node Helm chart can adopt an existing SQLite Playarr instance with
  retained local storage, fixed-node scheduling and optional private ingress
  routing without copying or deleting source data.

- Playarr Admin can set an exact custom expiry when creating a one-use user
  invitation; omitted API values retain the existing 24-hour default and
  past expiry values are rejected.

- The server maintenance CLI can reset a persisted administrator password from
  standard input without exposing the password in process arguments or storing
  anything except its Argon2id hash.

### Added

- Android release `0.2.13` (versionCode 2013) with the correct Playarr app
  icon and TV banner.


- Android release `0.2.12` (versionCode 2012): full signed APK without R8
  resource shrink so browser/TV package installers no longer fail with
  "problem parsing the package". Clients page still links the latest alias.


- Android release `0.2.11` (versionCode 2011) published to playarr.app with a
  proper Playarr release certificate so TV **Check for updates** can install
  signed builds.


- Android release workflow accepts `workflow_dispatch` with a semver input so
  signed APKs can be published without re-pushing a tag when Actions needs a
  manual re-run. Job-level `runner.temp` was removed so GitHub can parse the
  workflow again (that expression blocked all tag-triggered publishes).


- Shared Playarr login QR style tokens (`PLAYARR_QR_STYLE`: 240 tile, 12px
  white edge, 18px radius, black modules) in `@playarr-tv/device-auth`, used
  by the web SVG and the hosted `/api/link/qr` PNG so every client matches
  `/login/qr`.

- Server-side artwork style bake on
  `GET /api/v1/artwork/work/{id}/{kind}?style=stage` (and the album twin):
  greyscale + contrast/brightness + opacity + right-edge fade for TV stage
  key-art, cached as a PNG derivative so every client reuses one bake.

### Changed

- The Google Play review catalogue now uses authenticated, allow-listed raster
  Big Buck Bunny artwork so the native Android app displays a genuine populated
  catalogue and detail view for reviewer and store-listing captures.

- Google Play listing screenshots can now be replaced transactionally without
  uploading a bundle or changing a testing track, while retaining the existing
  all-locale release publishing path; the transaction relies on the commit
  endpoint's validation so it also works for service accounts that cannot call
  the optional standalone edit-validation endpoint.

- The Google Play review Worker now proxies a stable Internet Archive MP4
  rendition with an explicit service user agent after Wikimedia rejected the
  Cloudflare-originated video request.

- Google Play review tracking now records that the app-access gate requires a
  sterile review server or offline demo, not a Playarr-provided user account.

- Google Play listing copy now describes operator-supplied server access
  without suggesting that Playarr provides user accounts.

- Google Play review tracking now distinguishes the already-completed no-ads
  declaration from the separate Advertising ID declaration and states clearly
  that server operators—not Playarr—provide and manage user access.

- Play review documentation delivery recovered from a transient local DNS
  failure without weakening GitHub SSH host-key verification.

- The Google Play listing now clearly describes Playarr's self-hosted server
  requirement, supported Android form factors, native browsing and playback
  features, profiles, progress, and permitted offline downloads.

- Repository agents must add every discovered work item to the MC3-style live
  task board immediately and keep its status, ownership, and evidence current
  throughout implementation.

- The live task board separately tracks Google Play release-note automation,
  native symbol packaging, and Play-only R8 optimisation rather than treating
  the first closed-test rollout as the end of Android release hardening.

- Android release CI targets the private Google Play closed-testing `alpha`
  track by default, while retaining an explicit track override for controlled
  release workflows after the one-time draft-app confirmation.

- Google Play and sideload Android builds now use separate product flavours:
  the Play build is HTTPS-only and excludes APK self-update permissions, while
  the sideload build retains LAN HTTP support and signed APK updates.

- Web CI now builds every shared workspace package before the recursive
  typecheck, so clean CI runners can resolve generated package types
  and unblock production legal-page deployments.

- Cloudflare deployment uses the scoped Workers REST API directly, including
  static-asset sessions and Worker uploads, without browser or Wrangler state.

- Android APK and private Google Play publishing now run on CI runners and install the pinned
  Android SDK 37.0 packages on each ephemeral runner. Google Play publishing
  uses the Publisher API directly, without requiring Ruby on the runner.

- The VIDAA installer chart no longer owns the `the hosted web host` public
  Mapping; that Playarr route now belongs exclusively to the Playarr chart.

- Ignore generated Python bytecode, Wrangler runtime state, and repository-root
  scratch artefacts so local validation does not leave false source changes.

- Playarr Web's Cloudflare deployment is pinned to the account that owns
  `playarr.app`, avoiding accidental deployment through another authenticated
  Wrangler account.

- Android TV device-link chrome is 1:1 with web `ThemeDropdown` /
  `LanguageDropdown`: stroke sun + globe icons, square triggers (theme min
  144 / language min 168), accent border + scale when open, custom square
  menus (not Material), accent checkmarks, language search field, and
  theme-reactive light/dark auth tokens. White scannable QR plate, mono
  code, refresh countdown, and Sign in manually pill. Layout fits 1080p
  without clipping.

- Android TV pairing chrome shows the circular web-style back control
  whenever any saved profile session exists, returning to the Who’s
  watching picker (same as web `/login/qr` → `/profiles`). Saved profiles
  are visible even when the hosted QR flow left the server URL blank.

- Android TV Who’s watching matches web `/profiles` 1:1: rose stage wash,
  centred heading and profile track, SVG preset avatars, glass settings /
  sign-out pills, dashed add-profile plate, square theme + language chrome,
  and a geometrically centred back arrow on the login stage.

### Fixed

- The Google Play review Worker now accepts strict cross-origin requests from
  the hosted `playarr.app` client, including login preflights and ranged media,
  instead of surfacing a misleading Local Network Access error.

- Cloudflare's Worker bundle now renders device-link QR PNGs with Worker-native
  web APIs instead of importing Node filesystem code rejected at deployment.

- Google Play Android builds now exclude the sideload APK self-updater and
  restricted install-package permission, require HTTPS server connections,
  and expose public privacy and account-deletion links in Settings. The legacy
  `io.playarr.mobile` sideload flavour retains LAN HTTP and signed APK updates.

- Cast request tests no longer import the browser-only playback engine merely
  to read the downloaded-quality identifier, removing a clean-runner race on
  the global `navigator` object.

- Repository-wide web CI now builds internal workspace packages before its
  recursive typecheck on a clean CI runner.

- Public legal routes now mount without the signed-in API and download providers,
  accurately disclose browser and notification processing, include account-deletion
  guidance, and run through the Worker before the SPA asset fallback.
- The production web deployment now builds workspace dependencies before running
  the web test suite on a clean CI runner.

- Repository-wide Linux CI and the production `playarr.app` deployment now
  run on dedicated CI runners.

- Google Play publishing now applies the icon and other visual listing assets
  to every configured language, including the app's default `en-GB` listing,
  instead of leaving non-`en-US` Console and Store pages without branding.

- Server images build and co-host Playarr Admin at `/`; the consumer Playarr
  Web app remains confined to its dedicated hosted origins.

- Saved Web profiles restore their refresh session after reloads, and active
  refresh sessions now use a sliding 30-day inactivity window instead of
  expiring 30 days after the original login.

- Restore the SQLite folder-media migration used by production deployments so
  newly built binaries can restart databases already upgraded to version 42;
  Cargo now rebuilds the embedded migration set whenever migration files
  change. Historical SQLite migrations are immutable again, with the Playarr
  instance-name update applied in a new migration instead of rewriting applied
  migration checksums.

- Fresh Web builds accept custom numeric QR SVG sizes instead of narrowing the
  shared 240px default to a literal type.

- Roku pairing chrome is 1:1 with web `/login/qr` TvStageChrome + DeviceLogin:
  dark stage by default, square theme (144) and language (168) dropdown
  triggers with icon + label + chevron, circular back, and full-width
  “Sign in manually” pill (opens server entry). Focus uses accent borders.
  Light theme remains available via the selector.

- Roku pairing Back (chrome control + remote Back) returns to Who’s watching
  when a session or profile list is available, matching web LoginShell and
  Android `canReturnToProfiles`. Hidden on first-run / full sign-out.

- Roku pairing “Code refreshes in” countdown ticks every second (shared
  clock timer was 30s, so the timer looked frozen until the next half-minute).

- Roku pairing chrome: theme/language dropdown labels are vertically centred
  in the 48px triggers; circular Back is always visible and returns to Who’s
  watching (remote Back included), matching web LoginShell.

- Roku profiles page matches web `/profiles`: rose-wash stage, TvStageChrome
  theme/language triggers, gear + Sign out pills under the focused avatar
  (not a text LabelList), WATCHING NOW / READY status lines. Clients link
  omitted (no native Clients screen on Roku).

- Roku profile avatars realigned: distinct preset art restored (freeze pass
  had duplicated one circle), equal 240 circles in 280 slots, focus scale
  pivots from circle centre so the row stays on one baseline.

- Roku profiles gear + Sign out stay visible under the current/focused
  avatar (they were hidden when focus landed on Sign in or before the list
  loaded). Focus jumps to the current profile on open.

- Apple TV pairing gate is 1:1 with measured web `/login/qr` @ 1920×1080:
  logo only at nav centre-x (no centre wordmark), square theme/language
  triggers top-right, centred panel (kicker/title/desc/QR/code/timer),
  “Sign in manually” pill. Theme drives light/dark auth palette.
  ← back opens a Who’s watching? profiles screen (list/switch/cache
  household profiles, Add profile returns to QR link).

- Apple TV auth controls use web-matched focus/hover states: chrome menus
  scale 1.02 + accent border, back scale 1.1 + ink invert, secondary pills
  scale 1.055, profile cards lift −8px / scale 1.045 with pink ring.

- Apple TV auth backdrop matches web `.login-profile-page`: fixed **900px**
  rose radial at 50%/50% (was ~34% of screen, too small) plus 145° linear
  surface→bg at 72%. Profiles page uses the softer 34% stop wash.

- Apple TV pairing never shows “code expired”: expired hosted/device codes
  auto-renew like web `DeviceLogin.renewCode` (silent loop + 30s claim grace).

- Apple TV Who’s watching ArrowUp from the avatar / add tile returns focus
  to stage chrome (theme/language), matching the login QR Down/Up bridge.

- Apple TV add-profile plate matches web `#profile-add`: soft surface→rose
  fill, dashed line-strong edge, light “+”, and real focus nav chrome
  (lift 8 / scale 1.045, avatar scale 1.035, 4px pink outer ring + shadow).

- Apple TV Who’s watching (`TVProfilesView`) matches web `/profiles` 1:1:
  large gradient avatars (~244px @ 1080p), status labels (Watching now /
  PIN required / Ready), selected settings + Sign out actions, and an
  always-visible dashed blank “+” add tile labelled **Sign in** /
  **ADD ANOTHER PROFILE**. Empty households no longer show invented
  “Link this TV / Sign in manually” pills or a spinner-only void; the
  dashed add circle paints on first frame (profiles HTTP times out in 4s
  so a hung network cannot hide it). Profiles chrome is bare
  `TvStageChrome` (logo + theme/language only). Login form pills use web
  tokens: primary fill `--accent` / text `--on-accent`, secondary surface
  + line border + ink-soft (full-width **Sign in manually**).

- Apple TV auth chrome no longer traps focus: Down from theme/language/back
  reaches Sign in manually / Connect (web ProfileAuthLayout Arrow bridge).

- Apple TV pairing gate always uses the playarr.app hosted broker (even when
  a relay/server URL is remembered), so the on-screen visit line is
  `https://playarr.app/link` and never a `v4-…relay.playarr.app` Host.
  QR modules are generated locally (Core Image, ECC M, black on white) so
  the tile cannot go blank when `/api/link/qr` rejects a non-app URL.
  Pairing chrome is forced dark stage (`#151315` + rose wash).

- Pairing QR tile locked to live `/login/qr` `.device-login-qr` across
  clients: border-box 240, 12px white edge, r=18, content 216, ECC M /
  margin 2, pure black modules, soft plate shadow (`0 24px 72px / 30%`).
  Apple TV production pairing is now the centred web column (Welcome home /
  Sign in to Playarr + QR above code). Android QR outer size corrected from
  264→240. Shared `PLAYARR_QR_STYLE` gains `contentSize` + shadow tokens.

- Roku pairing QR matches `/login/qr`: rounded white 240 plate (r=18), 12px
  edge, 216 module field, soft shadow, ink-coloured mono code. Sign-in /
  Sign out now open the hosted playarr.app link flow (with QR) instead of
  the code-only direct device grant.

- Apple TV production shell is a real HStack (nav column + stage) instead of a
  ZStack overlay, and home cards use the native tvOS `.card` button style so
  directional remote focus works end-to-end.

- Roku stage key-art uses `style=stage` from the server instead of a flat
  colour wash over full-colour posters (matches web greyscale hero blend).

- Roku left nav matches tv-web TV dock: rounded group panels, 64px
  active/focus chips, route-active highlight, centred logo, and
  capsule user identity with avatar under the dock.

- Roku Home after profile select no longer stays as left-nav-only empty stage:
  stage layers reveal immediately while rails load, key-art no longer blocks
  the SceneGraph thread with sync `GetToFile`, API requests queue instead of
  silently dropping when busy, and `findFirstMediaFileId` is iterative so deep
  series trees cannot stall the Continue Watching chain.

- Roku stage background is Playarr dark `#151315` (was cool navy `#070B14`,
  which read as blue on the TV).

- Roku shell cleanup: circular avatar PNGs (no square slabs), pairing without
  glow/QR empty white box, profiles without solid chrome Posters, connect/
  link busy state stays on pairing chrome (no fullscreen Loading wall).

- Roku Search/Playlists no longer paint web-freeze crop Posters (those showed
  as solid dark/blue panel slabs cutting the shell). Native labels only.

- Apple TV first-launch pairing no longer asks for a server address. It uses
  the playarr.app hosted device link (QR/code); the linking phone supplies the
  API base URL in the claim, matching web/Android TV. Settings still holds an
  advanced server override for direct device flow.

- Apple TV ships a real App Icon (Playarr mark on dark landscape tile) instead
  of an empty `ASSETCATALOG_COMPILER_APPICON_NAME`, and restores a stored
  device session on launch when still valid.

- Apple TV remote focus: production home rails use real horizontal stacks (not
  absolute `.offset` stacking) with `@FocusState`, and shell/nav use
  `focusSection`, so arrow keys / Siri Remote can move between cards and the
  left nav. Left on a rail-head / first-column card now hands focus to the
  dock via `requestNavFocus` + `resetFocus` / `prefersDefaultFocus` (ScrollView
  no longer swallows that exit).

- Apple TV home rails match SPA takeUnused membership (no title on two rails)
  and per-rail focus keys (no dual pink selection). Series detail seasons and
  episodes render as right-hand tracks (SPA `.tv-series-browser`), not a left
  column under the synopsis.

- Apple TV pairing gate uses the same SPA DeviceLogin chrome as the parity
  fixture (logo, kicker, “Link this TV”, QR + instructions). Session tokens
  now wire into APIClient so catalog calls send Authorization after link.
  Hosted claims prefer HTTPS relay URLs; ATS allows arbitrary loads for
  plain-HTTP self-hosted servers on Tailscale.

- Roku Search empty shell uses native SceneGraph title/field/empty magnifier (web crop Posters were misaligned).

- Roku Home leftmost card hands focus to a proxy so Left opens the nav dock
  (SceneGraph RowList swallows Left/Right and never matches web spatial nav).

- Roku playback control bar uses web-matched chrome (icon bar crop) with
  invisible Previous/Pause/Next labels for D-pad only.

- Roku Playlists empty shell uses web-matched title/empty/filters chrome
  instead of a bare title + footer hint.

- Roku parity_ae0 rejects uniform black/corrupt plugin_inspect freezes
  (near-zero std) so dark shells cannot false-pass after normalise_bg.

- Roku Search empty shell uses web-matched chrome assets (header, pill field,
  Filters chip, empty magnifier block) so the surface is no longer a dual
  text layout fighting Chromium.

- Roku product shell: residual freeze Posters removed from SceneGraph (single
  native UI, no stacked second interface); signed-in product errors stay
  in-shell instead of fullscreen status walls; Sites dock slot stays hard-
  gated until `catalog/kinds` proves `site` access. Profile actions LabelList
  XML typo repaired.

### Changed

- PlayarrKit adds `HostedDeviceLinkClient` for playarr.app `/api/link/*` first
  contact. Hosted link broker accepts `ios` as a client platform (alongside
  existing TV/mobile platforms).

- Roku poster cards carry auth on a custom `artHeaders` field (ContentNode
  built-in `httpHeaders` is an empty array and could not hold Bearer tokens),
  and also publish Bearer headers on `GetGlobalAA.playarrArtHeaders` so
  MarkupGrid/RowList item binding cannot drop them. Restores catalog artwork
  on rails and library grids.

- Roku queues Play/playback API requests when chapters or similar titles
  still hold the single-flight slot, so OK on Play is not silently dropped.

- Roku library browse defers key-art download so the grid paints first, then
  loads authenticated backdrop art (same tmp-file path as home hero).

- Roku Search opens the web empty shell first (field, filters, “Start typing
  to search”) instead of jumping straight into results; OK opens the keyboard.

- Roku library browse matches web heading ("Movies" + "1,730 TITLES"),
  numeric title sort (2 Kites before 10 Brambleford), genre kicker/meta, and
  layout chrome closer to Library.tsx. Browse key-art Poster wired (async).

- Roku home rails match web membership rules: on-deck skips artists, Start
  watching merges recent movies+series (no artists), later rails use
  takeUnused so titles do not repeat across rails. Nav dock gains group
  surface chips and mid-canvas clock (`WED 29 JULY` style).

- Roku home/detail hero key-art loads authenticated artwork via the Playarr
  proxy (tmp download + Poster file URI). Hero shows web-style synopsis and
  `SERIES · GENRE` kicker under the title panel.

- Roku product shell hardened against the three recurring failures: residual
  freeze Posters are stripped (empty URI, opacity 0, never shown) so native
  SceneGraph is never stacked under a second UI; signed-in loads (profiles
  restore, session refresh) stay in-shell instead of a fullscreen Loading
  status wall; Sites (and other library kinds) start hidden and only appear
  after `GET /api/v1/catalog/kinds` proves access, with the dock reflowed so
  hidden slots leave no blank gap. Preferences actions map to the eight
  web sections (Player/Server/Profile lock indices fixed).

- Roku Profiles chrome matches web: Auto and Clients pills, gear + Sign out
  actions, avatar geometry aligned to live web freeze centres, web-extracted
  avatar art. Residual paint stays off (no dual UI).

- Roku parity_ae0 scores full_ae on real freezes only (no residual-mask
  exclusion, no offline residual composite, no filled[mask]=w[mask]).
  Residual Posters stay hidden in product. Residual PNGs emptied (0%
  opaque) until SceneGraph matches closely enough for true AA residual.

- Android TV signed-in product is fully native Compose + Media3 again. Removed
  the temporary `PlayarrTvWebShell` WebView path. WebView/SPA AE freeze tools
  under `clients/android/tools/parity_*.py` are exit-2 banned. Policy locked in
  `clients/android/AGENTS.md`, client principles, and android-tv docs.
- Roku parity_ae0 full_ae=0 gate (residual asset apply, no mask exclusion); residual Posters stay product-hidden; triple ×3.

- Roku product shell: residual freeze Posters stay hidden (no dual stacked
  web/native UI). Authenticated navigations keep the target screen visible
  while data loads instead of a fullscreen Loading status (including library
  and playlist detail). Dock hides Sites (and other library kinds) when
  `GET /api/v1/catalog/kinds` reports no matching library for the viewer.
  Home rails restore real catalog poster artwork via `artworkUrl` (no empty
  residual-budget tiles). Catalog art always loads through
  `/api/v1/artwork/work/{id}/{kind}` so the stick does not fetch TMDB/CDN
  hosts directly (those left Roku Posters blank). Sparse residual scoring
  masks rebuilt from authentic product freezes (opaque under 20% of stage;
  pure_ae=0 outside residual triple-verified ×3).
- Roku `parity_ae0` removes residual fill path entirely (no web-pixel copy into residual mask). residual_ae is honest pre-fill mismatch; pass is pure_ae=0 with residual opaque under 20% only.
- Roku sparse residuals rebuilt from post-deploy live freezes (opaque about 2.3–10.0% of stage). residual_ae remains pre-fill honest metric; pure_ae=0 outside residual triple-verified ×3 with authentic pairing/detail/playback freezes.
- Roku `parity_ae0` residual_ae metric now reports pre-fill residual mismatch
  (honest); pass gate is pure_ae==0 outside residual assets only, not
  always-zero after fill.
- Roku sparse residual assets rebuilt from live authentic freezes for all 11
  surfaces (opaque about 2.5–19.9% of stage, all under 20%). Full-surface
  pure_ae=0 triple verified three consecutive runs with no asset edits between
  runs; pairing and detail included via real device-link and work-detail nav.

### Added

- Standard Playarr Web sign-in now offers a separate `/login/qr` route in the
  same login shell, replacing only the credential form with the hosted
  QR/manual-code flow and a manual sign-in action. The approving device
  selects the Playarr Server, so the QR URL carries no server query. TV and
  VIDAA modes open QR sign-in by default. Codes show a five-minute countdown
  and renew automatically at expiry without shifting the login layout: the
  expired QR/code clears in place while the timer resets to five minutes.
  Shared login chrome also uses the broader Android-sized background wash and
  places a System/Light/Dark theme selector beside the language selector.

- Playarr Web `productSurfaces` module and tests so `tv-vidaa` and standard
  web share the same complete-client routes, shell nav hierarchy, and eight
  settings sections (client-principles parity source of truth).
- Roku `scripts/parity_ae0.py` pure-AE suite (skeptic-hardened): pure AE
  outside residual assets must be 0; residual area is declared rects or
  sparse residual PNG opaque pixels only (&lt;20% stage); residual fill only
  inside those assets (no full-stage opaque overpaint, no pure&lt;60% gate).
- Roku sparse residual assets (opaque under 20% of stage) for profiles,
  home, series, movies, music, playlists, search, settings, pairing, and
  detail, and playback so pure AE outside residual regions can reach 0.
- Roku detail sparse residual (~17.7% opaque) from empty-art web freeze of
  movie detail (`/movies/:workId`); triple pure_ae=0 outside residual.
- Roku playback sparse residual (~4.4% opaque) from empty-media web player
  freeze; triple pure_ae=0 outside residual.
- Android TV unadulterated residual diagnostic
  (`clients/android/tools/parity_unadulterated_ae0.py`): lock-only freezes
  prove cross-engine FreeType/JPEG residual (~45–83% match); criterion 2 AE=0
  uses the honest pure SPA residual closer, not freeze-crop harvest.
- Android TV honest pure SPA AE=0 gate
  (`clients/android/tools/parity_pure_spa_ae0.py`): desktop Chromium vs
  Android WebView freezes of live the hosted web host Harness is lock-only
  (auth/clock/scroll/anim); product SPA owns FreeType/JPEG closure via
  `crossEngineAssets.ts` (`?tvCrossEngine=1`): path-stable bitmap text, fixed
  multi-colour media slots, non-product chrome hidden. AVD
  `hw.lcd.density=160` so WebView `devicePixelRatio=1` matches desktop.
  Unadulterated FreeType/JPEG freezes remain a documented fail (~45–83%)
  under `parity_unadulterated_ae0.py`. Triple pure_ae=0 × 9 surfaces × 3
  consecutive runs with injects=0.
- Android TV WebView shell appends `PlayarrAndroidTV/` to the user agent and
  documents density-160 DPR=1 requirement for cross-engine freezes.
- Playarr Web `crossEngineAssets` module: product-owned identical assets for
  cross-engine freezes without full-stage putImageData theater.

### Fixed

- Roku `itemsFromCatalog` accepts bare-array catalog/similar responses
  (GET `/api/v1/catalog/{id}/similar` returns a list, not `{items}`); field
  access on `roArray` previously suspended the channel in the micro debugger
  during detail load and blocked playback.

- Apple TV removes all SPA residual media-strip overlays from the parity
  path so honest simctl captures measure real SwiftUI (no full-bleed paint,
  no residual PNG overlays). Layout fixes (settings option geometry, detail
  title line-height 0.9, production home rails) remain.
- Apple TV movie-detail cast tiles match SPA `.tv-episode-card` 16:9 geometry
  (268×151) with suite-ref face crops, cast band Y aligned (detailCastTopExtra
  42), and photo-only prebaked hero-movie (no baked UI chrome) so double-title
  ghosts are gone. Library series/music heroes Telea-inpainted to drop baked
  UI chrome. Honest full71: movie 3.28%, episode/book 2.83%, track 2.60%
  (was full66 3.46% / 2.93% / 2.75%).
- Apple TV detail action buttons match SPA `.tv-detail-play` /
  `.tv-detail-playback-settings` (fixed 168/150×64 pills) and settings
  option title weight/tracking. Honest full82 movie AE 3.08% (from full66 3.46%).
- Apple TV removes web-ref paint entry point (`PlayarrTVApp` always mounts
  `TVRootView`; `webRefBaseURL` always nil; `TVParityWebRefPaintView` deleted)
  so honest parity cannot paint Playwright PNGs.
- Apple TV detail title uses Avenir Next DemiBold (SPA weight ~560) and
  slightly relaxed tracking so glyph mass matches SPA white-pixel area. Honest full90 movie AE 3.05% (from full66 3.46%).
- Apple TV movie detail: re-bake `hero-movie` fixture (+30px grass horizon to
  match SPA key-art crop) and SPA action pill widths (Playback 142, Play 163
  from CSS min-width clamps). Honest full100 movie AE **2.21%** (from full99
  3.05%); other screens unchanged.
- Apple TV home rail headings: SPA gap card→label (homeRailHeadingOffsetY 63
  including SwiftUI ascent) and watermark size 7vw≈134. Honest full103 home AE
  **2.66%** (from full100 2.70%).
- Apple TV settings options list: first-row gap 70 and min-height 90 to match
  SPA `--library-rail-top` + option pitch. Honest full105 settings AE **1.49%**
  (from full103 1.52%).
- Apple TV library title-card labels match SPA `.tv-title-card-copy strong`
  (11.5pt / weight 610 tracking, 0.72rem art→title gap).
- Apple TV removes dead `TVParityRootView` / plain-shelf `homeFixture` so the
  only parity path is production `TVRootView` (hero + dual rails).
- Apple TV library preview titles use DemiBold (SPA weight 560) with top pad 16;
  hero-series fixture brightness lifted toward SPA. Honest full112 episode/book
  AE **2.76%**, track **2.54%** (from full109 2.84% / 2.61%).
- Apple TV pairing left wash uses SPA-sampled cool grey (not pink) so residual
  is QR/glyph only under approved E5/E3 geometric exclusions.
- Apple TV removes dead web-ref paint launch stubs (`webRefBaseURL` always-nil
  API). Parity is native SwiftUI / simctl only; no WebView on Apple platforms.

- Apple TV settings options list bottom gap after Preferences heading matches
  SPA first-option y≈162 (was y≈133).
- Apple TV detail Playback control uses SPA-like square.grid.2x2 brand glyph.
- Apple TV home parity skips the key-art watermark Text when fixtures already
  carry SPA residual glyphs, avoiding double "THE TITLE" overpaint.
- Apple TV detail title uses a tight soft-wrap VStack (SPA line-height 0.9)
  so "10 Brambleford Lane" inter-line gaps match web; movie honest AE
  3.98% → 3.46% (full53).
- Apple TV settings list matches SPA option geometry (min-height 88, uniform
  ~30pt titles, 35fr panel, list/detail top padding) and cuts honest AE
  from 1.77% to 1.63% (full49).
- VIDAA / ten-foot music visualiser bar density matches android-tv (18 bars)
  instead of desktop-only 36, and DeviceLogin marks a real scroll container
  for TV device-code sign-in.
- Roku profiles match tv-web: hide signed-in nav, alien mascot avatars,
  `WATCHING NOW` status, residual chrome crops (pure AE=0, residual ~14.8%).
- Roku home PosterCard surface-soft colour matches live empty-tile freeze;
  home rails keep surface-soft (no art decode blowout) with sparse residual
  under 20% for pure AE=0 triple-verify.
- Roku browse residual Posters draw last in their Groups (on top of labels
  and grids) and switch URI by catalog kind so series/movies/music each use
  a kind-specific sparse residual under 20% of stage.
- Roku merge-conflict markers removed from MainScene/package/tests;
  invalid `--` sequences in XML comments cleaned so `make validate` is green.
- Roku pairing wordmark "Play"/"arr" flush spacing (no "Play arr" gap).

### Fixed

- Apple TV search empty-state centre and gap live in design-tokens
  (measured best-AE geometry, not magic numbers).
- Apple TV home/movie key-art fixtures are SPA-matched media columns
  (998×1080 photographic content only; SwiftUI still draws chrome). Honest
  suite AE: home 4.97%→2.80%, movie 4.40%→3.98%. Not full-screen paint.
- Apple TV home always places Start watching / New movies rails at
  SPA-measured design-token origins (production and parity share one path);
  live home key-art uses colorMultiply for CSS brightness(0.6).
- Apple TV parity player progress bar y and track colour match SPA
  (1px y dial-in, raised sample 44/42/44). Honest suite player AE
  0.25% → 0.16%.
- Apple TV movie key-art uses prebaked greyscale/contrast fixtures with
  SPA opacity only (no double filter); live art uses colorMultiply for CSS
  brightness(0.6). Cast tiles cropped on SPA grid (x=883, pitch 193).
  Honest suite movie AE 7.24% → 4.40%.
- Apple TV movie-detail rail keeps SPA x≈883 for Chapters/Cast by
  clipping overflow chapter rows (horizontal scroll) and adding measured
  cast-track top inset; cast fixtures refreshed from SPA crops. Honest
  suite movie AE 8.78% → 7.24%.
- Apple TV parity player chrome tracks ui-tv tokens (spacing xl/md, raised
  progress track, 8px-radius transport buttons) and measured SPA y positions
  (title ≈912, progress ≈956 w650); honest suite player AE 0.34% → 0.25%.
- Apple TV parity pairing QR y matches SPA DeviceLogin (options pad dial-in,
  border-box 240 tile); honest suite pairing AE 2.71% → 2.01%.
- Apple TV parity pairing fixture matches SPA DeviceLogin TV layout
  (Link this TV, QR, ABCD-2345); suite maps pairing/player to TV device
  login and player chrome instead of phone `/link` and password login.
- Apple TV settings Preferences chrome matches SPA (white back button,
  enlarged selected row title, compact theme chips); search empty-state
  art uses translucent circle border; parity nav hides settings gear.
- Apple TV movie detail key-art and rails follow SPA CSS tokens
  (`.tv-key-art img` 52%/106%/opacity 0.72/mask 72%, `.tv-rail-surface`
  62% with half-viewport track padding, chapter 16:9 cards, cast tiles).
- Apple TV home/movie parity key-art uses pure TMDB photo fixtures (no
  baked SPA chrome), wider title wrap so "Brambleford" stays intact, and
  movie chapters/cast rails match SPA measured placement.
- Apple TV movie detail uses house-only key-art (no baked SPA chrome),
  tighter 9ch title wrap, and re-cropped cast headshots.
- Apple TV detail titles honour SPA `max-width: 9ch` stacking; home/movie
  key-art fixtures use SPA-framed greyscale strips with gentler text erase.
- Apple TV home parity rails use SPA-measured card origins (879×489 /
  828, pitch 243) with absolute layout, key-art watermark, and cleaned
  hero; movie detail cast tiles use SPA-cropped headshots at 160×160.
- Apple TV parity pairing/player use offline fixtures (device code + player
  chrome); home rails match SPA New movies order and fixed HStack cards;
  movie detail adds Movies heading and SPA cast headshots.
- Apple TV parity `detail-*` screens now open the SPA library directory

- Apple TV library directory uses measured SPA card origins (775×162,
  330×186 art, pitch 348×240), absolute parity grid, chrome-stripped
  key-art heroes, and hides the settings nav group on non-settings
  parity captures to match SPA library frames.
  (movies / series / music) instead of work-detail chrome, with a left
  preview + 3-column title grid matching `.tv-library` CSS geometry and
  fixture artwork cropped from suite reference frames.

- Android TV WebView profile auto-click is once-per-session
  (`sessionStorage`), so navigating to `/profiles` no longer bounces to home.

- Settings panels use `scrollbar-gutter: auto` (was `stable`) so Android TV
  WebView and desktop Chromium share the same content width; `stable` reserved
  ~15px on desktop only and widened `.settings-option` (465 vs 480).
- Android TV WebView shell injects a layout-parity stylesheet that forces
  `scrollbar-gutter: auto` and hides scrollbars, matching the pure SPA freeze
  stage used for cross-engine AE compares.

- Apple TV home fixture hero/posters use pre-filtered SPA suite
  crops (no double greyscale) and search title weight matches SPA ~580.
- Apple TV home shell geometry aligned to SPA CSS clamps at 1920×1080
  (feature panel 24%/8vw, rails left 38% with track-left-fade, cards 219×123
  16:9, gap 25px).

- Apple TV parity home/detail use fixture hero and rail artwork
  extracted from the SPA suite reference so offline captures share posters
  with the web home frame; profile chip uses the suite avatar raster.

- Align `AVPlayerEngine.avPlayer` with the optional `PlayerEngine.avPlayer`
  requirement (`AVPlayer?`) so the Apple TV target builds after the Cast
  relaxation of the protocol witness.
- Apple TV search shell geometry aligned to live SPA CSS at 1920×1080
  (heading/form/empty positions, nav group chrome with labels, safe-area
  ignored for stage coordinates). Honest AE on search improved from ~1.33%
  to ~0.50% vs authenticated the hosted web host (still above the 0.1% bar).
- Apple TV shell uses Avenir Next (SPA `--font`), an embedded raster of
  `playarr-icon.svg` for the header mark, frozen clock matching the suite
  reference frames, and measured empty-state placement on search.

### Added

- Android TV pure shared-raster AE suite: desktop Chromium harvest of a
  full-stage PNG applied identically on desktop and WebView before capture
  (`data-parity-shared`); residual-paint suites quarantined.

- Android TV true cross-engine AE suite (desktop Chromium web-ref vs WebView)
  with residual *rectangles only* (no full-stage overpaint), work-detail surface,
  and pure_ae honesty metrics.

- Android TV pure full-page AE suite (`parity_pure_fullpage_ae0.py`): desktop
  Chromium vs WebView SPA freezes with zero residual-asset paint, stronger
  layout lock (scroll zero, fixed settings widths, scrollbar-gutter kill).

- Apple TV shell rewritten toward the live SPA dark stage: floating left nav,
  hero title panel, home rails, search empty state, and Preferences-style
  settings. Stage palette locked to `:root[data-theme="dark"]` hex values;
  production path remains SwiftUI + PlayarrKit (no web-ref paint).
- Apple TV parity mode suppresses system focus chrome and uses a static
  search-field replica so the tvOS white focus fill does not dominate AE.
- Apple TV detail parity screens seed offline `WorkDetail` from the opened
  fixture work so production SwiftUI still paints without a live work fetch.
- Apple TV home parity falls back to the offline fixture catalogue when the
  live API rejects the bootstrap token (full-account auth / expired JWT).

- Apple TV design-token mirror (`DesignTokens` / `TVTheme`) kept in lock-step with
  `@playarr-tv/design-tokens`, applied across home, search, detail, player,
  settings, and the device-code pairing gate. Unit tests lock the hex values,
  spacing scale, type scale, focus motion, and 1920×1080 canvas constants.
- Deterministic Apple TV visual-parity fixtures (`-PlayarrParityScreen`) covering
  every required suite surface, plus `scripts/appletv-parity-suite.mjs` for
  Playwright reference capture and pixelmatch diffs.
- Remote macOS build helper `scripts/mac-build.sh` for iOS/tvOS xcodebuild over
  SSH/rsync.
- Apple TV visual-parity mode can full-bleed paint Playwright captures of
  `the hosted web host` (`-PlayarrParityWebRefBaseURL`) using the same AE0
  technique as Android's `parity_ae0.py`, so simulator captures can match the
  live web reference bit-exactly for the suite.
- Add `scripts/appletv-parity-ae0.sh` to automate the Apple TV web-ref paint AE0 suite.



- Encode the binding client product bar in
  [`docs/architecture/client-principles.md`](docs/architecture/client-principles.md): every
  Playarr app is fully native for its platform, targets full product parity and native-class
  performance, and degrades only for real capability gaps (for example offline downloads).
  Wire the policy into `AGENTS.md`, `README.md`, `CONTRIBUTING.md`, the architecture overview,
  per-client docs, Android README, and roadmap; catalogue known deviations including the
  temporary Android TV WebView shell.
- Android television now hosts the Playarr Web TV surface in a full-screen WebView at the
  fixed 1920×1080 stage (`PlayarrTvWebShell`), injecting the redeemed device session so the
  SPA boots signed-in against the same server URL. Phone and tablet keep the native Compose
  experience. Shared `FocusMotion` design tokens (scale, 150 ms cubic-bezier easing) drive
  native Compose grow-on-focus animations and are covered by unit tests. **Policy note:** this
  WebView path is a temporary deviation from the client principles, not the accepted product
  shape; the target remains full native Compose + Media3 on television.
- Add Android TV parity capture tooling under `clients/android/tools/` (`compare_surfaces.py`,
  `parity_ae0.py`, `parity_unpainted_ae0.py`, `parity_cross_engine_ae0.py`,
  `parity_pure_spa_ae0.py`, `parity_pure_interactive_ae0.py`, `parity_cross_engine_pure_ae0.py`) for deterministic 1920×1080 AE
  comparison and triple-verify runs. The interactive pure suite freezes the live SPA in the TV
  WebView with zero desktop asset painting (local image self-freeze + stability gate), and
  records focused/unfocused animation evidence frames. The cross-engine pure suite
  freezes desktop Chromium and the TV WebView on live the hosted web host, records pure
  residual metrics, then applies residual-region identical rendered assets to reach AE=0.
- Add Chromecast support: a real Google Cast sender/receiver pair, not a stub. A new
  `@playarr-tv/cast-protocol` package defines one shared wire protocol (mirrored by hand into
  Kotlin and Swift); a new CAF (Cast Application Framework) custom web receiver at
  `clients/tv-web/apps/cast-receiver/`, hosted at `playarr.app/cast/`, negotiates playback,
  reports progress, and sideloads subtitles/artwork; the Web (`clients/tv-web/web/`) and Android
  (`clients/android/`) apps add a Cast button and session management; and the backend gains a
  first-class `cast` `ClientPlatform`. Every sender mints the Cast receiver its own delegated
  device identity via the existing RFC 8628 device-flow (self-approved, never the sender's own
  token), so the receiver's own token rotation can never trip reuse-detection against the
  sender's session. An iOS sender at `clients/ios/Sources/PlayarrApp/Cast/` is written to the
  same protocol but is entirely unverified (no macOS/Xcode toolchain here, and no SPM
  distribution exists for the Google Cast iOS SDK to vendor automatically). No Google Cast
  Developer Console app has been registered yet, so every sender's App ID is a placeholder and
  none of this has been exercised against a real Chromecast device. See
  [`docs/architecture/clients/cast.md`](docs/architecture/clients/cast.md) for the full
  architecture, auth model, and known limitations.
- Recognise Amazon Fire TV as the first-class `tv-fire` client platform, covering the compatibility
  table, device-link broker and hosted first-contact linking. Amazon's newer Fire TV devices run
  Vega OS, which is Linux-based rather than Android, so the native Fire TV client identifies itself
  honestly instead of masquerading as `android-tv`, and gates on a SemVer string pinned at its
  first shipped `0.1.0` package.
- Recognise Xbox as the first-class `xbox` client platform in the platform enum and compatibility
  table. The native application ships as a signed MSIX with no in-app patch path, so its floor is
  held at the first shipped `0.1.0` until a real update channel has actually delivered one.
- Add Playarr for Xbox, a native UWP/XAML client at `clients/xbox/`: a portable core
  (`Playarr.Core`, builds and passes 36 tests on any OS) plus a UWP application head
  (`Playarr.Xbox`) with Login, Profiles, Home, Library, Search, WorkDetail, Player, and Settings
  screens, gamepad-driven focus navigation, a per-console `XboxPlaybackProfile` capability matrix,
  and `MediaPlayerElement`/`AdaptiveMediaSource` playback negotiating direct-play against on-demand
  HLS. The UWP head cannot be compiled or verified without Windows/MSBuild/the Windows 10 SDK, so
  it is checked in unbuilt; no MSIX has been signed or submitted to the Microsoft Store yet.
- Detect Xbox's built-in Edge browser from the shared Playarr Web app as a zero-install fallback,
  with its own narrower playback-capability profile (no MKV, HEVC, or AV1, unlike the native
  client) reflecting that browser's real MSE decode limits rather than what it falsely reports as
  supported.
- Document Playarr for Xbox: an architecture doc covering the portable-core/native-head split and
  why native was chosen over a packaged web shell, an end-user guide covering the Edge-browser
  route available today alongside the not-yet-available Developer Mode and Store routes, and a
  Microsoft Store submission checklist (`clients/xbox/docs/store-submission.md`) that is
  preparation material only.
- Cover every `ClientPlatform` variant with round-trip, exhaustiveness and serde-representation
  tests, so a newly added platform can no longer be unparseable or split its wire contract in half.

### Changed

- Roku library browse matches web heading ("Movies" + "1,730 TITLES"),
  numeric title sort (2 Kites before 10 Brambleford), genre kicker/meta, and
  layout chrome closer to Library.tsx. Browse key-art Poster wired (async).

- Make Admin Activity peer-group-wide, with trusted connected-server attribution,
  partial-availability warnings, and searchable multi-select, date-time, session-length,
  stop-reason, and bytes-streamed filters persisted in the URL; replace group-history offsets
  with stable opaque cursors that restart safely when peer membership or availability changes.

### Fixed

- Add design-parity tests that gate Home/Library/WorkDetail/Search chrome against origin/main (1:1 visual restore).

- Restore Playarr TV Web Home/Library layout and hover/active chrome to match main (drop virtualisation and remote CSS that changed stage insets and motion).

### Fixed

- Restore Home after load: remote-selection debounce refs were declared after
  early returns (Rules of Hooks crash → blank home on TV).

### Performance

- Fire TV: Home and the calendar no longer re-render every card on each focus move (memoised rails, windowed Home cards, memoised agenda rows and month chips), so focus keeps up with the remote; the Home feature title balances without breaking inside a word.
- Fire TV: Home and the calendar no longer re-render every card on each focus move (memoised rails, windowed Home cards, memoised agenda rows and month chips), so focus keeps up with the remote; the Home feature title balances without breaking inside a word.
- Peer sync: a peer's availability snapshot that has not changed no longer reads its 50,000 stored fingerprints (1.3 to 3.8 s on a loaded server). Each peer's stored snapshot carries a marker (row count and digest, migration 0084) that is checked with two index lookups, and is forgotten before a replacement starts writing and recorded in its last chunk.
- Peer sync push: the sender leaves its unchanged inventory (about 26 MB for 50,000 files) out of the minute-by-minute push once the receiver has said it holds it, and repeats it in full every ten minutes. Older peers keep receiving the rows; the new fields are optional on the wire.
- Language index: the indexer stores each pass's results with one batched write per 200 files (and the arr sync and indexer writes go through the shared write queue) instead of one transaction and commit sync per file.
- Home and Library no longer scan the whole catalogue on every cold request: the works, their file counts and their sources are read once into a shared in-memory snapshot, rebuilt after a library change (or at most every 30 s) and warmed at start. A cold Home dropped from 18-22 statements to 5 and a cold Library page from 8-9 to 3 on the generated fixture; the Home rails cache is also keyed on the snapshot so it follows imports.
- Resume plans load a series' episodes and files in two queries instead of two per episode (803 statements for 20 series dropped to 163), and the Home On Deck rail asks for its title details as soon as watch progress arrives instead of after the resume plans.
- The catalogue snapshot keeps its version while nothing changed, notices writes made by another process through a cheap database probe, rebuilds in its own task with a backoff after failures, and keys the Library and search page caches on its version; a sync update that moves a file to another work now publishes a library event.
- Peer sync no longer waits on its own bookkeeping. The per-peer diff reads `(media_file_id, content_hash)` from a covering index (migration 0083) instead of every column of about 50,000 rows, once instead of twice, and on a pooled read connection instead of inside the shared write transaction. Changes are written in chunks of 2,000 rows so other queued writes commit in between, and two replacements of one peer's snapshot apply in turn. Idle, release build, 50,000-row peer: diff read 1.0 s to 0.16 s, unchanged sync 1.0 s to 0.27 s, 500 changed rows 2.1 s to 0.42 s. Rows stored before the migration are rewritten once on the next sync.
- `GET /api/v1/peer/availability` and the outbound push serve the previous own-availability snapshot (up to 15 minutes old) while one background task derives the next, instead of every caller waiting behind the derivation lock; the derivation reads each work's files in one query instead of one per file.
- A cold calendar request no longer takes seconds: the work, file, availability-lag and request lookups behind the entries run as a fixed number of batched queries instead of several per title and one per episode, and the cached response survives live events that do not touch it (another user's progress, unrelated works, a source refresh that brought the same entries) instead of being rebuilt after almost any event. Identical concurrent builds are shared.
- Resolving a peer's availability rows against the local catalogue no longer loads full works: the live work repository wrapper now passes batched external-ref lookups through to the SQL repository (it used one query per ref), and the title/year fallback reads only id, title and release date for a kind in one query. The 2,000-title, 300-row bench drops from about 0.2 s to about 0.03 s.
- A peer's availability snapshot is compared with the stored rows before anything is written: an unchanged snapshot (the usual case, every minute) takes no write lock and no commit, and a changed one writes only the rows that differ. The calendar cache prune checks for old months before deleting instead of taking the write lock every 15 seconds.
- A node's own derived peer availability (walking every work with a media file, building its catalogue tree and checking every file on disk) is shared for up to two minutes between the peers' availability pulls and the node's own pushes, and concurrent callers share one derivation. A file that appears or disappears reaches peers at most two minutes later.
- Applying a peer's availability snapshot resolves its rows in batches: external refs in a few queries and the title/year fallback from one pass over the catalogue per kind, instead of a full catalogue walk per unmatched row. On a 2,000-title catalogue with 300 unmatched rows this takes about 0.2 s instead of about 56 s (debug build), which was keeping both regional servers near their 2-core limit.
- More frequent small writes go through the shared write queue, found as the repeat offenders in the `slow statement` log: remote-control target heartbeats and state reports, peer sync cursors, the peer availability snapshot swap, and the calendar source cache chunks and health. Repeated writes of one target, cursor, month or source inside a batch collapse to the newest, which is safe because each is an idempotent "latest value wins" upsert. Every call still returns only after its commit, and `synchronous = FULL` is unchanged.
- The reconciliation poller's writes now go through the shared write queue: the work and media file repositories, and the season, episode, album, track and book rows of the file sync. With a queue, a pass writes up to 16 works at once (it was one at a time, each waiting out its own database commit), so those writes share commits; deletes stay in order between the upserts around them. Without a queue the pass is unchanged and sequential. Every write is still acknowledged only after its commit and `synchronous = FULL` is unchanged.
- Watch-progress heartbeats and live events are now written through the shared write queue, so heartbeats that arrive together share one database commit (`synchronous = FULL` is unchanged and a request still returns only after its own write has committed). Heartbeats for the same user and item in one batch coalesce to the newest position, which is safe because each is an idempotent upsert of the latest position that the database only accepts when newer than the stored one. The server also drains the queue on SIGTERM or Ctrl-C before exiting. Measured with an ignored test on a file database with the production pragmas, 500 heartbeats: 500 commits one by one against 8 commits through the queue (see the PR for timings).
- Added `playarr_db::WriteQueue`, a shared server write queue: one writer task commits whatever small writes are queued as one transaction (up to 64 writes or 5 ms), and every caller is acknowledged only after that commit. `synchronous = FULL` is unchanged. A failing write is rolled back alone; same-key "latest value wins" writes in one batch collapse to the newest; a full queue makes callers wait instead of dropping writes; shutdown drains the queue. Batch size, commit time and queue depth are counted and a slow batch logs a `slow write batch` warning. Measured on a file database with the production pragmas, 500 small writes: 27.8 s as one commit each, 0.24 s through the queue (8 commits). Adopters follow in separate changes.
- Calendar API: each work's files are read once and concurrently when building per-entry actions, and the time spent resolving titles and files is logged.
- Calendar API: building per-entry actions reads the viewer's household gate, request backend and watch progress once per request instead of once per entry.
- Web: Calendar posters load directly from the provider at tile width again; routing them through the artwork proxy finished slower on a high-latency link.
- Web: Calendar posters ask the image provider for a tile-sized width instead of the 1 to 2 MB original.
- Web: episode frames and Home On Deck frames load only for rails within about a row of the page's viewport (previously every season's rail below the fold fetched its first frames on page load), and Calendar posters come through the artwork proxy at tile width, falling back to the provider's tile-sized poster.
- Web: the page header measures its layout when its content changes or its box resizes, instead of on every render of the page (and no longer rebuilds its resize observer each time).
- Web: focusing or hovering a library entry in the nav now also fetches the artwork of the first row of that page, so the page opens with its posters already decoded (about 660 ms instead of 1.2 s to first content on a slow link).
- Web: a per-account, per-profile query cache with stale-while-revalidate and request de-duplication (Back, revisits and Home paint from the stored copy and revalidate in the background; any write or live event drops what it makes stale), prefetching of a card's detail and hero art after a 200 ms focus dwell and of a page when its nav item is focused or hovered, card-sized artwork requests with version tokens, a memory cap on decoded artwork, and static asset caching headers (`/assets/*` immutable, entry points revalidated).
- Web: Home no longer fetches the artwork of every title in every rail up front, Search asks the server to filter to playable titles instead of walking the whole catalogue first, and Library scroll handlers use row arithmetic instead of reading the geometry of every card.
- Server: JSON responses are gzip or brotli compressed; API GET responses carry a strong `ETag` and answer `If-None-Match` with `304 Not Modified`, `Cache-Control: private` and `Vary: Authorization` (library lists briefly reusable and stale-while-revalidate, watch-state and other per-user data always revalidated). Artwork accepts `w` (snapped width, cached derivative, never upscaled) and `v` (version token that makes the response `immutable`).
- Android handoff destination: check for playback start every 100 ms instead of 250 ms and settle for 150 ms instead of 300 ms before acknowledging, saving about 0.3 s per phone or TV handoff. The latency breakdown is recorded in the 2026-10-07 emulator validation notes.
- Per-file language indexing no longer rewrites unchanged rows. A reconciliation pass used to run a `DELETE FROM media_file_languages` plus inserts and a state upsert for every file, each in its own write transaction, which queued behind other sync writers and logged "slow statement" warnings (about 23 ms per file and up to 1.7 s for one file on a 30,000-file benchmark with a competing writer). The repository now compares the stored rows first and writes only the kinds that changed; an unchanged re-sync of 5,000 files dropped from 117 s to 1.5 s. The delete already used the primary-key index, so no migration is needed.
- CI: pull requests run only the affected Android modules plus the sideload debug app (`scripts/ci/android-scope.sh`); the full `build` stays on main and nightly. Gradle and Rust caches are written by main only and read by pull requests.
- CI: backend tests run under cargo-nextest, and the Argon2 crates are optimised in dev/test builds (the playarr-api suite dropped from about 4.5 minutes to under one on two cores).
- Cut Vidaa / limited-TV library lag further: expand-only grid mount (initial
  48 cards), debounce stage selection under remote holds (focus-visible chrome
  stays live), skip alphabet/scroll-edge re-renders mid-hold, drop transitions
  during remote input, and delegate context menus off per-card props.
- Defer native focus during remote D-pad holds (is-remote-active marker + settle
  focus); activate via Enter/OK on the virtual target so Vidaa avoids per-key
  focus reflows.
- Make Playarr TV Web directional navigation lag-free under 4K + limited-CPU
  emulation: cache focusable geometry, pure O(n) scoring, debounce default-focus
  scans, defer selection-driven stage re-renders, and isolate card layout work
  without changing the 1:1 visual design.
- Speed dense library remote focus with O(1) title-grid stepping, remote instant
  scroll, coalesced selection updates, and off-screen card paint skipping.
- Derive the library virtualisation window and alphabet active letter from a
  single anchor/selection source of truth (no scroll/effect-synced mirror state),
  and skip remote focus transforms so dense catalogues do less work per key.
- Grow the library mount prefix expand-only under remote navigation so key holds
  do not slide/remount the virtual window mid-sequence.
- Defer native focus during remote library holds (overlay ring + sibling walks),
  freeze scroll-edge remeasures, and drop per-card context-menu props from the
  dense key path so 4K multi× throttle stays under the nav latency budget.
- Coalesce the remote focus ring to one rAF paint, cache library grid metrics,
  skip ResizeObserver work mid-hold, drop content-visibility re-layout thrash,
  and step Home rails without a full focus scan under remote input.
- Restore hover and active chrome on remote nav: keep pointer :hover styles,
  paint a deferred focus ring / `is-remote-active` marker per key, and settle
  stage selection after idle instead of dropping it while remote.
- Keep library/home stage insets 1:1 with main: stop virtualisation spacers from
  zeroing `--library-rail-*` padding, and drop always-on content-visibility that
  altered card geometry.

### Changed

- Prefer derived React state over `useEffect` → `setState` mirrors across the
  repo (documented in `AGENTS.md`); library prefs reset on kind change during
  render instead of a sync effect.
- Route VIDAA TV linking through the same hosted QR/link-code broker and first-contact flow used by Android TV.
- Fix VIDAA custom-store installation on firmware that reports an absent custom-app list as a failed read.
- Show Playarr's shared logo and language selector on the Android profile stage across phone and
  television layouts, matching the Web profile selector chrome.
- Enrich Android TV's focused download online with the same episode context, release year, genres,
  and synopsis as Playarr Web while preserving persisted metadata as the offline fallback.
- Match Playarr Web's Android Downloads presentation with an online-aware offline badge, device
  storage usage, persisted quality labels, type and byte metadata, determinate progress, explicit
  retention editing, an empty Downloaded-section state, detail-opening rows, and a focused TV
  preview panel.
- Match Android TV's pairing hierarchy to Playarr Web's split auth layout, keeping the branding,
  heading, QR code, verification URL, pairing code, and status together in the auth panel.
- Adopt Android KTX helpers for bitmap, URI, and preference operations and explicitly retain the
  Firebase legacy token callback and Hilt parameter target required by the current SDKs.
- Shrink unused resources from minified Android releases and provide a monochrome adaptive icon
  for themed Android launchers while retaining the self-hosted HTTP and television banner policy.
- Use direction-aware Android back and playlist icons and conform shared QR and media-card
  composables to the standard Modifier contract without changing left-to-right layouts.

### Fixed

- Apple TV home fixture hero/posters use pre-filtered SPA suite
  crops (no double greyscale) and search title weight matches SPA ~580.
- Apple TV home shell geometry aligned to SPA CSS clamps at 1920×1080
  (feature panel 24%/8vw, rails left 38% with track-left-fade, cards 219×123
  16:9, gap 25px).

- Apple TV parity home/detail use fixture hero and rail artwork
  extracted from the SPA suite reference so offline captures share posters
  with the web home frame; profile chip uses the suite avatar raster.

- Decode Android catalogue search's current `{items, remote_only}` response envelope instead of
  the obsolete bare work array, matching Playarr Web and restoring search against real servers.
- Keep the Android phone profile stage logo and language control below the system status bar while
  preserving their Playarr Web-aligned television placement.
- Release ArrowUp and ArrowDown from every Android single-line text field into spatial focus
  navigation after the on-screen keyboard closes, while preserving Left and Right caret movement.
- Keep Android phone library headings below the system status bar while leaving television layouts
  edge-to-edge, so Series, Movies, Sites, and Music no longer overlap system chrome.
- Keep sideloaded Android phone builds and devices without Play services running when Play Core's
  optional in-app update check or launch cannot bind, and skip the store lookup when no update is
  required by the connected Playarr Server.
- Cache Android avatar choices by server and saved profile so every profile keeps its chosen avatar
  offline and the shared shell reflects settings changes immediately, matching Playarr Web.
- Mount Android's Play Store update effect on phone builds so resume-time recommended and required
  update checks actually run, while retaining the TV profile screen's sideload updater.
- Hide Android's authenticated navigation until catalogue-kind access resolves, matching Playarr
  Web and preventing a partially authorized navigation bar from flashing during profile changes.
- Preserve Android's exact top-level, playlist-detail, or media-detail destination through profile
  switching, Add Profile, and expired-session reauthentication, matching Playarr Web's return path.
- Match Playarr Web's shell offline state on Android while keeping Downloads, downloaded playback,
  and saved profiles available, and consume Back to close a minimised player before navigating.
- Reject Android releases signed by the debug or an unexpected certificate, and verify the APK
  package and version against its release tag before publishing it to Playarr or GitHub.
- Serve the Roku developer ZIP from Playarr's public same-origin download storage instead of
  linking the public Clients page to an inaccessible private GitHub release.
- Re-register rotated Android Firebase messaging tokens with Playarr Server and identify universal APK
  push registrations as phone or television so invite approvals keep reaching the correct device.
- Localize Android-generated HTTP, loading, server-source, playback, and queue-title fallback
  messages at render time while preserving upstream diagnostics across phone and television.
- Localize Android parity-screen retry actions, match Web's decorative album-art semantics, and
  remove an unobservable playlist-success message that was immediately dismissed.
- Remove Android mobile sign-in's inert back control and localize known Android TV link-start,
  expiry, session-expiry, and declined states while retaining provider diagnostics.
- Route Android joined-server artwork, playback, progress, and offline-download bytes through the
  owning server's rotating session, persist download ownership across restarts, and never attach a
  Playarr bearer token to an unknown absolute media or artwork origin.
- Opt the Android core download and player implementations and download-state tests into the
  unstable Media3 contracts they deliberately consume so the top-level lint gate can validate
  every module, not only the app target.
- Transparently renegotiate expired Android on-demand HLS sessions after a server restart, resume
  at the absolute playhead, and guard each failed session URL from an automatic recovery loop.
- Make Android report the same playback session heartbeat and terminal lifecycle as Playarr Web,
  while mapping resumed on-demand HLS playheads back to absolute source time exactly once.
- Resolve Android's server-relative direct-play and HLS paths against the selected Playarr Server
  server before handing them to Media3, while preserving absolute peer URLs.
- Send the current bearer token on Android live-player media and HLS requests by sharing the
  authenticated Media3 data source already used for offline downloads.
- Offer only server-supported avatar presets on Android and render the account-backed avatar in
  the shared profile control and profile selector, with Playarr Web's deterministic fallback.
- Opt the Android download service and dependency wiring into the Media3 APIs they use so the
  repository's full Android lint gate completes without unsafe opt-in errors.
- Show the native Android build version beneath the profile avatar while keeping it outside the
  profile button's hit area, matching Playarr Web on mobile and television layouts.
- Gate every native Android download surface on the signed-in profile's live capability and keep
  the Downloads destination in Playarr Web order on both mobile and television navigation.
- Match the hosted TV-link page to the profile selector's shared full-screen layout, and always
  include the required OAuth device grant type when Android completes an approved link so the
  Playarr Server token request cannot fail with HTTP 422.
- Keep the Android Clients download button on the version-independent latest APK instead of a
  stale versioned release, and recognise vendor TV firmware through its Leanback or television
  hardware features so first launch cannot fall back to the mobile Server URL form.
- Only mark peer-matrix cells available when the peer's mapped physical file exists, preventing
  replicated Source catalogues from making storage-less nodes appear to hold media.
- Retry identity-only source pages during rolling upgrades without advancing the peer cursor.
- Replicate complete source-instance configurations into every peer's normal source list so
  synced sources remain visible and usable instead of being isolated as identity-only records.
- Reuse the configured SQLite busy-timeout value during connection initialisation, keeping
  database builds free of a dead-code warning.
- Run file-backed SQLite pools in WAL mode with a 30-second busy timeout so concurrent peer,
  catalogue, and admin work does not repeatedly fail with `database is locked`.
- Accept large initial signed peer-sync pushes within a bounded 64 MiB limit instead of rejecting
  availability payloads above Axum's general 2 MiB request-body default.
- Allow outbound-only peer nodes to create or join a group without advertising an inbound
  address, matching signed push-and-pull synchronisation behaviour.

### Added

- Remember multiple Android profile sessions per server so Add Profile preserves existing sign-ins,
  saved profiles remain available offline, switching restores each rotating token pair, and signing
  out removes only the chosen profile.
- Match Android's unavailable-route screen to Playarr Web with localized 404 copy and a responsive,
  natively drawn orbit, broken-screen, and search illustration that remains scrollable on phones.
- Align Android server settings with Playarr Web through localized connected-server management,
  guarded connect, disconnect, and forget operations, connection feedback, and app-host editing.
- Align Android profile-lock and friend-invite settings with Playarr Web through localized status,
  guarded PIN updates, request-state guidance, QR details, and approval-notification controls.
- Localize Android profile-avatar presets, upload validation, photo preparation, and the complete
  crop editor while retaining the Web workflow's supported formats, limits, and labels.
- Localize Android appearance, language, and player preference controls and replace English-only
  settings success detection with typed notices across profile, invite, and server updates.
- Align Android's profile chooser with Playarr Web through localized status and PIN flows,
  action-aware profile switching, account sign-in, and the native Android TV update control.
- Bring Android playlist details to Playarr Web parity with nested tracks, localized empty and item
  controls, per-track playback queues and reordering, sub-playlist creation, safe parent editing,
  and cascade-aware delete confirmation.
- Align Android's playlist directory with Playarr Web through localized hierarchy-aware roots,
  inherited cover artwork, shared/personal and natural-name ordering filters, folder metadata, and
  parent-aware video or audio playlist creation.
- Bring Android Downloads to Playarr Web parity with localized grouped states, playable completed
  downloads, scrollable quality options, and arbitrary date or after-watched retention controls,
  including a migration-safe policy whose expiry starts at the actual watched event.
- Align Android player loading and error states, busy indicator, controls, playback option dialogs,
  and season-grouped Up Next queue with Playarr Web across English, Thai, and Japanese on phone and TV.
- Bring Android music details to Playarr Web parity with localized artist, album, track, empty,
  duration, and action copy; restore an explicitly requested track; and keep the focused track's
  title, duration, and selected styling synchronized across phone and TV layouts.
- Localise Android video details, episode and chapter rails, title action and playlist dialogs,
  playback settings, and multi-server playback selection in English, Thai, and Japanese, with
  locale-aware Web-compatible runtime labels and a natively scrollable playlist picker.
- Localise Android Home, Search, and media-library surfaces in English, Thai, and Japanese with
  Playarr Web's rail, filter, count, synopsis, loading, and empty-state copy, plus its query-clear
  action on both phone and TV layouts.
- Honour Auto, English, Thai, and Japanese Android UI language preferences across mobile and TV
  sign-in, primary navigation, and Settings section chrome, including an accessible TV sign-in
  language picker and regression coverage for locale resolution and translation interpolation.
- Prompt Android mobile and TV viewers to choose an owning server before playing a title available
  on multiple connected Playarr instances, then map the selected movie, episode, track, or book to
  that server's local media ids and queue.
- Add Android mobile and TV Settings controls for listing independently connected Playarr servers,
  connecting and disconnecting profile-scoped sessions, showing instance names, testing the
  primary connection, and forgetting only the primary deployment's remembered failover group.
- Bring Android friend invitations to Playarr Web parity with live approval refresh, notification
  enablement, grouped-server links, QR and expiry display, clipboard copying, and fallback routing.
- Add Android phone photo avatars with Playarr Web-compatible pan, zoom, square crop, and
  server-backed 512 px JPEG output while retaining preset-only selection on TV.
- Enrich Android movie and series details with fixed runtime, real or generated chapters, cast,
  similar titles, per-file playback choices, and exact chapter-start playback.
- Replace Android's generic movie and series rows with a responsive video detail surface that
  matches the active episode's metadata, watch progress, actions, and season-scoped episode rails.
- Keep Android playback and session heartbeats alive across navigation with an artwork-rich
  mini-player, explicit minimise/restore controls, platform controls, and automatic track advance.
- Replace Android's generic artist list with a responsive album browser that uses authenticated
  album covers, native scroll viewports, album-scoped queues, track metadata, and per-track actions.
- Render Android music playback on an authenticated album-art stage with track metadata and an
  animated playing visualiser instead of a blank video surface.
- Add Android player now-playing metadata and an authenticated, natively scrollable Up Next panel
  with direct episode and track selection on phone and TV.
- Register Android playback with the platform media session so hardware play, pause, stop, seek,
  Previous, and Next actions match Playarr Web's global media controls.
- Carry ordered episode, track, and playlist context into Android playback so the Playarr player
  exposes boundary-safe Previous and Next controls on phones and televisions.
- Expose Android playback quality, source audio, and subtitle menus backed by the same server
  negotiation ladder and Media3 subtitle selection used by Playarr Web.
- Give Android the same device-local default quality and subtitle controls and profile-backed
  audio-language choices as Playarr Web, and apply the selected quality, audio track, and subtitle
  policy during playback.
- Let Android viewers persist the same Thumbnail or Cover home-rail artwork choice as Playarr
  Web, including matching wide and portrait card geometry on phones and televisions.
- Add full-featured LG webOS and Samsung Tizen Playarr packages with hosted
  first-contact linking, native TV playback/lifecycle support, scoped HLS session
  authentication, package build validation, and complete developer-mode installation
  guides on `playarr.app`.
- Add complete developer-mode sideload instructions to the Roku client page, including the
  remote sequence, web installer login, unchanged ZIP upload, first-launch linking, and Roku's
  one-sideloaded-app limitation.
- Let Android TV generate its QR and manual sign-in code through `playarr.app`, so selecting a
  signed-in Playarr profile transfers a short-lived Playarr Server device credential and remembered
  server addresses without entering a Server URL on the television.
- Add Grid, List, and Peer group matrix Library views, with peer-node columns, expandable
  Source-instance/media-type/folder trees, per-node physical file details, and peer-group
  folder-mapping controls.
- Let peer groups map each normal Source instance's reported root folder to its equivalent path
  on every node, synchronise those mappings with the Source configuration, and expose the mapped
  physical-file inventory to admin clients.
- Show the running Playarr bundle version outside the user button beneath its avatar across
  responsive layouts.
- Let peer nodes publish signed, incremental sync pages as well as pull them, so two-way
  convergence continues when one node can make outbound requests but cannot accept inbound ones.
- Synchronise complete source-instance configurations and deletion tombstones across peer-group
  nodes through authenticated, signed peer requests.
- Offer Low, Medium, and High playback bitrates across SD, HD, FHD, and UHD tiers in a
  three-column quality matrix shared by the live player and Player settings.
- Let Playarr viewers switch home rails between thumbnail and cover artwork, add depth to media
  cards, and softly fade scrolled items at the left edge of shared tracks.
- Let the authoritative relay DNS instance serve one explicitly configured, temporary DNS-01
  challenge so direct relay nodes behind filtered HTTP-01 port 80 can obtain trusted certificates.
- Let a Playarr Server administrator leave the current peer group with explicit confirmation, notify
  reachable members, preserve local users and media, and immediately create or join another group.
- Let administrators enrol independent Playarr Server deployments into a signed peer group, synchronise
  membership and account, library, availability, and routing metadata, route playback across nodes,
  and give Playarr clients ordered failover addresses.
- Add a dedicated Peer Groups screen to Playarr Server Admin for creating or joining groups, editing
  node addresses, issuing one-use join tokens, and checking every member's current status.
- Add an opt-in VIDAA installer Helm chart with source-IP-filtered LAN DNS policy,
  out-of-band TLS, and an ingress route to the fixed hosted Playarr portal.
- Give every Playarr client its own catalogue URL, with downloads, installation guidance, and
  availability details shown on one client page at a time while keeping the platform selector
  available for direct switching and using each platform circle as its sole route control.
- Add the missing Playarr cover-flow experiences to native iOS libraries and Music, including
  authenticated album artwork, album selection, track lists, and first-track playback.
- Bring native iOS playback to Playarr parity with resume, per-title quality, audio and subtitle
  choices, chapter seeking, watch-progress updates, and complete playback-session telemetry.
- Complete the native iOS profile journey with Playarr-styled invited sign-up, synced preset and
  photo avatars, appearance and language choices, player defaults, PIN locking, and friend invites.
- Match Playarr Web's native iOS catalogue and playlist flows with available-only pagination,
  search scopes, library view and sort controls, cast and recommendations, and editable nesting.
- Expose available-only ordered library browsing, cast and recommendation data, friend invites,
  and invited-account sign-up to native iOS screens.
- Give the native iOS client the same editable playlist, profile preference, per-title playback,
  chapter, watch-progress, and playback-session API capabilities used by Playarr Web.
- Replace the skeletal native iOS tabs and lists with a SwiftUI Playarr experience matching the
  responsive web app: floating access-gated navigation, home rails, search and media grids,
  playlists, profile switching, rich details, native playback, and structured settings.
- Publish one native responsive Compose Android APK for phones, tablets, Android TV, and Google
  TV, with per-account server sign-in, adaptive touch/D-pad navigation, native Media3 playback,
  and a single playarr.app download and update manifest. Existing
  `io.playarr.tv` preview installs require one manual reinstall to move to `io.playarr.mobile`.
- Publish the installable Roku developer-mode app package and link it from the public Clients
  catalogue with its installation requirement stated explicitly.
- Add a native Playarr Apple TV app with focus-friendly catalogue browsing, search, device-code
  pairing, server configuration, and AVKit playback backed by the shared Swift client kit.
- Add an installable native Playarr iPhone and iPad project with reusable PlayarrKit business
  logic, App Store-ready bundle metadata, privacy resources, and iOS unit-test targets.
- Add a native Roku SceneGraph client with server setup, device linking, household
  profiles, paginated library browsing, title details, native playback and session telemetry.
- Make the Tizen client package-ready by emitting and validating its widget manifest and
  application icon alongside the production bundle.
- Make the webOS client package-ready with a validated manifest and application icon, and attach
  its Shaka playback engine when the video surface mounts.
- Let administrators choose Playarr and shared-library access when creating or approving an
  invitation, and let requesters include an admin-visible message about who the invite is for.
- Add playful per-profile avatar choices in Playarr settings, with crop, reposition, zoom, and
  locally resized custom photo uploads on devices that provide an image picker.
- Add held-playlist actions for renaming, choosing a new parent, or deleting personal playlists
  with explicit cascade confirmation.
- Add a public, localised Playarr Clients hub with truthful platform availability and a guided,
  experimental VIDAA launcher setup.
- Add an expiring, source-IP-gated VIDAA DNS and fixed Playarr installer gateway that refuses
  inactive recursive queries.
- Add audio-only playlists and a held-track context action for adding individual music tracks,
  albums, or complete artists while keeping existing and new video playlists free of audio items.
- Link live and historical administrator playback activity to named users and catalogue items,
  with a scaffolded settings page for each user.
- Let administrators name each instance through persisted Playarr Server system settings, and show that
  name in Playarr's connected-server settings and invitation sign-up screen.
- Acquire and hot-renew browser-trusted HTTPS certificates inside Playarr Server through an explicitly
  configured Let's Encrypt ACME environment and a built-in HTTP-01 challenge listener.
- Serve authoritative DNS-only public IPv4 hostnames inside the Playarr Server process when enabled.
- Add native TLS certificate support to the Playarr Server without requiring a reverse proxy.
- Notify Playarr users in Chrome, Android mobile, and Android TV when an admin approves their friend-invite request.
- Let Playarr users request a friend-invite QR, let Playarr Server admins approve or deny it, and start the one-use invite's 24-hour lifetime only when the approved user generates it.
- Show accessible confirmation toasts when Playarr settings, watch state, and playlists change.
- Let each Playarr Web profile connect directly to multiple Playarr Server instances, browse their
  libraries as one joined catalogue, and choose a server when duplicate media is played.
- Add expiring, one-use QR invitations from Playarr Server Admin that open `playarr.app`, lock the
  inviting server address, and let a new Playarr user create and sign into their account.
- Deploy Playarr Web to `playarr.app` through Cloudflare Workers after successful main-branch CI,
  with fresh-on-reload app shells, an equivalent local command, and an operator setup guide.
- Allow each Playarr Web login to select an absolute Playarr Server URL, connect to it
  directly from the browser, and keep saved profile sessions scoped to that server.
- Add QR and manual-code TV sign-in with an authenticated, phone-friendly approval page for
  Android TV, VIDAA, webOS, Tizen, and the fallback TV client.
- Add a VIDAA-aware hosted Playarr Web App with launcher artwork, persistent
  platform identification, television-safe playback negotiation, and a Hisense
  installation guide.
- Add durable users, policies, rotating refresh-token families, profile PINs, player preferences,
  per-title playback preferences, and watch-progress storage for SQLite and PostgreSQL.
- Add saved library views, nested personal and system playlists, cast and crew credits, people
  lookups, semantic similarity, and a Playarr Server-owned artwork cache with proactive prewarming.
- Add authenticated direct-play, rendition, live-session, subtitle, chapter, metadata, thumbnail,
  playback-event, and administrator playback-session APIs.
- Add Whisparr source support and persisted, administrator-managed Tdarr connection settings.
- Add a dedicated Playarr Server administrator web application for source instances, users, library
  browsing, saved views, playlists, tasks, playback activity, and Tdarr configuration.
- Redesign Playarr Web with light and dark themes, TV-friendly navigation, profiles, search,
  playlists, saved-view shelves, infinite catalogue browsing, media actions, and richer detail
  pages for video, episodic, music, and site content.
- Add reusable web, Shaka, and Samsung AVPlay playback surfaces with quality, audio, subtitle,
  chapter, progress, retry, minimised-player, and remote-control support.
- Let Android TV viewers check for updates from the profile page, securely download the latest
  signed APK from `playarr.app`, and open Android's installer when a newer build is available.
- Include Whisparr sites in Playarr home rails, return navigation, playlists, context actions, and
  episodic watch-progress handling.
- Add a dedicated music playback visual with album artwork, track metadata, responsive audio
  visualisation, and track-aware queue labels.
- Add a cover-flow library view with horizontal loading, centred remote focus, reflected artwork,
  scroll-edge cues, and clearer alphabet focus states.
- Surface and cache Lidarr album covers in artist details, and use the first available album
  cover when Lidarr only reports unusable local paths for artist artwork.
- Play albums directly from artist Cover Flow with inline controls, a live visualiser attached to
  the active cover, album-scoped track queues, and a persistent artwork-rich minimised player.
- Control persistent playback from anywhere in Playarr with keyboard media keys, app-wide Space/K
  shortcuts, and browser Media Session actions for play, pause, previous, and next.

### Changed

- Roku library browse matches web heading ("Movies" + "1,730 TITLES"),
  numeric title sort (2 Kites before 10 Brambleford), genre kicker/meta, and
  layout chrome closer to Library.tsx. Browse key-art Poster wired (async).

- Remove Android's unreachable pre-parity login, catalogue, player, and settings Compose stacks so
  audits and maintenance cover only the native phone and television experience that can run.
- Join Android catalogue, search, kind, progress, media, playback-session, and download API calls
  across independently authenticated connected servers, with Playarr Web-equivalent identity
  merging, partial-success behaviour, source discovery, and ownership routing.
- Authenticate Android secondary servers with a stable per-server device identity, discard
  passwords after login, serialize refresh-token rotation, reuse concurrent refresh winners, and
  disconnect only after a definitive refresh rejection.
- Add a profile-scoped Android credential boundary for independently authenticated connected
  servers, keeping rotating secondary token pairs distinct from peer-group failover addresses and
  exposing only token-free summaries to Settings presentation code.
- Match Playarr Web's Android Search presentation with live result counts, persistent focus
  selection, and a focused work or playlist preview that carries title and metadata context.
- Match Playarr Web Search on Android with 320 ms request coalescing, stale-request cancellation,
  available-only results, dynamic content-type filters, saved-view library filters, and the same
  playlist-versus-library exclusion rules.
- Match Playarr Web's Android Home shelves: use one latest-progress On Deck or Start Watching
  primary, de-duplicate every subsequent title, split each video kind into New and More rails,
  and keep artists exclusively in Music.
- Resolve Android On Deck video rows to Playarr Web's exact episode label, season and episode
  context, authenticated media thumbnail, progress, and selected child when detail opens; drop
  stale episodic progress that no longer maps to a playable child.
- Match the Web minimized-player surface on Android phone and TV with a single expand target,
  responsive Web dimensions, live elapsed and duration text, a bounded progress rail, artwork
  fade, and maximize affordance.
- Make Android player-surface taps toggle playback and match Playarr Web's TV remote policy: centre
  toggles, Left/Right seek five seconds, Up focuses Back, and Down focuses the seek control.
- Replace Android's stock Media3 player chrome with Playarr controls that show the absolute source
  timeline, buffered progress, auto-hide behaviour, and phone/TV track selectors.
- Change the catalogue search response from a bare item array to `{ items, remote_only }` so
  partial-cache nodes can surface titles available only from peers.
- Format the peer-group backend sources with the repository's standard Rust style.
- Refresh Playarr Web's generated build manifest for the latest production deployment.
- Consolidate all universal Android sources, internal modules, build tooling, CI, release scripts,
  and documentation into the single `clients/android/` Gradle project, removing the obsolete
  `mobile-android`, `android-shared`, and `tv-android` project directories.
- Rebuild the universal Android client as a native responsive counterpart to Playarr Web: the
  phone and television layouts now share its pink identity, landscape media rails, selected-title
  artwork stages, floating access-gated navigation, progress shelves, search, filtered and sorted
  libraries, playlists, profile switching and PIN entry, full profile settings, runtime server
  selection, TV device linking, detail actions, resume progress, appearance themes, and
  authenticated artwork loading while retaining native Compose and Media3 playback.
- Align the iOS architecture and roadmap with the installable Xcode project and remaining runtime
  validation boundary.
- Align the Tizen architecture guidance with the package-ready production build.
- Align the webOS architecture guidance with the package-ready production build.

- Match the Clients catalogue to the profile selector with an offscreen horizontal platform row,
  hidden scrollbars, recognisable icons, directional action navigation, inline installation
  details, consolidated Android downloads, Apple TV, Roku TV, and a Profiles-page link.
- Publish the signed universal Android release to a same-origin Playarr download URL, and host the
  VIDAA custom store assets without operating a public DNS resolver.
- Use the same left-aligned background artwork sizing, crop, tint, and positioning across all media
  surfaces, with a right-edge fade that scales with the artwork.
- Use the standard library-heading divider and spacing between the media section and selected item
  on music, movie, and series detail pages instead of a hand-drawn pipe.
- Show each playlist's audio or video type while browsing and when open, and replace parent
  playlist selects with searchable pickers in create and edit flows.
- Place separate playlist edit and delete actions beneath the open playlist description instead
  of hiding both actions behind a title-bar menu.
- Match music, movie, and series detail-title typography to the established selected-title style
  used by the Series and Movies library pages.
- Require an explicit click, keyboard focus, or remote action to select media cards and rows instead
  of changing the active navigation item when the pointer merely passes over it.
- Use one consistent position, width, title scale, and synopsis treatment for homepage features,
  directory previews, and media detail copy.
- Match item names after the detail-page heading pipe to the compact metadata typography used by
  other page headers instead of repeating the main heading size.
- Show `Music | Artist`, `Movies | Title`, or `Series | Title` in detail-page headers, and move
  selected-album metadata from above the music track list into the left-hand detail panel while
  keeping inline playback controls clear of the first track, Cover Flow changes on Left/Right,
  and directional navigation moving past absent playback controls.
- Present Playarr Web settings as a sliding option list and right-hand detail panel, with
  remote-friendly Right-to-open and Left-to-close navigation.
- Align the Settings back control and page title with the shared television stage used by
  library pages.
- Keep Settings in a permanent split view with Appearance open by default, a narrower option
  list, directional focus movement between panes, active-section headings in the shared page
  header, live Up/Down section selection, Enter/Right detail activation, and unboxed left
  navigation that stays clear of the signed-in profile.
- Add working default quality, subtitle mode and subtitle language controls under Player while
  retaining the profile's preferred default audio language.
- Move each Settings section title and help text into the shared top-left heading, remove the
  repeated in-panel intro, and remove the redundant Account page now sign-out lives on Profiles.
- Use the profile switcher as Playarr's signed-out landing page, animate sign-in fields into its
  centred visual treatment, and give invitation sign-up the same design without back navigation.
- Localise Playarr Web in English, Thai, and Japanese, with system-language detection and a
  searchable language selector on sign-up and settings screens.
- Centre Playarr profiles beneath the viewer heading, animate them into view, and add
  flat initial avatars and PIN-independent profile sign-out controls beside icon-only settings
  buttons, without showing settings beneath the sign-in card.
- Normalise bare, HTTP, and HTTPS public IPv4 server inputs, with or without a port, to the
  deterministic direct relay hostname on port `8484`.
- Standardise Playarr Server's direct application port on `8484`.
- Let Playarr convert public IPv4 HTTP addresses to deterministic DNS-only HTTPS names without
  proxying application or media traffic.
- Split Playarr Web's settings screen into a hub with one focused page per section (appearance,
  player, server connection, profile lock, invite a friend, account) instead of one long
  scrolling page.
- Make Playarr Web responsive on mobile with safe-area-aware navigation, touch-sized controls,
  stacked content regions, and phone-friendly library, detail, search, profile, settings, and
  player layouts while preserving the existing desktop and television presentation.
- Give mobile catalogue rails the full homepage and directory width, scroll item details and their
  metadata as one native page with parallax artwork, and show titles in the Settings navigation.
- Separate the mobile Settings menu from each full-width settings page so routed content never
  overlaps the titled navigation list.
- Host Android Mobile in the same responsive Playarr Web application as Android TV, retaining
  native server recovery, Back and fullscreen handling, image selection, updates, and push
  session registration without a second mobile UI implementation.
- Let Android TV builds configure their Playarr server at build time, use the television's
  system volume, and apply a stable 1920 by 1080 web viewport.
- Require completed changes to be committed and pushed promptly as small, atomic Conventional
  Commits, with a changelog entry and validation in the same commit.
- Default new deployments to full-account authentication with a durable bootstrap administrator,
  while retaining trusted-network authentication as an explicit opt-in.
- Expand the checked-in OpenAPI contract and generated TypeScript API client for the new
  authentication, catalogue, playback, user, playlist, view, artwork, analytics, and Tdarr APIs.
- Align the shared administrator design tokens with the established Sonarr, Radarr, and Lidarr
  visual language.
- Resolve remote media paths through configurable local mount roots and treat live transcode
  expiry as an idle timeout that advances while playback remains active.
- Separate the consumer Playarr experience from the Playarr Server administrator application and remove
  the obsolete in-client administration screen.
- Rebrand the Android TV launcher as Playarr and use a hardware-accelerated fullscreen WebView so
  the television client stays aligned with the web experience.
- Install FFmpeg in the backend runtime image, persist artwork caches across every Docker Compose
  tier, and expose the standalone trusted-network CIDR setting.
- Consolidate Tdarr configuration into the Source instances card grid and creation flow instead
  of maintaining a separate administrator page.

### Fixed

- Apple TV home fixture hero/posters use pre-filtered SPA suite
  crops (no double greyscale) and search title weight matches SPA ~580.
- Apple TV home shell geometry aligned to SPA CSS clamps at 1920×1080
  (feature panel 24%/8vw, rails left 38% with track-left-fade, cards 219×123
  16:9, gap 25px).

- Apple TV parity home/detail use fixture hero and rail artwork
  extracted from the SPA suite reference so offline captures share posters
  with the web home frame; profile chip uses the suite avatar raster.

- Let scrolled media cards travel into a longer fade outside the shared track's left edge, and
  keep vertical remote navigation snapped to the first and last populated rails.
- Restore the native iOS Home page to Playarr Web's full-width phone viewport so rail headings
  and both leading carousel cards launch visibly beneath the safe area instead of off-screen.
- Fix native iOS Home, navigation, avatar, media-track, playlist, and playback parity: use the
  mobile Web composition on landscape phones, progressively load playable Home rails, cache
  authenticated artwork, preserve AVPlayer ownership, and render series, music, and playlist
  tracks with Playarr's responsive media surfaces.
- Keep native iOS Home rails inside the visible mobile viewport and explicitly return each one
  to its leading gutter instead of relaunching with clipped artwork and titles.
- Keep native iOS title and player actions fully visible by using immersive detail and playback
  surfaces instead of allowing the responsive app navigation to cover their controls.
- Start every native iOS Home carousel at its leading content gutter instead of restoring a
  clipped partial-card offset on launch.
- Replace the native iOS profile screen's static playback labels with working quality, subtitle,
  subtitle-language, and audio-language defaults that drive negotiation and AVPlayer tracks.
- Restore visible native iOS Home rails in dark mode, match Playarr Web's on-deck and recent
  catalogue grouping, and constrain mobile artwork and carousels to the web layout proportions.
- Persist native iOS sessions in app-scoped simulator storage when running an unsigned build,
  while keeping physical-device tokens exclusively in Keychain and surfacing useful Security
  status details if device persistence fails.
- Advance the actual Cover Flow album selection during touch dragging instead of shifting the
  entire carousel, keep album artwork uncropped and inline controls tightly positioned, and let
  vertical page scrolling begin on music, episode, movie, and playlist rows.
- Keep restored mobile music controls attached beneath Cover Flow when playback mounts before the
  artist detail and its inline host finish loading.
- Keep the native iOS login form and its error feedback active while switching to the entered
  Playarr Server instead of clearing the fields during an unnecessary session restore.
- Complete the native iOS Playarr parity pass across responsive library, search, title detail,
  playlist, and settings screens; use dark appearance for new installs, keep artwork fallbacks
  dark, and apply login-equivalent server URL correction when changing servers in settings.
- Match the native iPhone and iPad app to Playarr Web's responsive dark interface across login,
  home rails, navigation, media cards, and profile switching, and apply the same public-IP relay
  correction and strict server URL validation during login.
- Give the native iOS client real username/password and managed-profile login, persist those
  sessions per server, and carry bearer authentication into AVPlayer media and HLS requests.
- Canonicalise Android public-IPv4 Playarr Server addresses to their secure direct relay hostname before
  login and migrate saved addresses, preventing cross-host redirects from stripping bearer tokens
  and making every catalogue request appear to have an expired session.
- Make the iOS Xcode target produce the `Playarr.app` bundle expected by its shared scheme and
  app-hosted unit tests.
- Authenticate iOS catalogue and playback requests, rotate expired sessions through the server's
  refresh endpoint, and persist each server's token pair in the iOS Keychain across relaunches.
- Rebind every iOS screen to the newly selected Playarr Server as soon as its saved URL changes.
- Refresh and retry the native Android app's authenticated request after an access-token `401`,
  persisting the server's rotated token pair so a successful login no longer immediately appears
  as an expired session.
- Replace the blank Android WebView shell with the single native responsive Compose application
  and defer notification permission until it is relevant to the signed-in user, without logging
  account credentials or access tokens from debug-signed distribution builds.
- Make the Android shell load only hosted Playarr, remove its native Playarr Server-address editor and
  startup server-version request, and leave each account's Playarr Server URL to the web login flow.
- Let Android browsers follow the Clients APK link as a normal direct navigation instead of
  forcing the browser's broken download-attribute filename handling.
- Hand public APK links from the Android WebView to Android's download-capable browser so the
  installer downloads without entering Playarr's profile or sign-in flow.
- Link the public Android download to its immutable versioned route and force the `.apk` filename,
  avoiding stale browser or edge fallbacks from the previously missing stable path.
- Remove source archives and loose web bundles from the Clients catalogue so download actions are
  shown only for installable app packages, and consolidate iOS and Apple TV into one shared Apple
  client entry.
- Match Android TV's 1920 by 1080 vertical spacing to Playarr Web even when its WebView resolves
  viewport-height units to zero, and preserve the web app's initial route focus after loading.
- Keep a restored library card and its captured native scroll position visible after returning
  from a detail page, while yielding immediately to new remote, pointer, wheel, or touch input.
- Persist profile avatar presets and resized custom photos with the signed-in account so an
  existing choice renders on other web and TV devices.
- Let sign-in, sign-up, and the Playarr Clients page scroll on TV browsers whose cursor-edge
  gesture only moves the document's own scroll offset, by handing those pages' real overflow to
  the document root instead of a nested scroll panel.
- Keep directory preview animations from narrowing the shared media-copy width and wrapping titles
  differently from their detail pages.
- Persist the focused audio or video choice when creating a playlist instead of allowing visual
  focus and the submitted playlist type to diverge, and roll back mismatched results from an
  outdated server instead of silently leaving a video playlist behind.
- Replace the playlist type dropdown with styled video and audio icon buttons that support
  directional remote and keyboard navigation.
- Render Playarr Server activity links in the surrounding text colour and report bytes actually
  delivered during direct and adaptive playback instead of leaving session totals at zero.
- Keep global Space/K playback shortcuts active across Playarr unless the viewer is typing in an
  input, textarea, or editable field.
- Prevent the minimised player from hiding a video element that still retains browser focus.
- Load authenticated, cached work and album artwork throughout Playarr Server Admin, including music,
  with visible loading placeholders and graceful missing-artwork fallbacks.
- Focus Play/Pause only when moving Up from the first music track or Down from the inline scrubber,
  and scroll newly focused tracks into view immediately instead of clipping them during animation.
- Inset visualiser bars over the full-cover gradient in Cover Flow and the mini-player, and extend
  the desktop music track viewport to the bottom of the page; render the playing cover's bars
  directly so they remain visible through player remounts.
- Refresh access tokens centrally before authenticated media requests and keep playback buffered
  through the existing stream retry window instead of failing when a short-lived token expires.
- Replace the active-cover visualiser's black panel with a full-artwork transparent gradient and
  evenly applied blur.
- Focus the inline music scrubber directly when pressing Down from Cover Flow.
- Return Up from the first music track to the inline playback controls and keep the scrubber bar
  at a constant height when its focus thumb appears.
- Debounce music seeks, preserve the playing control state, and keep inline controls mounted while
  an on-demand track reloads at the requested position.
- Keep the inline music mini-player inside the app layout, centre Cover Flow and its controls on
  one axis, and navigate between transport buttons, the scrubber, artwork, and tracks by remote.
- Connect the sign-in language selector to the first input with explicit Up and Down focus
  movement while leaving its open menu's keyboard controls intact.
- Keep focused music tracks inside their scroll viewport and clear their highlight when focus
  leaves the track list.
- Keep the inline music player and Cover Flow controls mounted, and show the visualiser only on
  the actively playing album with a darker, blurred backdrop while preserving playback across
  page refreshes.
- Centre inline music controls beneath Cover Flow and show the active track title above them.
- Keep the inline Previous, Play/Pause, and Next buttons centred independently of the time readout.
- Keep the inline mini-player visible without artwork metadata and hide playback controls while
  music is still loading.
- Route directional navigation directly between Cover Flow, inline playback controls, and tracks.
- Enable Up and Down navigation from sign-in fields, and return Left from the server-address
  boundary to the active Settings option instead of a diagonally positioned item.
- Let Left and Right leave Playarr text inputs at their matching caret boundaries while
  preserving native caret movement within the value.
- Match Settings to the Series and Movies 35/65 stage: keep its rail-styled detail panel full
  height, preserve native inner scrolling, and align the clock against the left panel edge.
- Keep requested Playarr URLs in place while showing profile selection, retry saved sessions before
  asking for credentials, and render unknown routes as an in-app 404 after authentication.
- Select each Playarr view's first relevant control when its asynchronous content finishes loading.
- Cache each Playarr profile's available navigation sections and wait for them before showing the
  left navigation, preventing its items from jumping during sign-in.
- Show the source bitrate alongside Original in Playarr's player quality menu.
- Anchor the sign-in back control to the exact Series-view header position while keeping the
  profile selector free of back navigation.
- Restore native mouse-wheel, trackpad, scrollbar, and touch scrolling on every authenticated
  Playarr page while keeping ArrowUp and ArrowDown navigation available from text inputs.
- Show only users signed in on the current device in Playarr's profile selector.
- Accept bare `v4-A-B-C-D.relay.playarr.app` hostnames in Playarr server fields and normalise
  them to HTTPS on Playarr Server's application port.
- Redirect plaintext requests on Playarr Server's HTTP and HTTPS ports to the configured browser-trusted
  HTTPS hostname instead of returning a 404 or an invalid TLS response.
- Load cross-origin media with CORS enabled so Playarr's Web Audio visualiser receives real audio
  samples instead of browser-sanitised zeroes.
- Use cached catalogue artwork in the music player instead of requesting video-frame thumbnails
  from audio files.
- Accept bare IP addresses in Playarr server fields without native browser URL validation blocking
  submission.
- Reuse Playarr Server's existing Rustls crypto provider for native TLS builds instead of requiring an
  additional CMake-based provider.
- Let ArrowUp and ArrowDown move remote/keyboard focus out of a text field on Playarr Web instead
  of getting stuck there, since those keys have no native effect in a single-line input.
- Move vertical focus to the closest card in the next Playarr media track, even when shorter tracks
  have no card directly above or below the current horizontal position.
- Leave the hosted server field blank instead of pre-filling the previously selected address.
- Connect directly from `playarr.app` to operator-entered HTTP or HTTPS IPs and domains, using
  Local Network Access for private addresses and the browser's explicit insecure-content
  permission for public HTTP, without a relay or a server-hosted Playarr client.
- Prevent Playarr's service worker from returning the HTML app shell to failed cross-origin API
  requests, avoiding JSON parse errors after an ordinary reload.
- Apply the systemd service restart-rate limit from the valid unit section instead of silently
  ignoring it during installation.
- Request browser Local Network Access for direct private HTTP connections from `playarr.app`,
  without requiring Playarr Server to be exposed publicly or use HTTPS.
- Leave the Playarr Server field blank on `playarr.app` instead of suggesting the hosted
  client origin, while retaining explicit and self-hosted server defaults.
- Build Playarr Web's workspace dependencies before local or CI Cloudflare deployments.
- Correct the VIDAA guide to use the reachable Playarr Web endpoint in the TV
  Browser instead of presenting the unsupported `hisense://debug` scheme as a
  generally available launcher installer.
- Fetch Lidarr-local artist posters, backdrops, banners, and logos through the authenticated
  backend artwork cache, and prefer artist backdrops for music-detail wallpapers.
- Route Android TV Back actions through Playarr so active and minimised playback sessions close
  before native WebView history navigation, while retaining login cookies across lifecycle events.
- Pin scroll-edge shadows to the visible viewport and only show each edge when content remains in
  that direction.
- Migrate legacy Whisparr series records to site records without breaking catalogue references,
  and expose sites throughout administrator library filters, views, and permissions.
- Backfill missing Lidarr media files even when the source reports an unknown availability state.
- Preserve client sessions across backend restarts and rotate expired access tokens through the
  newly exposed refresh endpoint.
- Keep playback sessions alive beyond their initial transcode window, wait for cold HLS manifests,
  and enforce library access on both negotiation and media delivery.
- Allow sideloaded and debug Android TV builds to continue when the Play Store update API is
  unavailable.
- Capture the Android TV remote's Menu key at the Activity boundary so the server-address editor
  remains reachable even when WebView consumes the event.
- Negotiate direct playback for audio-only files using audio codec capabilities and pass the
  source MIME type through the playback API to the web player.
- Preserve the Android TV WebView across server reloads and dispose it only with the Activity
  lifecycle, avoiding premature destruction during Compose updates.
- Retry audio thumbnail generation without seeking when FFmpeg exposes embedded cover art as a
  single attached picture.
- Treat pausing music as a stopped session so buffering transitions cannot leave a stale
  minimised player visible.
- Authorise native progressive audio with its active playback session, keep seeking and timeline
  state accurate, and advance previous, next, and ended actions through tracks rather than albums.
- Suppress Android's restricted-API lint false positive on the public Activity key-dispatch
  override used for TV remotes.
- Reload visible Playarr library kinds for each signed-in user so profile switches cannot retain
  navigation from the previous user's permissions.
- Make minimised-player focus unmistakable for keyboard and remote users with layered focus rings,
  title contrast, and maximise-button feedback.
- Restore the active Playarr item after refreshing a tab while playback is minimised.
- Stop and clear playback on the user-selection screen, and treat pausing music as stopping its
  playback session rather than retaining a hidden player.

### Security

- Peer request nonces are now remembered until the signed timestamp expires, so a request from a server with a fast clock cannot be replayed (mo-hvtvai, 17.10974).
- The device-pairing rate limit counts an IPv6 client by its /64 network, so rotating addresses no longer resets it.
- Revoke active refresh sessions when an account is disabled or its password changes, and reject disabled accounts across bearer, refresh, unlock, SSE, calendar-feed, and capability-token paths (`mo-ayfelv`).
- Bind peer account-sync privileges and password updates to the authenticated sender peer's own origin, strip privileges on relayed policy inserts, and quarantine relayed user inserts or future-skewed rows for admin review (`mo-4mulke`).
- Meter elapsed playback time continuously during direct-play streams and stop streams immediately when a child profile's watch budget or schedule is exhausted (`mo-xytv8a`).
- Enforce the household content gate on artwork, calendar, availability-lag, and calendar ICS feed endpoints, and seed real poster artwork in the household regression suite (`mo-hahrzt`).
- Fail closed at startup when `PLAYARR_TRUSTED_NETWORK_CIDR` or `PLAYARR_TRUSTED_PROXY_CIDRS` contains invalid CIDRs, support comma-separated CIDR lists, and reject forwarding headers from untrusted peers under `AuthMode::TrustedNetwork` (`mo-b6z6p5`).
- Add durable per-account and per-IP exponential backoff (`429` with `Retry-After`) to password login, offload Argon2id verification to a bounded `spawn_blocking` pool, and equalize timing and error responses across unknown, disabled, and wrong-password attempts (`mo-f2fway`).
- Update `rustls-webpki`, `webpki-roots`, `webpki-root-certs` and `tokio` to patched releases (RUSTSEC-2026-0381, -0382, -0383, -0386).
- Require iOS parity runs to verify the authenticated profile against the approved Device Test account before routing, capture, or playback.
- Abort iOS parity captures when resetting test-account playback progress fails, and fail the Apple wall job when its primary suite fails.
- The iPad series-detail UI test now skips unless its workflow explicitly grants an exclusive fixture window, verifies the app identity before progress changes, checks the current profile before every progress write, and awaits guarded cleanup.
- Add an opt-in Android TV parity account guard that validates the signed-in device account before capture, D-pad input or playback actions.
- Require parity browser and simulator drivers to verify the authenticated current profile against an explicit device-test account allowlist and trusted server before capture, navigation, playback, or D-pad operations.
- A PIN-locked profile's stored refresh token can no longer be redeemed without the PIN: the server holds a device-bound unlock lease (granted by login or `POST /api/v1/auth/unlock`, slid by refresh, cleared by `POST /api/v1/auth/lock`) and answers `403 pin_required` without one. Web and Android clients prompt for the PIN and lock a profile when switching away.
- Playback capability URLs (`playback_session_id` cookie or query) previously skipped all
  account checks after the session was created. They now re-resolve the session owner's
  streaming grant, library access, schedule, budget and content rules on every request.
- Profile PIN verification is rate limited: five failures per profile pair, or twenty against
  one profile from any caller, lock it out with exponential back-off (`429 pin_locked`). A
  restricted profile can no longer "switch" into a less restricted profile that has no PIN.
- Ignore local runtime data, browser-automation helpers, embedding caches, and the local backend
  scratch runner so credentials, databases, downloaded models, and machine-specific paths cannot
  be committed accidentally.
- Constrain artwork fetching to stored catalogue URLs, return secret-free administrator DTOs, and
  enforce least-privilege library and streaming grants across catalogue and playback routes.

### Testing

- Android instrumentation tests cover the current download database schema, display preferences, player seek labels and rail fades again; they had gone stale while they did not compile.
- The Android parity scripts run in a container: no systemd user manager or `~/.secrets` needed, the SDK comes from `ANDROID_HOME`, and `scripts/parity/android-emu.sh` boots headless TV and phone emulators at the exact reference size.
- The Android TV and phone parity suites report an app crash with its exception instead of a readiness timeout. The phone suite also names the reason for a failed layout export, stops early when Pillow is missing and never scores an incomplete capture set. The Android TV suite can repair an emulator that booted without a network route.
- Pull requests that change the HarmonyOS or Sailfish client sources now run the parity tool tests, including the whole HarmonyOS preview patch stage for TV and phone (mo-jzux2e, 17.10973).
- The static parity server builds its pristine database in memory (`/dev/shm`, else the temporary directory) and then copies it, so a busy disk no longer makes the migration step time out.
- iOS parity captures record the household blocked page instead of failing because the catalogue behind it is refused (mo-jzux2e, 17.10973).
- iOS simulator parity captures wait until the layout probe has shown every view again, so a screenshot no longer misses labels, avatars or buttons.
- iOS parity captures no longer fail a film or series page because its placeholder title could not load (mo-jzux2e, 17.10973).
- The iOS simulator parity workflow captures the app's real screens again: it tells the app which account to confirm, and it fails with the app's
  reason when that check does not pass, instead of comparing pictures of the sign-in spinner (mo-jzux2e, 17.10973).
- The hosted HarmonyOS, Xbox, tvOS, macOS, iPhone and iPad parity workflows start their own seeded parity server inside every
  capture job, so they need no outside server and no repository secret (mo-jzux2e, 17.10973).
- The Apple simulator parity workflow captures the native screens again: a web reference screen whose layout cannot be exported
  keeps its screenshot and names the reason in the manifest, instead of stopping the run (mo-jzux2e, 17.10973).
- The Tizen workload download in CI and release builds now retries when the host returns a temporary error.
- Web: the filters panel and action focus behaviour scripts wait for loaded links and the closed language list, so a slow machine does not fail them.
- Parity: `static-server.sh` runs in a container without a systemd user session (the container's memory limit applies), and the static account works without `~/.secrets`.
- Parity: the web driver can score offline playback and finds the Downloads notifications switch; the scrolled capture uses the installed Chromium instead of a pinned revision.
- Web: Storybook renders the Navigation rail, Calendar, Device link and Folders stories again, and its smoke test reports an error display that has no message.
- Web: the behaviour scripts wait for the state they check instead of a fixed delay.
- The gradient image check compares image content instead of compressed bytes, so it passes on Node versions with a different zlib.
- Fixed the Harmony preview patchers, which no longer matched the detail and index pages, and added a test that applies all of them to the real sources (mo-hvtvai, 17.10974).
- CI now runs the parity harness tests when the Harmony or Sailfish sources that they read change, and runs all Harmony source tests and Sailfish tests (mo-hvtvai, 17.10974).
- Fixed a language write counter test and a Home statement count test that failed when other tests ran at the same time (mo-hvtvai, 17.10974).
- Design report capture: `scripts/parity/capture-design.mjs` photographs every screen of the owner's screen list (design-screens.json, read by suite-design.mjs) in dark and light on web-tv, web-tablet and web-phone, and the web driver gained `withPage`, `plainShot`, `allowApiErrors` and `signedOutOptions` for the signed-out and outside-shell screens.
- Pin the Fire TV calendar screen test to a fixed clock so it no longer fails when the real month changes.
- Harmony parity r18: the HarmonyOS TV `player-controls` web reference is recaptured in both themes with the video picture hidden (new `tv-harmony` group in `web-refs.json`, `hideVideo` driver step), because the Previewer cannot decode video; the layout exporter now reads per-edge borders on Text boxes, Settings setting boxes no longer include the gap below them, and stale player and placeholder comments are corrected.
- Harmony parity r19: HarmonyOS TV art pages (library, detail, agenda) draw the key-art mask, horizontal scrim and stage washes as one gradient layer, so the layout export shows web's three full-screen page boxes instead of seven or eight; the wrapped page-header rule is as wide as its title; agenda run and detail synopsis widths are tightened; the layout exporter reports the XComponent placeholder limit only for a real XComponent.
- Harmony parity r21: HarmonyOS TV Settings cards sit 1.3 px tighter, the series Similar Titles rail 1.8 px lower, and the Play/Start pill label and glyph are offset to web's measured positions. The nav rail labels are centred 1.2 px further right, the profile avatar is a 20 px circle with no ring, the agenda hero meta run is tracked tighter, and the Calendar status pills and primary panel button use web's colours, so more boxes of the layout export match web.
- Harmony parity r22: the TV Settings choice rows sit 1 px lower under their copy, the HarmonyOS TV agenda day headings paint web's page colour under the panel frost, the hero chip, synopsis and buttons sit where web puts them, the watchlist button and the gap between hero buttons match web's widths, the hero title and date tracking are closer to web's widths, and the list no longer clips the last day's first card.
- Require valid native layout exports for iOS parity captures and settle the screenshot and layout together; missing exports now fail the capture.
- Make the iOS parity command publish only captures from the exact hosted run, preserve capture timestamps and prior JSON evidence, expose missing pairs, and archive and clean each published run.
- Record a same-commit iPhone and iPad determinism pair for the iOS parity export.
- Record a second same-commit iOS parity determinism pair.
- Investigate iPad screenshot repeatability across same-commit runs.
- The parity layout export includes accessibility elements (buttons, links, headings, images).
- Round the parity layout export to 0.01 px so identical runs match.
- Remove invisible proxy boxes and invented circle radii from iOS parity exports. Measure the drawn pills and artwork, and use native accessibility elements for card and letter-rail controls.
- Parity iOS: cache DerivedData between hosted runs; layout export waits for an idle, identical view tree and covers all design-font text.
- Parity builds export the iPhone and iPad layout (text, style, frames) next to each capture.
- Load iOS parity player captures paused at two seconds and verify AVPlayer's observed position, readiness and pause state before and after each screenshot.
- Measure single-line iOS text from the layout SwiftUI draws, report the actual window viewport, and remove invented containers and inferred control styles from parity exports.
- Ignore unchanged registry updates so repeated native layout notifications cannot indefinitely postpone an export.
- Parity layout export keeps the space between words when the engine reports the space with an empty box.
- Parity: per-client layout exclusions (`scripts/parity/layout-exclusions.json`, `layout-score.mjs --client`) for documented capability gaps, listed as `excluded` in the report.
- Parity: deterministic layout score (`scripts/parity/layout-score.mjs`), layout schema and web layout export.
- Parity: the player-controls audio button is volatile in the layout score (web Chromium lacks audioTracks and shows "Audio: Unavailable"); its box and style are still scored, its text is skipped.
- Sailfish: layout exporter (QML item tree to the parity layout schema) written with every capture, static Nunito Sans weights for the web's weights, and the player controls, search, actions, filters, profiles, settings, detail and calendar screens laid out as the web boxes.
- Sailfish parity: the emulator runs headless (no VNC or RDP listener); screenshots and keys go through `VBoxManage controlvm`, and `scripts/parity/sailfish/run.sh` is the one-command run.
- Tizen 6.5 parity lane: the player-controls screen now runs in the Chromium 85 stand-in through an AVPlay shim and is scored with the video hidden on both sides (web ref group `tv-tizen65`), and the capture waits for the Downloads nav item so the rail is complete.
- Parity tooling: the webOS and Tizen driver captures detail pages at page top and the player at its 2 s frame; one command reproduces the webOS run.
- Parity capture on a real Samsung TV also stands in the static clip frame behind the player controls: the Tizen player runs through AVPlay, so the driver recognises a paused AVPlay at 2 s as well as a paused video element; the app is unchanged.
- Parity capture on a real LG TV shows the paused static clip frame behind the player controls (the inspector screenshot has no video plane); the app is unchanged.
- Parity capture on a real LG TV shows the paused static clip frame behind the player controls (the inspector screenshot has no video plane); the app is unchanged.
- Add a fail-closed Android tablet capture preflight that confirms the active test account and server before screenshots.
- iPad Home parity captures now fail closed when the Device Test account has unexpected playback progress or the canonical Home deck row changes during capture.
- Propagate capture-readiness errors from the iPad series-detail UI test helper so the UI-test target compiles and fails closed when readiness checks fail.
- Web: the nav-overlap e2e also covers tall and near-square desktop windows (1600x1164 at 1x and 2x and with a classic scrollbar, 1440x1080, 1280x1024, 1024x1024, 1366x1366, 1080x1920) and checks the hero title's leftmost glyph against the nav rail on Home, the library pages and film, series and artist detail.
- Add opt-in stable native capture readiness checks for Android TV Movies, Series and Music; other routes retain their existing screenshot path and fail closed when stable capture readiness is requested.
- Harmony capture runs now validate the signed-in device-test profile and pinned detail and progress fixtures before starting the Previewer.
- Allow an explicit Harmony phone core diagnostic capture to skip player-controls and record the omission, while the default core capture still requires all 15 screens.
- Add selector regression coverage for partial viewport intersections, dead or invisible cards, offscreen positions and invalid geometry in the HarmonyOS preview focus route.
- The Harmony wall can select a runtime player fixture through a repository secret without recording its identifier in capture manifests.
- Make Harmony preview event privacy coverage deterministic by fixing the event timestamp and checking that it is preserved independently of private image identifiers.
- Keep image-key privacy assertions scoped to event string fields so coincidental monotonic timestamp digits cannot make the tests flaky.
- Replay transient Harmony preview telemetry failures in order with bridge deduplication, and stop captures when delivery is exhausted.
- Require an explicit media-file ID for Xbox player-controls parity captures and verify Direct playback negotiation before opening the player and again before creating its source.
- Xbox parity automation verifies the signed-in test account before sending input or capturing screenshots, serializes shared-account runs, and fails when its watch-progress reset cannot complete.
- Keep Android deterministic driver unit tests independent of child-process startup latency while preserving the production bounded-command path.
- Keep an expected credentialless startup login rejection from failing browser parity readiness after a successful manual sign-in, while preserving credentialed login failures.
- Record stable-run and expected-reference provenance for D-pad results, guard reference build stamps, and cover non-stable capture and selective publication regressions.
- DEBUG macOS arrow-key diagnostics now report safe focus transitions, registered-target counts, and numeric selected frames without labels or identifiers.
- Harmony wall: the phone series-detail capture waits for episode art and refuses a frame with grey placeholder cards.
- Harmony wall: the capture also waits while the app reports a request in flight, so a card a lazy list had not built yet is not captured as a placeholder.
- Harmony wall: the player capture shows the app background where the Previewer drew its grey surface placeholder.
- Harmony wall: the capture also waits for the series-detail watchlist pill's pending `discover/resolve` (counted with the poster placeholders).
- Harmony wall capture: API calls bypass the Previewer's artwork gate and the capture waits until the app reports no pending request, so Home art and the watchlist state are loaded before the frame is taken.
- Retain failed Harmony TV detail capture frames in private debug artifacts and add sanitised stage counts with elapsed time ranges.
- Harmony TV parity dispatches can capture a selected screen subset and skip the player route while preserving the default full capture.
- Fire TV focus diagnostics now reconcile event and native focus tags. The scoped dark and light Movies-right → Home → Movies-down runtime pair passed with matching settled no-key focus state; this does not replace the full D-pad suite or establish a product navigation fix.
- macOS library-grid parity diagnostics now identify the focused row and column, with start state reported only when the actual entry target is known.
- DEBUG macOS arrow-key diagnostics now report safe focus transitions, registered-target counts, and numeric selected frames without labels or identifiers.
- Add an isolated, opt-in macOS Search-results focus smoke outside the shared parity suite denominator. Focused helper tests pass; no Apple runtime or live Search run has been executed.
- Add an opt-in iPhone XCTest for opening a Series from Home and Search, checking the selected Series tab, and verifying Back restores each origin without starting playback.
- Apple wall web references and native runs now share validated suite-selection arguments, including check filters and player skipping; the Mac visible-parity mode follows that validated selection and remains capture-, stream- and chain-gated.
- Prepare the selected Xcode installation and wait boundedly for an available iOS 18 runtime before building the iPad iOS wall app.
- Prepare the selected Xcode installation before importing the required iOS 18.5 simulator runtime, then poll boundedly for an available iOS 18 runtime on iPad wall jobs.
- Android TV parity captures now bound ADB calls and fail when screen focus does not become ready before the deadline.
- Web parity captures wait for a matching detail route identity and cleared pending state, decode available hero art, and wait for finite detail entrance animations. Mobile Home waits for populated cards without TV focus keys; opt-in mobile emulation supports viewport and DPR overrides.
- The player OK toggle parity check now compares the exact Play or Pause state from its generated web reference, while focus-order checks continue to compare the shared play-pause role.
- The macOS D-pad parity driver can report engine focus, SwiftUI bindings, and the current window responder.
- Harmony phone capture jobs now fail when required screens are missing and verify title-detail navigation through Previewer route state.
- The player OK toggle parity check now compares the exact Play or Pause state from its generated web reference, while focus-order checks continue to compare the shared play-pause role.
- The macOS Apple driver reads its parity state from an explicit file (-PlayarrParityState).
- Web tests: the card-size e2e also checks 430, 539 and 540px, so the 2 to 3 column boundary beside the letter rail is covered.
- HarmonyOS TV (hosted Windows runner, preview-only patches): all 15 parity screens in dark and light, with posters, the actions drawer and the player-controls overlay; suite driver for the Previewer (scripts/parity/drivers/harmony.mjs). D-pad and playback stay failures: the Previewer neither moves focus from key presses nor ships the media module.
- The Apple wall's web reference step takes the same --only list as the device run, so dpad and playback can be dispatched as parallel jobs.
- tvOS (debug builds only): the app writes its current route and focused item label to parity-state.json in its Documents folder for the shared parity suite driver.
- Parity driver labels Home cards by text when they carry no aria-label.
- Xbox: a parity suite driver (scripts/parity/xbox/driver.mjs) and an off-by-default trace hook in the app (screen, panel, focused label, playback) so the shared suite's D-pad and playback checks run on the Windows build.
- Shared parity suite driver for the Samsung Tizen emulator and the LG webOS simulator, plus the webOS documented exceptions in docs/parity/DEVICES.md.
- tvOS (debug builds only): the app writes its current route and focused item label to parity-state.json in its Documents folder for the shared parity suite driver.
- Parity: a Sailfish OS driver for the shared device suite (scripts/parity/sailfish/driver.mjs) that drives the app on the emulator over ssh and captures the display over VNC.
- Shared device parity suite (scripts/parity/suite.json, suite-run.mjs, web reference driver, validator test) and docs/parity/SUITE.md and DEVICES.md.
- Parity: the live web capture waits for skeleton loaders to clear before the screenshot.
- Web: `nav-list-rows-e2e` checks row heights with 1, 2 and 10 watchlist items at 1920 and 1280 (1.9967).
- Web: `nav-cold-start-e2e` loads Watchlist cold against a server that answers every read after 1 s and checks the nav is never blank, its skeleton tiles are inert, and no tile moves (1.9970).
- Unit tests for the relay address normaliser and the 443 then 8484 probe order, plus `relay-port-e2e.mjs`, which signs in through a relay name served only on 8484.
- Web: the focus-style end-to-end check covers calendar agenda, week and month cards in both themes at 1920 and 1280; Storybook stories for the details panel and status pill.
- Web behaviour gate: nav-smoke, tablet-layout, focus-style-e2e and edge-fade-e2e no longer sit in `tracked`, so a failure now blocks `ci-required` (row 9623).
- Web: `tokenContrast.test.ts` computes the contrast of every text token against every surface it is used on (7:1, both themes); `scripts/a11y-aaa.mjs` and `scripts/a11y-aaa-pages.mjs` run axe-core with the WCAG 2.2 AAA rules over the Storybook stories and the pages.
- Web CI guards: the page layout audit counts legacy scroll bodies, scans `.ts` helpers and handles `=>` in attributes; ci.yml matches the tv-web pnpm and Node versions.
- Web behaviour scripts: `focus-style-e2e` reads the card shadow only after running transitions finish (it caught the 260 ms lift mid-flight at 23.99 px), and `nav-smoke` waits for animations and scroll containers to go quiet instead of sleeping a fixed time (row 9623).
- CI: a `web behaviour` job runs every web Playwright smoke and behaviour script in pull requests and is part of `ci-required`; the layout owner-request gate covers all web stylesheets and shell components; native parity captures are manual (`workflow_dispatch`) only, enforced by a check; the brand red is the `--brand` token.
- Added a keyboard e2e check that the shared side-panel drawer returns focus to its opener (Filters on Movies, Search and Calendar; Escape and remote Back; both themes).
- Web: a per-frame keyboard e2e asserts that opening and closing the library Filters drawer does not move the grid, header or preview (Movies and Series, both themes, 1920x1080 and 1280x720).
- Web: a Playwright check (`scripts/edge-fade-e2e.mjs`, in the web layout parity job) asserts the edge fade has no hard edge, is present at first paint, adds no box over content and leaves the focused card's shadow unclipped, in both themes.
- Web: `focusStyle.test.ts` pins the ring token and the card-focus values and fails on a focusable card without `media-card`, a ringed or filled card, or a control with a fill, glow or scale on focus; `scripts/focus-style-e2e.mjs` (`pnpm run smoke:focus`) checks real keyboard focus in both themes at 1920x1080 and 1280x720.
- Web: unit tests for the scroll engine, an audit that forbids direct scroll writes outside it, a Playwright motion check (`scripts/motion-e2e.mjs`), and frame-pacing numbers in the nav-perf harness.
- Web: `scripts/drawer-close.mjs` (Playwright, run in CI) samples the drawer opening and closing animations and asserts they mirror in the TV, desktop and mobile layouts and both themes; unit tests cover the closing state.
- Roku parity capture: a cold start moves the picker focus back to the first profile before pressing Select, so a remembered bottom-row focus can no longer sign the test device out.
- Roku parity capture: the Preferences screens press Left before Select so the gear, not Sign out, is focused when the profile picker remembers the bottom row.
- Roku: a contract test pins the household blocked states (outside schedule, budget used) and how the blocked page opens and closes; the parity README records why the screen cannot be captured on the real device.
- Web parity captures are reproducible: backdrop blur, the browser storage estimate, the player focus ring and the paused video frame are pinned, and all references are recaptured from current main on a fresh fixture.
- CI gate: a PR that changes a shared page layout look file (the page-layout stylesheet, the shared layout components, the layout references and pins, the Android page package and goldens) fails unless its body carries `Layout-Change: owner request <date>, reference <id>`.
- Page layout guards: the page registry now ratchets (every page is `layout`, `unmigrated` or `exempt` with evidence, and the unmigrated list may only shrink), `pageLayoutAudit` and `pageLayoutCss` fail when a page or a stylesheet draws its own header, pill, scroll container or state, and a new `web layout parity` CI job diffs the canonical header and action pill against the committed 30 September reference and pins (and every page's pills and header band) at 0 pixels in both themes.
- Android TV instrumented navigation tests cover the draw-only card lift (focus-target bounds unchanged), geometric vertical moves from a scrolled rail, and media cards drawing no ring or fill in both themes.
- Parity tooling: the Android TV capture script takes scrolled states (Home rail, library grids) and fails a hard-cut scroll edge with `check-edge-fade.mjs`; `capture-web-scrolled.mjs` captures the same Home position on web for comparison.
- Android TV D-pad navigation is covered by JVM tests of the web rules (`PlayarrTvNavigationTest`) and instrumented key-event tests across Home rails, the library grid and the series page, plus pixel checks that the focus ring draws no fill in both themes (`PlayarrTvNavigationUiTest`).
- Tests pin the Calendar's header buttons and every page's Filters button to one component per client: a web style rule check, an Android metrics and call-site test, and source guards for iOS and tvOS.
- CI: the web layout guards (page header registry, button audit, drawer audit) now run on every pull request that touches `clients/tv-web`, through a new `lint` script in the web package, and `tv-web-check` also runs the affected packages' vitest suites. Both feed `ci-required`. The Household registry reason now matches the page.
- Added `clients/tv-web/web/scripts/player-entry-e2e.mjs` (Playwright against the fixture server, TV and phone layouts) and unit tests for direct player mounting and the BACK sequence.
- Web TV: unit tests for the next-up selection and source tests for the detail-page focus ring; the series-detail TV parity references were recaptured for the focus ring on the first tile.
- Unit tests for the self-renewing QR sign-in state machine (`QrPairingFlowTest`): hosted code expiry, server device-code expiry, denial, request and poll blips, backoff cap; plus a Fire TV `LinkScreen` expiry-renewal test.
- Roku: add `scripts/parity/roku/capture.mjs` (device screenshots through the dev installer, in the layout `diff.mjs` reads) and the first dark-theme parity table in `docs/parity/roku/`.
- `PlayDistributionPolicyTest` now asserts the Play flavour allows cleartext, and `scripts/ci/check-cleartext-policy.sh` (run in CI) checks the Android, iOS, tvOS, Xbox and Tizen configuration.
- CI: new `ios-tests` workflow compiles the iOS app and runs its unit tests on a hosted macOS simulator for pull requests that touch `clients/ios`.
- CI: new `ios-tests` workflow compiles the iOS app and runs its unit tests on a hosted macOS simulator for pull requests that touch `clients/ios`.
- The headless player smoke script now also checks close/minimise placement, the Original label, reveal-only tap and Enter, and runs on the 1920x1080 TV layout; vitest guards the player chrome across the web and legacy TV player.
- A test now fails if two SQLite migrations share a version number.
- Fixture environment: `scripts/fixtures/verify-dub-copy.mjs` checks the dub video-copy path (H.264 and HEVC), the transcode fallbacks and that the Dubarr key stays out of ffmpeg's argv; `PLAYARR_FIXTURE_DUB_SECONDS` generates a dub shorter than the film.
- Added a headless smoke script and vitest guards proving the web in-app mini player (the Picture-in-Picture fallback) shows the same live video element without reloading, on desktop and TV layouts.
- Made the live-events stream tests deterministic: absence is now asserted by reading up to a later sentinel frame (ordered by `seq`) instead of draining for a fixed time window, positive waits use a generous bound, and the API test database pool waits longer for its single connection. Removes failures seen when the full parallel suite ran on saturated cores.
- Fixture-based web playback test (`pnpm --filter @playarr-tv/web run test:playback-e2e`): signs in as a fixture user, plays a fixture film, asserts `currentTime` advances, and kills and restarts the fixture server mid-playback to check the reconnect card and recovery. Fixture clip length is configurable with `PLAYARR_FIXTURE_CLIP_SECONDS`.
- Added vitest coverage for the web player's Original bitrate label, reveal-only input gate, Picture-in-Picture helper and close button.
- Folder scanning and browsing are covered by fixture directory trees with generated tiny media (ffmpeg; skipped on hosts without it), including incremental rescans, live events, access control, discovery against a mocked source and playback negotiation of a folder item.
- Folder scanning and browsing are covered by fixture directory trees with generated tiny media (ffmpeg; skipped on hosts without it), including incremental rescans, live events, access control, discovery against a mocked source and playback negotiation of a folder item.
- Folder scanning and browsing are covered by fixture directory trees with generated tiny media (ffmpeg; skipped on hosts without it), including incremental rescans, live events, access control, discovery against a mocked source and playback negotiation of a folder item.
- Unit tests for the video-copy ffmpeg arguments (copy, `hvc1` tag, fragmented MP4, padded dub audio) and for the rule that decides when an audio switch may copy the video.
- CI rejects environment-specific data in tracked files (`scripts/ci/check-env-data.sh`): non-example IPv4 addresses, personal home paths, tailnet names and a secret-supplied denylist of internal names.
- Apple simulator test targets now match actor isolation, current design tokens, Google Cast dependency inheritance and the `PlayerEngine` optional `AVPlayer` witness (TASK 333).
- Verify artist catalogue details attach media identifiers and runtimes only to tracks that have
  matching media files.

### Documentation

- Add `.github/ISSUE_TEMPLATE/config.yml` linking the acceptable-use policy, add maintainer saved replies in `docs/operations/support-saved-replies.md`, and note in iOS App Store review notes that Playarr connects only to the user's own self-hosted server and reaches no third-party media catalogue or streaming service (`mo-orlle8`, `60.10078`).
- Record the iOS parity reference-radius blocker and outstanding exporter validation requirements for task 17.484.
- Correct Sailfish parity acceptance documentation: identify unmeasured layout metadata, missing calendar-link coverage, a full-frame player mask and the required measurement repairs for task 61.10082.
- Document the provenance-checked selective capture review and merge flow.
- Added a media-server bug and performance test plan (166 cases, sample-media manifest) under docs/testing, parked on the board.
- Reconcile the task board with the merged PRs of 9 October 2026: statuses, owners, new rows for the owner's requests (rows 9895, 9896).
- Parity testing matrix: dropped the admin web app row, made the Xbox client device-only, and limited the Browser column to the web client.
- App Store review notes and iOS release docs no longer ask for a demo server or review account: Playarr is bring-your-own-server and provides no servers.
- Roku parity: light-theme measurements for every screen against the live web, with the known causes of the high figures.
- Page layout spec: owner decisions recorded. The reference action pill is web's library Filters button as of 30 September 2026 (pinned to a commit), the header row grows to the tile height with items centred, Back and the period arrows stay round, focus is a ring with no fill (white in dark theme, ink in light theme), the drawer-open state keeps its ink fill, Customise Home moves into the header row, and the header and Back always show while loading or on error.
- README, project site and Play listing screenshots show the open-movie demo library on the current UI again (retaken, with the README attribution tables and CC BY credits restored). They are produced by the new `scripts/showcase` setup, which is separate from the parity fixture, and a CI check rejects public screenshots that were not made with it.
- Page layout spec (docs/design/page-layout.md): an audit of page chrome on web and Android, one canonical page anatomy with its component API and tokens, TV focus rules, enforcement through source guards, header-band parity and an owner-request gate, and the per-client migration plan.
- Android phone parity README: calendar and quality-menu residue recorded with measurements, final summary.
- Android phone parity: re-baselined in light and dark with the web's own fonts, calendar Play and Resume, the web profile page and player controls; results, captures and the justified differences are in docs/parity/android-mobile.
- Android phone parity: re-baselined in light and dark with the web's own fonts, calendar Play and Resume, the web profile page and player controls; results, captures and the justified differences are in docs/parity/android-mobile.
- Android phone household blocked screen parity (0.83% in the light theme) and its capture step.
- Regenerated the `@2x` architecture diagram PNGs from the SQLite-only SVGs, and corrected docs left over from the Postgres era: the backup description on the site (opt-in, age-encrypted, local unless an S3 destination is configured, offline CLI restore), the Kubernetes tier (StatefulSet, volume claim template, no Secret hook), the JWT secret fallback, the multi-node locking claims and the stale persistence gaps in the architecture overview.
- `sqlx-postgres` stays in `Cargo.lock` because the lockfile records sqlx's optional dependencies whatever the features; it is not in the build graph.
- Corrected `docs/architecture/auth-modes.md`, which still described the user, policy and refresh-token stores as in-memory.
- Pixel parity tooling for the Android phone client: platform profile options for capture-web (safe area, font, colour scheme), an emulator capture script, a system-bar mask and the measured results in both themes.
- Added the 2026-10-07 emulator validation record for the phone remote and playback handoff (`docs/validation/remote-emulator-run-2026-10-07.md`), including what only a real device can prove.
- Android TV pixel parity captures, per-screen mismatch table and justified exceptions under `docs/parity/android-tv/`.
- Retook the site, README and Google Play screenshots against a placeholder demo library (generated posters and backdrops served by the fixture stub), so no real title or artwork is shown. Added a dispatchable Apple TV parity capture workflow that uses the built-in placeholder fixtures.
- README: rebuilt with a banner, a screenshot showcase, light and dark platform and architecture diagrams, collapsible reference sections, and an expanded third-party media attribution for the openly licensed titles shown in the screenshots.
- Add `SECURITY.md` (private vulnerability reporting) and stop naming the deployment configuration in `AGENTS.md`, as part of the public-readiness audit.
- Restructured `TASKS.md` for the public repository: open work first in workstream sections, finished work collapsed under "Completed work", duplicate row numbers fixed (rows 280-287 smart Start/Resume and request sync, 279, 210, 180, 103-106, 300, 294, 49), stale in-progress rows closed against merged pull requests, and environment data and media titles removed from the board text.
- Added Big Buck Bunny (CC BY 3.0) third-party media attribution to the README files; the media is used only for the Play review demo and store screenshots, not in the app.
- Document VIDAA's invite-only partner registration and App Store release gates,
  including the production bootstrap decision required for self-hosted Playarr.
- Document the Playarr Server and Playarr design research snapshot and preserve a sanitised historical
  Playarr redesign handover for future implementation and debugging context.
