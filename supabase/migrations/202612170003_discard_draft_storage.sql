-- Only future, owner-confirmed discards schedule work. A discarded session is
-- the durable job identity. Never infer a discard from a missing checkout.
alter table public.discarded_capture_drafts
    add column cleanup_due_at timestamptz,
    add column cleanup_token uuid,
    add column cleanup_attempts integer not null default 0;
create index discarded_capture_cleanup_due on public.discarded_capture_drafts(cleanup_due_at)
    where cleanup_due_at is not null;

-- pg_net dispatches only after commit. Each pending discard gets its own
-- temporary retry job, removed once the draft is gone or needs manual review.
create extension if not exists pg_net;
create extension if not exists pg_cron;

alter table public.discarded_capture_drafts
    alter column property_id drop not null,
    alter column discarded_by drop not null,
    alter column device_id drop not null,
    alter column discarded_at drop not null,
    add column retry_proof bytea,
    add column event_key uuid,
    add column needs_review boolean not null default false;
create unique index discarded_capture_event_key on public.discarded_capture_drafts(event_key)
    where event_key is not null;

-- Preserve idempotent retries after scrubbing device, user and property IDs.
create function public.discard_proof(sid uuid, pid uuid, actor uuid, device text)
returns bytea language sql immutable strict set search_path = '' as $$
    select sha256(convert_to(sid::text || pid::text || actor::text || btrim(device), 'UTF8'));
$$;
revoke all on function public.discard_proof(uuid,uuid,uuid,text) from public,anon,authenticated;

alter function public.discard_saved_capture_draft(uuid,uuid,text) rename to discard_saved_capture_draft_core;
revoke all on function public.discard_saved_capture_draft_core(uuid,uuid,text) from public,anon,authenticated;
create function public.discard_saved_capture_draft(
    target_property_id uuid, target_session_id uuid, target_device_id text
) returns public.property_status language plpgsql security definer set search_path = '' as $$
declare
    org uuid := public.property_status_assert_writer(target_property_id);
    existing public.property_status%rowtype;
begin
    if exists (select 1 from public.discarded_capture_drafts where session_id = target_session_id
        and retry_proof = public.discard_proof(target_session_id,target_property_id,auth.uid(),target_device_id)) then
        select * into existing from public.property_status where property_id = target_property_id
            and org_id = org and status in ('idle','exported') for update;
        if found then return existing; end if;
    end if;
    return public.discard_saved_capture_draft_core(target_property_id,target_session_id,target_device_id);
end;
$$;
revoke all on function public.discard_saved_capture_draft(uuid,uuid,text) from public,anon;
grant execute on function public.discard_saved_capture_draft(uuid,uuid,text) to authenticated;

create function public.dispatch_discard_cleanup(sid uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    ticket uuid;
    due timestamptz;
begin
    select cleanup_due_at into due from public.discarded_capture_drafts
        where session_id=sid for update;
    if due is null then
        if exists (select 1 from cron.job where jobname='discard-' || sid) then
            perform cron.unschedule('discard-' || sid);
        end if;
        return;
    end if;
    if due > clock_timestamp() then return; end if;
    update public.discarded_capture_drafts set event_key=gen_random_uuid(), cleanup_token=null,
        cleanup_due_at=clock_timestamp()+interval '8 minutes', cleanup_attempts=cleanup_attempts+1
        where session_id=sid returning event_key into ticket;
    -- A single-use random ticket grants only a claim for this committed
    -- discard. No service credentials, account details or file names travel.
    perform net.http_post(url := 'https://scoutclear.com/api/discard-draft-files',
        headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer ' || ticket),
        body := '{}'::jsonb, timeout_milliseconds := 65000);
end;
$$;
revoke all on function public.dispatch_discard_cleanup(uuid) from public,anon,authenticated;

create function public.start_discard_cleanup() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    perform cron.schedule('discard-' || new.session_id, '*/10 * * * *',
        format('select public.dispatch_discard_cleanup(%L::uuid)',new.session_id));
    perform public.dispatch_discard_cleanup(new.session_id);
    return null;
end;
$$;
revoke all on function public.start_discard_cleanup() from public,anon,authenticated;
create trigger start_discard_cleanup after insert on public.discarded_capture_drafts
    for each row when (new.cleanup_due_at is not null) execute function public.start_discard_cleanup();

-- Serialize in-flight uploads with discard. Existing admin cleanup guards
-- continue to apply independently. No permanent files are removed in SQL.
create function public.guard_discarded_draft_upload() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
    sid text;
begin
    if new.bucket_id = 'scoutcapture-originals' and new.name like 'sessions/%/shots/%' then
        sid := split_part(new.name, '/', 2);
    elsif (new.bucket_id = 'scoutcapture-deliverables'
           and new.name like 'orgs/%/properties/%/sessions/%/previews/original-jpg/%')
       or (new.bucket_id = 'scoutcapture-session-snapshots'
           and new.name like 'orgs/%/properties/%/sessions/%/snapshots/draft/%') then
        sid := split_part(new.name, '/', 6);
    else
        return new;
    end if;
    if sid ~ '^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$' then
        perform pg_advisory_xact_lock_shared(hashtextextended(sid, 170003));
        if exists (select 1 from public.discarded_capture_drafts where session_id = sid::uuid) then
            raise exception 'This draft has been discarded.';
        end if;
    end if;
    return new;
end;
$$;
revoke all on function public.guard_discarded_draft_upload() from public, anon, authenticated;
create trigger guard_discarded_draft_upload before insert or update of bucket_id, name, version
    on storage.objects for each row execute function public.guard_discarded_draft_upload();

create function public.schedule_discarded_draft_cleanup() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    perform pg_advisory_xact_lock(hashtextextended(new.session_id::text, 170003));
    new.retry_proof := public.discard_proof(new.session_id,new.property_id,new.discarded_by,new.device_id);
    -- A phone-only draft has no remote session or original rows. Never
    -- authorize object removal from an unverified, client-supplied ID.
    if exists (select 1 from public.sessions s join public.properties p on p.id = s.property_id
               where s.id = new.session_id and p.id = new.property_id and s.org_id = p.org_id
                 and s.status = 'draft' and s.deleted_at is null and not s.is_sealed) then
        new.cleanup_due_at := now();
    else
        new.property_id := null; new.device_id := null; new.discarded_by := null; new.discarded_at := null;
    end if;
    return new;
end;
$$;
revoke all on function public.schedule_discarded_draft_cleanup() from public, anon, authenticated;
create trigger schedule_discarded_draft_cleanup before insert on public.discarded_capture_drafts
    for each row execute function public.schedule_discarded_draft_cleanup();

-- Only use canonical, server-derived prefixes. A different session on this
-- property may already be checked out by the time the worker runs.
create function public.discarded_draft_files(sid uuid, pid uuid, org uuid)
returns table(bucket text, path text)
language sql stable set search_path = '' as $$
    select o.bucket_id, o.name from storage.objects o
    where (o.bucket_id = 'scoutcapture-originals' and
           o.name like 'sessions/' || sid || '/shots/%')
       or (o.bucket_id = 'scoutcapture-deliverables' and
           o.name like 'orgs/' || org || '/properties/' || pid || '/sessions/' || sid || '/previews/original-jpg/%')
       or (o.bucket_id = 'scoutcapture-session-snapshots' and
           o.name like 'orgs/' || org || '/properties/' || pid || '/sessions/' || sid || '/snapshots/draft/%');
$$;
revoke all on function public.discarded_draft_files(uuid,uuid,uuid) from public, anon, authenticated;

-- Re-read Storage on every attempt. Partial failures and crashes expire
-- automatically. No file paths or session IDs are accepted from callers.
create function public.claim_discarded_draft_files(ticket uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    job public.discarded_capture_drafts%rowtype;
    org uuid;
    files jsonb;
begin
    select * into job from public.discarded_capture_drafts
        where event_key = ticket and cleanup_due_at > clock_timestamp() for update;
    if not found then return null; end if;
    update public.discarded_capture_drafts set event_key=null, cleanup_token=gen_random_uuid(),
        cleanup_due_at=clock_timestamp()+interval '8 minutes'
        where session_id=job.session_id returning * into job;

    select s.org_id into org from public.sessions s join public.properties p on p.id = s.property_id
        where s.id = job.session_id and s.property_id = job.property_id and s.org_id = p.org_id
          and s.status = 'abandoned' and s.deleted_at is not null and not s.is_sealed
          and s.exported_at is null and s.first_delivered_at is null;
    if org is null
       or exists (select 1 from public.property_status where property_id = job.property_id
           and job.session_id in (active_session_id,draft_session_id,local_draft_session_id,
                                  pending_export_session_id,last_exported_session_id))
       or exists (select 1 from public.properties where baseline_session_id = job.session_id)
       or exists (select 1 from public.report_package_files where session_id = job.session_id)
       or exists (select 1 from public.report_package_email_notifications where session_id = job.session_id)
       or exists (select 1 from public.report_packages where session_id = job.session_id)
       or exists (select 1 from public.temporary_exports where session_id = job.session_id)
       or exists (select 1 from public.session_upload_intents where session_id = job.session_id)
       or exists (select 1 from public.session_snapshots where session_id = job.session_id
           and (org_id <> org or property_id <> job.property_id or deleted_at is null
                or snapshot_kind <> 'draft' or session_status is distinct from 'draft'
                or is_sealed or exported_at is not null or first_delivered_at is not null))
       or exists (select 1 from public.shots where session_id = job.session_id
           and (org_id <> org or (property_id is not null and property_id <> job.property_id)
                or deleted_at is null or (storage_path is not null and
                   (storage_bucket is distinct from 'scoutcapture-originals'
                    or storage_path not like 'sessions/' || job.session_id || '/shots/%'))))
       -- Never remove a shared issue, its history or a photo linked to it.
       or exists (select 1 from public.observations o where
           (o.session_id = job.session_id and (o.org_id <> org
                or coalesce(o.first_seen_session_id,job.session_id) <> job.session_id
                or coalesce(o.last_update_session_id,job.session_id) <> job.session_id
                or coalesce(o.resolved_session_id,job.session_id) <> job.session_id))
           or (o.session_id <> job.session_id and (job.session_id in
                  (o.first_seen_session_id,o.last_update_session_id,o.resolved_session_id)
                or o.shot_id in (select id from public.shots where session_id=job.session_id))))
       or exists (select 1 from public.observation_updates u join public.observations o on o.id=u.observation_id
           where (u.session_id=job.session_id or o.session_id=job.session_id
                 or u.shot_id in (select id from public.shots where session_id=job.session_id))
             and (u.session_id<>job.session_id or o.session_id<>job.session_id))
       or exists (select 1 from public.punchlist_activity a
           where a.observation_id in (select id from public.observations where session_id=job.session_id)
              or a.shot_id in (select id from public.shots where session_id=job.session_id)
              or a.storage_path like 'sessions/' || job.session_id || '/shots/%')
       or exists (select 1 from public.shots where session_id <> job.session_id and
                  storage_path like 'sessions/' || job.session_id || '/shots/%') then
        update public.discarded_capture_drafts set needs_review=true,cleanup_token=null,cleanup_due_at=null
            where session_id=job.session_id;
        perform cron.unschedule('discard-' || job.session_id);
        return jsonb_build_object('blocked', true);
    end if;
    select coalesce(jsonb_agg(to_jsonb(f)), '[]'::jsonb) into files
        from (select * from public.discarded_draft_files(job.session_id, job.property_id, org)
              order by bucket, path limit 200) f;
    return jsonb_build_object('session', job.session_id, 'property', job.property_id,
        'org', org, 'token', job.cleanup_token, 'objects', files);
end;
$$;
revoke all on function public.claim_discarded_draft_files(uuid) from public, anon, authenticated;
grant execute on function public.claim_discarded_draft_files(uuid) to service_role;

create function public.verify_discarded_draft_files(target_session uuid, claim_token uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
    job public.discarded_capture_drafts%rowtype;
    org uuid;
    empty boolean;
begin
    select * into job from public.discarded_capture_drafts
        where session_id = target_session and cleanup_token = claim_token
          and cleanup_due_at > clock_timestamp() for update;
    if not found then raise exception 'Invalid or expired cleanup claim'; end if;
    select org_id into strict org from public.properties where id = job.property_id;
    empty := not exists (select 1 from public.discarded_draft_files(job.session_id,job.property_id,org));
    if not empty then
        update public.discarded_capture_drafts set cleanup_token=null where session_id=job.session_id;
        return false;
    end if;

    -- Only after Storage is empty, remove draft-only metadata in FK order.
    -- A new dependency must abort the whole transaction, never cascade through history.
    perform 1 from public.sessions where id=job.session_id and org_id=org and property_id=job.property_id
        and status='abandoned' and deleted_at is not null and not is_sealed
        and exported_at is null and first_delivered_at is null for update;
    if not found then raise exception 'Discarded session changed'; end if;
    delete from public.session_events where session_id=job.session_id and org_id=org;
    delete from public.observation_updates u using public.observations o
        where u.observation_id=o.id and u.org_id=org and o.org_id=org
          and u.session_id=job.session_id and o.session_id=job.session_id;
    delete from public.observations where session_id=job.session_id and org_id=org;
    delete from public.session_snapshots where session_id=job.session_id and org_id=org
        and snapshot_kind='draft' and not is_sealed and deleted_at is not null;
    -- guided_photo_notes has ON DELETE CASCADE for this shot alone.
    delete from public.shots where session_id=job.session_id and org_id=org and deleted_at is not null;
    delete from public.sessions where id=job.session_id and org_id=org;
    update public.discarded_capture_drafts set cleanup_token=null,cleanup_due_at=null,cleanup_attempts=0,
        property_id=null,discarded_by=null,device_id=null,discarded_at=null where session_id=job.session_id;
    perform cron.unschedule('discard-' || job.session_id);
    return true;
end;
$$;
revoke all on function public.verify_discarded_draft_files(uuid,uuid) from public, anon, authenticated;
grant execute on function public.verify_discarded_draft_files(uuid,uuid) to service_role;
