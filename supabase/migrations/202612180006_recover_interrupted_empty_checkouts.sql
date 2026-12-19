-- A phone that disappeared before its first sync may still have local photos.
-- Preserve the checkout identity, without inventing a draft or a terminal event.
alter table public.paused_capture_checkouts
    add column automatic boolean not null default false;
create index paused_capture_checkouts_property on public.paused_capture_checkouts(property_id);

create function public.pause_expired_empty_checkout(pid uuid)
returns boolean language plpgsql set search_path = '' as $$
declare
    p public.property_status%rowtype;
    sid uuid;
begin
    select * into p from public.property_status where property_id=pid for update nowait;
    sid := p.active_session_id;
    if sid is null or p.status <> 'occupied' or p.draft_session_id is not null
       or p.local_draft_session_id is not null or p.pending_export_session_id is not null
       or p.recovered_checkout_session_id is not null or p.last_exported_session_id=sid
       or greatest(p.heartbeat_at,p.updated_at)>=now()-interval '3 minutes'
    then return false; end if;

    -- Serialize with new leases, occupancy and session creation. The normal
    -- preservation procedure rechecks the revision and all activity guards.
    perform 1 from public.properties where id=pid and org_id=p.org_id and deleted_at is null
        for update nowait;
    if not found or exists(select from public.sessions where id=sid)
       or exists(select from public.shots where session_id=sid)
       or exists(select from public.session_snapshots where session_id=sid)
       or exists(select from public.session_upload_intents where session_id=sid)
       or exists(select from storage.objects where bucket_id='scoutcapture-originals'
                 and name like 'sessions/'||sid||'/%')
       or exists(select from storage.objects where bucket_id='scoutcapture-session-snapshots'
                 and name like 'orgs/'||p.org_id||'/properties/'||pid||'/sessions/'||sid||'/%')
    then return false; end if;
    if public.set_interrupted_checkout_aside(pid,sid,p.revision,false) is distinct from 'preserved'
    then return false; end if;
    update public.paused_capture_checkouts set automatic=true where session_id=sid;
    return true;
exception when lock_not_available then return false;
end;
$$;
revoke all on function public.pause_expired_empty_checkout(uuid)
    from public, anon, authenticated, service_role;

-- Allow only an authenticated return from the original phone to a free
-- property. Keep manual holds and late writes during a different visit fenced.
create or replace function public.guard_paused_checkout() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
    held public.paused_capture_checkouts%rowtype;
begin
    if tg_table_name='properties' then
        if exists(select from public.paused_capture_checkouts where property_id=old.id) then
            raise exception 'Restore the interrupted capture before deleting this property.';
        end if;
        return new;
    end if;
    for held in select * from public.paused_capture_checkouts where session_id in
        (new.active_session_id, new.draft_session_id, new.local_draft_session_id,
         new.pending_export_session_id, new.last_exported_session_id)
    loop
        if not held.automatic or held.property_id<>new.property_id or held.org_id<>new.org_id
           or held.owner_user_id is distinct from auth.uid()
           or held.owner_user_id is distinct from new.updated_by
           or held.owner_device_id is distinct from new.owner_device_id
           or (new.owner_user_id is not null and new.owner_user_id<>held.owner_user_id)
           or new.status not in ('occupied','draft')
           or new.active_session_id is distinct from held.session_id
           or (new.draft_session_id is not null and new.draft_session_id<>held.session_id)
           or (new.local_draft_session_id is not null and new.local_draft_session_id<>held.session_id)
           or new.pending_export_session_id is not null or new.last_exported_session_id=held.session_id
           or exists(select from public.sessions where id=held.session_id and
                (property_id<>held.property_id or org_id<>held.org_id or status is distinct from 'draft'
                 or is_sealed or completed_at is not null or deleted_at is not null
                 or exported_at is not null or first_delivered_at is not null))
           or not exists(select from public.property_status s where s.property_id=held.property_id
                and s.org_id=held.org_id and s.status in ('idle','exported')
                and s.active_session_id is null and s.draft_session_id is null
                and s.local_draft_session_id is null and s.pending_export_session_id is null
                for update)
           or exists(select from public.user_capture_leases where property_id=held.property_id
                and device_id is not null and expires_at>now()
                and (device_id<>held.owner_device_id or user_id<>held.owner_user_id))
           or exists(select from public.property_session_occupancy where property_id=held.property_id
                and (occupied_by_device_id is distinct from held.owner_device_id
                     or occupied_by_user_id is distinct from held.owner_user_id))
        then raise exception 'This interrupted capture is preserved separately. Restore it first.';
        end if;
        -- INSERT ... ON CONFLICT runs both triggers. Consume only on the
        -- actual update of the locked free row, in the same transaction.
        if tg_op='UPDATE' then
            delete from public.paused_capture_checkouts where session_id=held.session_id;
        end if;
    end loop;
    return new;
end;
$$;

create or replace function public.recover_expired_camera_checkouts()
returns integer language plpgsql security definer set search_path = '' as $$
declare
    candidate record;
    restored integer := 0;
begin
    for candidate in select property_id, draft_session_id from public.property_status
        where status='occupied' and greatest(heartbeat_at,updated_at)<now()-interval '3 minutes'
          and active_session_id is not null and local_draft_session_id is null
          and (draft_session_id is null or active_session_id=draft_session_id)
          and pending_export_session_id is null
    loop
        if candidate.draft_session_id is not null then
            if public.restore_stale_camera_draft(candidate.property_id) then restored := restored+1; end if;
        elsif public.pause_expired_empty_checkout(candidate.property_id) then
            restored := restored+1;
        end if;
    end loop;
    return restored;
end;
$$;
