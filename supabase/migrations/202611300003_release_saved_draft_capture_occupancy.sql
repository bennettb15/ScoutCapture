-- Saving a cloud-backed draft ends active capture without releasing the draft.
-- Only the same account and device that own that exact draft may clear its
-- transient occupancy. Any session lock remains a separate active-capture guard.
create or replace function public.release_saved_draft_capture_occupancy(
    target_property_id uuid,
    target_session_id uuid,
    target_device_id text
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
    target_org_id uuid := public.property_status_assert_writer(target_property_id);
    actor_id uuid := auth.uid();
    device_id text := nullif(btrim(target_device_id), '');
    current_status public.property_status%rowtype;
    draft_session public.sessions%rowtype;
    occupancy public.property_session_occupancy%rowtype;
begin
    if actor_id is null or device_id is null or length(device_id) > 128 then
        return 'invalid_actor_or_device';
    end if;

    select * into current_status
    from public.property_status
    where property_id = target_property_id and org_id = target_org_id
    for update;
    if current_status.property_id is null
       or current_status.status <> 'draft'
       or current_status.draft_session_id is distinct from target_session_id then
        return 'not_saved_draft';
    end if;
    if coalesce(current_status.owner_user_id, current_status.updated_by) is distinct from actor_id
       or nullif(btrim(coalesce(current_status.owner_device_id, '')), '') is distinct from device_id then
        return 'not_owner';
    end if;

    select * into draft_session
    from public.sessions
    where id = target_session_id and property_id = target_property_id
      and org_id = target_org_id and deleted_at is null
    for update;
    if draft_session.id is null or draft_session.status <> 'draft'
       or coalesce(draft_session.is_sealed, false) then
        return 'session_not_draft';
    end if;
    if draft_session.locked_by_user_id is not null
       or nullif(btrim(coalesce(draft_session.locked_by_device_id, '')), '') is not null
       or draft_session.locked_at is not null then
        return 'session_locked';
    end if;

    select * into occupancy
    from public.property_session_occupancy
    where property_id = target_property_id and org_id = target_org_id
    for update;
    if occupancy.property_id is not null then
        if (occupancy.occupied_by_user_id is not null
            and occupancy.occupied_by_user_id <> actor_id)
           or (nullif(btrim(coalesce(occupancy.occupied_by_device_id, '')), '') is not null
            and btrim(occupancy.occupied_by_device_id) <> device_id) then
            return 'occupied_elsewhere';
        end if;
        delete from public.property_session_occupancy
        where property_id = target_property_id and org_id = target_org_id;
    end if;

    return 'released';
end;
$$;

revoke all on function public.release_saved_draft_capture_occupancy(uuid, uuid, text) from public, anon;
grant execute on function public.release_saved_draft_capture_occupancy(uuid, uuid, text) to authenticated;
