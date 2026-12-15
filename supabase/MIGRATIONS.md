# Shared database migrations

ScoutCapture and Scout Website use the same live Supabase project, `chlvazmtucoszicehtnm` (named `scout-dev`). This repository's `supabase/migrations` is the sole active migration queue for that shared database. A version number must not be reused in the Website repository. Do not run a full Website `db push` against the shared project.

## Rebuild reconciliation, December 14, 2026

The production migration ledger originally recorded 59 versions, while the repositories held additional files describing live changes. Seven archived files were exact SQL duplicates of recorded migrations. Three more archived files were reconstructed schema snapshots duplicating recorded tables, policies, or triggers; their few missing final details are in `202612140003_rebuild_schema_parity.sql`. These ten files remain in `migration_archive/not_in_production_ledger` as audit evidence and must not be run.

Thirty nonduplicate files were restored to the active queue because a clean rebuild requires them. The portal-invites migration was assigned `202609060001` so that it runs before the first migration that references that table. The live manual organization-purge functions were added as `202612140002`. Migration `202612140003` supplies the final function definitions, report type constraint, original-photo storage policies, and removal of the superseded draft-recovery function. The original versions and file hashes are in the archive manifest.

An isolated Supabase database on separate ports was reset from **all 91 active migrations**. The rebuild completed, including `202612130001_user_capture_lease` and `202612140001_current_session_retakes`. A read-only comparison against the live database found identical definitions for 119 public functions and 1,784 public-schema, app permission, and app storage-policy entries (tables, columns, constraints, indexes, policies, triggers, and grants). No data from production was copied into the test database. The only excluded live trigger is the report-dispatch HTTP trigger, because its connection secret must not be stored in Git. `ops/restore_report_dispatch_trigger.sh` recreated its structure in the test database using dummy values.

**Production ledger repair remains required.** Thirty-two of the 91 active versions are absent from the live ledger, although their intended current schema and the one static storage bucket were verified live. Mark those 32 versions as an already-present baseline in the ledger after reviewing the dry run; do not execute their old SQL on production. Then rerun `supabase db push --remote=chlvazmtucoszicehtnm --dry-run --skip-vault` and require zero pending files. Until that step is complete, do not merge this branch or run a production `db push` from it.

## What a rebuild restores

The migrations recreate database structure, rules, and functions. They **do not restore customer rows, uploaded photos, or generated reports**. Those require separate database and object-storage backups. A rebuilt environment also needs Edge Functions and their secrets redeployed. The report-dispatch trigger is restored after setting `PGHOST`, `PGPORT`, `PGUSER`, `PGDATABASE`, `PGPASSWORD`, `SCOUT_REPORT_DISPATCH_URL`, and `SCOUT_REPORT_DISPATCH_SECRET` from a secure source, then running `ops/restore_report_dispatch_trigger.sh`. Never commit the trigger secret or a live schema dump containing it.

## Next migration

Check this queue and the Website repository for version collisions. Add reviewed SQL here once, test a fresh local reset, dry-run against production, and confirm that only the new version is pending. A direct production SQL operation must be recorded under its exact version. The current Website organization-deletion source is copied here as `202612140002`; do not apply a second copy from the Website repository.
