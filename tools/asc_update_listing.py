#!/usr/bin/env python3
"""Update the Zalla App Store Connect listing for one version.

Uses the App Store Connect API key already injected by Codemagic
(APP_STORE_CONNECT_KEY_IDENTIFIER, APP_STORE_CONNECT_ISSUER_ID,
APP_STORE_CONNECT_PRIVATE_KEY). Does not submit for review, release,
or change pricing, in-app purchases, age ratings, or the live version.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

API_BASE = "https://api.appstoreconnect.apple.com"
LIVE_VERSION = "1.0.1"
TARGET_VERSION = "1.0.2"
def requested_build_number() -> str:
    """Optional pin. Empty means attach the newest VALID build for TARGET_VERSION."""
    return os.environ.get("APP_STORE_BUILD", "").strip()


def build_sort_key(build: dict[str, Any]) -> tuple[str, int]:
    attrs = build.get("attributes") or {}
    version = str(attrs.get("version") or "0")
    try:
        version_number = int(version)
    except ValueError:
        version_number = 0
    return (str(attrs.get("uploadedDate") or ""), version_number)


def newest_valid_build(builds: list[dict[str, Any]]) -> dict[str, Any] | None:
    valid = []
    for build in builds:
        attrs = build.get("attributes") or {}
        if attrs.get("processingState") != "VALID":
            continue
        if attrs.get("expired"):
            continue
        valid.append(build)
    if not valid:
        return None
    valid.sort(key=build_sort_key, reverse=True)
    return valid[0]


def builds_for_version(
    payload: dict[str, Any],
    version: str,
) -> list[dict[str, Any]]:
    included = {(item.get("type"), item.get("id")): item for item in payload.get("included") or []}
    matched: list[dict[str, Any]] = []
    for build in payload.get("data") or []:
        rel = ((build.get("relationships") or {}).get("preReleaseVersion") or {}).get("data") or {}
        pre = included.get((rel.get("type"), rel.get("id"))) or {}
        pre_version = (pre.get("attributes") or {}).get("version")
        if pre_version in (None, version):
            matched.append(build)
    return matched
LOCALE = "en-US"
PLATFORM = "IOS"
EDITABLE_STATES = {
    "PREPARE_FOR_SUBMISSION",
    "DEVELOPER_REJECTED",
    "REJECTED",
    "METADATA_REJECTED",
    "INVALID_BINARY",
    "WAITING_FOR_EXPORT_COMPLIANCE",
}
SCREENSHOT_SPECS = (
    {
        "folder": "APP_IPHONE_67",
        "legacy_display_type": "APP_IPHONE_67",
        "width": 1290,
        "height": 2796,
        "screen_dimension": "6.9",
        "fallback_placement_group": "IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE",
        "label": "iPhone 6.9-inch / Dynamic Island large",
    },
    {
        "folder": "APP_IPHONE_65",
        "legacy_display_type": "APP_IPHONE_65",
        "width": 1284,
        "height": 2778,
        "screen_dimension": "6.5",
        "fallback_placement_group": "IPHONE_FACE_ID_LARGE_PROFILE",
        "label": "iPhone 6.5-inch / Face ID large",
    },
)
LOCALIZATION_INFO_FIELDS = (
    "description",
    "keywords",
    "marketingUrl",
    "promotionalText",
    "supportUrl",
    "whatsNew",
)
AGE_RATING_FIELDS = (
    "advertising",
    "alcoholTobaccoOrDrugUseOrReferences",
    "contests",
    "gambling",
    "gamblingSimulated",
    "gunsOrOtherWeapons",
    "healthOrWellnessTopics",
    "kidsAgeBand",
    "lootBox",
    "medicalOrTreatmentInformation",
    "messagingAndChat",
    "parentalControls",
    "profanityOrCrudeHumor",
    "ageAssurance",
    "sexualContentGraphicAndNudity",
    "sexualContentOrNudity",
    "socialMedia",
    "socialMediaAgeRestricted",
    "sharedLocation",
    "datingAndRelationships",
    "horrorOrFearThemes",
    "matureOrSuggestiveThemes",
    "unrestrictedWebAccess",
    "userGeneratedContent",
    "violenceCartoonOrFantasy",
    "violenceRealisticProlongedGraphicOrSadistic",
    "violenceRealistic",
    "ageRatingOverride",
    "ageRatingOverrideV2",
    "koreaAgeRatingOverride",
    "gracRatingClassificationNumber",
    "developerAgeRatingInfoUrl",
)


class AscError(RuntimeError):
    def __init__(self, message: str, status: int | None = None, payload: Any = None):
        super().__init__(message)
        self.status = status
        self.payload = payload


def log(message: str) -> None:
    print(message, flush=True)


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


PEM_BEGIN_RE = re.compile(r"-----BEGIN [A-Z0-9 ]+-----")
PEM_BLOCK_RE = re.compile(
    r"-----BEGIN ([A-Z0-9 ]+)-----\s*(.*?)\s*-----END \1-----",
    re.DOTALL,
)
BASE64_BODY_RE = re.compile(r"^[A-Za-z0-9+/]+={0,2}$")
PRIVATE_KEY_HEADER = "-----BEGIN PRIVATE KEY-----"
PRIVATE_KEY_FOOTER = "-----END PRIVATE KEY-----"
KEY_FILE_ENV_NAMES = (
    "APP_STORE_CONNECT_PRIVATE_KEY",
    "APP_STORE_CONNECT_PRIVATE_KEY_PATH",
    "APP_STORE_CONNECT_KEY_PATH",
)


def normalize_key_text(raw: str) -> str:
    text = raw.strip().lstrip("\ufeff")
    if len(text) >= 2 and text[0] == text[-1] and text[0] in {'"', "'"}:
        text = text[1:-1].strip()
    text = text.replace("\\r\\n", "\n").replace("\\n", "\n").replace("\\r", "\n")
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    return text.strip()


def looks_like_base64(value: str) -> bool:
    compact = "".join(value.split())
    return len(compact) >= 32 and bool(BASE64_BODY_RE.fullmatch(compact))


def decode_base64_text(value: str) -> str | None:
    compact = "".join(value.split())
    if not compact:
        return None
    pad = (-len(compact)) % 4
    try:
        decoded = base64.b64decode(compact + ("=" * pad), validate=False)
        return decoded.decode("utf-8")
    except (ValueError, UnicodeDecodeError):
        return None


def wrap_raw_private_key(body: str) -> str:
    compact = "".join(body.split())
    lines = [compact[index : index + 64] for index in range(0, len(compact), 64)]
    return PRIVATE_KEY_HEADER + "\n" + "\n".join(lines) + "\n" + PRIVATE_KEY_FOOTER + "\n"


def canonicalize_pem(text: str) -> str:
    match = PEM_BLOCK_RE.search(text)
    if not match:
        raise AscError("App Store Connect private key is not a usable PEM private key")
    label = match.group(1)
    body = "".join(match.group(2).split())
    lines = [body[index : index + 64] for index in range(0, len(body), 64)]
    return f"-----BEGIN {label}-----\n" + "\n".join(lines) + f"\n-----END {label}-----\n"


def validate_pem_private_key(pem: str) -> None:
    try:
        from cryptography.hazmat.primitives.serialization import load_pem_private_key
    except ImportError as exc:
        raise AscError(
            "cryptography is required to load the App Store Connect private key. "
            "Install with: python3 -m pip install cryptography"
        ) from exc
    try:
        load_pem_private_key(pem.encode("utf-8"), password=None)
    except Exception:
        raise AscError("App Store Connect private key could not be loaded as a PEM private key") from None


def normalize_private_key_text(raw: str) -> tuple[str, str]:
    text = normalize_key_text(raw)
    detected = None
    candidate = text

    if PEM_BEGIN_RE.search(text):
        detected = "PEM"
        candidate = text
    else:
        decoded = decode_base64_text(text)
        if decoded:
            decoded_text = normalize_key_text(decoded)
            if PEM_BEGIN_RE.search(decoded_text):
                detected = "base64 PEM"
                candidate = decoded_text
        if detected is None and looks_like_base64(text):
            detected = "raw body"
            candidate = wrap_raw_private_key(text)

    if detected is None or not PEM_BEGIN_RE.search(candidate):
        raise AscError("App Store Connect private key is not a usable PEM, base64 PEM, or raw key body")

    pem = canonicalize_pem(candidate)
    validate_pem_private_key(pem)
    return pem, detected


def iter_private_key_files() -> list[Path]:
    found: list[Path] = []
    seen: set[Path] = set()

    def add(path: Path) -> None:
        try:
            resolved = path.expanduser().resolve()
        except OSError:
            return
        if resolved in seen or not resolved.is_file():
            return
        seen.add(resolved)
        found.append(resolved)

    for name in KEY_FILE_ENV_NAMES:
        value = os.environ.get(name, "").strip()
        if value.lower().endswith(".p8"):
            add(Path(value))

    for name, value in os.environ.items():
        stripped = value.strip()
        if stripped.lower().endswith(".p8"):
            add(Path(stripped))

    key_id = os.environ.get("APP_STORE_CONNECT_KEY_IDENTIFIER", "").strip()
    search_dirs = [
        Path("private_keys"),
        Path.home() / "private_keys",
        Path.home() / ".private_keys",
        Path.home() / ".appstoreconnect" / "private_keys",
    ]
    for directory in search_dirs:
        if key_id:
            add(directory / f"AuthKey_{key_id}.p8")
        if directory.is_dir():
            for path in sorted(directory.glob("AuthKey_*.p8")):
                add(path)
    return found


def load_private_key() -> str:
    raw = os.environ.get("APP_STORE_CONNECT_PRIVATE_KEY", "")
    env_error: AscError | None = None

    if raw.strip():
        stripped = raw.strip()
        if stripped.lower().endswith(".p8") and Path(stripped).expanduser().is_file():
            try:
                pem, _detected = normalize_private_key_text(Path(stripped).expanduser().read_text(encoding="utf-8"))
                log("Private key format: file")
                return pem
            except (OSError, AscError) as exc:
                env_error = exc if isinstance(exc, AscError) else AscError("App Store Connect private key file could not be read")
        else:
            try:
                pem, detected = normalize_private_key_text(raw)
                log(f"Private key format: {detected}")
                return pem
            except AscError as exc:
                env_error = exc

    for path in iter_private_key_files():
        try:
            pem, _detected = normalize_private_key_text(path.read_text(encoding="utf-8"))
            log("Private key format: file")
            return pem
        except (OSError, AscError):
            continue

    if env_error is not None:
        raise env_error
    if not raw.strip():
        raise AscError("APP_STORE_CONNECT_PRIVATE_KEY is missing")
    raise AscError("App Store Connect private key could not be loaded as a PEM private key")


def make_token(key_id: str, issuer_id: str, private_key: str) -> str:
    try:
        import jwt  # type: ignore
    except ImportError as exc:
        raise AscError("PyJWT is required. Install with: python3 -m pip install PyJWT cryptography") from exc

    now = int(time.time())
    token = jwt.encode(
        {
            "iss": issuer_id,
            "iat": now,
            "exp": now + 19 * 60,
            "aud": "appstoreconnect-v1",
        },
        private_key,
        algorithm="ES256",
        headers={"kid": key_id, "typ": "JWT"},
    )
    if isinstance(token, bytes):
        return token.decode("ascii")
    return token


def png_info(path: Path) -> tuple[int, int, int]:
    with path.open("rb") as handle:
        signature = handle.read(8)
        if signature != b"\x89PNG\r\n\x1a\n":
            raise AscError(f"{path} is not a PNG")
        length = struct.unpack(">I", handle.read(4))[0]
        chunk_type = handle.read(4)
        data = handle.read(length)
        if chunk_type != b"IHDR" or length < 13:
            raise AscError(f"{path} is missing a PNG IHDR chunk")
        width, height, _bit_depth, color_type = struct.unpack(">IIBB", data[:10])
        return width, height, color_type


def list_screenshots(folder: Path) -> list[Path]:
    files = sorted(path for path in folder.iterdir() if path.suffix.lower() == ".png")
    if len(files) != 8:
        raise AscError(f"{folder} must contain exactly 8 PNG screenshots, found {len(files)}")
    expected_prefixes = [f"{index:02d}-" for index in range(1, 9)]
    for path, prefix in zip(files, expected_prefixes):
        if not path.name.startswith(prefix):
            raise AscError(f"{path.name} is out of order; expected prefix {prefix}")
    return files


def validate_listing_dir(listing_dir: Path) -> dict[str, Any]:
    metadata_dir = listing_dir / "metadata"
    notes_path = metadata_dir / LOCALE / "release_notes.txt"
    if not notes_path.is_file():
        raise AscError(f"Missing release notes: {notes_path}")

    extra_metadata = []
    if metadata_dir.is_dir():
        for path in sorted(metadata_dir.rglob("*")):
            if path.is_file() and path != notes_path:
                extra_metadata.append(str(path.relative_to(listing_dir)))
    if extra_metadata:
        raise AscError(
            "Metadata path must contain only en-US release_notes.txt. Extra files: "
            + ", ".join(extra_metadata)
        )

    notes = notes_path.read_text(encoding="utf-8")
    if not notes.strip():
        raise AscError("release_notes.txt is empty")

    screenshots: dict[str, list[Path]] = {}
    for spec in SCREENSHOT_SPECS:
        folder = listing_dir / "screenshots" / LOCALE / spec["folder"]
        if not folder.is_dir():
            raise AscError(f"Missing screenshot folder: {folder}")
        files = list_screenshots(folder)
        for path in files:
            width, height, color_type = png_info(path)
            if (width, height) != (spec["width"], spec["height"]):
                raise AscError(
                    f"{path} is {width}x{height}; expected {spec['width']}x{spec['height']}"
                )
            if color_type in (4, 6):
                raise AscError(f"{path} has an alpha channel; App Store screenshots must be opaque")
        screenshots[spec["folder"]] = files

    return {"notes": notes, "notes_path": notes_path, "screenshots": screenshots}


class AscClient:
    def __init__(self, key_id: str, issuer_id: str, private_key: str):
        self.key_id = key_id
        self.issuer_id = issuer_id
        self.private_key = private_key
        self._token = ""
        self._token_expires_at = 0.0

    def token(self) -> str:
        if not self._token or time.time() > self._token_expires_at:
            self._token = make_token(self.key_id, self.issuer_id, self.private_key)
            self._token_expires_at = time.time() + 15 * 60
        return self._token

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
        url = path if path.startswith("http") else f"{API_BASE}{path}"
        if params:
            url += ("&" if "?" in url else "?") + urllib.parse.urlencode(params, doseq=True)
        data = None if body is None else json.dumps(body).encode("utf-8")
        headers = {
            "Authorization": f"Bearer {self.token()}",
            "Accept": "application/json",
        }
        if data is not None:
            headers["Content-Type"] = "application/json"

        last_error: Exception | None = None
        for attempt in range(retry):
            req = urllib.request.Request(url, data=data, headers=headers, method=method)
            try:
                with urllib.request.urlopen(req, timeout=120) as response:
                    raw = response.read()
                    if response.status not in expected:
                        raise AscError(f"{method} {path} returned HTTP {response.status}", response.status)
                    if not raw:
                        return None
                    return json.loads(raw.decode("utf-8"))
            except urllib.error.HTTPError as exc:
                payload = exc.read().decode("utf-8", errors="replace")
                parsed: Any
                try:
                    parsed = json.loads(payload) if payload else None
                except json.JSONDecodeError:
                    parsed = payload
                if exc.code in (429, 500, 502, 503, 504) and attempt < retry - 1:
                    wait = min(2 ** attempt, 20)
                    log(f"Retrying {method} {path} after HTTP {exc.code} in {wait}s")
                    time.sleep(wait)
                    last_error = exc
                    continue
                detail = payload
                if isinstance(parsed, dict):
                    errors = parsed.get("errors") or []
                    detail = "; ".join(
                        f"{item.get('code', '')} {item.get('detail') or item.get('title') or ''}".strip()
                        for item in errors
                    ) or payload
                raise AscError(f"{method} {path} failed: HTTP {exc.code}: {detail}", exc.code, parsed) from exc
            except urllib.error.URLError as exc:
                if attempt < retry - 1:
                    wait = min(2 ** attempt, 20)
                    log(f"Retrying {method} {path} after network error in {wait}s")
                    time.sleep(wait)
                    last_error = exc
                    continue
                raise AscError(f"{method} {path} failed: {exc}") from exc
        raise AscError(f"{method} {path} failed after retries: {last_error}")

    def get_all(self, path: str, params: dict[str, Any] | None = None) -> dict[str, Any]:
        payload = self.request("GET", path, params=params)
        data = list(payload.get("data") or [])
        included = list(payload.get("included") or [])
        next_url = ((payload.get("links") or {}).get("next"))
        while next_url:
            page = self.request("GET", next_url)
            data.extend(page.get("data") or [])
            included.extend(page.get("included") or [])
            next_url = ((page.get("links") or {}).get("next"))
        return {"data": data, "included": included}

    def upload_bytes(self, operation: dict[str, Any], blob: bytes) -> None:
        offset = int(operation["offset"])
        length = int(operation["length"])
        chunk = blob[offset : offset + length]
        headers = {item["name"]: item["value"] for item in operation.get("requestHeaders") or []}
        req = urllib.request.Request(
            operation["url"],
            data=chunk,
            headers=headers,
            method=operation.get("method") or "PUT",
        )
        try:
            with urllib.request.urlopen(req, timeout=180) as response:
                if response.status not in (200, 201, 204):
                    raise AscError(f"Asset upload returned HTTP {response.status}", response.status)
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", errors="replace")
            raise AscError(f"Asset upload failed: HTTP {exc.code}: {detail}", exc.code) from exc


def version_state(version: dict[str, Any]) -> str:
    attrs = version.get("attributes") or {}
    return attrs.get("appVersionState") or attrs.get("appStoreState") or "UNKNOWN"


def find_versions(client: AscClient, app_id: str) -> list[dict[str, Any]]:
    payload = client.get_all(
        f"/v1/apps/{app_id}/appStoreVersions",
        {"filter[platform]": PLATFORM, "limit": 200},
    )
    return payload["data"]


def snapshot_live_version(client: AscClient, versions: list[dict[str, Any]]) -> dict[str, Any] | None:
    live = next((item for item in versions if (item.get("attributes") or {}).get("versionString") == LIVE_VERSION), None)
    if not live:
        log(f"Live version {LIVE_VERSION} was not found in the iOS version list.")
        return None
    loc_payload = client.get_all(f"/v1/appStoreVersions/{live['id']}/appStoreVersionLocalizations", {"limit": 50})
    en_us = next((item for item in loc_payload["data"] if (item.get("attributes") or {}).get("locale") == LOCALE), None)
    snap = {
        "id": live["id"],
        "state": version_state(live),
        "whatsNew": ((en_us or {}).get("attributes") or {}).get("whatsNew"),
        "localization_id": (en_us or {}).get("id"),
    }
    log(
        f"Live {LIVE_VERSION} snapshot: id={snap['id']} state={snap['state']} "
        f"en-US whatsNew length={len(snap['whatsNew'] or '')}"
    )
    return snap


def assert_live_unchanged(client: AscClient, before: dict[str, Any] | None) -> None:
    if not before:
        return
    live = client.request("GET", f"/v1/appStoreVersions/{before['id']}")["data"]
    loc = None
    if before.get("localization_id"):
        loc = client.request("GET", f"/v1/appStoreVersionLocalizations/{before['localization_id']}")["data"]
    after_state = version_state(live)
    after_notes = ((loc or {}).get("attributes") or {}).get("whatsNew")
    if after_state != before["state"] or after_notes != before["whatsNew"]:
        raise AscError(
            f"Live version {LIVE_VERSION} changed unexpectedly "
            f"(state {before['state']} -> {after_state})."
        )
    log(f"Confirmed live {LIVE_VERSION} is unchanged.")


def ensure_target_version(client: AscClient, app_id: str, versions: list[dict[str, Any]]) -> dict[str, Any]:
    target = next(
        (item for item in versions if (item.get("attributes") or {}).get("versionString") == TARGET_VERSION),
        None,
    )
    if target:
        state = version_state(target)
        log(f"Found existing iOS version {TARGET_VERSION}: id={target['id']} state={state}")
        if state not in EDITABLE_STATES:
            raise AscError(
                f"Version {TARGET_VERSION} is in state {state}, which is not editable. Refusing to change it."
            )
        return target

    live = next(
        (item for item in versions if (item.get("attributes") or {}).get("versionString") == LIVE_VERSION),
        None,
    )
    attributes: dict[str, Any] = {"platform": PLATFORM, "versionString": TARGET_VERSION}
    if live:
        live_attrs = live.get("attributes") or {}
        if live_attrs.get("copyright"):
            attributes["copyright"] = live_attrs["copyright"]
        if live_attrs.get("releaseType"):
            attributes["releaseType"] = live_attrs["releaseType"]
        log(
            f"Creating iOS version {TARGET_VERSION} from live {LIVE_VERSION} "
            f"(copyright/releaseType copied; live version is not modified)."
        )
    else:
        log(f"Creating iOS version {TARGET_VERSION}.")

    created = client.request(
        "POST",
        "/v1/appStoreVersions",
        body={
            "data": {
                "type": "appStoreVersions",
                "attributes": attributes,
                "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
            }
        },
        expected=(201,),
    )["data"]
    log(f"Created version {TARGET_VERSION}: id={created['id']} state={version_state(created)}")
    return created


def ensure_en_us_localization(client: AscClient, version_id: str, notes: str) -> dict[str, Any]:
    localization = None
    for attempt in range(6):
        payload = client.get_all(
            f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations",
            {"limit": 50},
        )
        localization = next(
            (item for item in payload["data"] if (item.get("attributes") or {}).get("locale") == LOCALE),
            None,
        )
        if localization is not None or attempt == 5:
            break
        log(f"{LOCALE} localization is not visible yet; retrying.")
        time.sleep(2)
    if localization is None:
        log(f"Creating {LOCALE} localization on {TARGET_VERSION} with What's New only.")
        localization = client.request(
            "POST",
            "/v1/appStoreVersionLocalizations",
            body={
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "attributes": {"locale": LOCALE, "whatsNew": notes.rstrip() + "\n"},
                    "relationships": {
                        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}
                    },
                }
            },
            expected=(201,),
        )["data"]
    else:
        current = ((localization.get("attributes") or {}).get("whatsNew")) or ""
        desired = notes.rstrip() + "\n"
        if current.rstrip() + "\n" == desired:
            log(f"{LOCALE} What's New on {TARGET_VERSION} already matches release_notes.txt.")
        else:
            log(f"Updating only {LOCALE} whatsNew on {TARGET_VERSION}.")
            localization = client.request(
                "PATCH",
                f"/v1/appStoreVersionLocalizations/{localization['id']}",
                body={
                    "data": {
                        "type": "appStoreVersionLocalizations",
                        "id": localization["id"],
                        "attributes": {"whatsNew": desired},
                    }
                },
            )["data"]
    return localization


def log_localization_gaps(localization: dict[str, Any]) -> None:
    attrs = localization.get("attributes") or {}
    missing = [field for field in LOCALIZATION_INFO_FIELDS if not attrs.get(field)]
    log(f"{LOCALE} localization fields on {TARGET_VERSION}:")
    for field in LOCALIZATION_INFO_FIELDS:
        value = attrs.get(field)
        status = "set" if value else "MISSING"
        preview = ""
        if isinstance(value, str) and value:
            preview = f" ({len(value)} chars)"
        log(f"  {field}: {status}{preview}")
    if missing:
        log("Fields the API reports empty on this localization: " + ", ".join(missing))
    else:
        log("No empty localization fields reported for " + LOCALE + ".")


def log_age_rating(client: AscClient, app_id: str) -> None:
    log("Read-only age rating declaration:")
    try:
        payload = client.request(
            "GET",
            f"/v1/apps/{app_id}/appInfos",
            params={
                "include": "ageRatingDeclaration",
                "limit": 50,
                "fields[appInfos]": "appStoreState,state,appStoreAgeRating,ageRatingDeclaration",
            },
        )
    except AscError as exc:
        log(f"  Could not read app infos / age rating: {exc}")
        return

    included = {(item.get("type"), item.get("id")): item for item in payload.get("included") or []}
    infos = payload.get("data") or []
    if not infos:
        log("  API returned no app infos.")
        return

    for info in infos:
        attrs = info.get("attributes") or {}
        log(
            f"  appInfo {info['id']}: state={attrs.get('state') or attrs.get('appStoreState')} "
            f"appStoreAgeRating={attrs.get('appStoreAgeRating')}"
        )
        rel = ((info.get("relationships") or {}).get("ageRatingDeclaration") or {}).get("data") or {}
        declaration = included.get((rel.get("type"), rel.get("id")))
        if declaration is None:
            try:
                declaration = client.request("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")["data"]
            except AscError as exc:
                log(f"    Could not read ageRatingDeclaration: {exc}")
                continue
        decl_attrs = declaration.get("attributes") or {}
        log(f"    declaration id={declaration.get('id')}")
        missing = []
        for field in AGE_RATING_FIELDS:
            if field not in decl_attrs:
                missing.append(f"{field} (absent from API response)")
                log(f"    {field}: ABSENT")
                continue
            value = decl_attrs.get(field)
            log(f"    {field}: {json.dumps(value)}")
            if value is None:
                missing.append(field)
        extra_nulls = [
            key
            for key, value in decl_attrs.items()
            if key not in AGE_RATING_FIELDS and value is None
        ]
        if missing or extra_nulls:
            log("    Fields the API reports missing or unanswered: " + ", ".join(missing + extra_nulls))
        else:
            log("    No null age-rating fields reported on this declaration.")


def resolve_asset_library(client: AscClient, app_id: str) -> str | None:
    try:
        payload = client.request("GET", f"/v1/apps/{app_id}/assetLibrary")
    except AscError as exc:
        if exc.status in (404, 403):
            log(f"App Asset Library is unavailable ({exc.status}); will use legacy screenshot sets.")
            return None
        raise
    library_id = (payload.get("data") or {}).get("id")
    if not library_id:
        log("App Asset Library response had no id; will use legacy screenshot sets.")
        return None
    log(f"Using App Asset Library {library_id}.")
    return library_id


def load_ref_data(client: AscClient) -> dict[str, Any] | None:
    try:
        payload = client.request("GET", "/v1/appAssetLibraryRefData")
    except AscError as exc:
        log(f"Could not read App Asset Library reference data: {exc}")
        return None
    data = payload.get("data") or []
    if not data:
        return None
    return data[0].get("attributes") or {}


def spec_matches(spec: dict[str, Any], width: int, height: int) -> bool:
    dims = spec.get("dimensions") or {}
    return (
        dims.get("minWidth") == width
        and dims.get("maxWidth") == width
        and dims.get("minHeight") == height
        and dims.get("maxHeight") == height
    )


def resolve_placement_group(ref: dict[str, Any] | None, screenshot_spec: dict[str, Any]) -> str:
    fallback = screenshot_spec["fallback_placement_group"]
    if not ref:
        log(f"  Reference data missing; using fallback placement group {fallback}.")
        return fallback

    matching_specs = [
        spec
        for spec in ref.get("imageSpecs") or []
        if spec_matches(spec, screenshot_spec["width"], screenshot_spec["height"])
        and "APP_SCREENSHOT" in (spec.get("compatiblePlacementTypes") or ["APP_SCREENSHOT"])
    ]
    spec_ids = {spec.get("specId") for spec in matching_specs if spec.get("specId")}
    groups_by_id = {
        item.get("placementProfileGroupId"): item for item in ref.get("placementProfileGroups") or []
    }
    display_by_id = {item.get("displayClassId"): item for item in ref.get("displayClasses") or []}
    screenshot_type = next(
        (item for item in ref.get("placementTypes") or [] if item.get("placementTypeId") == "APP_SCREENSHOT"),
        None,
    )
    candidates: list[str] = []
    if screenshot_type:
        for mapping in screenshot_type.get("specMappings") or []:
            group_id = mapping.get("placementGroupId")
            specs = set(mapping.get("specs") or [])
            if not group_id or not (specs & spec_ids):
                continue
            group = groups_by_id.get(group_id) or {}
            if group.get("platform") not in (None, "IPHONE_APP_STORE"):
                continue
            display = display_by_id.get(group.get("displayClassId")) or {}
            dimensions = [str(value) for value in display.get("screenDimensions") or []]
            if screenshot_spec["screen_dimension"] in dimensions or not dimensions:
                candidates.append(group_id)

    unique = []
    for group_id in candidates:
        if group_id not in unique:
            unique.append(group_id)
    if len(unique) == 1:
        log(
            f"  {screenshot_spec['label']}: placement group {unique[0]} "
            f"(legacy {screenshot_spec['legacy_display_type']})."
        )
        return unique[0]
    if fallback in unique:
        log(f"  Multiple groups matched {screenshot_spec['label']}; using {fallback}.")
        return fallback
    if unique:
        log(f"  Using first matching placement group {unique[0]} for {screenshot_spec['label']}.")
        return unique[0]
    log(f"  No catalog match for {screenshot_spec['label']}; using fallback {fallback}.")
    return fallback


READY_IMAGE_STATES = {
    "PREPARE_FOR_SUBMISSION",
    "COMPLETE",
    "READY_FOR_REVIEW",
    "WAITING_FOR_REVIEW",
    "IN_REVIEW",
    "ACCEPTED",
    "APPROVED",
}
MAX_SCREENSHOTS_PER_GROUP = 10


def file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def screenshot_reference_name(folder: str, path: Path) -> str:
    return f"Zalla {TARGET_VERSION} {folder} {path.stem} {file_sha256(path)[:12]}"


def legacy_screenshot_reference_name(folder: str, path: Path) -> str:
    return f"Zalla {TARGET_VERSION} {folder} {path.stem}"


def is_duplicate_reference_error(exc: AscError) -> bool:
    text = str(exc)
    return exc.status == 409 and "DUPLICATE" in text and "Reference name" in text


def image_matches_file(image: dict[str, Any], path: Path) -> bool:
    attrs = image.get("attributes") or {}
    if attrs.get("fileSize") != path.stat().st_size:
        return False
    file_name = attrs.get("fileName")
    if file_name and file_name != path.name:
        return False
    asset = attrs.get("imageAsset") or {}
    width, height, _color = png_info(path)
    if asset.get("width") not in (None, width) or asset.get("height") not in (None, height):
        return False
    return True


def find_library_images_by_reference(
    client: Any,
    library_id: str,
    reference_name: str,
) -> list[dict[str, Any]]:
    payload = client.get_all(
        f"/v1/appAssetLibraries/{library_id}/images",
        {
            "filter[referenceName]": reference_name,
            "filter[category]": "APP_SCREENSHOTS_AND_PREVIEWS",
            "limit": 50,
        },
    )
    return payload["data"]


def reusable_library_image(
    client: Any,
    library_id: str,
    path: Path,
    reference_names: list[str],
) -> dict[str, Any] | None:
    for reference_name in reference_names:
        for image in find_library_images_by_reference(client, library_id, reference_name):
            state = (image.get("attributes") or {}).get("state")
            if state in READY_IMAGE_STATES and image_matches_file(image, path):
                return image
    return None


def wait_for_library_image(client: AscClient, image_id: str, timeout: int = 180) -> dict[str, Any]:
    deadline = time.time() + timeout
    while time.time() < deadline:
        image = client.request("GET", f"/v1/appAssetLibraryImages/{image_id}")["data"]
        state = (image.get("attributes") or {}).get("state")
        if state in {"PREPARE_FOR_SUBMISSION", "APPROVED"}:
            return image
        if state == "FAILED":
            details = (image.get("attributes") or {}).get("stateDetails")
            raise AscError(f"Asset library image {image_id} failed processing: {details}")
        time.sleep(2)
    raise AscError(f"Timed out waiting for asset library image {image_id} to finish processing")


def upload_library_image(
    client: AscClient,
    library_id: str,
    path: Path,
    reference_name: str,
) -> dict[str, Any]:
    blob = path.read_bytes()
    reserved = client.request(
        "POST",
        "/v1/appAssetLibraryImages",
        body={
            "data": {
                "type": "appAssetLibraryImages",
                "attributes": {
                    "fileName": path.name,
                    "fileSize": len(blob),
                    "category": "APP_SCREENSHOTS_AND_PREVIEWS",
                    "referenceName": reference_name,
                },
                "relationships": {
                    "assetLibrary": {"data": {"type": "appAssetLibraries", "id": library_id}}
                },
            }
        },
        expected=(201,),
    )["data"]
    operations = (reserved.get("attributes") or {}).get("uploadOperations") or []
    if not operations:
        raise AscError(f"No upload operations returned for {path.name}")
    for operation in operations:
        client.upload_bytes(operation, blob)
    client.request(
        "PATCH",
        f"/v1/appAssetLibraryImages/{reserved['id']}",
        body={
            "data": {
                "type": "appAssetLibraryImages",
                "id": reserved["id"],
                "attributes": {"uploaded": True},
            }
        },
    )
    return wait_for_library_image(client, reserved["id"])


def ensure_library_image(
    client: Any,
    library_id: str,
    folder: str,
    path: Path,
) -> dict[str, Any]:
    hashed_name = screenshot_reference_name(folder, path)
    legacy_name = legacy_screenshot_reference_name(folder, path)
    existing = reusable_library_image(client, library_id, path, [hashed_name, legacy_name])
    if existing is not None:
        log(f"  Reusing library image {existing['id']} for {folder}/{path.name}")
        return existing
    log(f"  Uploading {folder}/{path.name}")
    try:
        return upload_library_image(client, library_id, path, hashed_name)
    except AscError as exc:
        if not is_duplicate_reference_error(exc):
            raise
        reused = reusable_library_image(client, library_id, path, [hashed_name, legacy_name])
        if reused is None:
            raise AscError(
                f"Reference name for {path.name} is already in use, "
                "but no matching library image with the same size was found"
            ) from exc
        log(f"  Reusing library image {reused['id']} after duplicate reference name for {path.name}")
        return reused


def placement_image_id(placement: dict[str, Any]) -> str | None:
    return (((placement.get("relationships") or {}).get("image") or {}).get("data") or {}).get("id")


def list_group_placements(client: Any, localization_id: str, group: str) -> dict[str, Any]:
    return client.get_all(
        f"/v1/appStoreVersionLocalizations/{localization_id}/placements",
        {
            "filter[placementType]": "APP_SCREENSHOT",
            "filter[placementGroup]": group,
            "sort": "placementGroupPosition",
            "include": "image",
            "limit": 200,
        },
    )


def placements_already_match(
    placements: list[dict[str, Any]],
    included: list[dict[str, Any]],
    files: list[Path],
    prepared_images: list[dict[str, Any]],
) -> bool:
    if len(placements) != len(files) or len(prepared_images) != len(files):
        return False
    images_by_id = {item.get("id"): item for item in included if item.get("type") == "appAssetLibraryImages"}
    for placement, path, prepared in zip(placements, files, prepared_images):
        image_id = placement_image_id(placement)
        if image_id == prepared.get("id"):
            continue
        image = images_by_id.get(image_id) or {}
        if not image_matches_file(image, path):
            return False
    return True


def create_screenshot_placement(
    client: Any,
    localization_id: str,
    group: str,
    image_id: str,
) -> dict[str, Any]:
    return client.request(
        "POST",
        "/v1/appAssetLibraryPlacements",
        body={
            "data": {
                "type": "appAssetLibraryPlacements",
                "attributes": {
                    "placementType": "APP_SCREENSHOT",
                    "placementGroup": group,
                },
                "relationships": {
                    "image": {"data": {"type": "appAssetLibraryImages", "id": image_id}},
                    "appStoreVersionLocalization": {
                        "data": {
                            "type": "appStoreVersionLocalizations",
                            "id": localization_id,
                        }
                    },
                },
            }
        },
        expected=(201,),
    )["data"]


def order_screenshot_placements(
    client: Any,
    localization_id: str,
    group: str,
    placement_ids: list[str],
) -> None:
    client.request(
        "POST",
        "/v1/appAssetLibraryPlacementOrderingRequests",
        body={
            "data": {
                "type": "appAssetLibraryPlacementOrderingRequests",
                "attributes": {"placementGroup": group},
                "relationships": {
                    "orderedPlacements": {
                        "data": [
                            {"type": "appAssetLibraryPlacements", "id": placement_id}
                            for placement_id in placement_ids
                        ]
                    },
                    "appStoreVersionLocalization": {
                        "data": {
                            "type": "appStoreVersionLocalizations",
                            "id": localization_id,
                        }
                    },
                },
            }
        },
        expected=(201,),
    )


def replace_screenshots_asset_library(
    client: AscClient,
    library_id: str,
    localization_id: str,
    listing: dict[str, Any],
) -> None:
    ref = load_ref_data(client)
    for spec in SCREENSHOT_SPECS:
        group = resolve_placement_group(ref, spec)
        files = listing["screenshots"][spec["folder"]]
        log(f"Preparing {len(files)} {group} screenshot image(s) before changing placements.")
        prepared = [ensure_library_image(client, library_id, spec["folder"], path) for path in files]

        payload = list_group_placements(client, localization_id, group)
        existing = payload["data"]
        if placements_already_match(existing, payload.get("included") or [], files, prepared):
            log(f"{group} already has the same {len(files)} screenshots in order. Skipping.")
            continue

        if len(existing) + 1 > MAX_SCREENSHOTS_PER_GROUP and existing:
            raise AscError(
                f"{group} already has {len(existing)} screenshots, so a safe swap cannot add another "
                "without exceeding Apple's limit of 10."
            )

        log(
            f"Swapping {len(existing)} existing {group} screenshot placement(s) on "
            f"{TARGET_VERSION} {LOCALE} after all new images finished processing."
        )
        new_placement_ids: list[str] = []
        for index, image in enumerate(prepared):
            created = create_screenshot_placement(client, localization_id, group, image["id"])
            new_placement_ids.append(created["id"])
            if index < len(existing):
                client.request(
                    "DELETE",
                    f"/v1/appAssetLibraryPlacements/{existing[index]['id']}",
                    expected=(204,),
                )
        for leftover in existing[len(prepared) :]:
            client.request("DELETE", f"/v1/appAssetLibraryPlacements/{leftover['id']}", expected=(204,))

        order_screenshot_placements(client, localization_id, group, new_placement_ids)
        log(f"  Ordered {len(new_placement_ids)} screenshots in {group}.")


def legacy_screenshots_already_match(screenshots: list[dict[str, Any]], files: list[Path]) -> bool:
    if len(screenshots) != len(files):
        return False
    for screenshot, path in zip(screenshots, files):
        attrs = screenshot.get("attributes") or {}
        if attrs.get("fileName") != path.name or attrs.get("fileSize") != path.stat().st_size:
            return False
    return True


def upload_legacy_screenshot(client: Any, set_id: str, display_type: str, path: Path) -> str:
    blob = path.read_bytes()
    log(f"  Uploading {display_type}/{path.name}")
    reserved = client.request(
        "POST",
        "/v1/appScreenshots",
        body={
            "data": {
                "type": "appScreenshots",
                "attributes": {"fileName": path.name, "fileSize": len(blob)},
                "relationships": {
                    "appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}
                },
            }
        },
        expected=(201,),
    )["data"]
    operations = (reserved.get("attributes") or {}).get("uploadOperations") or []
    for operation in operations:
        client.upload_bytes(operation, blob)
    checksum = hashlib.md5(blob).hexdigest()
    client.request(
        "PATCH",
        f"/v1/appScreenshots/{reserved['id']}",
        body={
            "data": {
                "type": "appScreenshots",
                "id": reserved["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": checksum},
            }
        },
    )
    wait_for_legacy_screenshot(client, reserved["id"])
    return reserved["id"]


def wait_for_legacy_screenshot(client: AscClient, screenshot_id: str, timeout: int = 180) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        screenshot = client.request("GET", f"/v1/appScreenshots/{screenshot_id}")["data"]
        state = ((screenshot.get("attributes") or {}).get("assetDeliveryState") or {}).get("state")
        if state == "COMPLETE":
            return
        if state == "FAILED":
            errors = ((screenshot.get("attributes") or {}).get("assetDeliveryState") or {}).get("errors")
            raise AscError(f"Screenshot {screenshot_id} failed processing: {errors}")
        time.sleep(2)
    raise AscError(f"Timed out waiting for screenshot {screenshot_id}")


def replace_screenshots_legacy(
    client: AscClient,
    localization_id: str,
    listing: dict[str, Any],
) -> None:
    sets_payload = client.get_all(
        f"/v1/appStoreVersionLocalizations/{localization_id}/appScreenshotSets",
        {"limit": 50},
    )
    sets_by_type = {
        (item.get("attributes") or {}).get("screenshotDisplayType"): item for item in sets_payload["data"]
    }
    for spec in SCREENSHOT_SPECS:
        display_type = spec["legacy_display_type"]
        screenshot_set = sets_by_type.get(display_type)
        if screenshot_set is None:
            log(f"Creating legacy screenshot set {display_type} on {TARGET_VERSION} {LOCALE}.")
            screenshot_set = client.request(
                "POST",
                "/v1/appScreenshotSets",
                body={
                    "data": {
                        "type": "appScreenshotSets",
                        "attributes": {"screenshotDisplayType": display_type},
                        "relationships": {
                            "appStoreVersionLocalization": {
                                "data": {
                                    "type": "appStoreVersionLocalizations",
                                    "id": localization_id,
                                }
                            }
                        },
                    }
                },
                expected=(201,),
            )["data"]
        else:
            existing = client.get_all(
                f"/v1/appScreenshotSets/{screenshot_set['id']}/appScreenshots",
                {"limit": 50},
            )["data"]
            files = listing["screenshots"][spec["folder"]]
            if legacy_screenshots_already_match(existing, files):
                log(f"{display_type} already has the same {len(files)} screenshots in order. Skipping.")
                continue
            if len(existing) + 1 > MAX_SCREENSHOTS_PER_GROUP and existing:
                raise AscError(
                    f"{display_type} already has {len(existing)} screenshots, so a safe swap cannot add another "
                    "without exceeding Apple's limit of 10."
                )
            log(
                f"Swapping {len(existing)} existing {display_type} screenshot(s) on {TARGET_VERSION} "
                "one at a time so the slot is never emptied first."
            )
            uploaded_ids = []
            for index, path in enumerate(files):
                uploaded_ids.append(upload_legacy_screenshot(client, screenshot_set["id"], display_type, path))
                if index < len(existing):
                    client.request("DELETE", f"/v1/appScreenshots/{existing[index]['id']}", expected=(204,))
            for leftover in existing[len(files) :]:
                client.request("DELETE", f"/v1/appScreenshots/{leftover['id']}", expected=(204,))
            client.request(
                "PATCH",
                f"/v1/appScreenshotSets/{screenshot_set['id']}/relationships/appScreenshots",
                body={"data": [{"type": "appScreenshots", "id": screenshot_id} for screenshot_id in uploaded_ids]},
                expected=(204,),
            )
            log(f"  Ordered {len(uploaded_ids)} screenshots in {display_type}.")
            continue

        uploaded_ids = []
        for path in listing["screenshots"][spec["folder"]]:
            uploaded_ids.append(upload_legacy_screenshot(client, screenshot_set["id"], display_type, path))

        client.request(
            "PATCH",
            f"/v1/appScreenshotSets/{screenshot_set['id']}/relationships/appScreenshots",
            body={"data": [{"type": "appScreenshots", "id": screenshot_id} for screenshot_id in uploaded_ids]},
            expected=(204,),
        )
        log(f"  Ordered {len(uploaded_ids)} screenshots in {display_type}.")


def attach_build_if_ready(client: AscClient, app_id: str, version_id: str) -> None:
    override = requested_build_number()
    if override:
        payload = client.get_all(
            "/v1/builds",
            {
                "filter[app]": app_id,
                "filter[version]": override,
                "filter[preReleaseVersion.version]": TARGET_VERSION,
                "filter[preReleaseVersion.platform]": PLATFORM,
                "include": "preReleaseVersion",
                "limit": 50,
            },
        )
        builds = payload["data"]
        if not builds:
            # Some accounts ignore the prerelease filters; fall back to build number only.
            payload = client.get_all(
                "/v1/builds",
                {
                    "filter[app]": app_id,
                    "filter[version]": override,
                    "include": "preReleaseVersion",
                    "limit": 50,
                },
            )
            builds = builds_for_version(payload, TARGET_VERSION)
        if not builds:
            log(f"Build {override} ({TARGET_VERSION}) was not found. Skipping attach.")
            return
        builds.sort(key=build_sort_key, reverse=True)
        build = builds[0]
    else:
        payload = client.get_all(
            "/v1/builds",
            {
                "filter[app]": app_id,
                "filter[preReleaseVersion.version]": TARGET_VERSION,
                "filter[preReleaseVersion.platform]": PLATFORM,
                "filter[processingState]": "VALID",
                "include": "preReleaseVersion",
                "sort": "-uploadedDate",
                "limit": 50,
            },
        )
        builds = builds_for_version(payload, TARGET_VERSION)
        if not builds:
            payload = client.get_all(
                "/v1/builds",
                {
                    "filter[app]": app_id,
                    "include": "preReleaseVersion",
                    "sort": "-uploadedDate",
                    "limit": 200,
                },
            )
            builds = builds_for_version(payload, TARGET_VERSION)
        build = newest_valid_build(builds)
        if build is None:
            log(f"No VALID {TARGET_VERSION} build was found. Skipping attach.")
            return

    attrs = build.get("attributes") or {}
    build_number = str(attrs.get("version") or override or "")
    state = attrs.get("processingState")
    log(
        f"Build {build_number}: id={build['id']} processingState={state} "
        f"uploadedDate={attrs.get('uploadedDate')} expired={attrs.get('expired')}"
    )
    if state != "VALID":
        log(
            f"Build {build_number} has not finished processing successfully "
            f"(processingState={state}). Skipping attach."
        )
        return
    if attrs.get("expired"):
        log(f"Build {build_number} is expired. Skipping attach.")
        return

    current = client.request("GET", f"/v1/appStoreVersions/{version_id}/relationships/build")
    current_id = ((current or {}).get("data") or {}).get("id") if current else None
    if current_id == build["id"]:
        log(f"Build {build_number} is already attached to {TARGET_VERSION}.")
        return

    client.request(
        "PATCH",
        f"/v1/appStoreVersions/{version_id}/relationships/build",
        body={"data": {"type": "builds", "id": build["id"]}},
        expected=(204,),
    )
    log(f"Attached build {build_number} to version {TARGET_VERSION}.")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--listing-dir",
        default=os.environ.get("ASC_LISTING_DIR", "appstore/1.0.2"),
        help="Folder with metadata/ and screenshots/",
    )
    parser.add_argument(
        "--validate-only",
        action="store_true",
        help="Validate local listing files and exit without calling Apple.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    listing_dir = Path(args.listing_dir)
    listing = validate_listing_dir(listing_dir)
    log(f"Validated listing files in {listing_dir}")
    log(f"What's New characters: {len(listing['notes'].rstrip())}")
    if args.validate_only:
        return 0

    key_id = os.environ.get("APP_STORE_CONNECT_KEY_IDENTIFIER", "").strip()
    issuer_id = os.environ.get("APP_STORE_CONNECT_ISSUER_ID", "").strip()
    app_id = os.environ.get("APP_STORE_APPLE_ID", "6814680880").strip()
    bundle_id = os.environ.get("BUNDLE_ID", "com.zalla.browser").strip()
    if not key_id or not issuer_id:
        raise AscError("APP_STORE_CONNECT_KEY_IDENTIFIER and APP_STORE_CONNECT_ISSUER_ID are required")

    client = AscClient(key_id, issuer_id, load_private_key())
    app = client.request("GET", f"/v1/apps/{app_id}")["data"]
    app_bundle = (app.get("attributes") or {}).get("bundleId")
    app_name = (app.get("attributes") or {}).get("name")
    log(f"App {app_id}: name={app_name} bundleId={app_bundle}")
    if app_bundle != bundle_id:
        raise AscError(f"Apple ID {app_id} belongs to {app_bundle}, expected {bundle_id}")

    log_age_rating(client, app_id)

    versions = find_versions(client, app_id)
    live_snapshot = snapshot_live_version(client, versions)
    target = ensure_target_version(client, app_id, versions)
    if (target.get("attributes") or {}).get("versionString") != TARGET_VERSION:
        raise AscError("Refusing to edit a version other than 1.0.2")
    if target["id"] == (live_snapshot or {}).get("id"):
        raise AscError("Target version resolved to the live 1.0.1 version. Aborting.")

    localization = ensure_en_us_localization(client, target["id"], listing["notes"])
    localization = client.request("GET", f"/v1/appStoreVersionLocalizations/{localization['id']}")["data"]
    log_localization_gaps(localization)

    library_id = resolve_asset_library(client, app_id)
    if library_id:
        try:
            replace_screenshots_asset_library(client, library_id, localization["id"], listing)
        except AscError as exc:
            if exc.status == 404:
                log(f"App Asset Library screenshot update returned 404 ({exc}); falling back to legacy screenshot sets.")
                replace_screenshots_legacy(client, localization["id"], listing)
            else:
                raise
    else:
        replace_screenshots_legacy(client, localization["id"], listing)

    attach_build_if_ready(client, app_id, target["id"])
    assert_live_unchanged(client, live_snapshot)

    refreshed = client.request("GET", f"/v1/appStoreVersions/{target['id']}")["data"]
    log(
        f"Done. Version {TARGET_VERSION} state={version_state(refreshed)}. "
        "Not submitted for review and not released."
    )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except AscError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
