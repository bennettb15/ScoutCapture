begin;

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    confirmation_token, email_change, email_change_token_new, recovery_token,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
    '30040000-0000-0000-0000-000000000001', 'authenticated', 'authenticated',
    'active-draft-lease-300004@example.test', '', timezone('utc', now()),
    '', '', '', '', '{"provider":"email","providers":["email"]}', '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
);
insert into public.users_profile (id, email, updated_by) values (
    '30040000-0000-0000-0000-000000000001',
    'active-draft-lease-300004@example.test',
    '30040000-0000-0000-0000-000000000001'
) on conflict (id) do nothing;
insert into public.orgs (id, name, slug, updated_by) values (
    '30040000-0000-0000-0000-000000000002',
    'Active Draft Lease Test Org', 'active-draft-lease-300004',
    '30040000-0000-0000-0000-000000000001'
);
insert into public.org_memberships (org_id, user_id, role, access_scope, updated_by) values (
    '30040000-0000-0000-0000-000000000002',
    '30040000-0000-0000-0000-000000000001',
    'field', 'org', '30040000-0000-0000-0000-000000000001'
);
insert into public.properties (id, org_id, name, updated_by) values (
    '30040000-0000-0000-0000-000000000003',
    '30040000-0000-0000-0000-000000000002',
    'Active Draft Lease', '30040000-0000-0000-0000-000000000001'
);
insert into public.sessions (
    id, org_id, property_id, title, status, started_at, updated_by, is_sealed,
    locked_by_user_id, locked_by_device_id, locked_at
) values (
    '30040000-0000-0000-0000-000000000004',
    '30040000-0000-0000-0000-000000000002',
    '30040000-0000-0000-0000-000000000003',
    'Saved Draft Session', 'draft', timezone('utc', now()),
    '30040000-0000-0000-0000-000000000001', false,
    '30040000-0000-0000-0000-000000000001',
    'ipad-test-device', timezone('utc', now())
);
insert into public.property_status (
    property_id, org_id, status, active_session_id, draft_session_id,
    owner_user_id, owner_device_id, heartbeat_at, updated_by, status_reason
) values (
    '30040000-0000-0000-0000-000000000003',
    '30040000-0000-0000-0000-000000000002',
    'draft', '30040000-0000-0000-0000-000000000004',
    '30040000-0000-0000-0000-000000000004',
    '30040000-0000-0000-0000-000000000001',
    'ipad-test-device', timezone('utc', now()),
    '30040000-0000-0000-0000-000000000001', 'fast_local_draft_saved'
);
insert into public.property_session_occupancy (
    property_id, org_id, occupied_by_user_id, occupied_by_device_id,
    occupied_at, updated_by
) values (
    '30040000-0000-0000-0000-000000000003',
    '30040000-0000-0000-0000-000000000002',
    '30040000-0000-0000-0000-000000000001',
    'ipad-test-device', timezone('utc', now()),
    '30040000-0000-0000-0000-000000000001'
);

delete from public.property_session_occupancy
where property_id = '30040000-0000-0000-0000-000000000003';
update public.sessions
set locked_by_user_id = null, locked_by_device_id = null, locked_at = null
where id = '30040000-0000-0000-0000-000000000004';

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '30040000-0000-0000-0000-000000000001', true);

do $$
begin
    if public.claim_open_saved_draft_capture(
        '30040000-0000-0000-0000-000000000003',
        '30040000-0000-0000-0000-000000000004',
        'ipad-test-device'
    ) <> 'claimed' then
        raise exception 'Owning device could not open saved draft';
    end if;
    if not exists (
        select 1 from public.property_status
        where property_id = '30040000-0000-0000-0000-000000000003'
          and status = 'occupied'
          and draft_session_id = '30040000-0000-0000-0000-000000000004'
    ) or not exists (
        select 1 from public.property_session_occupancy
        where property_id = '30040000-0000-0000-0000-000000000003'
          and occupied_by_device_id = 'ipad-test-device'
    ) then
        raise exception 'Open saved draft did not create property-specific active claim';
    end if;
    if public.claim_open_saved_draft_capture(
        '30040000-0000-0000-0000-000000000003',
        '30040000-0000-0000-0000-000000000004',
        'iphone-test-device'
    ) <> 'not_owner' then
        raise exception 'Second device entered active saved draft';
    end if;
    if public.claim_verified_draft_recovery_v2(
        '30040000-0000-0000-0000-000000000003',
        '30040000-0000-0000-0000-000000000004',
        '30040000-0000-0000-0000-000000000005',
        'iphone-test-device', 0
    ) <> 'not_draft' then
        raise exception 'Second device could move an active saved draft';
    end if;
end;
$$;

reset role;
update public.property_status
set status = 'draft', status_reason = 'fast_local_draft_saved',
    updated_by = '30040000-0000-0000-0000-000000000001'
where property_id = '30040000-0000-0000-0000-000000000003';
set local role authenticated;
do $$
begin
    if public.release_saved_draft_capture_occupancy(
        '30040000-0000-0000-0000-000000000003',
        '30040000-0000-0000-0000-000000000004',
        'ipad-test-device'
    ) <> 'released' then
        raise exception 'Saved draft exit did not release active claim';
    end if;
    if exists (
        select 1 from public.property_session_occupancy
        where property_id = '30040000-0000-0000-0000-000000000003'
    ) then
        raise exception 'Active occupancy remained after draft exit';
    end if;
end;
$$;

rollback;
