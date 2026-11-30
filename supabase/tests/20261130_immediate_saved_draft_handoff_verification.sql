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

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '30020000-0000-0000-0000-000000000001', true);

do $$
declare
    outcome text;
begin
    outcome := public.claim_verified_draft_recovery_v2(
        '30020000-0000-0000-0000-000000000003',
        '30020000-0000-0000-0000-000000000004',
        '30020000-0000-0000-0000-000000000005',
        'iphone-test-device', 0
    );
    if outcome <> 'checkpoint_incomplete_or_stale' then
        raise exception 'Idle saved draft did not pass recency guard: %', outcome;
    end if;
end;
$$;

reset role;
update public.sessions
set locked_by_user_id = '30020000-0000-0000-0000-000000000001',
    locked_by_device_id = 'ipad-test-device',
    locked_at = timezone('utc', now())
where id = '30020000-0000-0000-0000-000000000004';
set local role authenticated;
do $$
declare
    outcome text;
begin
    outcome := public.claim_verified_draft_recovery_v2(
        '30020000-0000-0000-0000-000000000003',
        '30020000-0000-0000-0000-000000000004',
        '30020000-0000-0000-0000-000000000005',
        'iphone-test-device', 0
    );
    if outcome <> 'recent_session_lock' then
        raise exception 'Active session lock was not protected: %', outcome;
    end if;
end;
$$;

rollback;
