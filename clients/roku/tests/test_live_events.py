from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIVE_EVENTS = (ROOT / "source" / "LiveEvents.brs").read_text(encoding="utf-8")
MAIN_XML = (ROOT / "components" / "MainScene.xml").read_text(encoding="utf-8")
MAIN_BRS = (ROOT / "components" / "MainScene.brs").read_text(encoding="utf-8")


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
