# Interrupted camera checkouts

Every minute the database checks occupied properties whose heartbeat and last status update are both over three minutes old. A recent camera lease, occupancy change or unfinished upload prevents automatic recovery.

## Resume before checkout expiry

A force-closed camera can have an active session ID and no saved draft ID even when originals have uploaded. The originating account and device can resume that exact occupied session with a fresh camera lease. This renews occupancy without publishing a draft or registering an exit. Save Draft & Exit still requires a verified checkpoint before the team can move the work. Once the checkout expires, the existing paused visit rules apply.

A different occupancy marker normally blocks resume. For an interrupted checkout only, the server can replace that marker during the original phone's successful claim if it belongs to the previous sealed export. Its owner and timestamps must match the completed session and upload receipt, and the current session must be newer. Recent markers, competing camera leases, locked sessions, incomplete uploads and pending cleanup block this exception. No photos, drafts or reports are removed.

## Checkout after report delivery

When a pending export becomes the matching exported session, the database checks for a leftover camera occupancy marker. It removes only a marker whose user, timestamps, sealed session, completed snapshot and upload receipt agree. Active leases, session locks, unfinished uploads and draft cleanup block the removal. A retry of a different report cannot clear a newer checkout. No timer or historical sweep runs.

For a previously exported visit, verify the property, last export ID, occupancy timestamps and revision before any repair. The database owner can use `public.release_verified_export_occupancy(property_id, session_id)` inside a transaction after locking and rechecking that exact status and marker. A false result means nothing changed. Do not manually delete a conflicting checkout.

## Before the first sync

If the checkout has an owner and device but no draft, session row, original, snapshot or upload in progress, the job preserves the checkout in `paused_capture_checkouts` with `automatic=true`. The property returns to its previous exported state or to idle. A new visit gets its own session ID. Deleted properties are skipped.

A recovery marker for the current session prevents this release. A marker for an earlier session also blocks release unless the server confirms a completed discard or an exported session for the same property. The old discard record or export remains intact.

The phone may still have offline photos. The server keeps the original session ID separate from any new visit. The original account and device can claim that exact session or publish its draft again when the property is free and there is no later completed visit. A competing camera lease or occupancy blocks the return. Separate visits are never merged automatically. Property deletion stays blocked while a checkout is preserved.

## Gallery recovery in 2.0.7

When a different visit completes and exports after the automatic pause, the database reserves the earlier ID for Gallery. It blocks late attempts to publish that ID as current work. An explicit Move Draft still follows the original ID through completion and never creates a historical copy.

When the original account opens Session View online on the original device, the app checks its local draft IDs. The phone sends the capture dates and metadata and uploads JPEG originals to the private `scoutcapture-recovered` bucket. The phone downloads each original to verify its SHA-256 digest. The server checks the manifest and object sizes before making the visit visible. Only then can the app retire its local draft. A lost acknowledgement is safe to retry.

If recovery stops, keep the app installed and the phone signed in. Refresh Session View online. A missing file, changed manifest or failed checksum keeps the local work in place. An operator can check `gallery_recoveries.verified_at` and the manifest count for the specific session. Do not restore a Gallery reservation as an operational checkout. Older app builds cannot upload a Gallery reservation. An offline original still requires its original device.

Deploy the migration and portal before distributing the new mobile builds. Check the earlier visit in Gallery by capture date, test its ZIP download, and confirm that the later exported session still supplies the current report. Include the recovered bucket and manifests in future backup planning.

## Partially uploaded visits and shared drafts

An expired camera can have a complete checkpoint and still have newer offline photos. The scheduled pass preserves the visit separately. It leaves an active lease, recent uploads, export work, conflicting ownership and manual holds alone. The original phone may resume online while the property is free. An empty second visit has no effect on this right.

The service-only Gallery view includes uploaded originals with matching property, session, shot, bucket, size and checksum metadata as soon as the visit is paused. Resuming removes this temporary listing. After a later export the original phone verifies matching bytes and uploads only missing photos. The view combines both sources by session and shot ID. No report package is created for a recovered visit.

An explicit **Save Draft & Exit** registers the local photo IDs. The server checks the latest checkpoint and cloud objects before advertising **Move Draft**. The receiving app verifies the checkpoint and media, then the server repeats the checks under a row lock. A successful transfer records both editors and devices in `draft_handoff_history`. Older personal drafts retain the same-account path. A failed or interrupted exit from an updated client stays private and becomes eligible for a pause after inactivity.

## Recovered references in a Follow-Up

The iPhone checks `verified_gallery_photo_ids` at property entry. A writer with property access receives only the recovered photo IDs and their source visit IDs. The lookup excludes pending recovery manifests and paused visits. The phone ignores a historical Guided reference only when the original property, source visit and photo ID match. An angle label alone cannot identify a recovered photo.

When investigating a return move, compare the current session's uploaded photo IDs with the checkpoint. Local metadata can also include earlier visit references. Keep all current originals and preserve any unverified local work.

## If the checkout stays occupied

An offline phone can take pictures after its last successful upload. The server cannot detect those files. When available, bring the original phone online, finish syncing and use **Save Draft & Exit** there. Avoid simultaneous work. Do not use **Clear draft and photos** to release a checkout.

For work that fails automatic recovery, a database operator can preserve a specific stale checkout after checking for ongoing field work. These manual holds require manual restoration. The database stores the previous identifiers privately and leaves the session, original images, pending photo rows and snapshots alone. The original photos on a disconnected phone still need that phone for recovery.

Use the exact property and session from the incident. Review the current revision and capture state before acting. These are psql variables.

```sql
select property_id, org_id, revision, status, active_session_id,
       draft_session_id, heartbeat_at, updated_at
from public.property_status where property_id=:'property_id';

select session_id, property_id, paused_at
from public.paused_capture_checkouts where property_id=:'property_id';
```

Use the reviewed revision as a fixed value. To preserve an interrupted checkout, execute the following only for the selected session. Expect `preserved`. An active lease, new heartbeat, changed revision or pending export blocks the operation. Investigate a refusal before retrying.

```sql
select public.set_interrupted_checkout_aside(
    :'property_id', :'session_id', :'reviewed_revision', false);
```

After separate work has finished, check the property again. Only restore to an idle or exported property. Expect `restored`. This puts the original session back under its original owner and device, so that phone can reconnect.

```sql
select public.set_interrupted_checkout_aside(
    :'property_id', :'session_id', :'reviewed_revision', true);
```

## Validation

Run `supabase/tests/20261218_recover_stale_camera_checkout.sql` and `supabase/tests/20261219_org_draft_handoff.sql` separately with psql and `ON_ERROR_STOP=1` in an empty, isolated Supabase database with all migrations applied. It creates synthetic fixtures and rolls back. The scheduled job is named `recover-expired-camera-checkouts`. To pause automatic recovery while investigating a problem, a database operator can disable that job in Supabase Cron. Existing recovered or paused sessions retain their state.
