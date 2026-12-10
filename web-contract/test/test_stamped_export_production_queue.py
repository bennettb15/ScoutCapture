from __future__ import annotations

import importlib.util
from pathlib import Path
from types import SimpleNamespace
import unittest


WORKER_PATH = Path(__file__).resolve().parents[1] / "report-production" / "report_worker_cli.py"
SPEC = importlib.util.spec_from_file_location("report_worker_cli", WORKER_PATH)
worker = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(worker)


def options(**overrides):
    values = dict(
        allow_production_queued_exports=True,
        stamped_zip_poll_once=True,
        allow_remote_validation=True,
        expected_project_ref=worker.PRODUCTION_PROJECT_REF,
        allow_session_id=[],
        allow_org_property=[],
        allow_org_id=[],
        poll_once=False,
        session_id=None,
    )
    values.update(overrides)
    return SimpleNamespace(**values)


class StampedExportProductionQueueTests(unittest.TestCase):
    def test_exact_live_project_accepts_portal_queue_without_property_allowlist(self):
        args = options()
        url = f"https://{worker.PRODUCTION_PROJECT_REF}.supabase.co"
        self.assertEqual(worker.execution_environment(url, args), "remote-validation")
        row = {"org_id": "org", "property_id": "property", "session_id": "session"}
        self.assertTrue(worker.temporary_export_is_allowlisted(row, args))
        self.assertTrue(worker.package_is_allowlisted(row, args))

    def test_queue_flag_cannot_target_other_project_or_direct_package_mode(self):
        with self.assertRaises(worker.WorkerError):
            worker.execution_environment("https://other-project.supabase.co", options())
        with self.assertRaises(worker.WorkerError):
            worker.execution_environment(
                f"https://{worker.PRODUCTION_PROJECT_REF}.supabase.co",
                options(stamped_zip_poll_once=False),
            )

    def test_without_queue_flag_remote_poll_still_requires_allowlist(self):
        with self.assertRaises(worker.WorkerError):
            worker.execution_environment(
                f"https://{worker.PRODUCTION_PROJECT_REF}.supabase.co",
                options(allow_production_queued_exports=False),
            )


if __name__ == "__main__":
    unittest.main()
