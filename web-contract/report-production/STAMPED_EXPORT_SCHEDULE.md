# Stamped Photo ZIP Worker

The Reports Portal checks the signed-in user's property access and a ready report
package before it creates a `temporary_exports` row with `status=queued`. The
scheduled worker processes those queued rows on the live Scout Capture Supabase
project. It does not generate a ZIP from an unqueued report package.

## Schedule and configuration

The workflow is `.github/workflows/stamped-export-worker.yml`. It is configured
to run every five minutes on `main` when the GitHub repository variable
`STAMPED_EXPORT_WORKER_ENABLED` is `true`. The workflow uses the existing live
`SCOUT_DEV_SUPABASE_URL` and `SCOUT_DEV_SUPABASE_SERVICE_ROLE_KEY` secrets, and
checks that the URL is the exact live project before starting the worker.

The worker also requires `--expected-project-ref chlvazmtucoszicehtnm` and
`--allow-production-queued-exports`. That flag works only with ZIP polling on
the exact live project. Other remote worker modes keep their explicit session,
property, or organization allowlist requirements. Each queued export must still
match a ready package and its completed snapshot; the worker recomputes and
checks the export cache key before creating a ZIP.

A scheduled run processes at most five queued exports. A manually dispatched
run defaults to a dry run, which inspects the queue without claiming or writing
anything. Set the manual `dry_run` input to `false` only when an actual run is
wanted.

## Verify

The run summary reports `mode=stamped-zip-poll-once`, `dry_run`,
`discovered_count`, `processed`, and `skipped`. For a completed export, verify
`temporary_exports.status=ready`, an expected path in
`scoutcapture-deliverables`, and a ZIP containing stamped JPG files. The export
expires after 48 hours; report PDFs are separate deliverables.

To stop scheduled processing, set `STAMPED_EXPORT_WORKER_ENABLED=false` or
disable the workflow in GitHub Actions. Manual dry runs remain available.
