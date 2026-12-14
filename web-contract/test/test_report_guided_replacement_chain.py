"""A reclassified Guided retake must replace the entire earlier photo chain."""

import importlib.util
import pathlib
import sys


module_path = pathlib.Path(__file__).resolve().parents[1] / "report-input" / "report_input_phase1.py"
spec = importlib.util.spec_from_file_location("report_input_phase1", module_path)
report = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = report
spec.loader.exec_module(report)


def source(session_id, mode, shot):
    return {
        "row": {"id": session_id, "session_id": session_id},
        "payload": {},
        "metadata": {
            "sessionID": session_id,
            "startedAt": "2026-11-22T00:00:00Z",
            "endedAt": "2026-11-22T00:01:00Z",
            "fullDocumentationMode": mode,
            "shots": [shot],
        },
        "session_type": "full_documentation",
    }


def guided(shot_id, session_id, elevation, detail, supersedes=None):
    return {
        "shotID": shot_id,
        "sessionID": session_id,
        "building": "B1",
        "elevation": elevation,
        "detailType": detail,
        "angleIndex": 1,
        "isGuided": True,
        "captureKind": "retake",
        "createdAt": "2026-11-22T00:00:30Z",
        "supersedesShotID": supersedes,
    }


sessions = [f"10000000-0000-0000-0000-00000000000{i}" for i in range(1, 4)]
shots = [f"20000000-0000-0000-0000-00000000000{i}" for i in range(1, 4)]
sources = [
    source(sessions[0], "complete_capture", guided(shots[0], sessions[0], "North", "Entry / Porch")),
    source(sessions[1], "follow_up", guided(shots[1], sessions[1], "South", "Roofline", shots[0])),
    source(sessions[2], "follow_up", guided(shots[2], sessions[2], "East", "Elevation", shots[1])),
]

composed = report.compose_punchlist_history(sources, report.StorageProbe(None, None))
photo_ids = [entry["shot_id"] for entry in composed["entries"] if entry["kind"] == "photo"]
assert photo_ids == [shots[2]], photo_ids

# Existing QA data predates the iOS lineage fix. Its immutable snapshot has no
# link on the newest photo, but the scoped operational repair marks the older
# photo superseded. A fresh report must still omit it.
legacy_sources = [*sources[:2], source(sessions[2], "follow_up",
    guided(shots[2], sessions[2], "East", "Elevation"))]
legacy = report.compose_punchlist_history(legacy_sources, report.StorageProbe(None, None),
    guided_lineage={shots[2]: {"supersedes_shot_id": shots[1]}})
report.apply_operational_guided_shots(legacy, {
    shots[0]: {"lifecycle_state": "superseded"},
    shots[1]: {"lifecycle_state": "superseded"},
    shots[2]: {"lifecycle_state": "active"},
})
legacy_photo_ids = [entry["shot_id"] for entry in legacy["entries"] if entry["kind"] == "photo"]
assert legacy_photo_ids == [shots[2]], legacy_photo_ids

# A separate old Guided branch is not part of the selected two-photo baseline.
# Replacing the current baseline checkpoint must not carry that older branch
# into a new Follow-Up report, even if its last shot still appears active in
# the historical snapshots.
second_baseline = "20000000-0000-0000-0000-000000000004"
older_branch = "20000000-0000-0000-0000-000000000005"
latest_baseline = "20000000-0000-0000-0000-000000000006"
baseline = source(sessions[0], "complete_capture", guided(shots[0], sessions[0], "North", "Entry / Porch"))
baseline["metadata"]["shots"].append(guided(second_baseline, sessions[0], "South", "Foundation"))
orphan = source(sessions[1], "follow_up", guided(older_branch, sessions[1], "East", "Elevation"))
replacement = source(sessions[2], "follow_up", guided(latest_baseline, sessions[2], "West", "Sidewalk", second_baseline))
replacement["metadata"]["shots"][0]["captureKind"] = "captured"
current = report.compose_punchlist_history([baseline, orphan, replacement], report.StorageProbe(None, None))
current_photo_ids = [entry["shot_id"] for entry in current["entries"] if entry["kind"] == "photo"]
assert current_photo_ids == [shots[0], latest_baseline], current_photo_ids

# Mirror the Android -> iPhone handoff: two baseline Guided slots, one
# reclassified and replaced on Android, then reclassified and replaced again
# on iPhone. The untouched Entry / Porch slot must remain, and neither prior
# classification may be carried into the new report.
entry_id = "30000000-0000-0000-0000-000000000001"
pool_id = "30000000-0000-0000-0000-000000000002"
landscaping_id = "30000000-0000-0000-0000-000000000003"
window_id = "30000000-0000-0000-0000-000000000004"
handoff_baseline = source(sessions[0], "complete_capture", guided(entry_id, sessions[0], "North", "Entry / Porch"))
handoff_baseline["metadata"]["shots"].append(guided(pool_id, sessions[0], "East", "Pool / Outdoor Amenities"))
handoff_android = source(sessions[1], "follow_up", guided(
    landscaping_id, sessions[1], "North", "Landscaping", pool_id))
handoff_iphone = source(sessions[2], "follow_up", guided(
    window_id, sessions[2], "West", "Window", landscaping_id))
handoff = report.compose_punchlist_history(
    [handoff_baseline, handoff_android, handoff_iphone], report.StorageProbe(None, None))
handoff_photo_ids = [entry["shot_id"] for entry in handoff["entries"] if entry["kind"] == "photo"]
assert handoff_photo_ids == [entry_id, window_id], handoff_photo_ids

# A rejected retake in the current visit is absent from the newer report, while
# the older completed visit still keeps its own photo in its historical report.
prior_id = "40000000-0000-0000-0000-000000000001"
discarded_id = "40000000-0000-0000-0000-000000000002"
kept_id = "40000000-0000-0000-0000-000000000003"
prior = source(sessions[0], "complete_capture", guided(prior_id, sessions[0], "North", "Overview"))
discarded = guided(discarded_id, sessions[1], "North", "Overview", prior_id)
discarded["lifecycleState"] = "superseded"
kept = guided(kept_id, sessions[1], "North", "Overview", prior_id)
follow = source(sessions[1], "follow_up", discarded)
follow["metadata"]["shots"].append(kept)
old_report = report.compose_punchlist_history([prior], report.StorageProbe(None, None))
new_report = report.compose_punchlist_history([prior, follow], report.StorageProbe(None, None))
assert [item["shot_id"] for item in old_report["entries"] if item["kind"] == "photo"] == [prior_id]
assert [item["shot_id"] for item in new_report["entries"] if item["kind"] == "photo"] == [kept_id]
assert discarded_id not in [shot["shot_id"] for shot in new_report["shots"]]
print("guided replacement chain collapses to the newest photo")
