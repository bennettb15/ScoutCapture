-- Local fixture only. Run inside a transaction and roll back.
do $$
declare
    org uuid;
    pid uuid;
    actor uuid;
    sid uuid := gen_random_uuid();
    job uuid;
    batch jsonb;
    phase text;
begin
    select p.org_id,p.id,u.id into strict org,pid,actor from public.properties p
    join auth.users u on public.user_has_property_access(p.org_id,p.id,u.id)
    join public.users_profile profile on profile.id=u.id
    where p.deleted_at is null
      and not exists(select from public.property_status ps where ps.property_id=p.id)
      and not exists(select from public.draft_lock_cleanups c where c.property_id=p.id)
    limit 1;
    perform set_config('request.jwt.claim.sub',actor::text,true);
    batch := jsonb_build_array(
        jsonb_build_object('property_id',pid,'session_id',sid),
        jsonb_build_object('property_id',pid,'session_id',gen_random_uuid()));
    insert into public.draft_lock_cleanups(org_id,property_id,session_id,requested_by,review_token)
        values(org,pid,sid,actor,'qa-local') returning id into job;
    foreach phase in array array['queued','processing','failed','completed'] loop
        update public.draft_lock_cleanups set status=phase where id=job;
        if exists(select from public.terminal_capture_drafts(org,batch))
            then raise exception 'unverified cleanup accepted: %', phase; end if;
    end loop;
    update public.draft_lock_cleanups set completed_at=now() where id=job;
    if (select count(*) from public.terminal_capture_drafts(org,batch)) <> 1
       or not exists(select from public.terminal_capture_drafts(org,batch)
            where property_id=pid and session_id=sid and outcome='discarded')
        then raise exception 'completed admin cleanup should match only the exact draft'; end if;
    if exists(select from public.terminal_capture_drafts(gen_random_uuid(),batch))
        then raise exception 'wrong org'; end if;
    perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    if exists(select from public.terminal_capture_drafts(org,batch))
        then raise exception 'unauthorized'; end if;
    perform set_config('request.jwt.claim.sub',actor::text,true);

    -- Inject contradictory status to exercise the read-side safety check.
    perform set_config('app.draft_cleanup_finalizing','on',true);
    insert into public.property_status(property_id,org_id,status,owner_user_id,owner_device_id,
        draft_session_id,local_draft_session_id) values(pid,org,'draft',actor,'qa-device',gen_random_uuid(),sid);
    if exists(select from public.terminal_capture_drafts(org,batch))
        then raise exception 'local checkout must be kept'; end if;
    update public.property_status set local_draft_session_id=null where property_id=pid;
    if not exists(select from public.terminal_capture_drafts(org,batch) where session_id=sid)
        then raise exception 'new visit must not hide proof for the old session'; end if;
end $$;
