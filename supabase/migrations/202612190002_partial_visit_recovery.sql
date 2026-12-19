-- A stale visit with server material must not be mistaken for an intentional
-- handoff. Preserve the original ID and all rows. No new timer or deletion.
create function public.pause_partial_visit(pid uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare
    cutoff timestamptz := now()-interval '3 minutes';
    p public.property_status%rowtype;
    d public.sessions%rowtype;
    sid uuid;
    holder uuid;
begin
    select * into p from public.property_status where property_id=pid for update nowait;
    sid:=p.active_session_id;
    holder:=coalesce(p.owner_user_id,p.updated_by);
    if sid is null or holder is null or nullif(btrim(p.owner_device_id),'') is null
       or p.pending_export_session_id is not null or p.last_exported_session_id=sid
       or (p.draft_session_id is not null and p.draft_session_id<>sid)
       or (p.local_draft_session_id is not null and p.local_draft_session_id<>sid)
       or greatest(p.heartbeat_at,p.updated_at)>=cutoff
       or (p.recovered_checkout_session_id is not null and p.recovered_checkout_session_id<>sid)
       or not (p.status='occupied' or (p.status='draft' and p.status_reason in
           ('team_draft_saving','team_draft_moved')))
    then return false; end if;
    perform 1 from public.properties where id=pid and org_id=p.org_id and deleted_at is null for update nowait;
    if not found then return false; end if;
    perform 1 from public.user_capture_leases where property_id=pid for update nowait;
    perform 1 from public.property_session_occupancy where property_id=pid for update nowait;
    select * into d from public.sessions where id=sid for update nowait;
    if d.id is null and p.local_draft_session_id is null and not exists(
        select from public.draft_handoff_exits where session_id=sid and snapshot_id is null)
    then return false; end if;
    if (d.id is not null and (d.property_id<>pid or d.org_id<>p.org_id
        or d.status is distinct from 'draft' or d.deleted_at is not null or d.is_sealed
        or d.completed_at is not null or d.exported_at is not null or d.first_delivered_at is not null
        or d.locked_at is not null or d.locked_by_user_id is not null or d.locked_by_device_id is not null
        or d.updated_at>=cutoff))
       or exists(select from public.property_session_occupancy where property_id=pid and
             (occupied_by_user_id is distinct from holder or occupied_by_device_id is distinct from p.owner_device_id
                or org_id<>p.org_id or greatest(occupied_at,updated_at)>=cutoff))
       or exists(select from public.user_capture_leases where property_id=pid and device_id is not null
                and (expires_at>now() or updated_at>=cutoff))
       or exists(select from public.session_upload_intents where property_id=pid and completed_snapshot_id is null)
       or exists(select from public.draft_lock_cleanups where property_id=pid and status<>'completed')
       or exists(select from public.discarded_capture_drafts where session_id=sid)
       or exists(select from public.report_packages where session_id=sid and deleted_at is null)
       or exists(select from public.temporary_exports where session_id=sid and deleted_at is null)
       or exists(select from public.session_snapshots where session_id=sid and deleted_at is null
                 and (is_sealed or snapshot_kind<>'draft' or greatest(created_at,updated_at)>=cutoff))
       or exists(select from public.shots where session_id=sid and greatest(created_at,updated_at)>=cutoff)
       or exists(select from storage.objects where updated_at>=cutoff and
             ((bucket_id='scoutcapture-originals' and name like 'sessions/'||sid||'/%') or
              (bucket_id='scoutcapture-session-snapshots' and name like '%/sessions/'||sid||'/%')))
    then return false; end if;
    insert into public.paused_capture_checkouts(session_id,property_id,org_id,owner_user_id,
        owner_device_id,draft_session_id,local_draft_session_id,automatic)
    values(sid,pid,p.org_id,holder,p.owner_device_id,p.draft_session_id,p.local_draft_session_id,true)
    on conflict do nothing;
    if not found then return false; end if;
    delete from public.property_session_occupancy where property_id=pid;
    update public.property_status set status=case when last_exported_session_id is null then 'idle' else 'exported' end,
        active_session_id=null,draft_session_id=null,local_draft_session_id=null,recovered_checkout_session_id=null,
        owner_user_id=null,owner_device_id=null,heartbeat_at=null,revision=revision+1,
        status_reason='partial_visit_preserved' where property_id=pid;
    return true;
exception when lock_not_available then return false;
end;
$$;
revoke all on function public.pause_partial_visit(uuid) from public,anon,authenticated,service_role;

create or replace function public.recover_expired_camera_checkouts()
returns integer language plpgsql security definer set search_path='' as $$
declare candidate record; total integer:=0;
begin
    for candidate in select property_id from public.property_status p
        where (status='occupied' or (status='draft' and status_reason in
            ('team_draft_saving','team_draft_moved')))
          and greatest(heartbeat_at,updated_at)<now()-interval '3 minutes'
          and active_session_id is not null and pending_export_session_id is null
    loop
        if public.pause_expired_empty_checkout(candidate.property_id) then
            total:=total+1;
        elsif public.pause_partial_visit(candidate.property_id) then
            total:=total+1;
        end if;
    end loop;
    return total;
end;
$$;

-- Gallery reads only proven JPEG objects. Paths are derived from scoped shot rows,
-- never accepted from a device-supplied recovery manifest.
create view public.preserved_gallery_originals as
with visits as (
    select session_id,org_id,property_id,paused_at from public.paused_capture_checkouts where automatic
    union all
    select session_id,org_id,property_id,verified_at from public.gallery_recoveries where verified_at is not null
)
select v.org_id,v.property_id,v.session_id,v.paused_at,
    sh.id as shot_id, sh.storage_path,lower(sh.checksum_sha256) as sha256, sh.byte_size,
    jsonb_build_object('id',sh.id,'sha256',lower(sh.checksum_sha256),'size',sh.byte_size,
        'capturedAt',coalesce(sh.captured_at,sh.created_at),'building',sh.building,
        'elevation',sh.elevation,'detailType',sh.detail_type,'angleIndex',sh.angle_index,
        'isFlagged',sh.is_flagged,'detailNote',sh.reason,'priority',sh.priority,'trade',sh.trade) as photo
from visits v join public.shots sh on sh.session_id=v.session_id and sh.property_id=v.property_id and sh.org_id=v.org_id
join storage.objects o on o.bucket_id=sh.storage_bucket and o.name=sh.storage_path
where sh.deleted_at is null and sh.storage_bucket='scoutcapture-originals'
  and sh.upload_state='uploaded' and sh.checksum_sha256 ~ '^[0-9a-fA-F]{64}$'
  and sh.storage_path like 'sessions/'||sh.session_id||'/shots/'||sh.id||'/%'
  and sh.storage_path !~ '(^|/)[.][.]?(/|$)' and sh.byte_size>0
  and o.metadata->>'size'=sh.byte_size::text;
revoke all on public.preserved_gallery_originals from public,anon,authenticated;
grant select on public.preserved_gallery_originals to service_role;

create function public.recovery_originals(pid uuid,sid uuid,device text)
returns jsonb language sql stable security definer set search_path='' as $$
    select coalesce(jsonb_object_agg(o.shot_id::text||'-'||o.sha256,o.storage_path),'{}'::jsonb)
    from public.preserved_gallery_originals o join public.gallery_recoveries g using(session_id,property_id,org_id)
    where o.property_id=pid and o.session_id=sid and g.owner_user_id=auth.uid() and g.owner_device_id=device
      and public.property_status_actor_can_write(g.org_id,pid);
$$;
revoke all on function public.recovery_originals(uuid,uuid,text) from public,anon;
grant execute on function public.recovery_originals(uuid,uuid,text) to authenticated;
create or replace function public.gallery_recovery(
    pid uuid, sid uuid, device text, action text, photos jsonb default null
) returns text language plpgsql security definer set search_path='' as $$
declare
    org uuid := public.property_status_assert_writer(pid);
    g public.gallery_recoveries%rowtype;
    item jsonb;
begin
    if auth.uid() is null or nullif(btrim(device),'') is null then return 'denied'; end if;
    select * into g from public.gallery_recoveries where session_id=sid for update;
    if not found then
        if action='status' then
            if exists(select from public.paused_capture_checkouts where session_id=sid
                      and property_id=pid and org_id=org and automatic and owner_device_id=device
                      and owner_user_id=auth.uid()) then return 'paused'; end if;
            return 'none';
        end if;
        return 'denied';
    end if;
    if g.org_id<>org or g.property_id<>pid or g.owner_user_id<>auth.uid()
       or g.owner_device_id<>device then return 'denied'; end if;
    if action='status' then return 'history'; end if;
    if action is null or action not in ('stage','finish') or jsonb_typeof(photos) is distinct from 'array'
       or jsonb_array_length(photos)=0 or jsonb_array_length(photos)>5000
       or (select count(distinct x->>'id') from jsonb_array_elements(photos) x)<>jsonb_array_length(photos)
    then return 'invalid'; end if;
    if g.manifest is not null and g.manifest<>photos then return 'conflict'; end if;
    if g.verified_at is not null then return 'stored'; end if;
    if action='stage' then
        for item in select value from jsonb_array_elements(photos) loop
            if (item->>'id')::uuid::text is distinct from item->>'id'
               or coalesce(item->>'sha256','') !~ '^[0-9a-f]{64}$'
               or coalesce((item->>'size')::bigint,0)<=0
               or not coalesce(isfinite((item->>'capturedAt')::timestamptz),false)
               or length(item::text)>16384 then return 'invalid'; end if;
        end loop;
        update public.gallery_recoveries set manifest=photos where session_id=sid;
        return 'staged';
    end if;
    if g.manifest is null or exists(
        select from jsonb_array_elements(g.manifest) x
        where not exists(select from public.preserved_gallery_originals original
            where original.session_id=sid and original.property_id=pid and original.org_id=org
              and original.shot_id::text=x->>'id' and original.sha256=x->>'sha256'
              and original.byte_size=(x->>'size')::bigint)
          and not exists(select from storage.objects o where o.bucket_id='scoutcapture-recovered'
            and o.name=sid::text||'/'||(x->>'id')||'-'||(x->>'sha256')||'.jpg'
            and (o.metadata->>'size')::bigint=(x->>'size')::bigint)
    ) then return 'incomplete'; end if;
    update public.gallery_recoveries set verified_at=now() where session_id=sid;
    delete from public.paused_capture_checkouts where session_id=sid and automatic;
    return 'stored';
end;
$$;
revoke all on function public.gallery_recovery(uuid,uuid,text,text,jsonb) from public,anon;
grant execute on function public.gallery_recovery(uuid,uuid,text,text,jsonb) to authenticated;


-- One Gallery visit per interrupted session. Only the database may supply
-- an operational object path; discard any such field supplied in JSON.
create view public.gallery_recovery_entries as
with media as (
    select session_id,org_id,property_id,paused_at as verified_at,shot_id,
           photo || jsonb_build_object('originalPath',storage_path) as item,0 as priority
    from public.preserved_gallery_originals
    union all
    select g.session_id,g.org_id,g.property_id,g.verified_at,(item->>'id')::uuid,
           (item-'originalPath') || case when o.storage_path is null then '{}'::jsonb
              else jsonb_build_object('originalPath',o.storage_path) end,1
    from public.gallery_recoveries g cross join lateral jsonb_array_elements(g.manifest) item
    left join public.preserved_gallery_originals o on o.session_id=g.session_id and o.property_id=g.property_id
        and o.org_id=g.org_id and o.shot_id::text=item->>'id' and o.sha256=item->>'sha256'
    where g.verified_at is not null
), distinct_shots as (
    select distinct on (session_id,shot_id) * from media order by session_id,shot_id,priority desc
)
select session_id,org_id,property_id,max(verified_at) as verified_at,
    jsonb_agg(item order by shot_id) as manifest
from distinct_shots group by session_id,org_id,property_id;
revoke all on public.gallery_recovery_entries from public,anon,authenticated;
grant select on public.gallery_recovery_entries to service_role;

-- An uploaded photo still has a normal shots row after its phone finishes
-- Gallery recovery. Keep historical visits out of both normal draft selectors.
do $$
declare
    f regprocedure;
    definition text;
    predicate constant text := 'where paused.session_id=session_row.id)';
begin
    foreach f in array array[
        'public.rebuild_property_status_core(uuid,text)'::regprocedure,
        'public.release_property_status_if_owner_core(uuid,text,text)'::regprocedure
    ] loop
        definition := pg_get_functiondef(f);
        if array_length(string_to_array(definition,predicate),1) is distinct from 2 then
            raise exception 'Review the paused draft selector in % before migrating',f;
        end if;
        execute replace(definition, predicate, predicate || '
      and not exists (select 1 from public.gallery_recoveries historical
                      where historical.session_id=session_row.id)');
    end loop;
end;
$$;

-- Do not infer current ownership from the author of an older shot.
create or replace function public.rebuild_property_status(
    target_property_id uuid, target_status_reason text default 'rebuild'
) returns public.property_status language plpgsql security definer set search_path='' as $$
declare
    org uuid := public.property_status_assert_writer(target_property_id);
    p public.property_status%rowtype;
begin
    select * into p from public.property_status where property_id=target_property_id for update;
    if p.org_id=org and p.draft_session_id is not null and (
        (p.status='draft' and p.local_draft_session_id=p.draft_session_id)
        or (p.status in ('draft','occupied') and p.active_session_id=p.draft_session_id and (
            exists(select from public.draft_handoff_exits where session_id=p.draft_session_id)
            or exists(select from public.draft_handoff_history where session_id=p.draft_session_id)))
    ) and not exists(select from public.sessions where id=p.draft_session_id
        and (deleted_at is not null or status<>'draft' or coalesce(is_sealed,false) or completed_at is not null))
    then return p; end if;
    return public.rebuild_property_status_core(target_property_id,target_status_reason);
end;
$$;
