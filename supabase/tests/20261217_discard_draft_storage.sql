-- Isolated test database only. No external requests are sent before commit.
begin;

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    confirmation_token, email_change, email_change_token_new, recovery_token,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
    '30020000-0000-0000-0000-000000000001', 'authenticated', 'authenticated',
    'immediate-handoff-300002@example.test', '', timezone('utc', now()),
    '', '', '', '', '{"provider":"email","providers":["email"]}', '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
);
insert into public.users_profile (id, email, updated_by) values (
    '30020000-0000-0000-0000-000000000001',
    'immediate-handoff-300002@example.test',
    '30020000-0000-0000-0000-000000000001'
) on conflict (id) do nothing;
insert into public.orgs (id, name, slug, updated_by) values (
    '30020000-0000-0000-0000-000000000002',
    'Immediate Handoff Test Org', 'immediate-handoff-300002',
    '30020000-0000-0000-0000-000000000001'
);
insert into public.org_memberships (org_id, user_id, role, access_scope, updated_by) values (
    '30020000-0000-0000-0000-000000000002',
    '30020000-0000-0000-0000-000000000001',
    'field', 'org', '30020000-0000-0000-0000-000000000001'
);
insert into public.properties (id, org_id, name, updated_by) values (
    '30020000-0000-0000-0000-000000000003',
    '30020000-0000-0000-0000-000000000002',
    'Recently Saved Draft', '30020000-0000-0000-0000-000000000001'
);
insert into public.sessions (
    id, org_id, property_id, title, status, started_at, updated_by, is_sealed
) values (
    '30020000-0000-0000-0000-000000000004',
    '30020000-0000-0000-0000-000000000002',
    '30020000-0000-0000-0000-000000000003',
    'Recently Saved Session', 'draft', timezone('utc', now()),
    '30020000-0000-0000-0000-000000000001', false
);
insert into public.property_status (
    property_id, org_id, status, active_session_id, draft_session_id,
    owner_user_id, owner_device_id, heartbeat_at, updated_by, status_reason
) values (
    '30020000-0000-0000-0000-000000000003',
    '30020000-0000-0000-0000-000000000002',
    'draft', '30020000-0000-0000-0000-000000000004',
    '30020000-0000-0000-0000-000000000004',
    '30020000-0000-0000-0000-000000000001',
    'ipad-test-device', timezone('utc', now()),
    '30020000-0000-0000-0000-000000000001', 'fast_local_draft_saved'
);


insert into storage.objects (id,bucket_id,name) values (gen_random_uuid(),'scoutcapture-session-snapshots',public.session_snapshot_expected_storage_path('30020000-0000-0000-0000-000000000002','30020000-0000-0000-0000-000000000003','30020000-0000-0000-0000-000000000004','draft','30020000-0000-0000-0000-000000000005')),(gen_random_uuid(),'scoutcapture-originals','sessions/30020000-0000-0000-0000-000000000004/shots/30020000-0000-0000-0000-000000000006/move.jpg');
insert into public.shots(id,org_id,property_id,session_id,shot_type,position,updated_by,storage_bucket,storage_path,upload_state,checksum_sha256)
select '30020000-0000-0000-0000-000000000006',org_id,property_id,id,'overview',1,updated_by,'scoutcapture-originals','sessions/30020000-0000-0000-0000-000000000004/shots/30020000-0000-0000-0000-000000000006/move.jpg','uploaded',repeat('a',64) from public.sessions where id='30020000-0000-0000-0000-000000000004';
insert into public.session_snapshots(id,org_id,property_id,session_id,snapshot_kind,snapshot_schema_version,trigger,session_status,payload_storage_bucket,payload_storage_path,payload_byte_size,raw_session_json_sha256,snapshot_payload_sha256,created_by,shot_count,media_manifest_count,supabase_storage_metadata_count)
select '30020000-0000-0000-0000-000000000005',org_id,property_id,id,'draft',1,'draft','draft','scoutcapture-session-snapshots',public.session_snapshot_expected_storage_path('30020000-0000-0000-0000-000000000002','30020000-0000-0000-0000-000000000003','30020000-0000-0000-0000-000000000004','draft','30020000-0000-0000-0000-000000000005'),555,repeat('b',64),repeat('c',64),updated_by,1,1,1 from public.sessions where id='30020000-0000-0000-0000-000000000004';
update public.shots set property_id='30020000-0000-0000-0000-000000000003',is_guided=true where id='30020000-0000-0000-0000-000000000006';
insert into public.guided_photo_notes(org_id,property_id,shot_id,created_by,note)
    select org_id,property_id,id,updated_by,'discard just this note' from public.shots
    where id='30020000-0000-0000-0000-000000000006';
insert into storage.objects(id,bucket_id,name) values
    (gen_random_uuid(),'scoutcapture-deliverables','orgs/30020000-0000-0000-0000-000000000002/properties/30020000-0000-0000-0000-000000000003/sessions/30020000-0000-0000-0000-000000000004/previews/original-jpg/qa.jpg'),
    (gen_random_uuid(),'scoutcapture-deliverables','orgs/30020000-0000-0000-0000-000000000002/properties/30020000-0000-0000-0000-000000000003/sessions/30020000-0000-0000-0000-000000000004/reports/keep.pdf'),
    (gen_random_uuid(),'scoutcapture-originals','sessions/30020000-0000-0000-0000-000000000007/shots/new/keep.jpg');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','30020000-0000-0000-0000-000000000001',true);
do $$
declare
pid uuid := '30020000-0000-0000-0000-000000000003';
sid uuid := '30020000-0000-0000-0000-000000000004';
snap uuid := '30020000-0000-0000-0000-000000000005';
outcome text;
begin
outcome:=public.claim_verified_draft_recovery_v2(pid,sid,snap,'phone-b',0);
raise notice 'move %',outcome;
assert outcome='claimed';
begin
 perform public.discard_saved_capture_draft(pid,sid,'ipad-test-device');
 raise exception 'unexpected old device discard';
exception when insufficient_privilege then raise notice 'old owner blocked';
end;
assert (public.discard_saved_capture_draft(pid,sid,'phone-b')).status='idle';
raise notice 'new owner discarded';
end;$$;
reset role;

-- A later capture must not interfere with the old cleanup, or be released by it.
update public.property_status set status='occupied', active_session_id='30020000-0000-0000-0000-000000000007',
    owner_device_id='phone-c',owner_user_id='30020000-0000-0000-0000-000000000001'
    where property_id='30020000-0000-0000-0000-000000000003';
do $$
declare
    sid uuid := '30020000-0000-0000-0000-000000000004';
    other uuid := '30020000-0000-0000-0000-000000000007';
    job jsonb;
    token uuid;
    ticket uuid;
    original text := 'sessions/' || sid || '/shots/30020000-0000-0000-0000-000000000006/move.jpg';
begin
    assert not has_function_privilege('authenticated','public.claim_discarded_draft_files(uuid)','execute');
    assert not has_function_privilege('anon','public.verify_discarded_draft_files(uuid,uuid)','execute');
    assert has_function_privilege('service_role','public.claim_discarded_draft_files(uuid)','execute');
    assert not exists (select 1 from public.shots where session_id=sid and deleted_at is null);
    assert not exists (select 1 from public.session_snapshots where session_id=sid and deleted_at is null);
    begin
        insert into storage.objects(bucket_id,name) values ('scoutcapture-originals', original || '.retry');
        raise exception 'Delayed upload recreated a discarded photo';
    exception when raise_exception then
        if sqlerrm <> 'This draft has been discarded.' then raise; end if;
    end;
    select event_key into strict ticket from public.discarded_capture_drafts where session_id=sid;
    assert ticket is not null;
    assert exists (select 1 from cron.job where jobname='discard-' || sid);
    assert public.claim_discarded_draft_files(gen_random_uuid()) is null;
    -- A shared photo must fail closed.
    insert into public.sessions(id, org_id, property_id, status, updated_by)
        select other, org_id, property_id, 'draft', updated_by from public.sessions where id=sid;
    insert into public.shots(id, org_id, session_id, shot_type, position, storage_bucket, storage_path, updated_by)
        select gen_random_uuid(), org_id, other, 'overview', 1, 'scoutcapture-originals', original, updated_by
        from public.sessions where id=other;
    begin
        assert public.claim_discarded_draft_files(ticket)->>'blocked' = 'true';
        assert not exists (select 1 from cron.job where jobname='discard-' || sid);
        raise exception 'rollback shared fixture' using errcode='Z0001';
    exception when sqlstate 'Z0001' then null;
    end;
    update public.shots set storage_path = 'sessions/' || other || '/shots/new/keep.jpg' where session_id=other;
    job := public.claim_discarded_draft_files(ticket);
    assert job->>'session'=sid::text and jsonb_array_length(job->'objects')=3;
    assert public.claim_discarded_draft_files(ticket) is null;
    token := (job->>'token')::uuid;
    update public.discarded_capture_drafts set cleanup_due_at=now() where session_id=sid;
    perform public.dispatch_discard_cleanup(sid);
    select event_key into strict ticket from public.discarded_capture_drafts where session_id=sid;
    job := public.claim_discarded_draft_files(ticket);
    begin
        perform public.verify_discarded_draft_files(sid,token);
        raise exception 'Stale claim succeeded';
    exception when raise_exception then
        if sqlerrm <> 'Invalid or expired cleanup claim' then raise; end if;
    end;
    -- Simulate the Storage API removing objects from the listing in stages.
    -- Only move fixture keys within this rolled-back, isolated test.
    update storage.objects set name='fixture-removed/' || name
        where name=original and bucket_id='scoutcapture-originals';
    assert not public.verify_discarded_draft_files(sid,(job->>'token')::uuid);
    update public.discarded_capture_drafts set cleanup_due_at=now() where session_id=sid;
    perform public.dispatch_discard_cleanup(sid);
    select event_key into strict ticket from public.discarded_capture_drafts where session_id=sid;
    job := public.claim_discarded_draft_files(ticket);
    assert jsonb_array_length(job->'objects')=2;
    update storage.objects set name='fixture-removed/' || name
        where name like '%/sessions/' || sid || '/previews/original-jpg/%'
           or name like '%/sessions/' || sid || '/snapshots/draft/%';
    assert public.verify_discarded_draft_files(sid,(job->>'token')::uuid);
    assert public.claim_discarded_draft_files(ticket) is null;
    assert exists (select 1 from public.property_status where active_session_id=other and status='occupied');
    assert exists (select 1 from storage.objects where name='sessions/' || other || '/shots/new/keep.jpg');
    assert exists (select 1 from storage.objects where name like 'orgs/%/sessions/' || sid || '/reports/keep.pdf');
    assert not exists (select 1 from cron.job where jobname='discard-' || sid);
    assert not exists (select 1 from public.shots where session_id=sid);
    assert not exists (select 1 from public.sessions where id=sid);
    assert not exists (select 1 from public.session_snapshots where session_id=sid);
    assert not exists (select 1 from public.guided_photo_notes where shot_id='30020000-0000-0000-0000-000000000006');
    assert exists (select 1 from public.discarded_capture_drafts where session_id=sid
        and device_id is null and property_id is null and discarded_by is null
        and cleanup_token is null and event_key is null and cleanup_due_at is null);
    assert exists (select 1 from public.sessions where id=other and deleted_at is null);
    raise notice 'PASS: safe retries, new capture, prior report, uploads and ownership';
end;
$$;
rollback;
