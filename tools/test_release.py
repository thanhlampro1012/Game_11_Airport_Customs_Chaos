"""Regression tests for --release. All synthetic IDs stay in memory."""
from __future__ import annotations

import itertools
import re
import unittest

from verify_project import ROOT, release_errors


class ReleaseTests(unittest.TestCase):
    def setUp(self) -> None:
        ids = itertools.count(51001)

        def fixture(module: str) -> str:
            source = (ROOT / f"src/shared/{module}.luau").read_text(encoding="utf-8")
            return re.sub(r"\b(assetId|badgeId)\s*=\s*\d+", lambda m: f"{m[1]} = {next(ids)}", source)

        self.offers = re.sub(r"DEV_FREE_TEST_IN_STUDIO\s*=\s*true", "DEV_FREE_TEST_IN_STUDIO = false",
                             fixture("MonetizationConfig"))
        self.config = fixture("GameConfig")

    def test_literal_config_and_comments(self) -> None:
        self.assertEqual(release_errors(self.offers + "\n-- assetId = 0", self.config), [])

    def test_invalid_ids(self) -> None:
        for i in range(51001, 51013):
            for bad in ("0", "-1", "10.5", "nil", "9007199254740992"):
                with self.subTest(slot=i, invalid=bad):
                    self.assertTrue(release_errors(self.offers.replace(str(i), bad), self.config.replace(str(i), bad)))

    def test_test_mode(self) -> None:
        for value in ("true", "false\n or true", 'false, ["DEV_FREE_TEST_IN_STUDIO"] = true'):
            with self.subTest(value=value):
                self.assertTrue(release_errors(self.offers.replace("= false,", f"= {value},"), self.config))

    def test_reassignment(self) -> None:
        for field in (".assetId", '["assetId"]'):
            line = f"MonetizationConfig.DEV_PRODUCTS.coins_s{field} = 0\n"
            self.assertTrue(release_errors(self.offers.replace("return MonetizationConfig\n", line + "return MonetizationConfig\n"), self.config))
        config = self.config.replace("return GameConfig", "GameConfig.ACHIEVEMENTS[1].badgeId = 0\nreturn GameConfig")
        self.assertTrue(release_errors(self.offers, config))

    def test_missing_or_duplicate(self) -> None:
        for old, new in (("51002", "51001"), ("xray_pro = {", "-- xray_pro = {"), ("assetId = 51003,", "")):
            self.assertTrue(release_errors(self.offers.replace(old, new), self.config))
        self.assertTrue(release_errors(self.offers, self.config.replace("51010", "51011")))


if __name__ == "__main__":
    unittest.main()
