#!/usr/bin/env python3
"""ScoutCapture report package worker.

This is a production-style orchestration wrapper for local/dev validation. It
does not schedule work and it refuses non-local Supabase URLs unless explicit
remote-validation guards are provided.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import io
import importlib.metadata
import json
import os
import pathlib
import platform
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
import zipfile
from zoneinfo import ZoneInfo
from typing import Any

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))


DELIVERABLES_BUCKET = "scoutcapture-deliverables"
BRANDING_BUCKET = "scoutcapture-org-branding"
RENDERER_VERSION = "phase2c-guided-current-slot-14"
MEDIA_PREPARER_VERSION = "phase2a-shadow-media-prep-2-local-date"
STAMPED_ZIP_EXPORT_VERSION = "stamped-zip-export-2-friendly-filename"
PRODUCTION_PROJECT_REF = "chlvazmtucoszicehtnm"
ORIGINAL_JPG_PREVIEW_VERSION = "original-jpg-preview-1"
REPORT_CONTRACT_VERSION = "phase1-report-input-1"
PDF_UPLOAD_RETRY_ATTEMPTS = 4
PDF_UPLOAD_RETRY_BASE_DELAY_SECONDS = 1.0
PDF_UPLOAD_RETRY_MAX_DELAY_SECONDS = 8.0
REVIEWED_REPORT_LOCK_TIMEOUT = dt.timedelta(minutes=30)
REPORT_READY_NOTIFICATION_TYPE = "report_package_ready"
REPORT_READY_NOTIFICATION_ROLES = ("owner", "manager", "field", "viewer")
REPORT_READY_NOTIFICATION_TABLE = "report_package_email_notifications"
REPORT_EMAIL_ORG_SETTINGS_TABLE = "report_email_org_settings"
REPORT_EMAIL_USER_PREFERENCES_TABLE = "report_email_user_preferences"
REPORT_READY_RESEND_USER_AGENT = "ScoutCaptureReportWorker/1.0 (+https://scoutcapture.com)"
REPORT_READY_EMAIL_LOGO_URL = "https://scoutcapture.com/scout-logo-email.png"
REPORT_DELIVERED_STATUS_REASON = "report_package_ready_email_sent"
PACKAGED_LOGO_SVG = pathlib.Path("web-contract/report-production/assets/ScoutOnlyLogo.svg")
DISABLED_LOGO_PDF = pathlib.Path("web-contract/report-production/assets/ScoutLogoBlue.pdf")
REPORT_TYPE_MAP = {
    "property": "property_report",
    "priority": "flagged_observations",
    "comparison": "flagged_comparison",
    "punchlist_update": "punchlist_update",
}
REQUIRED_RUNTIME_PATHS = [
    pathlib.Path("web-contract/report-production/tenant_comparison.py"),
    pathlib.Path("web-contract/report-input/report_input_phase1.py"),
    pathlib.Path("web-contract/report-media/report_media_phase2a.py"),
    pathlib.Path("web-contract/report-renderer/report_renderer_phase2b.py"),
    pathlib.Path("web-contract/report-production/assets/ScoutOnlyLogo.svg"),
    pathlib.Path("web-contract/shared/scout_report_visuals.py"),
]


class WorkerError(RuntimeError):
    pass


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--session-id", help="Completed ScoutCapture session UUID to process.")
    parser.add_argument("--reviewed-report-request-id", help="Process an authorized on-demand reviewed report request.")
    parser.add_argument("--reviewed-content-package-id", help="Use a later automatic package for a completed review.")
    parser.add_argument("--tenant-comparison-request-id", help="Process an authorized on-demand tenant comparison request.")
    parser.add_argument("--follow-up-property-request-id", help="Process an authorized on-demand Follow Up Property Report request.")
    parser.add_argument(
        "--snapshot-id",
        help="Specific completed sealed session_snapshots.id to process with --session-id.",
    )
    parser.add_argument(
        "--expect-property-photo-count", type=int,
        help="For an explicit correction run, stop before publishing if the selected Property Report photo count differs.",
    )
    parser.add_argument(
        "--poll-once",
        action="store_true",
        help="Find sealed completed snapshots missing a ready package and process them once. Allowlist flags narrow scope when supplied.",
    )
    parser.add_argument(
        "--poll-dry-run",
        action="store_true",
        help="With --poll-once, discover and classify snapshots without generating PDFs or writing report rows.",
    )
    parser.add_argument(
        "--allow-session-id",
        action="append",
        default=[],
        help="Explicitly allow a session UUID. Must include --session-id.",
    )
    parser.add_argument(
        "--allow-org-property",
        action="append",
        default=[],
        metavar="ORG_ID:PROPERTY_ID",
        help="Explicitly allow sealed completed snapshots for one org/property pair in --poll-once mode.",
    )
    parser.add_argument(
        "--allow-org-id",
        action="append",
        default=[],
        help="Explicitly allow sealed completed snapshots for all properties in one org in --poll-once mode.",
    )
    parser.add_argument(
        "--output-dir",
        default="/private/tmp/scoutcapture-report-worker",
        help="Local worker artifact directory.",
    )
    parser.add_argument(
        "--retention-mode",
        choices=["dry-run"],
        default="dry-run",
        help="Report packages are preserved; this option is retained for existing dry-run callers.",
    )
    parser.add_argument(
        "--allow-remote-validation",
        action="store_true",
        help="Permit an explicitly guarded non-local production-validation run.",
    )
    parser.add_argument(
        "--expected-project-ref",
        help="Required with --allow-remote-validation; must match the Supabase project ref in SUPABASE_URL.",
    )
    parser.add_argument("--include-previous", action="store_true", default=True)
    parser.add_argument("--allow-weather-fetch", action="store_true")
    parser.add_argument(
        "--stamped-zip-package-id",
        help="Generate or reuse an on-demand stamped JPG ZIP export for one ready report package.",
    )
    parser.add_argument(
        "--stamped-zip-shot-id",
        action="append",
        default=[],
        help="Limit stamped JPG ZIP export to one selected current shot id. May be repeated.",
    )
    parser.add_argument(
        "--requested-by-user-id",
        help="Optional authenticated user id to record on a temporary export request.",
    )
    parser.add_argument(
        "--stamped-zip-poll-once",
        action="store_true",
        help="Claim and process queued stamped JPG ZIP temporary_exports once.",
    )
    parser.add_argument(
        "--stamped-zip-poll-dry-run",
        action="store_true",
        help="List queued stamped JPG ZIP exports that would be processed without claiming or writing.",
    )
    parser.add_argument(
        "--allow-production-queued-exports",
        action="store_true",
        help="Process portal-queued stamped ZIP exports across properties on the exact live project.",
    )
    parser.add_argument(
        "--stamped-zip-limit",
        type=int,
        default=5,
        help="Maximum queued stamped JPG ZIP exports to inspect in --stamped-zip-poll-once mode.",
    )
    parser.add_argument(
        "--runtime-check",
        action="store_true",
        help="Check local worker runtime dependencies and exit before any Supabase access.",
    )
    parser.add_argument(
        "--require-heif",
        action="store_true",
        help="With --runtime-check, fail if HEIC/HEIF decoding is not registered.",
    )
    parser.add_argument(
        "--heic-preview-session-id",
        action="append",
        default=[],
        help="Generate missing display-only JPG previews for one completed HEIC session. May be repeated.",
    )
    parser.add_argument(
        "--heic-preview-max-long-edge",
        type=int,
        default=1800,
        help="Maximum long edge for display-only original JPG previews.",
    )
    parser.add_argument("--pretty", action="store_true")
    return parser.parse_args()


def stable_json(data: Any, pretty: bool = True) -> str:
    if pretty:
        return json.dumps(data, sort_keys=True, indent=2, separators=(",", ": ")) + "\n"
    return json.dumps(data, sort_keys=True, separators=(",", ":")) + "\n"


def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def read_json(path: pathlib.Path) -> Any:
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def trim(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def actor_from_dict(source: dict[str, Any] | None) -> dict[str, str | None]:
    if not isinstance(source, dict):
        return {"user_id": None, "email": None}
    nested = source.get("actor") if isinstance(source.get("actor"), dict) else {}
    return {
        "user_id": trim(source.get("actor_user_id"))
        or trim(source.get("captured_by_user_id"))
        or trim(source.get("uploaded_by_user_id"))
        or trim(nested.get("user_id"))
        or trim(nested.get("userId")),
        "email": trim(source.get("actor_email"))
        or trim(source.get("captured_by_email"))
        or trim(source.get("uploaded_by_email"))
        or trim(nested.get("email")),
    }


def merge_actor(preferred: dict[str, str | None], fallback: dict[str, str | None]) -> dict[str, str | None]:
    return {
        "user_id": preferred.get("user_id") or fallback.get("user_id"),
        "email": preferred.get("email") or fallback.get("email"),
    }


def validation_actor(validation: dict[str, Any]) -> dict[str, str | None]:
    session = validation.get("inputs", {}).get("session", {})
    actor = actor_from_dict(session)
    for shot in validation.get("inputs", {}).get("ordered_shots", []):
        actor = merge_actor(actor, actor_from_dict(shot))
        if actor.get("user_id") and actor.get("email"):
            break
    return actor


def original_photo_actor_manifest(validation: dict[str, Any], prepared: dict[str, Any]) -> list[dict[str, Any]]:
    by_shot_id = {
        str(shot.get("shot_id")).lower(): shot
        for shot in validation.get("inputs", {}).get("ordered_shots", [])
        if shot.get("shot_id")
    }
    result = []
    for item in prepared.get("items", []):
        if item.get("role") != "current":
            continue
        shot = by_shot_id.get(str(item.get("shot_id")).lower()) or {}
        actor = merge_actor(actor_from_dict(shot), actor_from_dict(item))
        result.append(
            {
                "shot_id": item.get("shot_id"),
                "session_id": item.get("session_id"),
                "source_storage_bucket": item.get("source_storage_bucket"),
                "source_storage_path": item.get("source_storage_path"),
                "actor": actor,
                "actor_user_id": actor.get("user_id"),
                "actor_email": actor.get("email"),
                "captured_by_user_id": shot.get("captured_by_user_id") or item.get("captured_by_user_id"),
                "captured_by_email": shot.get("captured_by_email") or item.get("captured_by_email"),
                "uploaded_by_user_id": shot.get("uploaded_by_user_id") or item.get("uploaded_by_user_id"),
                "uploaded_by_email": shot.get("uploaded_by_email") or item.get("uploaded_by_email"),
            }
        )
    return sorted(result, key=lambda item: str(item.get("shot_id") or ""))


def write_json(path: pathlib.Path, data: Any, pretty: bool = True) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(stable_json(data, pretty), encoding="utf-8")


def safe_iso_now() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat().replace("+00:00", "Z")


def project_ref_from_supabase_url(url: str) -> str:
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme not in {"http", "https"}:
        raise WorkerError("SUPABASE_URL must be an http(s) URL.")
    host = parsed.hostname or ""
    if host in {"127.0.0.1", "localhost"}:
        return "local"
    suffix = ".supabase.co"
    if not host.endswith(suffix):
        raise WorkerError("Remote SUPABASE_URL must be a supabase.co project URL.")
    project_ref = host[: -len(suffix)]
    if not project_ref:
        raise WorkerError("Could not derive Supabase project ref from SUPABASE_URL.")
    return project_ref


def execution_environment(url: str, args: argparse.Namespace) -> str:
    project_ref = project_ref_from_supabase_url(url)
    if getattr(args, "allow_production_queued_exports", False):
        if not args.stamped_zip_poll_once or project_ref != PRODUCTION_PROJECT_REF:
            raise WorkerError("Production queued exports require ZIP poll mode and the exact live project.")
    if project_ref == "local":
        return "local-dev"

    if not args.allow_remote_validation:
        raise WorkerError("Refusing non-local SUPABASE_URL without --allow-remote-validation.")
    expected_ref = (args.expected_project_ref or "").strip()
    if not expected_ref:
        raise WorkerError("--expected-project-ref is required with --allow-remote-validation.")
    if expected_ref != project_ref:
        raise WorkerError("--expected-project-ref does not match SUPABASE_URL project ref.")
    has_allowlist = bool(args.allow_session_id or args.allow_org_property or args.allow_org_id)
    has_scoped_request = bool(
        getattr(args, "tenant_comparison_request_id", None) or getattr(args, "follow_up_property_request_id", None)
        or getattr(args, "reviewed_report_request_id", None)
    )
    if not args.poll_once and not has_scoped_request and not has_allowlist and not getattr(args, "allow_production_queued_exports", False):
        raise WorkerError("Remote validation requires at least one --allow-session-id, --allow-org-property, or --allow-org-id.")
    if args.session_id and args.session_id.lower() not in allowed_session_ids(args):
        raise WorkerError("Remote validation --session-id must be explicitly included in --allow-session-id.")
    return "remote-validation"


def package_version(name: str) -> str | None:
    try:
        return importlib.metadata.version(name)
    except importlib.metadata.PackageNotFoundError:
        return None


def runtime_check(require_heif: bool = False) -> tuple[bool, dict[str, Any]]:
    repo = pathlib.Path(__file__).resolve().parents[2]
    details: dict[str, Any] = {
        "ok": True,
        "production_ready": True,
        "python_executable": sys.executable,
        "python_version": sys.version,
        "platform": platform.platform(),
        "packages": {},
        "runtime_files": {},
        "pdfinfo": {},
        "heif": {},
        "blocking_gaps": [],
    }

    for relative_path in REQUIRED_RUNTIME_PATHS:
        full_path = repo / relative_path
        exists = full_path.exists()
        details["runtime_files"][str(relative_path)] = {
            "path": str(full_path),
            "exists": exists,
        }
        if not exists:
            details["ok"] = False
            details["production_ready"] = False
            details["blocking_gaps"].append(f"Required runtime file is missing: {full_path}")

    try:
        from PIL import Image, ImageDraw, ImageFont, ImageOps  # noqa: F401

        details["packages"]["Pillow"] = package_version("Pillow")
    except Exception as error:
        details["ok"] = False
        details["production_ready"] = False
        details["blocking_gaps"].append(f"Pillow import failed: {error}")
        Image = None  # type: ignore[assignment]

    try:
        from reportlab.pdfgen import canvas

        details["packages"]["reportlab"] = package_version("reportlab")
    except Exception as error:
        details["ok"] = False
        details["production_ready"] = False
        details["blocking_gaps"].append(f"reportlab import failed: {error}")
        canvas = None  # type: ignore[assignment]

    try:
        from pypdf import PdfReader

        details["packages"]["pypdf"] = package_version("pypdf")
    except Exception as error:
        details["ok"] = False
        details["production_ready"] = False
        details["blocking_gaps"].append(f"pypdf import failed: {error}")
        PdfReader = None  # type: ignore[assignment]

    pdfinfo_path = shutil.which("pdfinfo")
    details["pdfinfo"]["path"] = pdfinfo_path
    if pdfinfo_path:
        try:
            result = subprocess.run([pdfinfo_path, "-v"], text=True, capture_output=True, timeout=10)
            details["pdfinfo"]["version"] = (result.stdout or result.stderr).splitlines()[0] if (result.stdout or result.stderr) else None
        except Exception as error:
            details["production_ready"] = False
            details["blocking_gaps"].append(f"pdfinfo version check failed: {error}")
    else:
        details["ok"] = False
        details["production_ready"] = False
        details["blocking_gaps"].append("pdfinfo was not found on PATH.")

    heif_registered = False
    heif_error = None
    try:
        import pillow_heif

        pillow_heif.register_heif_opener()
        details["packages"]["pillow-heif"] = package_version("pillow-heif")
        heif_registered = True
    except Exception as error:
        details["packages"]["pillow-heif"] = package_version("pillow-heif")
        heif_error = str(error)

    if "Image" in locals() and Image is not None:
        extensions = Image.registered_extensions()
        heif_extensions = sorted(ext for ext, fmt in extensions.items() if ext.lower() in {".heic", ".heif"} or str(fmt).upper() == "HEIF")
        details["heif"] = {
            "pillow_heif_registered": heif_registered,
            "registered_extensions": heif_extensions,
            "error": heif_error,
        }
        if not heif_registered or not any(ext in heif_extensions for ext in [".heic", ".heif"]):
            details["production_ready"] = False
            details["blocking_gaps"].append("HEIC/HEIF decoding is not registered; install pillow-heif/libheif in the worker runtime.")
            if require_heif:
                details["ok"] = False

    if canvas is not None and PdfReader is not None:
        try:
            buffer = io.BytesIO()
            pdf = canvas.Canvas(buffer)
            pdf.drawString(72, 720, "ScoutCapture runtime preflight")
            pdf.showPage()
            pdf.save()
            buffer.seek(0)
            reader = PdfReader(buffer)
            details["pdf_roundtrip_pages"] = len(reader.pages)
        except Exception as error:
            details["ok"] = False
            details["production_ready"] = False
            details["blocking_gaps"].append(f"PDF generation/read roundtrip failed: {error}")

    return bool(details["ok"]), details


class SupabaseServiceClient:
    def __init__(self, url: str, key: str, environment: str) -> None:
        self.url = url.rstrip("/")
        self.key = key
        self.environment = environment

    @classmethod
    def from_env(cls, args: argparse.Namespace) -> "SupabaseServiceClient":
        url = os.environ.get("SUPABASE_URL", "").strip()
        key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()
        if not url or not key:
            raise WorkerError("SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required.")
        environment = execution_environment(url, args)
        return cls(url, key, environment)

    def request(
        self,
        method: str,
        url: str,
        body: bytes | None = None,
        headers: dict[str, str] | None = None,
        timeout: int = 60,
    ) -> bytes:
        req = urllib.request.Request(url, data=body, method=method)
        req.add_header("apikey", self.key)
        req.add_header("Authorization", f"Bearer {self.key}")
        for key, value in (headers or {}).items():
            req.add_header(key, value)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            safe_url = url.replace(self.key, "[redacted]")
            raise WorkerError(f"Supabase request failed {method} {safe_url}: {error.code} {detail}") from error

    def select(self, table: str, query: dict[str, str]) -> list[dict[str, Any]]:
        encoded = urllib.parse.urlencode(query, safe="(),.*")
        data = self.request("GET", f"{self.url}/rest/v1/{table}?{encoded}", headers={"Accept": "application/json"})
        value = json.loads(data.decode("utf-8"))
        if not isinstance(value, list):
            raise WorkerError(f"Expected list response from {table}.")
        return value

    def rpc(self, function: str, args: dict[str, Any]) -> Any:
        data = self.request("POST", f"{self.url}/rest/v1/rpc/{function}",
                            body=json.dumps(args).encode("utf-8"), headers={"Content-Type": "application/json"})
        return json.loads(data)

    def insert(self, table: str, row: dict[str, Any]) -> dict[str, Any]:
        data = json.dumps(row, sort_keys=True, separators=(",", ":")).encode("utf-8")
        value = self.request(
            "POST",
            f"{self.url}/rest/v1/{table}",
            body=data,
            headers={
                "Accept": "application/json",
                "Content-Type": "application/json",
                "Prefer": "return=representation",
            },
        )
        rows = json.loads(value.decode("utf-8"))
        if not rows:
            raise WorkerError(f"Insert into {table} returned no row.")
        return rows[0]

    def insert_ignore(self, table: str, rows: list[dict[str, Any]], on_conflict: str) -> list[dict[str, Any]]:
        if not rows:
            return []
        encoded = urllib.parse.urlencode({"on_conflict": on_conflict}, safe=",")
        data = json.dumps(rows, sort_keys=True, separators=(",", ":")).encode("utf-8")
        value = self.request(
            "POST",
            f"{self.url}/rest/v1/{table}?{encoded}",
            body=data,
            headers={
                "Accept": "application/json",
                "Content-Type": "application/json",
                "Prefer": "resolution=ignore-duplicates,return=representation",
            },
        )
        return json.loads(value.decode("utf-8"))

    def patch(self, table: str, query: dict[str, str], row: dict[str, Any]) -> list[dict[str, Any]]:
        encoded = urllib.parse.urlencode(query, safe="(),.*")
        data = json.dumps(row, sort_keys=True, separators=(",", ":")).encode("utf-8")
        value = self.request(
            "PATCH",
            f"{self.url}/rest/v1/{table}?{encoded}",
            body=data,
            headers={
                "Accept": "application/json",
                "Content-Type": "application/json",
                "Prefer": "return=representation",
            },
        )
        return json.loads(value.decode("utf-8"))

    def delete_rows(self, table: str, query: dict[str, str]) -> None:
        encoded = urllib.parse.urlencode(query, safe="(),.*")
        self.request("DELETE", f"{self.url}/rest/v1/{table}?{encoded}")

    def upload_object(self, bucket: str, path: str, file_path: pathlib.Path, mime_type: str, upsert: bool = True) -> None:
        encoded_path = "/".join(urllib.parse.quote(part) for part in path.split("/"))
        self.request(
            "POST",
            f"{self.url}/storage/v1/object/{urllib.parse.quote(bucket)}/{encoded_path}",
            body=file_path.read_bytes(),
            headers={"Content-Type": mime_type, "x-upsert": "true" if upsert else "false"},
            timeout=120,
        )

    def download_object(self, bucket: str, path: str) -> bytes:
        encoded_path = "/".join(urllib.parse.quote(part) for part in path.split("/"))
        return self.request("GET", f"{self.url}/storage/v1/object/{urllib.parse.quote(bucket)}/{encoded_path}", headers={"Accept": "*/*"}, timeout=120)

    def object_exists(self, bucket: str, path: str) -> bool:
        encoded_path = "/".join(urllib.parse.quote(part) for part in path.split("/"))
        req = urllib.request.Request(f"{self.url}/storage/v1/object/{urllib.parse.quote(bucket)}/{encoded_path}", method="GET")
        req.add_header("apikey", self.key)
        req.add_header("Authorization", f"Bearer {self.key}")
        req.add_header("Accept", "*/*")
        try:
            with urllib.request.urlopen(req, timeout=30) as response:
                response.read(1)
                return True
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            if error.code == 404 or (error.code == 400 and "not found" in detail.lower()):
                return False
            raise WorkerError(f"Supabase object check failed GET {bucket}/{path}: {error.code} {detail}") from error

    def delete_object(self, bucket: str, path: str) -> None:
        encoded_path = "/".join(urllib.parse.quote(part) for part in path.split("/"))
        self.request("DELETE", f"{self.url}/storage/v1/object/{urllib.parse.quote(bucket)}/{encoded_path}")


def run_step(cmd: list[str], cwd: pathlib.Path, env: dict[str, str]) -> None:
    safe_cmd = [part if "KEY" not in part and "TOKEN" not in part else "[redacted]" for part in cmd]
    print("RUN", " ".join(safe_cmd), file=sys.stderr)
    result = subprocess.run(cmd, cwd=str(cwd), env=env, text=True, capture_output=True)
    if result.returncode != 0:
        raise WorkerError(
            f"Command failed ({result.returncode}): {' '.join(safe_cmd)}\n"
            f"stdout:\n{result.stdout}\n"
            f"stderr:\n{result.stderr}"
        )


def report_date(validation: dict[str, Any]) -> str:
    raw = (validation.get("inputs") or {}).get("session", {}).get("ended_at_utc") or (
        (validation.get("inputs") or {}).get("session", {}).get("started_at_utc")
    )
    if raw:
        try:
            parsed = dt.datetime.fromisoformat(str(raw).replace("Z", "+00:00"))
            return parsed.astimezone(dt.timezone(dt.timedelta(hours=-4))).strftime("%m/%d/%Y")
        except ValueError:
            pass
    return dt.datetime.now().strftime("%m/%d/%Y")


def normalized_session_type(value: Any) -> str | None:
    normalized = str(value or "").strip().lower()
    if normalized == "punchlist_visit":
        return "punchlist_visit"
    if normalized == "full_documentation":
        return "full_documentation"
    return None


def json_object(value: Any) -> dict[str, Any]:
    if isinstance(value, dict):
        return value
    if isinstance(value, str) and value.strip():
        try:
            parsed = json.loads(value)
        except json.JSONDecodeError:
            return {}
        return parsed if isinstance(parsed, dict) else {}
    return {}


def session_type_values_from_object(value: Any) -> list[str]:
    source = json_object(value)
    if not source:
        return []

    values: list[str] = []
    for key in ("sessionType", "session_type"):
        if resolved := normalized_session_type(source.get(key)):
            values.append(resolved)

    inputs = json_object(source.get("inputs"))
    nested_sources = [
        source.get("session"),
        source.get("sessionManifest"),
        source.get("session_manifest"),
        source.get("sessionMetadata"),
        source.get("session_metadata"),
        source.get("manifest"),
        source.get("validationSummary"),
        source.get("validation_summary"),
        inputs.get("session"),
    ]
    for nested in nested_sources:
        nested_object = json_object(nested)
        for key in ("sessionType", "session_type"):
            if resolved := normalized_session_type(nested_object.get(key)):
                values.append(resolved)
    return values


def resolve_session_type_from_sources(*sources: Any, default: str = "full_documentation") -> str:
    values: list[str] = []
    for source in sources:
        values.extend(session_type_values_from_object(source))
    if "punchlist_visit" in values:
        return "punchlist_visit"
    if "full_documentation" in values:
        return "full_documentation"
    return default


def session_type(validation: dict[str, Any]) -> str:
    session = (validation.get("inputs") or {}).get("session") or {}
    return resolve_session_type_from_sources(validation, session)


def renderer_report_arg(validation: dict[str, Any]) -> str:
    return "punchlist" if session_type(validation) == "punchlist_visit" else "all"


def package_session_type(package: dict[str, Any]) -> str:
    return resolve_session_type_from_sources(package)


def report_ready_snapshot_metadata(client: SupabaseServiceClient, package: dict[str, Any]) -> dict[str, Any]:
    snapshot_id = str(package.get("snapshot_id") or "").strip()
    if not snapshot_id:
        return {}
    try:
        rows = client.select(
            "session_snapshots",
            {
                "select": "id,manifest,snapshot_kind,session_status,is_sealed",
                "id": f"eq.{snapshot_id}",
                "deleted_at": "is.null",
                "limit": "1",
            },
        )
    except Exception:
        return {}
    return rows[0] if rows else {}


def report_ready_session_type(
    package: dict[str, Any],
    validation: dict[str, Any] | None = None,
    snapshot: dict[str, Any] | None = None,
) -> str:
    return resolve_session_type_from_sources(
        package,
        validation or {},
        snapshot or {},
        json_object((snapshot or {}).get("manifest")),
    )


def package_with_report_ready_session_type(
    package: dict[str, Any],
    resolved_session_type: str,
) -> dict[str, Any]:
    resolved = dict(package)
    resolved["sessionType"] = resolved_session_type
    resolved["session_type"] = resolved_session_type
    manifest = dict(json_object(resolved.get("manifest")))
    manifest["sessionType"] = resolved_session_type
    manifest["session_type"] = resolved_session_type
    resolved["manifest"] = manifest
    return resolved


def format_session_datetime(value: Any) -> str | None:
    if not value:
        return None
    try:
        parsed = dt.datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except ValueError:
        return str(value)
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=dt.timezone.utc)
    eastern = parsed.astimezone(ZoneInfo("America/New_York"))
    hour = eastern.strftime("%I").lstrip("0") or "0"
    return f"{eastern:%b} {eastern.day}, {eastern.year} at {hour}:{eastern:%M %p} ET"


def normalize_email(value: Any) -> str:
    return str(value or "").strip().lower()


def html_escape(value: Any) -> str:
    text = str(value or "")
    return (
        text.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
        .replace("'", "&#x27;")
    )


def report_ready_idempotency_key(package_id: str, recipient_user_id: str) -> str:
    return f"{REPORT_READY_NOTIFICATION_TYPE}:{str(package_id).lower()}:{str(recipient_user_id).lower()}"


def reports_portal_link(base_url: str, package: dict[str, Any]) -> str:
    base = base_url.strip().rstrip("/")
    parsed = urllib.parse.urlparse(base)
    if parsed.path.rstrip("/") != "/reports":
        base = f"{base}/reports"
    query = urllib.parse.urlencode(
        {
            "orgId": str(package.get("org_id") or ""),
            "propertyId": str(package.get("property_id") or ""),
            "sessionId": str(package.get("session_id") or ""),
            "packageId": str(package.get("id") or ""),
        }
    )
    separator = "&" if "?" in base else "?"
    return f"{base}{separator}{query}"


def property_address_from_row(row: dict[str, Any]) -> str:
    parts = [
        row.get("address_line1"),
        row.get("address_line2"),
        row.get("city"),
        row.get("state"),
        row.get("postal_code"),
    ]
    return ", ".join(str(part).strip() for part in parts if str(part or "").strip())


def report_ready_email_context(
    client: SupabaseServiceClient,
    package: dict[str, Any],
    validation: dict[str, Any],
) -> dict[str, str | None]:
    session = (validation.get("inputs") or {}).get("session") or {}
    property_name = str(session.get("property_name") or "").strip()
    property_address = str(session.get("property_address") or "").strip()
    session_datetime = format_session_datetime(
        session.get("ended_at_utc")
        or session.get("started_at_utc")
        or package.get("session_completed_at")
        or package.get("completed_at")
    )

    if not property_name or not property_address:
        rows = client.select(
            "properties",
            {
                "select": "id,name,address_line1,address_line2,city,state,postal_code",
                "id": f"eq.{package['property_id']}",
                "org_id": f"eq.{package['org_id']}",
                "deleted_at": "is.null",
                "limit": "1",
            },
        )
        if rows:
            property_name = property_name or str(rows[0].get("name") or "").strip()
            property_address = property_address or property_address_from_row(rows[0])

    return {
        "property_name": property_name or "Scout report",
        "property_address": property_address or None,
        "session_datetime": session_datetime,
    }


def eligible_report_ready_recipients(
    client: SupabaseServiceClient,
    package: dict[str, Any],
) -> list[dict[str, Any]]:
    org_id = str(package["org_id"])
    property_id = str(package["property_id"])
    if not report_email_notifications_enabled():
        return []
    if not org_report_email_enabled(client, org_id):
        return []
    memberships = client.select(
        "org_memberships",
        {
            "select": "user_id,role,access_scope",
            "org_id": f"eq.{org_id}",
            "role": f"in.({','.join(REPORT_READY_NOTIFICATION_ROLES)})",
            "deleted_at": "is.null",
        },
    )
    if not memberships:
        return []

    user_ids = sorted({str(row.get("user_id") or "") for row in memberships if row.get("user_id")})
    if not user_ids:
        return []
    enabled_user_ids = report_email_enabled_user_ids(client, org_id, user_ids)

    profiles = client.select(
        "users_profile",
        {
            "select": "id,email,full_name",
            "id": f"in.({','.join(user_ids)})",
            "deleted_at": "is.null",
        },
    )
    profiles_by_id = {str(row.get("id")): row for row in profiles}

    property_scoped_user_ids = sorted(
        {
            str(row.get("user_id"))
            for row in memberships
            if str(row.get("role") or "") != "owner"
            and str(row.get("access_scope") or "org") == "property"
            and row.get("user_id")
        }
    )
    property_grants: set[str] = set()
    if property_scoped_user_ids:
        grants = client.select(
            "property_access_grants",
            {
                "select": "user_id",
                "org_id": f"eq.{org_id}",
                "property_id": f"eq.{property_id}",
                "user_id": f"in.({','.join(property_scoped_user_ids)})",
                "deleted_at": "is.null",
            },
        )
        property_grants = {str(row.get("user_id")) for row in grants if row.get("user_id")}

    allowlist = report_email_allowlist()
    recipients = []
    seen_emails: set[str] = set()
    for membership in memberships:
        user_id = str(membership.get("user_id") or "")
        role = str(membership.get("role") or "")
        access_scope = str(membership.get("access_scope") or "org")
        if user_id not in enabled_user_ids:
            continue
        if role != "owner" and access_scope == "property" and user_id not in property_grants:
            continue
        profile = profiles_by_id.get(user_id)
        if not profile:
            continue
        email = normalize_email(profile.get("email"))
        if not email or email in seen_emails:
            continue
        if allowlist is not None and email not in allowlist:
            continue
        seen_emails.add(email)
        recipients.append(
            {
                "user_id": user_id,
                "email": email,
                "full_name": profile.get("full_name"),
                "role": role,
                "access_scope": access_scope,
            }
        )
    return recipients


def report_email_notifications_enabled() -> bool:
    value = os.environ.get("REPORT_EMAIL_NOTIFICATIONS_ENABLED", "").strip().lower()
    return value not in {"0", "false", "no", "off", "disabled"}


def report_email_allowlist() -> set[str] | None:
    raw = os.environ.get("REPORT_EMAIL_ALLOWLIST", "").strip()
    if not raw:
        return None
    emails = {
        normalize_email(item)
        for item in raw.replace(";", ",").split(",")
    }
    return {email for email in emails if email}


def org_report_email_enabled(client: SupabaseServiceClient, org_id: str) -> bool:
    try:
        rows = client.select(
            REPORT_EMAIL_ORG_SETTINGS_TABLE,
            {
                "select": "report_ready_enabled",
                "org_id": f"eq.{org_id}",
                "limit": "1",
            },
        )
    except Exception:
        return True
    if not rows:
        return True
    return bool(rows[0].get("report_ready_enabled", True))


def report_email_enabled_user_ids(
    client: SupabaseServiceClient,
    org_id: str,
    user_ids: list[str],
) -> set[str]:
    enabled_user_ids = set(user_ids)
    if not user_ids:
        return enabled_user_ids
    try:
        rows = client.select(
            REPORT_EMAIL_USER_PREFERENCES_TABLE,
            {
                "select": "user_id,report_ready_enabled",
                "org_id": f"eq.{org_id}",
                "user_id": f"in.({','.join(user_ids)})",
            },
        )
    except Exception:
        return enabled_user_ids
    for row in rows:
        user_id = str(row.get("user_id") or "")
        if not user_id:
            continue
        if bool(row.get("report_ready_enabled", True)):
            enabled_user_ids.add(user_id)
        else:
            enabled_user_ids.discard(user_id)
    return enabled_user_ids


class ResendEmailClient:
    def __init__(self, api_key: str, from_email: str, portal_base_url: str, reply_to: str | None = None) -> None:
        self.api_key = api_key
        self.from_email = from_email
        self.portal_base_url = portal_base_url
        self.reply_to = reply_to

    @classmethod
    def from_env(cls) -> "ResendEmailClient":
        api_key = os.environ.get("RESEND_API_KEY", "").strip()
        from_email = os.environ.get("REPORT_EMAIL_FROM", "").strip()
        portal_base_url = os.environ.get("REPORTS_PORTAL_BASE_URL", "").strip()
        missing = [
            name
            for name, value in [
                ("RESEND_API_KEY", api_key),
                ("REPORT_EMAIL_FROM", from_email),
                ("REPORTS_PORTAL_BASE_URL", portal_base_url),
            ]
            if not value
        ]
        if missing:
            raise WorkerError(f"Report email configuration missing: {', '.join(missing)}.")
        return cls(api_key, from_email, portal_base_url, os.environ.get("REPORT_EMAIL_REPLY_TO", "").strip() or None)

    def send(self, recipient: dict[str, Any], context: dict[str, str | None], package: dict[str, Any], idempotency_key: str) -> str:
        is_punchlist_visit = package_session_type(package) == "punchlist_visit"
        package_label = "punchlist update" if is_punchlist_visit else "report"
        portal_label = "Punchlist updates and photos" if is_punchlist_visit else "Reports and photos"
        property_name = context["property_name"] or ("Scout punchlist update" if is_punchlist_visit else "Scout report")
        property_address = context.get("property_address")
        session_datetime = context.get("session_datetime")
        portal_link = reports_portal_link(self.portal_base_url, package)
        subject = f"New Scout {package_label} ready: {property_name}"

        text_lines = [
            f"New Scout {package_label} ready: {property_name}",
        ]
        if property_address:
            text_lines.append(f"Address: {property_address}")
        if session_datetime:
            text_lines.append(f"Session: {session_datetime}")
        text_lines.extend(
            [
                "",
                f"{portal_label} are ready in the Scout Reports portal.",
                f"Open Reports Portal: {portal_link}",
            ]
        )
        html_lines = [
            '<div style="margin:0;padding:0;background:#f8fafc;font-family:Arial,Helvetica,sans-serif;color:#1c2742;">',
            '<div style="max-width:560px;margin:0 auto;padding:24px 16px;">',
            f'<img src="{html_escape(REPORT_READY_EMAIL_LOGO_URL)}" alt="Scout Capture" width="150" style="display:block;width:150px;max-width:100%;height:auto;margin:0 0 20px;" />',
            '<div style="background:#ffffff;border:1px solid #e2e8f0;border-radius:8px;padding:24px;">',
            f'<p style="margin:0 0 16px;font-size:16px;line-height:1.55;">New Scout {html_escape(portal_label.lower())} are ready for <strong>{html_escape(property_name)}</strong>.</p>',
        ]
        if property_address:
            html_lines.append(
                f'<p style="margin:0 0 10px;font-size:14px;line-height:1.5;"><strong>Address:</strong> {html_escape(property_address)}</p>'
            )
        if session_datetime:
            html_lines.append(
                f'<p style="margin:0 0 10px;font-size:14px;line-height:1.5;"><strong>Session:</strong> {html_escape(session_datetime)}</p>'
            )
        html_lines.extend(
            [
                f'<p style="margin:24px 0 0;"><a href="{html_escape(portal_link)}" style="display:inline-block;background:#1C2742;color:#ffffff;text-decoration:none;border-radius:6px;padding:12px 18px;font-size:14px;font-weight:700;">Open Reports Portal</a></p>',
                f'<p style="margin:18px 0 0;font-size:12px;line-height:1.5;color:#64748b;">If the button does not work, open this link:<br><a href="{html_escape(portal_link)}" style="color:#1C2742;">{html_escape(portal_link)}</a></p>',
                "</div>",
                "</div>",
                "</div>",
            ]
        )

        payload: dict[str, Any] = {
            "from": self.from_email,
            "to": [recipient["email"]],
            "subject": subject,
            "text": "\n".join(text_lines),
            "html": "\n".join(html_lines),
        }
        if self.reply_to:
            payload["reply_to"] = self.reply_to

        data = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
        request = urllib.request.Request("https://api.resend.com/emails", data=data, method="POST")
        request.add_header("Authorization", f"Bearer {self.api_key}")
        request.add_header("Content-Type", "application/json")
        request.add_header("Accept", "application/json")
        request.add_header("Idempotency-Key", idempotency_key)
        request.add_header("User-Agent", REPORT_READY_RESEND_USER_AGENT)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                body = response.read()
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            raise WorkerError(f"Resend email request failed: {error.code} {detail}") from error
        result = json.loads(body.decode("utf-8"))
        message_id = result.get("id")
        if not message_id:
            raise WorkerError("Resend email response did not include a message id.")
        return str(message_id)


def enqueue_report_ready_notifications(
    client: SupabaseServiceClient,
    package: dict[str, Any],
    recipients: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    rows = []
    for recipient in recipients:
        rows.append(
            {
                "org_id": package["org_id"],
                "property_id": package["property_id"],
                "session_id": package["session_id"],
                "snapshot_id": package["snapshot_id"],
                "package_id": package["id"],
                "notification_type": REPORT_READY_NOTIFICATION_TYPE,
                "recipient_user_id": recipient["user_id"],
                "recipient_email": recipient["email"],
                "recipient_name": recipient.get("full_name"),
                "recipient_role": recipient.get("role"),
                "status": "pending",
                "provider": "resend",
                "idempotency_key": report_ready_idempotency_key(package["id"], recipient["user_id"]),
            }
        )
    return client.insert_ignore(
        REPORT_READY_NOTIFICATION_TABLE,
        rows,
        "package_id,notification_type,recipient_user_id",
    )


def pending_report_ready_notifications(client: SupabaseServiceClient, package_id: str) -> list[dict[str, Any]]:
    return client.select(
        REPORT_READY_NOTIFICATION_TABLE,
        {
            "select": "*",
            "package_id": f"eq.{package_id}",
            "notification_type": f"eq.{REPORT_READY_NOTIFICATION_TYPE}",
            "status": "in.(pending,failed)",
        },
    )


def pending_report_ready_notification_package_ids(client: SupabaseServiceClient, limit: int = 25) -> list[str]:
    rows = client.select(
        REPORT_READY_NOTIFICATION_TABLE,
        {
            "select": "package_id",
            "notification_type": f"eq.{REPORT_READY_NOTIFICATION_TYPE}",
            "status": "in.(pending,failed)",
            "order": "created_at.asc",
            "limit": str(limit),
        },
    )
    package_ids = []
    seen: set[str] = set()
    for row in rows:
        package_id = str(row.get("package_id") or "")
        if package_id and package_id not in seen:
            seen.add(package_id)
            package_ids.append(package_id)
    return package_ids


def send_report_ready_notifications(
    client: SupabaseServiceClient,
    package: dict[str, Any],
    validation: dict[str, Any],
    email_client: Any | None = None,
) -> dict[str, Any]:
    summary: dict[str, Any] = {
        "enabled": True,
        "recipient_count": 0,
        "inserted_count": 0,
        "pending_count": 0,
        "sent_count": 0,
        "failed_count": 0,
        "skipped_count": 0,
        "error": None,
    }
    if package.get("status") != "ready":
        summary["enabled"] = False
        summary["error"] = "package_not_ready"
        return summary

    try:
        recipients = eligible_report_ready_recipients(client, package)
        summary["recipient_count"] = len(recipients)
        inserted = enqueue_report_ready_notifications(client, package, recipients)
        summary["inserted_count"] = len(inserted)
        pending = pending_report_ready_notifications(client, str(package["id"]))
        summary["pending_count"] = len(pending)
        if not pending:
            return summary

        eligible_user_ids = {recipient["user_id"] for recipient in recipients}
        snapshot = report_ready_snapshot_metadata(client, package)
        resolved_session_type = report_ready_session_type(package, validation, snapshot)
        email_package = package_with_report_ready_session_type(package, resolved_session_type)
        context = report_ready_email_context(client, email_package, validation)
        try:
            sender = email_client or ResendEmailClient.from_env()
        except Exception as error:
            message = str(error)[:2000]
            for notification in pending:
                client.patch(
                    REPORT_READY_NOTIFICATION_TABLE,
                    {"id": f"eq.{notification['id']}"},
                    {
                        "status": "failed",
                        "last_error": message,
                        "last_attempted_at": safe_iso_now(),
                    },
                )
                summary["failed_count"] += 1
            summary["error"] = message
            return summary

        for notification in pending:
            notification_id = str(notification["id"])
            recipient_user_id = str(notification.get("recipient_user_id") or "")
            if recipient_user_id not in eligible_user_ids:
                client.patch(
                    REPORT_READY_NOTIFICATION_TABLE,
                    {"id": f"eq.{notification_id}"},
                    {
                        "status": "skipped",
                        "last_error": "recipient_no_longer_has_property_access",
                        "last_attempted_at": safe_iso_now(),
                    },
                )
                summary["skipped_count"] += 1
                continue

            attempt_count = int(notification.get("attempt_count") or 0) + 1
            attempted_at = safe_iso_now()
            client.patch(
                REPORT_READY_NOTIFICATION_TABLE,
                {"id": f"eq.{notification_id}"},
                {
                    "status": "sending",
                    "attempt_count": attempt_count,
                    "last_attempted_at": attempted_at,
                    "last_error": None,
                },
            )
            recipient = {
                "email": normalize_email(notification.get("recipient_email")),
                "full_name": notification.get("recipient_name"),
            }
            try:
                provider_message_id = sender.send(
                    recipient,
                    context,
                    email_package,
                    str(notification["idempotency_key"]),
                )
            except Exception as error:
                client.patch(
                    REPORT_READY_NOTIFICATION_TABLE,
                    {"id": f"eq.{notification_id}"},
                    {
                        "status": "failed",
                        "last_error": str(error)[:2000],
                    },
                )
                summary["failed_count"] += 1
                continue

            client.patch(
                REPORT_READY_NOTIFICATION_TABLE,
                {"id": f"eq.{notification_id}"},
                {
                    "status": "sent",
                    "provider_message_id": provider_message_id,
                    "sent_at": safe_iso_now(),
                    "last_error": None,
                },
            )
            summary["sent_count"] += 1
        return summary
    except Exception as error:
        summary["error"] = str(error)[:2000]
        summary["failed_count"] = max(int(summary["failed_count"]), 1)
        return summary


def drain_report_ready_notifications(
    client: SupabaseServiceClient,
    email_client: Any | None = None,
) -> dict[str, Any]:
    summary: dict[str, Any] = {
        "ok": True,
        "package_count": 0,
        "packages": [],
    }
    package_ids = pending_report_ready_notification_package_ids(client)
    summary["package_count"] = len(package_ids)
    for package_id in package_ids:
        rows = client.select(
            "report_packages",
            {
                "select": "*",
                "id": f"eq.{package_id}",
                "status": "eq.ready",
                "deleted_at": "is.null",
                "limit": "1",
            },
        )
        if not rows:
            summary["packages"].append({"package_id": package_id, "skipped": "package_not_ready"})
            continue
        email_summary = send_report_ready_notifications(client, rows[0], {"inputs": {"session": {}}}, email_client)
        delivery_status = mark_fast_lane_report_delivered(client, rows[0], email_summary)
        summary["packages"].append({
            "package_id": package_id,
            "email_notifications": email_summary,
            "delivery_status": delivery_status,
        })
    return summary


def report_ready_notifications_completed(email_summary: dict[str, Any]) -> bool:
    if not email_summary.get("enabled", True):
        return False
    if email_summary.get("error"):
        return False
    try:
        failed_count = int(email_summary.get("failed_count") or 0)
    except (TypeError, ValueError):
        failed_count = 1
    return failed_count == 0


def mark_fast_lane_report_delivered(
    client: SupabaseServiceClient,
    package: dict[str, Any],
    email_summary: dict[str, Any],
) -> dict[str, Any]:
    result: dict[str, Any] = {
        "attempted": False,
        "success": False,
        "action": "not_attempted",
        "error": None,
        "session_id": package.get("session_id"),
        "property_id": package.get("property_id"),
        "package_id": package.get("id"),
    }
    if package.get("status") != "ready":
        result["action"] = "skipped_package_not_ready"
        return result
    if not report_ready_notifications_completed(email_summary):
        result["action"] = "skipped_email_not_complete"
        return result

    session_id = str(package.get("session_id") or "")
    property_id = str(package.get("property_id") or "")
    org_id = str(package.get("org_id") or "")
    if not session_id or not property_id or not org_id:
        result["action"] = "skipped_missing_required_ids"
        result["error"] = "package is missing org_id/property_id/session_id"
        return result

    result["attempted"] = True
    try:
        sessions = client.select(
            "sessions",
            {
                "select": "id,org_id,property_id,status,is_sealed,exported_at,first_delivered_at,deleted_at",
                "id": f"eq.{session_id}",
                "org_id": f"eq.{org_id}",
                "property_id": f"eq.{property_id}",
                "deleted_at": "is.null",
                "limit": "1",
            },
        )
        if not sessions:
            result["action"] = "skipped_session_missing"
            return result
        session = sessions[0]
        if session.get("status") != "completed" or not bool(session.get("is_sealed")):
            result["action"] = "skipped_session_not_completed_sealed"
            return result

        delivered_at = safe_iso_now()
        session_updates = {
            "exported_at": session.get("exported_at") or delivered_at,
            "first_delivered_at": session.get("first_delivered_at") or delivered_at,
        }
        session_rows = client.patch(
            "sessions",
            {
                "id": f"eq.{session_id}",
                "org_id": f"eq.{org_id}",
                "property_id": f"eq.{property_id}",
                "status": "eq.completed",
                "is_sealed": "eq.true",
                "deleted_at": "is.null",
            },
            session_updates,
        )
        result["session_rows_updated"] = len(session_rows)
        if not session_rows:
            result["action"] = "skipped_session_update_not_applied"
            return result

        property_rows = client.patch(
            "property_status",
            {
                "property_id": f"eq.{property_id}",
                "org_id": f"eq.{org_id}",
                "status": "eq.pending_export",
                "pending_export_session_id": f"eq.{session_id}",
            },
            {
                "status": "exported",
                "active_session_id": None,
                "draft_session_id": None,
                "pending_export_session_id": None,
                "last_exported_session_id": session_id,
                "owner_user_id": None,
                "owner_device_id": None,
                "heartbeat_at": None,
                "status_reason": REPORT_DELIVERED_STATUS_REASON,
            },
        )
        result["property_status_rows_updated"] = len(property_rows)
        if property_rows:
            result["success"] = True
            result["action"] = "marked_exported"
            result["property_status"] = property_rows[0].get("status")
            return result

        existing_status = client.select(
            "property_status",
            {
                "select": "property_id,org_id,status,pending_export_session_id,last_exported_session_id",
                "property_id": f"eq.{property_id}",
                "org_id": f"eq.{org_id}",
                "limit": "1",
            },
        )
        if existing_status:
            current = existing_status[0]
            if current.get("status") == "exported" and str(current.get("last_exported_session_id") or "") == session_id:
                result["success"] = True
                result["action"] = "already_exported"
                result["property_status"] = "exported"
                return result
            if current.get("status") in {"idle", "pending_export", "exported"}:
                fallback_rows = client.patch(
                    "property_status",
                    {
                        "property_id": f"eq.{property_id}",
                        "org_id": f"eq.{org_id}",
                        "status": f"in.(idle,pending_export,exported)",
                    },
                    {
                        "status": "exported",
                        "active_session_id": None,
                        "draft_session_id": None,
                        "pending_export_session_id": None,
                        "last_exported_session_id": session_id,
                        "owner_user_id": None,
                        "owner_device_id": None,
                        "heartbeat_at": None,
                        "status_reason": f"{REPORT_DELIVERED_STATUS_REASON}:fallback",
                    },
                )
                result["property_status_rows_updated"] = len(fallback_rows)
                if fallback_rows:
                    result["success"] = True
                    result["action"] = "marked_exported_fallback"
                    result["property_status"] = fallback_rows[0].get("status")
                    return result
            result["property_status"] = current.get("status")
            result["pending_export_session_id"] = current.get("pending_export_session_id")
            result["last_exported_session_id"] = current.get("last_exported_session_id")
        result["action"] = "skipped_property_status_not_pending_for_session"
        return result
    except Exception as error:
        result["action"] = "failed"
        result["error"] = str(error)[:2000]
        return result


def path_for_pdf(org_id: str, property_id: str, session_id: str, package_id: str, report_type: str) -> str:
    return (
        f"orgs/{org_id.lower()}/properties/{property_id.lower()}/sessions/{session_id.lower()}"
        f"/packages/{package_id.lower()}/pdfs/{report_type}.pdf"
    )


def expected_zip_path(org_id: str, property_id: str, session_id: str, export_id: str) -> str:
    return (
        f"orgs/{org_id.lower()}/properties/{property_id.lower()}/sessions/{session_id.lower()}"
        f"/exports/stamped-jpg/{export_id.lower()}.zip"
    )


def expected_original_jpg_preview_path(org_id: str, property_id: str, session_id: str, shot_id: str) -> str:
    return (
        f"orgs/{org_id.lower()}/properties/{property_id.lower()}/sessions/{session_id.lower()}"
        f"/previews/original-jpg/{shot_id.lower()}.jpg"
    )


def normalized_selected_shot_ids(args: argparse.Namespace) -> list[str]:
    return sorted(
        {
            str(shot_id).strip().lower()
            for shot_id in (args.stamped_zip_shot_id or [])
            if str(shot_id).strip()
        }
    )


def stamped_zip_cache_key(
    package: dict[str, Any],
    snapshot_row: dict[str, Any],
    selected_shot_ids: list[str] | None = None,
) -> str:
    selected_shot_ids = selected_shot_ids or []
    parts = [
        "stamped_jpg_zip",
        str(package["session_id"]).lower(),
        str(package["snapshot_id"]).lower(),
        MEDIA_PREPARER_VERSION,
        STAMPED_ZIP_EXPORT_VERSION,
        str(snapshot_row.get("raw_session_json_sha256") or ""),
        str(snapshot_row.get("snapshot_payload_sha256") or ""),
    ]
    if selected_shot_ids:
        parts.extend(selected_shot_ids)
        return "stamped-jpg-zip-selected:" + sha256_text("|".join(parts))
    return "stamped-jpg-zip:" + sha256_text("|".join(parts))


def export_filename(validation: dict[str, Any], selected: bool = False) -> str:
    session = validation.get("inputs", {}).get("session", {})
    property_name = session.get("property_name") or "ScoutCapture"
    address = session.get("property_address") or ""
    raw_date = session.get("date_of_service") or report_date(validation)
    safe_bits = [sanitize_filename_part(property_name)]
    if address:
        safe_bits.append(sanitize_filename_part(address.split(",")[0]))
    safe_bits.append("Stamped Photos")
    safe_bits.append(sanitize_filename_part(raw_date.replace("/", "-")))
    return " - ".join(bit for bit in safe_bits if bit) + ".zip"


def sanitize_filename_part(value: Any) -> str:
    raw = str(value or "").strip()
    cleaned = "".join("_" if ch in '/\\:*?"<>|' or ord(ch) < 32 else ch for ch in raw)
    return " ".join(cleaned.split()) or "Export"


def package_is_allowlisted(package: dict[str, Any], args: argparse.Namespace) -> bool:
    if getattr(args, "allow_production_queued_exports", False):
        return True
    session_id = str(package.get("session_id") or "").lower()
    org_id = str(package.get("org_id") or "").lower()
    property_id = str(package.get("property_id") or "").lower()
    return session_id in allowed_session_ids(args) or (org_id, property_id) in allowed_org_properties(args)


def get_or_create_package(
    client: SupabaseServiceClient,
    validation: dict[str, Any],
    snapshot_row: dict[str, Any],
    attempt_started_at: str,
    reviewed_package_manifest: dict[str, Any] | None = None,
) -> tuple[dict[str, Any], str]:
    session = validation["inputs"]["session"]
    package_session_type = session_type(validation)
    full_documentation_mode = (
        str(session.get("full_documentation_mode") or "complete_capture")
        if package_session_type == "full_documentation" else None
    )
    snapshot_id = str(snapshot_row["id"])
    validation_snapshot_id = str(validation["source_snapshot_id"])
    if validation_snapshot_id.lower() != snapshot_id.lower():
        raise WorkerError(
            f"ReportInput snapshot mismatch: validation={validation_snapshot_id}, snapshot={snapshot_id}."
        )
    session_id = str(snapshot_row["session_id"])
    org_id = str(snapshot_row["org_id"])
    property_id = str(snapshot_row["property_id"])
    if any(str(session.get(key) or "").lower() != str(snapshot_row.get(key) or "").lower()
           for key in ("session_id", "org_id", "property_id")):
        raise WorkerError("ReportInput identity does not match the sealed source snapshot.")
    actor = validation_actor(validation)
    idempotency_key = (
        f"reviewed-pdf-package:{reviewed_package_manifest['reviewed_report_request_id']}"
        if reviewed_package_manifest else f"pdf-package:{snapshot_id}:{RENDERER_VERSION}"
    )
    if reviewed_package_manifest and reviewed_package_manifest.get("content_package_id"):
        idempotency_key += f":content:{reviewed_package_manifest['content_package_id']}"
    existing = client.select(
        "report_packages",
        {
            "select": "*",
            "idempotency_key": f"eq.{idempotency_key}",
            "deleted_at": "is.null",
            "limit": "1",
        },
    )
    if existing:
        package = existing[0]
        if reviewed_package_manifest and (
            package.get("snapshot_id") != snapshot_id
            or package.get("org_id") != org_id
            or package.get("property_id") != property_id
        ):
            raise WorkerError("Reviewed package identity does not match its source snapshot.")
        if package.get("status") == "ready":
            return package, "already_ready"
        rows = client.patch(
            "report_packages",
            {"id": f"eq.{package['id']}"},
            {
                "status": "generating",
                "started_at": attempt_started_at,
                "locked_at": attempt_started_at,
                "locked_by": "manual-local-dev-worker",
                "attempt_count": int(package.get("attempt_count") or 0) + 1,
                "last_error": None,
            },
        )
        return rows[0] if rows else package, "reused"

    row = {
        "org_id": org_id,
        "property_id": property_id,
        "session_id": session_id,
        "snapshot_id": snapshot_id,
        "status": "generating",
        "generation_trigger": "regenerated" if reviewed_package_manifest else "session_completed",
        "idempotency_key": idempotency_key,
        "session_completed_at": session.get("ended_at_utc") or session.get("started_at_utc"),
        "started_at": attempt_started_at,
        "attempt_count": 1,
        "locked_at": attempt_started_at,
        "locked_by": "manual-local-dev-worker",
        "renderer_version": RENDERER_VERSION,
        "report_contract_version": REPORT_CONTRACT_VERSION,
        "media_preparer_version": MEDIA_PREPARER_VERSION,
        "manifest": {
            "worker": "web-contract/report-production/report_worker_cli.py",
            **(reviewed_package_manifest or {}),
            "sessionType": package_session_type,
            "session_type": package_session_type,
            "fullDocumentationMode": full_documentation_mode,
            "full_documentation_mode": full_documentation_mode,
            "actor": actor,
            "actor_user_id": actor.get("user_id"),
            "actor_email": actor.get("email"),
        },
    }
    return client.insert("report_packages", row), "created"


def snapshot_metadata(client: SupabaseServiceClient, snapshot_id: str) -> dict[str, Any]:
    rows = client.select(
        "session_snapshots",
        {
            "select": "id,org_id,property_id,session_id,snapshot_kind,session_status,is_sealed,raw_session_json_sha256,snapshot_payload_sha256,payload_storage_bucket,payload_storage_path,created_at,deleted_at",
            "id": f"eq.{snapshot_id}",
            "snapshot_kind": "eq.completed",
            "session_status": "eq.completed",
            "is_sealed": "eq.true",
            "deleted_at": "is.null",
            "limit": "1",
        },
    )
    if not rows:
        raise WorkerError(f"Snapshot metadata not found for {snapshot_id}.")
    return rows[0]



def load_org_report_logo(client: SupabaseServiceClient, org_id: str, output_dir: pathlib.Path) -> pathlib.Path | None:
    """Fetch the optional private logo for this org; never block report generation."""
    try:
        rows = client.select("org_report_branding", {
            "select": "logo_path", "org_id": f"eq.{org_id}", "limit": "1",
        })
        if not rows:
            return None
        path = str(rows[0].get("logo_path") or "")
        parts = path.split("/")
        if (len(parts) != 4 or parts[:3] != ["orgs", org_id, "logos"] or
                not parts[3].endswith(".png")):
            raise WorkerError("Organization report logo path is invalid.")
        uuid.UUID(parts[3][:-4])
        image = client.download_object(BRANDING_BUCKET, path)
        if len(image) > 2_000_000 or not image.startswith(b"\x89PNG\r\n\x1a\n"):
            raise WorkerError("Organization report logo file is invalid.")
        output_dir.mkdir(parents=True, exist_ok=True)
        local = output_dir / "org_report_logo.png"
        local.write_bytes(image)
        return local
    except Exception as error:
        print(f"Report branding unavailable for organization {org_id}; using SCOUT logo ({type(error).__name__}).", file=sys.stderr)
        return None


def upsert_file_row(
    client: SupabaseServiceClient,
    package: dict[str, Any],
    report_type: str,
    filename: str,
    pdf_path: pathlib.Path,
    pdf_sha256: str,
    page_count: int,
) -> dict[str, Any]:
    storage_path = path_for_pdf(
        package["org_id"],
        package["property_id"],
        package["session_id"],
        package["id"],
        report_type,
    )
    existing = client.select(
        "report_package_files",
        {
            "select": "*",
            "package_id": f"eq.{package['id']}",
            "report_type": f"eq.{report_type}",
            "deleted_at": "is.null",
            "limit": "1",
        },
    )
    row = {
        "package_id": package["id"],
        "org_id": package["org_id"],
        "property_id": package["property_id"],
        "session_id": package["session_id"],
        "snapshot_id": package["snapshot_id"],
        "report_type": report_type,
        "storage_bucket": DELIVERABLES_BUCKET,
        "storage_path": storage_path,
        "filename": filename,
        "mime_type": "application/pdf",
        "byte_size": pdf_path.stat().st_size,
        "sha256": pdf_sha256,
        "page_count": page_count,
        "storage_deleted_at": None,
        "deleted_at": None,
    }
    if existing:
        rows = client.patch("report_package_files", {"id": f"eq.{existing[0]['id']}"}, row)
        return rows[0]
    return client.insert("report_package_files", row)


def transient_upload_error(error: BaseException) -> bool:
    if isinstance(error, (TimeoutError, urllib.error.URLError, ConnectionError)):
        return True
    if isinstance(error, WorkerError):
        message = str(error).lower()
        return any(
            token in message
            for token in (
                " timed out",
                "timeout",
                "temporarily unavailable",
                "connection reset",
                "connection aborted",
                "502 ",
                "503 ",
                "504 ",
            )
        )
    return False


def upload_pdf_with_retry(
    client: SupabaseServiceClient,
    bucket: str,
    storage_path: str,
    pdf_path: pathlib.Path,
    mime_type: str = "application/pdf",
    attempts: int = PDF_UPLOAD_RETRY_ATTEMPTS,
    sleep_func: Any = time.sleep,
) -> None:
    attempts = max(1, int(attempts or 1))
    if client.object_exists(bucket, storage_path):
        if hashlib.sha256(client.download_object(bucket, storage_path)).hexdigest() == sha256_file(pdf_path):
            return
        raise WorkerError(f"Refusing to overwrite an existing PDF: {storage_path}")
    last_error: BaseException | None = None
    for attempt in range(1, attempts + 1):
        try:
            client.upload_object(bucket, storage_path, pdf_path, mime_type, upsert=False)
            if attempt > 1:
                print(
                    stable_json(
                        {
                            "upload": "retry_succeeded",
                            "bucket": bucket,
                            "path": storage_path,
                            "attempt": attempt,
                            "attempts": attempts,
                        },
                        False,
                    ).strip(),
                    file=sys.stderr,
                )
            return
        except Exception as error:
            last_error = error
            if attempt >= attempts or not transient_upload_error(error):
                break
            delay = min(PDF_UPLOAD_RETRY_MAX_DELAY_SECONDS, PDF_UPLOAD_RETRY_BASE_DELAY_SECONDS * (2 ** (attempt - 1)))
            print(
                stable_json(
                    {
                        "upload": "retrying",
                        "bucket": bucket,
                        "path": storage_path,
                        "attempt": attempt,
                        "attempts": attempts,
                        "delay_seconds": delay,
                        "error": str(error)[:300],
                    },
                    False,
                ).strip(),
                file=sys.stderr,
            )
            sleep_func(delay)
    raise WorkerError(f"PDF upload failed after {attempts} attempts: {last_error}") from last_error


def report_file_storage_is_valid(client: SupabaseServiceClient, file_row: dict[str, Any]) -> bool:
    required = ["org_id", "property_id", "session_id", "package_id", "report_type", "storage_bucket", "storage_path"]
    if any(not trim(file_row.get(key)) for key in required):
        return False
    expected_path = path_for_pdf(
        str(file_row["org_id"]),
        str(file_row["property_id"]),
        str(file_row["session_id"]),
        str(file_row["package_id"]),
        str(file_row["report_type"]),
    )
    if file_row.get("storage_bucket") != DELIVERABLES_BUCKET or file_row.get("storage_path") != expected_path:
        return False
    return client.object_exists(file_row["storage_bucket"], file_row["storage_path"])


def select_ready_package(client: SupabaseServiceClient, package_id: str) -> dict[str, Any]:
    rows = client.select(
        "report_packages",
        {
            "select": "*",
            "id": f"eq.{package_id}",
            "status": "eq.ready",
            "deleted_at": "is.null",
            "limit": "1",
        },
    )
    if not rows:
        raise WorkerError(f"Ready report package not found: {package_id}.")
    return rows[0]


def reusable_temporary_export(client: SupabaseServiceClient, cache_key: str) -> dict[str, Any] | None:
    rows = client.select(
        "temporary_exports",
        {
            "select": "*",
            "cache_key": f"eq.{cache_key}",
            "artifact_type": "eq.stamped_jpg_zip",
            "status": "eq.ready",
            "expires_at": f"gt.{safe_iso_now()}",
            "deleted_at": "is.null",
            "order": "requested_at.desc",
            "limit": "1",
        },
    )
    return rows[0] if rows else None


def create_temporary_export(
    client: SupabaseServiceClient,
    package: dict[str, Any],
    cache_key: str,
    requested_by: str | None,
) -> dict[str, Any]:
    existing = client.select(
        "temporary_exports",
        {
            "select": "*",
            "cache_key": f"eq.{cache_key}",
            "status": "in.(queued,generating)",
            "deleted_at": "is.null",
            "order": "requested_at.desc",
            "limit": "1",
        },
    )
    now = safe_iso_now()
    if existing:
        rows = client.patch(
            "temporary_exports",
            {"id": f"eq.{existing[0]['id']}"},
            {
                "status": "generating",
                "attempt_count": int(existing[0].get("attempt_count") or 0) + 1,
                "locked_at": now,
                "locked_by": "manual-remote-validation-worker",
                "last_error": None,
                "requested_by": requested_by,
            },
        )
        return rows[0] if rows else existing[0]

    return client.insert(
        "temporary_exports",
        {
            "org_id": package["org_id"],
            "property_id": package["property_id"],
            "session_id": package["session_id"],
            "snapshot_id": package["snapshot_id"],
            "artifact_type": "stamped_jpg_zip",
            "status": "generating",
            "cache_key": cache_key,
            "requested_by": requested_by,
            "storage_bucket": DELIVERABLES_BUCKET,
            "mime_type": "application/zip",
            "attempt_count": 1,
            "locked_at": now,
            "locked_by": "manual-remote-validation-worker",
        },
    )


def claim_temporary_export(
    client: SupabaseServiceClient,
    export_row: dict[str, Any],
) -> dict[str, Any] | None:
    now = safe_iso_now()
    rows = client.patch(
        "temporary_exports",
        {"id": f"eq.{export_row['id']}", "status": "eq.queued"},
        {
            "status": "generating",
            "attempt_count": int(export_row.get("attempt_count") or 0) + 1,
            "locked_at": now,
            "locked_by": "stamped-zip-poll-worker",
            "last_error": None,
        },
    )
    return rows[0] if rows else None


def zip_prepared_current_media(
    prepared_media_path: pathlib.Path,
    zip_path: pathlib.Path,
    selected_shot_ids: list[str] | None = None,
) -> tuple[list[str], int]:
    prepared = read_json(prepared_media_path)
    if prepared.get("errors"):
        raise WorkerError(f"Media preparation errors: {prepared.get('errors')}")
    selected = set(selected_shot_ids or [])
    items = [item for item in prepared.get("items", []) if item.get("role") == "current"]
    if selected:
        items = [item for item in items if str(item.get("shot_id") or "").lower() in selected]
    if not items:
        raise WorkerError("No selected current prepared stamped JPG files were produced for ZIP export.")
    zip_path.parent.mkdir(parents=True, exist_ok=True)
    used: set[str] = set()
    names: list[str] = []
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for item in sorted(items, key=lambda row: (str(row.get("prepared_media_filename") or "").lower(), str(row.get("shot_id") or ""))):
            source = pathlib.Path(item["temporary_prepared_path"])
            if not source.exists():
                raise WorkerError(f"Prepared stamped JPEG missing: {source}")
            name = str(item.get("prepared_media_filename") or source.name)
            lower = name.lower()
            if lower in used:
                stem = pathlib.PurePosixPath(name).stem
                suffix = pathlib.PurePosixPath(name).suffix or ".jpg"
                index = 2
                while f"{stem}_{index}{suffix}".lower() in used:
                    index += 1
                name = f"{stem}_{index}{suffix}"
                lower = name.lower()
            used.add(lower)
            archive.write(source, arcname=name)
            names.append(name)
    return names, zip_path.stat().st_size


def build_stamped_zip_export(
    args: argparse.Namespace,
    client: SupabaseServiceClient,
    repo: pathlib.Path,
    package: dict[str, Any],
    selected_shot_ids: list[str] | None = None,
    export: dict[str, Any] | None = None,
) -> dict[str, Any]:
    if not package_is_allowlisted(package, args):
        raise WorkerError("--stamped-zip-package-id package must be explicitly allowlisted by session or org/property.")

    snapshot_row = snapshot_metadata(client, package["snapshot_id"])
    selected_shot_ids = selected_shot_ids or []
    cache_key = stamped_zip_cache_key(package, snapshot_row, selected_shot_ids)
    if export is None:
        reusable = reusable_temporary_export(client, cache_key)
        if reusable:
            result = {
                "ok": True,
                "action": "reused",
                "package_id": package["id"],
                "export_id": reusable["id"],
                "status": reusable["status"],
                "cache_key": cache_key,
                "storage_bucket": reusable.get("storage_bucket"),
                "storage_path": reusable.get("storage_path"),
                "filename": reusable.get("filename"),
                "expires_at": reusable.get("expires_at"),
                "byte_size": reusable.get("byte_size"),
                "zip_entries": [],
            }
            print(stable_json(result, args.pretty))
            return result
        export = create_temporary_export(client, package, cache_key, args.requested_by_user_id)
        action = "created"
    else:
        action = "processed"
        if str(export.get("cache_key") or "") != cache_key:
            client.patch(
                "temporary_exports",
                {"id": f"eq.{export['id']}"},
                {
                    "status": "failed",
                    "locked_at": None,
                    "locked_by": None,
                    "last_error": "Queued stamped ZIP cache key did not match package snapshot metadata.",
                },
            )
            raise WorkerError(f"Queued stamped ZIP cache key mismatch for export {export['id']}.")
        if export.get("status") not in {"generating", "queued"}:
            raise WorkerError(f"Queued stamped ZIP export {export['id']} is not processable.")

    try:
        output_root = pathlib.Path(args.output_dir).resolve() / str(package["session_id"]).lower() / "stamped_zip"
        validation_path = output_root / "report_input_validation.json"
        media_dir = output_root / "prepared_media"
        zip_dir = output_root / "zip"
        output_root.mkdir(parents=True, exist_ok=True)
        env = dict(os.environ)

        run_step(
            [
                sys.executable,
                str(repo / "web-contract" / "report-input" / "report_input_phase1.py"),
                "--session-id",
                package["session_id"],
                "--snapshot-id",
                package["snapshot_id"],
                "--output",
                str(validation_path),
                "--pretty",
            ],
            repo,
            env,
        )
        validation = read_json(validation_path)
        if not validation.get("renderable_remotely"):
            raise WorkerError(f"ReportInput is not renderable remotely: {validation.get('gaps')}")
        if validation.get("media", {}).get("missing_count") != 0:
            raise WorkerError("ReportInput has missing remote media; refusing ZIP export.")

        run_step(
            [
                sys.executable,
                str(repo / "web-contract" / "report-media" / "report_media_phase2a.py"),
                "--validation-json",
                str(validation_path),
                "--output-dir",
                str(media_dir),
                "--pretty",
            ],
            repo,
            env,
        )
        prepared_media_path = media_dir / "prepared_report_media.json"
        filename = export_filename(validation, selected=bool(selected_shot_ids))
        zip_path = zip_dir / filename
        zip_entries, byte_size = zip_prepared_current_media(
            prepared_media_path,
            zip_path,
            selected_shot_ids,
        )
        zip_sha = sha256_file(zip_path)
        storage_path = expected_zip_path(package["org_id"], package["property_id"], package["session_id"], export["id"])
        client.upload_object(DELIVERABLES_BUCKET, storage_path, zip_path, "application/zip")
        expires_at = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=48)).isoformat().replace("+00:00", "Z")
        rows = client.patch(
            "temporary_exports",
            {"id": f"eq.{export['id']}"},
            {
                "status": "ready",
                "expires_at": expires_at,
                "storage_bucket": DELIVERABLES_BUCKET,
                "storage_path": storage_path,
                "filename": filename,
                "mime_type": "application/zip",
                "byte_size": byte_size,
                "sha256": zip_sha,
                "locked_at": None,
                "locked_by": None,
                "last_error": None,
            },
        )
        export = rows[0] if rows else export
    except Exception as error:
        client.patch(
            "temporary_exports",
            {"id": f"eq.{export['id']}"},
            {"status": "failed", "locked_at": None, "locked_by": None, "last_error": str(error)[:2000]},
        )
        raise

    result = {
        "ok": True,
        "action": action,
        "package_id": package["id"],
        "export_id": export["id"],
        "status": export.get("status"),
        "cache_key": cache_key,
        "storage_bucket": export.get("storage_bucket"),
        "storage_path": export.get("storage_path"),
        "filename": export.get("filename"),
        "expires_at": export.get("expires_at"),
        "byte_size": export.get("byte_size"),
        "sha256": export.get("sha256"),
        "selected_shot_ids": selected_shot_ids,
        "zip_entries": zip_entries,
        "local_zip_path": str(zip_path),
    }
    print(stable_json(result, args.pretty))
    return result


def generate_stamped_zip_export(
    args: argparse.Namespace,
    client: SupabaseServiceClient,
    repo: pathlib.Path,
) -> dict[str, Any]:
    package = select_ready_package(client, args.stamped_zip_package_id)
    selected_shot_ids = normalized_selected_shot_ids(args)
    return build_stamped_zip_export(args, client, repo, package, selected_shot_ids)


def discover_queued_stamped_exports(client: SupabaseServiceClient, limit: int) -> list[dict[str, Any]]:
    return client.select(
        "temporary_exports",
        {
            "select": "*",
            "artifact_type": "eq.stamped_jpg_zip",
            "status": "eq.queued",
            "deleted_at": "is.null",
            "order": "requested_at.asc",
            "limit": str(max(1, limit)),
        },
    )


def temporary_export_is_allowlisted(export_row: dict[str, Any], args: argparse.Namespace) -> bool:
    if getattr(args, "allow_production_queued_exports", False):
        return True
    session_id = str(export_row.get("session_id") or "").lower()
    org_id = str(export_row.get("org_id") or "").lower()
    property_id = str(export_row.get("property_id") or "").lower()
    return session_id in allowed_session_ids(args) or (org_id, property_id) in allowed_org_properties(args)


def package_for_temporary_export(
    client: SupabaseServiceClient,
    export_row: dict[str, Any],
) -> dict[str, Any] | None:
    rows = client.select(
        "report_packages",
        {
            "select": "*",
            "org_id": f"eq.{export_row['org_id']}",
            "property_id": f"eq.{export_row['property_id']}",
            "session_id": f"eq.{export_row['session_id']}",
            "snapshot_id": f"eq.{export_row['snapshot_id']}",
            "status": "eq.ready",
            "deleted_at": "is.null",
            "order": "completed_at.desc",
            "limit": "1",
        },
    )
    return rows[0] if rows else None


def run_stamped_zip_poll_once(
    args: argparse.Namespace,
    client: SupabaseServiceClient,
    repo: pathlib.Path,
) -> dict[str, Any]:
    if not allowed_session_ids(args) and not allowed_org_properties(args) and not getattr(args, "allow_production_queued_exports", False):
        raise WorkerError("--stamped-zip-poll-once requires at least one --allow-session-id or --allow-org-property.")

    discovered = discover_queued_stamped_exports(client, args.stamped_zip_limit)
    summary: dict[str, Any] = {
        "ok": True,
        "mode": "stamped-zip-poll-once",
        "dry_run": bool(args.stamped_zip_poll_dry_run),
        "environment": client.environment,
        "local_dev_only": client.environment == "local-dev",
        "production_writes_made": False,
        "remote_validation_writes_made": client.environment == "remote-validation",
        "discovered_count": len(discovered),
        "processed": [],
        "skipped": [],
        "would_process": [],
        "email_notification_retry": None,
    }

    for export_row in discovered:
        base_log = {
            "export_id": export_row.get("id"),
            "session_id": export_row.get("session_id"),
            "snapshot_id": export_row.get("snapshot_id"),
            "org_id": export_row.get("org_id"),
            "property_id": export_row.get("property_id"),
        }
        if not temporary_export_is_allowlisted(export_row, args):
            summary["skipped"].append({**base_log, "reason": "not_allowlisted"})
            continue
        if str(export_row.get("cache_key") or "").startswith("stamped-jpg-zip-selected:"):
            summary["skipped"].append({**base_log, "reason": "selected_export_queue_not_supported"})
            continue
        package = package_for_temporary_export(client, export_row)
        if not package:
            summary["skipped"].append({**base_log, "reason": "ready_package_not_found"})
            continue
        if args.stamped_zip_poll_dry_run:
            summary["would_process"].append({**base_log, "package_id": package["id"]})
            continue
        claimed = claim_temporary_export(client, export_row)
        if not claimed:
            summary["skipped"].append({**base_log, "reason": "already_claimed"})
            continue
        result = build_stamped_zip_export(args, client, repo, package, [], claimed)
        summary["processed"].append(
            {
                **base_log,
                "package_id": package["id"],
                "export_id": result["export_id"],
                "status": result["status"],
                "filename": result.get("filename"),
                "zip_entry_count": len(result.get("zip_entries") or []),
            }
        )

    output_path = pathlib.Path(args.output_dir).resolve() / "stamped_zip_poll_once_summary.json"
    write_json(output_path, summary, args.pretty)
    summary["summary_path"] = str(output_path)
    print(stable_json(summary, True))
    return summary


def retention_candidates(client: SupabaseServiceClient, property_id: str) -> list[dict[str, Any]]:
    rows = client.select(
        "report_packages",
        {
            "select": "id,property_id,session_id,status,session_completed_at,completed_at,storage_pruned_at",
            "property_id": f"eq.{property_id}",
            "status": "eq.ready",
            "deleted_at": "is.null",
            "order": "session_completed_at.desc,completed_at.desc",
        },
    )
    return rows[2:]


def apply_retention(client: SupabaseServiceClient, candidates: list[dict[str, Any]], mode: str) -> list[dict[str, Any]]:
    if mode != "dry-run":
        raise WorkerError("Historical report PDF retention is disabled; existing packages must be preserved.")
    return [{"package_id": package["id"], "mode": mode, "action": "preserved"}
            for package in candidates]


def allowed_session_ids(args: argparse.Namespace) -> set[str]:
    return {item.lower() for item in args.allow_session_id}


def allowed_org_ids(args: argparse.Namespace) -> set[str]:
    return {item.strip().lower() for item in args.allow_org_id if item.strip()}


def allowed_org_properties(args: argparse.Namespace) -> set[tuple[str, str]]:
    allowed: set[tuple[str, str]] = set()
    for item in args.allow_org_property:
        if ":" not in item:
            raise WorkerError("--allow-org-property must be formatted as ORG_ID:PROPERTY_ID.")
        org_id, property_id = item.split(":", 1)
        org_id = org_id.strip().lower()
        property_id = property_id.strip().lower()
        if not org_id or not property_id:
            raise WorkerError("--allow-org-property must include both org and property IDs.")
        allowed.add((org_id, property_id))
    return allowed


def snapshot_is_allowlisted(
    snapshot: dict[str, Any],
    allowed_sessions: set[str],
    allowed_orgs: set[str],
    allowed_pairs: set[tuple[str, str]],
) -> bool:
    if not allowed_sessions and not allowed_orgs and not allowed_pairs:
        return True
    session_id = str(snapshot.get("session_id") or "").lower()
    org_id = str(snapshot.get("org_id") or "").lower()
    property_id = str(snapshot.get("property_id") or "").lower()
    return session_id in allowed_sessions or org_id in allowed_orgs or (org_id, property_id) in allowed_pairs


def ready_package_exists(client: SupabaseServiceClient, snapshot_id: str) -> bool:
    packages = client.select(
        "report_packages",
        {
            "select": "id",
            "snapshot_id": f"eq.{snapshot_id}",
            "idempotency_key": "not.like.reviewed-pdf-package:*",
            "status": "eq.ready",
            "deleted_at": "is.null",
            "order": "completed_at.desc",
            "limit": "5",
        },
    )
    for package in packages:
        files = client.select(
            "report_package_files",
            {
                "select": "id,org_id,property_id,session_id,package_id,report_type,storage_bucket,storage_path,mime_type,storage_deleted_at,deleted_at",
                "package_id": f"eq.{package['id']}",
                "mime_type": "eq.application/pdf",
                "storage_deleted_at": "is.null",
                "deleted_at": "is.null",
                "limit": "10",
            },
        )
        if not files:
            continue
        if all(report_file_storage_is_valid(client, file_row) for file_row in files):
            return True
    return False


def extension_for_storage_path(path: str) -> str:
    return pathlib.PurePosixPath(str(path or "")).suffix.lower().lstrip(".")


def shot_is_heic(row: dict[str, Any]) -> bool:
    return extension_for_storage_path(str(row.get("storage_path") or "")) in {"heic", "heif"}


def decode_preview_image(source_bytes: bytes, source_name: str) -> Any:
    try:
        from PIL import Image, ImageOps
        import pillow_heif

        pillow_heif.register_heif_opener()
    except Exception as error:
        raise WorkerError(f"HEIC preview generation requires Pillow and pillow-heif: {error}") from error

    try:
        image = Image.open(io.BytesIO(source_bytes))
        image.load()
    except Exception as error:
        raise WorkerError(f"Could not decode HEIC original for preview {source_name}: {error}") from error
    return ImageOps.exif_transpose(image).convert("RGB")


def save_preview_jpg(source_bytes: bytes, source_name: str, output_path: pathlib.Path, max_long_edge: int) -> dict[str, Any]:
    from PIL import Image

    image = decode_preview_image(source_bytes, source_name)
    source_width, source_height = image.size
    long_edge = max(source_width, source_height)
    if long_edge > max_long_edge > 0:
        scale = max_long_edge / long_edge
        image = image.resize(
            (max(1, round(source_width * scale)), max(1, round(source_height * scale))),
            Image.Resampling.LANCZOS,
        )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(output_path, "JPEG", quality=84, optimize=True, progressive=True)
    data = output_path.read_bytes()
    return {
        "source_width": source_width,
        "source_height": source_height,
        "preview_width": image.size[0],
        "preview_height": image.size[1],
        "byte_size": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "magic_hex": data[:3].hex(),
    }


def select_session_for_preview(client: SupabaseServiceClient, session_id: str) -> dict[str, Any]:
    rows = client.select(
        "sessions",
        {
            "select": "id,org_id,property_id,status,deleted_at",
            "id": f"eq.{session_id}",
            "deleted_at": "is.null",
            "limit": "1",
        },
    )
    if not rows:
        raise WorkerError(f"Session not found for HEIC preview generation: {session_id}")
    return rows[0]


def select_shots_for_preview(client: SupabaseServiceClient, session: dict[str, Any]) -> list[dict[str, Any]]:
    return client.select(
        "shots",
        {
            "select": "id,org_id,property_id,session_id,storage_bucket,storage_path,byte_size,upload_state,deleted_at",
            "org_id": f"eq.{session['org_id']}",
            "session_id": f"eq.{session['id']}",
            "storage_bucket": "eq.scoutcapture-originals",
            "upload_state": "eq.uploaded",
            "deleted_at": "is.null",
            "order": "position.asc,captured_at.asc",
        },
    )


def run_heic_preview_generation(
    args: argparse.Namespace,
    client: SupabaseServiceClient,
) -> dict[str, Any]:
    requested_sessions = sorted({str(item).strip().lower() for item in args.heic_preview_session_id if str(item).strip()})
    if not requested_sessions:
        raise WorkerError("--heic-preview-session-id is required for HEIC preview generation.")

    output_root = pathlib.Path(args.output_dir).resolve() / "heic_previews"
    output_root.mkdir(parents=True, exist_ok=True)
    summary: dict[str, Any] = {
        "ok": True,
        "mode": "heic-preview-session",
        "environment": client.environment,
        "local_dev_only": client.environment == "local-dev",
        "production_writes_made": False,
        "remote_validation_writes_made": client.environment == "remote-validation",
        "preview_version": ORIGINAL_JPG_PREVIEW_VERSION,
        "storage_bucket": DELIVERABLES_BUCKET,
        "max_long_edge": args.heic_preview_max_long_edge,
        "sessions": [],
        "errors": [],
    }

    for session_id in requested_sessions:
        if session_id not in allowed_session_ids(args):
            raise WorkerError("--heic-preview-session-id must be explicitly included in --allow-session-id.")
        session = select_session_for_preview(client, session_id)
        session_allowlist_row = {
            "session_id": session["id"],
            "org_id": session["org_id"],
            "property_id": session["property_id"],
        }
        if not package_is_allowlisted(session_allowlist_row, args):
            raise WorkerError("HEIC preview session must be explicitly allowlisted by session or org/property.")

        rows = select_shots_for_preview(client, session)
        session_summary: dict[str, Any] = {
            "session_id": session_id,
            "org_id": session["org_id"],
            "property_id": session["property_id"],
            "total_originals": len(rows),
            "heic_originals": 0,
            "browser_previewable_originals": 0,
            "generated": 0,
            "existing": 0,
            "skipped_non_heic": 0,
            "failed": 0,
            "previews": [],
        }
        for row in rows:
            ext = extension_for_storage_path(str(row.get("storage_path") or ""))
            if ext in {"jpg", "jpeg", "png"}:
                session_summary["browser_previewable_originals"] += 1
                session_summary["skipped_non_heic"] += 1
                continue
            if not shot_is_heic(row):
                session_summary["skipped_non_heic"] += 1
                continue
            session_summary["heic_originals"] += 1
            preview_path = expected_original_jpg_preview_path(session["org_id"], session["property_id"], row["session_id"], row["id"])
            preview_entry = {
                "shot_id": row["id"],
                "source_storage_bucket": row["storage_bucket"],
                "source_storage_path": row["storage_path"],
                "preview_storage_bucket": DELIVERABLES_BUCKET,
                "preview_storage_path": preview_path,
            }
            try:
                if client.object_exists(DELIVERABLES_BUCKET, preview_path):
                    session_summary["existing"] += 1
                    preview_entry["action"] = "existing"
                else:
                    source_bytes = client.download_object(row["storage_bucket"], row["storage_path"])
                    local_path = output_root / session_id / f"{str(row['id']).lower()}.jpg"
                    preview_meta = save_preview_jpg(
                        source_bytes,
                        pathlib.PurePosixPath(row["storage_path"]).name,
                        local_path,
                        args.heic_preview_max_long_edge,
                    )
                    if preview_meta["magic_hex"] != "ffd8ff":
                        raise WorkerError(f"Preview JPEG magic mismatch for {row['id']}: {preview_meta['magic_hex']}")
                    client.upload_object(DELIVERABLES_BUCKET, preview_path, local_path, "image/jpeg")
                    session_summary["generated"] += 1
                    preview_entry.update({"action": "generated", **preview_meta, "local_path": str(local_path)})
            except Exception as error:
                session_summary["failed"] += 1
                preview_entry["action"] = "failed"
                preview_entry["error"] = str(error)
                summary["errors"].append({"session_id": session_id, "shot_id": row.get("id"), "error": str(error)})
            session_summary["previews"].append(preview_entry)
        summary["sessions"].append(session_summary)

    output_path = output_root / "heic_preview_summary.json"
    write_json(output_path, summary, args.pretty)
    summary["summary_path"] = str(output_path)
    print(stable_json(summary, True))
    return summary


def discover_poll_snapshots(client: SupabaseServiceClient) -> list[dict[str, Any]]:
    return client.select(
        "session_snapshots",
        {
            "select": "id,org_id,property_id,session_id,snapshot_kind,session_status,is_sealed,created_at",
            "snapshot_kind": "eq.completed",
            "session_status": "eq.completed",
            "is_sealed": "eq.true",
            "deleted_at": "is.null",
            "order": "created_at.asc",
        },
    )


def snapshot_sort_key(snapshot: dict[str, Any]) -> tuple[str, str]:
    return (
        str(snapshot.get("created_at") or ""),
        str(snapshot.get("id") or ""),
    )


def latest_snapshots_per_session(
    snapshots: list[dict[str, Any]]
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    latest_by_session: dict[str, dict[str, Any]] = {}
    superseded: list[dict[str, Any]] = []

    for snapshot in snapshots:
        session_id = str(snapshot.get("session_id") or "")
        if not session_id:
            superseded.append(snapshot)
            continue

        current = latest_by_session.get(session_id)
        if current is None:
            latest_by_session[session_id] = snapshot
            continue

        if snapshot_sort_key(snapshot) > snapshot_sort_key(current):
            superseded.append(current)
            latest_by_session[session_id] = snapshot
        else:
            superseded.append(snapshot)

    latest = sorted(latest_by_session.values(), key=snapshot_sort_key)
    superseded = sorted(superseded, key=snapshot_sort_key)
    return latest, superseded


def generating_organization_name(client: SupabaseServiceClient, org_id: str, fallback: str | None = None) -> str:
    captured_name = trim(fallback)
    try:
        rows = client.select('orgs', {'select': 'name', 'id': f'eq.{org_id}', 'deleted_at': 'is.null', 'limit': '1'})
    except Exception:
        if not captured_name:
            raise
        rows = []
    name = trim(rows[0].get('name')) if rows else None
    if name or captured_name:
        return name or captured_name
    raise WorkerError('Generating organization name is unavailable.')

def validate_report_input(
    repo: pathlib.Path, env: dict[str, str], session_id: str,
    snapshot_id: str | None, output_path: pathlib.Path, flags: list[str],
) -> dict[str, Any]:
    command = [
        sys.executable, str(repo / "web-contract" / "report-input" / "report_input_phase1.py"),
        "--session-id", session_id, "--output", str(output_path), "--pretty",
    ]
    if snapshot_id:
        command.extend(["--snapshot-id", snapshot_id])
    run_step([*command, *flags], repo, env)
    validation = read_json(output_path)
    if not validation.get("renderable_remotely"):
        raise WorkerError(f"ReportInput is not renderable remotely: {validation.get('gaps')}")
    if validation.get("media", {}).get("missing_count") != 0:
        raise WorkerError("ReportInput has missing remote media; refusing to continue.")
    return validation


def verify_current_review_state(client: SupabaseServiceClient, request: dict[str, Any]) -> None:
    state = client.rpc("current_reviewed_report_state", {
        "p_org_id": request["org_id"], "p_property_id": request["property_id"],
    })
    if (
        not isinstance(state, dict)
        or state.get("package_id") != request["source_package_id"]
        or state.get("state_hash") != request["current_state_hash"]
    ):
        raise WorkerError("The current property report changed. Refresh the property and request a new copy.")


def apply_current_property_review(validation: dict[str, Any], request: dict[str, Any]) -> None:
    expected = {row["observation_id"].lower(): row["status"] for row in request["current_issue_states"]}
    inputs = validation["inputs"]
    current = {str(shot["issue_id"]).lower(): shot for shot in inputs.get("punchlist_shots") or [] if shot.get("issue_id")}
    if not expected or expected.keys() != current.keys() or set(expected.values()) - {"active", "pending_review", "resolved"}:
        raise WorkerError("Current property issues do not match the latest sealed report photos.")

    provenance = validation.setdefault("source_provenance", {})
    source_sessions = {row["snapshot_id"]: row["session_id"] for row in provenance["source_snapshots"]}
    decisions = {
        (row["observation_id"].lower(), row["shot_id"].lower()): row
        for row in request["review_outcomes"] if row.get("shot_id")
    }
    applied = []
    # Apply decisions only to the exact latest photo for each issue.
    for issue_id, shot in current.items():
        status = expected[issue_id]
        decision = decisions.get((issue_id, shot["shot_id"].lower()))
        if decision:
            if (
                not decision.get("decision_activity_id")
                or source_sessions.get(decision["snapshot_id"]) != decision["session_id"]
                or str(shot.get("source_shot_session_id") or "").lower() != decision["session_id"].lower()
                or shot.get("capture_kind") != "resolved_capture"
            ):
                raise WorkerError("A pinned decision does not match the current sealed completion photo.")
            if decision["status"] == status:
                applied.append(decision)
        # A sealed photo records the field status at capture. A later review,
        # direct resolution, or manual status change can make it differ from
        # the pinned live observation state. That current state controls the PDFs.

    current_ids = {shot["shot_id"].lower(): issue_id for issue_id, shot in current.items()}
    for shot in (inputs.get("ordered_shots") or []) + inputs["punchlist_shots"]:
        issue_id = current_ids.get(shot["shot_id"].lower())
        if issue_id:
            status = expected[issue_id]
            shot.update(issue_status=status, reviewed_resolution_status=status,
                        is_resolved_in_session=status == "resolved", is_flagged=True)
    inputs["session"]["report_variant"] = "reviewed"
    provenance["current_review_state_hash"] = request["current_state_hash"]
    provenance["reviewed_resolution_outcomes"] = applied


def apply_review_to_current_content(
    approval_source: dict[str, Any], content: dict[str, Any], outcomes: list[dict[str, Any]],
) -> None:
    if session_type(content) != "punchlist_visit" or any(not outcome.get("shot_id") for outcome in outcomes):
        raise WorkerError("A current reviewed copy requires a punchlist visit and photo-backed decisions.")

    source_issues = {
        str(shot["issue_id"]).lower()
        for shot in approval_source["inputs"].get("punchlist_shots", [])
        if shot.get("issue_id")
    }
    current_shots = {
        (str(shot.get("shot_id") or "").lower(), str(shot.get("issue_id") or "").lower())
        for shot in content["inputs"].get("punchlist_shots", [])
    }
    reviewed_photos = {(str(outcome["shot_id"]).lower(), str(outcome["observation_id"]).lower())
                       for outcome in outcomes}
    if not reviewed_photos <= current_shots or not source_issues <= {issue for _, issue in current_shots}:
        raise WorkerError("The later package is missing an exact reviewed photo or issue from the original report.")

    provenance = content.setdefault("source_provenance", {})
    proof = approval_source.get("source_provenance", {}).get("legacy_pending_resolution_photos")
    if proof is not None:
        provenance["legacy_pending_resolution_photos"] = proof
    provenance["review_decision_snapshot_id"] = approval_source["source_snapshot_id"]
    apply_reviewed_resolutions(content, outcomes)
    if any(str(shot.get("issue_status") or "").lower() in {"pending_review", "pending"}
           for shot in content["inputs"]["punchlist_shots"]):
        raise WorkerError("The later package has pending photos without a review decision.")


def process_session(
    args: argparse.Namespace,
    client: SupabaseServiceClient,
    repo: pathlib.Path,
    session_id: str,
    snapshot_id: str | None = None,
    reviewed_request: dict[str, Any] | None = None,
    reviewed_content: dict[str, Any] | None = None,
) -> dict[str, Any]:
    output_root = pathlib.Path(args.output_dir).resolve() / session_id.lower()
    reviewed_package_manifest = None
    current_property_review = bool(reviewed_request and reviewed_request.get("report_scope") == "current_property")
    if reviewed_request:
        output_root /= f"reviewed-{reviewed_request['id']}"
        reviewed_package_manifest = {
            "report_variant": "reviewed",
            "source_package_id": reviewed_request["source_package_id"],
            "reviewed_report_request_id": reviewed_request["id"],
        }
        if current_property_review:
            reviewed_package_manifest["report_scope"] = "current_property"
            reviewed_package_manifest["current_state_hash"] = reviewed_request["current_state_hash"]
            verify_current_review_state(client, reviewed_request)
        if reviewed_content:
            output_root /= f"content-{reviewed_content['id']}"
            reviewed_package_manifest["content_package_id"] = reviewed_content["id"]
    output_root.mkdir(parents=True, exist_ok=True)
    validation_path = output_root / "report_input_validation.json"
    media_dir = output_root / "prepared_media"
    render_dir = output_root / "rendered"
    summary_path = output_root / "worker_summary.json"

    env = dict(os.environ)
    logo_svg = repo / PACKAGED_LOGO_SVG
    if not logo_svg.exists():
        raise WorkerError(f"Packaged vector logo asset is missing: {logo_svg}")

    flags = []
    if current_property_review:
        flags.append("--current-property-review")
    elif reviewed_request and any(outcome.get("legacy") for outcome in reviewed_request["review_outcomes"]):
        flags.append("--legacy-review-source")
    if flags or reviewed_content:
        flags.append("--snapshot-history-only")
    validation = validate_report_input(repo, env, session_id, snapshot_id, validation_path, flags)
    if getattr(args, "expect_property_photo_count", None) is not None:
        actual = validation["reports"]["property_report"]["photo_entry_count"]
        if actual != args.expect_property_photo_count:
            raise WorkerError(
                f"Property Report photo count {actual} did not match expected {args.expect_property_photo_count}."
            )
    if reviewed_request:
        outcomes = reviewed_request["review_outcomes"]
        if current_property_review:
            apply_current_property_review(validation, reviewed_request)
        else:
            apply_reviewed_resolutions(validation, outcomes)
        if reviewed_content:
            session_id = reviewed_content["session_id"]
            current = validate_report_input(
                repo, env, session_id, reviewed_content["snapshot_id"], validation_path,
                ["--snapshot-history-only", "--verify-sealed-source"],
            )
            if current["source_snapshot_id"] != reviewed_content["snapshot_id"]:
                raise WorkerError("Current reviewed copy does not match the selected content snapshot.")
            apply_review_to_current_content(validation, current, outcomes)
            validation = current
        write_json(validation_path, validation, args.pretty)

    attempt_started_at = safe_iso_now()
    package = None
    package_action = None
    try:
        snapshot_row = snapshot_metadata(client, validation["source_snapshot_id"])
        package, package_action = get_or_create_package(
            client, validation, snapshot_row, attempt_started_at, reviewed_package_manifest
        )
        if package_action == "already_ready":
            return {"ok": True, "package_id": package["id"], "package_action": package_action,
                    "source_provenance": validation.get("source_provenance")}

        generated_by_org_name = generating_organization_name(
            client, package["org_id"], validation.get("inputs", {}).get("session", {}).get("org_name")
        )

        if reviewed_request and not reviewed_content:
            update_reviewed_report_request(client, reviewed_request, {"progress_step": "preparing_photos"})
        run_step(
            [
                sys.executable,
                str(repo / "web-contract" / "report-media" / "report_media_phase2a.py"),
                "--validation-json",
                str(validation_path),
                "--output-dir",
                str(media_dir),
                "--include-previous",
                "--pretty",
            ],
            repo,
            env,
        )
        prepared_media_path = media_dir / "prepared_report_media.json"
        prepared = read_json(prepared_media_path)
        if prepared.get("errors"):
            raise WorkerError(f"Media preparation errors: {prepared.get('errors')}")

        brand_logo = load_org_report_logo(client, snapshot_row["org_id"], output_root)
        render_cmd = [
            sys.executable,
            str(repo / "web-contract" / "report-renderer" / "report_renderer_phase2b.py"),
            "--validation-json",
            str(validation_path),
            "--prepared-media-json",
            str(prepared_media_path),
            "--output-dir",
            str(render_dir),
            "--report",
            "all",
            "--report-date",
            report_date(validation),
            "--generated-by-org-name",
            generated_by_org_name,
            "--logo-pdf",
            str(repo / DISABLED_LOGO_PDF),
            "--logo-svg",
            str(logo_svg),
            "--pretty",
        ]
        render_cmd[render_cmd.index("--report") + 1] = renderer_report_arg(validation)
        if brand_logo:
            render_cmd.extend(["--brand-logo-png", str(brand_logo)])
        if args.allow_weather_fetch:
            render_cmd.append("--allow-weather-fetch")
        if reviewed_request and not reviewed_content:
            update_reviewed_report_request(client, reviewed_request, {"progress_step": "rendering"})
        run_step(render_cmd, repo, env)

        render_summary = read_json(render_dir / "phase2c_summary.json")
        failed = [item for item in render_summary.get("reports", []) if item.get("validation_failures")]
        if failed:
            raise WorkerError(f"PDF validation failures: {failed}")
        if not render_summary.get("reports"):
            if reviewed_request or session_type(validation) != "punchlist_visit":
                raise WorkerError(f"No applicable PDF reports were generated: {render_summary.get('skipped_reports')}")
    except Exception as error:
        if package is not None:
            client.patch(
                "report_packages",
                {"id": f"eq.{package['id']}"},
                {
                    "status": "failed",
                    "locked_at": None,
                    "locked_by": None,
                    "last_error": str(error)[:2000],
                },
            )
        raise

    try:
        if reviewed_request and not reviewed_content:
            update_reviewed_report_request(client, reviewed_request, {"progress_step": "uploading"})
        uploaded_files = []
        report_plan_hashes = []
        reports = render_summary.get("reports", [])
        if (reviewed_content or current_property_review) and {REPORT_TYPE_MAP[report["report_type"]] for report in reports} != {
            "property_report", "flagged_observations", "flagged_comparison",
        }:
            raise WorkerError("The current reviewed copy did not produce all three reports.")
        if current_property_review:
            verify_current_review_state(client, reviewed_request)
        for report in reports:
            report_type = REPORT_TYPE_MAP[report["report_type"]]
            pdf_path = pathlib.Path(report["pdf_path"])
            output_filename = report.get("output_filename") or pdf_path.name
            pdf_sha = report["pdf_sha256"]
            if sha256_file(pdf_path) != pdf_sha:
                raise WorkerError(f"PDF hash mismatch before upload: {pdf_path}")
            storage_path = path_for_pdf(package["org_id"], package["property_id"], package["session_id"], package["id"], report_type)
            upload_pdf_with_retry(client, DELIVERABLES_BUCKET, storage_path, pdf_path)
            file_row = upsert_file_row(
                client,
                package,
                report_type,
                output_filename,
                pdf_path,
                pdf_sha,
                int(report["page_count"]),
            )
            uploaded_files.append(
                {
                    "report_type": report_type,
                    "file_row_id": file_row["id"],
                    "filename": output_filename,
                    "storage_bucket": DELIVERABLES_BUCKET,
                    "storage_path": storage_path,
                    "pdf_sha256": pdf_sha,
                    "cover_shot_id": report.get("cover_shot_id"),
                    "page_count": report["page_count"],
                    "byte_size": pdf_path.stat().st_size,
                    "local_pdf_path": str(pdf_path),
                }
            )
            report_plan_hashes.append(report["report_plan_sha256"])

        if current_property_review:
            verify_current_review_state(client, reviewed_request)
        completed_at = safe_iso_now()
        package_actor = validation_actor(validation)
        original_photo_actors = original_photo_actor_manifest(validation, prepared)
        package_session_type = session_type(validation)
        full_documentation_mode = (
            str(validation["inputs"]["session"].get("full_documentation_mode") or "complete_capture")
            if package_session_type == "full_documentation" else None
        )
        package_rows = client.patch(
            "report_packages",
            {"id": f"eq.{package['id']}"},
            {
                "status": "ready",
                "completed_at": completed_at,
                "locked_at": None,
                "locked_by": None,
                "last_error": None,
                "renderer_version": render_summary.get("generator_version") or RENDERER_VERSION,
                "report_contract_version": REPORT_CONTRACT_VERSION,
                "media_preparer_version": MEDIA_PREPARER_VERSION,
                "raw_session_json_sha256": snapshot_row.get("raw_session_json_sha256"),
                "snapshot_payload_sha256": snapshot_row.get("snapshot_payload_sha256"),
                "report_input_sha256": sha256_file(validation_path),
                "prepared_media_manifest_sha256": sha256_file(prepared_media_path),
                "report_plan_sha256": sha256_text("\n".join(sorted(report_plan_hashes))),
                "weather_summary": (render_summary.get("weather") or {}).get("summary"),
                "weather_source": (render_summary.get("weather") or {}).get("source"),
                "weather_metadata": render_summary.get("weather") or {},
                "validation_summary": {
                    "report_count": len(uploaded_files),
                    "sessionType": package_session_type,
                    "session_type": package_session_type,
                    "fullDocumentationMode": full_documentation_mode,
                    "full_documentation_mode": full_documentation_mode,
                    "skipped_reports": render_summary.get("skipped_reports", []),
                    "source_provenance": validation.get("source_provenance"),
                    "pdf_validation_failures": [],
                    "actor": package_actor,
                    "actor_user_id": package_actor.get("user_id"),
                    "actor_email": package_actor.get("email"),
                },
                "manifest": {
                    "worker": "web-contract/report-production/report_worker_cli.py",
                    **(reviewed_package_manifest or {}),
                    "sessionType": package_session_type,
                    "session_type": package_session_type,
                    "fullDocumentationMode": full_documentation_mode,
                    "full_documentation_mode": full_documentation_mode,
                    "environment": client.environment,
                    "production_writes_made": False,
                    "remote_validation_writes_made": client.environment == "remote-validation",
                    "local_dev_writes_made": client.environment == "local-dev",
                    "actor": package_actor,
                    "actor_user_id": package_actor.get("user_id"),
                    "actor_email": package_actor.get("email"),
                    "original_photos": original_photo_actors,
                    "reports": uploaded_files,
                    "source_provenance": validation.get("source_provenance"),
                    "skipped_reports": render_summary.get("skipped_reports", []),
                },
            },
        )
        if package_rows:
            package = package_rows[0]

        candidates = []
        retention = []
        email_notifications = None
        delivery_status = None
        if not reviewed_request:
            candidates = retention_candidates(client, package["property_id"])
            retention = apply_retention(client, candidates, args.retention_mode)
            email_notifications = send_report_ready_notifications(client, package, validation)
            delivery_status = mark_fast_lane_report_delivered(client, package, email_notifications)
    except Exception as error:
        client.patch(
            "report_packages",
            {"id": f"eq.{package['id']}"},
            {
                "status": "failed",
                "locked_at": None,
                "locked_by": None,
                "last_error": str(error)[:2000],
            },
        )
        raise
    summary = {
        "ok": True,
        "environment": client.environment,
        "local_dev_only": client.environment == "local-dev",
        "production_writes_made": False,
        "remote_validation_writes_made": client.environment == "remote-validation",
        "session_id": session_id,
        "snapshot_id": validation["source_snapshot_id"],
        "package_id": package["id"],
        "package_action": package_action,
        "package_status": package["status"],
        "output_root": str(output_root),
        "validation_json": str(validation_path),
        "prepared_media_json": str(prepared_media_path),
        "render_summary_json": str(render_dir / "phase2c_summary.json"),
        "uploaded_files": uploaded_files,
        "skipped_reports": render_summary.get("skipped_reports", []),
        "retention": {
            "mode": args.retention_mode,
            "candidate_count": len(candidates),
            "actions": retention,
        },
        "email_notifications": email_notifications,
        "delivery_status": delivery_status,
    }
    write_json(summary_path, summary, args.pretty)
    print(stable_json({"ok": True, "session_id": session_id, "package_id": package["id"], "package_action": package_action, "uploaded_files": uploaded_files, "skipped_reports": summary["skipped_reports"], "retention": summary["retention"], "email_notifications": email_notifications, "delivery_status": delivery_status, "summary_path": str(summary_path)}, True))
    return summary


def apply_reviewed_resolutions(validation: dict[str, Any], outcomes: list[dict[str, Any]]) -> None:
    if not outcomes or any(outcome.get("status") not in {"resolved", "active"} for outcome in outcomes):
        raise WorkerError("Reviewed reports require completed review decisions.")
    if any(outcome.get("legacy") for outcome in outcomes):
        sealed_photos = validation.get("source_provenance", {}).get("legacy_pending_resolution_photos") or []
        reviewed_photos = sorted(
            (str(outcome.get("shot_id") or "").lower(), str(outcome.get("observation_id") or "").lower())
            for outcome in outcomes
            if outcome.get("legacy") and outcome.get("decision_activity_id")
        )
        expected_photos = sorted(
            (str(photo.get("shot_id") or "").lower(), str(photo.get("observation_id") or "").lower())
            for photo in sealed_photos
        )
        if len(reviewed_photos) != len(outcomes) or reviewed_photos != expected_photos:
            raise WorkerError("Legacy review decisions do not cover the pending photos in the sealed source snapshot.")
    by_shot = {str(outcome["shot_id"]).lower(): outcome for outcome in outcomes if outcome.get("shot_id")}
    inputs = validation["inputs"]
    matched = set()
    for shot in (inputs.get("ordered_shots") or []) + (inputs.get("punchlist_shots") or []):
        shot_id = str(shot.get("shot_id") or "").lower()
        outcome = by_shot.get(shot_id)
        if not outcome:
            continue
        if str(shot.get("issue_id") or "").lower() != str(outcome["observation_id"]).lower():
            raise WorkerError("Reviewed resolution does not match its source photo.")
        status = outcome["status"]
        shot.update(issue_status=status, reviewed_resolution_status=status,
                    is_resolved_in_session=status == "resolved", is_flagged=True)
        matched.add(shot_id)
    if matched != set(by_shot):
        raise WorkerError("A reviewed resolution photo is missing from the source report input.")
    inputs["session"]["report_variant"] = "reviewed"
    validation.setdefault("source_provenance", {})["reviewed_resolution_outcomes"] = outcomes


def update_reviewed_report_request(
    client: SupabaseServiceClient, request: dict[str, Any], changes: dict[str, Any],
) -> None:
    updated = client.patch(
        "reviewed_report_requests",
        {"id": f"eq.{request['id']}", "status": "eq.generating", "locked_at": f"eq.{request['locked_at']}"},
        changes,
    )
    if not updated:
        raise WorkerError("Reviewed report request claim was lost.")


def process_reviewed_report_request(
    args: argparse.Namespace, client: SupabaseServiceClient, repo: pathlib.Path, request_id: str,
) -> dict[str, Any] | None:
    rows = client.select("reviewed_report_requests", {"id": f"eq.{request_id}", "limit": "1"})
    if not rows:
        raise WorkerError("Reviewed report request was not found.")
    request = rows[0]
    if request["status"] in {"ready", "failed"}:
        return request

    cutoff = (dt.datetime.now(dt.timezone.utc) - REVIEWED_REPORT_LOCK_TIMEOUT).isoformat()
    query = {"id": f"eq.{request_id}", "status": f"eq.{request['status']}"}
    if request["status"] == "generating":
        query["locked_at"] = f"lt.{cutoff}"
    claimed = client.patch(
        "reviewed_report_requests", query,
        {"status": "generating", "locked_at": safe_iso_now(), "progress_step": "validating", "last_error": None},
    )
    if not claimed:
        return None

    request = claimed[0]
    try:
        source = select_ready_package(client, request["source_package_id"])
        snapshot = snapshot_metadata(client, source["snapshot_id"])
        if (
            any(source[key] != request[key] for key in ("org_id", "property_id"))
            or any(snapshot[key] != source[key] for key in ("org_id", "property_id", "session_id"))
            or json_object(source.get("manifest")).get("report_variant") == "reviewed"
        ):
            raise WorkerError("Reviewed report source package is outside the request scope.")
        ready = client.select("report_packages", {
            "select": "id", "idempotency_key": f"eq.reviewed-pdf-package:{request_id}",
            "org_id": f"eq.{request['org_id']}", "property_id": f"eq.{request['property_id']}",
            "snapshot_id": f"eq.{source['snapshot_id']}", "status": "eq.ready", "deleted_at": "is.null",
            "limit": "1",
        })
        result = {"package_id": ready[0]["id"], "package_action": "already_ready"} if ready else process_session(
            args, client, repo, source["session_id"], source["snapshot_id"], request
        )
    except Exception as error:
        update_reviewed_report_request(client, request, {
            "status": "failed", "progress_step": "failed", "last_error": str(error)[:2000],
            "completed_at": safe_iso_now(), "locked_at": None,
        })
        raise

    update_reviewed_report_request(client, request, {
        "status": "ready", "progress_step": "ready", "result_package_id": result["package_id"],
        "completed_at": safe_iso_now(), "locked_at": None,
    })
    return result


def process_reviewed_current_copy(
    args: argparse.Namespace, client: SupabaseServiceClient, repo: pathlib.Path,
    request_id: str, content_package_id: str,
) -> dict[str, Any]:
    rows = client.select("reviewed_report_requests", {
        "id": f"eq.{request_id}", "status": "eq.ready", "limit": "1",
    })
    if not rows or not rows[0].get("result_package_id"):
        raise WorkerError("A completed reviewed report request is required for a current copy.")
    request = rows[0]
    if request.get("report_scope") == "current_property":
        raise WorkerError("Request a new current property copy from the portal.")
    source = select_ready_package(client, request["source_package_id"])
    content = select_ready_package(client, content_package_id)
    for package in (source, content):
        snapshot = snapshot_metadata(client, package["snapshot_id"])
        if (
            any(package[key] != request[key] for key in ("org_id", "property_id"))
            or any(snapshot[key] != package[key] for key in ("org_id", "property_id", "session_id"))
            or json_object(package.get("manifest")).get("report_variant") == "reviewed"
        ):
            raise WorkerError("The review source and later content must be automatic reports for the same property.")
    try:
        source_completed = dt.datetime.fromisoformat(str(source["session_completed_at"]).replace("Z", "+00:00"))
        content_completed = dt.datetime.fromisoformat(str(content["session_completed_at"]).replace("Z", "+00:00"))
        is_later = content_completed > source_completed
    except (KeyError, TypeError, ValueError) as error:
        raise WorkerError("The review source and later content need known completion dates.") from error
    if not is_later:
        raise WorkerError("The current reviewed copy requires a later automatic report.")

    files = client.select("report_package_files", {
        "select": "report_type", "package_id": f"eq.{content['id']}", "org_id": f"eq.{content['org_id']}",
        "property_id": f"eq.{content['property_id']}", "deleted_at": "is.null", "storage_deleted_at": "is.null",
    })
    if not {"property_report", "flagged_observations", "flagged_comparison"} <= {
        file["report_type"] for file in files
    }:
        raise WorkerError("The later automatic package must contain all three reports.")
    return process_session(args, client, repo, source["session_id"], source["snapshot_id"], request, content)


def drain_reviewed_report_requests(args: argparse.Namespace, client: SupabaseServiceClient, repo: pathlib.Path) -> None:
    cutoff = (dt.datetime.now(dt.timezone.utc) - REVIEWED_REPORT_LOCK_TIMEOUT).isoformat()
    rows = client.select("reviewed_report_requests", {
        "select": "id",
        "or": f"(status.eq.queued,and(status.eq.generating,locked_at.lt.{cutoff}))",
        "order": "requested_at.asc,id.asc",
        "limit": "1",
    })
    for row in rows:
        process_reviewed_report_request(args, client, repo, row["id"])


def run_poll_once(
    args: argparse.Namespace,
    client: SupabaseServiceClient,
    repo: pathlib.Path,
) -> dict[str, Any]:
    allowed_sessions = allowed_session_ids(args)
    allowed_orgs = allowed_org_ids(args)
    allowed_pairs = allowed_org_properties(args)

    on_demand_error = None
    reviewed_report_error = None
    if not args.poll_dry_run and not (allowed_sessions or allowed_orgs or allowed_pairs):
        from tenant_comparison import drain
        try:
            drain(args, client, repo, sys.modules[__name__])
        except WorkerError as error:
            # Temporary downloads must not block ordinary package processing.
            on_demand_error = str(error)[:1000]
        try:
            drain_reviewed_report_requests(args, client, repo)
        except Exception as error:
            reviewed_report_error = str(error)[:1000]

    discovered = discover_poll_snapshots(client)
    latest_snapshots, superseded_snapshots = latest_snapshots_per_session(discovered)
    poll_summary: dict[str, Any] = {
        "ok": True,
        "mode": "poll-once",
        "dry_run": bool(args.poll_dry_run),
        "environment": client.environment,
        "local_dev_only": client.environment == "local-dev",
        "production_writes_made": False,
        "remote_validation_writes_made": client.environment == "remote-validation",
        "allow_session_ids": sorted(allowed_sessions),
        "allow_org_ids": sorted(allowed_orgs),
        "allow_org_properties": [f"{org_id}:{property_id}" for org_id, property_id in sorted(allowed_pairs)],
        "discovered_count": len(discovered),
        "latest_snapshot_count": len(latest_snapshots),
        "superseded_snapshot_count": len(superseded_snapshots),
        "processed": [],
        "skipped": [],
        "would_process": [],
        "on_demand_error": on_demand_error,
        "reviewed_report_error": reviewed_report_error,
    }

    for snapshot in superseded_snapshots:
        session_id = str(snapshot.get("session_id") or "")
        poll_summary["skipped"].append(
            {
                "snapshot_id": str(snapshot.get("id") or ""),
                "session_id": session_id,
                "org_id": snapshot.get("org_id"),
                "property_id": snapshot.get("property_id"),
                "reason": "superseded_by_newer_session_snapshot",
            }
        )

    for snapshot in latest_snapshots:
        session_id = str(snapshot.get("session_id") or "")
        snapshot_id = str(snapshot.get("id") or "")
        base_log = {
            "snapshot_id": snapshot_id,
            "session_id": session_id,
            "org_id": snapshot.get("org_id"),
            "property_id": snapshot.get("property_id"),
        }
        if not snapshot_is_allowlisted(snapshot, allowed_sessions, allowed_orgs, allowed_pairs):
            poll_summary["skipped"].append({**base_log, "reason": "not_allowlisted"})
            continue
        if ready_package_exists(client, snapshot_id):
            poll_summary["skipped"].append({**base_log, "reason": "ready_package_exists"})
            continue

        if args.poll_dry_run:
            poll_summary["would_process"].append({**base_log, "reason": "allowlisted_missing_ready_package"})
            continue

        print(stable_json({"poll": "processing", **base_log}, True))
        result = process_session(args, client, repo, session_id, snapshot_id)
        poll_summary["processed"].append(
            {
                **base_log,
                "package_id": result["package_id"],
                "package_action": result["package_action"],
                "file_count": len(result["uploaded_files"]),
                "skipped_reports": result.get("skipped_reports", []),
                "retention": result["retention"],
            }
        )

    if not args.poll_dry_run:
        poll_summary["email_notification_retry"] = drain_report_ready_notifications(client)

    output_path = pathlib.Path(args.output_dir).resolve() / "poll_once_summary.json"
    write_json(output_path, poll_summary, args.pretty)
    poll_summary["summary_path"] = str(output_path)
    print(stable_json(poll_summary, True))
    return poll_summary


def main() -> int:
    args = parse_args()
    if args.runtime_check:
        ok, details = runtime_check(args.require_heif)
        print(stable_json(details, args.pretty))
        return 0 if ok else 1

    repo = pathlib.Path(__file__).resolve().parents[2]
    client = SupabaseServiceClient.from_env(args)

    if args.reviewed_content_package_id and not args.reviewed_report_request_id:
        raise WorkerError("--reviewed-content-package-id requires --reviewed-report-request-id.")

    if args.reviewed_report_request_id:
        try:
            request_id = str(uuid.UUID(args.reviewed_report_request_id))
        except ValueError as error:
            raise WorkerError("Invalid reviewed report request ID.") from error
        if args.reviewed_content_package_id:
            try:
                content_id = str(uuid.UUID(args.reviewed_content_package_id))
            except ValueError as error:
                raise WorkerError("Invalid reviewed content package ID.") from error
            process_reviewed_current_copy(args, client, repo, request_id, content_id)
        else:
            process_reviewed_report_request(args, client, repo, request_id)
        return 0

    if args.tenant_comparison_request_id:
        uuid.UUID(args.tenant_comparison_request_id)
        from tenant_comparison import process_request
        process_request(args, client, repo, args.tenant_comparison_request_id, sys.modules[__name__])
        return 0

    if args.follow_up_property_request_id:
        uuid.UUID(args.follow_up_property_request_id)
        from tenant_comparison import process_request
        process_request(args, client, repo, args.follow_up_property_request_id, sys.modules[__name__], kind='follow_up_property')
        return 0

    if args.stamped_zip_poll_once:
        run_stamped_zip_poll_once(args, client, repo)
        return 0

    if args.heic_preview_session_id:
        summary = run_heic_preview_generation(args, client)
        return 0 if not summary.get("errors") else 1

    if args.stamped_zip_package_id:
        generate_stamped_zip_export(args, client, repo)
        return 0

    if args.poll_once:
        run_poll_once(args, client, repo)
        return 0

    if not args.session_id:
        raise WorkerError("--session-id is required unless --poll-once is used.")
    if args.snapshot_id and not args.session_id:
        raise WorkerError("--snapshot-id requires --session-id.")
    if args.session_id.lower() not in allowed_session_ids(args):
        raise WorkerError("--session-id must be explicitly included in --allow-session-id.")
    process_session(args, client, repo, args.session_id, args.snapshot_id)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except WorkerError as error:
        print(stable_json({"ok": False, "error": str(error)}, True), file=sys.stderr)
        raise SystemExit(1)
