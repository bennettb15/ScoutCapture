-- Local QA database only. Never call recovery on existing rows in a shared project.
begin;

do $$
begin
    if exists (select 1 from public.properties) then
        raise exception 'Requires an empty disposable QA database';
    end if;
end;
$$;

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    confirmation_token, email_change, email_change_token_new, recovery_token,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
    '18120300-0000-0000-0000-000000000001', 'authenticated', 'authenticated',
    'checkout-recovery-181203@example.test', '', timezone('utc', now()),
    '', '', '', '', '{"provider":"email","providers":["email"]}', '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
);
insert into public.users_profile (id, email, updated_by) values (
    '18120300-0000-0000-0000-000000000001',
    'checkout-recovery-181203@example.test',
    '18120300-0000-0000-0000-000000000001'
) on conflict (id) do nothing;
insert into public.orgs (id, name, slug, updated_by) values (
    '18120300-0000-0000-0000-000000000002',
    'QA Checkout Recovery', 'checkout-recovery-181203',
    '18120300-0000-0000-0000-000000000001'
);
insert into public.org_memberships (org_id, user_id, role, access_scope, updated_by) values (
    '18120300-0000-0000-0000-000000000002',
    '18120300-0000-0000-0000-000000000001',
    'field', 'org', '18120300-0000-0000-0000-000000000001'
);
insert into public.properties (id, org_id, name, updated_by) values (
    '18120300-0000-0000-0000-000000000003',
    '18120300-0000-0000-0000-000000000002',
    'Recently Saved Draft', '18120300-0000-0000-0000-000000000001'
);
do $$
declare
    actor uuid := '18120300-0000-0000-0000-000000000001';
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    old_time timestamptz := now()-interval '5 minutes';
    payload text := public.session_snapshot_expected_storage_path(org,pid,sid,'draft',snap);
    original text := 'sessions/'||sid||'/shots/'||photo||'/move.jpg';
begin
    insert into public.sessions(id,org_id,property_id,title,status,started_at,updated_by,is_sealed,updated_at)
    values (sid,org,pid,'QA stale session','draft',old_time,actor,false,old_time);
    insert into public.property_status(property_id,org_id,status,active_session_id,draft_session_id,
        owner_user_id,owner_device_id,heartbeat_at,updated_at,updated_by,status_reason)
    values(pid,org,'occupied',sid,sid,actor,'ipad-test-device',old_time,old_time,actor,'entry_gate_current_user_heartbeat');
    insert into public.property_session_occupancy
        (property_id,org_id,occupied_by_user_id,occupied_by_device_id,occupied_at,updated_at,updated_by)
    values(pid,org,actor,'ipad-test-device',old_time,old_time,actor);
    insert into storage.objects (id,bucket_id,name,created_at,updated_at) values
        (gen_random_uuid(),'scoutcapture-session-snapshots',payload,old_time,old_time),
        (gen_random_uuid(),'scoutcapture-originals',original,old_time,old_time);
    insert into public.shots(id,org_id,property_id,session_id,shot_type,position,updated_by,storage_bucket,
        storage_path,upload_state,checksum_sha256,created_at,updated_at)
    values(photo,org,pid,sid,'overview',1,actor,'scoutcapture-originals',original,'uploaded',repeat('a',64),old_time,old_time);
    insert into public.session_snapshots(id,org_id,property_id,session_id,snapshot_kind,snapshot_schema_version,
        trigger,session_status,payload_storage_bucket,payload_storage_path,payload_byte_size,raw_session_json_sha256,
        snapshot_payload_sha256,created_by,shot_count,media_manifest_count,supabase_storage_metadata_count,manifest,created_at,updated_at)
    values(snap,org,pid,sid,'draft',1,'draft','draft','scoutcapture-session-snapshots',payload,555,
        repeat('b',64),repeat('c',64),actor,1,1,1,jsonb_build_object('media',jsonb_build_array(
        jsonb_build_object('id',upper(photo::text),'storageBucketPresent',true,'storagePathPresent',true,
        'checksumPresent',true))),old_time,old_time);
end;
$$;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','18120300-0000-0000-0000-000000000001',true);
-- Each subtransaction changes one prerequisite and rolls back that change.
-- A hidden offline photo has no server row at all. Check below that no timed
-- operation ever discards the original session or moves it to another device.
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    org uuid := '18120300-0000-0000-0000-000000000002';
    p public.property_status%rowtype;
    mutation text;
    checks integer := 0;
    affected integer;
begin
    assert current_setting('plpgsql.check_asserts')='on';
    assert not has_function_privilege('authenticated','public.restore_stale_camera_draft(uuid)','execute');
    assert not has_function_privilege('anon','public.recover_expired_camera_checkouts()','execute');
    assert not has_function_privilege('authenticated',
        'public.claim_saved_draft_before_checkout_recovery(uuid,uuid,uuid,text,integer)','execute');
    assert not has_function_privilege('authenticated',
        'public.recoverable_camera_checkpoint(public.property_status)','execute');
    select * into p from public.property_status where property_id=pid;
    assert public.recoverable_camera_checkpoint(p)='18120300-0000-0000-0000-000000000005'::uuid;
    p.local_draft_session_id := sid;
    assert public.recoverable_camera_checkpoint(p) is null;
    p.local_draft_session_id := null;
    p.active_session_id := gen_random_uuid();
    assert public.recoverable_camera_checkpoint(p) is null;
    p.active_session_id := sid;
    p.owner_user_id := gen_random_uuid();
    assert public.recoverable_camera_checkpoint(p) is null;
    foreach mutation in array array[
        'update public.property_status set heartbeat_at=now() where property_id=$1',
        'update public.property_session_occupancy set occupied_at=now() where property_id=$1',
        'update public.property_status set local_draft_session_id=$2 where property_id=$1',
        'update public.property_status set draft_session_id=null where property_id=$1',
        'update public.property_status set active_session_id=gen_random_uuid() where property_id=$1',
        'update public.property_status set status=''pending_export'',pending_export_session_id=$2 where property_id=$1',
        'update public.sessions set locked_at=now() where id=$2',
        'update public.sessions set is_sealed=true where id=$2',
        'update public.sessions set updated_by=auth.uid() where id=$2',
        'update public.session_snapshots set missing_local_originals_count=1 where session_id=$2',
        'update public.session_snapshots set manifest=jsonb_set(manifest,''{media,0,id}'',to_jsonb(gen_random_uuid())) where session_id=$2',
        'update public.session_snapshots set manifest=''{"media":{}}'' where session_id=$2',
        'update public.session_snapshots set deleted_at=now() where session_id=$2',
        'update public.shots set upload_state=''pending'' where session_id=$2',
        'update storage.objects set name=name||''.absent'' where bucket_id=''scoutcapture-originals'' and name like ''sessions/''||$2||''/%''',
        'update storage.objects set name=name||''.absent'' where bucket_id=''scoutcapture-session-snapshots'' and name like ''%/sessions/''||$2||''/%''',
        'insert into storage.objects(bucket_id,name) values (''scoutcapture-originals'',''sessions/''||$2||''/shots/new/late.jpg'')',
        'insert into public.session_upload_intents(session_id,org_id,property_id,owner_user_id,session_type,report_mode,expected_shot_count)
            values($2,$3,$1,auth.uid(),''full_documentation'',''all'',1)',
        'select public.claim_user_capture_lease($1,''ipad-test-device'')'
    ] loop
        begin
            execute mutation using pid,sid,org;
            get diagnostics affected = row_count;
            assert affected=1, mutation;
            select * into p from public.property_status where property_id=pid;
            if mutation like 'update public.session_snapshots%' or mutation like 'update storage.objects%' then
                assert public.recoverable_camera_checkpoint(p) is null, mutation;
            end if;
            assert not public.restore_stale_camera_draft(pid), mutation;
            assert (select ps is not distinct from p from public.property_status ps where property_id=pid),mutation;
            assert (select count(*)=1 from public.property_session_occupancy where property_id=pid);
            raise exception using errcode='ZX001';
        exception when sqlstate 'ZX001' then checks := checks+1;
        end;
    end loop;
    raise notice 'PASS % protected checkout cases and RPC access restrictions',checks;
end;
$$;
-- The exceptional operator action is reversible. It does not label missing
-- work as discarded, even when no session row exists on the server.
savepoint paused_case;
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    next_sid uuid := gen_random_uuid();
    rev bigint;
    result text;
begin
    assert not has_function_privilege('authenticated',
        'public.set_interrupted_checkout_aside(uuid,uuid,bigint,boolean)','execute');
    assert not has_table_privilege('authenticated','public.paused_capture_checkouts','select');
    select revision into rev from public.property_status where property_id=pid;
    assert public.set_interrupted_checkout_aside(pid,sid,rev+1,false)='status_changed';
    assert public.set_interrupted_checkout_aside(pid,next_sid,rev,false)='not_stale_checkout';
    -- Pending uploads block a manual pause too.
    insert into public.session_upload_intents(session_id,org_id,property_id,owner_user_id,session_type,report_mode,expected_shot_count)
        select sid,org_id,pid,auth.uid(),'full_documentation','all',1 from public.property_status where property_id=pid;
    assert public.set_interrupted_checkout_aside(pid,sid,rev,false)='protected_work';
    delete from public.session_upload_intents where session_id=sid;
    -- Simulate an older incomplete cloud manifest.
    insert into public.shots(id,org_id,property_id,session_id,shot_type,position,updated_by,upload_state,created_at,updated_at)
        select gen_random_uuid(),org_id,pid,sid,'overview',2,auth.uid(),'pending',heartbeat_at,heartbeat_at
        from public.property_status where property_id=pid;
    assert not public.restore_stale_camera_draft(pid);
    assert public.set_interrupted_checkout_aside(pid,sid,rev,false)='preserved';
    assert (select status='idle' from public.property_status where property_id=pid);
    assert (select count(*)=2 from public.shots where session_id=sid and deleted_at is null);
    assert not exists (select 1 from public.discarded_capture_drafts where session_id=sid);
    assert not exists (select 1 from public.terminal_capture_drafts(
        '18120300-0000-0000-0000-000000000002',jsonb_build_array(jsonb_build_object('property_id',pid,'session_id',sid))));
    begin
        perform public.promote_local_property_status_draft(pid,sid,'ipad-test-device');
        raise exception 'late claim was accepted';
    exception when raise_exception then
        if sqlerrm not like 'This interrupted capture is preserved%' then raise; end if;
    end;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-B',next_sid);
    assert result='unlocked_and_claimed',result;
    select revision into rev from public.property_status where property_id=pid;
    assert public.set_interrupted_checkout_aside(pid,sid,rev,true)='cannot_restore';
    assert public.set_interrupted_checkout_aside(pid,next_sid,rev,false)='not_stale_checkout';
    perform public.release_property_status_if_owner(pid,'phone-B');
    select revision into rev from public.property_status where property_id=pid;
    assert public.set_interrupted_checkout_aside(pid,sid,rev,true)='restored';
    assert (select status='occupied' and active_session_id=sid and owner_device_id='ipad-test-device'
            from public.property_status where property_id=pid);
    assert (select count(*)=2 from public.shots where session_id=sid and deleted_at is null);
    assert (select count(*)=1 from public.session_snapshots where session_id=sid and deleted_at is null);
    raise notice 'PASS incomplete capture preserved, new session started, original restored';
end;
$$;
rollback to paused_case;
do $$
declare
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := gen_random_uuid();
    sid uuid := gen_random_uuid();
begin
    insert into public.properties(id,org_id,name,updated_by) values(pid,org,'QA disconnected',auth.uid());
    insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,owner_device_id,
        updated_by,heartbeat_at,updated_at) values(pid,org,'occupied',sid,auth.uid(),'phone-A',auth.uid(),
        now()-interval '1 day',now()-interval '1 day');
    assert not public.restore_stale_camera_draft(pid);
    assert public.set_interrupted_checkout_aside(pid,sid,1,false)='preserved';
    assert public.set_interrupted_checkout_aside(pid,sid,2,true)='restored';
    assert (select active_session_id=sid and owner_device_id='phone-A' from public.property_status where property_id=pid);
    raise notice 'PASS device-only visit restored with its original ID';
end;
$$;
rollback to paused_case;
savepoint restored;
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
begin
    assert public.restore_stale_camera_draft(pid);
    assert (public.claim_user_capture_lease(pid,'ipad-test-device')->>'granted')::boolean;
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0)='active_occupancy';
    assert public.claim_open_saved_draft_capture(pid,sid,'ipad-test-device')='claimed';
    assert not public.restore_stale_camera_draft(pid);
    raise notice 'PASS original phone reconnects first and resumes';
end;
$$;
rollback to restored;
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
begin
    assert public.restore_stale_camera_draft(pid);
    assert (public.claim_user_capture_lease(pid,'phone-B')->>'granted')::boolean;
    insert into public.shots(id,org_id,property_id,session_id,shot_type,position,updated_by,upload_state)
    select gen_random_uuid(),org_id,pid,sid,'overview',2,auth.uid(),'pending' from public.sessions where id=sid;
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0)='checkpoint_incomplete_or_stale';
    assert (select owner_device_id='ipad-test-device' from public.property_status where property_id=pid);
    assert (select count(*)=2 from public.shots where session_id=sid and deleted_at is null);
    raise notice 'PASS late upload blocks transfer, pending row retained';
end;
$$;
rollback to restored;
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    p public.property_status%rowtype;
begin
    -- Exercise the legacy personal handoff separately from the new pause scheduler.
    assert public.restore_stale_camera_draft(pid);
    select * into p from public.property_status where property_id=pid;
    assert p.status='draft' and p.draft_session_id=sid and p.owner_device_id='ipad-test-device'
        and p.owner_user_id=auth.uid() and p.active_session_id=sid;
    assert not public.property_has_active_occupancy(pid);
    assert public.recover_expired_camera_checkouts()=0;
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0)='active_occupancy';
    assert (public.claim_user_capture_lease(pid,'phone-B')->>'granted')::boolean;
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',1)='checkpoint_incomplete_or_stale';
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0)='claimed';
    assert public.claim_open_saved_draft_capture(pid,sid,'ipad-test-device')='not_owner';
    begin
        perform public.claim_property_status(pid,sid,'ipad-test-device');
        raise exception 'previous device reclaimed ownership';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.set_property_status_pending_export(pid,sid,'ipad-test-device');
        raise exception 'previous device started export';
    exception when insufficient_privilege then null;
    end;
    assert public.claim_open_saved_draft_capture(pid,sid,'phone-B')='claimed';
    assert (public.set_property_status_pending_export(pid,sid,'phone-B')).status='pending_export';
    assert (select count(*)=1 from public.shots where session_id=sid and deleted_at is null);
    assert (select count(*)=1 from public.session_snapshots where session_id=sid and deleted_at is null);
    raise notice 'PASS verified recovery, explicit handoff and old-device rejection';
end;
$$;
rollback to restored;
-- Finish recovery of the saved draft, with no outstanding lease for this QA user.
do $$
begin
    assert public.restore_stale_camera_draft('18120300-0000-0000-0000-000000000003');
end;
$$;

-- No saved draft, just the ID the phone received when entering the camera.
do $$
declare
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := gen_random_uuid();
    sid uuid := gen_random_uuid();
    next_sid uuid := gen_random_uuid();
    prev uuid := gen_random_uuid();
    prior timestamptz := now()-interval '5 hours';
    mutation text;
    result text;
    checks int := 0;
begin
    assert not has_function_privilege('authenticated','public.pause_expired_empty_checkout(uuid)','execute');
    assert not has_function_privilege('service_role','public.pause_expired_empty_checkout(uuid)','execute');
    assert not has_function_privilege('anon','public.pause_expired_empty_checkout(uuid)','execute');
    insert into public.properties(id,org_id,name,updated_by) values(pid,org,'QA empty checkout',auth.uid());
    insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,owner_device_id,
        updated_by,heartbeat_at,updated_at,last_exported_session_id,revision,status_reason)
    values(pid,org,'occupied',sid,auth.uid(),'phone-A',auth.uid(),prior,prior,prev,587,'entry_gate_current_user_heartbeat');
    foreach mutation in array array[
        'select public.heartbeat_property_status($1,''phone-A'')',
        'select public.claim_user_capture_lease($1,''phone-A'')',
        'insert into public.property_session_occupancy
           (property_id,org_id,occupied_by_user_id,occupied_by_device_id,occupied_at,updated_by)
           values($1,$3,auth.uid(),''phone-A'',now(),auth.uid())',
        'insert into public.property_session_occupancy
           (property_id,org_id,occupied_by_user_id,occupied_by_device_id,occupied_at,updated_at,updated_by)
           values($1,$3,auth.uid(),''phone-B'',$4,$4,auth.uid())',
        'insert into public.sessions(id,org_id,property_id,title,status,started_at,updated_by,is_sealed,updated_at)
           values($2,$3,$1,''QA unsaved'',''draft'',$4,auth.uid(),false,now())',
        'with uploading as (
            insert into public.sessions(id,org_id,property_id,title,status,started_at,updated_by,is_sealed,updated_at)
            values(gen_random_uuid(),$3,$1,''QA upload'',''draft'',$4,auth.uid(),false,$4) returning id)
         insert into public.session_upload_intents(session_id,org_id,property_id,owner_user_id,session_type,report_mode,expected_shot_count)
           select id,$3,$1,auth.uid(),''full_documentation'',''all'',1 from uploading',
        'insert into storage.objects(bucket_id,name,created_at,updated_at)
           values(''scoutcapture-originals'',''sessions/''||$2||''/shots/late.jpg'',$4,$4)',
        'insert into storage.objects(bucket_id,name,created_at,updated_at)
           values(''scoutcapture-session-snapshots'',public.session_snapshot_expected_storage_path($3,$1,$2,''draft'',gen_random_uuid()),$4,$4)',
        'select public.promote_local_property_status_draft($1,$2,''phone-A'')'
    ] loop
        begin
            execute mutation using pid,sid,org,prior;
            assert public.recover_expired_camera_checkouts()=0,mutation;
            assert not exists(select from public.paused_capture_checkouts where session_id=sid),mutation;
            assert (select active_session_id=sid from public.property_status where property_id=pid),mutation;
            raise exception using errcode='ZX001';
        exception when sqlstate 'ZX001' then checks := checks+1;
        end;
    end loop;
    raise notice 'PASS % active or material checkout exclusions',checks;
    assert public.recover_expired_camera_checkouts()=1;
    assert public.recover_expired_camera_checkouts()=0;
    assert (select status='exported' and last_exported_session_id=prev and active_session_id is null
             and draft_session_id is null and owner_device_id is null and revision=588
             from public.property_status where property_id=pid);
    assert exists(select from public.paused_capture_checkouts where session_id=sid and automatic
                  and owner_user_id=auth.uid() and owner_device_id='phone-A');
    assert not exists(select from public.terminal_capture_drafts(org,
        jsonb_build_array(jsonb_build_object('property_id',pid,'session_id',sid))));
    begin
        perform public.claim_property_status(pid,sid,'phone-B');
        raise exception 'wrong device took the paused checkout';
    exception when raise_exception then
        if sqlerrm not like 'This interrupted capture is preserved%' then raise; end if;
    end;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-B',next_sid);
    assert result='unlocked_and_claimed',result;
    -- A delayed save cannot replace the other visit, even for the same account.
    begin
        perform public.claim_property_status(pid,sid,'phone-A');
        raise exception 'old phone replaced new work';
    exception when raise_exception then
        if sqlerrm not like 'This interrupted capture is preserved%' then raise; end if;
    end;
    assert (select active_session_id=next_sid from public.property_status where property_id=pid);
    perform public.release_property_status_if_owner(pid,'phone-B');
    assert exists(select from public.paused_capture_checkouts where session_id=sid);
    assert (public.promote_local_property_status_draft(pid,sid,'phone-A')).local_draft_session_id=sid;
    assert not exists(select from public.paused_capture_checkouts where session_id=sid);
    assert not exists(select from public.discarded_capture_drafts where session_id=sid);
    raise notice 'PASS timed release, export history, second phone, late claim blocked, offline draft returned';
end;
$$;
do $$
declare
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := gen_random_uuid();
    sid uuid := gen_random_uuid();
    prior timestamptz := now()-interval '4 minutes';
    result text;
begin
    insert into public.properties(id,org_id,name,updated_by) values(pid,org,'QA no prior exports',auth.uid());
    insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,owner_device_id,
        updated_by,heartbeat_at,updated_at)
    values(pid,org,'occupied',sid,auth.uid(),'phone-A',auth.uid(),prior,prior);
    assert public.recover_expired_camera_checkouts()=1;
    assert exists(select from public.property_status where property_id=pid and status='idle');
    assert (public.claim_user_capture_lease(pid,'phone-B')->>'granted')::boolean;
    begin
        perform public.promote_local_property_status_draft(pid,sid,'phone-A');
        raise exception 'ignored new camera lease';
    exception when raise_exception then
        if sqlerrm not like 'This interrupted capture is preserved%' then raise; end if;
    end;
    assert public.release_user_capture_lease('phone-B',
        (select generation from public.user_capture_leases where user_id=auth.uid()));
    assert (public.claim_user_capture_lease(pid,'phone-A')->>'granted')::boolean;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-A',sid);
    assert result='unlocked_and_claimed',result;
    assert not exists(select from public.paused_capture_checkouts where session_id=sid);
    assert exists(select from public.property_status where property_id=pid and status='occupied'
                  and active_session_id=sid and owner_device_id='phone-A');
    raise notice 'PASS first visit released, competing lease protected, original camera reclaimed';
end;
$$;
do $$
declare
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := gen_random_uuid();
    sid uuid := gen_random_uuid();
    previous uuid := gen_random_uuid();
    prior timestamptz := now()-interval '5 hours';
begin
    insert into public.properties(id,org_id,name,updated_by) values(pid,org,'QA earlier recovery',auth.uid());
    insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,owner_device_id,
        updated_by,heartbeat_at,updated_at,recovered_checkout_session_id)
    values(pid,org,'occupied',sid,auth.uid(),'phone-A',auth.uid(),prior,prior,previous);
    assert public.recover_expired_camera_checkouts()=0,'unresolved marker must stay protected';
    insert into public.discarded_capture_drafts(session_id,property_id,device_id,discarded_by)
        values(previous,pid,'phone-A',auth.uid());
    assert exists(select from public.discarded_capture_drafts where session_id=previous and property_id is null);
    assert public.recover_expired_camera_checkouts()=1,'already discarded previous recovery blocked a different visit';
    assert exists(select from public.paused_capture_checkouts where session_id=sid and automatic);
    assert exists(select from public.discarded_capture_drafts where session_id=previous);
    assert not exists(select from public.discarded_capture_drafts where session_id=sid);
    assert exists(select from public.property_status where property_id=pid and status='idle'
                  and recovered_checkout_session_id is null);
    raise notice 'PASS previous completed discard verified, unresolved recovery protected';
    pid := gen_random_uuid();
    previous := gen_random_uuid();
    sid := gen_random_uuid();
    insert into public.properties(id,org_id,name,updated_by) values(pid,org,'QA earlier export',auth.uid());
    insert into public.sessions(id,org_id,property_id,title,status,started_at,completed_at,exported_at,updated_by)
    values(previous,org,pid,'Completed QA visit','completed',prior,prior,prior,auth.uid());
    insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,owner_device_id,
        updated_by,heartbeat_at,updated_at,recovered_checkout_session_id,last_exported_session_id)
    values(pid,org,'occupied',sid,auth.uid(),'phone-A',auth.uid(),prior,prior,previous,previous);
    assert public.recover_expired_camera_checkouts()=1;
    assert exists(select from public.property_status where property_id=pid and status='exported'
                  and last_exported_session_id=previous and recovered_checkout_session_id is null);
    raise notice 'PASS prior completed export retained';
end;
$$;
rollback to restored;
-- Synthetic fixtures from the checkout suite. Run in a disposable DB only.
do $$
declare
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := gen_random_uuid();
    a uuid := gen_random_uuid();
    b uuid := gen_random_uuid();
    c uuid := gen_random_uuid();
    prior timestamptz := now()-interval '5 hours';
    result text;
    lease bigint;
    photo uuid := gen_random_uuid();
    path text := a||'/'||photo||'-'||repeat('a',64)||'.jpg';
    photos jsonb := jsonb_build_array(jsonb_build_object('id',photo,'size',112,'sha256',repeat('a',64),'capturedAt',prior));
begin
    insert into public.properties(id,org_id,name,updated_by) values(pid,org,'QA interrupted return',auth.uid());
    insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,owner_device_id,
        updated_by,heartbeat_at,updated_at)
    values(pid,org,'occupied',a,auth.uid(),'phone-A',auth.uid(),prior,prior);
    assert public.pause_expired_empty_checkout(pid);
    assert public.gallery_recovery(pid,a,'phone-A','status')='paused';
    assert public.gallery_recovery(pid,a,'phone-A','stage',photos)='denied';
    select (public.claim_user_capture_lease(pid,'phone-B')->>'generation')::bigint into lease;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-B',b);
    assert result='unlocked_and_claimed',result;
    insert into public.sessions(id,org_id,property_id,title,status,started_at,completed_at,exported_at,updated_by)
    values(b,org,pid,'Completed second visit','completed',now(),now(),now(),auth.uid());
    perform public.set_property_status_exported(pid,b,'phone-B');
    assert public.release_user_capture_lease('phone-B',lease);
    assert public.gallery_recovery(pid,a,'phone-A','status')='history';
    assert public.gallery_recovery(pid,a,'phone-B','status')='denied';
    assert public.gallery_recovery(pid,b,'phone-A','status')='none';
    assert not has_table_privilege('authenticated','public.gallery_recoveries','select');
    assert not has_function_privilege('anon','public.gallery_recovery(uuid,uuid,text,text,jsonb)','execute');
    begin
        perform public.get_or_claim_property_entry_status(pid,'phone-A',a);
        raise exception 'stale reclaim accepted';
    exception when raise_exception then
        if sqlerrm not like 'This earlier visit%' then raise; end if;
    end;
    assert public.gallery_recovery(pid,a,'phone-A','stage','[]')='invalid';
    assert public.gallery_recovery(pid,a,'phone-A','stage',photos)='staged';
    assert public.gallery_recovery(pid,a,'phone-A','stage',photos)='staged';
    assert public.gallery_recovery(pid,a,'phone-A','stage',photos||photos)='invalid';
    assert public.gallery_recovery(pid,a,'phone-A','finish',photos)='incomplete';
    assert public.gallery_recovery_object_allowed(path,true);
    assert not public.gallery_recovery_object_allowed(path||'.other',true);
    insert into storage.objects(bucket_id,name,metadata) values('scoutcapture-recovered',path,'{"size":110}');
    assert public.gallery_recovery(pid,a,'phone-A','finish',photos)='incomplete';
    assert not exists(select from public.gallery_recoveries where session_id=a and verified_at is not null);
    update storage.objects set metadata='{"size":112}' where bucket_id='scoutcapture-recovered' and name=path;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-C',c);
    assert result='unlocked_and_claimed',result;
    assert public.gallery_recovery(pid,a,'phone-A','finish',photos)='stored';
    assert public.gallery_recovery(pid,a,'phone-A','finish',photos)='stored';
    assert not public.gallery_recovery_object_allowed(path,true);
    assert public.gallery_recovery_object_allowed(path,false);
    assert exists(select from public.property_status where property_id=pid and active_session_id=c and last_exported_session_id=b);
    assert not exists(select from public.sessions where id=a);
    assert not exists(select from public.shots where session_id=a);
    assert not exists(select from public.paused_capture_checkouts where session_id=a);
    assert not exists(select from public.discarded_capture_drafts where session_id=a);
    raise notice 'PASS Gallery-only recovery, retry, file sizes, concurrent visit, stale claim, unchanged export';
end;
$$;
rollback;
