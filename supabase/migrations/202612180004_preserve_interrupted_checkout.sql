-- Exceptional path only, never invoked by the timer or mobile clients.
-- An operator can set aside an abandoned checkout when its original device
-- is unavailable. Keep even device-only IDs. No discard/terminal marker.
create table public.paused_capture_checkouts (
    session_id uuid primary key,
    property_id uuid not null references public.properties(id),
    org_id uuid not null references public.orgs(id),
    owner_user_id uuid not null,
    owner_device_id text not null,
    draft_session_id uuid,
    local_draft_session_id uuid,
    paused_at timestamptz not null default now()
);
alter table public.paused_capture_checkouts enable row level security;
revoke all on public.paused_capture_checkouts from public, anon, authenticated, service_role;

-- Do not let a delayed save, status rebuild, or export of a suspended visit
-- replace a new checkout. Keep media and draft payload uploads independent.
create function public.guard_paused_checkout() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    if tg_table_name='properties' then
        if exists(select 1 from public.paused_capture_checkouts where property_id=old.id) then
            raise exception 'Restore the interrupted capture before deleting this property.';
        end if;
    elsif exists(select 1 from public.paused_capture_checkouts where session_id in
            (new.active_session_id, new.draft_session_id, new.local_draft_session_id,
             new.pending_export_session_id, new.last_exported_session_id)) then
        raise exception 'This interrupted capture is preserved separately. Restore it first.';
    end if;
    return new;
end;
$$;
revoke all on function public.guard_paused_checkout() from public, anon, authenticated, service_role;
create trigger prevent_paused_checkout_reclaim before insert or update of status, active_session_id,
    draft_session_id, local_draft_session_id, pending_export_session_id, last_exported_session_id
    on public.property_status for each row execute function public.guard_paused_checkout();
create trigger protect_paused_checkout before update of deleted_at on public.properties
    for each row when (old.deleted_at is null and new.deleted_at is not null)
    execute function public.guard_paused_checkout();

-- DB operator only. Require a reviewed property, session and revision, and
-- fail if a lease, checkpoint or upload started in the meantime.
create function public.set_interrupted_checkout_aside(
    pid uuid, sid uuid, expected_revision bigint, restore boolean
) returns text language plpgsql set search_path = '' as $$
declare
    p public.property_status%rowtype;
    held public.paused_capture_checkouts%rowtype;
    occ public.property_session_occupancy%rowtype;
    d public.sessions%rowtype;
    cutoff timestamptz := now()-interval '3 minutes';
begin
    if restore is null or sid is null or expected_revision is null then return 'invalid_request'; end if;
    select * into p from public.property_status where property_id=pid and revision=expected_revision for update nowait;
    if not found then return 'status_changed'; end if;
    perform 1 from public.properties where id=pid and org_id=p.org_id and deleted_at is null for update nowait;
    if not found then return 'property_unavailable'; end if;
    select * into held from public.paused_capture_checkouts where session_id=sid for update nowait;
    if restore then
        if held.property_id is distinct from pid or held.org_id is distinct from p.org_id
           or p.status not in ('idle','exported') or p.active_session_id is not null
           or p.draft_session_id is not null or p.local_draft_session_id is not null
        then return 'cannot_restore'; end if;
    elsif held.session_id is not null or p.status<>'occupied' or p.active_session_id is distinct from sid
       or p.owner_user_id is null or nullif(btrim(p.owner_device_id),'') is null
       or greatest(p.updated_at,p.heartbeat_at)>=cutoff
       or (p.draft_session_id is not null and p.draft_session_id<>sid)
       or (p.local_draft_session_id is not null and p.local_draft_session_id<>sid)
    then return 'not_stale_checkout'; end if;

    perform 1 from public.user_capture_leases where property_id=pid for update nowait;
    select * into d from public.sessions where id=sid for update nowait;
    select * into occ from public.property_session_occupancy where property_id=pid for update nowait;
    if p.pending_export_session_id is not null
       or exists (select 1 from public.user_capture_leases where property_id=pid and device_id is not null
                  and (expires_at>now() or updated_at>=cutoff))
       or (occ.property_id is not null and (restore or occ.org_id<>p.org_id
           or occ.occupied_by_user_id is distinct from p.owner_user_id
           or occ.occupied_by_device_id is distinct from p.owner_device_id
           or greatest(occ.occupied_at,occ.updated_at)>=cutoff))
       or (d.id is not null and (d.org_id<>p.org_id or d.property_id<>pid
           or d.status is distinct from 'draft' or d.is_sealed or d.deleted_at is not null
           or d.completed_at is not null or d.exported_at is not null or d.first_delivered_at is not null
           or d.locked_at is not null or d.locked_by_user_id is not null or d.locked_by_device_id is not null
           or (not restore and d.updated_at>=cutoff)))
       or exists (select 1 from public.session_upload_intents where property_id=pid and completed_snapshot_id is null)
       or exists (select 1 from public.draft_lock_cleanups where property_id=pid and status<>'completed')
       or exists (select 1 from public.discarded_capture_drafts where session_id=sid)
       or exists (select 1 from public.session_snapshots where session_id=sid and deleted_at is null
                  and (is_sealed or snapshot_kind<>'draft' or (not restore and updated_at>=cutoff)))
       or exists (select 1 from public.shots where session_id=sid and not restore and updated_at>=cutoff)
       or exists (select 1 from storage.objects where not restore and bucket_id='scoutcapture-originals'
                  and name like 'sessions/'||sid::text||'/shots/%' and updated_at>=cutoff)
    then return 'protected_work'; end if;

    if restore then
        delete from public.paused_capture_checkouts where session_id=sid;
        update public.property_status set status='occupied', active_session_id=sid,
            draft_session_id=held.draft_session_id, local_draft_session_id=held.local_draft_session_id,
            owner_user_id=held.owner_user_id, owner_device_id=held.owner_device_id,
            updated_by=held.owner_user_id, heartbeat_at=null, revision=revision+1,
            status_reason='interrupted_checkout_restored' where property_id=pid;
        return 'restored';
    end if;

    insert into public.paused_capture_checkouts(session_id,property_id,org_id,owner_user_id,
        owner_device_id,draft_session_id,local_draft_session_id)
    values(sid,pid,p.org_id,p.owner_user_id,p.owner_device_id,p.draft_session_id,p.local_draft_session_id);
    delete from public.property_session_occupancy where property_id=pid;
    update public.property_status set status=case when last_exported_session_id is null then 'idle' else 'exported' end,
        active_session_id=null, draft_session_id=null, local_draft_session_id=null, recovered_checkout_session_id=null,
        owner_user_id=null, owner_device_id=null, heartbeat_at=null, revision=revision+1,
        status_reason='interrupted_checkout_preserved' where property_id=pid;
    return 'preserved';
exception when lock_not_available then return 'busy';
end;
$$;
revoke all on function public.set_interrupted_checkout_aside(uuid,uuid,bigint,boolean)
    from public, anon, authenticated, service_role;

-- Both legacy selectors look across ALL drafts for a property. Exclude
-- paused sessions in their selection, before ORDER BY and LIMIT. Keep all
-- other predicates, return types and grants intact. Stop on schema drift.
do $$
declare
    f regprocedure;
    definition text;
    predicate constant text := 'and session_row.status = ''draft''';
begin
    foreach f in array array[
        'public.rebuild_property_status_core(uuid,text)'::regprocedure,
        'public.release_property_status_if_owner_core(uuid,text,text)'::regprocedure
    ] loop
        definition := pg_get_functiondef(f);
        if array_length(string_to_array(definition,predicate),1) is distinct from 2 then
            raise exception 'Review the draft selector in % before migrating',f;
        end if;
        execute replace(definition, predicate, predicate || '
      and not exists (select 1 from public.paused_capture_checkouts paused
                      where paused.session_id=session_row.id)');
    end loop;
end;
$$;
