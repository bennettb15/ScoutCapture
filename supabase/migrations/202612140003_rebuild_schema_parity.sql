-- Disposable rebuild parity check; source definitions read from live catalog.

DROP FUNCTION IF EXISTS public.claim_verified_draft_recovery(uuid, uuid, uuid, text);

CREATE OR REPLACE FUNCTION public.property_has_active_occupancy(target_property_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    select to_regclass('public.property_session_occupancy') is not null
        and exists (
            select 1
            from public.property_session_occupancy occupancy
            where occupancy.property_id = target_property_id
              and (
                  occupancy.occupied_by_user_id is not null
                  or nullif(btrim(coalesce(occupancy.occupied_by_device_id, '')), '') is not null
                  or occupancy.occupied_at is not null
              )
        );
$function$;


CREATE OR REPLACE FUNCTION public.report_artifact_row_matches_parents(target_org_id uuid, target_property_id uuid, target_session_id uuid, target_snapshot_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    select exists (
        select 1
        from public.session_snapshots snapshot
        where snapshot.id = target_snapshot_id
          and snapshot.org_id = target_org_id
          and snapshot.property_id = target_property_id
          and snapshot.session_id = target_session_id
          and snapshot.snapshot_kind = 'completed'
          and snapshot.is_sealed = true
          and snapshot.deleted_at is null
    );
$function$;

ALTER TABLE public.report_package_files DROP CONSTRAINT IF EXISTS report_package_files_report_type_check;
ALTER TABLE public.report_package_files ADD CONSTRAINT report_package_files_report_type_check CHECK (report_type IN ('property_report', 'flagged_observations', 'flagged_comparison', 'punchlist_update'));

CREATE POLICY scoutcapture_originals_authenticated_insert ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'scoutcapture-originals');
CREATE POLICY scoutcapture_originals_authenticated_select ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'scoutcapture-originals');
CREATE POLICY scoutcapture_originals_authenticated_update ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'scoutcapture-originals') WITH CHECK (bucket_id = 'scoutcapture-originals');
