-- A retake in the same session replaces the discarded photo. A photo from a
-- completed earlier session is never removed by this operation.
create or replace function public.register_session_upload_intent_v2(
    p_org_id uuid,
    p_property_id uuid,
    p_session_id uuid,
    p_session_type text,
    p_report_mode text,
    p_expected_shot_count integer,
    p_current_shot_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    current_count integer;
    current_id uuid;
    ancestor_id uuid;
    next_ancestor_id uuid;
    ancestor_session_id uuid;
    visited uuid[];
    hop integer;
begin
    if auth.uid() is null or not public.has_property_access(p_org_id, p_property_id) then
        raise exception 'upload_intent_access_denied';
    end if;
    if p_current_shot_ids is null or p_expected_shot_count <= 0 or
       cardinality(p_current_shot_ids) <> p_expected_shot_count or
       array_position(p_current_shot_ids, null) is not null or
       (select count(distinct id) from unnest(p_current_shot_ids) as current_shot(id)) <> p_expected_shot_count then
        raise exception 'upload_intent_invalid_current_shots';
    end if;
    if not exists (
        select 1 from public.sessions s
        where s.id = p_session_id and s.org_id = p_org_id
          and s.property_id = p_property_id and s.status = 'completed'
          and s.is_sealed = true and s.deleted_at is null
          and s.updated_by = auth.uid()
    ) then
        raise exception 'upload_intent_session_not_sealed';
    end if;
    if exists (
        select 1 from public.session_upload_intents i
        where i.session_id = p_session_id and i.completed_snapshot_id is not null
    ) then
        raise exception 'upload_intent_already_completed_or_changed';
    end if;
    select count(*) into current_count from public.shots shot
    where shot.org_id = p_org_id and shot.property_id = p_property_id
      and shot.session_id = p_session_id and shot.deleted_at is null
      and shot.id = any(p_current_shot_ids);
    if current_count <> p_expected_shot_count then
        raise exception 'upload_intent_current_shots_missing';
    end if;

    -- Collapse each chain through this session. The surviving photo points
    -- directly to the earlier completed session, or to no predecessor when
    -- the discarded photo was first taken in this session.
    foreach current_id in array p_current_shot_ids loop
        select shot.supersedes_shot_id into ancestor_id from public.shots shot
        where shot.id = current_id and shot.org_id = p_org_id
          and shot.property_id = p_property_id and shot.session_id = p_session_id;
        visited := array[current_id];
        for hop in 1..100 loop
            exit when ancestor_id is null;
            if ancestor_id = any(visited) then
                raise exception 'upload_intent_retake_cycle';
            end if;
            visited := array_append(visited, ancestor_id);
            select shot.session_id, shot.supersedes_shot_id
              into ancestor_session_id, next_ancestor_id
            from public.shots shot
            where shot.id = ancestor_id and shot.org_id = p_org_id
              and shot.property_id = p_property_id;
            if not found then
                raise exception 'upload_intent_retake_predecessor_missing';
            end if;
            exit when ancestor_session_id <> p_session_id;
            ancestor_id := next_ancestor_id;
        end loop;
        if ancestor_id is not null and ancestor_session_id = p_session_id then
            raise exception 'upload_intent_retake_chain_too_long';
        end if;
        update public.shots shot set
            supersedes_shot_id = ancestor_id,
            capture_kind = case
                when ancestor_id is null and shot.capture_kind = 'retake'
                then case when p_session_type = 'punchlist_visit'
                          then 'follow_up_capture' else 'captured' end
                else shot.capture_kind end,
            replacement_reason = case when ancestor_id is null then null
                                      else shot.replacement_reason end
        where shot.id = current_id and shot.org_id = p_org_id
          and shot.property_id = p_property_id and shot.session_id = p_session_id;
    end loop;

    -- Keep discarded rows until the report worker removes their Storage
    -- objects, but exclude them from upload counts, snapshots and galleries.
    update public.shots shot set
        deleted_at = timezone('utc', now()),
        lifecycle_state = 'superseded',
        replacement_reason = 'same_session_retake_discarded',
        hidden_from_gallery = true,
        hidden_from_reports = true,
        lifecycle_updated_at = timezone('utc', now())
    where shot.org_id = p_org_id and shot.property_id = p_property_id
      and shot.session_id = p_session_id and shot.deleted_at is null
      and not (shot.id = any(p_current_shot_ids));

    perform public.register_session_upload_intent(
        p_org_id, p_property_id, p_session_id, p_session_type,
        p_report_mode, p_expected_shot_count
    );
end;
$$;

revoke all on function public.register_session_upload_intent_v2(uuid, uuid, uuid, text, text, integer, uuid[]) from public, anon;
grant execute on function public.register_session_upload_intent_v2(uuid, uuid, uuid, text, text, integer, uuid[]) to authenticated;
