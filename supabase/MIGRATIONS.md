# Shared production migrations

ScoutCapture and Scout Website use the same Supabase project. The active migration queue for that project is `supabase/migrations` in this repository. A migration number is global to the shared project. Do not reuse a number in another repository.

## Reconciliation on December 14, 2026

The production ledger has 59 applied versions. Every active file now has the same version and SQL as its production ledger entry (ignoring comments and SQL parser formatting). `supabase db push --remote=chlvazmtucoszicehtnm --dry-run --skip-vault` reports `upToDate: true` and no migrations. This reconciliation changed repository files only; it did not run SQL against production.

Twelve server-only migrations were restored here: seven from the matching Scout Website source files and five from SQL statements stored in the production migration ledger. The current-session retake migration applied earlier today was also added from its tested checkpoint branch. The local `202609200001_report_email_preferences.sql` variant differed from the statement that ran in production, so the active file now matches the production source; its old variant is preserved in `migration_archive/same_version_different_sql`.

Forty files whose version numbers are absent from production were moved to `migration_archive/not_in_production_ledger`, with names and hashes in `manifest.json`. Seven are exact SQL duplicates of migrations recorded under their original Website versions. The other 33 are **not certified as unapplied**: many of their declared database objects already exist on the live server, including upload-intent and report objects. Do not batch-apply these files or mark them all applied. The archive preserves their content for a separate fresh-environment/schema reconstruction; it is excluded from production pushes.

A fresh local database reset from the 59 active files may not reproduce all current production objects, because changes represented by the archive have been applied outside the recorded version sequence. Treat this as an explicit development-environment limitation until a verified schema baseline is built. It does not change the live production schema or the running apps.

## What the live-schema audit establishes

The archived files are not a queue of 40 missing production updates. Seven are exact copies of SQL already recorded under older migration numbers. For the remaining files, a read-only audit of the live `public` schema found their declared tables, indexes, triggers, and current functions in production. Function bodies match the final archived definitions for the current versions; earlier definitions of `claim_verified_draft_recovery` are absent because `claim_verified_draft_recovery_v2` replaced them. A separate catalog check found all seven relevant `storage.objects` policies, the intended table grants, and the current customer-access and report-request constraints. Some old functions differ because later files replaced them. This establishes the **current database state**, not the exact historical execution path of every archived statement or one-time data update.

The production migration queue is reconciled: 59 recorded versions match 59 active files, with zero SQL pending on a dry run. Do **not** run the 40 archived files or mark them all applied. The separate, known limitation is fresh-database replay. Before claiming a blank database can be rebuilt from this repository, create and test a baseline against a disposable database. The migration cleanup PR remains a draft until that limitation is handled or explicitly accepted.

## Next migration

Before adding one, check both repositories for a version collision. Add reviewed SQL to this active directory once, then dry-run against production and confirm that **only that new version** is pending. Do not run a full push from the Website repository. Do not repair the production ledger merely to make an error disappear; compare SQL and live objects first. A direct production SQL operation must be recorded under its exact version, as happened with `202612140001_current_session_retakes.sql`.

The Website organization-deletion migration was renamed in its working tree from the conflicting `202612090001` to `202612140002`. It is not applied, and its SQL must be reviewed and added to this queue before its Website deployment.
