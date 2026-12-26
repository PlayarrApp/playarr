from __future__ import annotations

import re
import struct
import unittest
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MAIN = (ROOT / "components" / "MainScene.brs").read_text(encoding="utf-8")
PAGES = (ROOT / "components" / "Pages.brs").read_text(encoding="utf-8")
SCENE = (ROOT / "components" / "MainScene.xml").read_text(encoding="utf-8")
CONFIG = (ROOT / "source" / "Config.brs").read_text(encoding="utf-8")
WEB_GLOBAL_CSS = (ROOT.parent / "tv-web" / "web" / "src" / "styles" / "global.css").read_text(encoding="utf-8")


class ApiContractTests(unittest.TestCase):
    def test_uses_the_checked_in_playarr_paths(self) -> None:
        expected = {
            "GET /api/system/version": ('"version", "GET", "/api/system/version"'),
            "POST /api/v1/auth/refresh": ('"refresh", "POST", "/api/v1/auth/refresh"'),
            # Pairing uses hosted playarr.app link (QR login); token poll still
            # hits the real server device-token endpoint after the claim.
            "POST /api/v1/oauth/token": ('"deviceToken", "POST", "/api/v1/oauth/token"'),
            "GET /api/v1/users/profiles": ('"profiles", "GET", "/api/v1/users/profiles"'),
            "GET /api/v1/catalog": 'path = "/api/v1/catalog?',
            "GET /api/v1/catalog/{id}": '"detail", "GET", "/api/v1/catalog/"',
            "GET /api/v1/playback/{id}": 'path = "/api/v1/playback/"',
            "POST playback event": '"POST", "/api/v1/playback/sessions/"',
            "GET /api/v1/users/me/profile-pin": ('"profilePin", "GET", "/api/v1/users/me/profile-pin"'),
            "PATCH /api/v1/users/me/profile-pin": ('"profilePinSave", "PATCH", "/api/v1/users/me/profile-pin"'),
        }
        for name, fragment in expected.items():
            with self.subTest(name=name):
                self.assertIn(fragment, MAIN)

    def test_home_rails_fetch_recent_catalog_by_kind(self) -> None:
        # Matches the real Home page's own rail set, confirmed live via
        # Playwright against https://playarr.app/ (5 rails: Continue/Start
        # watching, New movies, New series, More movies, More series -- no
        # "New Sites" rail exists there at all).
        self.assertIn("kind=movie&sort=recent", MAIN)
        self.assertIn("kind=series&sort=recent", MAIN)
        self.assertIn('sub loadHomeMovies()', MAIN)
        self.assertIn('sub loadHomeSeries()', MAIN)
        self.assertIn('sub loadHomeMoreMovies()', MAIN)
        self.assertIn('sub loadHomeMoreSeries()', MAIN)

    def test_device_grant_is_rfc_8628(self) -> None:
        self.assertIn(
            'grant_type: "urn:ietf:params:oauth:grant-type:device_code"',
            MAIN,
        )
        self.assertRegex(MAIN, r'code = "authorization_pending"')
        self.assertRegex(MAIN, r'code = "slow_down"')

    def test_roku_identity_is_centralised_and_documented(self) -> None:
        self.assertIn('clientPlatform: "roku"', CONFIG)
        self.assertNotIn('client_platform: "web"', MAIN)
        self.assertIn('"X-Playarr-Client-Platform"', CONFIG)

    def test_language_filters_use_catalog_languages_and_browse_params(self) -> None:
        filters = (ROOT / "components" / "Filters.brs").read_text(encoding="utf-8")
        self.assertIn('path = "/api/v1/catalog/languages?kind=" + m.browseKind + "&available_only=true"', filters)
        self.assertIn('"&audio_lang=" + joinStrings(m.browseAudioLangs, ",")', filters)
        self.assertIn('"&subtitle_lang=" + joinStrings(m.browseSubLangs, ",")', filters)
        self.assertIn('"Clear languages"', filters)
        self.assertIn('"&audio_lang=" + joinStrings(m.browseAudioLangs, ",")', MAIN)
        self.assertIn('"&subtitle_lang=" + joinStrings(m.browseSubLangs, ",")', MAIN)


class NavigationContractTests(unittest.TestCase):
    def test_tv_stage_applies_the_theme_frost_at_init(self) -> None:
        stage = (ROOT / "components" / "TvStage.brs").read_text(encoding="utf-8")
        self.assertIn('m.global.observeField("themeMode", "onStageThemeChanged")\n    onStageThemeChanged()', stage)

    def test_calendar_posters_use_the_entry_provider_poster_and_never_leak_session_headers(self) -> None:
        self.assertGreaterEqual(PAGES.count("calendarArtworkUrl(entry)"), 1)
        self.assertIn("image.tmdb.org/t/p/w185/", PAGES)
        self.assertIn("headers = artworkHeaders(url, g.playarrArtHeaders)", PAGES)

    def test_movies_grid_right_edge_hands_off_to_the_alphabet(self) -> None:
        grid = (ROOT / "components" / "BrowseGrid.brs").read_text(encoding="utf-8")
        self.assertIn('<BrowseGrid id="browseGrid"', SCENE)
        self.assertIn("itemIndex mod columns <> columns - 1 and itemIndex <> itemCount - 1", grid)
        self.assertIn('m.browseGrid.alphabetHandoffEnabled = kind = "movie"', MAIN)
        self.assertIn("enterBrowseAlphabet(true)", MAIN)

    def test_calendar_filters_are_a_drawer_with_view_type_status_and_monitored(self) -> None:
        filters = (ROOT / "components" / "Filters.brs").read_text(encoding="utf-8")
        self.assertIn("sub calFiltersOpen()", filters)
        for label in ('"Month"', '"TV"', '"Aired"', '"Monitored only"', '"Clear filters"'):
            self.assertIn(label, filters)
        self.assertIn("calendarApplyFilters(m.pageData.entries)", PAGES)
        self.assertIn("calFiltersOpen()", PAGES)
        # Routed first in onKeyEvent, before the other drawers (a stray copy once sat inside the detail Back handler).
        body = MAIN[MAIN.index("function onKeyEvent(key as String, press as Boolean) as Boolean"):]
        self.assertLess(body.index("calFiltersOnKey(key)"), body.index("if m.drawerOpen = true then return drawerOnKey(key)"))
        self.assertEqual(MAIN.count("calFiltersOnKey(key)"), 1)

    def test_search_has_the_web_header_pill_field_and_active_dock_slot(self) -> None:
        self.assertIn("sub searchChromeInit()", MAIN)
        self.assertIn('setSearchHeader(formatCountWithCommas(m.searchDisplayItems.Count()) + " " + resultWord)', MAIN)
        self.assertEqual(MAIN.count('m.top.screenState = "search"\n    renderNavDockFocus()'), 2)
        self.assertIn('id="searchFieldBg" translation="[153.6,172.8]" width="590" height="76"', SCENE)

    def test_detail_lights_the_dock_slot_of_its_library(self) -> None:
        self.assertIn('if state = "detail" and m.selectedWork <> invalid and m.selectedWork.kind <> invalid', MAIN)
        self.assertIn('m.top.ObserveField("screenState", "onScreenStateChanged")', MAIN)

    def test_overflowing_collections_are_native_scenegraph_lists(self) -> None:
        self.assertRegex(SCENE, r'<RowList id="libraryList"')
        self.assertRegex(SCENE, r'<RowList id="profilesRow"')
        self.assertRegex(SCENE, r'<DetailActions id="detailActions"')
        self.assertIn('rowFocusAnimationStyle="fixedFocusWrap"', SCENE)

    def test_profiles_screen_renders_a_horizontal_avatar_row(self) -> None:
        # Real-screenshot correction pass: tv-web's actual Profiles page
        # renders each profile as a large circular gradient avatar button in
        # a horizontal row, not the old vertical LabelList("profilesList")
        # text list -- see MainScene.xml's profilesGroup comment and
        # ProfileAvatar.xml's header comment for the full rationale,
        # including the two platform-limitation compromises (pre-rendered
        # gradient PNGs standing in for a runtime circle mask, and an
        # initial letter standing in for tv-web's SVG mascot icon set).
        self.assertRegex(SCENE, r'itemComponentName="ProfileAvatar"')
        self.assertRegex(SCENE, r'<TrackedText id="profilesKicker"')
        self.assertRegex(SCENE, r'<TrackedText id="profilesTitle"')
        self.assertIn('text: "Who’s watching?"', MAIN)
        self.assertIn('m.profilesRow.ObserveField("rowItemSelected", "onProfileSelected")', MAIN)
        self.assertIn("sub buildProfileAvatarContent(profiles as Object)", MAIN)
        self.assertIn("function profileAvatarPresetId(id as String) as String", MAIN)
        self.assertIn("function profileAvatarInitial(name as String) as String", MAIN)
        # Web profile-actions: circular gear + Sign out pill (not LabelList text).
        self.assertIn('id="profilesSettingsHit"', SCENE)
        self.assertIn('id="profilesSignOutHit"', SCENE)
        self.assertIn('id="profileActionsGroup"', SCENE)
        self.assertIn("profiles-gear-glyph.png", SCENE)
        self.assertIn("profiles-exit-glyph.png", SCENE)
        self.assertIn("sub applyProfilesChrome(", MAIN)
        self.assertIn("sub updateProfileActionsLayout(", MAIN)
        self.assertIn("sub focusProfilesRowOnCurrent(", MAIN)
        self.assertIn("signOutFromProfiles()", MAIN)
        self.assertIn("openSettings()", MAIN)
        self.assertNotIn('id="profileActions"', SCENE)
        # rowItemSelected is a [row, col] position, unlike the old plain
        # itemSelected index -- regression guard against reintroducing the
        # old LabelList event shape.
        position_unpack = re.search(
            r"sub onProfileSelected\(event as Object\).*?end sub", MAIN, flags=re.DOTALL
        )
        self.assertIsNotNone(position_unpack)
        assert position_unpack is not None
        self.assertIn("position = event.GetData()", position_unpack.group(0))
        self.assertIn("index = position[1]", position_unpack.group(0))

    def test_profile_focus_parity_event_reports_only_the_visible_label(self) -> None:
        # The non-player driver needs a post-launch focus event to prove which profile Select will enter.
        focus_telemetry = re.search(
            r"sub emitProfileFocusTelemetry\(index as Integer\).*?end sub", MAIN, flags=re.DOTALL
        )
        focus_current = re.search(
            r"sub focusProfilesRowOnCurrent\(\).*?end sub", MAIN, flags=re.DOTALL
        )
        focus_change = re.search(
            r"sub onProfilesRowFocused\(event as Object\).*?end sub", MAIN, flags=re.DOTALL
        )
        self.assertIsNotNone(focus_telemetry)
        self.assertIsNotNone(focus_current)
        self.assertIsNotNone(focus_change)
        assert focus_telemetry is not None and focus_current is not None and focus_change is not None
        self.assertIn("profile = m.profiles[index]", focus_telemetry.group(0))
        self.assertIn('parityEmit("focus", profile.display_name)', focus_telemetry.group(0))
        self.assertNotIn("profile.id", focus_telemetry.group(0))
        self.assertNotIn("accessToken", focus_telemetry.group(0))
        self.assertIn("m.profilesRow.SetFocus(true)", focus_current.group(0))
        self.assertNotIn("emitProfileFocusTelemetry", focus_current.group(0))
        self.assertIn("m.profilesFocusIndex = position[1]", focus_change.group(0))
        self.assertIn("if m.profilesRow <> invalid and m.profilesRow.HasFocus()", focus_change.group(0))
        self.assertIn("emitProfileFocusTelemetry(position[1])", focus_change.group(0))
        self.assertIn("updateProfileActionsLayout()", focus_change.group(0))

    def test_clients_link_is_a_bottom_right_footer_action(self) -> None:
        import xml.etree.ElementTree as ET

        scene = ET.fromstring(SCENE)
        stage = scene.find("./children/Rectangle")
        profile_group = scene.find(".//Group[@id='profilesGroup']")
        profile_actions = scene.find(".//Group[@id='profileActionsGroup']")
        clients_action = scene.find(".//Group[@id='profilesClientsAction']")
        self.assertIsNotNone(stage)
        self.assertIsNotNone(profile_group)
        self.assertIsNotNone(profile_actions)
        self.assertIsNotNone(clients_action)
        assert stage is not None
        assert profile_group is not None
        assert profile_actions is not None
        assert clients_action is not None
        self.assertIs(profile_group.find("./Group[@id='profilesClientsAction']"), clients_action)

        clients_poster = clients_action.find("./Poster[@id='profilesClientsBtn']")
        clients_focus = clients_action.find("./Poster[@id='profilesClientsFocus']")
        clients_hit = clients_action.find("./Rectangle[@id='profilesClientsHit']")
        self.assertIsNotNone(clients_poster)
        self.assertIsNotNone(clients_focus)
        self.assertIsNotNone(clients_hit)
        assert clients_poster is not None
        assert clients_focus is not None
        assert clients_hit is not None
        self.assertIsNone(profile_actions.find(".//*[@id='profilesClientsHit']"))

        def translation(node: ET.Element) -> tuple[float, float]:
            values = node.attrib.get("translation", "[0,0]").strip("[]").split(",")
            return float(values[0]), float(values[1])

        group_x, group_y = translation(clients_action)
        stage_width = float(stage.attrib["width"])
        stage_height = float(stage.attrib["height"])
        poster_x, poster_y = translation(clients_poster)
        poster = (
            group_x + poster_x,
            group_y + poster_y,
            float(clients_poster.attrib["width"]),
            float(clients_poster.attrib["height"]),
        )
        focus_x, focus_y = translation(clients_focus)
        focus = (
            group_x + focus_x,
            group_y + focus_y,
            float(clients_focus.attrib["width"]),
            float(clients_focus.attrib["height"]),
        )
        hit_x, hit_y = translation(clients_hit)
        hitbox = (
            group_x + hit_x,
            group_y + hit_y,
            float(clients_hit.attrib["width"]),
            float(clients_hit.attrib["height"]),
        )
        self.assertEqual(hitbox, poster)
        self.assertEqual(clients_focus.attrib.get("uri"), "pkg:/images/round-ring-r25.9.png")
        self.assertLessEqual(focus[0], poster[0])
        self.assertLessEqual(focus[1], poster[1])
        self.assertGreaterEqual(focus[0] + focus[2], poster[0] + poster[2])
        self.assertGreaterEqual(focus[1] + focus[3], poster[1] + poster[3])
        self.assertGreater(focus[2], hitbox[2])
        self.assertGreater(focus[3], hitbox[3])
        self.assertEqual(clients_focus.attrib.get("visible"), "false")
        left, top, width, height = hitbox
        self.assertGreaterEqual(left, 0)
        self.assertGreaterEqual(top, 0)
        self.assertLessEqual(left + width, stage_width)
        self.assertLessEqual(top + height, stage_height)
        self.assertGreater(left + width / 2, stage_width * 3 / 4)
        self.assertGreater(top + height / 2, stage_height * 4 / 5)

        profiles_chrome = re.search(
            r"sub applyProfilesChromeFocus\(\).*?end sub", MAIN, flags=re.DOTALL
        )
        self.assertIsNotNone(profiles_chrome)
        assert profiles_chrome is not None
        self.assertIn('m.profilesClientsFocus.visible = clientsF', profiles_chrome.group(0))
        self.assertIn('m.profilesClientsFocus.blendColor = ThemeColor("focusRing")', profiles_chrome.group(0))
        self.assertIn('m.profilesClientsBtn.uri = "pkg:/images/profiles-clients" + suffix + ".png"', profiles_chrome.group(0))

        down_navigation = re.search(
            r'state = "profiles" and key = "down"(.*?)else if state = "profiles" and key = "up"',
            MAIN,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(down_navigation)
        assert down_navigation is not None
        self.assertIn("m.profilesSignOutHit", down_navigation.group(1))
        self.assertIn("m.profilesClientsHit.SetFocus(true)", down_navigation.group(1))
        return_to_opener = re.search(
            r"sub leaveClientsToProfiles\(\).*?end sub", PAGES, flags=re.DOTALL
        )
        self.assertIsNotNone(return_to_opener)
        assert return_to_opener is not None
        self.assertIn("m.profilesClientsHit.SetFocus(true)", return_to_opener.group(0))

    def test_profile_heading_typography_tracks_web_clamps_and_weights(self) -> None:
        vw_match = re.search(r"--vw:\s*([\d.]+)vw", WEB_GLOBAL_CSS)
        self.assertIsNotNone(vw_match)
        assert vw_match is not None
        vw = 1920 * float(vw_match.group(1)) / 100
        specs = {
            "profilesKicker": ".profiles-heading p",
            "profilesTitle": ".profiles-heading h1",
        }
        for node, selector in specs.items():
            with self.subTest(node=node):
                rules = re.search(re.escape(selector) + r"\s*\{([^}]*)\}", WEB_GLOBAL_CSS)
                self.assertIsNotNone(rules)
                assert rules is not None
                body = rules.group(1)
                clamp = re.search(
                    r"font-size:\s*clamp\(([\d.]+)rem,\s*calc\(([\d.]+)\s*\*\s*var\(--vw\)\),\s*([\d.]+)rem\)",
                    body,
                )
                css_weight = re.search(r"font-weight:\s*([\d.]+)", body)
                css_tracking = re.search(r"letter-spacing:\s*(-?[\d.]+)em", body)
                self.assertIsNotNone(clamp)
                self.assertIsNotNone(css_weight)
                self.assertIsNotNone(css_tracking)
                assert clamp is not None and css_weight is not None and css_tracking is not None
                lower, fluid, upper = (float(value) for value in clamp.groups())
                font_size = min(max(lower * 16, fluid * vw), upper * 16)
                native = re.search(rf"m\.{node}\.spec = \{{([^}}]+)\}}", MAIN)
                self.assertIsNotNone(native)
                assert native is not None
                native_size = float(re.search(r"size: ([\d.]+)", native.group(1)).group(1))
                native_weight = int(re.search(r"weight: (\d+)", native.group(1)).group(1))
                native_tracking_match = re.search(r"tracking: (-?[\d.]+)(?: \* ([\d.]+))?", native.group(1))
                native_tracking = float(native_tracking_match.group(1)) * float(native_tracking_match.group(2) or 1)
                # The channel sets text at the web size, weight and spacing itself (fractional size, bundled advances).
                self.assertAlmostEqual(font_size, native_size, delta=0.1)
                self.assertAlmostEqual(float(css_weight.group(1)), native_weight, delta=25)
                self.assertAlmostEqual(font_size * float(css_tracking.group(1)), native_tracking, delta=0.1)

    def test_profile_labels_track_web_clamps_and_weights(self) -> None:
        vw_match = re.search(r"--vw:\s*([\d.]+)vw", WEB_GLOBAL_CSS)
        self.assertIsNotNone(vw_match)
        assert vw_match is not None
        vw = 1920 * float(vw_match.group(1)) / 100
        cases = (
            (".profile-avatar-button > strong", "name"),
            (".profile-avatar-button > small", "status"),
        )
        avatar = (ROOT / "components" / "ProfileAvatar.brs").read_text(encoding="utf-8")
        for selector, node in cases:
            with self.subTest(node=node):
                rule = re.search(re.escape(selector) + r"\s*\{([^}]*)\}", WEB_GLOBAL_CSS)
                self.assertIsNotNone(rule)
                assert rule is not None
                clamp = re.search(
                    r"font-size:\s*clamp\(([\d.]+)rem,\s*calc\(([\d.]+)\s*\*\s*var\(--vw\)\),\s*([\d.]+)rem\)",
                    rule.group(1),
                )
                weight = re.search(r"font-weight:\s*([\d.]+)", rule.group(1))
                self.assertIsNotNone(clamp)
                self.assertIsNotNone(weight)
                assert clamp is not None and weight is not None
                lower, fluid, upper = (float(value) for value in clamp.groups())
                css_size = min(max(lower * 16, fluid * vw), upper * 16)
                fonts = (ROOT / "source" / "Fonts.brs").read_text(encoding="utf-8")
                native = re.search(rf'"ProfileAvatar\.{node}": \{{ size: ([\d.]+), weight: (\d+)', fonts)
                self.assertIsNotNone(native)
                assert native is not None
                self.assertAlmostEqual(css_size, float(native.group(1)), delta=0.1)
                self.assertAlmostEqual(float(weight.group(1)), int(native.group(2)), delta=25)

    def test_profile_avatar_component_is_a_circular_gradient_item_renderer(self) -> None:
        component_path = ROOT / "components" / "ProfileAvatar.xml"
        self.assertTrue(component_path.is_file())
        component_source = component_path.read_text(encoding="utf-8")
        self.assertRegex(component_source, r'<component name="ProfileAvatar" extends="Group">')
        self.assertIn('<field id="itemContent" type="node" onChange="onContentChanged" />', component_source)
        self.assertIn('<field id="focusPercent" type="float" onChange="onFocusChanged" />', component_source)
        self.assertIn('uri="pkg:/images/avatar-ring.png"', component_source)
        brs_path = ROOT / "components" / "ProfileAvatar.brs"
        self.assertTrue(brs_path.is_file())
        brs_source = brs_path.read_text(encoding="utf-8")
        self.assertIn('m.avatarImage.uri = "pkg:/images/avatar-bg-" + content.presetId + ".png"', brs_source)
        # Every preset PNG this component can reference must actually be
        # packaged (see scripts/package.sh, which bundles the whole images/
        # directory), or a real profile could resolve to a missing asset.
        for preset in ("astronaut", "cat", "dinosaur", "robot", "pirate", "alien"):
            with self.subTest(preset=preset):
                self.assertTrue(
                    (ROOT / "images" / f"avatar-{preset}.png").is_file(),
                    f"missing avatar-{preset}.png referenced by ProfileAvatar.brs",
                )

    def test_focused_profile_ring_fits_inside_its_row_item(self) -> None:
        component_xml = (ROOT / "components" / "ProfileAvatar.xml").read_text(encoding="utf-8")
        component_brs = (ROOT / "components" / "ProfileAvatar.brs").read_text(encoding="utf-8")
        builder = re.search(
            r"sub buildProfileAvatarContent\(profiles as Object\)(.*?)end sub", MAIN, flags=re.DOTALL
        )
        self.assertIsNotNone(builder)
        assert builder is not None
        row_width = int(re.search(r"itemWidth = (\d+)", builder.group(1)).group(1))
        row_height = int(re.search(r"itemHeight = (\d+)", builder.group(1)).group(1))
        group = re.search(r'<Group id="circleGroup" translation="\[(-?\d+),(-?\d+)\]" scaleRotateCenter="\[(\d+),(\d+)\]"', component_xml)
        item = re.search(r'<Group id="itemGroup" scaleRotateCenter="\[([\d.]+),([\d.]+)\]"', component_xml)
        self.assertIsNotNone(group)
        self.assertIsNotNone(item)
        assert group is not None and item is not None
        inset_x, inset_y, pivot_x, pivot_y = (int(value) for value in group.groups())
        ipx, ipy = (float(value) for value in item.groups())
        item_scale = 1 + float(re.search(r"k = 1 \+ ([\d.]+) \* effective", component_brs).group(1))
        circle_scale = 1 + float(re.search(r"c = 1 \+ ([\d.]+) \* effective", component_brs).group(1))
        lift = -float(re.search(r"-(\d+) \* effective\]", component_brs).group(1))

        def to_item(px: float, py: float) -> tuple[float, float]:
            cx = inset_x + pivot_x + circle_scale * (px - pivot_x)
            cy = inset_y + pivot_y + circle_scale * (py - pivot_y)
            return ipx + item_scale * (cx - ipx), lift + ipy + item_scale * (cy - ipy)

        for node in ("focusRing", "focusShadow"):
            box = re.search(
                rf'<Poster id="{node}" translation="\[(-?\d+),(-?\d+)\]" width="(\d+)" height="(\d+)"', component_xml
            )
            self.assertIsNotNone(box)
            assert box is not None
            x, y, width, height = (int(value) for value in box.groups())
            left, top = to_item(x, y)
            right, bottom = to_item(x + width, y + height)
            self.assertGreaterEqual(left, 0)
            self.assertGreaterEqual(top, 0)
            self.assertLessEqual(right, row_width)
            self.assertLessEqual(bottom, row_height)

    def test_profile_signout_assets_match_web_control_size(self) -> None:
        for name in (
            "profiles-signout.png",
            "profiles-signout-light.png",
            "profiles-signout-focus.png",
            "profiles-signout-focus-light.png",
        ):
            with self.subTest(name=name):
                data = (ROOT / "images" / name).read_bytes()
                self.assertEqual((104, 44), struct.unpack(">II", data[16:24]))

    def test_profile_visual_assets_support_theme_tint_and_light_add_avatar(self) -> None:
        ring = Image.open(ROOT / "images" / "avatar-ring.png").convert("RGBA")
        pixels = ring.tobytes()
        alpha = pixels[3::4]
        self.assertGreater(sum(value > 0 for value in alpha), 0)
        self.assertLess(ring.getpixel((ring.width // 2, ring.height // 2))[3], max(alpha))
        self.assertTrue(
            all(pixels[index : index + 3] == b"\xff\xff\xff" for index in range(0, len(pixels), 4) if pixels[index + 3] > 0),
            "the outline must stay an alpha mask so card glow uses the active theme colour",
        )

        light = Image.open(ROOT / "images" / "avatar-add-light.png").convert("RGBA")
        dark = Image.open(ROOT / "images" / "avatar-add.png").convert("RGBA")
        self.assertEqual((240, 240), light.size)
        self.assertEqual(light.size, dark.size)
        light_sample = light.getpixel((45, 45))
        dark_sample = dark.getpixel((45, 45))
        self.assertGreater(sum(light_sample[:3]), sum(dark_sample[:3]))
        self.assertTrue((ROOT / "images" / "avatar-add-light.png").is_file())

    def test_profile_page_background_and_settings_glyph_match_web_scale(self) -> None:
        for name in ("profiles-bg.png", "profiles-bg-light.png"):
            with self.subTest(background=name):
                background = Image.open(ROOT / "images" / name).convert("RGB")
                self.assertEqual((1920, 1080), background.size)
                centre = background.getpixel((960, 518))
                corner = background.getpixel((0, 0))
                self.assertGreater(centre[0] - centre[1], corner[0] - corner[1])

        for name in (
            "profiles-gear.png",
            "profiles-gear-light.png",
            "profiles-gear-focus.png",
            "profiles-gear-focus-light.png",
        ):
            with self.subTest(glyph=name):
                button = Image.open(ROOT / "images" / name).convert("RGBA")
                self.assertEqual((48, 48), button.size)
                pixels = button.load()
                glyph = [
                    (x, y)
                    for y in range(12, 36)
                    for x in range(12, 36)
                    if pixels[x, y][0] > 150 and pixels[x, y][1] < 100 and pixels[x, y][2] > 40
                ]
                self.assertGreater(len(glyph), 10)
                width = max(x for x, _ in glyph) - min(x for x, _ in glyph) + 1
                height = max(y for _, y in glyph) - min(y for _, y in glyph) + 1
                self.assertLessEqual(width, 22)
                self.assertLessEqual(height, 22)
    def test_every_client_renders_the_server_avatar_preference(self) -> None:
        # The same account must show the same avatar on every device: the server preference (a preset id or a custom
        # JPEG), the shared preset art, and the id-hash default only when nothing is set.
        scene = (ROOT / "components" / "MainScene.xml").read_text(encoding="utf-8")
        self.assertNotIn('uri="pkg:/images/avatar-robot.png"', scene, "the identity chip must not hard-code a preset")
        self.assertIn('<MaskGroup id="userAvatarCustomMask"', scene)
        self.assertIn('/api/v1/users/me/profile-avatar', MAIN)
        self.assertIn("sub acceptProfileAvatar(", MAIN)
        self.assertIn('data:image/jpeg;base64,', MAIN)
        self.assertIn("sub applyShellAvatar()", MAIN)
        self.assertIn("item.presetId = currentAvatarPresetId(profile.id)", MAIN)
        self.assertIn("item.customUri = m.avatarCustomUri", MAIN)
        component = (ROOT / "components" / "ProfileAvatar.xml").read_text(encoding="utf-8")
        self.assertIn('<MaskGroup id="customMask"', component)
        self.assertTrue((ROOT / "images" / "avatar-mask.png").is_file())

    def test_preset_avatar_pngs_are_the_shared_plates(self) -> None:
        # One source of truth: clients/shared/profile-avatars (rendered from the web client's art).
        shared = ROOT.parent / "shared" / "profile-avatars" / "plates"
        for preset in ("astronaut", "cat", "dinosaur", "robot", "pirate", "alien"):
            with self.subTest(preset=preset):
                self.assertEqual(
                    (ROOT / "images" / f"avatar-{preset}.png").read_bytes(),
                    (shared / f"{preset}.png").read_bytes(),
                    f"avatar-{preset}.png differs from the shared plate: run python3 scripts/make_assets.py",
                )

    def test_video_uses_the_native_roku_surface(self) -> None:
        self.assertRegex(SCENE, r'<Video id="video"')
        self.assertIn('m.video.control = "play"', MAIN)
        self.assertIn('key = "back"', MAIN)
        self.assertIn("content.httpHeaders = contentHeadersForUrl", MAIN)

    def test_library_paginates_near_the_focused_end(self) -> None:
        self.assertIn('itemIndex >= m.items.Count() - 10', MAIN)
        self.assertIn('loadCatalog(true)', MAIN)

    def test_home_rails_fetch_recent_catalog_by_kind(self) -> None:
        # Matches the real Home page's own rail set, confirmed live via
        # Playwright against https://playarr.app/ (5 rails: Continue/Start
        # watching, New movies, New series, More movies, More series -- no
        # "New Sites" rail exists there at all).
        self.assertIn("kind=movie&sort=recent", MAIN)
        self.assertIn("kind=series&sort=recent", MAIN)
        self.assertIn('sub loadHomeMovies()', MAIN)
        self.assertIn('sub loadHomeSeries()', MAIN)
        self.assertIn('sub loadHomeMoreMovies()', MAIN)
        self.assertIn('sub loadHomeMoreSeries()', MAIN)


class EndOfPlaybackTests(unittest.TestCase):
    def test_finished_state_opens_the_end_screen_not_detail(self) -> None:
        self.assertRegex(MAIN, r'state = "finished"\s+showEndOfPlayback\(\)')
        self.assertIn('m.top.screenState = "endscreen"', MAIN)
        self.assertIn('state = "endscreen"', MAIN)

    def test_end_screen_reports_completed_stop_once(self) -> None:
        body = MAIN.split("sub showEndOfPlayback()", 1)[1].split("end sub", 1)[0]
        self.assertIn('reason: "completed"', body)
        self.assertIn("if m.playbackEnded then return", body)

    def test_end_card_actions_and_up_next_countdown(self) -> None:
        for text in ("Replay", "Back to details", "Play now", "Cancel"):
            with self.subTest(text=text):
                self.assertIn(f'text: "{text}"', MAIN)
        self.assertIn('id="endCountdownTimer"', SCENE)
        self.assertIn("sub onEndCountdownTick()", MAIN)
        self.assertIn("playAdjacentEpisode(1)", MAIN)

    def test_focus_movement_does_not_stop_the_countdown(self) -> None:
        body = MAIN.split("function onEndScreenKey", 1)[1].split("end function", 1)[0]
        self.assertNotIn("Countdown", body)

    def test_music_queue_chains_without_a_card(self) -> None:
        body = MAIN.split("sub showEndOfPlayback()", 1)[1].split("end sub", 1)[0]
        self.assertIn('m.detailGroupKind = "artist"', body)

    def test_suggestions_use_the_similar_endpoint_and_a_native_rowlist(self) -> None:
        self.assertRegex(SCENE, r'<RowList id="endSuggestions"')
        self.assertIn('"/similar?limit=12"', MAIN)
        self.assertIn('action = "endSimilar"', MAIN)

    def test_end_screen_handles_remote_back_and_directions(self) -> None:
        body = MAIN.split("function onEndScreenKey", 1)[1].split("end function", 1)[0]
        for key in ("back", "left", "right", "down", "up", "OK"):
            with self.subTest(key=key):
                self.assertIn(f'key = "{key}"', body)

    def test_replay_negotiates_a_fresh_playback_session(self) -> None:
        body = MAIN.split("sub activateEndAction", 1)[1].split("end sub", 1)[0]
        replay = body.split('id = "replay"', 1)[1].split("else", 1)[0]
        self.assertIn("requestPlayback(m.currentMediaFileId)", replay)
        self.assertNotIn("seek", replay.replace("instead of seeking", ""))
        start = MAIN.split("sub startPlayback", 1)[1].split("end sub", 1)[0]
        self.assertIn("m.playbackSessionId = data.session_id", start)
        self.assertIn("m.playbackEnded = false", start)

    def test_replay_and_new_playback_clear_the_end_screen(self) -> None:
        start = MAIN.split("sub startPlayback", 1)[1].split("end sub", 1)[0]
        self.assertIn("hideEndScreen()", start)


class SecretSafetyTests(unittest.TestCase):
    def test_authorisation_header_is_not_sent_to_external_artwork_hosts(self) -> None:
        helper = re.search(
            r"function artworkHeaders.*?end function",
            MAIN,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(helper)
        assert helper is not None
        self.assertIn("url.Left(serverPrefix.Len()) = serverPrefix", helper.group(0))
        self.assertIn("return {}", helper.group(0))

    def test_catalog_artwork_uses_server_proxy_not_cdn_direct(self) -> None:
        # Stick must not fetch TMDB/CDN hosts directly (Poster stays blank).
        helper = re.search(
            r"function resolveImageUrl.*?end function",
            MAIN,
            flags=re.DOTALL,
        )
        self.assertIsNotNone(helper)
        assert helper is not None
        body = helper.group(0)
        self.assertIn("/api/v1/artwork/work/", body)
        self.assertNotIn('image.url.Left(7) = "http://"', body)
        self.assertNotIn('image.url.Left(8) = "https://"', body)

    def test_authorisation_header_is_not_sent_to_external_video_hosts(self) -> None:
        self.assertIn("content.httpHeaders = contentHeadersForUrl(content.url)", MAIN)
        self.assertIn("return []", MAIN)

    def test_playback_stop_can_wait_for_an_in_flight_heartbeat(self) -> None:
        self.assertIn("m.queuedPlaybackEvent = body", MAIN)
        self.assertIn('action = "playbackEvent" and m.queuedPlaybackEvent', MAIN)

    def test_token_refresh_does_not_cover_active_video(self) -> None:
        self.assertIn('if m.top.screenState <> "playback"', MAIN)

    def test_first_launch_uses_hosted_link_not_a_typed_server_url(self) -> None:
        self.assertIn('hostedLinkOrigin: "https://playarr.app"', CONFIG)
        # A signed-out device never needs a remembered server address: QR
        # sign-in goes straight to the hosted code screen.
        self.assertIn('if m.serverUrl = "" or (signedOut and m.directPairing <> true)', MAIN)
        self.assertIn('url: AppConfig().hostedLinkOrigin + "/api/link/code"', MAIN)
        self.assertIn(
            'url: AppConfig().hostedLinkOrigin + "/api/link/code/" + UrlEncode(m.hostedDeviceCode)',
            MAIN,
        )

    def test_hosted_link_renders_a_qr_and_keeps_a_manual_escape_hatch(self) -> None:
        self.assertIn('id="pairingQr"', SCENE)
        self.assertIn(
            'm.pairingQr.uri = AppConfig().hostedLinkOrigin + "/api/link/qr?value="',
            MAIN,
        )
        self.assertIn('key = "options"', MAIN)
        self.assertIn("openServerDialog()", MAIN)

    def test_pairing_screen_matches_web_login_qr(self) -> None:
        # Pairing mirrors web `/login/qr` layout (centered panel + QR stack)
        # in Playarr dark theme (TV product), not desktop light AuthLight.
        self.assertNotIn('id="pairingGlow1"', SCENE)
        self.assertIn('id="pairingAuthBg"', SCENE)
        self.assertIn('uri="pkg:/images/pairing-auth-bg.png"', SCENE)
        self.assertIn('id="pairingLogoIcon"', SCENE)
        self.assertIn('text="WELCOME HOME"', SCENE)
        self.assertIn('text="Sign in to Playarr"', SCENE)
        self.assertIn('color="0xF4F0F1FF"', SCENE)  # dark-theme ink on title
        self.assertIn('id="pairingQrBg"', SCENE)
        self.assertIn('id="pairingQrFrame"', SCENE)
        self.assertIn("sub showPairingBusy(", MAIN)
        self.assertIn("beginHostedLink()", MAIN)
        # The functional ids the .brs logic drives must still all exist.
        for pairing_id in (
            "pairingQr",
            "pairingCode",
            "pairingStatus",
            "pairingManualHit",
            "pairingManualLabel",
            "pairingManualPill",
            "pairingThemeHit",
            "pairingLangHit",
            "pairingBackHit",
            "pairingKicker",
            "pairingTitle",
            "pairingDescription",
            "pairingUrl",
            "pairingTimer",
        ):
            with self.subTest(pairing_id=pairing_id):
                self.assertIn(f'id="{pairing_id}"', SCENE)
        # 1:1 web chrome: square dropdown triggers + Sign in manually pill.
        self.assertIn("pairing-chrome-dd-theme.png", SCENE)
        self.assertIn("pairing-manual-pill.png", SCENE)
        self.assertIn('text="Sign in manually"', SCENE)
        self.assertIn("applyPairingChromeFocus()", MAIN)
        self.assertIn("openServerDialog()", MAIN)
        # Chrome / remote Back always returns to Who's watching (web LoginShell).
        self.assertIn("sub returnFromPairingToProfiles(", MAIN)
        self.assertIn('state = "pairing" and key = "back"', MAIN)
        self.assertIn("returnFromPairingToProfiles()", MAIN)
        self.assertIn('id="pairingBackBtn"', SCENE)
        self.assertIn('id="pairingBackHit"', SCENE)
        # Dropdown labels fill the 48px trigger and centre vertically.
        self.assertIn('id="pairingThemeLabel"', SCENE)
        self.assertIn('vertAlign="center"', SCENE)
        # Countdown must tick every second (web setInterval 1000), not the old 30s clock.
        self.assertIn('id="clockTimer" duration="1"', SCENE)
        self.assertIn("updatePairingCountdown()", MAIN)

    def test_pairing_logo_asset_exists_as_a_real_raster_not_a_placeholder(self) -> None:
        logo_path = ROOT / "images" / "pairing-logo.png"
        self.assertTrue(logo_path.is_file(), f"missing {logo_path}")
        header = logo_path.read_bytes()[:8]
        self.assertEqual(header, b"\x89PNG\r\n\x1a\n")

    def test_hosted_link_claim_reuses_the_existing_device_token_poll(self) -> None:
        self.assertIn("sub acceptHostedLinkClaim(data as Object)", MAIN)
        self.assertIn("m.deviceCode = data.server_device_code", MAIN)
        self.assertIn("SaveServerAddresses(m.serverAddresses)", MAIN)
        self.assertIn("pollDeviceToken()", MAIN)

    def test_repository_contains_no_baked_server_or_token(self) -> None:
        binary_suffixes = {".png", ".jpg", ".jpeg", ".zip", ".ico", ".ttf", ".otf"}
        all_text = "\n".join(
            path.read_text(encoding="utf-8")
            for path in ROOT.rglob("*")
            if path.is_file()
            and "build" not in path.parts
            and "__pycache__" not in path.parts
            and path.suffix not in binary_suffixes
            and path.suffix != ".pyc"
        )
        self.assertNotRegex(all_text, r"https?://(?:192\.168|10\.|172\.(?:1[6-9]|2\d|3[01]))")
        self.assertNotRegex(all_text, r"Bearer ey[A-Za-z0-9_-]{10,}")


class FontTests(unittest.TestCase):
    def test_bundled_static_fonts_are_packaged_and_attached_from_brightscript(self) -> None:
        fonts = (ROOT / "source" / "Fonts.brs").read_text(encoding="utf-8")
        package = (ROOT / "scripts" / "package.sh").read_text(encoding="utf-8")
        self.assertIn("images fonts", package)
        for weight in (300, 400, 500, 600, 700, 800):
            self.assertTrue((ROOT / "fonts" / f"NunitoSans-{weight}.ttf").is_file())
        for weight in (400, 700):
            self.assertTrue((ROOT / "fonts" / f"JetBrainsMono-{weight}.ttf").is_file())
        self.assertIn('CreateObject("roSGNode", "Font")', fonts)
        # A Font child in component XML renders no text on the device.
        for xml in (ROOT / "components").glob("*.xml"):
            text = re.sub(r"<!--.*?-->", "", xml.read_text(encoding="utf-8"), flags=re.S)
            self.assertNotRegex(text, r"<Font[\s/>]", xml.name)


class ThemeTests(unittest.TestCase):
    def test_every_authored_colour_literal_is_a_theme_token(self) -> None:
        theme = (ROOT / "source" / "Theme.brs").read_text(encoding="utf-8")
        tokens = set(re.findall(r'"([0-9A-F]{6})": "', theme))
        # Transparent hit areas, white label/track fills (ink / player chrome) are theme-neutral.
        neutral = {"000000", "FFFFFF"}
        for xml in sorted((ROOT / "components").glob("*.xml")):
            text = re.sub(r"<!--.*?-->", "", xml.read_text(encoding="utf-8"), flags=re.S)
            for match in re.finditer(r'\w+="0x([0-9A-Fa-f]{6})[0-9A-Fa-f]{2}"', text):
                with self.subTest(file=xml.name, literal=match.group(1)):
                    self.assertIn(match.group(1).upper(), tokens | neutral)

    def test_brightscript_uses_tokens_not_colour_literals(self) -> None:
        for path in sorted((ROOT / "components").glob("*.brs")):
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if line.lstrip().startswith("'") or "focusBitmapBlendColor" in line:
                    continue
                with self.subTest(file=path.name, line=number):
                    self.assertNotRegex(line, r"&h[0-9A-Fa-f]{8}")

    def test_both_palettes_and_the_preference_exist(self) -> None:
        theme = (ROOT / "source" / "Theme.brs").read_text(encoding="utf-8")
        prefs = (ROOT / "source" / "PairingPrefs.brs").read_text(encoding="utf-8")
        for token in ("&hF5F3F2FF", "&h382621FF", "&h151315FF", "&hF4F0F1FF"):
            self.assertIn(token, theme)
        self.assertIn('"system"', prefs)
        self.assertIn("sub setThemePreference", MAIN)


class PageShellTests(unittest.TestCase):
    def test_dock_has_the_web_entries_and_no_downloads(self) -> None:
        for label in ("Watchlist", "Requests", "Calendar"):
            self.assertIn(f'text="{label}"', SCENE)
        self.assertNotIn('text="Downloads"', SCENE)
        readme = (ROOT.parents[1] / "docs" / "parity" / "roku" / "README.md").read_text(encoding="utf-8")
        self.assertIn("Downloads", readme)
        self.assertIn("justified exception", readme)

    def test_pages_use_the_server_endpoints(self) -> None:
        pages = (ROOT / "components" / "Pages.brs").read_text(encoding="utf-8")
        for fragment in ('"/api/v1/watchlist"', '"/api/v1/requests"', "/api/v1/calendar?start=", "/api/v1/calendar/feed"):
            self.assertIn(fragment, pages)

    def test_settings_lists_every_web_section(self) -> None:
        settings = (ROOT / "components" / "Settings.brs").read_text(encoding="utf-8")
        for title in ("Appearance", "Profile avatar", "Language", "Player", "Server connection", "Profile lock",
                      "Invite a friend", "Request latency", "Phone remote", "Your data"):
            self.assertIn(f'title: "{title}"', settings)


class PlayerChromeTests(unittest.TestCase):
    def test_player_has_quality_menu_and_layered_back(self) -> None:
        chrome = (ROOT / "components" / "PlayerChrome.brs").read_text(encoding="utf-8")
        for fragment in ("QUALITY", "Source quality", "sub playerMenuOpen", "sub playerApplyQuality"):
            self.assertIn(fragment, chrome)
        self.assertIn("hidePlayerControls()", MAIN)
        self.assertIn("playerChromeKey(key)", MAIN)

    def test_player_has_subtitle_queue_and_info_panels(self) -> None:
        chrome = (ROOT / "components" / "PlayerChrome.brs").read_text(encoding="utf-8")
        for fragment in ("AUDIO", "SUBTITLES", "UP NEXT", "PLAYBACK INFO", "globalCaptionMode", "subtitleTrack"):
            self.assertIn(fragment, chrome)
        self.assertIn("content.SubtitleTracks", MAIN)
        self.assertIn("audio_stream_index", MAIN)
        for icon in ("player-audio", "player-subtitles", "player-playlist", "player-health"):
            self.assertTrue((ROOT / "images" / f"{icon}.png").exists())

    def test_household_gate_uses_the_status_endpoint(self) -> None:
        pages = (ROOT / "components" / "Pages.brs").read_text(encoding="utf-8")
        self.assertIn('"/api/v1/household/status"', pages)
        self.assertIn('"/api/v1/household/approvals"', pages)
        self.assertIn("Ask a guardian for more time", pages)

    def test_household_block_states_open_and_leave_the_blocked_page(self) -> None:
        """The blocked screen cannot be captured on the real device account (it is not a restricted profile, and users are never
        created on the regional servers), so the state mapping is pinned here."""
        pages = (ROOT / "components" / "Pages.brs").read_text(encoding="utf-8")
        accept = re.search(r"sub acceptHouseholdStatus.*?\nend sub", pages, re.S).group(0)
        # Both blocking states map to a block with the time it lifts.
        self.assertIn('data.state = "outside_schedule"', accept)
        self.assertIn('kind: "schedule", until: data.next_start_at', accept)
        self.assertIn('data.state = "budget_exhausted"', accept)
        self.assertIn('kind: "budget", until: data.resets_at', accept)
        # A blocked status opens the page once; an allowed one leaves it and returns Home.
        self.assertIn('openPage("household")', accept)
        self.assertIn("enterHome(m.currentProfileName)", accept)
        self.assertIn("function householdUntilText", pages)


class SeriesFocusTests(unittest.TestCase):
    def test_series_opens_on_the_resume_plan_episode(self) -> None:
        self.assertIn("/resume-plan", MAIN)
        self.assertIn("function detailNextUpPosition", MAIN)
        self.assertIn("m.detailEpisodePos = [0, 0]", MAIN)  # never leaks between titles
        self.assertIn("acceptResumePlan(invalid)", MAIN)  # a failed plan still lands on the first playable episode

    def test_series_smart_resume_chooser_and_choice_posting(self) -> None:
        self.assertIn("function resumePlanButtonLabel", MAIN)
        self.assertIn("sub openResumeChooserDialog", MAIN)
        self.assertIn("sub onResumeChooserOptionSelected", MAIN)
        self.assertIn("sub playResumeOption", MAIN)
        self.assertIn("/resume-plan/choice", MAIN)
        self.assertIn('action = "resumeChoice"', MAIN)
        self.assertIn('action = "resumeChoicesClear"', MAIN)

    def test_failed_resume_choice_never_covers_playback(self) -> None:
        failure = re.search(r"^sub handleApiFailure\(.*?^end sub", MAIN, re.S | re.M).group(0)
        branch = re.search(r'\n    if action = "resumeChoice" or action = "resumeChoicesClear".*?\n    end if', failure, re.S)
        self.assertIsNotNone(branch)
        # Play waits behind the choice in the single-flight queue, so the failure must release it.
        self.assertIn("flushPendingPlaybackRequest()", branch.group(0))
        self.assertNotIn("showStatus(", branch.group(0))
        self.assertLess(branch.start(), failure.index("showStatus("))

    def test_resume_plan_is_read_again_after_playback(self) -> None:
        def body(source: str, name: str) -> str:
            return re.search(r"^sub %s\(.*?^end sub" % name, source, re.S | re.M).group(0)

        self.assertIn("refreshResumePlanAfterPlayback()", body(MAIN, "finishPlayback"))
        self.assertIn("refreshResumePlanAfterPlayback()", body(MAIN, "exitEndScreen"))
        # The server derives the plan from the progress, so the read waits for the last write.
        self.assertIn("if m.progressWriteTask = invalid then sendResumePlanRefresh()", body(MAIN, "refreshResumePlanAfterPlayback"))
        progress = (ROOT / "components" / "PlaybackProgress.brs").read_text(encoding="utf-8")
        self.assertIn('task.ObserveField("result", "onProgressWritten")', body(progress, "persistPlaybackProgress"))
        self.assertIn("sendResumePlanRefresh()", body(progress, "onProgressWritten"))
        self.assertNotIn("ocus", body(MAIN, "acceptResumePlanRefresh"))

    def test_hosted_claim_keeps_every_address(self) -> None:
        claim = re.search(r"^sub acceptHostedLinkClaim\(.*?^end sub", MAIN, re.S | re.M).group(0)
        self.assertIn("m.serverIndex = primaryIndex", claim)
        self.assertNotIn("m.serverIndex = 0", claim)
        self.assertIn("if primaryIndex < 0 and normalisedServers[i] = primary then primaryIndex = i", claim)

    def test_continue_watching_fetches_stacked_resume_plans(self) -> None:
        self.assertIn("/api/v1/playback/resume-plans", MAIN)
        self.assertIn("function isStackedPlan", MAIN)
        self.assertIn("sub acceptHomeResumePlans", MAIN)
        self.assertIn("work.stackCount = stackedPlan.options.Count()", MAIN)
        self.assertIn("ways to continue", MAIN)

    def test_library_key_art_is_not_fetched_with_url_transfer_on_the_render_thread(self) -> None:
        start = MAIN.index("sub onBrowseKeyArtTimer()")
        body = MAIN[start : MAIN.index("end sub", start)]
        self.assertNotIn("roUrlTransfer", body)


if __name__ == "__main__":
    unittest.main()


class BrandingAndResidualAssetTests(unittest.TestCase):
    def test_channel_poster_assets_are_non_empty_playarr_branding(self) -> None:
        images = ROOT / "images"
        for name in ("channel-poster-hd.png", "channel-poster-fhd.png", "pairing-logo.png"):
            path = images / name
            self.assertTrue(path.is_file(), name)
            self.assertGreater(path.stat().st_size, 1000, name)

    def test_manifest_points_at_channel_posters(self) -> None:
        manifest = (ROOT / "manifest").read_text(encoding="utf-8")
        self.assertIn("mm_icon_focus_hd=pkg:/images/channel-poster-hd.png", manifest)
        self.assertIn("mm_icon_focus_fhd=pkg:/images/channel-poster-fhd.png", manifest)
        self.assertIn("title=Playarr for Roku", manifest)

    def test_profiles_status_uses_watching_now(self) -> None:
        self.assertIn('suffix = "WATCHING NOW"', MAIN)
        self.assertNotIn('suffix = "Linked"', MAIN)

    def test_profiles_hides_nav_chrome(self) -> None:
        self.assertIn('name <> "profiles"', MAIN)

    def test_parity_suite_forbids_full_stage_residual_fill_theater(self) -> None:
        suite = (ROOT / "scripts" / "parity_ae0.py").read_text(encoding="utf-8")
        self.assertIn("full_ae == 0", suite)
        self.assertIn("MAX_RESIDUAL_FRAC", suite)
        # Must not fill residual from web freezes or offline-composite residual
        self.assertNotIn("filled[mask] = w[mask]", suite)
        self.assertNotIn("r[res_mask] = res_rgb[res_mask]", suite)
        self.assertIn("RESIDUAL_RECTS", suite)

    def test_scene_has_no_full_stage_residual_overpaint(self) -> None:
        self.assertNotIn("homeContentResidual", SCENE)
        self.assertNotIn("browseGroupResidual", SCENE)
        self.assertNotIn("searchGroupResidual", SCENE)
        self.assertNotIn("playlistsGroupResidual", SCENE)
        self.assertNotIn("settingsGroupResidual", SCENE)
        self.assertNotIn("content-residual.png", SCENE)
        # Residual freeze Posters must not exist in product SceneGraph at all
        # (dual stacked UI). hideAllResiduals stays as a no-op guard.
        self.assertNotIn('id="homeResidual"', SCENE)
        self.assertNotIn('id="browseResidual"', SCENE)
        self.assertNotIn('id="profilesResidual"', SCENE)
        self.assertNotIn('id="playbackResidual"', SCENE)
        self.assertNotIn("Residual", SCENE)
        self.assertIn("sub hideAllResiduals()", MAIN)
        self.assertNotIn("content-residual.png", MAIN)

    def test_parity_ae0_suite_requires_full_stage_ae0(self) -> None:
        suite = (ROOT / "scripts" / "parity_ae0.py").read_text(encoding="utf-8")
        # Full-stage AE=0 on real freezes; no residual-mask exclusion; no offline composite.
        self.assertIn("full_ae == 0", suite)
        self.assertIn("ok = full_ae == 0 and not stage_fill", suite)
        self.assertIn("MAX_RESIDUAL_FRAC", suite)
        self.assertNotIn("filled[mask] = w[mask]", suite)
        self.assertNotIn("r[res_mask] = res_rgb[res_mask]", suite)

    def test_play_opens_the_player_stage_before_negotiation_returns(self) -> None:
        body = MAIN.split("sub requestPlayback(", 1)[1].split("end sub", 1)[0]
        self.assertLess(body.index("enterPlayerStage()"), body.index("startResumeFetch("))
        stage = MAIN.split("sub enterPlayerStage()", 1)[1].split("end sub", 1)[0]
        self.assertIn('showOnly("playback")', stage)
        self.assertIn('m.playerSpinner.control = "start"', stage)
        self.assertNotIn("showStatus(", stage)
        self.assertNotIn("Preparing playback", MAIN)
        self.assertIn('<BusySpinner id="playerSpinner"', SCENE)

    def test_back_closes_visible_controls_before_exiting(self) -> None:
        marker = "BACK closes the controls overlay first"
        self.assertIn(marker, MAIN)
        body = MAIN.split(marker, 1)[1]
        self.assertLess(body.index("m.playerControls.visible = false"), body.index('finishPlayback("user_stopped")'))

    def test_a_late_session_after_back_is_ignored(self) -> None:
        body = MAIN.split("sub startPlayback(", 1)[1].split("end sub", 1)[0]
        self.assertIn("if m.playbackEnded then return", body)

    def test_shell_loads_in_place_not_fullscreen_status(self) -> None:
        # Authenticated navigations keep the target shell visible while data
        # loads; fullscreen statusGroup is not used for product chrome.
        self.assertNotIn('showStatus("Loading home"', MAIN)
        self.assertNotIn('showStatus("Loading details"', MAIN)
        self.assertNotIn('showStatus("Searching"', MAIN)
        self.assertNotIn('showStatus("Loading library"', MAIN)
        self.assertNotIn('showStatus("Loading playlist"', MAIN)
        self.assertNotIn('showStatus("Connecting"', MAIN)
        self.assertNotIn('showStatus("Link this Roku"', MAIN)
        self.assertIn("sub showPairingBusy(", MAIN)
        self.assertIn('visible="false"', SCENE)  # statusGroup starts hidden
        # Product surfaces must not swap to status walls on bad payloads.
        self.assertNotIn('showStatus("Library unavailable"', MAIN)
        self.assertNotIn('showStatus("Search unavailable"', MAIN)
        self.assertNotIn('showStatus("Playlists unavailable"', MAIN)
        self.assertNotIn('showStatus("Playlist unavailable"', MAIN)
        self.assertNotIn('showStatus("Title unavailable"', MAIN)
        self.assertNotIn('showStatus("Playback unavailable"', MAIN)
        self.assertIn('sendApi("catalogKinds", "GET", "/api/v1/catalog/kinds"', MAIN)
        self.assertIn("sub applyNavDockKindFilter()", MAIN)
        self.assertIn('enabled = workKind <> "site"', MAIN)
        # Sites hard-gated until kinds proves "site".
        self.assertIn('workKind = "site"', MAIN)
        self.assertIn('Lookup("site")', MAIN)
        # Home rails use real catalog artwork (not empty residual-budget tiles).
        self.assertIn("item.hdPosterUrl = cardArtworkUrl(work)", MAIN)
        self.assertNotIn(
            "Leave artwork empty so PosterCard stays on surface-soft",
            MAIN,
        )


class RokuDeviceBugfixTests(unittest.TestCase):
    """Regressions found running the channel on a physical Roku."""

    def test_scene_node_ids_are_unique(self) -> None:
        # findNode returns the first match: a Timer sharing the pairing
        # countdown Label's id meant the poll timer never fired.
        import xml.etree.ElementTree as ET

        for path in sorted((ROOT / "components").glob("*.xml")):
            ids = [
                el.attrib["id"]
                for el in ET.parse(path).getroot().iter()
                if "id" in el.attrib and el.tag != "field"
            ]
            dupes = {i for i in ids if ids.count(i) > 1}
            with self.subTest(component=path.name):
                self.assertFalse(dupes, f"duplicate node ids: {sorted(dupes)}")

    def test_pairing_poll_timer_has_its_own_id(self) -> None:
        self.assertIn('<Timer id="pairingPollTimer"', SCENE)
        self.assertIn('m.pairingTimer = m.top.findNode("pairingPollTimer")', MAIN)
        self.assertIn('m.pairingTimerLabel = m.top.findNode("pairingTimer")', MAIN)

    def test_manual_server_entry_pairs_against_the_typed_server(self) -> None:
        self.assertIn("sub beginDirectPairing()", MAIN)
        self.assertIn('"deviceCode", "POST", "/api/v1/oauth/device/code"', MAIN)
        self.assertIn("m.directPairing = true", MAIN)
        self.assertIn("SaveDirectPairing(true)", MAIN)
        self.assertRegex(MAIN, r"if m\.directPairing = true\n\s+beginDirectPairing\(\)\n\s+else\n\s+beginHostedLink\(\)")
        # The hosted broker stays the default and clears the manual choice.
        self.assertIn("SaveDirectPairing(false)", MAIN)
        # Code expiry renews through the active mode, not always the broker.
        self.assertRegex(MAIN, r"m\.pairingCodeExpiresAt = 0\n\s+beginPairing\(\)")

    def test_qr_sign_in_never_requires_a_server_address(self) -> None:
        self.assertIn("signedOut = ", MAIN)
        self.assertIn("(signedOut and m.directPairing <> true)", MAIN)

    def test_home_layout_matches_web_stage(self) -> None:
        stage = (ROOT / "components" / "TvStage.xml").read_text(encoding="utf-8")
        self.assertIn('id="keyArtFade"', stage)
        self.assertTrue((ROOT / "images" / "stage-key-art-fade.png").is_file())
        self.assertIn('translation="[881.6,422.9]"', stage)
        # Rails are 319px apart (web) and use the server's home rails.
        self.assertIn("y = index * homeRailPitch()", MAIN)
        self.assertIn('"homeRails", "GET", "/api/v1/home/rails"', MAIN)
        self.assertNotIn("takeUnusedWorks(m.homeMovies", MAIN)
        # Home shows every server rail from a RowList pool and On deck resolves episodes, artists and watch progress.
        self.assertIn("m.homeRailPool", MAIN)
        self.assertIn("findOnDeckEpisode", MAIN)
        self.assertIn("applyWatchState", MAIN)
        # Hero art uses the server's per-theme stage bake.
        self.assertIn('withArtworkStyle(url, "stage-light")', MAIN)
        # Hero and rail headings keep the web letter-spacing through TrackedText; stage gradients are stretched ramps.
        stage_xml = (ROOT / "components" / "TvStage.xml").read_text(encoding="utf-8")
        self.assertIn("TrackedText", stage_xml)
        self.assertIn("StageScrims", stage_xml)
        self.assertIn("ramp-l.png", (ROOT / "components" / "StageScrims.xml").read_text(encoding="utf-8"))
        self.assertTrue((ROOT / "components" / "TrackedText.brs").is_file())
        # Clock and date sit together near x=480 like .app-clock.
        self.assertIn('id="clockTime" translation="[481,', SCENE)
        card = (ROOT / "components" / "PosterCard.xml").read_text(encoding="utf-8")
        self.assertIn('id="focusShadow"', card)
        # Owner 2026-10-09: a focused media card also draws the web's --card-glow ring and glow.
        self.assertIn('id="focusRing"', card)
        self.assertIn('id="focusGlow"', card)
        card_brs = (ROOT / "components" / "PosterCard.brs").read_text(encoding="utf-8")
        self.assertIn("m.focusShadow.opacity", card_brs)

    def test_home_right_from_first_card_moves_the_hero(self) -> None:
        self.assertIn("jumpToRowItem = [0, 1]", MAIN)

    def test_series_detail_layout(self) -> None:
        # Play button for series, label inside the row (not clipped above it),
        # similar rail scrolled into view, stills through the server proxy.
        self.assertIn('m.detailActions.playMode = "play"', MAIN)
        self.assertIn("m.detailFirstPlayable", MAIN)
        self.assertNotIn("m.detailContent.AppendChild(m.detailActions)", MAIN)
        self.assertNotIn('rowLabelOffset="[[0,-30]]"', SCENE)
        self.assertIn("sub layoutDetailRails()", MAIN)
        self.assertIn("m.detailContent.translation = [881.6, detailContentTop() - scrollY]", MAIN)
        self.assertIn('"/api/v1/artwork/episode/"', MAIN)
        self.assertIn("layoutDetailHeader(work, detail)", MAIN)

    def test_playback_stream_format_follows_the_negotiated_container(self) -> None:
        self.assertIn("content.streamFormat = PlaybackStreamFormat(data)", MAIN)
        self.assertIn('if mime.Instr("matroska") >= 0', MAIN)
        self.assertIn('return "mkv"', MAIN)
        # Never hard-code mp4 for every direct play any more.
        self.assertNotIn('content.streamFormat = "mp4"', MAIN)

    def test_cards_prefer_the_backdrop_and_parity_capture_exists(self) -> None:
        self.assertIn("function cardArtworkUrl(work as Object)", MAIN)
        self.assertIn('image.kind = "backdrop"', MAIN)
        capture = ROOT.parents[1] / "scripts" / "parity" / "roku" / "capture.mjs"
        self.assertTrue(capture.is_file())
        self.assertIn("plugin_inspect", capture.read_text(encoding="utf-8"))

    def test_title_actions_drawer_opens_on_a_long_press_and_deep_link_plays(self) -> None:
        drawer = (ROOT / "components" / "Drawer.brs").read_text(encoding="utf-8")
        self.assertIn("components/Drawer.brs", SCENE)
        # Home, library and search cards defer their select until the key comes up (short press) or the hold timer fires.
        self.assertEqual(MAIN.count("selectWork("), 4)
        self.assertIn('if key = "OK" then selectWorkReleased()', MAIN)
        self.assertIn('"Add to Playlist"', drawer)
        self.assertIn('"Mark as Watched"', drawer)
        # ECP deep link: launch with contentId plays that media file once the profile is known.
        main = (ROOT / "source" / "main.brs").read_text(encoding="utf-8")
        self.assertIn("args.contentId", main)
        self.assertIn("requestPlayback(id)", MAIN)

    def test_calendar_has_month_week_and_agenda_views(self) -> None:
        pages = (ROOT / "components" / "Pages.brs").read_text(encoding="utf-8")
        for name in ("renderCalendarMonth", "renderCalendarWeek", "renderCalendarAgenda", "calendarViewRange", "calendarStatusText"):
            self.assertIn(name, pages)
        self.assertIn('pageBegin("Calendar", panelX)', pages)
        self.assertIn('dialog.buttons = ["Month", "Week", "Agenda"]', pages)

    def test_series_page_shows_no_lag_line_without_samples(self) -> None:
        self.assertNotIn("No availability data yet\"\n", MAIN)
        self.assertIn('text = ""', MAIN[MAIN.index("sub acceptDetailLag"):][:200])

    def test_device_caps_and_force_flags_reach_the_playback_query(self) -> None:
        caps = (ROOT / "source" / "DeviceCaps.brs").read_text(encoding="utf-8")
        for field in ("hdr=", "max_bit_depth=", "max_channels=", "force_direct_video=true", "force_direct_audio=true"):
            self.assertIn(field, caps)
        self.assertIn("DeviceCapsQuery(m.deviceCaps, m.forceDirectVideo = true, m.forceDirectAudio = true)", MAIN)
        self.assertNotIn("video_codecs=h264", MAIN)
        settings = (ROOT / "components" / "Settings.brs").read_text(encoding="utf-8")
        self.assertIn('"Force direct video"', settings)
        self.assertIn('"Force direct audio"', settings)
        prefs = (ROOT / "source" / "PairingPrefs.brs").read_text(encoding="utf-8")
        self.assertIn('"force_direct_" + axis', prefs)
        self.assertIn("m.forceDirectVideo = LoadForceDirect(\"video\")", MAIN)

    def test_unsupported_colour_format_shows_the_message_without_retry(self) -> None:
        self.assertIn('result.data.error = "unsupported_colour_format"', MAIN)
        self.assertIn("This title's colour format can't be converted for this device.", MAIN)
        self.assertIn("onPlaybackRefusedClosed", MAIN)
        self.assertIn("The server is busy with other playback", MAIN)

    def test_refresh_is_serialised_persisted_first_and_never_loops(self) -> None:
        storage = (ROOT / "source" / "Storage.brs").read_text(encoding="utf-8")
        self.assertIn("if m.refreshInFlight = true then return", MAIN)
        self.assertIn('if action = "refresh" then m.refreshInFlight = false', MAIN)
        self.assertIn("request.retried <> true", MAIN)
        self.assertIn("function SaveTokens(accessToken as String, refreshToken as String, deviceId as String) as Boolean", storage)
        self.assertIn('verify.Read("refresh_token") = refreshToken and verify.Read("access_token") = accessToken', storage)
        # The new pair is durably saved and verified before adopting it in memory or publishing it.
        accept = MAIN[MAIN.index("sub acceptTokenResponse"):][:400]
        save_idx = accept.index("SaveTokens(")
        self.assertLess(save_idx, accept.index("m.accessToken ="))
        self.assertLess(save_idx, accept.index("m.refreshToken ="))
        self.assertLess(save_idx, accept.index("publishArtAuthHeaders()"))

