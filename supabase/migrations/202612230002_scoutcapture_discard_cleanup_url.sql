-- Keep background cleanup requests on the serving host. pg_net must not rely
-- on the old public domain's HTTP redirect for authenticated POST requests.
create or replace function public.dispatch_discard_cleanup(sid uuid)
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
    -- A single-use ticket grants only a claim for this committed discard.
    perform net.http_post(url := 'https://scoutcapture.com/api/discard-draft-files',
        headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer ' || ticket),
        body := '{}'::jsonb, timeout_milliseconds := 65000);
end;
$$;
