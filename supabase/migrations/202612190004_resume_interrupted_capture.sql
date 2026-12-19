-- A force-quit does not publish a saved draft. Re-enter the exact live
-- checkout with a current camera lease, without making it transferable.
create or replace function public.claim_open_saved_draft_capture(
    target_property_id uuid,
    target_session_id uuid,
    target_device_id text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
    target_org_id uuid := public.property_status_assert_writer(target_property_id);
    actor_id uuid := auth.uid();
    device_id text := nullif(btrim(target_device_id), '');
    current_status public.property_status%rowtype;
    interrupted boolean;
    draft_session public.sessions%rowtype;
    occupancy public.property_session_occupancy%rowtype;
    now_utc timestamptz := timezone('utc', now());
begin
    if actor_id is null or device_id is null or length(device_id) > 128 then
        return 'invalid_actor_or_device';
    end if;

    select * into current_status
    from public.property_status
    where property_id = target_property_id and org_id = target_org_id
    for update;
    interrupted := current_status.status = 'occupied'
        and current_status.draft_session_id is null
        and current_status.active_session_id = target_session_id;
    if target_session_id is null or current_status.property_id is null
       or current_status.status not in ('draft', 'occupied')
       or (current_status.draft_session_id is distinct from target_session_id
           and interrupted is not true) then
        return 'not_saved_draft';
    end if;
    if coalesce(current_status.owner_user_id, current_status.updated_by) is distinct from actor_id
       or nullif(btrim(coalesce(current_status.owner_device_id, '')), '') is distinct from device_id then
        return 'not_owner';
    end if;

    if interrupted then
        if current_status.owner_user_id is distinct from actor_id
           or (current_status.local_draft_session_id is not null
               and current_status.local_draft_session_id <> target_session_id)
           or current_status.pending_export_session_id is not null
           or current_status.last_exported_session_id = target_session_id
           or exists (select from public.gallery_recoveries where session_id = target_session_id)
           or exists (select from public.paused_capture_checkouts where session_id = target_session_id)
           or exists (select from public.discarded_capture_drafts where session_id = target_session_id)
           or exists (select from public.draft_lock_cleanups where session_id = target_session_id)
           or exists (select from public.session_upload_intents where session_id = target_session_id
                      and completed_snapshot_id is null) then
            return 'not_saved_draft';
        end if;
        perform 1 from public.user_capture_leases l
        where l.user_id = actor_id and l.device_id = target_device_id
          and l.property_id = target_property_id and l.expires_at > clock_timestamp()
        for update;
        if not found then return 'not_owner'; end if;
    end if;

    select * into draft_session
    from public.sessions
    where id = target_session_id
    for update;
    -- A local-only draft may have no sessions row yet. Its exact session,
    -- account, and device are still proved by the locked property_status row.
    if draft_session.id is null then
        if not interrupted and current_status.local_draft_session_id is distinct from target_session_id then
            return 'session_not_draft';
        end if;
    elsif draft_session.property_id is distinct from target_property_id
       or draft_session.org_id is distinct from target_org_id
       or draft_session.deleted_at is not null or draft_session.status is distinct from 'draft'
       or draft_session.completed_at is not null or draft_session.exported_at is not null
       or draft_session.first_delivered_at is not null
       or coalesce(draft_session.is_sealed, false) then
        return 'session_not_draft';
    elsif (draft_session.locked_by_user_id is not null
           and draft_session.locked_by_user_id <> actor_id)
       or (nullif(btrim(coalesce(draft_session.locked_by_device_id, '')), '') is not null
           and btrim(draft_session.locked_by_device_id) <> device_id) then
        return 'session_locked_elsewhere';
    end if;

    select * into occupancy
    from public.property_session_occupancy
    where property_id = target_property_id and org_id = target_org_id
    for update;
    if occupancy.property_id is not null
       and ((occupancy.occupied_by_user_id is not null
             and occupancy.occupied_by_user_id <> actor_id)
            or (nullif(btrim(coalesce(occupancy.occupied_by_device_id, '')), '') is not null
                and btrim(occupancy.occupied_by_device_id) <> device_id)) then
        return 'occupied_elsewhere';
    end if;

    insert into public.property_session_occupancy (
        property_id, org_id, occupied_by_user_id, occupied_by_device_id,
        occupied_at, updated_at, updated_by
    ) values (
        target_property_id, target_org_id, actor_id, device_id,
        now_utc, now_utc, actor_id
    )
    on conflict (property_id) do update
    set occupied_by_user_id = actor_id,
        occupied_by_device_id = device_id,
        occupied_at = now_utc,
        updated_at = now_utc,
        updated_by = actor_id;

    update public.property_status
    set status = 'occupied',
        active_session_id = target_session_id,
        owner_user_id = actor_id,
        owner_device_id = device_id,
        heartbeat_at = now_utc,
        updated_by = actor_id,
        status_reason = case when interrupted then 'interrupted_capture_resumed'
                             else 'saved_draft_capture_active' end,
        revision = revision + 1
    where property_id = target_property_id and org_id = target_org_id;
    return 'claimed';
end;
$$;

revoke all on function public.claim_open_saved_draft_capture(uuid, uuid, text) from public, anon;
grant execute on function public.claim_open_saved_draft_capture(uuid, uuid, text) to authenticated;
