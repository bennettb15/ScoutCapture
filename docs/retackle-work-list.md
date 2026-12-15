# Scout Capture retackle list — December 14, 2026

The iOS release baseline is 2.0.5 build 6. New app work starts from current `origin/main`. Four earlier app commits remain on `codex/app-checkpoints-20261214` for reference only; rebuild and verify their intended fixes one at a time, then delete that reference branch after those items are complete.

1. Residential/Commercial list switch: tested on iPhone and Android Debug. Preserve existing shot labels; switching changes future list content.
2. Same-session retakes: iPhone and Android Debug builds installed. The iPhone QA 10.30 retry exported and generated a ready report with three kept photos and two discarded originals removed. Android device retake/export verification is in progress.
3. Shared Supabase migration ledger: **complete**. A disposable database rebuilt from all 91 migrations and matched the live schema and permissions; production now records all 91, with no SQL pending. The migration PR is merged and local `main` matches `origin/main`. See `supabase/MIGRATIONS.md`. This verifies schema rebuilds; restoring customer data and uploaded files requires separate backups.
4. Guided count and duplicate-angle parity: investigate iOS versus Android badges and duplicated angles in newer property reports. Server data is the source of truth.
5. Long property names: keep the cloud status check visible in Session View.
6. Photo orientation: some upright captures appear upside down. Check how iOS and Android decide orientation and whether tilt detection is too sensitive; reproduce before changing capture or metadata handling.
7. Move Draft between iPhone and Android: verify cloud-backed photos, ownership, and a completed handoff in both directions.
8. One account, one active camera: server-enforced camera checkout on both apps, with blocking before the session picker. Revisit only after the earlier data and draft issues are stable.
9. Guided shot notes and a portal Notes page: allow notes on guided photos and review them with photos alongside active issue notes.
10. Property disappearing after first overview shot: monitor for another occurrence; investigate if it repeats.
11. Property report improvements mentioned during field testing: revisit after the capture and cross-device issues are stable.
