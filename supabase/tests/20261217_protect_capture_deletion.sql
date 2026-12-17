begin;

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    confirmation_token, email_change, email_change_token_new, recovery_token,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
    '17120600-0000-0000-0000-000000000001', 'authenticated', 'authenticated',
    'portal-verify-206-delete@example.test', '', timezone('utc', now()),
    '', '', '', '', '{"provider":"email","providers":["email"]}', '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
);
insert into public.users_profile (id, email, updated_by) values (
    '17120600-0000-0000-0000-000000000001',
    'portal-verify-206-delete@example.test',
    '17120600-0000-0000-0000-000000000001'
) on conflict (id) do nothing;
insert into public.orgs (id, name, slug, updated_by) values (
    '17120600-0000-0000-0000-000000000002',
    'Saved Draft Release Test Org', 'portal-verify-206-delete',
    '17120600-0000-0000-0000-000000000001'
);
insert into public.org_memberships (org_id, user_id, role, access_scope, updated_by) values (
    '17120600-0000-0000-0000-000000000002',
    '17120600-0000-0000-0000-000000000001',
    'owner', 'org', '17120600-0000-0000-0000-000000000001'
);
insert into public.properties (id, org_id, name, updated_by) values (
    '17120600-0000-0000-0000-000000000003',
    '17120600-0000-0000-0000-000000000002',
    'Saved Draft Release', '17120600-0000-0000-0000-000000000001'
);

-- Never exercise deletion against a customer property. The owner and both
-- phones here belong to the disposable test fixture above.
create function pg_temp.expect_denied(statement text) returns void language plpgsql as $$
begin
    begin
        execute statement;
    exception when sqlstate 'P0001' or insufficient_privilege then
        return;
    end;
    raise exception 'Expected rejection of %', statement;
end;
$$;
savepoint empty_property;
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '17120600-0000-0000-0000-000000000001', true);


do $test$
declare
    pid uuid := '17120600-0000-0000-0000-000000000003';
    sid uuid := '17120600-0000-0000-0000-000000000004';
    generation bigint;
    delete_sql text := format('select public.soft_delete_property(%L)',pid);
    discard_sql text := format('select public.discard_saved_capture_draft(%L,%L,%L)',pid,sid,'phone-A');
begin
    generation := (public.claim_user_capture_lease(pid,'phone-A','Test phone')->>'generation')::bigint;
    perform pg_temp.expect_denied(delete_sql);
    assert public.release_user_capture_lease('phone-A',generation);
    perform public.promote_local_property_status_draft(pid,sid,'phone-A');
    assert public.claim_open_saved_draft_capture(pid,sid,'phone-A') = 'claimed';
    perform pg_temp.expect_denied(delete_sql);
    perform pg_temp.expect_denied(discard_sql);
    perform pg_temp.expect_denied(format('select public.release_property_status_if_owner(%L,%L)',pid,'phone-B'));
    assert public.claim_open_saved_draft_capture(pid,sid,'phone-B') = 'not_owner';
    perform public.promote_local_property_status_draft(pid,sid,'phone-A');
    assert public.release_saved_draft_capture_occupancy(pid,sid,'phone-A') = 'released';
    assert not public.property_has_active_occupancy(pid);
    -- No sessions row exists for a phone-only draft.
    perform pg_temp.expect_denied(delete_sql);
    perform pg_temp.expect_denied(format('select public.discard_saved_capture_draft(%L,%L,%L)',pid,sid,'phone-B'));
    perform pg_temp.expect_denied(format('select public.discard_saved_capture_draft(%L,%L,%L)',pid,gen_random_uuid(),'phone-A'));
    assert (public.discard_saved_capture_draft(pid,sid,'phone-A')).status = 'idle';
    -- A lost response is safe to retry. A delayed checkpoint cannot resurrect the draft.
    assert (public.discard_saved_capture_draft(pid,sid,'phone-A')).status = 'idle';
    perform pg_temp.expect_denied(format('select public.promote_local_property_status_draft(%L,%L,%L)',pid,sid,'phone-A'));
    perform public.soft_delete_property(pid);
end;
$test$;
reset role;
do $$begin
    assert (select deleted_at is not null from public.properties where id='17120600-0000-0000-0000-000000000003');
end;$$;
rollback to empty_property;
insert into public.sessions (id,org_id,property_id,title,status,started_at,updated_by,is_sealed)
values ('17120600-0000-0000-0000-000000000004','17120600-0000-0000-0000-000000000002','17120600-0000-0000-0000-000000000003','Draft','draft',now(),'17120600-0000-0000-0000-000000000001',false),
    ('17120600-0000-0000-0000-000000000005','17120600-0000-0000-0000-000000000002','17120600-0000-0000-0000-000000000003','Previous','completed',now(),'17120600-0000-0000-0000-000000000001',true);
insert into public.shots(id,org_id,session_id,shot_type,position,updated_by)
select gen_random_uuid(),org_id,id,'overview',1,updated_by from public.sessions where property_id='17120600-0000-0000-0000-000000000003';
insert into public.property_status(property_id,org_id,status,draft_session_id,active_session_id,
    owner_user_id,owner_device_id,updated_by,last_exported_session_id)
values ('17120600-0000-0000-0000-000000000003','17120600-0000-0000-0000-000000000002','draft','17120600-0000-0000-0000-000000000004','17120600-0000-0000-0000-000000000004',
    '17120600-0000-0000-0000-000000000001','phone-B','17120600-0000-0000-0000-000000000001','17120600-0000-0000-0000-000000000005');
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '17120600-0000-0000-0000-000000000001', true);


do $test$
declare
    pid uuid := '17120600-0000-0000-0000-000000000003';
    sid uuid := '17120600-0000-0000-0000-000000000004';
begin
    perform pg_temp.expect_denied(format('select public.soft_delete_property(%L)',pid));
    perform pg_temp.expect_denied(format('select public.soft_delete_session(%L)',sid));
    perform pg_temp.expect_denied(format('select public.discard_saved_capture_draft(%L,%L,%L)',pid,sid,'phone-A'));
    assert (public.discard_saved_capture_draft(pid,sid,'phone-B')).status = 'exported';
    assert not exists (select 1 from public.fetch_recently_deleted_sessions('17120600-0000-0000-0000-000000000002',pid) where id=sid);
    perform pg_temp.expect_denied(format('select public.restore_session(%L)',sid));
end;
$test$;
reset role;
do $$begin
    assert (select deleted_at is null from public.properties where id='17120600-0000-0000-0000-000000000003');
    assert (select deleted_at is not null from public.shots where session_id='17120600-0000-0000-0000-000000000004');
    assert (select deleted_at is null from public.shots where session_id='17120600-0000-0000-0000-000000000005');
    assert (select status = 'abandoned' and deleted_at is not null from public.sessions where id='17120600-0000-0000-0000-000000000004');
    assert (select last_exported_session_id = '17120600-0000-0000-0000-000000000005'
        and draft_session_id is null from public.property_status where property_id='17120600-0000-0000-0000-000000000003');
end;$$;
rollback to empty_property;
-- An occupied status still protects a phone whose heartbeat stopped while offline.
insert into public.property_status(property_id,org_id,status,active_session_id,owner_user_id,owner_device_id,updated_by,heartbeat_at)
values ('17120600-0000-0000-0000-000000000003','17120600-0000-0000-0000-000000000002','occupied','17120600-0000-0000-0000-000000000004',
    '17120600-0000-0000-0000-000000000001','phone-A','17120600-0000-0000-0000-000000000001',now()-interval '1 day');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','17120600-0000-0000-0000-000000000001',true);
select pg_temp.expect_denied('select public.soft_delete_property(''17120600-0000-0000-0000-000000000003'')');
reset role;
update public.property_status set status='pending_export',pending_export_session_id=active_session_id where property_id='17120600-0000-0000-0000-000000000003';
set local role authenticated;
select pg_temp.expect_denied('select public.soft_delete_property(''17120600-0000-0000-0000-000000000003'')');
rollback;
