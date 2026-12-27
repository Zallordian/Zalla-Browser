#!/usr/bin/env python3
"""Unit tests for App Store listing build selection."""

from __future__ import annotations

import os
import sys
import unittest
from pathlib import Path
from unittest import mock

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import asc_update_listing as listing  # noqa: E402


def build(version: str, uploaded: str, state: str = "VALID", expired: bool = False) -> dict:
    return {
        "id": f"build-{version}",
        "attributes": {
            "version": version,
            "uploadedDate": uploaded,
            "processingState": state,
            "expired": expired,
        },
    }


class ListingBuildSelectionTests(unittest.TestCase):
    def test_newest_valid_build_skips_processing_and_expired(self) -> None:
        chosen = listing.newest_valid_build(
            [
                build("56", "2026-12-20T00:00:00Z"),
                build("58", "2026-12-25T12:00:00Z", state="PROCESSING"),
                build("57", "2026-12-24T00:00:00Z"),
                build("55", "2026-12-26T00:00:00Z", expired=True),
            ]
        )
        self.assertIsNotNone(chosen)
        self.assertEqual(chosen["attributes"]["version"], "57")

    def test_override_env_is_optional(self) -> None:
        with mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop("APP_STORE_BUILD", None)
            self.assertEqual(listing.requested_build_number(), "")
        with mock.patch.dict(os.environ, {"APP_STORE_BUILD": " 57 "}):
            self.assertEqual(listing.requested_build_number(), "57")

    def test_release_notes_match_the_requested_copy(self) -> None:
        notes = Path(__file__).resolve().parents[1] / "appstore/1.0.2/metadata/en-US/release_notes.txt"
        text = notes.read_text(encoding="utf-8")
        self.assertNotIn("\u2014", text)
        self.assertLess(len(text), 4000)
        self.assertIn("A refreshed new tab", text)
        self.assertIn("Theme-matched widgets", text)
        self.assertIn("Privacy at a glance (now counting trackers blocked", text)
        self.assertIn("Force Dark Mode", text)
        self.assertIn("Burn It All animation", text)
        self.assertIn("Library section", text)


if __name__ == "__main__":
    unittest.main()
