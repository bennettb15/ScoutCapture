-- Keep a previous device from republishing a draft after verified handoff.
create or replace function public.promote_local_property_status_draft(
    target_property_id uuid,
    target_session_id uuid,
    target_device_id text,
    target_status_reason text default 'fast_local_draft_saved'
)
returns public.property_status
language plpgsql
security definer
set search_path = public
as $$
declare
    target_org_id uuid := public.property_status_assert_writer(target_property_id);
    actor_id uuid := auth.uid();
    normalized_device_id text := nullif(btrim(coalesce(target_device_id, '')), '');
    existing public.property_status%rowtype;
    result public.property_status%rowtype;
begin
    if target_session_id is null or normalized_device_id is null then
        raise exception 'Local draft requires a session and device.' using errcode = '22023';
    end if;

    if exists (
        select 1 from public.sessions session_row
        where session_row.id = target_session_id
          and (session_row.org_id <> target_org_id or session_row.property_id <> target_property_id)
    ) then
        raise exception 'Draft session belongs to another property.' using errcode = 'P0001';
    end if;
    if exists (
        select 1 from public.sessions session_row
        where session_row.id = target_session_id
          and (session_row.deleted_at is not null
               or session_row.status <> 'draft'
               or coalesce(session_row.is_sealed, false)
               or session_row.completed_at is not null)
    ) then
        raise exception 'A completed session cannot reclaim a local draft.' using errcode = 'P0001';
    end if;

    select * into existing
    from public.property_status
    where property_id = target_property_id
    for update;

    -- An explicit verified move changes owner_device_id. A saved index on the
    -- old device must not publish this same draft back under the shared user.
    if existing.status in ('draft', 'occupied')
       and nullif(btrim(coalesce(existing.owner_device_id, '')), '') is not null
       and btrim(existing.owner_device_id) <> normalized_device_id then
        raise exception 'Draft or active capture is owned by another device.'
            using errcode = 'P0001';
    end if;

    perform public.property_status_assert_not_blocked(existing, normalized_device_id, true);
    if existing.local_draft_session_id = target_session_id
       and existing.updated_by is distinct from actor_id then
        raise exception 'Local draft belongs to another account.' using errcode = '42501';
    end if;
    if existing.status = 'draft'
       and existing.draft_session_id is distinct from target_session_id then
        raise exception 'Another unresolved draft is already present.' using errcode = 'P0001';
    end if;
    if existing.status = 'occupied'
       and not public.property_status_is_stale(existing.status, existing.heartbeat_at)
       and existing.active_session_id is distinct from target_session_id then
        raise exception 'A different capture owns this property.' using errcode = 'P0001';
    end if;

    insert into public.property_status (
        property_id, org_id, status, active_session_id, draft_session_id,
        local_draft_session_id, pending_export_session_id, last_exported_session_id,
        owner_user_id, owner_device_id, heartbeat_at, updated_by, status_reason, revision
    ) values (
        target_property_id, target_org_id, 'draft', target_session_id, target_session_id,
        target_session_id, null, existing.last_exported_session_id,
        null, normalized_device_id, timezone('utc', now()), actor_id,
        coalesce(nullif(btrim(target_status_reason), ''), 'fast_local_draft_saved'), 1
    )
    on conflict (property_id) do update
    set org_id = excluded.org_id,
        status = 'draft',
        active_session_id = excluded.active_session_id,
        draft_session_id = excluded.draft_session_id,
        local_draft_session_id = excluded.local_draft_session_id,
        pending_export_session_id = null,
        owner_user_id = null,
        owner_device_id = normalized_device_id,
        heartbeat_at = timezone('utc', now()),
        updated_by = actor_id,
        status_reason = excluded.status_reason,
        revision = public.property_status.revision + 1
    returning * into result;

    return result;
end;
$$;

