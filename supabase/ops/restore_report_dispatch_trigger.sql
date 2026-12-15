-- Run with psql after a database rebuild. The trigger secret is supplied through
-- the process environment and must never be committed in a migration file.
\getenv scout_report_url SCOUT_REPORT_DISPATCH_URL
\getenv scout_report_secret SCOUT_REPORT_DISPATCH_SECRET

DROP TRIGGER IF EXISTS scoutcapture_dispatch_report_package_on_snapshot ON public.session_snapshots;
SELECT format(
  'CREATE TRIGGER scoutcapture_dispatch_report_package_on_snapshot AFTER INSERT ON public.session_snapshots FOR EACH ROW WHEN (((new.snapshot_kind = %L) AND (new.session_status = %L) AND (COALESCE(new.is_sealed, false) IS TRUE) AND (new.deleted_at IS NULL))) EXECUTE FUNCTION supabase_functions.http_request(%L, %L, %L, %L, %L)',
  'completed',
  'completed',
  :'scout_report_url',
  'POST',
  json_build_object('Content-Type', 'application/json', 'x-scoutcapture-report-trigger-secret', :'scout_report_secret')::text,
  '{}',
  '5000'
) \gexec
