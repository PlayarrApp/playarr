from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REMOTE_BRS = (ROOT / "source" / "Remote.brs").read_text(encoding="utf-8")


class RokuRemoteContractTests(unittest.TestCase):
    def test_capability_advertisement_helpers(self) -> None:
        for needle in (
            "function RemoteCapabilities(",
            'if canNavigate then caps.Push("navigate")',
            'if canText then caps.Push("text")',
            'if canPlayback then caps.Push("playback")',
            'if canInput then caps.Push("input")',
            'if canHandoff then caps.Push("handoff")',
            "function RemoteSupportsCapability(",
        ):
            with self.subTest(needle=needle):
                self.assertIn(needle, REMOTE_BRS)

    def test_registration_and_honest_ack_bodies(self) -> None:
        for needle in (
            "function BuildRegisterRemoteTargetBody(",
            "body.fingerprint = fingerprint",
            "function BuildRemoteAckBody(",
            'return BuildRemoteAckBody("unsupported", "handoff not supported")',
        ):
            with self.subTest(needle=needle):
                self.assertIn(needle, REMOTE_BRS)
