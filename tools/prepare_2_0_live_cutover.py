#!/usr/bin/env python3
"""Assemble reviewed 2.0 database compatibility SQL without applying it."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = Path("/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture/2.0-live-cutover.sql")
MIGRATIONS = (
    ("202611280001_property_deleted_audit_event_scope.sql",
     "19b7ed176ce57f6c0384e74ae32c17f5ce70b652272f84d7bcdb2754122ed7a1"),
    ("202611300001_prevent_stale_device_draft_takeback.sql",
     "456347426f34206bff6e36402fd02fc07c6f60a508e13c4361871310cf66ca2f"),
    ("202611300002_immediate_saved_draft_handoff.sql",
     "7a389e3320e553b7c7ef7f71b2171079352680f88976fb36840420ead0e69eb6"),
    ("202611300003_release_saved_draft_capture_occupancy.sql",
     "6963842de85c8193e148b8f932499fc08a096652b4aaf0e06394ba1e0c426479"),
    ("202611300004_claim_open_saved_draft_capture.sql",
     "09846d922df8e6ea72a3be09baf7234538083f7a6db737916aee506bf9b42fca"),
)


def assemble() -> str:
    sections = [
        "-- ScoutCapture 2.0 live compatibility bundle. REVIEW BEFORE APPLYING.\n",
        "-- Generated from pinned migrations exercised in preproduction staging.\n",
        "-- Report dispatch and worker configuration are separate.\n",
        "begin;\n",
    ]
    for name, expected_sha256 in MIGRATIONS:
        path = ROOT / "supabase" / "migrations" / name
        source = path.read_bytes()
        if hashlib.sha256(source).hexdigest() != expected_sha256:
            raise ValueError(f"Migration changed; review before assembly: {name}")
        sections.extend((
            f"\n-- BEGIN {name}\n",
            source.decode("utf-8").rstrip(),
            f"\n-- END {name}\n",
        ))
    sections.append("\ncommit;\n")
    return "".join(sections)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--check", action="store_true", help="verify sources without writing SQL")
    args = parser.parse_args()
    bundle = assemble()
    if args.check:
        print(f"Reviewed sources verified: {len(MIGRATIONS)} migrations")
        print(f"Bundle bytes: {len(bundle.encode('utf-8'))}")
        return
    if not Path("/Volumes/Samsung 4TB").is_dir():
        parser.error("Samsung SSD is not mounted")
    output = args.output.expanduser().resolve()
    if output.exists():
        parser.error(f"Output exists; remove deliberately before regenerating: {output}")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(bundle, encoding="utf-8")
    print(f"Prepared {output}; no database was changed")


if __name__ == "__main__":
    main()
