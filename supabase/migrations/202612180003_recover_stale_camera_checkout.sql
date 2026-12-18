-- A timeout ends presence, never ownership. Restore only a previously saved
-- cloud draft. A different device must still explicitly verify and move it.
alter table public.property_status add column recovered_checkout_session_id uuid;
create index property_status_occupied_checkouts on public.property_status
    (greatest(heartbeat_at, updated_at)) where status = 'occupied';

-- Caller locks property_status first. No new shots or upload intents can
-- reference the session while we hold its FOR UPDATE lock. Fail closed on
-- *any* shell, extra original, or mismatched manifest, even with equal counts.
create function public.recoverable_camera_checkpoint(p public.property_status)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    d public.sessions%rowtype;
    c public.session_snapshots%rowtype;
    ids text[];
begin
    if p.owner_user_id is null or nullif(btrim(p.owner_device_id),'') is null
       or p.draft_session_id is null or p.active_session_id is distinct from p.draft_session_id
       or p.local_draft_session_id is not null or p.pending_export_session_id is not null
       or p.status not in ('draft','occupied') then return null; end if;

    select * into d from public.sessions
    where id=p.draft_session_id and org_id=p.org_id and property_id=p.property_id
        and updated_by=p.owner_user_id and status='draft' and not is_sealed
        and completed_at is null and deleted_at is null and exported_at is null
        and first_delivered_at is null and locked_by_user_id is null
        and locked_by_device_id is null and locked_at is null for update nowait;
    if not found then return null; end if;
    if exists (select 1 from public.session_upload_intents where property_id=p.property_id
               and completed_snapshot_id is null)
       or exists (select 1 from public.discarded_capture_drafts where session_id=d.id)
       or exists (select 1 from public.draft_lock_cleanups where property_id=p.property_id
                  and (session_id=d.id or status <> 'completed'))
       or exists (select 1 from public.report_packages where session_id=d.id and deleted_at is null)
       or exists (select 1 from public.temporary_exports where session_id=d.id and deleted_at is null)
       or exists (select 1 from public.session_snapshots where session_id=d.id and deleted_at is null
                  and (snapshot_kind <> 'draft' or is_sealed or session_status is distinct from 'draft'
                       or exported_at is not null or first_delivered_at is not null))
    then return null; end if;

    select * into c from public.session_snapshots where session_id=d.id and deleted_at is null
        order by created_at desc, id desc limit 1 for share nowait;
    if not found or c.org_id <> p.org_id or c.property_id <> p.property_id
       or c.created_by is distinct from p.owner_user_id or c.created_at < d.updated_at
       or c.superseded_at is not null or c.superseded_by_snapshot_id is not null
       or c.shot_count <= 0 or c.shot_count <> c.media_manifest_count
       or c.supabase_storage_metadata_count <> c.shot_count or c.missing_local_originals_count <> 0
       or jsonb_typeof(c.manifest->'media') is distinct from 'array'
       or not exists (select 1 from storage.objects where bucket_id=c.payload_storage_bucket
                      and name=c.payload_storage_path and updated_at<=c.created_at)
    then return null; end if;

    select array_agg(distinct lower(item->>'id')) into ids
        from jsonb_array_elements(c.manifest->'media') item
        where item @> '{"storageBucketPresent":true,"storagePathPresent":true,"checksumPresent":true}';
    if jsonb_array_length(c.manifest->'media') <> c.shot_count
       or cardinality(ids) is distinct from c.shot_count or array_position(ids,null) is not null
    then return null; end if;

    perform 1 from public.shots where session_id=d.id for share nowait;
    if (select count(*) from public.shots where session_id=d.id and deleted_at is null) <> c.shot_count
       or (select count(*) from public.shots sh join storage.objects o
           on o.bucket_id=sh.storage_bucket and o.name=sh.storage_path
           where sh.session_id=d.id and sh.org_id=p.org_id and sh.property_id=p.property_id
             and sh.deleted_at is null and sh.id::text=any(ids)
             and greatest(sh.updated_at,o.updated_at) <= c.created_at and sh.upload_state='uploaded'
             and sh.storage_bucket='scoutcapture-originals' and sh.checksum_sha256 ~ '^[0-9a-fA-F]{64}$'
             and sh.storage_path like 'sessions/'||d.id::text||'/shots/'||sh.id::text||'/%'
          ) <> c.shot_count
       or (select count(*) from storage.objects where bucket_id='scoutcapture-originals'
           and name like 'sessions/'||d.id::text||'/shots/%') <> c.shot_count
    then return null; end if;
    return c.id;
end;
$$;
revoke all on function public.recoverable_camera_checkpoint(public.property_status) from public, anon, authenticated, service_role;

-- Lock a single checkout. Skip a concurrent heartbeat, transfer, upload or
-- device claim instead of waiting on the camera. Never change a live lease.
create function public.restore_stale_camera_draft(pid uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
    p public.property_status%rowtype;
    occ public.property_session_occupancy%rowtype;
    cutoff timestamptz := now() - interval '3 minutes';
begin
    select * into p from public.property_status where property_id=pid and status='occupied'
        and greatest(heartbeat_at,updated_at) < cutoff for update nowait;
    if not found or p.owner_user_id is null or p.local_draft_session_id is not null
       or p.draft_session_id is null or p.active_session_id is distinct from p.draft_session_id
    then return false; end if;
    -- Serializes lease creation through guard_capture_write, including the
    -- first ever lease when there is no user_capture_leases row yet.
    perform 1 from public.properties where id=pid and org_id=p.org_id and deleted_at is null
        for update nowait;
    if not found then return false; end if;
    perform 1 from public.user_capture_leases where user_id=p.owner_user_id for update nowait;
    if exists (select 1 from public.user_capture_leases where property_id=pid and device_id is not null
               and (expires_at > now() or updated_at >= cutoff))
    then return false; end if;
    select * into occ from public.property_session_occupancy where property_id=pid for update nowait;
    if found and (occ.org_id <> p.org_id or occ.occupied_by_user_id is distinct from p.owner_user_id
       or occ.occupied_by_device_id is distinct from p.owner_device_id
       or greatest(occ.occupied_at,occ.updated_at) >= cutoff) then return false; end if;
    if public.recoverable_camera_checkpoint(p) is null then return false; end if;
    if exists (select 1 from public.session_snapshots where session_id=p.draft_session_id
               and greatest(created_at,updated_at)>=cutoff) then return false; end if;
    if occ.property_id is not null then
        delete from public.property_session_occupancy where property_id=pid and org_id=p.org_id;
    end if;
    update public.property_status set status='draft', heartbeat_at=null,
        recovered_checkout_session_id=p.draft_session_id,
        status_reason='expired_camera_saved_draft', revision=revision+1
        where property_id=pid;
    return true;
exception when lock_not_available then return false;
end;
$$;
revoke all on function public.restore_stale_camera_draft(uuid) from public, anon, authenticated, service_role;

-- Owner transfer is a separate, explicit action. Re-check under the same locks
-- as the transfer. Never use the legacy partial recovery (which retires missing
-- shot rows) for a draft exposed by an interrupted camera.
alter function public.claim_verified_draft_recovery_v2(uuid,uuid,uuid,text,integer)
    rename to claim_saved_draft_before_checkout_recovery;
revoke all on function public.claim_saved_draft_before_checkout_recovery(uuid,uuid,uuid,text,integer)
    from public, anon, authenticated, service_role;

create function public.claim_verified_draft_recovery_v2(
    target_property_id uuid, target_session_id uuid, target_snapshot_id uuid,
    target_device_id text, expected_missing_shot_count integer
) returns text language plpgsql security definer set search_path = '' as $$
declare
    org uuid := public.property_status_assert_writer(target_property_id);
    p public.property_status%rowtype;
    device text := nullif(btrim(target_device_id),'');
begin
    select * into p from public.property_status where property_id=target_property_id
        and org_id=org for update;
    if p.recovered_checkout_session_id is null or p.status <> 'draft'
       or p.local_draft_session_id is not null
       or p.recovered_checkout_session_id is distinct from p.draft_session_id then
        return public.claim_saved_draft_before_checkout_recovery(target_property_id,
            target_session_id,target_snapshot_id,target_device_id,expected_missing_shot_count);
    end if;
    if p.owner_user_id is distinct from auth.uid() then return 'different_owner'; end if;
    if p.draft_session_id is distinct from target_session_id then return 'session_mismatch'; end if;
    if device is null or length(device)>128 then return 'invalid_actor_or_device'; end if;
    if p.owner_device_id=device then return 'already_owned'; end if;
    perform 1 from public.properties where id=p.property_id and org_id=org and deleted_at is null
        for update nowait;
    if not found then return 'session_not_recoverable'; end if;
    if expected_missing_shot_count is distinct from 0 or target_snapshot_id is null
       or public.recoverable_camera_checkpoint(p) is distinct from target_snapshot_id then
        return 'checkpoint_incomplete_or_stale';
    end if;
    -- Both apps acquire the destination camera before requesting a move.
    perform 1 from public.user_capture_leases where user_id=auth.uid()
        and property_id=p.property_id and device_id=device and expires_at>clock_timestamp()
        for update nowait;
    if not found or public.property_has_active_occupancy(p.property_id)
       or exists (select 1 from public.user_capture_leases where property_id=p.property_id
                  and user_id<>auth.uid() and device_id is not null and expires_at>clock_timestamp())
    then return 'active_occupancy'; end if;

    update public.property_status set owner_device_id=device, updated_by=auth.uid(),
        heartbeat_at=now(), status_reason='verified_cloud_draft_recovered', revision=revision+1
        where property_id=p.property_id;
    return 'claimed';
exception when lock_not_available then return 'active_occupancy';
end;
$$;
revoke all on function public.claim_verified_draft_recovery_v2(uuid,uuid,uuid,text,integer)
    from public, anon;
grant execute on function public.claim_verified_draft_recovery_v2(uuid,uuid,uuid,text,integer)
    to authenticated;

-- The older claim and pending-export RPCs treat any device belonging to the
-- same user as the owner. Fence late requests from a disconnected phone once
-- its draft is recovered. Ordinary drafts keep their previous behavior.
do $$
declare
    f regprocedure;
    definition text;
    marker constant text := 'where property_id = target_property_id
    for update;';
begin
    foreach f in array array[
        'public.claim_property_status(uuid,uuid,text,text)'::regprocedure,
        'public.set_property_status_pending_export(uuid,uuid,text,text)'::regprocedure
    ] loop
        definition := pg_get_functiondef(f);
        if array_length(string_to_array(definition,marker),1) is distinct from 2 then
            raise exception 'Review the ownership check in % before migrating', f;
        end if;
        execute replace(definition,marker,marker || $check$
    if existing.recovered_checkout_session_id is not null
       and existing.recovered_checkout_session_id=coalesce(existing.active_session_id,existing.draft_session_id)
       and existing.status in ('occupied','draft')
       and (existing.recovered_checkout_session_id is distinct from target_session_id
            or existing.owner_device_id is distinct from nullif(btrim(target_device_id),'')
            or coalesce(existing.owner_user_id,existing.updated_by) is distinct from auth.uid()) then
        raise exception 'Recovered draft ownership changed.' using errcode='42501';
    end if;$check$);
    end loop;
end;
$$;

-- Both released clients read property_status directly. A read-only refresh
-- cannot repair this row. Check only expired saved checkouts, never scan media
-- for idle properties. A concurrent writer wins, and we retry next minute.
create function public.recover_expired_camera_checkouts()
returns integer language plpgsql security definer set search_path = '' as $$
declare
    pid uuid;
    restored integer := 0;
begin
    for pid in select property_id from public.property_status
        where status='occupied' and greatest(heartbeat_at,updated_at)<now()-interval '3 minutes'
          and active_session_id=draft_session_id and local_draft_session_id is null
          and pending_export_session_id is null
    loop
        if public.restore_stale_camera_draft(pid) then restored := restored+1; end if;
    end loop;
    return restored;
end;
$$;
revoke all on function public.recover_expired_camera_checkouts() from public, anon, authenticated, service_role;
select cron.schedule('recover-expired-camera-checkouts','* * * * *',
    'select public.recover_expired_camera_checkouts()');
