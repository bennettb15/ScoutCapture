create or replace function public.pause_expired_empty_checkout(pid uuid)
returns boolean language plpgsql set search_path = '' as $$
declare
    p public.property_status%rowtype;
    sid uuid;
begin
    select * into p from public.property_status where property_id=pid for update nowait;
    sid := p.active_session_id;
    if sid is null or p.status <> 'occupied' or p.draft_session_id is not null
       or p.local_draft_session_id is not null or p.pending_export_session_id is not null
       or p.recovered_checkout_session_id=sid or p.last_exported_session_id=sid
       or greatest(p.heartbeat_at,p.updated_at)>=now()-interval '3 minutes'
    then return false; end if;

    -- An earlier draft may have been recovered and then discarded or
    -- exported. Only ignore a different, confirmed terminal session.
    -- Successful discard cleanup retains just the globally unique ID.
    if p.recovered_checkout_session_id is not null
       and not exists(select from public.discarded_capture_drafts
                      where session_id=p.recovered_checkout_session_id and property_id is null
                        and cleanup_due_at is null and not needs_review)
       and not exists(select from public.sessions where id=p.recovered_checkout_session_id
                      and property_id=pid and org_id=p.org_id and status='completed'
                      and exported_at is not null and deleted_at is null)
    then return false; end if;

    -- Serialize with new leases, occupancy and session creation. The normal
    -- preservation procedure rechecks the revision and all activity guards.
    perform 1 from public.properties where id=pid and org_id=p.org_id and deleted_at is null
        for update nowait;
    if not found or exists(select from public.sessions where id=sid)
       or exists(select from public.shots where session_id=sid)
       or exists(select from public.session_snapshots where session_id=sid)
       or exists(select from public.session_upload_intents where session_id=sid)
       or exists(select from storage.objects where bucket_id='scoutcapture-originals'
                 and name like 'sessions/'||sid||'/%')
       or exists(select from storage.objects where bucket_id='scoutcapture-session-snapshots'
                 and name like 'orgs/'||p.org_id||'/properties/'||pid||'/sessions/'||sid||'/%')
    then return false; end if;
    if public.set_interrupted_checkout_aside(pid,sid,p.revision,false) is distinct from 'preserved'
    then return false; end if;
    update public.paused_capture_checkouts set automatic=true where session_id=sid;
    return true;
exception when lock_not_available then return false;
end;
$$;
