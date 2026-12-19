-- A resumed camera also owns a property_session_occupancy row. Neither
-- finishing the report nor releasing the per-user camera lease removes it.
-- Serialize with the same property row as a new visit. Never infer expiry
-- from age or let a delayed completion clear another visit's checkout.
create function public.release_verified_export_occupancy(pid uuid, sid uuid)
returns boolean language plpgsql security invoker set search_path='' as $$
declare
    p public.property_status%rowtype;
    o public.property_session_occupancy%rowtype;
begin
    select * into p from public.property_status where property_id=pid for update;
    if not found or sid is null or p.status is distinct from 'exported'
       or p.last_exported_session_id is distinct from sid
       or p.active_session_id is not null or p.draft_session_id is not null
       or (p.local_draft_session_id is not null and p.local_draft_session_id<>sid)
       or p.pending_export_session_id is not null or p.owner_user_id is not null
       or p.owner_device_id is not null or p.heartbeat_at is not null
    then return false; end if;

    select * into o from public.property_session_occupancy
        where property_id=pid and org_id=p.org_id for update;
    if not found or o.occupied_at is null or o.occupied_by_user_id is null
       or nullif(btrim(o.occupied_by_device_id),'') is null
       or o.updated_by is distinct from o.occupied_by_user_id
    then return false; end if;

    -- A sealed receipt must identify this property, visit and uploader.
    -- The marker has no session ID, so both timestamps must fit that visit.
    if not exists (
        select from public.sessions e
        join public.session_upload_intents i on i.session_id=e.id
            and i.property_id=e.property_id and i.org_id=e.org_id
        join public.session_snapshots c on c.id=i.completed_snapshot_id
            and c.property_id=e.property_id and c.org_id=e.org_id and c.session_id=e.id
        where e.id=sid and e.org_id=p.org_id and e.property_id=pid
          and e.status='completed' and e.is_sealed and e.deleted_at is null
          and e.completed_at<=e.exported_at and e.updated_by=o.occupied_by_user_id
          and o.occupied_at>=e.started_at and greatest(o.occupied_at,o.updated_at)<=e.completed_at
          and i.owner_user_id=o.occupied_by_user_id and c.created_by=o.occupied_by_user_id
          and c.snapshot_kind='completed' and c.session_status='completed'
          and c.shot_count=i.expected_shot_count and c.is_sealed and c.deleted_at is null
    ) or exists (select from public.user_capture_leases where property_id=pid
                 and device_id is not null and expires_at>clock_timestamp())
      or exists (select from public.sessions where property_id=pid and deleted_at is null
                 and (locked_at is not null or locked_by_device_id is not null or locked_by_user_id is not null))
      or exists (select from public.session_upload_intents where property_id=pid and completed_snapshot_id is null)
      or exists (select from public.draft_lock_cleanups where property_id=pid and status<>'completed')
    then return false; end if;

    delete from public.property_session_occupancy where property_id=pid and org_id=p.org_id;
    return found;
end;
$$;
revoke all on function public.release_verified_export_occupancy(uuid,uuid)
    from public,anon,authenticated,service_role;

-- Both the report worker and the app RPC finish by updating this row.
-- Ignore rebuilds, retries of an old export and paused visit restoration.
create function public.on_verified_export_occupancy()
returns trigger language plpgsql security definer set search_path='' as $$
begin
    perform public.release_verified_export_occupancy(new.property_id,new.last_exported_session_id);
    return new;
end;
$$;
revoke all on function public.on_verified_export_occupancy() from public,anon,authenticated,service_role;
create trigger release_verified_export_occupancy
    after update of status on public.property_status
    for each row when (old.status='pending_export' and new.status='exported'
        and old.pending_export_session_id=new.last_exported_session_id)
    execute function public.on_verified_export_occupancy();
