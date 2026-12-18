-- Run in a transaction and roll it back. Use local fixtures only.
do $$
declare
    org uuid;
    pid uuid;
    actor uuid;
    gone uuid := gen_random_uuid();
    finished uuid := gen_random_uuid();
    unknown_id uuid := gen_random_uuid();
    batch jsonb;
    results text[];
begin
    select p.org_id,p.id,u.id into strict org,pid,actor from public.properties p
    join auth.users u on public.user_has_property_access(p.org_id,p.id,u.id)
    where p.deleted_at is null limit 1;
    perform set_config('request.jwt.claim.sub',actor::text,true);
    if has_function_privilege('anon','public.terminal_capture_drafts(uuid,jsonb)','EXECUTE')
       or not has_function_privilege('authenticated','public.terminal_capture_drafts(uuid,jsonb)','EXECUTE')
       then raise exception 'incorrect grants'; end if;
    insert into public.sessions(id,org_id,property_id,status,started_at,completed_at,exported_at)
        values(finished,org,pid,'completed',now(),now(),now());
    insert into public.discarded_capture_drafts(session_id) values(gone);
    batch := jsonb_build_array(
        jsonb_build_object('property_id',pid,'session_id',gone),
        jsonb_build_object('property_id',pid,'session_id',finished),
        jsonb_build_object('property_id',pid,'session_id',unknown_id),
        jsonb_build_object('property_id',gen_random_uuid(),'session_id',finished));
    select array_agg(outcome order by outcome) into results
        from public.terminal_capture_drafts(org,batch);
    if results is distinct from array['discarded','exported'] then raise exception 'unexpected results %', results; end if;

    insert into public.property_status (property_id,org_id,status,active_session_id,owner_user_id,owner_device_id)
      values(pid,org,'occupied',finished,actor,'qa-local');
    if exists(select from public.terminal_capture_drafts(org,batch) where session_id=finished)
        then raise exception 'occupied should be protected'; end if;
    update public.property_status set status='pending_export',active_session_id=null,pending_export_session_id=finished where property_id=pid;
    if exists(select from public.terminal_capture_drafts(org,batch) where session_id=finished)
        then raise exception 'pending should be protected'; end if;
    update public.property_status set status='draft',pending_export_session_id=null,draft_session_id=finished,owner_device_id='other-device' where property_id=pid;
    if exists(select from public.terminal_capture_drafts(org,batch) where session_id=finished)
        then raise exception 'moved should be protected'; end if;
    if exists(select from public.terminal_capture_drafts(gen_random_uuid(),batch)) then raise exception 'wrong org'; end if;
    perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    if exists(select from public.terminal_capture_drafts(org,batch)) then raise exception 'unauthorized'; end if;
end $$;
