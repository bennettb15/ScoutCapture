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
    insert into storage.objects (id,bucket_id,name,created_at,updated_at,metadata) values
        (gen_random_uuid(),'scoutcapture-session-snapshots',payload,old_time,old_time,'{"size":555}'),
        (gen_random_uuid(),'scoutcapture-originals',original,old_time,old_time,'{"size":4}');
    insert into public.shots(id,org_id,property_id,session_id,shot_type,position,byte_size,updated_by,storage_bucket,
        storage_path,upload_state,checksum_sha256,created_at,updated_at)
    values(photo,org,pid,sid,'overview',1,4,actor,'scoutcapture-originals',original,'uploaded',repeat('a',64),old_time,old_time);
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

insert into auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('18120300-0000-0000-0000-00000000000'||i)::uuid,'authenticated','authenticated',
       'handoff-'||i||'@example.test','',now(),now(),now() from generate_series(7,9) i;
insert into public.users_profile(id,email,updated_by)
select id,email,id from auth.users where email like 'handoff-%@example.test' on conflict do nothing;
insert into public.org_memberships(org_id,user_id,role,access_scope,updated_by)
select '18120300-0000-0000-0000-000000000002',id,
    case when email like 'handoff-8%' then 'viewer' else 'field' end,
    case when email like 'handoff-9%' then 'property' else 'org' end,id
from auth.users where email like 'handoff-%@example.test';

-- Exercise real RLS for a field user before and after a property grant.
savepoint scope_check;
select set_config('request.jwt.claim.sub','18120300-0000-0000-0000-000000000009',true);
set local role authenticated;
do $$
begin
    assert not exists(select from public.properties);
    assert not exists(select from public.property_status);
    assert not exists(select from public.session_snapshots);
    assert not exists(select from public.shots);
end;
$$;
reset role;
insert into public.property_access_grants(id,org_id,property_id,user_id,granted_by)
select gen_random_uuid(),org_id,id,auth.uid(),updated_by from public.properties;
set local role authenticated;
do $$
begin
    assert (select count(*)=1 from public.properties);
    assert (select count(*)=1 from public.property_status);
    assert (select count(*)=1 from public.session_snapshots);
    assert (select count(*)=1 from public.shots);
    raise notice 'PASS scoped property, status, snapshot and shot visibility';
end;
$$;
reset role;
rollback to scope_check;

savepoint initial;
-- A resumed visit holds a separate occupancy marker until delivery.
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    org uuid := '18120300-0000-0000-0000-000000000002';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    receipt uuid := gen_random_uuid();
    phone text := 'ipad-test-device';
    lease bigint;
    scenario text;
begin
    select (public.claim_user_capture_lease(pid,phone)->>'generation')::bigint into lease;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='claimed';
    assert public.release_user_capture_lease(phone,lease);
    update public.sessions set status='completed',is_sealed=true,completed_at=now() where id=sid;
    perform public.set_property_status_pending_export(pid,sid,phone);
    insert into public.session_snapshots(id,org_id,property_id,session_id,snapshot_kind,snapshot_schema_version,
        trigger,session_status,is_sealed,payload_storage_bucket,payload_storage_path,payload_byte_size,
        raw_session_json_sha256,snapshot_payload_sha256,created_by,shot_count)
    values(receipt,org,pid,sid,'completed',1,'completed','completed',true,'scoutcapture-session-snapshots',
        public.session_snapshot_expected_storage_path(org,pid,sid,'completed',receipt),555,
        repeat('b',64),repeat('c',64),auth.uid(),1);
    insert into public.session_upload_intents(session_id,org_id,property_id,owner_user_id,session_type,
        report_mode,expected_shot_count,completed_snapshot_id)
        values(sid,org,pid,auth.uid(),'full_documentation','all',1,receipt);
    update public.sessions set exported_at=now(),first_delivered_at=now() where id=sid;
    assert public.property_has_active_occupancy(pid);
    assert not public.release_verified_export_occupancy(pid,sid);
    assert not has_function_privilege('authenticated','public.release_verified_export_occupancy(uuid,uuid)','execute');
    assert not has_function_privilege('anon','public.release_verified_export_occupancy(uuid,uuid)','execute');
    assert not has_function_privilege('service_role','public.release_verified_export_occupancy(uuid,uuid)','execute');
    -- Mirror the report worker's final PATCH. Each negative case rolls back.
    foreach scenario in array array['lease','later','actor','snapshot','unfinished','lock','other_export','normal'] loop
        begin
            case scenario
              when 'lease' then perform public.claim_user_capture_lease(pid,phone);
              when 'later' then update public.property_session_occupancy set occupied_at=now()+interval '1 second' where property_id=pid;
              when 'actor' then update public.property_session_occupancy set occupied_by_user_id=peer,updated_by=peer where property_id=pid;
              when 'snapshot' then update public.session_snapshots set is_sealed=false where id=receipt;
              when 'unfinished' then update public.session_upload_intents set completed_snapshot_id=null where session_id=sid;
              when 'lock' then update public.sessions set locked_by_user_id=peer where id=sid;
              when 'other_export' then update public.property_status set pending_export_session_id=gen_random_uuid() where property_id=pid;
              else null;
            end case;
            update public.property_status set status='exported',last_exported_session_id=sid,
                pending_export_session_id=null,status_reason='report_package_ready_email_sent'
                where property_id=pid;
            if scenario='normal' then
                assert not public.property_has_active_occupancy(pid),'export left a checkout behind';
            else
                assert exists(select from public.property_session_occupancy where property_id=pid),scenario;
                raise exception 'rollback scenario' using errcode='ZX001';
            end if;
        exception when sqlstate 'ZX001' then null;
        end;
    end loop;
    assert (select count(*)=1 from public.shots where session_id=sid and deleted_at is null);
    assert not public.release_verified_export_occupancy(pid,sid);
    assert (select count(*)=2 from public.session_snapshots where session_id=sid and deleted_at is null);
    assert (select status='exported' and last_exported_session_id=sid from public.property_status where property_id=pid);
    perform set_config('request.jwt.claim.sub',peer::text,true);
    assert (public.claim_user_capture_lease(pid,'phone-B')->>'granted')::boolean;
    assert (select entry_state='unlocked_and_claimed' from public.get_or_claim_property_entry_status(pid,'phone-B',gen_random_uuid()));
    raise notice 'PASS verified export closes only the matching occupancy and another user can enter';
end;
$$;
rollback to initial;
-- The previous phone reopened a draft and exported it, but a separate
-- property occupancy row survived. The new phone force-quit before saving.
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    org uuid := '18120300-0000-0000-0000-000000000002';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    prior uuid := gen_random_uuid();
    receipt uuid := gen_random_uuid();
    old_time timestamptz := now()-interval '27 hours';
    phone text := 'ipad-test-device';
    result text;
begin
    insert into public.sessions(id,org_id,property_id,title,status,started_at,completed_at,exported_at,updated_by,is_sealed)
        values(prior,org,pid,'Previous visit','completed',old_time-interval '1 day',
               old_time+interval '5 seconds',old_time+interval '1 minute',peer,true);
    update public.property_status set last_exported_session_id=prior, draft_session_id=null,
        heartbeat_at=now() where property_id=pid;
    delete from public.property_session_occupancy where property_id=pid;
    insert into public.property_session_occupancy
        (property_id,org_id,occupied_by_user_id,occupied_by_device_id,occupied_at,updated_at,updated_by)
        values(pid,org,peer,'previous-phone',old_time,old_time,peer);
    select reason into result from public.get_or_claim_property_entry_status(pid,phone,null);
    assert result='current_user_occupied',result;
    assert (public.claim_user_capture_lease(pid,phone)->>'granted')::boolean;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='occupied_elsewhere';
    insert into public.session_snapshots(id,org_id,property_id,session_id,snapshot_kind,snapshot_schema_version,
        trigger,session_status,is_sealed,payload_storage_bucket,payload_storage_path,payload_byte_size,
        raw_session_json_sha256,snapshot_payload_sha256,created_by,created_at)
    values(receipt,org,pid,prior,'completed',1,'completed','completed',true,'scoutcapture-session-snapshots',
        public.session_snapshot_expected_storage_path(org,pid,prior,'completed',receipt),555,
        repeat('b',64),repeat('c',64),peer,old_time+interval '7 seconds');
    insert into public.session_upload_intents(session_id,org_id,property_id,owner_user_id,session_type,
        report_mode,expected_shot_count,completed_snapshot_id)
        values(prior,org,pid,peer,'full_documentation','all',1,receipt);
    insert into public.user_capture_leases(user_id,device_id,property_id,expires_at)
        values(peer,'previous-phone',pid,now()+interval '1 minute');
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='occupied_elsewhere';
    delete from public.user_capture_leases where user_id=peer;
    -- An export by that same user is insufficient if the marker was
    -- refreshed afterwards, or another visit still holds a lock.
    update public.property_session_occupancy set occupied_at=now() where property_id=pid;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='occupied_elsewhere';
    delete from public.property_session_occupancy where property_id=pid;
    insert into public.property_session_occupancy
        (property_id,org_id,occupied_by_user_id,occupied_by_device_id,occupied_at,updated_at,updated_by)
        values(pid,org,peer,'previous-phone',old_time,old_time,peer);
    update public.sessions set locked_by_user_id=peer,locked_at=now() where id=prior;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='occupied_elsewhere';
    update public.sessions set locked_by_user_id=null,locked_at=null where id=prior;
    assert not has_function_privilege('authenticated',
        'public.occupancy_matches_prior_export(public.property_status,public.sessions,public.property_session_occupancy)','execute');
    assert public.claim_open_saved_draft_capture(pid,sid,'other-phone')='not_owner';
    result:=public.claim_open_saved_draft_capture(pid,sid,phone);
    assert result='claimed',result;
    assert (select status='occupied' and active_session_id=sid and draft_session_id is null
        and last_exported_session_id=prior from public.property_status where property_id=pid);
    assert (select occupied_by_device_id=phone and occupied_by_user_id=auth.uid()
        from public.property_session_occupancy where property_id=pid);
    assert (select count(*)=1 from public.shots where session_id=sid and deleted_at is null);
    perform public.promote_local_property_status_draft(pid,sid,phone,'team_draft_saving');
    assert public.release_saved_draft_capture_occupancy(pid,sid,phone)='released';
    raise notice 'PASS original phone resumes over proven prior export occupancy and exits safely';
end;
$$;
rollback to initial;
-- Force-close before Save Draft & Exit. The first tap can renew the
-- occupancy heartbeat while the draft pointer is still empty.
do $$
declare
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    actor uuid := auth.uid();
    phone text := 'ipad-test-device';
    result text;
    offline_id uuid := gen_random_uuid();
begin
    update public.property_status set draft_session_id=null,heartbeat_at=now() where property_id=pid;
    select reason into result from public.get_or_claim_property_entry_status(pid,phone,null);
    assert result='current_user_occupied',result;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='not_owner';
    assert (public.claim_user_capture_lease(pid,phone)->>'granted')::boolean;
    perform set_config('request.jwt.claim.sub',peer::text,true);
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='not_owner';
    perform set_config('request.jwt.claim.sub',actor::text,true);
    assert public.claim_open_saved_draft_capture(pid,sid,'phone-B')='not_owner';
    assert public.claim_open_saved_draft_capture(pid,gen_random_uuid(),phone)='not_saved_draft';
    assert public.claim_open_saved_draft_capture(pid,null,phone)='not_saved_draft';
    update public.property_session_occupancy set occupied_by_device_id='phone-B' where property_id=pid;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='occupied_elsewhere';
    update public.property_session_occupancy set occupied_by_device_id=phone where property_id=pid;
    update public.sessions set is_sealed=true where id=sid;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='session_not_draft';
    update public.sessions set is_sealed=false where id=sid;
    update public.property_status set active_session_id=offline_id where property_id=pid;
    assert public.claim_open_saved_draft_capture(pid,offline_id,phone)='claimed';
    assert not exists(select from public.sessions where id=offline_id);
    update public.property_status set active_session_id=sid where property_id=pid;
    result:=public.claim_open_saved_draft_capture(pid,sid,phone);
    assert result='claimed',result;
    select reason into result from public.get_or_claim_property_entry_status(pid,phone,sid);
    assert result='current_user_occupied',result;
    assert public.claim_open_saved_draft_capture(pid,sid,phone)='claimed';
    assert (select status='occupied' and active_session_id=sid and draft_session_id is null
        and local_draft_session_id is null from public.property_status where property_id=pid);
    assert not exists(select from public.draft_handoff_exits where session_id=sid);
    assert not exists(select from public.gallery_recovery_entries where session_id=sid);
    assert (select count(*)=1 from public.shots where session_id=sid and deleted_at is null);
    perform public.promote_local_property_status_draft(pid,sid,phone,'team_draft_saving');
    assert public.release_saved_draft_capture_occupancy(pid,sid,phone)='released';
    assert public.register_draft_exit(pid,sid,phone,array[photo]);
    -- Changing the seal above advanced the session timestamp. Only a fresh
    -- checkpoint from the explicit exit can make this visit transferable.
    assert not public.confirm_draft_exit(pid,sid,phone,snap);
    update public.session_snapshots set created_at=clock_timestamp() where id=snap;
    assert public.confirm_draft_exit(pid,sid,phone,snap);
    raise notice 'PASS interrupted owner resume before exit, offline-only, retry and subsequent verified exit';
end;
$$;
rollback to initial;
do $$
declare
    actor uuid := '18120300-0000-0000-0000-000000000001';
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    other uuid;
    b uuid := gen_random_uuid();
    missing uuid := gen_random_uuid();
    result text;
    photos jsonb;
    lease bigint;
begin
    assert public.recover_expired_camera_checkouts()=1;
    assert public.gallery_recovery(pid,sid,'ipad-test-device','status')='paused';
    assert (select status='idle' and draft_session_id is null from public.property_status where property_id=pid);
    assert (select count(*)=1 from public.preserved_gallery_originals where session_id=sid);
    assert not has_table_privilege('authenticated','public.gallery_recovery_entries','select');
    perform set_config('request.jwt.claim.sub',peer::text,true);
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0)='not_draft';
    select (public.claim_user_capture_lease(pid,'phone-B')->>'generation')::bigint into lease;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-B',b);
    assert result='unlocked_and_claimed',result;
    perform public.release_property_status_if_owner(pid,'phone-B');
    assert public.release_user_capture_lease('phone-B',lease);
    perform set_config('request.jwt.claim.sub',actor::text,true);
    assert public.gallery_recovery(pid,sid,'ipad-test-device','status')='paused';
    assert (public.claim_user_capture_lease(pid,'ipad-test-device')->>'granted')::boolean;
    assert (public.promote_local_property_status_draft(pid,sid,'ipad-test-device')).local_draft_session_id=sid;
    assert not exists(select from public.paused_capture_checkouts where session_id=sid);
    assert not exists(select from public.gallery_recovery_entries where session_id=sid);
    assert public.claim_open_saved_draft_capture(pid,sid,'ipad-test-device')='claimed';
    assert (select status='occupied' and active_session_id=sid from public.property_status where property_id=pid);
    raise notice 'PASS incomplete visit stays private and resumable after empty second visit';
end;
$$;
rollback to initial;
do $$
declare
    actor uuid := '18120300-0000-0000-0000-000000000001';
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    other uuid;
    b uuid := gen_random_uuid();
    missing uuid := gen_random_uuid();
    result text;
    photos jsonb;
    lease bigint;
begin
    assert public.recover_expired_camera_checkouts()=1;
    perform set_config('request.jwt.claim.sub',peer::text,true);
    select (public.claim_user_capture_lease(pid,'phone-B')->>'generation')::bigint into lease;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-B',b);
    assert result='unlocked_and_claimed',result;
    insert into public.sessions(id,org_id,property_id,title,status,started_at,completed_at,exported_at,updated_by)
    values(b,org,pid,'Completed second visit','completed',now(),now(),now(),auth.uid());
    perform public.set_property_status_exported(pid,b,'phone-B');
    assert public.release_user_capture_lease('phone-B',lease);
    assert public.recovery_originals(pid,sid,'ipad-test-device')='{}'::jsonb;
    perform set_config('request.jwt.claim.sub',actor::text,true);
    assert public.gallery_recovery(pid,sid,'ipad-test-device','status')='history';
    assert public.recovery_originals(pid,sid,'ipad-test-device') ? (photo::text||'-'||repeat('a',64));
    photos:=jsonb_build_array(jsonb_build_object('id',photo,'sha256',repeat('a',64),'capturedAt',now(),'size',4),
        jsonb_build_object('id',missing,'sha256',repeat('b',64),'capturedAt',now(),'size',5,'originalPath','forged'));
    assert public.gallery_recovery(pid,sid,'ipad-test-device','stage',photos)='staged';
    assert public.gallery_recovery(pid,sid,'ipad-test-device','finish',photos)='incomplete';
    assert public.verified_gallery_photo_ids(pid)='{}'::jsonb;
    insert into storage.objects(bucket_id,name,metadata)
    values('scoutcapture-recovered',sid||'/'||missing||'-'||repeat('b',64)||'.jpg','{"size":5}');
    assert public.gallery_recovery(pid,sid,'ipad-test-device','finish',photos)='stored';
    assert public.gallery_recovery(pid,sid,'ipad-test-device','finish',photos)='stored';
    assert (select jsonb_array_length(manifest)=2 and manifest::text not like '%forged%' and manifest::text like '%move.jpg%'
        from public.gallery_recovery_entries where session_id=sid);
    assert public.verified_gallery_photo_ids(pid)=jsonb_build_object(photo::text,sid,missing::text,sid);
    assert not has_function_privilege('anon','public.verified_gallery_photo_ids(uuid)','execute');
    perform set_config('request.jwt.claim.sub','18120300-0000-0000-0000-000000000009',true);
    assert public.verified_gallery_photo_ids(pid)='{}'::jsonb;
    perform set_config('request.jwt.claim.sub','18120300-0000-0000-0000-000000000008',true);
    assert public.verified_gallery_photo_ids(pid)='{}'::jsonb;
    perform set_config('request.jwt.claim.sub',peer::text,true);
    assert public.verified_gallery_photo_ids(pid)->>photo::text=sid::text;
    perform set_config('request.jwt.claim.sub',actor::text,true);
    assert (public.rebuild_property_status(pid)).last_exported_session_id=b;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'ipad-test-device',gen_random_uuid());
    assert result='unlocked_and_claimed',result;
    perform public.release_property_status_if_owner(pid,'ipad-test-device');
    assert (select last_exported_session_id=b from public.property_status where property_id=pid);
    raise notice 'PASS newer export, existing original reused, offline original verified once';
end;
$$;
rollback to initial;
do $$
declare
    actor uuid := '18120300-0000-0000-0000-000000000001';
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    other uuid;
    b uuid := gen_random_uuid();
    missing uuid := gen_random_uuid();
    result text;
    photos jsonb;
    lease bigint;
begin
    perform public.promote_local_property_status_draft(pid,sid,'ipad-test-device','team_draft_saving');
    assert public.release_saved_draft_capture_occupancy(pid,sid,'ipad-test-device')='released';
    assert public.register_draft_exit(pid,sid,'ipad-test-device',array[photo,missing]);
    assert not public.confirm_draft_exit(pid,sid,'ipad-test-device',snap);
    assert public.register_draft_exit(pid,sid,'ipad-test-device',array[photo]);
    assert public.confirm_draft_exit(pid,sid,'ipad-test-device',snap);
    assert public.confirm_draft_exit(pid,sid,'ipad-test-device',snap);
    assert (public.rebuild_property_status(pid)).status_reason='team_draft_ready';
    for other in select user_id from public.org_memberships where user_id not in (actor,peer) loop
        perform set_config('request.jwt.claim.sub',other::text,true);
        begin
            perform public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0);
            raise exception 'ineligible user accepted';
        exception when insufficient_privilege then null;
        end;
    end loop;
    perform set_config('request.jwt.claim.sub',peer::text,true);
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0)='active_occupancy';
    lease:=(public.claim_user_capture_lease(pid,'phone-B')->>'generation')::bigint;
    assert public.claim_verified_draft_recovery_v2(pid,sid,b,'phone-B',0)='checkpoint_incomplete_or_stale';
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',1)='checkpoint_incomplete_or_stale';
    result:=public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-B',0);
    assert result='claimed',result;
    assert (public.rebuild_property_status(pid)).owner_user_id=peer;
    assert (select count(*)=1 from public.draft_handoff_history where from_user=actor and to_user=peer);
    assert (select updated_by=actor from public.shots where id=photo);
    assert not exists(select from public.draft_handoff_exits where session_id=sid);
    assert public.release_user_capture_lease('phone-B',lease);
    begin
        perform public.discard_saved_capture_draft(pid,sid,'phone-B');
        raise exception 'recipient discarded shared work';
    exception when insufficient_privilege then null;
    end;
    perform set_config('request.jwt.claim.sub',actor::text,true);
    begin
        update public.shots set position=2 where id=photo;
        raise exception 'previous actor edited transferred draft';
    exception when insufficient_privilege then null;
    end;
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'ipad-test-device',0)='checkpoint_incomplete_or_stale';
    perform set_config('request.jwt.claim.sub',peer::text,true);
    assert (public.claim_user_capture_lease(pid,'phone-B')->>'granted')::boolean;
    assert public.claim_open_saved_draft_capture(pid,sid,'phone-B')='claimed';
    assert (public.set_property_status_pending_export(pid,sid,'phone-B')).status='pending_export';
    raise notice 'PASS handoff, permissions, transfer history, stale writer fenced, receiving camera';
end;
$$;
rollback to initial;
do $$
declare
    actor uuid := '18120300-0000-0000-0000-000000000001';
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    other uuid;
    b uuid := gen_random_uuid();
    missing uuid := gen_random_uuid();
    result text;
    photos jsonb;
    lease bigint;
begin
    -- Peer starts a second visit and force closes. No terminal marker.
    assert public.recover_expired_camera_checkouts()=1;
    perform set_config('request.jwt.claim.sub',peer::text,true);
    lease:=(public.claim_user_capture_lease(pid,'phone-B')->>'generation')::bigint;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'phone-B',b);
    assert result='unlocked_and_claimed',result;
    assert public.release_user_capture_lease('phone-B',lease);
    -- Reinsert the synthetic status with an aged heartbeat (updates stamp now()).
    delete from public.property_status where property_id=pid;
    insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,
        owner_device_id,heartbeat_at,updated_at,updated_by)
    values(pid,org,'occupied',b,peer,'phone-B',now()-interval '6 minutes',now()-interval '6 minutes',peer);
    assert public.recover_expired_camera_checkouts()=1;
    assert (select count(*)=2 from public.paused_capture_checkouts where property_id=pid);
    assert not exists(select from public.gallery_recoveries where property_id=pid);
    perform set_config('request.jwt.claim.sub',actor::text,true);
    assert (public.claim_user_capture_lease(pid,'ipad-test-device')->>'granted')::boolean;
    select entry_state into result from public.get_or_claim_property_entry_status(pid,'ipad-test-device',sid);
    assert result='unlocked_and_claimed',result;
    assert exists(select from public.property_status where property_id=pid and active_session_id=sid);
    raise notice 'PASS second phone force close, first phone returns through Android entry';
end;
$$;
rollback to initial;
do $$
declare
    actor uuid := '18120300-0000-0000-0000-000000000001';
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    other uuid;
    b uuid := gen_random_uuid();
    missing uuid := gen_random_uuid();
    result text;
    photos jsonb;
    lease bigint;
begin
    update public.shots set upload_state='pending' where id=photo;
    perform public.promote_local_property_status_draft(pid,sid,'ipad-test-device','team_draft_saving');
    assert public.release_saved_draft_capture_occupancy(pid,sid,'ipad-test-device')='released';
    assert public.register_draft_exit(pid,sid,'ipad-test-device',array[photo]);
    assert not public.confirm_draft_exit(pid,sid,'ipad-test-device',snap);
    assert public.recover_expired_camera_checkouts()=0;
    raise notice 'PASS pending photo cannot authorize a move';
end;
$$;
rollback to initial;
do $$
declare
    actor uuid := '18120300-0000-0000-0000-000000000001';
    org uuid := '18120300-0000-0000-0000-000000000002';
    pid uuid := '18120300-0000-0000-0000-000000000003';
    sid uuid := '18120300-0000-0000-0000-000000000004';
    snap uuid := '18120300-0000-0000-0000-000000000005';
    photo uuid := '18120300-0000-0000-0000-000000000006';
    peer uuid := '18120300-0000-0000-0000-000000000007';
    other uuid;
    b uuid := gen_random_uuid();
    missing uuid := gen_random_uuid();
    result text;
    photos jsonb;
    lease bigint;
begin
    -- Drop connection between promotion and registration. No handoff proof.
    delete from public.property_session_occupancy where property_id=pid;
    delete from public.property_status where property_id=pid;
    insert into public.property_status(property_id,org_id,status,active_session_id,draft_session_id,
        local_draft_session_id,owner_device_id,heartbeat_at,updated_at,updated_by,status_reason)
    values(pid,org,'draft',sid,sid,sid,'ipad-test-device',now()-interval '6 minutes',
           now()-interval '6 minutes',actor,'team_draft_saving');
    assert public.claim_verified_draft_recovery_v2(pid,sid,snap,'other-device',0)='checkpoint_incomplete_or_stale';
    assert public.recover_expired_camera_checkouts()=1;
    assert public.gallery_recovery(pid,sid,'ipad-test-device','status')='paused';
    assert (select count(*)=1 from public.preserved_gallery_originals where session_id=sid);
    raise notice 'PASS lost connection mid-save cannot lock the property or authorize a transfer';
end;
$$;
rollback;
