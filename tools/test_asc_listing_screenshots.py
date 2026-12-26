#!/usr/bin/env python3
"""Unit tests for idempotent App Store screenshot replacement."""

from __future__ import annotations

import struct
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import asc_update_listing as listing  # noqa: E402


def write_png(path: Path, width: int, height: int, marker: bytes) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"tEXt", marker) + chunk(b"IEND", b""))


class FakeAsc:
    def __init__(self) -> None:
        self.images: dict[str, dict[str, Any]] = {}
        self.placements: dict[str, dict[str, Any]] = {}
        self.calls: list[tuple[str, str]] = []
        self.fail_upload_on: str | None = None
        self.next_id = 1

    def _id(self, prefix: str) -> str:
        value = f"{prefix}-{self.next_id}"
        self.next_id += 1
        return value

    def get_all(self, path: str, params: dict[str, Any] | None = None) -> dict[str, Any]:
        params = params or {}
        self.calls.append(("GET", path))
        if path.endswith("/images"):
            reference = params.get("filter[referenceName]")
            data = [
                image
                for image in self.images.values()
                if reference in (None, (image.get("attributes") or {}).get("referenceName"))
            ]
            return {"data": data, "included": []}
        if path.endswith("/placements"):
            group = params.get("filter[placementGroup]")
            data = [
                placement
                for placement in self.placements.values()
                if group in (None, (placement.get("attributes") or {}).get("placementGroup"))
            ]
            included = []
            for placement in data:
                image_id = listing.placement_image_id(placement)
                if image_id and image_id in self.images:
                    included.append(self.images[image_id])
            return {"data": data, "included": included}
        raise AssertionError(f"unexpected get_all {path}")

    def request(
        self,
        method: str,
        path: str,
        *,
        params: dict[str, Any] | None = None,
        body: dict[str, Any] | None = None,
        expected: tuple[int, ...] = (200, 201, 204),
        retry: int = 5,
    ) -> Any:
        self.calls.append((method, path))
        if method == "GET" and path == "/v1/appAssetLibraryRefData":
            return {"data": []}
        if method == "GET" and path.startswith("/v1/appAssetLibraryImages/"):
            image_id = path.rsplit("/", 1)[-1]
            return {"data": self.images[image_id]}
        if method == "POST" and path == "/v1/appAssetLibraryImages":
            attrs = body["data"]["attributes"]
            reference = attrs["referenceName"]
            if any((image.get("attributes") or {}).get("referenceName") == reference for image in self.images.values()):
                raise listing.AscError(
                    "POST /v1/appAssetLibraryImages failed: HTTP 409 ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE "
                    f"Reference name '{reference}' is already in use",
                    409,
                )
            if self.fail_upload_on and attrs["fileName"] == self.fail_upload_on:
                raise listing.AscError(f"upload failed for {attrs['fileName']}", 500)
            image_id = self._id("image")
            image = {
                "type": "appAssetLibraryImages",
                "id": image_id,
                "attributes": {
                    "fileName": attrs["fileName"],
                    "fileSize": attrs["fileSize"],
                    "referenceName": reference,
                    "state": "PREPARE_FOR_SUBMISSION",
                    "uploadOperations": [
                        {"method": "PUT", "url": "https://example.invalid/upload", "offset": 0, "length": attrs["fileSize"], "requestHeaders": []}
                    ],
                },
            }
            self.images[image_id] = image
            return {"data": image}
        if method == "PATCH" and path.startswith("/v1/appAssetLibraryImages/"):
            return {"data": self.images[path.rsplit("/", 1)[-1]]}
        if method == "POST" and path == "/v1/appAssetLibraryPlacements":
            placement_id = self._id("placement")
            placement = {
                "type": "appAssetLibraryPlacements",
                "id": placement_id,
                "attributes": {
                    "placementType": body["data"]["attributes"]["placementType"],
                    "placementGroup": body["data"]["attributes"]["placementGroup"],
                },
                "relationships": {
                    "image": {"data": body["data"]["relationships"]["image"]["data"]},
                },
            }
            self.placements[placement_id] = placement
            return {"data": placement}
        if method == "DELETE" and path.startswith("/v1/appAssetLibraryPlacements/"):
            self.placements.pop(path.rsplit("/", 1)[-1], None)
            return None
        if method == "POST" and path == "/v1/appAssetLibraryPlacementOrderingRequests":
            return {"data": {"id": "order-1"}}
        raise AssertionError(f"unexpected request {method} {path}")

    def upload_bytes(self, operation: dict[str, Any], blob: bytes) -> None:
        return None

    def deleted_placements(self) -> list[str]:
        return [path for method, path in self.calls if method == "DELETE"]


class ScreenshotReplaceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.files_69 = []
        self.files_65 = []
        for index in range(1, 9):
            path_69 = self.root / f"{index:02d}-shot.png"
            path_65 = self.root / f"65-{index:02d}-shot.png"
            write_png(path_69, 1290, 2796, f"69-{index}".encode())
            write_png(path_65, 1284, 2778, f"65-{index}".encode())
            self.files_69.append(path_69)
            self.files_65.append(path_65)
        self.listing = {
            "screenshots": {
                "APP_IPHONE_67": self.files_69,
                "APP_IPHONE_65": self.files_65,
            }
        }

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def seed_placements(self, client: FakeAsc, group: str, files: list[Path], folder: str) -> None:
        for path in files:
            image_id = client._id("image")
            client.images[image_id] = {
                "type": "appAssetLibraryImages",
                "id": image_id,
                "attributes": {
                    "fileName": path.name,
                    "fileSize": path.stat().st_size,
                    "referenceName": listing.legacy_screenshot_reference_name(folder, path),
                    "state": "PREPARE_FOR_SUBMISSION",
                    "imageAsset": {"width": listing.png_info(path)[0], "height": listing.png_info(path)[1]},
                },
            }
            placement_id = client._id("placement")
            client.placements[placement_id] = {
                "type": "appAssetLibraryPlacements",
                "id": placement_id,
                "attributes": {"placementType": "APP_SCREENSHOT", "placementGroup": group},
                "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": image_id}}},
            }

    def test_duplicate_reference_name_reuses_existing_image(self) -> None:
        client = FakeAsc()
        path = self.files_69[0]
        legacy_name = listing.legacy_screenshot_reference_name("APP_IPHONE_67", path)
        client.images["existing-1"] = {
            "type": "appAssetLibraryImages",
            "id": "existing-1",
            "attributes": {
                "fileName": path.name,
                "fileSize": path.stat().st_size,
                "referenceName": legacy_name,
                "state": "PREPARE_FOR_SUBMISSION",
            },
        }
        image = listing.ensure_library_image(client, "library-1", "APP_IPHONE_67", path)
        self.assertEqual(image["id"], "existing-1")
        self.assertFalse(any(method == "POST" and path == "/v1/appAssetLibraryImages" for method, path in client.calls))

    def test_duplicate_post_reuses_matching_image(self) -> None:
        client = FakeAsc()
        path = self.files_69[0]
        hashed = listing.screenshot_reference_name("APP_IPHONE_67", path)
        client.images["existing-2"] = {
            "type": "appAssetLibraryImages",
            "id": "existing-2",
            "attributes": {
                "fileName": path.name,
                "fileSize": path.stat().st_size,
                "referenceName": hashed,
                "state": "FAILED",
            },
        }
        # Force the create path by making the failed image ineligible, then collide on POST.
        original_reusable = listing.reusable_library_image

        def skip_first_lookup(client_obj, library_id, file_path, names):
            if not getattr(skip_first_lookup, "called", False):
                skip_first_lookup.called = True
                return None
            return original_reusable(client_obj, library_id, file_path, names)

        listing.reusable_library_image = skip_first_lookup  # type: ignore[method-assign]
        try:
            # The colliding image is FAILED, so reuse after 409 should fail clearly
            # unless we mark it ready. Mark it ready to prove the 409 recovery path.
            client.images["existing-2"]["attributes"]["state"] = "PREPARE_FOR_SUBMISSION"
            image = listing.ensure_library_image(client, "library-1", "APP_IPHONE_67", path)
        finally:
            listing.reusable_library_image = original_reusable  # type: ignore[method-assign]
        self.assertEqual(image["id"], "existing-2")

    def test_partial_upload_failure_does_not_delete_existing_placements(self) -> None:
        client = FakeAsc()
        self.seed_placements(client, "IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE", self.files_69, "APP_IPHONE_67")
        self.seed_placements(client, "IPHONE_FACE_ID_LARGE_PROFILE", self.files_65, "APP_IPHONE_65")
        before = set(client.placements)
        client.fail_upload_on = self.files_69[2].name
        # Seeded images use the legacy reference name, so the first two reuse and the third uploads.
        # Make the third file miss reuse by changing its seeded size.
        for image in client.images.values():
            if (image.get("attributes") or {}).get("fileName") == self.files_69[2].name:
                image["attributes"]["fileSize"] = 1
        with self.assertRaises(listing.AscError):
            listing.replace_screenshots_asset_library(client, "library-1", "loc-1", self.listing)
        self.assertEqual(client.deleted_placements(), [])
        self.assertEqual(set(client.placements), before)

    def test_successful_swap_creates_before_deleting_each_old_placement(self) -> None:
        client = FakeAsc()
        old_69 = []
        old_65 = []
        for index in range(1, 9):
            path_69 = self.root / f"old-69-{index:02d}.png"
            path_65 = self.root / f"old-65-{index:02d}.png"
            write_png(path_69, 1290, 2796, f"old-69-{index}".encode())
            write_png(path_65, 1284, 2778, f"old-65-{index}".encode())
            old_69.append(path_69)
            old_65.append(path_65)
        self.seed_placements(client, "IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE", old_69, "APP_IPHONE_67")
        self.seed_placements(client, "IPHONE_FACE_ID_LARGE_PROFILE", old_65, "APP_IPHONE_65")
        listing.replace_screenshots_asset_library(client, "library-1", "loc-1", self.listing)
        methods = [method for method, _path in client.calls if method in {"POST", "DELETE"}]
        first_delete = methods.index("DELETE")
        self.assertIn("POST", methods[:first_delete])
        self.assertEqual(len(client.placements), 16)
        groups = [(item.get("attributes") or {}).get("placementGroup") for item in client.placements.values()]
        self.assertEqual(groups.count("IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE"), 8)
        self.assertEqual(groups.count("IPHONE_FACE_ID_LARGE_PROFILE"), 8)


if __name__ == "__main__":
    unittest.main()
