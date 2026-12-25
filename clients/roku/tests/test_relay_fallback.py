"""Contract tests for Roku port-less relay URL 443 -> 8484 fallback (mo-wm67sq, 2.9930)."""

from pathlib import Path
import unittest

ROKU_ROOT = Path(__file__).resolve().parents[1]
API_BRS = ROKU_ROOT / "source" / "Api.brs"
STORAGE_BRS = ROKU_ROOT / "source" / "Storage.brs"
MAIN_SCENE_BRS = ROKU_ROOT / "components" / "MainScene.brs"


class RokuRelayFallbackTests(unittest.TestCase):
    def setUp(self) -> None:
        self.api = API_BRS.read_text(encoding="utf-8")
        self.storage = STORAGE_BRS.read_text(encoding="utf-8")
        self.main = MAIN_SCENE_BRS.read_text(encoding="utf-8")

    def test_api_defines_relay_normalisation_and_fallback_helpers(self) -> None:
        for fn in (
            "function PublicIpv4Octets(",
            "function EncodedRelayOctets(",
            "function ParseUrlParts(",
            "function PublicIpv4RelayUrl(",
            "function IsPortlessRelayUrl(",
            "function RelayHostname(",
            "function RelayFallbackUrl(",
        ):
            self.assertIn(fn, self.api)
        self.assertIn(".relay.playarr.app", self.api)
        self.assertIn(":8484", self.api)

    def test_public_ipv4_filter_excludes_private_and_rfc5737_ranges(self) -> None:
        # RFC 5737 documentation ranges must not rewrite to relay hostnames.
        for snippet in (
            "first = 192 and second = 0 and (third = 0 or third = 2)",
            "first = 198 and second = 51 and third = 100",
            "first = 203 and second = 0 and third = 113",
            "first = 192 and second = 168",
            "first = 10",
            "first = 127",
        ):
            self.assertIn(snippet, self.api)

    def test_storage_persists_relay_ports(self) -> None:
        self.assertIn("sub RememberRelayPort(", self.storage)
        self.assertIn("function LoadRelayPorts(", self.storage)
        self.assertIn('"relay_ports"', self.storage)
        self.assertIn('port <> "443" and port <> "8484"', self.storage)

    def test_main_scene_tries_443_then_falls_back_to_8484(self) -> None:
        self.assertIn('m.relayProbePort = "443"', self.main)
        self.assertIn('m.relayProbePort = "8484"', self.main)
        self.assertIn("RelayFallbackUrl(", self.main)
        self.assertIn("RememberRelayPort(m.relayProbeHost, m.relayProbePort)", self.main)
        self.assertIn("PublicIpv4RelayUrl(", self.main)

    def test_hosted_link_claim_and_device_token_support_fallback(self) -> None:
        self.assertIn('if action = "deviceToken" and result.data = invalid and m.relayFallbackUrl <> invalid', self.main)
        self.assertIn("acceptTokenResponse(", self.main)


if __name__ == "__main__":
    unittest.main()
