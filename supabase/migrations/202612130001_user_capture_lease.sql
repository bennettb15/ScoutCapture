-- One active camera device per signed-in user. Property-specific locks remain
-- separate. A lease is short-lived; every new shutter must renew it online.
create table if not exists public.user_capture_leases (
    user_id uuid primary key references auth.users(id) on delete cascade,
    device_id text,
    device_label text,
    property_id uuid,
    generation bigint not null default 0,
    expires_at timestamptz not null default '-infinity',
    updated_at timestamptz not null default now(),
    constraint user_capture_lease_device_length check (device_id is null or length(device_id) between 1 and 128),
    constraint user_capture_lease_label_length check (device_label is null or length(device_label) <= 64)
);

alter table public.user_capture_leases enable row level security;
revoke all on public.user_capture_leases from public, anon, authenticated;

-- All mutations lock the one row for auth.uid(). Generation advances on
-- takeover or explicit release, so a delayed response from the old device
-- cannot renew after handoff. Database time, not phone time, controls expiry.
create or replace function public.claim_user_capture_lease(
    target_property_id uuid,
    target_device_id text,
    target_device_label text default null
) returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
    actor_id uuid := auth.uid();
    normalized_device text := nullif(btrim(target_device_id), '');
    normalized_label text := left(nullif(btrim(target_device_label), ''), 64);
    lease public.user_capture_leases%rowtype;
    checked_at timestamptz := clock_timestamp();
begin
    if actor_id is null or normalized_device is null or length(normalized_device) > 128 then
        raise exception 'invalid_capture_identity' using errcode = '22023';
    end if;
    perform public.property_status_assert_writer(target_property_id);
    insert into public.user_capture_leases (user_id)
    values (actor_id) on conflict (user_id) do nothing;
    select * into lease from public.user_capture_leases where user_id = actor_id for update;
    if lease.device_id is not null and lease.device_id <> normalized_device
       and lease.expires_at > checked_at then
        return jsonb_build_object('granted', false, 'generation', lease.generation,
            'owner_device_id', lease.device_id, 'owner_device_label', lease.device_label,
            'expires_at', lease.expires_at);
    end if;
    update public.user_capture_leases set
        device_id = normalized_device,
        device_label = normalized_label,
        property_id = target_property_id,
        generation = case when lease.device_id = normalized_device
            and lease.expires_at > checked_at then lease.generation else lease.generation + 1 end,
        expires_at = checked_at + interval '60 seconds',
        updated_at = checked_at
    where user_id = actor_id returning * into lease;
    return jsonb_build_object('granted', true, 'generation', lease.generation,
        'owner_device_id', lease.device_id, 'owner_device_label', lease.device_label,
        'expires_at', lease.expires_at);
end;
$$;

create or replace function public.renew_user_capture_lease(
    target_device_id text,
    target_generation bigint
) returns boolean
language plpgsql security definer set search_path = public
as $$
declare
    checked_at timestamptz := clock_timestamp();
begin
    if auth.uid() is null or target_generation is null then return false; end if;
    update public.user_capture_leases set
        expires_at = checked_at + interval '60 seconds', updated_at = checked_at
    where user_id = auth.uid()
      and device_id = nullif(btrim(target_device_id), '')
      and generation = target_generation
      and expires_at > checked_at;
    return found;
end;
$$;

create or replace function public.release_user_capture_lease(
    target_device_id text,
    target_generation bigint
) returns boolean
language plpgsql security definer set search_path = public
as $$
begin
    if auth.uid() is null or target_generation is null then return false; end if;
    update public.user_capture_leases set
        device_id = null, device_label = null, property_id = null,
        generation = generation + 1, expires_at = clock_timestamp(),
        updated_at = clock_timestamp()
    where user_id = auth.uid()
      and device_id = nullif(btrim(target_device_id), '')
      and generation = target_generation;
    return found;
end;
$$;

revoke all on function public.claim_user_capture_lease(uuid,text,text) from public, anon;
revoke all on function public.renew_user_capture_lease(text,bigint) from public, anon;
revoke all on function public.release_user_capture_lease(text,bigint) from public, anon;
grant execute on function public.claim_user_capture_lease(uuid,text,text) to authenticated;
grant execute on function public.renew_user_capture_lease(text,bigint) to authenticated;
grant execute on function public.release_user_capture_lease(text,bigint) to authenticated;
