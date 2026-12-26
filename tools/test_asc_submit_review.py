#!/usr/bin/env python3
"""Unit tests for the App Review submit helper."""

from __future__ import annotations

import os
import sys
import unittest
from pathlib import Path
from unittest import mock

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import asc_submit_review as submit  # noqa: E402
import asc_update_listing as listing  # noqa: E402


class SubmitReviewHelperTests(unittest.TestCase):
    def test_confirm_submit_is_required_unless_dry_run(self) -> None:
        with mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop("CONFIRM_SUBMIT", None)
            with self.assertRaises(listing.AscError):
                submit.confirm_submit_allowed(False)
            submit.confirm_submit_allowed(True)
        with mock.patch.dict(os.environ, {"CONFIRM_SUBMIT": "yes"}):
            submit.confirm_submit_allowed(False)
        with mock.patch.dict(os.environ, {"CONFIRM_SUBMIT": "YES"}):
            with self.assertRaises(listing.AscError):
                submit.confirm_submit_allowed(False)

    def test_unanswered_location_and_dating_are_filled_false(self) -> None:
        fills, blockers = submit.planned_age_rating_fills(
            {
                "sharedLocation": None,
                "datingAndRelationships": None,
                "unrestrictedWebAccess": True,
                "advertising": False,
            }
        )
        self.assertEqual(fills["sharedLocation"], False)
        self.assertEqual(fills["datingAndRelationships"], False)
        self.assertNotIn("advertising", fills)
        self.assertEqual(blockers, [])

    def test_already_answered_fields_are_left_alone(self) -> None:
        fills, blockers = submit.planned_age_rating_fills(
            {
                "sharedLocation": True,
                "datingAndRelationships": False,
                "alcoholTobaccoOrDrugUseOrReferences": "NONE",
                "unrestrictedWebAccess": True,
            }
        )
        self.assertNotIn("sharedLocation", fills)
        self.assertNotIn("datingAndRelationships", fills)
        self.assertNotIn("alcoholTobaccoOrDrugUseOrReferences", fills)
        self.assertEqual(blockers, [])

    def test_unrestricted_web_access_is_not_guessed(self) -> None:
        fills, blockers = submit.planned_age_rating_fills({"unrestrictedWebAccess": None})
        self.assertNotIn("unrestrictedWebAccess", fills)
        self.assertEqual(blockers, ["unrestrictedWebAccess"])

    def test_prepare_version_must_be_ready(self) -> None:
        version = {
            "id": "v1",
            "attributes": {"versionString": "1.0.2", "appStoreState": "PREPARE_FOR_SUBMISSION"},
        }
        self.assertEqual(submit.find_prepare_version([version])["id"], "v1")
        with self.assertRaises(listing.AscError):
            submit.find_prepare_version(
                [{"id": "v1", "attributes": {"versionString": "1.0.2", "appStoreState": "READY_FOR_SALE"}}]
            )


if __name__ == "__main__":
    unittest.main()
