#!/usr/bin/env python3
"""ScoutCapture Phase 1 remote report-input assembler.

This is a read-only validator. It proves whether the current ScoutProcess report
inputs can be reconstructed from Supabase session snapshots, rawSessionJSON, and
remote storage metadata. It does not generate PDFs.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from typing import Any


ORIGINALS_BUCKET = "scoutcapture-originals"
SNAPSHOT_BUCKET = "scoutcapture-session-snapshots"
REPORT_GENERATOR_SOURCE = "ScoutProcess/ScoutProcess/PDFSessionReportGenerator.swift"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--session-id", help="Completed ScoutCapture session UUID to validate.")
    parser.add_argument("--snapshot-id", help="Specific session_snapshots.id to validate.")
    parser.add_argument("--snapshot-row-fixture", help="Local JSON fixture for one session_snapshots row.")
    parser.add_argument("--snapshot-payload-fixture", help="Local JSON fixture for snapshot payload object.")
    parser.add_argument("--storage-fixture", help="Local JSON fixture describing existing storage objects.")
    parser.add_argument("--canonical-fixture", help="Local JSON fixture for remote historical sessions/shots.")
    parser.add_argument("--history-fixture", help="Local JSON fixture containing scoped completed snapshot rows and payloads.")
    parser.add_argument("--snapshot-history-only", action="store_true", help="Use sealed documentation without current portal workflow overlays.")
    parser.add_argument("--legacy-review-source", action="store_true", help="Validate pending captures in the exact legacy snapshot.")
    parser.add_argument("--verify-sealed-source", action="store_true", help="Verify the exact sealed source and metadata hash.")
    parser.add_argument("--current-property-review", action="store_true", help="Compose and verify sealed visit history for a current reviewed report.")
    parser.add_argument("--output", help="Write validation JSON to this path.")
    parser.add_argument("--pretty", action="store_true", help="Pretty-print deterministic JSON.")
    parser.add_argument(
        "--include-runtime",
        action="store_true",
        help="Include volatile runtime metadata under runtime.",
    )
    return parser.parse_args()


class Phase1Error(RuntimeError):
    pass


class SupabaseReadClient:
    def __init__(self, url: str, key: str) -> None:
        self.url = url.rstrip("/")
        self.key = key

    @classmethod
    def from_env(cls) -> "SupabaseReadClient":
        url = os.environ.get("SUPABASE_URL", "").strip()
        key = (
            os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()
            or os.environ.get("SUPABASE_ANON_KEY", "").strip()
            or os.environ.get("SUPABASE_ACCESS_TOKEN", "").strip()
        )
        if not url or not key:
            raise Phase1Error(
                "SUPABASE_URL and a read-capable key are required unless fixtures are supplied."
            )
        return cls(url, key)

    def _request(self, method: str, url: str, accept: str = "application/json") -> bytes:
        req = urllib.request.Request(url, method=method)
        req.add_header("apikey", self.key)
        req.add_header("Authorization", f"Bearer {self.key}")
        req.add_header("Accept", accept)
        try:
            with urllib.request.urlopen(req, timeout=30) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            raise Phase1Error(f"Supabase read failed {method} {url}: {error.code} {detail}") from error

    def select_rows(self, table: str, query: dict[str, str]) -> list[dict[str, Any]]:
        encoded = urllib.parse.urlencode(query, safe="(),.*")
        url = f"{self.url}/rest/v1/{table}?{encoded}"
        data = self._request("GET", url)
        value = json.loads(data.decode("utf-8"))
        if not isinstance(value, list):
            raise Phase1Error(f"Expected list response from {table}.")
        return value

    def download_storage_json(self, bucket: str, path: str) -> dict[str, Any]:
        encoded_path = "/".join(urllib.parse.quote(part) for part in path.split("/"))
        url = f"{self.url}/storage/v1/object/{urllib.parse.quote(bucket)}/{encoded_path}"
        data = self._request("GET", url)
        return json.loads(data.decode("utf-8"))

    def object_exists(self, bucket: str, path: str) -> bool:
        encoded_path = "/".join(urllib.parse.quote(part) for part in path.split("/"))
        url = f"{self.url}/storage/v1/object/{urllib.parse.quote(bucket)}/{encoded_path}"
        try:
            self._request("HEAD", url, accept="*/*")
            return True
        except Phase1Error:
            return False


class StorageProbe:
    def __init__(self, client: SupabaseReadClient | None, fixture: dict[str, Any] | None) -> None:
        self.client = client
        self.fixture_objects = normalize_storage_fixture(fixture)

    def exists(self, bucket: str | None, path: str | None) -> bool:
        if not bucket or not path:
            return False
        if self.fixture_objects is not None:
            return (bucket, path) in self.fixture_objects
        if self.client is None:
            return False
        return self.client.object_exists(bucket, path)


@dataclass(frozen=True)
class MaterialField:
    value: Any
    source: str


def read_json_file(path: str) -> Any:
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def normalize_storage_fixture(fixture: dict[str, Any] | None) -> set[tuple[str, str]] | None:
    if fixture is None:
        return None
    objects = fixture.get("objects", fixture if isinstance(fixture, list) else [])
    normalized: set[tuple[str, str]] = set()
    for item in objects:
        if isinstance(item, str):
            bucket, _, path = item.partition("/")
        else:
            bucket = item.get("bucket") or item.get("bucket_id")
            path = item.get("path") or item.get("name")
        if bucket and path:
            normalized.add((str(bucket), str(path)))
    return normalized


def stable_json(data: Any, pretty: bool) -> str:
    if pretty:
        return json.dumps(data, sort_keys=True, indent=2, separators=(",", ": ")) + "\n"
    return json.dumps(data, sort_keys=True, separators=(",", ":")) + "\n"


def trim(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def bool_value(value: Any) -> bool:
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value != 0
    if value is None:
        return False
    return str(value).strip().lower() in {"1", "true", "yes", "y"}


def parse_date(value: Any) -> dt.datetime | None:
    text = trim(value)
    if text is None:
        return None
    normalized = text.replace("Z", "+00:00")
    try:
        parsed = dt.datetime.fromisoformat(normalized)
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=dt.timezone.utc)
    return parsed.astimezone(dt.timezone.utc)


def iso(value: Any) -> str | None:
    parsed = parse_date(value)
    if parsed is None:
        return trim(value)
    return parsed.isoformat().replace("+00:00", "Z")


def sort_date_key(value: Any) -> str:
    return iso(value) or ""


def safe_int(value: Any, default: int = 0) -> int:
    if value is None:
        return default
    try:
        return int(value)
    except (TypeError, ValueError):
        return default


def case_key(value: Any) -> str:
    return trim(value).upper() if trim(value) is not None else ""


def filename_leaf(value: str | None) -> str:
    text = trim(value) or ""
    return text.replace("\\", "/").split("/")[-1]


def sanitized_storage_filename(original_filename: str | None, shot_id: str) -> str:
    candidate = filename_leaf(original_filename)
    fallback = f"{shot_id.lower()}.jpg"
    base = candidate if candidate.strip() else fallback
    sanitized = "".join(ch if re.match(r"[A-Za-z0-9._-]", ch) else "_" for ch in base)
    return sanitized or fallback


def operational_media_storage_path(session_id: str, shot_id: str, original_filename: str | None) -> str:
    return (
        f"sessions/{session_id.lower()}/shots/{shot_id.lower()}/"
        f"{sanitized_storage_filename(original_filename, shot_id)}"
    )


def exported_shots(metadata: dict[str, Any]) -> list[dict[str, Any]]:
    shots = metadata.get("shots") or []
    result = []
    for shot in shots:
        lifecycle = trim(shot.get("lifecycleState")) or "active"
        if lifecycle == "active":
            result.append(shot)
    return result


def report_guided_rows(metadata: dict[str, Any]) -> list[dict[str, Any]]:
    return list(metadata.get("guidedShots") or [])


def issue_by_id(metadata: dict[str, Any]) -> dict[str, dict[str, Any]]:
    issues = metadata.get("issues") or []
    return {str(item.get("issueID") or item.get("issueId") or item.get("id")): item for item in issues}


def shot_id(shot: dict[str, Any]) -> str:
    return str(shot.get("shotID") or shot.get("id") or "")


def issue_id(shot: dict[str, Any]) -> str | None:
    return trim(shot.get("issueID") or shot.get("issueId"))


def shot_key(shot: dict[str, Any]) -> str:
    return trim(shot.get("shotKey")) or make_shot_key(
        shot.get("building"),
        shot.get("elevation"),
        shot.get("detailType"),
        safe_int(shot.get("angleIndex"), 1),
    )


def make_shot_key(building: Any, elevation: Any, detail_type: Any, angle_index: int) -> str:
    return "|".join(
        [
            normalize_key_part(building),
            normalize_key_part(elevation),
            normalize_key_part(detail_type),
            str(max(1, angle_index)),
        ]
    )


def normalize_key_part(value: Any) -> str:
    text = trim(value) or ""
    text = re.sub(r"[^A-Za-z0-9]+", "_", text.lower()).strip("_")
    return text


def logical_shot_identity(metadata: dict[str, Any], shot: dict[str, Any]) -> str:
    explicit = trim(shot.get("logicalShotIdentity"))
    if explicit:
        return explicit
    normalized_key = shot_key(shot).strip().lower()
    flagged_lane = bool_value(shot.get("isFlagged")) or issue_id(shot) is not None or trim(
        shot.get("issueStatus") or shot.get("captureKind")
    ) is not None
    lane = f"flagged|{issue_id(shot).lower() if issue_id(shot) else 'no-issue'}" if flagged_lane else "normal"
    return f"{str(metadata.get('sessionID')).lower()}|{lane}|{normalized_key}"


def is_resolved_in_session(metadata: dict[str, Any], shot: dict[str, Any], issues: dict[str, dict[str, Any]]) -> bool:
    sid = str(metadata.get("sessionID") or "")
    iid = issue_id(shot)
    issue = issues.get(iid or "")
    if issue:
        status = (trim(issue.get("issueStatus") or issue.get("status")) or "").lower()
        resolved_at = trim(issue.get("resolvedAt") or issue.get("resolved_at"))
        last_capture = trim(issue.get("lastCaptureSessionId") or issue.get("last_capture_session_id")) or sid
        return (bool(resolved_at) or status in {"resolved", "pending_review"}) and last_capture.lower() == sid.lower()
    status = (trim(shot.get("issueStatus")) or "").lower()
    return status in {"resolved", "pending_review"}


def flagged_reason(shot: dict[str, Any], issues: dict[str, dict[str, Any]]) -> str | None:
    direct = trim(shot.get("flaggedReason") or shot.get("reason") or shot.get("noteText"))
    if direct:
        return direct
    iid = issue_id(shot)
    issue = issues.get(iid or "")
    if not issue:
        return None
    return trim(issue.get("currentReason") or issue.get("reason") or issue.get("detailNote"))


def previous_reason(previous: dict[str, Any]) -> str | None:
    return trim(
        previous.get("flaggedReason")
        or previous.get("reason")
        or previous.get("noteText")
        or previous.get("previousReason")
        or previous.get("currentReason")
    )


def report_shot(
    metadata: dict[str, Any],
    shot: dict[str, Any],
    issues: dict[str, dict[str, Any]],
    session_actor: dict[str, str | None],
) -> dict[str, Any]:
    sid = str(metadata.get("sessionID") or "")
    sid_shot = shot_id(shot)
    original = trim(shot.get("originalFilename")) or ""
    bucket = trim(shot.get("storageBucket")) or ORIGINALS_BUCKET
    path = trim(shot.get("storagePath")) or operational_media_storage_path(sid, sid_shot, original)
    captured = iso(shot.get("createdAt") or shot.get("capturedAt") or shot.get("captured_at"))
    captured_actor = merge_actor_identity(actor_identity(shot, "captured"), session_actor)
    uploaded_actor = merge_actor_identity(actor_identity(shot, "uploaded"), session_actor)
    shot_actor = merge_actor_identity(actor_identity(shot), captured_actor)
    raw_issue_status = trim(shot.get("issueStatus") or shot.get("issue_status"))
    raw_capture_kind = trim(shot.get("captureKind") or shot.get("capture_kind") or shot.get("kind"))
    raw_first_capture_kind = trim(shot.get("firstCaptureKind") or shot.get("first_capture_kind"))
    return {
        "shot_id": sid_shot,
        "session_id": sid,
        "source_shot_session_id": trim(shot.get("sessionID") or shot.get("sessionId")) or sid,
        "source_session_started_at_utc": iso(metadata.get("startedAt")),
        "source_session_completed_at_utc": iso(metadata.get("endedAt")),
        "issue_id": issue_id(shot),
        "guided_row_id": trim(shot.get("guidedRowID") or shot.get("guided_row_id")) or next(
            (str(row.get("id")) for row in report_guided_rows(metadata)
             if str((row.get("shot") or {}).get("id") or row.get("shotID") or "").lower() == sid_shot.lower()), None),
        "building": trim(shot.get("building")),
        "elevation": trim(shot.get("elevation")),
        "detail_type": trim(shot.get("detailType")),
        "angle_index": max(1, safe_int(shot.get("angleIndex"), 1)),
        "shot_key": shot_key(shot),
        "supersedes_shot_id": trim(shot.get("supersedesShotID") or shot.get("supersedes_shot_id")),
        "logical_shot_identity": logical_shot_identity(metadata, shot),
        "captured_at_utc": captured,
        "actor": shot_actor,
        "actor_user_id": shot_actor.get("user_id"),
        "actor_email": shot_actor.get("email"),
        "captured_by": captured_actor,
        "captured_by_user_id": captured_actor.get("user_id"),
        "captured_by_email": captured_actor.get("email"),
        "uploaded_by": uploaded_actor,
        "uploaded_by_user_id": uploaded_actor.get("user_id"),
        "uploaded_by_email": uploaded_actor.get("email"),
        "latitude": shot.get("latitude"),
        "longitude": shot.get("longitude"),
        "original_filename": original,
        "stamped_jpeg_filename": trim(shot.get("stampedFilename")),
        "is_flagged": bool_value(shot.get("isFlagged")),
        "is_guided": bool_value(shot.get("isGuided")),
        "is_resolved_in_session": is_resolved_in_session(metadata, shot, issues),
        "issue_status": raw_issue_status,
        "capture_kind": raw_capture_kind,
        "first_capture_kind": raw_first_capture_kind,
        "flagged_reason": flagged_reason(shot, issues),
        "priority": trim(shot.get("priority")),
        "normalized_priority": normalized_priority(trim(shot.get("priority"))),
        "media": {
            "bucket": bucket,
            "path": path,
            "path_source": "session_snapshots.rawSessionJSON" if trim(shot.get("storagePath")) else "derived_report_rule",
            "checksum_sha256": trim(shot.get("checksumSHA256") or shot.get("checksum_sha256")),
            "byte_size": shot.get("byteSize") or shot.get("byte_size") or shot.get("originalByteSize"),
            "upload_state": trim(shot.get("uploadState")) or ("uploaded" if trim(shot.get("storagePath")) else None),
        },
    }


def normalized_priority(value: str | None) -> str:
    lowered = (value or "").strip().lower()
    if lowered in {"critical", "high", "medium", "low"}:
        return lowered
    return "medium"


def section_grouping_key(building: Any, elevation: Any) -> str:
    building_label = friendly_building_label(display_text(building, "Building")).upper()
    elevation_label = display_text(elevation, "Unknown").upper()
    return f"{building_label}|{elevation_label}"


def slot_key(building: Any, elevation: Any, detail_type: Any, shot_key_value: Any, angle_index: Any) -> str:
    return "|".join(
        [
            display_text(building, "B1").upper(),
            display_text(elevation, "North").upper(),
            display_text(detail_type, "General Elevation").upper(),
            detail_identifier(shot_key_value, angle_index),
        ]
    )


def detail_identifier(shot_key_value: Any, angle_index: Any) -> str:
    key = trim(shot_key_value)
    if key and re.match(r"^A\d+$", key.upper()):
        return key.upper()
    return f"A{safe_int(angle_index, 0)}"


def display_text(value: Any, fallback: str) -> str:
    return trim(value) or fallback


def actor_value(source: dict[str, Any] | None, keys: list[str]) -> str | None:
    if not isinstance(source, dict):
        return None
    for key in keys:
        value = trim(source.get(key))
        if value:
            return value
    return None


def actor_identity(source: dict[str, Any] | None, prefix: str | None = None) -> dict[str, str | None]:
    if not isinstance(source, dict):
        return {"user_id": None, "email": None}
    nested_keys = []
    direct_user_keys = []
    direct_email_keys = []
    if prefix == "captured":
        nested_keys = ["capturedBy", "captured_by", "actor"]
        direct_user_keys = ["capturedByUserID", "capturedByUserId", "captured_by_user_id", "actorUserID", "actorUserId", "actor_user_id"]
        direct_email_keys = ["capturedByEmail", "captured_by_email", "actorEmail", "actor_email"]
    elif prefix == "uploaded":
        nested_keys = ["uploadedBy", "uploaded_by", "actor"]
        direct_user_keys = ["uploadedByUserID", "uploadedByUserId", "uploaded_by_user_id", "actorUserID", "actorUserId", "actor_user_id"]
        direct_email_keys = ["uploadedByEmail", "uploaded_by_email", "actorEmail", "actor_email"]
    else:
        nested_keys = ["actor", "capturedBy", "uploadedBy", "captured_by", "uploaded_by"]
        direct_user_keys = [
            "actorUserID",
            "actorUserId",
            "actor_user_id",
            "capturedByUserID",
            "capturedByUserId",
            "captured_by_user_id",
            "uploadedByUserID",
            "uploadedByUserId",
            "uploaded_by_user_id",
            "created_by",
            "updated_by",
        ]
        direct_email_keys = ["actorEmail", "actor_email", "capturedByEmail", "captured_by_email", "uploadedByEmail", "uploaded_by_email"]

    user_id = actor_value(source, direct_user_keys)
    email = actor_value(source, direct_email_keys)
    manifest = source.get("manifest")
    if isinstance(manifest, dict):
        user_id = user_id or actor_value(manifest, direct_user_keys)
        email = email or actor_value(manifest, direct_email_keys)
        for key in nested_keys:
            nested = manifest.get(key)
            if not isinstance(nested, dict):
                continue
            user_id = user_id or actor_value(nested, ["user_id", "userId", "userID", "id"])
            email = email or actor_value(nested, ["email"])
    for key in nested_keys:
        nested = source.get(key)
        if not isinstance(nested, dict):
            continue
        user_id = user_id or actor_value(nested, ["user_id", "userId", "userID", "id"])
        email = email or actor_value(nested, ["email"])
    return {"user_id": user_id, "email": email}


def merge_actor_identity(
    preferred: dict[str, str | None],
    fallback: dict[str, str | None],
) -> dict[str, str | None]:
    return {
        "user_id": preferred.get("user_id") or fallback.get("user_id"),
        "email": preferred.get("email") or fallback.get("email"),
    }


def numeric_suffix(prefix: str, value: Any) -> str | None:
    text = trim(value) or ""
    match = re.match(rf"^{re.escape(prefix)}\s*(\d+)$", text, flags=re.IGNORECASE)
    return match.group(1) if match else None


def friendly_building_label(value: str) -> str:
    suffix = numeric_suffix("B", value)
    if suffix is not None:
        return f"Building {suffix}"
    return value


def detail_sort_priority(detail_type: Any) -> int:
    detail = display_text(detail_type, "General Elevation").upper()
    if detail == "OVERVIEW":
        return 0
    if detail == "ELEVATION":
        return 1
    return 2


def ordered_section_keys(metadata: dict[str, Any], report_shots: list[dict[str, Any]]) -> list[str]:
    ordered: list[str] = []
    seen: set[str] = set()
    for shot in report_shots:
        key = section_grouping_key(shot.get("building"), shot.get("elevation"))
        if key not in seen:
            seen.add(key)
            ordered.append(key)
    for row in report_guided_rows(metadata):
        key = section_grouping_key(row.get("building"), row.get("targetElevation") or row.get("elevation"))
        if key not in seen:
            seen.add(key)
            ordered.append(key)
    return ordered


def section_order_index(entry: dict[str, Any], ordered_sections: list[str]) -> int:
    key = section_grouping_key(entry.get("building"), entry.get("elevation"))
    try:
        return ordered_sections.index(key)
    except ValueError:
        return sys.maxsize


def was_retired_during_session(row: dict[str, Any], started: Any, ended: Any) -> bool:
    if not bool_value(row.get("isRetired")) and (trim(row.get("status")) or "").lower() != "retired":
        return False
    retired = parse_date(row.get("retiredAt") or row.get("retired_at"))
    start = parse_date(started)
    if retired is None or start is None:
        return False
    end = parse_date(ended) or (start + dt.timedelta(days=1))
    return start <= retired <= end


def guided_placeholders(metadata: dict[str, Any], report_shots: list[dict[str, Any]]) -> dict[str, Any]:
    rows = report_guided_rows(metadata)
    started = metadata.get("startedAt")
    ended = metadata.get("endedAt")
    session_id = str(metadata.get("sessionID") or "")
    retired_slot_keys: set[str] = set()
    skipped_by_slot: dict[str, dict[str, Any]] = {}
    retired_notes: list[dict[str, Any]] = []

    for row in rows:
        key = slot_key(row.get("building"), row.get("targetElevation"), row.get("detailType"), None, row.get("angleIndex"))
        if was_retired_during_session(row, started, ended):
            retired_slot_keys.add(key)
            retired_notes.append(
                {
                    "guided_row_id": str(row.get("id") or ""),
                    "slot_key": key,
                    "section_key": section_grouping_key(row.get("building"), row.get("targetElevation")),
                    "source": "session_snapshots.rawSessionJSON",
                }
            )
            continue
        skip_reason = trim(row.get("skipReason") or row.get("skipReasonNote"))
        skip_session = trim(row.get("skipSessionID")) or session_id
        if skip_reason and skip_session.lower() == session_id.lower():
            skipped_by_slot[key] = row

    slots_with_shots = {
        slot_key(shot.get("building"), shot.get("elevation"), shot.get("detail_type"), shot.get("shot_key"), shot.get("angle_index"))
        for shot in report_shots
    }
    placeholders = []
    for row in rows:
        key = slot_key(row.get("building"), row.get("targetElevation"), row.get("detailType"), None, row.get("angleIndex"))
        if key in retired_slot_keys or key in slots_with_shots:
            continue
        skipped = skipped_by_slot.get(key)
        if skipped:
            placeholders.append(
                {
                    "guided_row_id": str(skipped.get("id") or ""),
                    "slot_key": key,
                    "building": trim(skipped.get("building")),
                    "elevation": trim(skipped.get("targetElevation")),
                    "detail_type": trim(skipped.get("detailType")),
                    "angle_index": safe_int(skipped.get("angleIndex"), 0),
                    "skip_reason": trim(skipped.get("skipReason") or skipped.get("skipReasonNote")),
                    "source": "session_snapshots.rawSessionJSON",
                }
            )
    return {
        "source": "session_snapshots.rawSessionJSON",
        "guided_rows_considered": len(rows),
        "skipped_placeholders": placeholders,
        "skipped_placeholder_count": len(placeholders),
        "retired_notes": retired_notes,
        "retired_note_count": len(retired_notes),
    }


def property_report_entries(metadata: dict[str, Any], report_shots: list[dict[str, Any]]) -> list[dict[str, Any]]:
    placeholders = guided_placeholders(metadata, report_shots)
    entries = []
    for shot in report_shots:
        entries.append(
            {
                "kind": "photo",
                "shot_id": shot["shot_id"],
                "building": shot.get("building"),
                "elevation": shot.get("elevation"),
                "detail_type": shot.get("detail_type"),
                "angle_index": shot.get("angle_index"),
                "is_skipped": False,
                "slot_key": slot_key(
                    shot.get("building"),
                    shot.get("elevation"),
                    shot.get("detail_type"),
                    shot.get("shot_key"),
                    shot.get("angle_index"),
                ),
                "captured_at_utc": shot.get("captured_at_utc"),
                "original_filename": shot.get("original_filename"),
            }
        )
    for placeholder in placeholders["skipped_placeholders"]:
        entries.append(
            {
                "kind": "skipped_guided_row",
                "guided_row_id": placeholder["guided_row_id"],
                "building": placeholder.get("building"),
                "elevation": placeholder.get("elevation"),
                "detail_type": placeholder.get("detail_type"),
                "angle_index": placeholder.get("angle_index"),
                "is_skipped": True,
                "slot_key": placeholder["slot_key"],
                "captured_at_utc": None,
                "original_filename": "",
            }
        )
    ordered_sections = ordered_section_keys(metadata, report_shots)
    entries.sort(
        key=lambda item: (
            section_order_index(item, ordered_sections),
            detail_sort_priority(item.get("detail_type")),
            display_text(item.get("detail_type"), "General Elevation").upper(),
            safe_int(item.get("angle_index"), 0),
            item.get("is_skipped") is True,
            sort_date_key(item.get("captured_at_utc")),
            (item.get("original_filename") or "").lower(),
        )
    )
    for item in entries:
        item.pop("is_skipped", None)
    return entries


def load_snapshot_row(args: argparse.Namespace, client: SupabaseReadClient | None) -> dict[str, Any]:
    if args.snapshot_row_fixture:
        row = read_json_file(args.snapshot_row_fixture)
        if isinstance(row, list):
            if not row:
                raise Phase1Error("Snapshot row fixture list is empty.")
            return row[0]
        return row
    if client is None:
        raise Phase1Error("A snapshot row fixture or Supabase credentials are required.")
    query = {
        "select": "*",
        "order": "created_at.desc",
        "limit": "1",
    }
    if args.snapshot_id:
        query["id"] = f"eq.{args.snapshot_id}"
    elif args.session_id:
        query["session_id"] = f"eq.{args.session_id}"
        query["snapshot_kind"] = "eq.completed"
        query["is_sealed"] = "eq.true"
        query["deleted_at"] = "is.null"
    else:
        raise Phase1Error("--session-id or --snapshot-id is required without fixtures.")
    rows = client.select_rows("session_snapshots", query)
    if not rows:
        raise Phase1Error("No matching completed/sealed session_snapshots row found.")
    return rows[0]


def load_snapshot_payload(args: argparse.Namespace, client: SupabaseReadClient | None, row: dict[str, Any]) -> dict[str, Any]:
    if args.snapshot_payload_fixture:
        return read_json_file(args.snapshot_payload_fixture)
    if client is None:
        raise Phase1Error("A snapshot payload fixture or Supabase credentials are required.")
    bucket = row.get("payload_storage_bucket")
    path = row.get("payload_storage_path")
    if not bucket or not path:
        raise Phase1Error("Snapshot row is missing payload_storage_bucket/path.")
    return client.download_storage_json(str(bucket), str(path))


def payload_raw_metadata(payload: dict[str, Any]) -> dict[str, Any]:
    raw = payload.get("rawSessionJSON")
    if not isinstance(raw, str):
        raise Phase1Error("Snapshot payload is missing rawSessionJSON.")
    try:
        metadata = json.loads(raw)
    except json.JSONDecodeError as error:
        raise Phase1Error("rawSessionJSON is not valid JSON.") from error
    if not isinstance(metadata, dict):
        raise Phase1Error("rawSessionJSON did not decode to an object.")
    return metadata


def media_validations(report_shots: list[dict[str, Any]], storage: StorageProbe) -> list[dict[str, Any]]:
    result = []
    for shot in report_shots:
        media = shot["media"]
        bucket = media.get("bucket")
        path = media.get("path")
        expected_path = operational_media_storage_path(shot["session_id"], shot["shot_id"], shot["original_filename"])
        exists = storage.exists(bucket, path)
        result.append(
            {
                "shot_id": shot["shot_id"],
                "actor": shot.get("actor"),
                "actor_user_id": shot.get("actor_user_id"),
                "actor_email": shot.get("actor_email"),
                "captured_by": shot.get("captured_by"),
                "captured_by_user_id": shot.get("captured_by_user_id"),
                "captured_by_email": shot.get("captured_by_email"),
                "uploaded_by": shot.get("uploaded_by"),
                "uploaded_by_user_id": shot.get("uploaded_by_user_id"),
                "uploaded_by_email": shot.get("uploaded_by_email"),
                "bucket": bucket,
                "path": path,
                "expected_convention_path": expected_path,
                "matches_upload_convention": path == expected_path,
                "exists": exists,
                "upload_state": media.get("upload_state"),
                "source": media.get("path_source"),
            }
        )
    return sorted(result, key=lambda item: item["shot_id"])


def load_canonical_history(args: argparse.Namespace, client: SupabaseReadClient | None, metadata: dict[str, Any]) -> dict[str, Any]:
    if args.canonical_fixture:
        return read_json_file(args.canonical_fixture)
    if client is None:
        return {"sessions": [], "shots": [], "source": "unavailable"}
    property_id = str(metadata.get("propertyID") or "")
    started = iso(metadata.get("startedAt")) or ""
    if not property_id or not started:
        return {"sessions": [], "shots": [], "source": "unavailable"}
    sessions = client.select_rows(
        "sessions",
        {
            "select": "id,property_id,started_at,completed_at,status,deleted_at",
            "property_id": f"eq.{property_id}",
            "started_at": f"lt.{started}",
            "deleted_at": "is.null",
            "order": "started_at.desc",
            "limit": "100",
        },
    )
    session_ids = [item["id"] for item in sessions if item.get("id")]
    if not session_ids:
        return {"sessions": sessions, "shots": [], "source": "supabase_canonical"}
    in_list = ",".join(session_ids)
    shots = client.select_rows(
        "shots",
        {
            "select": "id,session_id,building,elevation,detail_type,angle_index,shot_key,captured_at,storage_bucket,storage_path,is_flagged,issue_id,issue_status,reason,priority,checksum_sha256,byte_size,upload_state,deleted_at",
            "session_id": f"in.({in_list})",
            "deleted_at": "is.null",
            "order": "captured_at.desc",
            "limit": "1000",
        },
    )
    return {"sessions": sessions, "shots": shots, "source": "supabase_canonical"}


def comparable_previous_shot(
    current_session_started: Any,
    current: dict[str, Any],
    history: dict[str, Any],
) -> tuple[dict[str, Any] | None, int]:
    sessions_by_id = {str(item.get("id")): item for item in history.get("sessions", [])}
    candidates = []
    for shot in history.get("shots", []):
        session = sessions_by_id.get(str(shot.get("session_id")))
        if not session:
            continue
        if parse_date(session.get("started_at")) is None or parse_date(current_session_started) is None:
            continue
        if parse_date(session.get("started_at")) >= parse_date(current_session_started):
            continue
        if case_key(shot.get("building")) != case_key(current.get("building")):
            continue
        if case_key(shot.get("elevation")) != case_key(current.get("elevation")):
            continue
        if case_key(shot.get("detail_type")) != case_key(current.get("detail_type")):
            continue
        if safe_int(shot.get("angle_index"), -1) != safe_int(current.get("angle_index"), -1):
            continue
        candidates.append((session, shot))
    candidates.sort(key=lambda pair: (sort_date_key(pair[0].get("started_at")), sort_date_key(pair[1].get("captured_at"))), reverse=True)
    if not candidates:
        return None, 0
    session, shot = candidates[0]
    bucket = trim(shot.get("storage_bucket"))
    path = trim(shot.get("storage_path"))
    return {
        "shot_id": str(shot.get("id") or ""),
        "session_id": str(shot.get("session_id") or ""),
        "session_started_at": iso(session.get("started_at")),
        "session_completed_at": iso(session.get("completed_at") or session.get("session_completed_at")),
        "session_exported_at": iso(session.get("exported_at") or session.get("exportedAt")),
        "session_ended_at": iso(session.get("ended_at") or session.get("endedAt")),
        "captured_at_utc": iso(shot.get("captured_at")),
        "building": trim(shot.get("building")),
        "elevation": trim(shot.get("elevation")),
        "detail_type": trim(shot.get("detail_type")),
        "angle_index": safe_int(shot.get("angle_index"), 0),
        "shot_key": trim(shot.get("shot_key")),
        "is_flagged": bool_value(shot.get("is_flagged")),
        "is_resolved_in_session": (trim(shot.get("issue_status")) or "").lower() == "resolved",
        "flagged_reason": previous_reason(shot),
        "media": {
            "bucket": bucket,
            "path": path,
            "source": "normalized_canonical_supabase_row",
        },
    }, len(candidates)


def comparison_sort_key(shot: dict[str, Any]) -> tuple[str, str, str, str, str, str]:
    return (
        friendly_building_label(display_text(shot.get("building"), "B1")).upper(),
        display_text(shot.get("elevation"), "Unknown").upper(),
        display_text(shot.get("detail_type"), "General Elevation").upper(),
        f"{safe_int(shot.get('angle_index'), 0):05d}",
        shot.get("captured_at_utc") or "",
        shot.get("original_filename") or "",
    )


def comparison_validations(
    metadata: dict[str, Any],
    comparison_shots: list[dict[str, Any]],
    history: dict[str, Any],
    storage: StorageProbe,
) -> list[dict[str, Any]]:
    results = []
    for current in comparison_shots:
        previous, candidate_count = comparable_previous_shot(metadata.get("startedAt"), current, history)
        previous_media_exists = False
        if previous:
            previous_media_exists = storage.exists(previous["media"].get("bucket"), previous["media"].get("path"))
        results.append(
            {
                "current_shot_id": current["shot_id"],
                "identity_fields": {
                    "property_id": str(metadata.get("propertyID") or ""),
                    "building": current.get("building"),
                    "elevation": current.get("elevation"),
                    "detail_type": current.get("detail_type"),
                    "angle_index": current.get("angle_index"),
                },
                "previous_shot_id": previous.get("shot_id") if previous else None,
                "previous_shot": previous,
                "previous_session_id": previous.get("session_id") if previous else None,
                "previous_session_started_at_utc": previous.get("session_started_at") if previous else None,
                "previous_session_completed_at_utc": previous.get("session_completed_at") if previous else None,
                "previous_session_exported_at_utc": previous.get("session_exported_at") if previous else None,
                "previous_session_ended_at_utc": previous.get("session_ended_at") if previous else None,
                "previous_captured_at_utc": previous.get("captured_at_utc") if previous else None,
                "candidate_count": candidate_count,
                "selected_match": previous is not None,
                "previous_media_exists": previous_media_exists,
                "source": history.get("source", "unavailable"),
                "gap": None if previous or history.get("source") != "unavailable" else "remote_historical_data_unavailable",
            }
        )
    return results


def session_input(metadata: dict[str, Any], payload: dict[str, Any], row: dict[str, Any]) -> dict[str, Any]:
    snapshot_actor = merge_actor_identity(actor_identity(payload), actor_identity(row))
    session_actor = merge_actor_identity(actor_identity(metadata), snapshot_actor)
    captured_actor = merge_actor_identity(actor_identity(metadata, "captured"), session_actor)
    uploaded_actor = merge_actor_identity(actor_identity(metadata, "uploaded"), session_actor)
    session_type = normalized_session_type(metadata, payload)
    return {
        "session_id": str(metadata.get("sessionID") or ""),
        "session_type": session_type,
        "sessionType": session_type,
        "full_documentation_mode": full_documentation_mode(metadata),
        "property_id": str(metadata.get("propertyID") or ""),
        "org_id": str(metadata.get("orgID") or payload.get("orgID") or row.get("org_id") or ""),
        "org_name": trim(metadata.get("orgNameAtCapture")),
        "folder_id": trim(metadata.get("folderIDAtCapture")),
        "property_name": trim(metadata.get("propertyNameAtExport") or metadata.get("propertyNameAtCapture")),
        "property_address": trim(metadata.get("propertyAddressAtCapture")),
        "property_street": trim(metadata.get("propertyStreetAtCapture")),
        "property_city": trim(metadata.get("propertyCityAtCapture")),
        "property_state": trim(metadata.get("propertyStateAtCapture")),
        "property_zip": trim(metadata.get("propertyZipAtCapture")),
        "started_at_utc": iso(metadata.get("startedAt")),
        "ended_at_utc": iso(metadata.get("endedAt")),
        "status": trim(metadata.get("status") or payload.get("status") or row.get("session_status")),
        "is_sealed": bool_value(metadata.get("isSealed") if "isSealed" in metadata else payload.get("isSealed")),
        "actor": session_actor,
        "actor_user_id": session_actor.get("user_id"),
        "actor_email": session_actor.get("email"),
        "captured_by": captured_actor,
        "captured_by_user_id": captured_actor.get("user_id"),
        "captured_by_email": captured_actor.get("email"),
        "uploaded_by": uploaded_actor,
        "uploaded_by_user_id": uploaded_actor.get("user_id"),
        "uploaded_by_email": uploaded_actor.get("email"),
        "provenance": {
            "identity": ["session_snapshots.rawSessionJSON", "session_snapshot_metadata"],
            "actor": ["session_snapshots.rawSessionJSON", "session_snapshots.payload.actor", "session_snapshots.created_by/updated_by"],
            "property_display_fields": ["session_snapshots.rawSessionJSON"],
            "timestamps": ["session_snapshots.rawSessionJSON"],
        },
    }


def normalized_session_type(metadata: dict[str, Any], payload: dict[str, Any] | None = None) -> str:
    raw = (metadata.get("sessionType") or metadata.get("session_type") or
           (payload or {}).get("sessionType") or (payload or {}).get("session_type"))
    if raw:
        return "punchlist_visit" if trim(raw).lower() == "punchlist_visit" else "full_documentation"
    shots = exported_shots(metadata)
    if (not report_guided_rows(metadata) and shots and
            all(issue_id(shot) and (trim(shot.get("captureKind")) or "").lower() in
                {"follow_up_capture", "punchlist_capture", "resolved_capture"} for shot in shots)):
        return "punchlist_visit"
    return "full_documentation"


def scoped_snapshot_history(
    args: argparse.Namespace,
    client: SupabaseReadClient | None,
    current_row: dict[str, Any],
    current_payload: dict[str, Any],
    current_metadata: dict[str, Any],
) -> list[dict[str, Any]]:
    """Read immutable, completed snapshots for this organization and property only."""
    org_id = str(current_row.get("org_id") or current_metadata.get("orgID") or "").lower()
    property_id = str(current_row.get("property_id") or current_metadata.get("propertyID") or "").lower()
    if not org_id or not property_id:
        raise Phase1Error("Snapshot history requires organization and property IDs.")
    if args.history_fixture:
        sources = read_json_file(args.history_fixture)
    elif client:
        sources = []
        offset = 0
        while True:
            page = client.select_rows("session_snapshots", {
                "select": "id,org_id,property_id,session_id,snapshot_kind,session_status,is_sealed,payload_storage_bucket,payload_storage_path,raw_session_json_sha256,created_at,deleted_at",
                "org_id": f"eq.{org_id}", "property_id": f"eq.{property_id}",
                "snapshot_kind": "eq.completed", "session_status": "eq.completed",
                "is_sealed": "eq.true", "deleted_at": "is.null",
                "order": "created_at.desc", "limit": "200", "offset": str(offset),
            })
            sources.extend({"row": row} for row in page)
            if len(page) < 200:
                break
            offset += len(page)
    else:
        sources = []
    sources.append({"row": current_row, "payload": current_payload})
    result = []
    seen_sessions = set()
    current_started = parse_date(current_metadata.get("startedAt"))
    for source in sorted(sources, key=lambda item: str(item["row"].get("created_at") or ""), reverse=True):
        row = source["row"]
        if str(row.get("org_id") or "").lower() != org_id or str(row.get("property_id") or "").lower() != property_id:
            raise Phase1Error("Cross-organization or cross-property snapshot in report history.")
        if row.get("snapshot_kind") not in (None, "completed") or row.get("session_status") not in (None, "completed") or not bool_value(row.get("is_sealed", True)) or row.get("deleted_at"):
            continue
        sid = str(row.get("session_id") or "").lower()
        if not sid or sid in seen_sessions:
            continue
        if sid == str(current_row.get("session_id") or "").lower() and str(row.get("id") or "").lower() != str(current_row.get("id") or "").lower():
            continue
        payload = source.get("payload") or (client.download_storage_json(str(row["payload_storage_bucket"]), str(row["payload_storage_path"])) if client else None)
        if not isinstance(payload, dict):
            raise Phase1Error("Snapshot history payload is unavailable.")
        metadata = payload_raw_metadata(payload)
        if str(metadata.get("sessionID") or "").lower() != sid or str(metadata.get("propertyID") or "").lower() != property_id:
            raise Phase1Error("Snapshot history payload identity mismatch.")
        metadata_org = trim(metadata.get("orgID") or payload.get("orgID"))
        if metadata_org and metadata_org.lower() != org_id:
            raise Phase1Error("Snapshot history organization identity mismatch.")
        started = parse_date(metadata.get("startedAt"))
        if current_started and started and started > current_started:
            continue
        if getattr(args, "current_property_review", False):
            if hashlib.sha256(payload["rawSessionJSON"].encode("utf-8")).hexdigest() != row.get("raw_session_json_sha256"):
                raise Phase1Error("Current reviewed report history does not match a sealed snapshot hash.")
        seen_sessions.add(sid)
        result.append({"row": row, "payload": payload, "metadata": metadata,
                       "session_type": normalized_session_type(metadata, payload),
                       "declared_type": trim(metadata.get("sessionType") or metadata.get("session_type") or payload.get("sessionType") or payload.get("session_type")),
                       "started": started or dt.datetime.min.replace(tzinfo=dt.timezone.utc)})
    return sorted(result, key=lambda item: (item["started"], str(item["row"].get("created_at") or "")))


def full_documentation_mode(metadata: dict[str, Any]) -> str:
    mode = (trim(metadata.get("fullDocumentationMode") or metadata.get("full_documentation_mode")) or "").lower()
    if mode in {"complete_capture", "follow_up"}:
        return mode
    # Older fast-lane snapshots did not serialize the mode. A guided retake is
    # unambiguous evidence of a Follow-Up in those snapshots.
    if trim(metadata.get("appVersion")) == "fast-lane-report-handoff-edge" and any(
        bool_value(shot.get("isGuided")) and (trim(shot.get("captureKind")) or "").lower() == "retake"
        for shot in exported_shots(metadata)
    ):
        return "follow_up"
    return "complete_capture"


def replace_promoted_guided_entries(
    entries: list[dict[str, Any]],
    shots: list[dict[str, Any]],
    issue_photos: dict[str, list[dict[str, Any]]],
    visits: dict[str, int],
) -> list[dict[str, Any]]:
    """Replace a Guided reference in the Property Report only, preserving issue history."""
    displayed = {e["shot_id"].lower() for e in entries if e.get("kind") == "photo"}
    guided = {s["shot_id"].lower(): s for s in shots if s["shot_id"].lower() in displayed
              and s.get("is_guided") and not s.get("is_flagged") and not s.get("issue_id")}
    if not guided:
        return entries

    def view_key(shot: dict[str, Any]) -> tuple[str, str, str, int] | None:
        building, elevation, detail = (case_key(shot.get(k)) for k in ("building", "elevation", "detail_type"))
        if building and elevation and detail:
            return building, elevation, detail, shot["angle_index"]
        return None

    moved = {}
    for history in issue_photos.values():
        latest = history[-1]["shot_id"]
        if latest.lower() not in displayed:
            continue
        # Follow the original promotion even if a subsequent Punch List shot
        # is flagged-only. A standalone issue never consumes a Guided view.
        promotion = next((s for s in history if s.get("is_guided") and s.get("is_flagged")
                          and s["source_shot_session_id"].lower() in visits), None)
        if not promotion:
            continue
        predecessor = (trim(promotion.get("supersedes_shot_id")) or "").lower()
        if predecessor:
            # An explicit link must win over a coincidentally identical label.
            if predecessor not in guided:
                continue
        else:
            # Some captures have no predecessor ID. Only accept a unique
            # earlier Guided row, never a newly documented view after the flag.
            visit = visits[promotion["source_shot_session_id"].lower()]
            prior = {sid: s for sid, s in guided.items()
                     if visits.get(s["source_shot_session_id"].lower(), visit) < visit}
            row = (trim(promotion.get("guided_row_id")) or "").lower()
            matches = [sid for sid, s in prior.items()
                       if row and row in (sid, (trim(s.get("guided_row_id")) or "").lower())]
            if not matches:
                key = view_key(promotion)
                matches = [sid for sid, s in prior.items() if key and view_key(s) == key]
            if len(matches) != 1:
                continue
            predecessor = matches[0]
        moved.setdefault(predecessor, latest)

    # Reuse the selected issue photo, including its stored angle and capture
    # date. Do not copy the old caption or append the same issue a second time.
    if not moved:
        return entries
    relocated = {sid.lower() for sid in moved.values()}
    placed = set()
    result = []
    for entry in entries:
        sid = (trim(entry.get("shot_id")) or "").lower()
        if entry.get("kind") != "photo" or (sid not in moved and sid not in relocated):
            result.append(entry)
        elif sid in moved and sid not in placed:
            result.append({"kind": "photo", "shot_id": moved[sid]})
            placed.add(sid)
    return result


def compose_punchlist_history(
    sources: list[dict[str, Any]], storage: StorageProbe, *, include_prior_issues: bool = False,
    guided_lineage: dict[str, dict[str, Any]] | None = None,
) -> dict[str, Any]:
    """Use the newest full visit's layout and the latest real photo per issue."""
    baseline = next((source for source in reversed(sources)
                     if source["session_type"] == "full_documentation" and
                     full_documentation_mode(source["metadata"]) != "follow_up" and
                     (source.get("declared_type") == "full_documentation" or
                      report_guided_rows(source["metadata"]) or
                      any(bool_value(shot.get("isGuided")) for shot in exported_shots(source["metadata"])))), None)
    issue_photos: dict[str, list[dict[str, Any]]] = {}
    latest_issue: dict[str, dict[str, Any]] = {}
    all_sources = []
    historical_cover_shots = []
    baseline_shots = []
    baseline_entries = []
    baseline_guided = {"skipped_placeholders": [], "retired_notes": [], "skipped_placeholder_count": 0, "retired_note_count": 0}
    guided_lifecycle_by_id: dict[str, bool] = {}
    later_retired_notes: dict[str, dict[str, Any]] = {}
    follow_up_property_shots: list[dict[str, Any]] = []
    current_source = sources[-1] if sources else None
    current_session_id = str((current_source or {}).get("row", {}).get("session_id") or "").lower()
    current_is_photo_update = bool(current_source and (
        current_source["session_type"] == "punchlist_visit" or
        full_documentation_mode(current_source["metadata"]) == "follow_up"
    ))
    baseline_seen = False
    for source in sources:
        row, payload, metadata = source["row"], source["payload"], source["metadata"]
        actor = merge_actor_identity(actor_identity(metadata), merge_actor_identity(actor_identity(payload), actor_identity(row)))
        issues = issue_by_id(metadata)
        shots = [report_shot(metadata, shot, issues, actor) for shot in exported_shots(metadata)]
        for shot in shots:
            if shot.get("is_guided") and not shot.get("supersedes_shot_id"):
                current = (guided_lineage or {}).get(shot["shot_id"].lower()) or {}
                shot["supersedes_shot_id"] = trim(current.get("supersedes_shot_id"))
        for shot in shots:
            shot["recent_update"] = current_is_photo_update and shot["source_shot_session_id"].lower() == current_session_id
        shots.sort(key=lambda shot: (shot.get("captured_at_utc") or "", shot["shot_id"]))
        if source["session_type"] == "full_documentation" and full_documentation_mode(metadata) != "follow_up":
            historical_cover_shots.extend(
                shot for shot in shots
                if (trim(shot.get("detail_type")) or "").lower() == "overview"
                and safe_int(shot.get("angle_index"), 0) == 1
                and (trim(shot.get("capture_kind")) or "captured").lower() == "captured"
            )
        all_sources.append({"snapshot_id": str(row.get("id") or ""), "session_id": str(row.get("session_id") or ""),
                            "session_type": source["session_type"]})
        if source is baseline:
            baseline_seen = True
            baseline_shots = shots
            baseline_entries = property_report_entries(metadata, shots)
            baseline_guided = guided_placeholders(metadata, shots)
        elif baseline_seen:
            later_guided = guided_placeholders(metadata, shots)
            for note in later_guided["retired_notes"]:
                later_retired_notes[note["guided_row_id"].lower()] = note
            for guided_row in report_guided_rows(metadata):
                if str(guided_row.get("lifecycleInSessionID") or "").lower() != str(row.get("session_id") or "").lower():
                    continue
                guided_id = str(guided_row.get("id") or "").lower()
                retired = bool_value(guided_row.get("isRetired")) or str(guided_row.get("status") or "").lower() == "retired"
                guided_lifecycle_by_id[guided_id] = retired
                if not retired:
                    later_retired_notes.pop(guided_id, None)
            if source["session_type"] == "full_documentation" and full_documentation_mode(metadata) == "follow_up":
                follow_up_property_shots.extend(shot for shot in shots if shot["source_shot_session_id"].lower() == str(row.get("session_id") or "").lower())
        for iid, issue in issues.items():
            latest_issue[iid.lower()] = issue
        for shot in shots:
            iid = trim(shot.get("issue_id"))
            if (not iid or shot["source_shot_session_id"].lower() != str(row.get("session_id") or "").lower()
                    or (trim(shot.get("capture_kind")) or "").lower() in {"reference", "carried_forward"}):
                continue
            issue_photos.setdefault(iid.lower(), []).append(shot)
    if baseline:
        # A Follow-Up retake belongs to this report only if it descends from
        # the selected Full Documentation baseline (or matches one of its
        # Guided slots). Older, unrelated Guided chains can still be active in
        # historical snapshots, but they are not checkpoints in this visit.
        eligible_ids = {shot["shot_id"].lower() for shot in baseline_shots
                        if shot.get("is_guided") and not shot.get("issue_id")}
        eligible_ids.update(str(shot["guided_row_id"]).lower()
                            for shot in baseline_shots if shot.get("is_guided")
                            and trim(shot.get("guided_row_id")))
        eligible_keys = {(trim(shot.get("shot_key")) or "").lower()
                         for shot in baseline_shots if shot.get("is_guided") and not shot.get("issue_id")}
        relevant_shots = []
        for shot in follow_up_property_shots:
            if not shot.get("is_guided") or shot.get("issue_id"):
                relevant_shots.append(shot)
                continue
            predecessor = (trim(shot.get("supersedes_shot_id")) or "").lower()
            row_id = (trim(shot.get("guided_row_id")) or "").lower()
            key = (trim(shot.get("shot_key")) or "").lower()
            new_capture = not predecessor and (trim(shot.get("capture_kind")) or "").lower() != "retake"
            if not (predecessor and predecessor in eligible_ids) and not (row_id and row_id in eligible_ids) and key not in eligible_keys and not new_capture:
                continue
            relevant_shots.append(shot)
            eligible_ids.add(shot["shot_id"].lower())
            if row_id:
                eligible_ids.add(row_id)
            if key:
                eligible_keys.add(key)
        follow_up_property_shots = relevant_shots
    latest_shots = []
    comparisons = []
    for iid, history in sorted(issue_photos.items()):
        current = dict(history[-1])
        current["original_flagged_reason"] = history[0].get("flagged_reason")
        current["is_flagged"] = True
        issue = latest_issue.get(iid) or {}
        status = (trim(issue.get("issueStatus") or issue.get("status")) or trim(current.get("issue_status")) or "").lower()
        if status:
            current["issue_status"] = status
            current["is_resolved_in_session"] = status in {"resolved", "pending_review"}
        current["flagged_reason"] = trim(issue.get("currentReason") or issue.get("detailNote")) or current.get("flagged_reason")
        current["priority"] = trim(issue.get("priority")) or current.get("priority")
        current["normalized_priority"] = normalized_priority(current.get("priority"))
        latest_shots.append(current)
        previous = next((shot for shot in reversed(history[:-1]) if shot["shot_id"] != current["shot_id"]), None)
        previous_media = previous.get("media") if previous else {}
        comparisons.append({"current_shot_id": current["shot_id"], "issue_id": iid,
                            "previous_shot_id": previous.get("shot_id") if previous else None,
                            "previous_session_id": previous.get("session_id") if previous else None,
                            "previous_captured_at_utc": previous.get("captured_at_utc") if previous else None,
                            "previous_session_completed_at_utc": previous.get("source_session_completed_at_utc") if previous else None,
                            "previous_media_exists": storage.exists(previous_media.get("bucket"), previous_media.get("path")) if previous else False,
                            "previous_media": previous_media if previous else None,
                            "previous_shot": previous if previous else None,
                            "matching_rule": "same_issue_id"})
    latest_shots.sort(key=lambda shot: (shot.get("captured_at_utc") or "", shot["shot_id"]))
    # Reuse the selected issue photo in the Property Report when the baseline
    # already contains it. Later status and priority overlays then reach every
    # report that displays the same photo.
    latest_by_id = {shot["shot_id"].lower(): shot for shot in latest_shots}
    original_reasons = {iid: history[0].get("flagged_reason") for iid, history in issue_photos.items()}
    all_shots = []
    for shot in baseline_shots:
        selected = latest_by_id.get(shot["shot_id"].lower())
        if selected is None:
            issue_id = (trim(shot.get("issue_id")) or "").lower()
            selected = {**shot, "original_flagged_reason": original_reasons.get(issue_id)}
        all_shots.append(selected)
    seen = {shot["shot_id"].lower() for shot in all_shots}
    for shot in follow_up_property_shots:
        shot_id = shot["shot_id"].lower()
        if shot_id not in seen:
            all_shots.append(shot)
            seen.add(shot_id)
    for shot in latest_shots:
        shot_id = shot["shot_id"].lower()
        if shot_id not in seen:
            all_shots.append(shot)
            seen.add(shot_id)
    baseline_ids = {shot["shot_id"].lower() for shot in baseline_shots}
    since_baseline = {str(source["row"].get("session_id") or "").lower(): index
                      for index, source in enumerate(sources[sources.index(baseline):])} if baseline else {}
    replacements = {shot["issue_id"].lower(): shot for shot in latest_shots
                    if (baseline and (include_prior_issues or shot["session_id"].lower() in since_baseline) and
                        shot["shot_id"].lower() not in baseline_ids)}
    baseline_by_id = {shot["shot_id"].lower(): shot for shot in baseline_shots}
    latest_guided_updates: dict[str, dict[str, Any]] = {}
    def guided_slot_key(value: str) -> str | None:
        parts = value.split("|")
        if len(parts) != 4 or not parts[3].isdigit():
            return None
        return make_shot_key(parts[0], parts[1], parts[2], int(parts[3]))

    def guided_identities(shot: dict[str, Any]) -> list[str]:
        values = [value.lower() for value in (
            trim(shot.get("shot_key")), trim(shot.get("guided_row_id")),
            trim(shot.get("supersedes_shot_id")), trim(shot.get("shot_id")),
        ) if value]
        # Android preserves the original Guided slot in logicalShotIdentity
        # when a photo is reclassified. Its new shot key can then differ from
        # the sealed baseline's key (Entry / Porch -> Overview, for example).
        logical = (trim(shot.get("logical_shot_identity")) or "").lower()
        for marker in ("|flagged|no-issue|", "|normal|"):
            if marker in logical:
                values.append(logical.split(marker, 1)[1])
                break
        return list(dict.fromkeys(
            key for value in values for key in (value, guided_slot_key(value)) if key
        ))
    for shot in follow_up_property_shots:
        if shot.get("is_guided") and not shot.get("issue_id"):
            superseded_id = (trim(shot.get("supersedes_shot_id")) or "").lower()
            if superseded_id:
                # Carry the original checkpoint identity through successive
                # retakes, even when each visit assigns a different label.
                for identity, current in list(latest_guided_updates.items()):
                    if current["shot_id"].lower() == superseded_id:
                        latest_guided_updates[identity] = shot
            for identity in guided_identities(shot):
                latest_guided_updates[identity] = shot
    latest_issue_shots = {
        (trim(shot.get("issue_id")) or "").lower(): shot for shot in latest_shots
        if trim(shot.get("issue_id"))
    }
    entries = []
    baseline_guided["retired_notes"] = [
        *(note for note in baseline_guided["retired_notes"]
          if guided_lifecycle_by_id.get(note["guided_row_id"].lower(), True)),
        *later_retired_notes.values(),
    ]
    baseline_guided["retired_note_count"] = len(baseline_guided["retired_notes"])
    placed_issues = set()
    # Replace an updated issue in its baseline position; history remains available
    # to the comparison report without adding old photos to the Property Report.
    for entry in baseline_entries:
        original = baseline_by_id.get((trim(entry.get("shot_id")) or "").lower())
        if guided_lifecycle_by_id.get((trim(entry.get("shot_id")) or "").lower(), False):
            continue
        issue_id = (trim((original or {}).get("issue_id")) or "").lower()
        replacement = replacements.get(issue_id) if entry.get("kind") == "photo" else None
        if replacement:
            if issue_id in placed_issues:
                continue
            entries.append({"kind": "photo", "shot_id": replacement["shot_id"]})
            placed_issues.add(issue_id)
        elif (original and original.get("is_guided") and not original.get("issue_id")) or entry.get("kind") == "skipped_guided_row":
            guided_replacement = next((latest_guided_updates[key] for key in guided_identities(original or entry)
                                       if key in latest_guided_updates), None)
            if guided_replacement:
                entries.append({"kind": "photo", "shot_id": guided_replacement["shot_id"]})
            else:
                entries.append(entry)
        else:
            entries.append(entry)
    for issue_id, shot in replacements.items():
        if issue_id not in placed_issues:
            entries.append({"kind": "photo", "shot_id": shot["shot_id"]})
    placed_shot_ids = {(trim(entry.get("shot_id")) or "").lower() for entry in entries}
    for shot in follow_up_property_shots:
        shot_id = shot["shot_id"].lower()
        issue_id = (trim(shot.get("issue_id")) or "").lower()
        if issue_id and latest_issue_shots.get(issue_id, {}).get("shot_id", "").lower() != shot_id:
            continue
        identities = guided_identities(shot)
        superseded_guided = shot.get("is_guided") and any(
            key in latest_guided_updates and latest_guided_updates[key]["shot_id"].lower() != shot_id
            for key in identities
        )
        if shot_id in placed_shot_ids or superseded_guided:
            continue
        entries.append({"kind": "photo", "shot_id": shot["shot_id"]})
        placed_shot_ids.add(shot_id)
    entries = replace_promoted_guided_entries(entries, all_shots, issue_photos, since_baseline)
    current_ids = {shot["shot_id"].lower() for shot in (all_shots if baseline else latest_shots)}
    original_cover = next((shot for shot in historical_cover_shots
                           if shot["shot_id"].lower() not in current_ids
                           and storage.exists(shot["media"].get("bucket"), shot["media"].get("path"))), None)
    return {"shots": all_shots if baseline else latest_shots, "punchlist_shots": latest_shots,
            "cover_shots": [original_cover] if original_cover else [],
            "entries": entries, "guided": baseline_guided, "comparisons": comparisons,
            "baseline": all_sources[sources.index(baseline)] if baseline else None,
            "sources": all_sources}


def operational_issue_overlays(
    client: SupabaseReadClient | None, row: dict[str, Any], issue_ids: list[str],
) -> dict[str, dict[str, Any]]:
    """Apply the same latest workflow status/priority precedence as the portal."""
    if not client or not issue_ids:
        return {}
    org_id = str(row["org_id"]).lower()
    property_id = str(row["property_id"]).lower()
    result: dict[str, dict[str, Any]] = {}
    for offset in range(0, len(issue_ids), 100):
        ids = issue_ids[offset:offset + 100]
        filter_ids = ",".join(ids)
        observations = client.select_rows("observations", {
            "select": "id,org_id,property_id,status,priority,deleted_at",
            "id": f"in.({filter_ids})", "org_id": f"eq.{org_id}",
            "property_id": f"eq.{property_id}", "deleted_at": "is.null",
        })
        for observation in observations:
            if str(observation.get("org_id") or "").lower() != org_id or str(observation.get("property_id") or "").lower() != property_id:
                raise Phase1Error("Cross-scope observation in report history.")
            result[str(observation["id"]).lower()] = {
                "observation_id": str(observation["id"]),
                "status": trim(observation.get("status")),
                "priority": trim(observation.get("priority")),
            }
        activity = []
        activity_offset = 0
        try:
            while True:
                page = client.select_rows("punchlist_activity", {
                    "select": "id,observation_id,org_id,property_id,activity_type,to_value,created_at,deleted_at",
                    "observation_id": f"in.({filter_ids})", "org_id": f"eq.{org_id}",
                    "property_id": f"eq.{property_id}", "deleted_at": "is.null",
                    "activity_type": "in.(status_changed,priority_changed,completion_submitted,completion_approved,completion_rejected)",
                    "order": "created_at.desc,id.desc", "limit": "200", "offset": str(activity_offset),
                })
                activity.extend(page)
                if len(page) < 200:
                    break
                activity_offset += len(page)
        except Phase1Error:
            activity = []
        for event in activity:
            if str(event.get("org_id") or "").lower() != org_id or str(event.get("property_id") or "").lower() != property_id:
                raise Phase1Error("Cross-scope punchlist activity in report history.")
            iid = str(event.get("observation_id") or "").lower()
            if iid not in result:
                continue
            overlay = result[iid]
            kind = event.get("activity_type")
            if kind == "priority_changed" and "activity_priority" not in overlay:
                overlay["activity_priority"] = trim(event.get("to_value"))
                overlay["activity_priority_id"] = str(event.get("id") or "")
            if kind in {"status_changed", "completion_submitted", "completion_approved", "completion_rejected"} and "activity_status" not in overlay:
                overlay["activity_status_id"] = str(event.get("id") or "")
                overlay["activity_status"] = ({"completion_submitted": "pending_review",
                                                "completion_approved": "resolved",
                                                "completion_rejected": "active"}.get(kind)
                                              or trim(event.get("to_value")))
    return result


def apply_operational_overlays(
    composition: dict[str, Any], overlays: dict[str, dict[str, Any]], finalized_shot_ids: set[str] | None = None,
) -> None:
    frozen_shot_ids = finalized_shot_ids or set()
    for shot in composition["punchlist_shots"]:
        overlay = overlays.get(str(shot.get("issue_id") or "").lower())
        if not overlay:
            continue
        status = (overlay.get("activity_status") or (overlay.get("status") if not shot.get("issue_status") else None) or "").lower()
        if status and str(shot.get("shot_id") or "").lower() not in frozen_shot_ids:
            shot["issue_status"] = status
            shot["is_resolved_in_session"] = status in {"resolved", "pending_review"}
        priority = overlay.get("activity_priority") or (overlay.get("priority") if not shot.get("priority") else None)
        if priority:
            shot["priority"] = priority
            shot["normalized_priority"] = normalized_priority(priority)


def pending_review_carry_forward_photos(
    current_shots: list[dict[str, Any]], issue_shots: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    """Keep unresolved review evidence in a new complete capture without reviving resolved issues."""
    current_ids = {str(shot.get("shot_id") or "").lower() for shot in current_shots}
    current_issues = {str(shot.get("issue_id") or "").lower() for shot in current_shots
                      if shot.get("issue_id")}
    return [shot for shot in issue_shots
            if str(shot.get("issue_id") or "").strip()
            and str(shot.get("issue_status") or "").strip().lower() == "pending_review"
            and str(shot.get("issue_id") or "").lower() not in current_issues
            and str(shot.get("shot_id") or "").lower() not in current_ids]


def operational_guided_shots(
    client: SupabaseReadClient | None, row: dict[str, Any],
) -> dict[str, dict[str, Any]]:
    """Read the current location and lifecycle of property Guided photos.

    Older sealed snapshots describe a photo at capture time. A later visit may
    reclassify that same photo without capturing it again, so the snapshot
    history alone cannot identify the obsolete report slot.
    """
    if client is None:
        return {}
    org_id = str(row["org_id"]).lower()
    property_id = str(row["property_id"]).lower()
    result: dict[str, dict[str, Any]] = {}
    offset = 0
    while True:
        page = client.select_rows("shots", {
            "select": "id,org_id,property_id,building,elevation,detail_type,angle_index,lifecycle_state,supersedes_shot_id",
            "org_id": f"eq.{org_id}", "property_id": f"eq.{property_id}",
            "is_guided": "eq.true", "deleted_at": "is.null",
            "order": "created_at.asc,id.asc", "limit": "200", "offset": str(offset),
        })
        for shot in page:
            if (str(shot.get("org_id") or "").lower() != org_id or
                    str(shot.get("property_id") or "").lower() != property_id):
                raise Phase1Error("Cross-scope Guided photo in report history.")
            result[str(shot["id"]).lower()] = shot
        if len(page) < 200:
            break
        offset += len(page)
    return result


def apply_operational_guided_shots(
    composition: dict[str, Any], current: dict[str, dict[str, Any]],
) -> None:
    if not current:
        return
    shots_by_id = {shot["shot_id"].lower(): shot for shot in composition["shots"]}
    for shot_id, shot in shots_by_id.items():
        updated = current.get(shot_id)
        if not updated or not shot.get("is_guided"):
            continue
        for source, target in (("building", "building"), ("elevation", "elevation"),
                               ("detail_type", "detail_type")):
            if trim(updated.get(source)):
                shot[target] = trim(updated[source])
        shot["angle_index"] = max(1, safe_int(updated.get("angle_index"), shot["angle_index"]))
        shot["shot_key"] = make_shot_key(
            shot["building"], shot["elevation"], shot["detail_type"], shot["angle_index"]
        )

    # The newest photo owns a Guided slot. This also covers a reclassified
    # historical photo whose original slot key differs from its current one.
    newest_by_slot: dict[str, str] = {}
    for shot in shots_by_id.values():
        shot_id = shot["shot_id"].lower()
        if not shot.get("is_guided") or shot.get("issue_id"):
            continue
        updated = current.get(shot_id)
        if updated and (updated.get("lifecycle_state") or "active").lower() != "active":
            continue
        slot = shot["shot_key"].lower()
        incumbent_id = newest_by_slot.get(slot)
        incumbent = shots_by_id.get(incumbent_id) if incumbent_id else None
        if incumbent is None or (shot.get("captured_at_utc") or "", shot_id) > (
                incumbent.get("captured_at_utc") or "", incumbent_id):
            newest_by_slot[slot] = shot_id

    selected_entries = []
    for entry in composition["entries"]:
        shot = shots_by_id.get(str(entry.get("shot_id") or "").lower())
        if entry.get("kind") != "photo" or shot is None or not shot.get("is_guided") or shot.get("issue_id"):
            selected_entries.append(entry)
            continue
        shot_id = shot["shot_id"].lower()
        lifecycle = ((current.get(shot_id) or {}).get("lifecycle_state") or "active").lower()
        if lifecycle == "active" and newest_by_slot.get(shot["shot_key"].lower()) == shot_id:
            selected_entries.append(entry)
    composition["entries"] = selected_entries


def build_validation(args: argparse.Namespace) -> dict[str, Any]:
    client = None if args.snapshot_row_fixture and args.snapshot_payload_fixture else SupabaseReadClient.from_env()
    row = load_snapshot_row(args, client)
    payload = load_snapshot_payload(args, client, row)
    metadata = payload_raw_metadata(payload)
    session_type = normalized_session_type(metadata, payload)
    storage_fixture = read_json_file(args.storage_fixture) if args.storage_fixture else None
    storage = StorageProbe(client, storage_fixture)
    issues = issue_by_id(metadata)
    session_actor = merge_actor_identity(actor_identity(metadata), merge_actor_identity(actor_identity(payload), actor_identity(row)))
    shots = [report_shot(metadata, shot, issues, session_actor) for shot in exported_shots(metadata)]
    shots.sort(key=lambda item: (item.get("captured_at_utc") or "", item.get("original_filename") or ""))
    legacy_pending_photos = None
    legacy_review = getattr(args, "legacy_review_source", False)
    current_review = getattr(args, "current_property_review", False)
    if legacy_review or current_review or getattr(args, "verify_sealed_source", False):
        if (
            str(row.get("id") or "").lower() != str(args.snapshot_id or "").lower()
            or not args.snapshot_id
            or row.get("snapshot_kind") != "completed"
            or row.get("session_status") != "completed"
            or row.get("is_sealed") is not True
            or row.get("deleted_at")
            or str(metadata.get("sessionID") or "").lower() != str(row.get("session_id") or "").lower()
        ):
            raise Phase1Error("Reviewed reports require the exact completed sealed snapshot.")
        raw_hash = hashlib.sha256(payload["rawSessionJSON"].encode("utf-8")).hexdigest()
        if raw_hash != row.get("raw_session_json_sha256"):
            raise Phase1Error("Reviewed report source metadata does not match the sealed snapshot hash.")
    if legacy_review:
        if "fieldResolutionSubmissions" in (row.get("manifest") or {}):
            raise Phase1Error("Legacy review requires the exact pre-submission snapshot.")
        session_id = str(row.get("session_id") or "").lower()
        legacy_pending_photos = [
            {"observation_id": shot.get("issue_id"), "shot_id": shot["shot_id"]}
            for shot in shots
            if shot["source_shot_session_id"].lower() == session_id
            and shot.get("capture_kind") == "resolved_capture"
            and shot.get("issue_status") == "pending_review"
        ]
    composition = None
    operational_overlays = {}
    is_full_documentation_follow_up = session_type == "full_documentation" and full_documentation_mode(metadata) == "follow_up"
    if session_type == "punchlist_visit" or current_review or is_full_documentation_follow_up:
        sources = scoped_snapshot_history(args, client, row, payload, metadata)
        current_guided = operational_guided_shots(client, row) if is_full_documentation_follow_up and not getattr(args, "snapshot_history_only", False) else {}
        composition = compose_punchlist_history(sources, storage, include_prior_issues=current_review,
                                               guided_lineage=current_guided)
        if is_full_documentation_follow_up and not composition["baseline"]:
            raise Phase1Error("Full Documentation Follow-Up requires a prior completed Full Documentation capture.")
        if is_full_documentation_follow_up and not getattr(args, "snapshot_history_only", False):
            apply_operational_guided_shots(composition, current_guided)
        operational_overlays = {} if current_review or getattr(args, "snapshot_history_only", False) else operational_issue_overlays(
            client, row, [shot["issue_id"] for shot in composition["punchlist_shots"]])
        finalized_shot_ids = {
            str(submission["shot_id"]).lower()
            for submission in (row.get("manifest") or {}).get("fieldResolutionSubmissions", [])
            if submission.get("shot_id")
        }
        apply_operational_overlays(composition, operational_overlays, finalized_shot_ids)
        shots = composition["shots"]
    elif session_type == "full_documentation" and full_documentation_mode(metadata) == "complete_capture":
        # A new complete capture may contain only its new shots and their issue
        # rows. An older Pending Review item is still property evidence even
        # when this session's metadata has no record for that issue.
        sources = scoped_snapshot_history(args, client, row, payload, metadata)
        prior_context = compose_punchlist_history(sources, storage)
        issue_shots = prior_context["punchlist_shots"]
        overlays = operational_issue_overlays(
            client, row, [shot["issue_id"] for shot in issue_shots if shot.get("issue_id")]
        ) if not getattr(args, "snapshot_history_only", False) else {}
        apply_operational_overlays(prior_context, overlays)
        shots.extend(pending_review_carry_forward_photos(shots, issue_shots))
    punchlist_shots = composition["punchlist_shots"] if composition else shots
    media = media_validations(shots, storage)
    missing_media = [item for item in media if not item["exists"]]
    current_comparison_shots = [
        shot for shot in punchlist_shots if shot["is_flagged"] or shot["is_resolved_in_session"]
    ]
    current_comparison_shots.sort(key=comparison_sort_key)
    priority_shots = list(current_comparison_shots)
    priority_counts: dict[str, int] = {"critical": 0, "high": 0, "medium": 0, "low": 0}
    for shot in priority_shots:
        priority_counts[shot["normalized_priority"]] += 1

    history = load_canonical_history(args, client, metadata) if not composition else {"source": "scoped_session_snapshots", "shots": [], "sessions": []}
    comparisons = composition["comparisons"] if composition else comparison_validations(metadata, current_comparison_shots, history, storage)
    guided = composition["guided"] if composition else guided_placeholders(metadata, shots)
    entries = composition["entries"] if composition else property_report_entries(metadata, shots)

    gaps = []
    warnings = []
    if missing_media:
        gaps.append(
            {
                "code": "missing_remote_original_media",
                "severity": "blocker",
                "count": len(missing_media),
                "detail": "At least one required source original is unavailable in Supabase Storage.",
            }
        )
    if history.get("source") == "unavailable" and current_comparison_shots:
        gaps.append(
            {
                "code": "remote_previous_comparison_source_unavailable",
                "severity": "blocker",
                "detail": "Flagged Comparison prior-shot matching cannot be proven without remote historical session/shot rows.",
            }
        )
    if any(item["previous_shot_id"] and not item["previous_media_exists"] for item in comparisons):
        gaps.append(
            {
                "code": "missing_remote_previous_comparison_media",
                "severity": "blocker",
                "detail": "A selected prior comparable shot is missing remote media.",
            }
        )
    if any(not item["matches_upload_convention"] for item in media):
        warnings.append(
            {
                "code": "storage_path_differs_from_current_upload_convention",
                "detail": "rawSessionJSON supplied storagePath differs from the current operationalMediaStoragePath convention.",
            }
        )
    if row.get("snapshot_kind") not in (None, "completed"):
        warnings.append({"code": "snapshot_kind_not_completed", "snapshot_kind": row.get("snapshot_kind")})
    if not bool_value(row.get("is_sealed", payload.get("isSealed", metadata.get("isSealed")))):
        warnings.append({"code": "snapshot_or_session_not_sealed"})

    renderable = not any(gap["severity"] == "blocker" for gap in gaps)
    output = {
        "schema_version": 1,
        "session_id": str(metadata.get("sessionID") or row.get("session_id") or ""),
        "session_type": session_type,
        "sessionType": session_type,
        "source_snapshot_id": str(row.get("id") or payload.get("id") or ""),
        "renderable_remotely": renderable,
        "reports": {
            "property_report": {
                "generator_method": "generateSessionReport",
                "source_of_truth": REPORT_GENERATOR_SOURCE,
                "applicable": session_type == "full_documentation" or bool(composition and composition["baseline"]),
                "reconstructable": len(missing_media) == 0,
                "photo_entry_count": len([item for item in entries if item["kind"] == "photo"]),
                "skipped_placeholder_count": guided["skipped_placeholder_count"],
                "retired_note_count": guided["retired_note_count"],
                "entry_count": len(entries),
            },
            "flagged_comparison": {
                "generator_method": "generateFlaggedComparisonReport",
                "source_of_truth": REPORT_GENERATOR_SOURCE,
                "applicable": len(current_comparison_shots) > 0,
                "reconstructable": len(current_comparison_shots) == 0
                or (
                    history.get("source") != "unavailable"
                    and all((not item["previous_shot_id"]) or item["previous_media_exists"] for item in comparisons)
                    and len(missing_media) == 0
                ),
                "current_flagged_or_resolved_count": len(current_comparison_shots),
                "comparison_count": len(comparisons),
            },
            "priority_report": {
                "generator_method": "generatePriorityItemsReport",
                "source_of_truth": REPORT_GENERATOR_SOURCE,
                "applicable": len(priority_shots) > 0,
                "reconstructable": len(priority_shots) == 0 or len(missing_media) == 0,
                "flagged_shot_count": len(priority_shots),
                "priority_counts": priority_counts,
                "default_priority_rule": "missing_or_unrecognized_priority_defaults_to_medium",
            },
        },
        "inputs": {
            "session": session_input(metadata, payload, row),
            "ordered_shots": shots,
            "cover_shots": composition["cover_shots"] if composition else [],
            "punchlist_shots": punchlist_shots if composition else None,
            "property_report_entries": entries,
        },
        "media": {
            "bucket_convention": ORIGINALS_BUCKET,
            "path_convention": "sessions/{session_id}/shots/{shot_id}/{sanitized original filename}",
            "required_count": len(media),
            "found_count": len([item for item in media if item["exists"]]),
            "missing_count": len(missing_media),
            "items": media,
        },
        "comparisons": {
            "matching_rule": {
                "property": "same property_id",
                "session": "sessions.started_at_utc < current_session.started_at_utc",
                "identity": "same issue_id" if composition else "case-insensitive building, elevation, detail_type; angle_index equality",
                "order": "latest earlier issue photo" if composition else "sessions.started_at_utc DESC, shots.captured_at_utc DESC, limit 1",
                "source_of_truth": "scoped sealed snapshots" if composition else "PDFSessionReportGenerator.fetchPreviousComparableShot",
            },
            "items": comparisons,
        },
        "guided_placeholders": guided,
        "source_provenance": {
            "source_snapshots": composition["sources"] if composition else [{"snapshot_id": str(row.get("id") or ""), "session_id": str(row.get("session_id") or ""), "session_type": session_type}],
            "guided_baseline": composition["baseline"] if composition else None,
            "punchlist_identity": "issue_id" if composition else None,
            "operational_observation_ids": sorted(overlay["observation_id"] for overlay in operational_overlays.values()),
            "operational_activity_ids": sorted({value for overlay in operational_overlays.values()
                                                for key in ("activity_priority_id", "activity_status_id")
                                                if (value := overlay.get(key))}),
        },
        "data_sources": {
            "session_snapshot_row": "session_snapshots",
            "snapshot_payload": "Supabase Storage scoutcapture-session-snapshots or fixture",
            "raw_session_json": "session_snapshots payload rawSessionJSON",
            "original_media": "Supabase Storage scoutcapture-originals",
            "previous_comparison_history": history.get("source", "unavailable"),
        },
        "field_provenance": field_provenance(),
        "gaps": gaps,
        "warnings": warnings,
    }
    if legacy_pending_photos is not None:
        output["source_provenance"]["legacy_pending_resolution_photos"] = legacy_pending_photos
    if args.include_runtime:
        output["runtime"] = {
            "generated_at": dt.datetime.now(dt.timezone.utc).isoformat().replace("+00:00", "Z"),
            "tool": "web-contract/report-input/report_input_phase1.py",
            "tool_sha256": tool_sha256(),
        }
    return output


def field_provenance() -> dict[str, Any]:
    return {
        "session_identity": ["session_snapshots.rawSessionJSON", "session_snapshot_metadata"],
        "session_type": ["session_snapshots.rawSessionJSON", "session_snapshots payload sessionType"],
        "org_property_identity": ["session_snapshots.rawSessionJSON", "session_snapshot_metadata"],
        "actor_attribution": [
            "session_snapshots.rawSessionJSON actor/capturedBy/uploadedBy fields",
            "session_snapshots payload actor/capturedBy/uploadedBy fields",
            "session_snapshots created_by/updated_by fallback for user_id only",
        ],
        "property_display_fields": ["session_snapshots.rawSessionJSON"],
        "session_timestamps": ["session_snapshots.rawSessionJSON"],
        "ordered_shots": ["scoped completed session_snapshots.rawSessionJSON", "derived_report_rule: latest actual capture per issue_id and Guided Shot baseline"],
        "guided_rows": ["session_snapshots.rawSessionJSON", "PDF generator input: all session guided rows"],
        "guided_skipped_placeholders": ["session_snapshots.rawSessionJSON", "derived_report_rule: skipped current-session slot with no shot"],
        "guided_retired_notes": ["session_snapshots.rawSessionJSON", "derived_report_rule: retired during session"],
        "shot_identity_fields": ["session_snapshots.rawSessionJSON"],
        "shot_actor_attribution": ["session_snapshots.rawSessionJSON shot captured/uploaded actor fields", "session-level actor fallback"],
        "logical_shot_identity": ["session_snapshots.rawSessionJSON", "derived_report_rule fallback"],
        "captured_at_utc": ["session_snapshots.rawSessionJSON"],
        "gps": ["session_snapshots.rawSessionJSON"],
        "original_filename": ["session_snapshots.rawSessionJSON"],
        "stamped_jpeg_filename": ["session_snapshots.rawSessionJSON if present", "derived_report_rule future"],
        "is_flagged": ["session_snapshots.rawSessionJSON"],
        "resolved_in_session": ["session_snapshots.rawSessionJSON issues", "derived_report_rule mirroring ScoutProcess SQL CASE"],
        "flagged_reason": ["session_snapshots.rawSessionJSON shot.noteText/reason", "session_snapshots.rawSessionJSON issue.currentReason"],
        "priority": ["session_snapshots.rawSessionJSON", "derived_report_rule default Medium"],
        "current_media_path": ["session_snapshots.rawSessionJSON storageBucket/storagePath", "derived_report_rule operationalMediaStoragePath fallback", "Supabase Storage object"],
        "previous_comparable_shot": ["same-issue sealed snapshot history for punchlist visits", "normalized canonical Supabase sessions/shots for full sessions"],
        "previous_session_completed_at_utc": ["normalized canonical Supabase sessions.completed_at"],
        "previous_captured_at_utc": ["normalized canonical Supabase shots.captured_at"],
        "previous_media_path": ["normalized canonical Supabase shots.storage_bucket/storage_path", "Supabase Storage object"],
    }


def tool_sha256() -> str:
    with open(__file__, "rb") as handle:
        return hashlib.sha256(handle.read()).hexdigest()


def main() -> int:
    args = parse_args()
    try:
        validation = build_validation(args)
        text = stable_json(validation, args.pretty)
        if args.output:
            with open(args.output, "w", encoding="utf-8") as handle:
                handle.write(text)
        else:
            sys.stdout.write(text)
        return 0
    except Phase1Error as error:
        sys.stderr.write(f"phase1 validation failed: {error}\n")
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
