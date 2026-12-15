-- Allow an explicit same-account move as soon as the draft is saved and idle.
-- A recently saved status timestamp is not an active camera lock. Session
-- coordination, occupancy, pending uploads, and cloud media still guard moves.
create or replace function public.claim_verified_draft_recovery_v2(
    target_property_id uuid,
    target_session_id uuid,
    target_snapshot_id uuid,
    target_device_id text,
    expected_missing_shot_count integer
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
    target_org_id uuid := public.property_status_assert_writer(target_property_id);
    actor_id uuid := auth.uid();
    new_device_id text := nullif(btrim(target_device_id), '');
    now_utc timestamptz := timezone('utc', now());
    stale_before timestamptz := timezone('utc', now()) - interval '10 minutes';
    current_status public.property_status%rowtype;
    draft_session public.sessions%rowtype;
    checkpoint public.session_snapshots%rowtype;
    current_occupancy public.property_session_occupancy%rowtype;
    verified_shot_count integer;
    missing_uploaded_shot_count integer;
begin
    if actor_id is null or new_device_id is null or length(new_device_id) > 128
       or expected_missing_shot_count is null or expected_missing_shot_count < 0 then
        return 'invalid_actor_or_device';
    end if;

    select * into current_status
    from public.property_status
    where property_id = target_property_id and org_id = target_org_id
    for update;
    if current_status.property_id is null or current_status.status <> 'draft' then
        return 'not_draft';
    end if;
    if current_status.draft_session_id is distinct from target_session_id
       or (current_status.local_draft_session_id is not null
           and current_status.local_draft_session_id is distinct from target_session_id) then
        return 'session_mismatch';
    end if;
    if current_status.owner_device_id = new_device_id then
        return 'already_owned';
    end if;
    if coalesce(current_status.owner_user_id, current_status.updated_by) is distinct from actor_id then
        return 'different_owner';
    end if;
    select * into draft_session
    from public.sessions
    where id = target_session_id and property_id = target_property_id
      and org_id = target_org_id and deleted_at is null
    for update;
    if draft_session.id is null or draft_session.status <> 'draft'
       or coalesce(draft_session.is_sealed, false)
       or draft_session.updated_by is distinct from actor_id then
        return 'session_not_recoverable';
    end if;
    if draft_session.locked_by_user_id is not null
       and draft_session.locked_by_user_id <> actor_id then
        return 'session_other_owner';
    end if;
    if (draft_session.locked_by_user_id is not null
        or nullif(btrim(coalesce(draft_session.locked_by_device_id, '')), '') is not null
        or draft_session.locked_at is not null)
       and (draft_session.locked_at is null or draft_session.locked_at >= stale_before) then
        return 'recent_session_lock';
    end if;

    select * into checkpoint
    from public.session_snapshots
    where id = target_snapshot_id and property_id = target_property_id
      and session_id = target_session_id and org_id = target_org_id
      and snapshot_kind = 'draft' and session_status = 'draft'
      and is_sealed = false and deleted_at is null
      and created_by = actor_id
    for share;
    if checkpoint.id is null
       or checkpoint.created_at < draft_session.updated_at
       or checkpoint.shot_count < 0
       or checkpoint.media_manifest_count <> checkpoint.shot_count
       or checkpoint.supabase_storage_metadata_count <> checkpoint.shot_count
       or checkpoint.missing_local_originals_count <> 0
       or checkpoint.payload_storage_bucket <> 'scoutcapture-session-snapshots'
       or checkpoint.payload_byte_size <= 0
       or length(checkpoint.snapshot_payload_sha256) <> 64 then
        return 'checkpoint_incomplete_or_stale';
    end if;
    if not exists (
        select 1 from storage.objects object_row
        where object_row.bucket_id = checkpoint.payload_storage_bucket
          and object_row.name = checkpoint.payload_storage_path
    ) then
        return 'checkpoint_payload_missing';
    end if;
    select count(*) into verified_shot_count
    from public.shots shot
    join storage.objects original
      on original.bucket_id = shot.storage_bucket
     and original.name = shot.storage_path
    where shot.session_id = target_session_id and shot.property_id = target_property_id
      and shot.org_id = target_org_id and shot.deleted_at is null
      and shot.upload_state = 'uploaded'
      and shot.storage_bucket = 'scoutcapture-originals'
      and length(shot.checksum_sha256) = 64;
    select count(*) into missing_uploaded_shot_count
    from public.shots shot
    left join storage.objects original
      on original.bucket_id = shot.storage_bucket
     and original.name = shot.storage_path
    where shot.session_id = target_session_id and shot.property_id = target_property_id
      and shot.org_id = target_org_id and shot.deleted_at is null
      and shot.upload_state = 'uploaded'
      and shot.storage_bucket = 'scoutcapture-originals'
      and length(shot.checksum_sha256) = 64
      and original.id is null;
    if missing_uploaded_shot_count <> expected_missing_shot_count
       or verified_shot_count + missing_uploaded_shot_count <> checkpoint.shot_count then
        return 'originals_incomplete_or_changed';
    end if;
    if exists (
        select 1 from public.session_upload_intents intent
        where intent.session_id = target_session_id
          and intent.org_id = target_org_id
          and intent.completed_snapshot_id is null
    ) then
        return 'upload_in_progress';
    end if;

    select * into current_occupancy
    from public.property_session_occupancy
    where property_id = target_property_id and org_id = target_org_id
    for update;
    if current_occupancy.property_id is not null then
        if current_occupancy.occupied_by_user_id is distinct from actor_id
           or current_occupancy.updated_at >= stale_before then
            return 'active_occupancy';
        end if;
        delete from public.property_session_occupancy
        where property_id = target_property_id and org_id = target_org_id;
    end if;

    if draft_session.locked_by_user_id is not null
       or nullif(btrim(coalesce(draft_session.locked_by_device_id, '')), '') is not null
       or draft_session.locked_at is not null then
        update public.sessions
        set locked_by_user_id = null,
            locked_by_device_id = null,
            locked_at = null,
            updated_by = actor_id,
            revision = revision + 1
        where id = target_session_id;
    end if;

    -- The report handoff reads every nondeleted shot row. Retire shells that
    -- never uploaded and originals independently confirmed absent in Storage.
    update public.shots
    set deleted_at = now_utc,
        updated_at = now_utc,
        updated_by = actor_id,
        last_upload_error = 'recovery_original_not_uploaded',
        revision = revision + 1
    where session_id = target_session_id and property_id = target_property_id
      and org_id = target_org_id and deleted_at is null
      and (
        upload_state <> 'uploaded'
        or (
            upload_state = 'uploaded' and storage_bucket = 'scoutcapture-originals'
            and length(checksum_sha256) = 64
            and not exists (
                select 1 from storage.objects original
                where original.bucket_id = shots.storage_bucket
                  and original.name = shots.storage_path
            )
        )
      );

    update public.property_status
    set owner_user_id = actor_id,
        owner_device_id = new_device_id,
        active_session_id = target_session_id,
        draft_session_id = target_session_id,
        local_draft_session_id = null,
        heartbeat_at = now_utc,
        updated_at = now_utc,
        updated_by = actor_id,
        status_reason = 'verified_cloud_draft_recovered',
        revision = revision + 1
    where property_id = target_property_id and org_id = target_org_id;
    return 'claimed';
end;
$$;

revoke all on function public.claim_verified_draft_recovery_v2(uuid, uuid, uuid, text, integer) from public, anon;
grant execute on function public.claim_verified_draft_recovery_v2(uuid, uuid, uuid, text, integer) to authenticated;
