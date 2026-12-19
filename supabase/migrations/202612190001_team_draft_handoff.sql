-- A camera exit and a matching, complete cloud checkpoint are independent facts.
create table public.draft_handoff_exits (
    session_id uuid primary key, property_id uuid not null references public.properties(id) on delete cascade,
    org_id uuid not null references public.orgs(id), source_user uuid not null, source_device text not null,
    expected_ids uuid[] not null, snapshot_id uuid, requested_at timestamptz not null default clock_timestamp()
);
create table public.draft_handoff_history (
    id bigint generated always as identity primary key,
    org_id uuid not null references public.orgs(id),
    property_id uuid not null references public.properties(id) on delete cascade,
    session_id uuid not null, snapshot_id uuid not null,
    from_user uuid not null, to_user uuid not null, from_device text not null, to_device text not null,
    moved_at timestamptz not null default clock_timestamp()
);
create index handoff_history_session on public.draft_handoff_history(session_id,id);
alter table public.draft_handoff_exits enable row level security;
alter table public.draft_handoff_history enable row level security;
revoke all on public.draft_handoff_exits,public.draft_handoff_history from public,anon,authenticated;
grant select on public.draft_handoff_history to service_role;

create function public.expire_draft_handoff() returns trigger
language plpgsql security definer set search_path='' as $$
begin
    if old.draft_session_id is not null and (new.status<>'draft'
       or new.draft_session_id is distinct from old.draft_session_id
       or new.owner_device_id is distinct from old.owner_device_id
       or coalesce(new.owner_user_id,new.updated_by) is distinct from coalesce(old.owner_user_id,old.updated_by)) then
        delete from public.draft_handoff_exits where session_id=old.draft_session_id;
    end if;
    return new;
end;
$$;
revoke all on function public.expire_draft_handoff() from public,anon,authenticated;
create trigger expire_draft_handoff after update on public.property_status
    for each row execute function public.expire_draft_handoff();

create function public.register_draft_exit(pid uuid,sid uuid,device text,photo_ids uuid[])
returns boolean language plpgsql security definer set search_path='' as $$
declare
    org uuid := public.property_status_assert_writer(pid);
    p public.property_status%rowtype;
begin
    select * into p from public.property_status where property_id=pid and org_id=org for update;
    if not found or sid is null or nullif(btrim(device),'') is null or p.status<>'draft'
       or p.draft_session_id is distinct from sid or p.active_session_id is distinct from sid
       or coalesce(p.owner_user_id,p.updated_by) is distinct from auth.uid()
       or p.owner_device_id is distinct from device or p.pending_export_session_id is not null
       or public.property_has_active_occupancy(pid)
       or photo_ids is null or cardinality(photo_ids) not between 1 and 5000
       or (select count(distinct x) from unnest(photo_ids) x)<>cardinality(photo_ids)
    then return false; end if;
    insert into public.draft_handoff_exits(session_id,property_id,org_id,source_user,source_device,expected_ids)
        values(sid,pid,org,auth.uid(),device,photo_ids)
        on conflict(session_id) do update set source_user=excluded.source_user,
            source_device=device,expected_ids=photo_ids,snapshot_id=null,requested_at=clock_timestamp()
        where draft_handoff_exits.property_id=pid and draft_handoff_exits.org_id=org;
    if not found then return false; end if;
    update public.property_status set status_reason='team_draft_saving',revision=revision+1 where property_id=pid;
    return true;
end;
$$;

-- Reuse exact manifest, storage and session guards. The local-only marker
-- is removed on the actual row only after these checks succeed.
create function public.team_checkpoint_matches(p public.property_status,e public.draft_handoff_exits,snap uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare c public.session_snapshots%rowtype;
begin
    if snap is null or e.session_id is null or p.status is distinct from 'draft'
       or p.org_id is distinct from e.org_id or p.property_id is distinct from e.property_id
       or p.active_session_id is distinct from e.session_id or p.draft_session_id is distinct from e.session_id
       or p.owner_device_id is distinct from e.source_device
       or coalesce(p.owner_user_id,p.updated_by) is distinct from e.source_user
       or p.pending_export_session_id is not null or public.property_has_active_occupancy(p.property_id)
       or exists(select from public.paused_capture_checkouts where session_id=e.session_id)
       or exists(select from public.gallery_recoveries where session_id=e.session_id)
    then return false; end if;
    p.owner_user_id:=e.source_user;
    p.local_draft_session_id:=null;
    if public.recoverable_camera_checkpoint(p) is distinct from snap then return false; end if;
    select * into c from public.session_snapshots where id=snap;
    return found and c.payload_storage_bucket='scoutcapture-session-snapshots'
        and c.payload_storage_path=public.session_snapshot_expected_storage_path(p.org_id,p.property_id,e.session_id,'draft',snap)
        and c.payload_byte_size>0 and length(c.snapshot_payload_sha256)=64
        and exists(select from storage.objects where bucket_id=c.payload_storage_bucket
                   and name=c.payload_storage_path and metadata->>'size'=c.payload_byte_size::text)
        and c.shot_count=cardinality(e.expected_ids)
        and not exists(select from public.shots sh join storage.objects o
            on o.bucket_id=sh.storage_bucket and o.name=sh.storage_path
            where sh.session_id=e.session_id and sh.deleted_at is null
              and (coalesce(sh.byte_size,0)<=0 or o.metadata->>'size' is distinct from sh.byte_size::text))
        and not exists(select from public.shots where session_id=e.session_id and deleted_at is null
            and not (id=any(e.expected_ids)));
end;
$$;
revoke all on function public.team_checkpoint_matches(public.property_status,public.draft_handoff_exits,uuid)
    from public,anon,authenticated,service_role;

create function public.confirm_draft_exit(pid uuid,sid uuid,device text,snap uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare
    org uuid := public.property_status_assert_writer(pid);
    p public.property_status%rowtype;
    e public.draft_handoff_exits%rowtype;
begin
    select * into p from public.property_status where property_id=pid and org_id=org for update;
    select * into e from public.draft_handoff_exits where session_id=sid for update;
    if not found or e.source_user is distinct from auth.uid() or e.source_device is distinct from device
       or public.team_checkpoint_matches(p,e,snap) is not true then return false; end if;
    if e.snapshot_id=snap and p.status_reason='team_draft_ready' then return true; end if;
    update public.draft_handoff_exits set snapshot_id=snap where session_id=sid;
    update public.property_status set status_reason='team_draft_ready',local_draft_session_id=null,
        owner_user_id=auth.uid(),revision=revision+1 where property_id=pid;
    return true;
end;
$$;
revoke all on function public.register_draft_exit(uuid,uuid,text,uuid[]), public.confirm_draft_exit(uuid,uuid,text,uuid) from public,anon;
grant execute on function public.register_draft_exit(uuid,uuid,text,uuid[]), public.confirm_draft_exit(uuid,uuid,text,uuid) to authenticated;
-- Keep the old RPC contract for same-user moves on supported builds.
alter function public.claim_verified_draft_recovery_v2(uuid,uuid,uuid,text,integer)
    rename to claim_personal_draft_v2;
revoke all on function public.claim_personal_draft_v2(uuid,uuid,uuid,text,integer) from public,anon,authenticated;

create function public.claim_verified_draft_recovery_v2(
    target_property_id uuid,target_session_id uuid,target_snapshot_id uuid,
    target_device_id text,expected_missing_shot_count integer
) returns text language plpgsql security definer set search_path='' as $$
declare
    pid uuid := target_property_id;
    sid uuid := target_session_id;
    org uuid := public.property_status_assert_writer(pid);
    actor uuid := auth.uid();
    device text := nullif(btrim(target_device_id),'');
    p public.property_status%rowtype;
    e public.draft_handoff_exits%rowtype;
begin
    select * into p from public.property_status where property_id=pid and org_id=org for update;
    if not found or sid is null or p.draft_session_id is distinct from sid or p.status<>'draft'
        or device is null or length(device)>128 then return 'not_draft'; end if;
    if p.owner_device_id=device and coalesce(p.owner_user_id,p.updated_by)=actor then return 'already_owned'; end if;
    select * into e from public.draft_handoff_exits where session_id=sid for update;
    if not found then
        if p.status_reason in ('team_draft_saving','team_draft_ready','team_draft_moved') then
            return 'checkpoint_incomplete_or_stale';
        end if;
        if coalesce(p.owner_user_id,p.updated_by) is distinct from actor then return 'different_owner'; end if;
        return public.claim_personal_draft_v2(pid,sid,target_snapshot_id,device,expected_missing_shot_count);
    end if;
    if p.status_reason is distinct from 'team_draft_ready' or e.snapshot_id is null or e.snapshot_id is distinct from target_snapshot_id
        or expected_missing_shot_count is distinct from 0 or device=e.source_device then return 'checkpoint_incomplete_or_stale'; end if;
    perform 1 from public.properties where id=pid and org_id=org and deleted_at is null for update nowait;
    if not found then return 'property_unavailable'; end if;
    perform 1 from public.user_capture_leases where user_id=actor and device_id=device and property_id=pid
        and expires_at>clock_timestamp() for update nowait;
    if not found or exists(select from public.user_capture_leases where property_id=pid
        and user_id<>actor and device_id is not null and expires_at>clock_timestamp())
    then return 'active_occupancy'; end if;
    if public.team_checkpoint_matches(p,e,target_snapshot_id) is not true then return 'checkpoint_incomplete_or_stale'; end if;
    insert into public.draft_handoff_history(org_id,property_id,session_id,snapshot_id,from_user,to_user,from_device,to_device)
        values(org,pid,sid,target_snapshot_id,e.source_user,actor,e.source_device,device);
    update public.property_status set owner_device_id=device,owner_user_id=actor,updated_by=actor,
        status_reason='team_draft_moved',local_draft_session_id=null,recovered_checkout_session_id=null,
        heartbeat_at=now(),revision=revision+1 where property_id=pid;
    -- Only the editor changes. Original shots and notes retain their authors.
    update public.sessions set updated_by=actor,revision=revision+1 where id=sid and updated_by<>actor;
    return 'claimed';
exception when lock_not_available then return 'active_occupancy';
end;
$$;
revoke all on function public.claim_verified_draft_recovery_v2(uuid,uuid,uuid,text,integer) from public,anon;
grant execute on function public.claim_verified_draft_recovery_v2(uuid,uuid,uuid,text,integer) to authenticated;

-- Fence late writes by the former holder. Once exported, ordinary follow-up
-- edits (including metadata edits) continue to use existing property policies.
create function public.guard_handed_off_visit() returns trigger
language plpgsql security definer set search_path='' as $$
declare
    sid uuid;
    actor uuid := auth.uid();
    creator uuid;
begin
    if tg_table_name='sessions' then sid:=new.id; else sid:=new.session_id; end if;
    if exists(select from public.paused_capture_checkouts where session_id=sid and automatic) then
        raise exception 'Resume the interrupted visit before editing it.';
    end if;
    if actor is null or not exists(select from public.draft_handoff_history where session_id=sid) then return new; end if;
    if exists(select from public.property_status p where sid in
        (p.active_session_id,p.draft_session_id,p.pending_export_session_id)
        and coalesce(p.owner_user_id,p.updated_by) is distinct from actor)
    then raise exception 'The draft has moved to another user.' using errcode='42501'; end if;
    if tg_table_name='discarded_capture_drafts' then
        select from_user into creator from public.draft_handoff_history where session_id=sid order by id limit 1;
        if actor<>creator and not public.has_org_role((select org_id from public.properties where id=new.property_id),
            array['owner','manager']) then
            raise exception 'Only the original creator or a manager can discard a shared draft.' using errcode='42501';
        end if;
    end if;
    return new;
end;
$$;
revoke all on function public.guard_handed_off_visit() from public,anon,authenticated;
create trigger guard_handoff_sessions before insert or update on public.sessions
    for each row execute function public.guard_handed_off_visit();
create trigger guard_handoff_shots before insert or update on public.shots
    for each row execute function public.guard_handed_off_visit();
create trigger guard_handoff_snapshots before insert or update on public.session_snapshots
    for each row execute function public.guard_handed_off_visit();
create trigger guard_handoff_discard before insert on public.discarded_capture_drafts
    for each row execute function public.guard_handed_off_visit();
