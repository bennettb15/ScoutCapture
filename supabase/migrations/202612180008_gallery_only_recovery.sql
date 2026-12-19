-- The existing pause only applies before the first successful sync. Never
-- classify an ordinary saved draft or an explicit Move Draft as history.
create table public.gallery_recoveries (
    session_id uuid primary key,
    org_id uuid not null references public.orgs(id),
    property_id uuid not null references public.properties(id) on delete cascade,
    owner_user_id uuid not null,
    owner_device_id text not null,
    newer_session_id uuid not null check (session_id<>newer_session_id),
    manifest jsonb,
    verified_at timestamptz,
    check(verified_at is null or manifest is not null)
);
create index gallery_recoveries_property on public.gallery_recoveries(property_id,verified_at);
alter table public.gallery_recoveries enable row level security;
revoke all on public.gallery_recoveries from public,anon,authenticated,service_role;
grant select on public.gallery_recoveries to service_role;

-- Record the decision at export, even if the phone stays offline for weeks.
-- A previously exported ID restored during pause is not a new visit.
create function public.record_gallery_recoveries() returns trigger
language plpgsql security definer set search_path='' as $$
begin
    if new.status='exported' and new.last_exported_session_id is not null
       and (tg_op='INSERT' or old.last_exported_session_id is distinct from new.last_exported_session_id) then
        insert into public.gallery_recoveries(session_id,org_id,property_id,owner_user_id,owner_device_id,newer_session_id)
        select h.session_id,h.org_id,h.property_id,h.owner_user_id,h.owner_device_id,new.last_exported_session_id
        from public.paused_capture_checkouts h join public.sessions s
          on s.id=new.last_exported_session_id and s.org_id=h.org_id and s.property_id=h.property_id
        where h.property_id=new.property_id and h.org_id=new.org_id and h.automatic
          and h.session_id<>s.id and s.deleted_at is null and s.completed_at>=h.paused_at
        on conflict do nothing;
    end if;
    return new;
end;
$$;
revoke all on function public.record_gallery_recoveries() from public,anon,authenticated,service_role;
create trigger record_gallery_recoveries after insert or update of last_exported_session_id,status
    on public.property_status for each row execute function public.record_gallery_recoveries();

insert into public.gallery_recoveries(session_id,org_id,property_id,owner_user_id,owner_device_id,newer_session_id)
select h.session_id,h.org_id,h.property_id,h.owner_user_id,h.owner_device_id,s.id
from public.paused_capture_checkouts h cross join lateral (
    select id from public.sessions where property_id=h.property_id and org_id=h.org_id
    and id<>h.session_id and status='completed' and exported_at is not null
    and completed_at>=h.paused_at and deleted_at is null order by completed_at desc,id limit 1
) s where h.automatic on conflict do nothing;

-- Reject late claims and normal uploads (including from older app versions).
-- Do not interrupt a new visit to the same property.
create function public.guard_gallery_recovery() returns trigger
language plpgsql security definer set search_path='' as $$
declare ids uuid[];
begin
    if tg_table_name='property_status' then
        ids := array[new.active_session_id,new.draft_session_id,new.local_draft_session_id,
                     new.pending_export_session_id,new.last_exported_session_id];
    elsif tg_table_name='sessions' then
        ids := array[new.id];
    else
        ids := array[new.session_id];
    end if;
    if exists(select from public.gallery_recoveries where session_id=any(ids)) then
        raise exception 'This earlier visit is reserved for Gallery recovery.';
    end if;
    return new;
end;
$$;
revoke all on function public.guard_gallery_recovery() from public,anon,authenticated,service_role;
create trigger guard_gallery_status before insert or update on public.property_status
    for each row execute function public.guard_gallery_recovery();
create trigger guard_gallery_session before insert or update on public.sessions
    for each row execute function public.guard_gallery_recovery();
create trigger guard_gallery_shot before insert or update on public.shots
    for each row execute function public.guard_gallery_recovery();
create trigger guard_gallery_snapshot before insert or update on public.session_snapshots
    for each row execute function public.guard_gallery_recovery();

insert into storage.buckets(id,name,public,allowed_mime_types)
values('scoutcapture-recovered','scoutcapture-recovered',false,array['image/jpeg']);

create function public.gallery_recovery_object_allowed(object_name text,writing boolean)
returns boolean language sql stable security definer set search_path='' as $$
    select exists(
        select from public.gallery_recoveries g
        cross join lateral jsonb_array_elements(g.manifest) item
        where g.session_id::text=split_part(object_name,'/',1)
          and g.owner_user_id=auth.uid() and public.has_property_access(g.org_id,g.property_id)
          and (not writing or g.verified_at is null)
          and object_name=g.session_id::text||'/'||(item->>'id')||'-'||(item->>'sha256')||'.jpg'
    )
$$;
revoke all on function public.gallery_recovery_object_allowed(text,boolean) from public,anon;
grant execute on function public.gallery_recovery_object_allowed(text,boolean) to authenticated;
create policy gallery_recovery_insert on storage.objects for insert to authenticated
    with check(bucket_id='scoutcapture-recovered' and public.gallery_recovery_object_allowed(name,true));
create policy gallery_recovery_readback on storage.objects for select to authenticated
    using(bucket_id='scoutcapture-recovered' and public.gallery_recovery_object_allowed(name,false));

-- Only the original account/device may stage an immutable manifest. Only
-- publish the Gallery entry after the phone has read back and hashed every
-- original and the database independently confirms the object sizes.
create function public.gallery_recovery(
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
    if action not in ('stage','finish') or jsonb_typeof(photos) is distinct from 'array'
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
        where not exists(select from storage.objects o where o.bucket_id='scoutcapture-recovered'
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
