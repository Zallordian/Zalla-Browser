#!/usr/bin/env python3
"""Submit Zalla iOS 1.0.2 for App Review.

Uses the App Store Connect API key already injected by Codemagic
(APP_STORE_CONNECT_KEY_IDENTIFIER, APP_STORE_CONNECT_ISSUER_ID,
APP_STORE_CONNECT_PRIVATE_KEY). Requires CONFIRM_SUBMIT=yes unless
--dry-run is set. Never releases the version and never changes releaseType.
"""

from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import asc_update_listing as listing  # noqa: E402

TARGET_VERSION = listing.TARGET_VERSION
LOCALE = listing.LOCALE
PLATFORM = listing.PLATFORM
PREPARE_STATE = "PREPARE_FOR_SUBMISSION"

# Boolean answers that are clearly "none" for this browser. unrestrictedWebAccess
# is omitted on purpose: a browser's honest answer is true, not none.
NONE_BOOLEAN_FIELDS = {
    "advertising": False,
    "ageAssurance": False,
    "datingAndRelationships": False,
    "gambling": False,
    "healthOrWellnessTopics": False,
    "lootBox": False,
    "messagingAndChat": False,
    "parentalControls": False,
    "sharedLocation": False,
    "socialMedia": False,
    "socialMediaAgeRestricted": False,
    "userGeneratedContent": False,
}
NONE_STRING_FIELDS = {
    "alcoholTobaccoOrDrugUseOrReferences": "NONE",
    "contests": "NONE",
    "gamblingSimulated": "NONE",
    "gunsOrOtherWeapons": "NONE",
    "horrorOrFearThemes": "NONE",
    "matureOrSuggestiveThemes": "NONE",
    "medicalOrTreatmentInformation": "NONE",
    "profanityOrCrudeHumor": "NONE",
    "sexualContentGraphicAndNudity": "NONE",
    "sexualContentOrNudity": "NONE",
    "violenceCartoonOrFantasy": "NONE",
    "violenceRealistic": "NONE",
    "violenceRealisticProlongedGraphicOrSadistic": "NONE",
    "ageRatingOverrideV2": "NONE",
    "koreaAgeRatingOverride": "NONE",
}
# If unanswered, submission should stop. The honest browser answer is not "none".
BLOCKING_IF_UNANSWERED = ("unrestrictedWebAccess",)


def unanswered(value: Any) -> bool:
    return value is None or value == ""


def planned_age_rating_fills(attrs: dict[str, Any]) -> tuple[dict[str, Any], list[str]]:
    """Return fields to fill and any unanswered fields that must not be guessed."""
    fills: dict[str, Any] = {}
    blockers: list[str] = []
    for field, none_value in {**NONE_BOOLEAN_FIELDS, **NONE_STRING_FIELDS}.items():
        if unanswered(attrs.get(field)):
            fills[field] = none_value
    for field in BLOCKING_IF_UNANSWERED:
        if unanswered(attrs.get(field)):
            blockers.append(field)
    return fills, blockers


def confirm_submit_allowed(dry_run: bool) -> None:
    if dry_run:
        return
    if os.environ.get("CONFIRM_SUBMIT", "").strip() != "yes":
        raise listing.AscError("Refusing to submit. Set CONFIRM_SUBMIT=yes to run for real.")


def version_state(version: dict[str, Any]) -> str:
    return listing.version_state(version)


def find_prepare_version(versions: list[dict[str, Any]]) -> dict[str, Any]:
    matches = [
        item
        for item in versions
        if (item.get("attributes") or {}).get("versionString") == TARGET_VERSION
    ]
    if not matches:
        raise listing.AscError(f"iOS version {TARGET_VERSION} was not found.")
    ready = [item for item in matches if version_state(item) == PREPARE_STATE]
    if not ready:
        states = ", ".join(sorted({version_state(item) for item in matches}))
        raise listing.AscError(
            f"iOS version {TARGET_VERSION} is not in {PREPARE_STATE} (state {states})."
        )
    return ready[0]


def attached_valid_build(client: listing.AscClient, version_id: str) -> dict[str, Any]:
    relationship = client.request("GET", f"/v1/appStoreVersions/{version_id}/relationships/build")
    build_id = ((relationship or {}).get("data") or {}).get("id") if relationship else None
    if not build_id:
        raise listing.AscError(f"Version {TARGET_VERSION} has no attached build.")
    build = client.request("GET", f"/v1/builds/{build_id}")["data"]
    attrs = build.get("attributes") or {}
    state = attrs.get("processingState")
    number = attrs.get("version")
    listing.log(
        f"Attached build {number}: id={build_id} processingState={state} expired={attrs.get('expired')}"
    )
    if state != "VALID":
        raise listing.AscError(
            f"Attached build {number} is not VALID (processingState={state})."
        )
    if attrs.get("expired"):
        raise listing.AscError(f"Attached build {number} is expired.")
    if not number:
        raise listing.AscError("Attached build has no build number.")
    return build


def en_us_whats_new(client: listing.AscClient, version_id: str) -> str:
    payload = client.get_all(
        f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations",
        {"limit": 50},
    )
    localization = next(
        (item for item in payload["data"] if (item.get("attributes") or {}).get("locale") == LOCALE),
        None,
    )
    notes = ((localization or {}).get("attributes") or {}).get("whatsNew") or ""
    if not str(notes).strip():
        raise listing.AscError(f"{LOCALE} whatsNew is missing on {TARGET_VERSION}.")
    return str(notes)


def editable_app_info(client: listing.AscClient, app_id: str) -> dict[str, Any]:
    payload = client.get_all(f"/v1/apps/{app_id}/appInfos", {"limit": 50})
    infos = payload["data"]
    if not infos:
        raise listing.AscError("App Store Connect returned no app infos.")
    preferred = []
    for info in infos:
        attrs = info.get("attributes") or {}
        state = attrs.get("state") or attrs.get("appStoreState") or ""
        listing.log(f"appInfo {info['id']}: state={state}")
        if state == PREPARE_STATE:
            preferred.append(info)
    if preferred:
        return preferred[0]
    if len(infos) == 1:
        return infos[0]
    raise listing.AscError(
        f"No app info is in {PREPARE_STATE}, so the age rating declaration cannot be edited safely."
    )


def read_age_rating(client: listing.AscClient, app_info_id: str) -> dict[str, Any]:
    return client.request("GET", f"/v1/appInfos/{app_info_id}/ageRatingDeclaration")["data"]


def apply_age_rating_fills(
    client: listing.AscClient,
    declaration: dict[str, Any],
    fills: dict[str, Any],
    dry_run: bool,
) -> None:
    if not fills:
        listing.log("No unanswered age rating fields need a none answer.")
        return
    for field, value in fills.items():
        listing.log(f"Age rating {field} is unanswered; will set {format_value(value)}.")
    if dry_run:
        listing.log("Dry run: leaving the age rating declaration unchanged.")
        return
    client.request(
        "PATCH",
        f"/v1/ageRatingDeclarations/{declaration['id']}",
        body={
            "data": {
                "type": "ageRatingDeclarations",
                "id": declaration["id"],
                "attributes": fills,
            }
        },
    )
    listing.log("Updated only the unanswered age rating fields listed above.")


def format_value(value: Any) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    return str(value)


def existing_open_submission(client: listing.AscClient, app_id: str) -> dict[str, Any] | None:
    payload = client.get_all(
        "/v1/reviewSubmissions",
        {"filter[app]": app_id, "filter[platform]": PLATFORM, "limit": 50},
    )
    for item in payload["data"]:
        attrs = item.get("attributes") or {}
        state = attrs.get("state")
        submitted = attrs.get("submitted")
        listing.log(
            f"reviewSubmission {item['id']}: state={state} submitted={submitted}"
        )
        if state in {"READY_FOR_REVIEW", "UNRESOLVED_ISSUES"} and not submitted:
            return item
        if state in {"WAITING_FOR_REVIEW", "IN_REVIEW"}:
            raise listing.AscError(
                f"A review submission is already {state}. Refusing to create another."
            )
    return None


def submit_for_review(
    client: listing.AscClient,
    app_id: str,
    version_id: str,
    dry_run: bool,
) -> None:
    existing = existing_open_submission(client, app_id)
    if dry_run:
        if existing:
            listing.log(f"Dry run: would reuse review submission {existing['id']}.")
        else:
            listing.log("Dry run: would create a review submission for this app.")
        listing.log(f"Dry run: would add appStoreVersion {version_id} to the submission.")
        listing.log("Dry run: would submit the review submission. The version would not be released.")
        return

    if existing:
        submission = existing
        listing.log(f"Reusing open review submission {submission['id']}.")
    else:
        submission = client.request(
            "POST",
            "/v1/reviewSubmissions",
            body={
                "data": {
                    "type": "reviewSubmissions",
                    "attributes": {"platform": PLATFORM},
                    "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                }
            },
            expected=(201,),
        )["data"]
        listing.log(f"Created review submission {submission['id']}.")

    items = client.get_all(
        f"/v1/reviewSubmissions/{submission['id']}/items",
        {"limit": 50, "include": "appStoreVersion"},
    )["data"]
    already = False
    for item in items:
        rel = ((item.get("relationships") or {}).get("appStoreVersion") or {}).get("data") or {}
        if rel.get("id") == version_id:
            already = True
            break
    if already:
        listing.log(f"Version {TARGET_VERSION} is already on review submission {submission['id']}.")
    else:
        client.request(
            "POST",
            "/v1/reviewSubmissionItems",
            body={
                "data": {
                    "type": "reviewSubmissionItems",
                    "relationships": {
                        "reviewSubmission": {
                            "data": {"type": "reviewSubmissions", "id": submission["id"]}
                        },
                        "appStoreVersion": {
                            "data": {"type": "appStoreVersions", "id": version_id}
                        },
                    },
                }
            },
            expected=(201,),
        )
        listing.log(f"Added appStoreVersion {version_id} to review submission {submission['id']}.")

    submitted = client.request(
        "PATCH",
        f"/v1/reviewSubmissions/{submission['id']}",
        body={
            "data": {
                "type": "reviewSubmissions",
                "id": submission["id"],
                "attributes": {"submitted": True},
            }
        },
    )["data"]
    state = (submitted.get("attributes") or {}).get("state")
    listing.log(
        f"Submitted {TARGET_VERSION} for App Review. Submission state={state}. "
        "The version was not released."
    )


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print the planned checks and writes without changing App Store Connect.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    confirm_submit_allowed(args.dry_run)
    if args.dry_run:
        listing.log("Dry run: App Store Connect will be read, not changed.")

    key_id = os.environ.get("APP_STORE_CONNECT_KEY_IDENTIFIER", "").strip()
    issuer_id = os.environ.get("APP_STORE_CONNECT_ISSUER_ID", "").strip()
    app_id = os.environ.get("APP_STORE_APPLE_ID", "6814680880").strip()
    bundle_id = os.environ.get("BUNDLE_ID", "com.zalla.browser").strip()
    if not key_id or not issuer_id:
        raise listing.AscError(
            "APP_STORE_CONNECT_KEY_IDENTIFIER and APP_STORE_CONNECT_ISSUER_ID are required"
        )

    client = listing.AscClient(key_id, issuer_id, listing.load_private_key())
    app = client.request("GET", f"/v1/apps/{app_id}")["data"]
    app_bundle = (app.get("attributes") or {}).get("bundleId")
    listing.log(f"App {app_id}: bundleId={app_bundle}")
    if app_bundle != bundle_id:
        raise listing.AscError(f"Apple ID {app_id} belongs to {app_bundle}, expected {bundle_id}")

    versions = listing.find_versions(client, app_id)
    version = find_prepare_version(versions)
    attrs = version.get("attributes") or {}
    release_type = attrs.get("releaseType")
    listing.log(
        f"Version {attrs.get('versionString')}: id={version['id']} "
        f"state={version_state(version)} releaseType={release_type}"
    )
    if not release_type:
        raise listing.AscError(f"Version {TARGET_VERSION} has no releaseType.")

    build = attached_valid_build(client, version["id"])
    notes = en_us_whats_new(client, version["id"])
    listing.log(f"Version: {TARGET_VERSION}")
    listing.log(f"Build: {(build.get('attributes') or {}).get('version')}")
    listing.log(f"{LOCALE} whatsNew:")
    listing.log(notes.rstrip())

    info = editable_app_info(client, app_id)
    declaration = read_age_rating(client, info["id"])
    decl_attrs = declaration.get("attributes") or {}
    fills, blockers = planned_age_rating_fills(decl_attrs)
    if blockers:
        raise listing.AscError(
            "Age rating fields are unanswered and are not clearly none for this browser: "
            + ", ".join(blockers)
        )
    apply_age_rating_fills(client, declaration, fills, args.dry_run)
    submit_for_review(client, app_id, version["id"], args.dry_run)
    listing.log(f"Kept existing releaseType {release_type}.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except listing.AscError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
