from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIVE_EVENTS = (ROOT / "source" / "LiveEvents.brs").read_text(encoding="utf-8")
MAIN_XML = (ROOT / "components" / "MainScene.xml").read_text(encoding="utf-8")
MAIN_BRS = (ROOT / "components" / "MainScene.brs").read_text(encoding="utf-8")


def main_body(name: str) -> str:
    match = re.search(r"^(sub|function) %s\(.*?^end \1" % name, MAIN_BRS, re.S | re.M)
    assert match is not None, name
    return match.group(0)


class RokuLiveEventsTests(unittest.TestCase):
    def test_documents_platform_sse_limitation_and_tv_poll_interval(self) -> None:
        self.assertIn("roUrlTransfer", LIVE_EVENTS)
        self.assertIn("60-second TV fallback polling", LIVE_EVENTS)
        self.assertIn("function LiveEventsPollIntervalSec() as Integer", LIVE_EVENTS)
        self.assertIn("return 60", LIVE_EVENTS)

    def test_defines_events_path_headers_backoff_and_parser(self) -> None:
        for needle in (
            '"/api/v1/events"',
            '"/api/v1/events?after="',
            "function LiveEventsBackoffMs(",
            "function LiveEventsIsEventStream(",
            "function LiveEventsIsTransientStatus(",
            "function LiveEventsHeaders(",
            '"Last-Event-ID"',
            '"text/event-stream"',
            "function LiveEventsMapArea(",
            "function LiveEventsParseSse(",
            "function LiveEventsNewState(",
        ):
            with self.subTest(needle=needle):
                self.assertIn(needle, LIVE_EVENTS)

    def test_main_scene_includes_script_and_60s_poll_timer(self) -> None:
        self.assertIn('uri="pkg:/source/LiveEvents.brs"', MAIN_XML)
        self.assertIn('<Timer id="liveEventsTimer" duration="60" repeat="true" />', MAIN_XML)
        self.assertIn('m.liveEventsTimer.ObserveField("fire", "onLiveEventsPollTick")', MAIN_BRS)
        self.assertIn("sub onLiveEventsPollTick()", MAIN_BRS)

    def test_poll_refreshes_home_in_place_without_taking_focus_or_the_screen(self) -> None:
        tick = main_body("onLiveEventsPollTick")
        self.assertIn('sendApi("homeRailsRefresh", "GET", "/api/v1/home/rails"', tick)
        self.assertNotIn("loadHomeRails(", tick)
        self.assertIn(
            'else if action = "homeRailsRefresh"\n        acceptHomeRailsRefresh(result.data)', main_body("onApiResult")
        )
        refresh = main_body("acceptHomeRailsRefresh")
        # A late answer must not touch a detail page or the player that the viewer has opened since.
        self.assertIn('if m.top.screenState <> "home"', refresh.splitlines()[1])
        in_place = refresh + main_body("storeHomeServerRails") + main_body("placeHomeRail") + main_body("setHomeRailWorks")
        for forbidden in (
            "finishHomeLoad(", "showOnly(", "SetFocus(", "screenState =", "homeFocusIndex =", "updateHeroFromWork(",
            "loadHomeMovies(", "homeContent.translation =",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, in_place)

    def test_focused_rail_takes_refreshed_content_when_focus_leaves_it(self) -> None:
        self.assertIn("m.visibleRails[i].pendingWorks = works", main_body("acceptHomeRailsRefresh"))
        self.assertIn("setHomeRailWorks(oldIndex, oldRail.pendingWorks)", main_body("moveHomeFocus"))
        # The column for the geometric move is the one on screen, not the one the content swap may have reset.
        move = main_body("moveHomeFocus")
        self.assertLess(move.index("column = oldRail.col"), move.index("setHomeRailWorks("))
        # A refreshed rail without focus must not move the hero or the focus either.
        focused = main_body("onHomeItemFocused")
        self.assertIn("railIndex = homeRailIndex(event.GetRoSGNode())", focused)
        self.assertLess(
            focused.index("if railIndex <> m.homeFocusIndex then return"), focused.index("m.homeLeftProxy.SetFocus(true)")
        )

    def test_failed_poll_is_silent(self) -> None:
        failure = main_body("handleApiFailure")
        branch = failure[: failure.index('if action = "browseLanguages"')]
        self.assertIn('action = "homeRailsRefresh"', branch)
