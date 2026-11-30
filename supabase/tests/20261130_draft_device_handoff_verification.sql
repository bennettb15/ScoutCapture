begin;

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    confirmation_token, email_change, email_change_token_new, recovery_token,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
    '30000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated',
    'draft-handoff-300001@example.test', '', timezone('utc', now()),
    '', '', '', '', '{"provider":"email","providers":["email"]}', '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
);

insert into public.users_profile (id, email, updated_by) values (
    '30000000-0000-0000-0000-000000000001',
    'draft-handoff-300001@example.test',
    '30000000-0000-0000-0000-000000000001'
) on conflict (id) do nothing;
insert into public.orgs (id, name, slug, updated_by) values (
    '30000000-0000-0000-0000-000000000002',
    'Draft Handoff Test Org', 'draft-handoff-300001',
    '30000000-0000-0000-0000-000000000001'
);
insert into public.org_memberships (org_id, user_id, role, access_scope, updated_by) values (
    '30000000-0000-0000-0000-000000000002',
    '30000000-0000-0000-0000-000000000001',
    'field', 'org', '30000000-0000-0000-0000-000000000001'
);
insert into public.properties (id, org_id, name, updated_by) values
    ('30000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000002', 'Moved Draft', '30000000-0000-0000-0000-000000000001'),
    ('30000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000002', 'Active Capture', '30000000-0000-0000-0000-000000000001');
insert into public.sessions (id, org_id, property_id, title, status, started_at, updated_by, is_sealed) values
    ('30000000-0000-0000-0000-000000000005', '30000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003', 'Moved Draft Session', 'draft', timezone('utc', now()), '30000000-0000-0000-0000-000000000001', false),
    ('30000000-0000-0000-0000-000000000006', '30000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000004', 'Active Capture Session', 'draft', timezone('utc', now()), '30000000-0000-0000-0000-000000000001', false);
insert into public.property_status (
    property_id, org_id, status, active_session_id, draft_session_id,
    owner_user_id, owner_device_id, heartbeat_at, updated_by, status_reason
) values
    ('30000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000002', 'draft', '30000000-0000-0000-0000-000000000005', '30000000-0000-0000-0000-000000000005', '30000000-0000-0000-0000-000000000001', 'ipad-test-device', timezone('utc', now()), '30000000-0000-0000-0000-000000000001', 'verified_cloud_draft_recovered'),
    ('30000000-0000-0000-0000-000000000004', '30000000-0000-0000-0000-000000000002', 'occupied', '30000000-0000-0000-0000-000000000006', null, '30000000-0000-0000-0000-000000000001', 'ipad-test-device', timezone('utc', now()), '30000000-0000-0000-0000-000000000001', 'capture_active');

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '30000000-0000-0000-0000-000000000001', true);

do $$
declare
    blocked boolean;
    owner_device text;
    test_property_id uuid;
    test_session_id uuid;
begin
    for test_property_id, test_session_id in
        select * from (values
            ('30000000-0000-0000-0000-000000000003'::uuid, '30000000-0000-0000-0000-000000000005'::uuid),
            ('30000000-0000-0000-0000-000000000004'::uuid, '30000000-0000-0000-0000-000000000006'::uuid)
        ) cases
    loop
        blocked := false;
        begin
            perform public.promote_local_property_status_draft(test_property_id, test_session_id, 'iphone-test-device');
        exception when sqlstate 'P0001' then
            blocked := true;
        end;
        if not blocked then
            raise exception 'Old device republished a moved draft or active capture for %', test_property_id;
        end if;
        select owner_device_id into owner_device from public.property_status where property_status.property_id = test_property_id;
        if owner_device is distinct from 'ipad-test-device' then
            raise exception 'Blocked write changed owner for %', test_property_id;
        end if;
    end loop;

    perform public.promote_local_property_status_draft(
        '30000000-0000-0000-0000-000000000003',
        '30000000-0000-0000-0000-000000000005',
        'ipad-test-device'
    );
    select owner_device_id into owner_device from public.property_status
    where property_status.property_id = '30000000-0000-0000-0000-000000000003';
    if owner_device is distinct from 'ipad-test-device' then
        raise exception 'Current device could not save its own draft';
    end if;
end;
$$;

rollback;
