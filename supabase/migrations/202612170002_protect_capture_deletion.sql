-- An idle camera and an abandoned draft are different things. The property
-- status survives Save & Exit even when no session or occupancy row exists.
create table public.discarded_capture_drafts (
    session_id uuid primary key,
    property_id uuid not null references public.properties(id) on delete cascade,
    discarded_by uuid not null,
    device_id text not null,
    discarded_at timestamptz not null default now()
);
alter table public.discarded_capture_drafts enable row level security;
revoke all on public.discarded_capture_drafts from public, anon, authenticated;

-- Serialize creation of a new checkout with the property update. An expired
-- heartbeat alone never proves that another phone has no unsynced photos.
create function public.guard_capture_write() returns trigger
language plpgsql security definer set search_path = public as $$
declare
    sid uuid;
begin
    if tg_table_name = 'property_status' then
        if new.status not in ('draft','occupied','pending_export') then return new; end if;
        sid := coalesce(new.draft_session_id, new.active_session_id, new.pending_export_session_id);
    elsif tg_table_name = 'user_capture_leases' then
        if new.property_id is null or new.device_id is null then return new; end if;
    elsif tg_table_name = 'sessions' then
        sid := new.id;
    elsif tg_table_name in ('shots','session_snapshots') then
        sid := new.session_id;
    end if;
    if tg_table_name in ('property_status','user_capture_leases','property_session_occupancy') then
        perform 1 from public.properties where id = new.property_id and deleted_at is null for share;
        if not found then raise exception 'This property is unavailable.'; end if;
    end if;
    if sid is not null and exists (select 1 from public.discarded_capture_drafts where session_id = sid) then
        raise exception 'This draft has been discarded.';
    end if;
    return new;
end;
$$;
revoke all on function public.guard_capture_write() from public, anon, authenticated;

create trigger guard_capture_status before insert or update of status, property_id, active_session_id, draft_session_id, local_draft_session_id, pending_export_session_id
    on public.property_status
    for each row execute function public.guard_capture_write();
create trigger guard_capture_occupancy before insert or update of property_id, occupied_by_device_id
    on public.property_session_occupancy
    for each row execute function public.guard_capture_write();
create trigger guard_capture_lease before insert or update of property_id, device_id, generation
    on public.user_capture_leases
    for each row execute function public.guard_capture_write();
create trigger guard_discarded_session before insert or update of id, deleted_at
    on public.sessions
    for each row when (new.deleted_at is null) execute function public.guard_capture_write();
create trigger guard_discarded_shot before insert or update of session_id, deleted_at
    on public.shots
    for each row when (new.deleted_at is null) execute function public.guard_capture_write();
create trigger guard_discarded_snapshot before insert or update of session_id, deleted_at
    on public.session_snapshots
    for each row when (new.deleted_at is null) execute function public.guard_capture_write();

-- Trigger at the actual write, including callers with a stale menu. Preserve
-- the existing soft-delete functions' authorization, restore, and audit rules.
create function public.protect_capture_deletion() returns trigger
language plpgsql security definer set search_path = public as $$
declare
    pid uuid;
    state public.property_status%rowtype;
begin
    if tg_table_name = 'properties' then
        pid := old.id;
    else
        pid := old.property_id;
        if current_setting('app.draft_cleanup_finalizing', true) = 'on'
            or exists (select 1 from public.discarded_capture_drafts
                where session_id = old.id and property_id = pid) then return new; end if;
        if old.locked_by_user_id is not null or nullif(btrim(old.locked_by_device_id),'') is not null
           or old.locked_at is not null or old.status = 'draft' then
            raise exception 'Complete or discard the draft before deleting.';
        end if;
    end if;
    -- The property update holds the row lock paired with guard_capture_write.
    -- Read status without taking the checkout locks in reverse order.
    select * into state from public.property_status where property_id = pid;
    if state.status in ('occupied','draft','pending_export') or state.draft_session_id is not null
        or state.local_draft_session_id is not null or state.pending_export_session_id is not null
        or exists (select 1 from public.user_capture_leases where property_id = pid
            and device_id is not null and expires_at > clock_timestamp())
        or public.property_has_active_occupancy(pid)
        or exists (select 1 from public.session_upload_intents where property_id = pid and completed_snapshot_id is null)
        or exists (select 1 from public.sessions s where s.property_id = pid and s.deleted_at is null
            and s.status = 'draft' and not s.is_sealed
            and (s.locked_by_user_id is not null or nullif(btrim(s.locked_by_device_id),'') is not null
                or exists (select 1 from public.shots where session_id = s.id and deleted_at is null))) then
        raise exception 'This property is in use. Finish or discard the draft before deleting.';
    end if;
    return new;
end;
$$;
revoke all on function public.protect_capture_deletion() from public, anon, authenticated;
create trigger protect_property_deletion before update of deleted_at on public.properties
    for each row when (old.deleted_at is null and new.deleted_at is not null)
    execute function public.protect_capture_deletion();
create trigger protect_session_deletion before update of deleted_at on public.sessions
    for each row when (old.deleted_at is null and new.deleted_at is not null)
    execute function public.protect_capture_deletion();

-- Older clients can attempt an ordinary checkout release before deletion.
-- A matching account does not entitle another phone to clear this checkout.
create or replace function public.release_property_status_if_owner(
    target_property_id uuid, target_device_id text, target_status_reason text default 'release_if_owner'
) returns public.property_status
language plpgsql security definer set search_path = public as $$
declare
    target_org_id uuid := public.property_status_assert_writer(target_property_id);
    existing public.property_status%rowtype;
begin
    select * into existing from public.property_status where property_id = target_property_id for update;
    if existing.status in ('occupied','draft') then
        if existing.org_id is distinct from target_org_id
           or (existing.owner_user_id is not null and existing.owner_user_id <> auth.uid())
           or (nullif(btrim(existing.owner_device_id),'') is not null
               and btrim(existing.owner_device_id) is distinct from nullif(btrim(target_device_id),''))
           or (existing.local_draft_session_id is not null and existing.updated_by is distinct from auth.uid())
           or not public.property_status_actor_owns(existing.owner_user_id, existing.owner_device_id, target_device_id)
        then raise exception 'Only the owning device can release this property.' using errcode = '42501'; end if;
        if existing.status = 'draft' and existing.local_draft_session_id = existing.draft_session_id then
            return existing;
        end if;
    end if;
    return public.release_property_status_if_owner_core(target_property_id, target_device_id, target_status_reason);
end;
$$;

-- Discard exactly the authenticated device's saved visit. Keep previous visits,
-- report files and shared notes intact. No hard deletion of Storage objects.
create function public.discard_saved_capture_draft(
    target_property_id uuid, target_session_id uuid, target_device_id text
) returns public.property_status
language plpgsql security definer set search_path = public as $$
declare
    oid_org uuid := public.property_status_assert_writer(target_property_id);
    actor uuid := auth.uid();
    device text := nullif(btrim(target_device_id),'');
    state public.property_status%rowtype;
    visit public.sessions%rowtype;
begin
    if actor is null or device is null or target_session_id is null then raise exception 'Missing draft identity'; end if;
    perform 1 from public.properties where id = target_property_id and org_id = oid_org
        and deleted_at is null for update;
    if not found then raise exception 'Property unavailable'; end if;
    select * into state from public.property_status where property_id = target_property_id
        and org_id = oid_org for update;
    if not found then raise exception 'Draft unavailable'; end if;
    if exists (select 1 from public.discarded_capture_drafts where session_id = target_session_id
        and property_id = target_property_id and discarded_by = actor and device_id = device)
        and state.status in ('idle','exported') then return state; end if;
    if state.status <> 'draft' or state.draft_session_id is distinct from target_session_id
       or (state.local_draft_session_id is not null and state.local_draft_session_id <> target_session_id)
       or (state.active_session_id is not null and state.active_session_id <> target_session_id)
       or state.pending_export_session_id is not null or state.last_exported_session_id = target_session_id
       or coalesce(state.owner_user_id, state.updated_by) is distinct from actor
       or nullif(btrim(state.owner_device_id),'') is distinct from device then
        raise exception 'Draft ownership or status changed' using errcode = '42501';
    end if;
    select * into visit from public.sessions where id = target_session_id for update;
    if (visit.id is null and state.local_draft_session_id is distinct from target_session_id)
       or (visit.id is not null and (visit.property_id <> target_property_id or visit.org_id <> oid_org
          or visit.status <> 'draft' or visit.deleted_at is not null or visit.is_sealed
          or visit.completed_at is not null or visit.exported_at is not null or visit.first_delivered_at is not null
          or (visit.locked_by_user_id is not null and visit.locked_by_user_id <> actor)
          or (nullif(btrim(visit.locked_by_device_id),'') is not null and btrim(visit.locked_by_device_id) <> device)))
       or public.property_has_active_occupancy(target_property_id)
       or exists (select 1 from public.user_capture_leases where property_id = target_property_id
           and device_id is not null and expires_at > clock_timestamp())
       or exists (select 1 from public.session_upload_intents where session_id = target_session_id)
       or exists (select 1 from public.report_packages where session_id = target_session_id and deleted_at is null)
       or exists (select 1 from public.temporary_exports where session_id = target_session_id and deleted_at is null)
       or exists (select 1 from public.session_snapshots where session_id = target_session_id and deleted_at is null
          and (snapshot_kind is distinct from 'draft' or session_status is distinct from 'draft'
               or is_sealed is distinct from false or exported_at is not null or first_delivered_at is not null))
    then raise exception 'Draft is active, complete, or uploading'; end if;

    insert into public.discarded_capture_drafts(session_id,property_id,discarded_by,device_id)
        values (target_session_id,target_property_id,actor,device);
    update public.session_snapshots set deleted_at = now(), updated_by = actor, revision = revision + 1
        where session_id = target_session_id and org_id = oid_org and deleted_at is null;
    update public.shots set deleted_at = now(), updated_by = actor, revision = revision + 1
        where session_id = target_session_id and org_id = oid_org and deleted_at is null;
    update public.sessions set status = 'abandoned', deleted_at = now(), completed_at = now(),
        updated_by = actor, locked_by_user_id = null, locked_by_device_id = null, locked_at = null,
        revision = revision + 1 where id = target_session_id and property_id = target_property_id;
    update public.property_status set status = case when last_exported_session_id is null then 'idle' else 'exported' end,
        active_session_id = null, draft_session_id = null, local_draft_session_id = null,
        pending_export_session_id = null, owner_user_id = null, owner_device_id = null, heartbeat_at = null,
        updated_by = actor, status_reason = 'capture_draft_discarded', revision = revision + 1
        where property_id = target_property_id returning * into state;
    return state;
end;
$$;
revoke all on function public.discard_saved_capture_draft(uuid,uuid,text) from public, anon;
grant execute on function public.discard_saved_capture_draft(uuid,uuid,text) to authenticated;

-- Only reversible session deletions belong in Recently Deleted.
create or replace function public.fetch_recently_deleted_sessions(
    target_org_id uuid,
    target_property_id uuid default null
)
returns table (
    id uuid, org_id uuid, property_id uuid, status text,
    started_at timestamptz, ended_at timestamptz, exported_at timestamptz,
    is_sealed boolean, first_delivered_at timestamptz,
    re_export_expires_at timestamptz, notes text,
    deleted_at timestamptz, updated_at timestamptz,
    updated_by uuid, revision bigint
)
language plpgsql
security definer
set search_path = public
as $$
begin
    if auth.uid() is null then
        raise exception 'Authenticated user required.' using errcode = '28000';
    end if;

    if not public.has_org_role(target_org_id, array['owner', 'manager']) then
        raise exception 'Only an owner or manager can fetch recently deleted sessions.' using errcode = '42501';
    end if;

    if target_property_id is not null
       and not public.has_property_access(target_org_id, target_property_id) then
        raise exception 'Session property access required.' using errcode = '42501';
    end if;

    return query
    select session_row.id, session_row.org_id, session_row.property_id,
           session_row.status, session_row.started_at,
           session_row.completed_at as ended_at, session_row.exported_at,
           session_row.is_sealed, session_row.first_delivered_at,
           session_row.re_export_expires_at, session_row.notes,
           session_row.deleted_at, session_row.updated_at,
           session_row.updated_by, session_row.revision
    from public.sessions session_row
    where session_row.org_id = target_org_id
      and session_row.deleted_at > now() - interval '30 days'
      and not exists (select 1 from public.discarded_capture_drafts d where d.session_id = session_row.id)
      and (target_property_id is null or session_row.property_id = target_property_id)
      and public.has_property_access(target_org_id, session_row.property_id)
    order by session_row.deleted_at desc, session_row.updated_at desc, session_row.id;
end;
$$;
