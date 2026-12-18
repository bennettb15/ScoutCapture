# Interrupted camera checkouts

Every minute the database checks saved drafts whose checkout heartbeat and last status update are both over three minutes old. A recent camera lease, occupancy change, snapshot, session lock or unfinished upload prevents automatic recovery. A saved draft must have its original owner and device, the same active and draft session, and a current checkpoint matching every uploaded original. The check never opens an idle property for a different account.

For a match, the next Session View refresh shows the owner’s draft. A second phone on that account can use **Move Draft**. The destination must acquire the camera and verify the same complete checkpoint. Missing photos, extra uploads or a changed checkpoint block that move. The original session ID and photo history stay intact.

## If the checkout stays occupied

An offline phone can take pictures after its last successful upload. The server cannot detect those files. When available, bring the original phone online, finish syncing and use **Save Draft & Exit** there. Avoid simultaneous work. Do not use **Clear draft and photos** to release a checkout.

If the phone is unavailable and access is necessary, a database operator can preserve a specific stale checkout and allow a separate session. This requires an explicit decision after checking for ongoing field work. The scheduled job never performs this action. The database stores the previous identifiers privately and leaves the session, original images, pending photo rows and snapshots alone. Delayed status writes cannot claim the paused session. The original photos on a disconnected phone still need that phone for recovery. There is no automatic merge of separate visits.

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

Run `supabase/tests/20261218_recover_stale_camera_checkout.sql` with psql and `ON_ERROR_STOP=1` in an empty, isolated Supabase database with all migrations applied. It creates synthetic fixtures and rolls back. The scheduled job is named `recover-expired-camera-checkouts`. To pause automatic recovery while investigating a problem, a database operator can disable that job in Supabase Cron. Existing recovered or paused sessions retain their state.
