-- Recovered from the production migration ledger; previously applied.
-- Version 202612110002; original migration source is unavailable in this checkout.

-- Allow abandoned drafts with automatic draft checkpoints to be cleared.
-- The checkpoint payloads are included in the same retryable storage journal,
-- while sealed snapshots and any report/export reference still block cleanup.
create or replace function public.draft_lock_review_token(target_property_id uuid)
returns text language sql stable security definer set search_path = public as $$
    select md5(concat_ws('|',
        status_row.property_id::text, status_row.org_id::text,
        status_row.status, status_row.revision::text,
        status_row.updated_at::text, status_row.heartbeat_at::text,
        status_row.draft_session_id::text, status_row.local_draft_session_id::text,
        status_row.active_session_id::text, status_row.owner_user_id::text,
        status_row.owner_device_id, status_row.updated_by::text,
        coalesce(session_row.revision::text, 'local-only'),
        coalesce(session_row.status, 'local-only'),
        coalesce(session_row.updated_at::text, ''),
        coalesce((select string_agg(concat_ws(':', shot.id::text,
            shot.revision::text, shot.storage_bucket, shot.storage_path,
            shot.upload_state, shot.deleted_at::text, shot.updated_at::text), '|' order by shot.id)
            from public.shots shot where shot.session_id = status_row.draft_session_id), ''),
        coalesce((select string_agg(concat_ws(':', snapshot.id::text,
            snapshot.revision::text, snapshot.snapshot_kind, snapshot.session_status,
            snapshot.is_sealed::text, snapshot.payload_storage_bucket,
            snapshot.payload_storage_path, snapshot.exported_at::text,
            snapshot.first_delivered_at::text, snapshot.deleted_at::text,
            snapshot.updated_at::text), '|' order by snapshot.id)
            from public.session_snapshots snapshot
            where snapshot.session_id = status_row.draft_session_id), ''),
        coalesce((select concat_ws(':', occupancy.occupied_by_user_id::text,
            occupancy.occupied_by_device_id, occupancy.occupied_at::text,
            occupancy.updated_at::text)
            from public.property_session_occupancy occupancy
            where occupancy.property_id = status_row.property_id), '')
    ))
    from public.property_status status_row
    left join public.sessions session_row on session_row.id = status_row.draft_session_id
    where status_row.property_id = target_property_id;
$$;

revoke all on function public.draft_lock_review_token(uuid) from public, anon, authenticated;

grant execute on function public.draft_lock_review_token(uuid) to service_role;

create or replace function public.draft_lock_cloud_fingerprint(target_property_id uuid)
returns text language sql stable security definer set search_path = public as $$
    select md5(coalesce(string_agg(object_row.bucket_id || ':' || object_row.name,
        '|' order by object_row.bucket_id, object_row.name), ''))
    from public.property_status status_row
    left join storage.objects object_row on
        (object_row.bucket_id = 'scoutcapture-originals'
         and object_row.name like 'sessions/' || status_row.draft_session_id::text || '/shots/%')
        or (object_row.bucket_id = 'scoutcapture-deliverables'
         and object_row.name like 'orgs/' || status_row.org_id::text ||
             '/properties/' || status_row.property_id::text || '/sessions/' ||
             status_row.draft_session_id::text || '/previews/original-jpg/%')
        or (object_row.bucket_id = 'scoutcapture-session-snapshots'
         and object_row.name like 'orgs/' || status_row.org_id::text ||
             '/properties/' || status_row.property_id::text || '/sessions/' ||
             status_row.draft_session_id::text || '/snapshots/draft/%')
    where status_row.property_id = target_property_id;
$$;

revoke all on function public.draft_lock_cloud_fingerprint(uuid) from public, anon, authenticated;

grant execute on function public.draft_lock_cloud_fingerprint(uuid) to service_role;

create or replace function public.review_draft_locks()
returns jsonb language sql stable security definer set search_path = public as $$
    select coalesce(jsonb_agg(jsonb_build_object(
        'orgId', status_row.org_id, 'orgName', org_row.name,
        'propertyId', status_row.property_id, 'propertyName', property_row.name,
        'status', status_row.status, 'statusReason', status_row.status_reason,
        'lockState', case
            when (session_row.locked_by_user_id is not null
              or nullif(btrim(coalesce(session_row.locked_by_device_id, '')), '') is not null
              or session_row.locked_at is not null)
              and greatest(session_row.locked_at, session_row.updated_at)
                >= timezone('utc', now()) - interval '3 minutes'
              then 'Session lock active'
            when greatest(status_row.updated_at, status_row.heartbeat_at,
                session_row.updated_at,
                (select max(shot.updated_at) from public.shots shot
                 where shot.session_id = status_row.draft_session_id and shot.deleted_at is null),
                (select max(object_row.updated_at) from storage.objects object_row
                 where object_row.bucket_id = 'scoutcapture-originals'
                   and object_row.name like 'sessions/' || status_row.draft_session_id::text || '/shots/%'))
                >= timezone('utc', now()) - interval '3 minutes'
              or exists (select 1 from public.property_session_occupancy occupancy
                  where occupancy.property_id = status_row.property_id
                    and greatest(occupancy.updated_at, occupancy.occupied_at)
                      >= timezone('utc', now()) - interval '3 minutes')
              then 'Recent capture activity'
            when session_row.locked_by_user_id is not null
              or nullif(btrim(coalesce(session_row.locked_by_device_id, '')), '') is not null
              or session_row.locked_at is not null then 'Stale session lock'
            else 'Idle draft lock'
        end,
        'sessionId', status_row.draft_session_id,
        'localOnly', session_row.id is null,
        'ownerEmail', coalesce(owner_profile.email, update_profile.email, 'Unknown'),
        'ownerUserId', status_row.owner_user_id,
        'ownerDeviceId', status_row.owner_device_id,
        'sessionStatus', session_row.status,
        'startedAt', session_row.started_at,
        'lastActivityAt', greatest(status_row.updated_at,
            status_row.heartbeat_at, session_row.updated_at,
            (select max(shot.updated_at) from public.shots shot
             where shot.session_id = status_row.draft_session_id and shot.deleted_at is null),
            (select max(object_row.updated_at) from storage.objects object_row
             where object_row.bucket_id = 'scoutcapture-originals'
               and object_row.name like 'sessions/' || status_row.draft_session_id::text || '/shots/%')),
        'cloudObjectCount', (select count(*) from storage.objects object_row
            where object_row.bucket_id = 'scoutcapture-originals'
              and object_row.name like 'sessions/' || status_row.draft_session_id::text || '/shots/%'),
        'reviewToken', public.draft_lock_review_token(status_row.property_id),
        'cloudFingerprint', public.draft_lock_cloud_fingerprint(status_row.property_id),
        'photos', coalesce((select jsonb_agg(jsonb_build_object(
            'id', shot.id, 'capturedAt', shot.captured_at,
            'bucket', shot.storage_bucket, 'path', shot.storage_path,
            'uploadState', shot.upload_state,
            'cloudPresent', exists (select 1 from storage.objects object_row
                where object_row.bucket_id = shot.storage_bucket
                  and object_row.name = shot.storage_path),
            'building', shot.building,
            'elevation', shot.elevation, 'detailType', shot.detail_type
        ) order by shot.position, shot.captured_at, shot.id)
        from public.shots shot where shot.session_id = status_row.draft_session_id
          and shot.deleted_at is null), '[]'::jsonb),
        'cleanup', (select jsonb_build_object('id', job.id, 'status', job.status,
            'attemptCount', job.attempt_count, 'lastError', job.last_error,
            'lockedAt', job.locked_at)
            from public.draft_lock_cleanups job
            where job.property_id = status_row.property_id and job.status <> 'completed'
            limit 1)
    ) order by org_row.name, property_row.name), '[]'::jsonb)
    from public.property_status status_row
    join public.orgs org_row on org_row.id = status_row.org_id and org_row.deleted_at is null
    join public.properties property_row on property_row.id = status_row.property_id
        and property_row.deleted_at is null
    left join public.sessions session_row on session_row.id = status_row.draft_session_id
        and session_row.deleted_at is null
    left join public.users_profile owner_profile on owner_profile.id = status_row.owner_user_id
    left join public.users_profile update_profile on update_profile.id = status_row.updated_by
    where status_row.status = 'draft' and status_row.draft_session_id is not null;
$$;

revoke all on function public.review_draft_locks() from public, anon, authenticated;

grant execute on function public.review_draft_locks() to service_role;

create or replace function public.request_draft_lock_cleanup(
    target_property_id uuid, expected_review_token text,
    expected_cloud_fingerprint text, actor_id uuid
) returns uuid language plpgsql security definer set search_path = public as $$
declare
    current_status public.property_status%rowtype;
    draft_session public.sessions%rowtype;
    occupancy public.property_session_occupancy%rowtype;
    stale_before timestamptz := timezone('utc', now()) - interval '3 minutes';
    objects jsonb;
    job_id uuid;
begin
    if actor_id is null or not exists (select 1 from public.users_profile where id = actor_id) then
        raise exception 'Authenticated operator required';
    end if;
    select * into current_status from public.property_status
    where property_id = target_property_id for update;
    if current_status.property_id is null or current_status.status <> 'draft'
       or current_status.draft_session_id is null
       or current_status.pending_export_session_id is not null then
        raise exception 'Draft status changed; refresh before clearing';
    end if;
    if public.draft_lock_review_token(target_property_id) is distinct from expected_review_token then
        raise exception 'Draft, owner, photos, or selected session changed; refresh before clearing';
    end if;
    if public.draft_lock_cloud_fingerprint(target_property_id) is distinct from expected_cloud_fingerprint then
        raise exception 'Cloud photos changed; refresh before clearing';
    end if;
    if exists (select 1 from public.draft_lock_cleanups
        where property_id = target_property_id and status <> 'completed') then
        raise exception 'A cleanup already exists; retry that cleanup';
    end if;
    select * into draft_session from public.sessions
    where id = current_status.draft_session_id for update;
    if draft_session.id is not null and (
        draft_session.org_id is distinct from current_status.org_id
        or draft_session.property_id is distinct from target_property_id
        or draft_session.deleted_at is not null or draft_session.status <> 'draft'
        or coalesce(draft_session.is_sealed, false)
        or draft_session.completed_at is not null or draft_session.exported_at is not null
        or draft_session.first_delivered_at is not null
        or ((draft_session.locked_by_user_id is not null
            or nullif(btrim(coalesce(draft_session.locked_by_device_id, '')), '') is not null
            or draft_session.locked_at is not null)
            and greatest(draft_session.locked_at, draft_session.updated_at) >= stale_before)) then
        raise exception 'Session is active or no longer an unsealed draft';
    end if;
    if draft_session.id is null and current_status.local_draft_session_id
        is distinct from current_status.draft_session_id then
        raise exception 'Draft session is missing but is not marked device-only';
    end if;
    select * into occupancy from public.property_session_occupancy
    where property_id = target_property_id for update;
    if greatest(current_status.updated_at, current_status.heartbeat_at,
        draft_session.updated_at, occupancy.updated_at,
        (select max(updated_at) from public.shots
         where session_id = current_status.draft_session_id and deleted_at is null),
        (select max(object_row.updated_at) from storage.objects object_row
         where object_row.bucket_id = 'scoutcapture-originals'
           and object_row.name like 'sessions/' || current_status.draft_session_id::text || '/shots/%')) >= stale_before
       or (occupancy.property_id is not null and occupancy.occupied_at >= stale_before) then
        raise exception 'Capture has recent activity; wait and review again';
    end if;
    if exists (select 1 from public.sessions session_row
        where session_row.property_id = target_property_id and session_row.org_id = current_status.org_id
          and session_row.id <> current_status.draft_session_id
          and session_row.deleted_at is null and session_row.status = 'draft')
       or exists (select 1 from public.session_upload_intents intent
        where intent.property_id = target_property_id and intent.completed_snapshot_id is null)
       or exists (select 1 from public.session_snapshots snapshot
        where snapshot.session_id = current_status.draft_session_id
          and snapshot.deleted_at is null and (
            snapshot.snapshot_kind is distinct from 'draft'
            or snapshot.session_status is distinct from 'draft'
            or snapshot.is_sealed is distinct from false
            or snapshot.exported_at is not null
            or snapshot.first_delivered_at is not null
            or snapshot.payload_storage_bucket is distinct from 'scoutcapture-session-snapshots'
            or snapshot.payload_storage_path is null
            or snapshot.payload_storage_path not like
              'orgs/' || current_status.org_id::text ||
              '/properties/' || target_property_id::text || '/sessions/' ||
              current_status.draft_session_id::text || '/snapshots/draft/%'))
       or exists (select 1 from public.report_packages package_row
        where package_row.session_id = current_status.draft_session_id
          and package_row.deleted_at is null)
       or exists (select 1 from public.temporary_exports export_row
        where export_row.session_id = current_status.draft_session_id
          and export_row.deleted_at is null)
       or exists (select 1 from public.report_packages package_row
        where package_row.property_id = target_property_id and package_row.deleted_at is null
          and package_row.status in ('queued', 'generating', 'processing'))
       or exists (select 1 from public.temporary_exports export_row
        where export_row.property_id = target_property_id and export_row.deleted_at is null
          and export_row.status in ('queued', 'generating', 'processing'))
       or exists (select 1 from public.on_demand_report_requests request_row
        where request_row.property_id = target_property_id
          and request_row.status in ('queued', 'generating')) then
        raise exception 'Another draft, upload, export, or report is underway';
    end if;
    if exists (select 1 from public.shots shot
        where shot.session_id = current_status.draft_session_id and shot.deleted_at is null
          and shot.storage_path is not null and (
            shot.storage_bucket is distinct from 'scoutcapture-originals'
            or shot.storage_path not like 'sessions/' || current_status.draft_session_id::text || '/shots/%')) then
        raise exception 'Draft photo uses an unexpected storage path';
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('bucket', object_row.bucket_id,
        'path', object_row.name) order by object_row.bucket_id, object_row.name), '[]'::jsonb)
    into objects from storage.objects object_row
    where (object_row.bucket_id = 'scoutcapture-originals'
            and object_row.name like 'sessions/' || current_status.draft_session_id::text || '/shots/%')
       or (object_row.bucket_id = 'scoutcapture-deliverables'
            and object_row.name like 'orgs/' || current_status.org_id::text ||
                '/properties/' || target_property_id::text || '/sessions/' ||
                current_status.draft_session_id::text || '/previews/original-jpg/%')
       or (object_row.bucket_id = 'scoutcapture-session-snapshots'
            and object_row.name like 'orgs/' || current_status.org_id::text ||
                '/properties/' || target_property_id::text || '/sessions/' ||
                current_status.draft_session_id::text || '/snapshots/draft/%');
    insert into public.draft_lock_cleanups(org_id, property_id, session_id,
        requested_by, review_token, storage_objects)
    values(current_status.org_id, target_property_id,
        current_status.draft_session_id, actor_id, expected_review_token, objects)
    returning id into job_id;
    return job_id;
end;
$$;

revoke all on function public.request_draft_lock_cleanup(uuid, text, text, uuid) from public, anon, authenticated;

grant execute on function public.request_draft_lock_cleanup(uuid, text, text, uuid) to service_role;

create or replace function public.claim_draft_lock_cleanup(target_job_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare job public.draft_lock_cleanups%rowtype;
begin
    select * into job from public.draft_lock_cleanups where id = target_job_id for update;
    if job.id is null or job.status = 'completed' then
        raise exception 'Cleanup is unavailable';
    end if;
    if job.status = 'processing' and job.locked_at > timezone('utc', now()) - interval '5 minutes' then
        raise exception 'Cleanup is already running';
    end if;
    update public.draft_lock_cleanups set status = 'processing',
        attempt_count = attempt_count + 1, locked_at = timezone('utc', now()),
        updated_at = timezone('utc', now()), last_error = null
    where id = target_job_id returning * into job;
    return jsonb_build_object('id', job.id, 'propertyId', job.property_id,
        'sessionId', job.session_id, 'objects', job.storage_objects);
end;
$$;

revoke all on function public.claim_draft_lock_cleanup(uuid) from public, anon, authenticated;

grant execute on function public.claim_draft_lock_cleanup(uuid) to service_role;

create or replace function public.finish_draft_lock_cleanup(target_job_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
    job public.draft_lock_cleanups%rowtype;
    current_status public.property_status%rowtype;
begin
    select * into job from public.draft_lock_cleanups where id = target_job_id for update;
    if job.id is null or job.status <> 'processing' then
        raise exception 'Cleanup was not claimed';
    end if;
    select * into current_status from public.property_status
    where property_id = job.property_id for update;
    if current_status.status <> 'draft' or current_status.draft_session_id is distinct from job.session_id
       or public.draft_lock_review_token(job.property_id) is distinct from job.review_token then
        raise exception 'Draft changed during cleanup; manual review required';
    end if;
    if exists (select 1 from storage.objects object_row
        where (object_row.bucket_id = 'scoutcapture-originals'
            and object_row.name like 'sessions/' || job.session_id::text || '/shots/%')
           or (object_row.bucket_id = 'scoutcapture-deliverables'
            and object_row.name like 'orgs/' || job.org_id::text ||
                '/properties/' || job.property_id::text || '/sessions/' ||
                job.session_id::text || '/previews/original-jpg/%')
           or (object_row.bucket_id = 'scoutcapture-session-snapshots'
            and object_row.name like 'orgs/' || job.org_id::text ||
                '/properties/' || job.property_id::text || '/sessions/' ||
                job.session_id::text || '/snapshots/draft/%')) then
        raise exception 'Cloud photos remain; cleanup cannot finish';
    end if;
    -- A checkpoint created after review is new capture activity, even if its
    -- storage upload has not yet completed.
    if exists (select 1 from public.session_snapshots snapshot
        where snapshot.session_id = job.session_id and snapshot.deleted_at is null
          and (snapshot.snapshot_kind is distinct from 'draft'
            or snapshot.session_status is distinct from 'draft'
            or snapshot.is_sealed is distinct from false
            or snapshot.exported_at is not null
            or snapshot.first_delivered_at is not null))
       or exists (select 1 from public.report_packages package_row
        where package_row.session_id = job.session_id and package_row.deleted_at is null)
       or exists (select 1 from public.temporary_exports export_row
        where export_row.session_id = job.session_id and export_row.deleted_at is null) then
        raise exception 'Draft checkpoint or report changed during cleanup; manual review required';
    end if;
    perform set_config('app.draft_cleanup_finalizing', 'on', true);
    update public.session_snapshots set deleted_at = timezone('utc', now()),
        updated_by = job.requested_by, revision = revision + 1
    where session_id = job.session_id and org_id = job.org_id and deleted_at is null;
    update public.shots set deleted_at = timezone('utc', now()),
        updated_by = job.requested_by, revision = revision + 1
    where session_id = job.session_id and org_id = job.org_id and deleted_at is null;
    update public.observations set deleted_at = timezone('utc', now()),
        updated_by = job.requested_by, revision = revision + 1
    where session_id = job.session_id and org_id = job.org_id and deleted_at is null;
    update public.sessions set status = 'abandoned',
        completed_at = timezone('utc', now()), deleted_at = timezone('utc', now()),
        locked_by_user_id = null, locked_by_device_id = null, locked_at = null,
        updated_by = job.requested_by, revision = revision + 1
    where id = job.session_id and org_id = job.org_id and deleted_at is null;
    delete from public.property_session_occupancy
    where property_id = job.property_id and org_id = job.org_id;
    update public.property_status set status = 'idle', active_session_id = null,
        draft_session_id = null, local_draft_session_id = null,
        pending_export_session_id = null, owner_user_id = null,
        owner_device_id = null, heartbeat_at = null,
        updated_by = job.requested_by, status_reason = 'admin_draft_cleanup',
        revision = revision + 1
    where property_id = job.property_id and org_id = job.org_id;
    if not exists (select 1 from public.property_status
        where property_id = job.property_id and org_id = job.org_id
          and status = 'idle' and draft_session_id is null
          and active_session_id is null and owner_user_id is null)
       or exists (select 1 from public.sessions
        where id = job.session_id and deleted_at is null)
       or exists (select 1 from public.shots
        where session_id = job.session_id and deleted_at is null)
       or exists (select 1 from public.session_snapshots
        where session_id = job.session_id and deleted_at is null) then
        raise exception 'Property availability verification failed';
    end if;
    update public.draft_lock_cleanups set status = 'completed',
        completed_at = timezone('utc', now()), locked_at = null,
        updated_at = timezone('utc', now()), last_error = null
    where id = job.id;
    return true;
end;
$$;

revoke all on function public.finish_draft_lock_cleanup(uuid) from public, anon, authenticated;

grant execute on function public.finish_draft_lock_cleanup(uuid) to service_role;

create or replace function public.guard_open_draft_lock_cleanup()
returns trigger language plpgsql security definer set search_path = public as $$
declare
    target_property_id uuid;
    target_session_id uuid;
begin
    if current_setting('app.draft_cleanup_finalizing', true) = 'on' then
        return coalesce(new, old);
    end if;
    target_property_id := coalesce(new.property_id, old.property_id);
    if tg_table_name = 'sessions' then
        target_session_id := coalesce(new.id, old.id);
    elsif tg_table_name = 'session_snapshots' then
        target_session_id := coalesce(new.session_id, old.session_id);
    elsif tg_table_name = 'shots' then
        target_session_id := coalesce(new.session_id, old.session_id);
        if target_property_id is null then
            select property_id into target_property_id from public.sessions
            where id = target_session_id;
        end if;
    elsif tg_table_name = 'property_status' then
        target_session_id := coalesce(new.draft_session_id, new.active_session_id,
            new.local_draft_session_id);
    end if;
    if exists (select 1 from public.draft_lock_cleanups
        where status <> 'completed' and (property_id = target_property_id
            or session_id = target_session_id)) then
        raise exception 'Property draft cleanup is in progress';
    end if;
    if tg_op <> 'DELETE' and target_session_id is not null
       and exists (select 1 from public.draft_lock_cleanups
           where session_id = target_session_id and status = 'completed') then
        raise exception 'This draft session was permanently cleared';
    end if;
    return coalesce(new, old);
end;
$$;

revoke all on function public.guard_open_draft_lock_cleanup() from public, anon;

drop trigger if exists guard_draft_cleanup_status on public.property_status;

create trigger guard_draft_cleanup_status before insert or update or delete on public.property_status
    for each row execute function public.guard_open_draft_lock_cleanup();

drop trigger if exists guard_draft_cleanup_session on public.sessions;

create trigger guard_draft_cleanup_session before insert or update or delete on public.sessions
    for each row execute function public.guard_open_draft_lock_cleanup();

drop trigger if exists guard_draft_cleanup_shot on public.shots;

create trigger guard_draft_cleanup_shot before insert or update or delete on public.shots
    for each row execute function public.guard_open_draft_lock_cleanup();

drop trigger if exists guard_draft_cleanup_occupancy on public.property_session_occupancy;

create trigger guard_draft_cleanup_occupancy before insert or update or delete on public.property_session_occupancy
    for each row execute function public.guard_open_draft_lock_cleanup();

drop trigger if exists guard_draft_cleanup_snapshot on public.session_snapshots;

create trigger guard_draft_cleanup_snapshot before insert or update or delete on public.session_snapshots
    for each row execute function public.guard_open_draft_lock_cleanup();

-- A delayed device upload must not recreate originals after the journal is
-- complete. New captures with a new session id remain unaffected.
create or replace function public.guard_cleared_draft_storage()
returns trigger language plpgsql security definer set search_path = public, storage as $$
declare target_session_text text;
begin
    if new.bucket_id = 'scoutcapture-originals'
       and new.name like 'sessions/%/shots/%' then
        target_session_text := split_part(new.name, '/', 2);
    elsif new.bucket_id = 'scoutcapture-deliverables'
       and new.name like 'orgs/%/properties/%/sessions/%/previews/original-jpg/%' then
        target_session_text := split_part(new.name, '/', 6);
    elsif new.bucket_id = 'scoutcapture-session-snapshots'
       and new.name like 'orgs/%/properties/%/sessions/%/snapshots/draft/%' then
        target_session_text := split_part(new.name, '/', 6);
    else
        return new;
    end if;
    if exists (select 1 from public.draft_lock_cleanups
        where session_id::text = target_session_text and status = 'completed') then
        raise exception 'This draft session was permanently cleared';
    end if;
    return new;
end;
$$;

revoke all on function public.guard_cleared_draft_storage() from public, anon, authenticated;

drop trigger if exists guard_cleared_draft_storage on storage.objects;

create trigger guard_cleared_draft_storage before insert or update on storage.objects
    for each row execute function public.guard_cleared_draft_storage();
