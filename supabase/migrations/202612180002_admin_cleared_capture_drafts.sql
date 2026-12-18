-- Only answer for specific local IDs on properties the caller can access.
-- Absence (including an offline-only draft) is never evidence of a discard.
create or replace function public.terminal_capture_drafts(target_org_id uuid, target_drafts jsonb)
returns table(property_id uuid, session_id uuid, outcome text)
language sql stable security definer set search_path = '' as $$
    with requested as (
        select distinct r.property_id, r.session_id
        from jsonb_to_recordset(target_drafts) r(property_id uuid, session_id uuid)
        where auth.uid() is not null and r.session_id is not null
          and public.has_property_access(target_org_id, r.property_id)
        limit 100
    )
    select distinct r.property_id, r.session_id,
           case when d.session_id is not null or c.session_id is not null
                then 'discarded' else 'exported' end
    from requested r
    -- After successful cleanup only the globally unique discarded session ID survives.
    left join public.discarded_capture_drafts d on d.session_id = r.session_id
        and (d.property_id is null or d.property_id = r.property_id)
    -- Portal cleanup has its own journal. Only its verified final state is proof,
    -- including device-only drafts that never had a sessions row.
    left join public.draft_lock_cleanups c on c.session_id = r.session_id
        and c.org_id = target_org_id and c.property_id = r.property_id
        and c.status = 'completed' and c.completed_at is not null
    left join public.sessions s on s.id = r.session_id and s.org_id = target_org_id
        and s.property_id = r.property_id and s.status = 'completed'
        and s.exported_at is not null and s.deleted_at is null
    where (d.session_id is not null or c.session_id is not null or s.id is not null)
      and not exists (
          select 1 from public.property_status p
          where p.property_id = r.property_id and p.org_id = target_org_id
            and r.session_id in (p.draft_session_id, p.local_draft_session_id,
                                    p.active_session_id, p.pending_export_session_id)
      );
$$;
revoke all on function public.terminal_capture_drafts(uuid,jsonb) from public, anon;
grant execute on function public.terminal_capture_drafts(uuid,jsonb) to authenticated;
