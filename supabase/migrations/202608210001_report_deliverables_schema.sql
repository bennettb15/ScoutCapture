-- Recovered from the production migration ledger; previously applied.
-- Version 202608210001; original migration source is unavailable in this checkout.

-- DRAFT ONLY - do not apply without review.
-- ScoutCapture server-side report deliverables metadata and storage policies.
--
-- Product model:
-- - ScoutCapture remains capture-only.
-- - Sealed session_snapshots + scoutcapture-originals are the permanent source.
-- - PDFs are generated remotely and stored as derived deliverables.
-- - Latest 2 PDF packages per property are retained by session_completed_at.
-- - Older PDF objects may be pruned while metadata remains regeneratable.
-- - Stamped JPG ZIPs are temporary, on-demand artifacts cached for 48 hours.

insert into storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
values (
    'scoutcapture-deliverables',
    'scoutcapture-deliverables',
    false,
    null,
    array['application/pdf', 'application/zip', 'application/json']
)
on conflict (id) do update
set public = false,
    allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.report_packages (
    id uuid primary key default gen_random_uuid(),
    org_id uuid not null references public.orgs(id),
    property_id uuid not null references public.properties(id),
    session_id uuid not null references public.sessions(id),
    snapshot_id uuid not null references public.session_snapshots(id),
    status text not null default 'queued',
    generation_trigger text not null default 'session_completed',
    idempotency_key text not null,
    session_completed_at timestamptz not null,
    started_at timestamptz,
    completed_at timestamptz,
    attempt_count integer not null default 0,
    locked_at timestamptz,
    locked_by text,
    last_error text,
    renderer_version text not null,
    report_contract_version text,
    media_preparer_version text,
    stamp_visual_version text,
    logo_asset_sha256 text,
    raw_session_json_sha256 text,
    snapshot_payload_sha256 text,
    report_input_sha256 text,
    prepared_media_manifest_sha256 text,
    report_plan_sha256 text,
    weather_summary text,
    weather_source text,
    weather_metadata jsonb not null default '{}'::jsonb,
    validation_summary jsonb not null default '{}'::jsonb,
    manifest jsonb not null default '{}'::jsonb,
    storage_pruned_at timestamptz,
    created_at timestamptz not null default timezone('utc', now()),
    updated_at timestamptz not null default timezone('utc', now()),
    revision bigint not null default 1,
    deleted_at timestamptz
);

alter table public.report_packages
    drop constraint if exists report_packages_status_check;

alter table public.report_packages
    add constraint report_packages_status_check
    check (status in ('queued', 'generating', 'ready', 'failed', 'pruned'));

alter table public.report_packages
    drop constraint if exists report_packages_generation_trigger_check;

alter table public.report_packages
    add constraint report_packages_generation_trigger_check
    check (generation_trigger in ('session_completed', 'manual_retry', 'regenerated'));

alter table public.report_packages
    drop constraint if exists report_packages_attempt_count_check;

alter table public.report_packages
    add constraint report_packages_attempt_count_check
    check (attempt_count >= 0);

alter table public.report_packages
    drop constraint if exists report_packages_sha256_check;

alter table public.report_packages
    add constraint report_packages_sha256_check
    check (
        (logo_asset_sha256 is null or logo_asset_sha256 ~ '^[0-9a-f]{64}$')
        and (raw_session_json_sha256 is null or raw_session_json_sha256 ~ '^[0-9a-f]{64}$')
        and (snapshot_payload_sha256 is null or snapshot_payload_sha256 ~ '^[0-9a-f]{64}$')
        and (report_input_sha256 is null or report_input_sha256 ~ '^[0-9a-f]{64}$')
        and (prepared_media_manifest_sha256 is null or prepared_media_manifest_sha256 ~ '^[0-9a-f]{64}$')
        and (report_plan_sha256 is null or report_plan_sha256 ~ '^[0-9a-f]{64}$')
    );

create or replace function public.report_artifact_row_matches_parents(
    target_org_id uuid,
    target_property_id uuid,
    target_session_id uuid,
    target_snapshot_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.property_belongs_to_org(target_property_id, target_org_id)
        and exists (
            select 1
            from public.sessions session_row
            where session_row.id = target_session_id
              and session_row.org_id = target_org_id
              and session_row.property_id = target_property_id
              and session_row.deleted_at is null
        )
        and exists (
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
$$;

alter table public.report_packages
    drop constraint if exists report_packages_parent_match_check;

alter table public.report_packages
    add constraint report_packages_parent_match_check
    check (public.report_artifact_row_matches_parents(org_id, property_id, session_id, snapshot_id));

drop trigger if exists set_report_packages_updated_at on public.report_packages;

create trigger set_report_packages_updated_at
    before update on public.report_packages
    for each row
    execute function public.set_updated_at();

create unique index if not exists idx_report_packages_idempotency_active
    on public.report_packages (idempotency_key)
    where deleted_at is null;

create index if not exists idx_report_packages_property_completed_active
    on public.report_packages (property_id, session_completed_at desc, completed_at desc)
    where deleted_at is null;

create index if not exists idx_report_packages_status_active
    on public.report_packages (status, updated_at asc)
    where deleted_at is null;

create index if not exists idx_report_packages_snapshot_active
    on public.report_packages (snapshot_id)
    where deleted_at is null;

create table if not exists public.report_package_files (
    id uuid primary key default gen_random_uuid(),
    package_id uuid not null references public.report_packages(id),
    org_id uuid not null references public.orgs(id),
    property_id uuid not null references public.properties(id),
    session_id uuid not null references public.sessions(id),
    snapshot_id uuid not null references public.session_snapshots(id),
    report_type text not null,
    storage_bucket text not null default 'scoutcapture-deliverables',
    storage_path text not null,
    filename text not null,
    mime_type text not null default 'application/pdf',
    byte_size bigint not null,
    sha256 text not null,
    page_count integer not null,
    created_at timestamptz not null default timezone('utc', now()),
    updated_at timestamptz not null default timezone('utc', now()),
    revision bigint not null default 1,
    storage_deleted_at timestamptz,
    deleted_at timestamptz
);

alter table public.report_package_files
    drop constraint if exists report_package_files_report_type_check;

alter table public.report_package_files
    add constraint report_package_files_report_type_check
    check (report_type in ('property_report', 'flagged_observations', 'flagged_comparison'));

alter table public.report_package_files
    drop constraint if exists report_package_files_storage_bucket_check;

alter table public.report_package_files
    add constraint report_package_files_storage_bucket_check
    check (storage_bucket = 'scoutcapture-deliverables');

alter table public.report_package_files
    drop constraint if exists report_package_files_mime_type_check;

alter table public.report_package_files
    add constraint report_package_files_mime_type_check
    check (mime_type = 'application/pdf');

alter table public.report_package_files
    drop constraint if exists report_package_files_counts_check;

alter table public.report_package_files
    add constraint report_package_files_counts_check
    check (byte_size > 0 and page_count > 0);

alter table public.report_package_files
    drop constraint if exists report_package_files_sha256_check;

alter table public.report_package_files
    add constraint report_package_files_sha256_check
    check (sha256 ~ '^[0-9a-f]{64}$');

create or replace function public.report_package_file_expected_storage_path(
    target_org_id uuid,
    target_property_id uuid,
    target_session_id uuid,
    target_package_id uuid,
    target_report_type text
)
returns text
language sql
immutable
as $$
    select 'orgs/' || lower(target_org_id::text)
        || '/properties/' || lower(target_property_id::text)
        || '/sessions/' || lower(target_session_id::text)
        || '/packages/' || lower(target_package_id::text)
        || '/pdfs/' || target_report_type || '.pdf';
$$;

create or replace function public.report_package_file_matches_package(
    target_package_id uuid,
    target_org_id uuid,
    target_property_id uuid,
    target_session_id uuid,
    target_snapshot_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from public.report_packages package_row
        where package_row.id = target_package_id
          and package_row.org_id = target_org_id
          and package_row.property_id = target_property_id
          and package_row.session_id = target_session_id
          and package_row.snapshot_id = target_snapshot_id
          and package_row.deleted_at is null
    );
$$;

alter table public.report_package_files
    drop constraint if exists report_package_files_package_match_check;

alter table public.report_package_files
    add constraint report_package_files_package_match_check
    check (public.report_package_file_matches_package(package_id, org_id, property_id, session_id, snapshot_id));

alter table public.report_package_files
    drop constraint if exists report_package_files_storage_path_check;

alter table public.report_package_files
    add constraint report_package_files_storage_path_check
    check (
        storage_path = public.report_package_file_expected_storage_path(
            org_id,
            property_id,
            session_id,
            package_id,
            report_type
        )
    );

drop trigger if exists set_report_package_files_updated_at on public.report_package_files;

create trigger set_report_package_files_updated_at
    before update on public.report_package_files
    for each row
    execute function public.set_updated_at();

create unique index if not exists idx_report_package_files_package_type_active
    on public.report_package_files (package_id, report_type)
    where deleted_at is null;

create unique index if not exists idx_report_package_files_storage_active
    on public.report_package_files (storage_bucket, storage_path)
    where deleted_at is null and storage_deleted_at is null;

create index if not exists idx_report_package_files_property_active
    on public.report_package_files (property_id, created_at desc)
    where deleted_at is null;

create table if not exists public.temporary_exports (
    id uuid primary key default gen_random_uuid(),
    org_id uuid not null references public.orgs(id),
    property_id uuid not null references public.properties(id),
    session_id uuid not null references public.sessions(id),
    snapshot_id uuid not null references public.session_snapshots(id),
    artifact_type text not null default 'stamped_jpg_zip',
    status text not null default 'queued',
    cache_key text not null,
    requested_by uuid references public.users_profile(id),
    requested_at timestamptz not null default timezone('utc', now()),
    expires_at timestamptz,
    storage_bucket text not null default 'scoutcapture-deliverables',
    storage_path text,
    filename text,
    mime_type text not null default 'application/zip',
    byte_size bigint,
    sha256 text,
    attempt_count integer not null default 0,
    locked_at timestamptz,
    locked_by text,
    last_error text,
    created_at timestamptz not null default timezone('utc', now()),
    updated_at timestamptz not null default timezone('utc', now()),
    revision bigint not null default 1,
    deleted_at timestamptz
);

alter table public.temporary_exports
    drop constraint if exists temporary_exports_artifact_type_check;

alter table public.temporary_exports
    add constraint temporary_exports_artifact_type_check
    check (artifact_type = 'stamped_jpg_zip');

alter table public.temporary_exports
    drop constraint if exists temporary_exports_status_check;

alter table public.temporary_exports
    add constraint temporary_exports_status_check
    check (status in ('queued', 'generating', 'ready', 'failed', 'expired'));

alter table public.temporary_exports
    drop constraint if exists temporary_exports_storage_bucket_check;

alter table public.temporary_exports
    add constraint temporary_exports_storage_bucket_check
    check (storage_bucket = 'scoutcapture-deliverables');

alter table public.temporary_exports
    drop constraint if exists temporary_exports_mime_type_check;

alter table public.temporary_exports
    add constraint temporary_exports_mime_type_check
    check (mime_type = 'application/zip');

alter table public.temporary_exports
    drop constraint if exists temporary_exports_attempt_count_check;

alter table public.temporary_exports
    add constraint temporary_exports_attempt_count_check
    check (attempt_count >= 0);

alter table public.temporary_exports
    drop constraint if exists temporary_exports_ready_payload_check;

alter table public.temporary_exports
    add constraint temporary_exports_ready_payload_check
    check (
        status <> 'ready'
        or (
            storage_path is not null
            and filename is not null
            and byte_size is not null
            and byte_size > 0
            and sha256 is not null
            and sha256 ~ '^[0-9a-f]{64}$'
            and expires_at is not null
        )
    );

create or replace function public.temporary_export_expected_storage_path(
    target_org_id uuid,
    target_property_id uuid,
    target_session_id uuid,
    target_export_id uuid
)
returns text
language sql
immutable
as $$
    select 'orgs/' || lower(target_org_id::text)
        || '/properties/' || lower(target_property_id::text)
        || '/sessions/' || lower(target_session_id::text)
        || '/exports/stamped-jpg/' || lower(target_export_id::text) || '.zip';
$$;

alter table public.temporary_exports
    drop constraint if exists temporary_exports_parent_match_check;

alter table public.temporary_exports
    add constraint temporary_exports_parent_match_check
    check (public.report_artifact_row_matches_parents(org_id, property_id, session_id, snapshot_id));

alter table public.temporary_exports
    drop constraint if exists temporary_exports_storage_path_check;

alter table public.temporary_exports
    add constraint temporary_exports_storage_path_check
    check (
        storage_path is null
        or storage_path = public.temporary_export_expected_storage_path(org_id, property_id, session_id, id)
    );

drop trigger if exists set_temporary_exports_updated_at on public.temporary_exports;

create trigger set_temporary_exports_updated_at
    before update on public.temporary_exports
    for each row
    execute function public.set_updated_at();

create unique index if not exists idx_temporary_exports_inflight_cache_active
    on public.temporary_exports (cache_key)
    where deleted_at is null and status in ('queued', 'generating');

create index if not exists idx_temporary_exports_status_active
    on public.temporary_exports (status, updated_at asc)
    where deleted_at is null;

create index if not exists idx_temporary_exports_property_active
    on public.temporary_exports (property_id, requested_at desc)
    where deleted_at is null;

create index if not exists idx_temporary_exports_expiry_ready
    on public.temporary_exports (expires_at asc)
    where deleted_at is null and status = 'ready';

alter table public.report_packages enable row level security;

alter table public.report_package_files enable row level security;

alter table public.temporary_exports enable row level security;

revoke all on public.report_packages from public, anon, authenticated;

revoke all on public.report_package_files from public, anon, authenticated;

revoke all on public.temporary_exports from public, anon, authenticated;

grant select on public.report_packages to authenticated;

grant select on public.report_package_files to authenticated;

grant select on public.temporary_exports to authenticated;

grant select, insert, update, delete on public.report_packages to service_role;

grant select, insert, update, delete on public.report_package_files to service_role;

grant select, insert, update, delete on public.temporary_exports to service_role;

drop policy if exists report_packages_select_property_access on public.report_packages;

create policy report_packages_select_property_access
on public.report_packages
for select
to authenticated
using (
    deleted_at is null
    and public.has_property_access(org_id, property_id)
);

drop policy if exists report_package_files_select_property_access on public.report_package_files;

create policy report_package_files_select_property_access
on public.report_package_files
for select
to authenticated
using (
    deleted_at is null
    and public.has_property_access(org_id, property_id)
);

drop policy if exists temporary_exports_select_property_access on public.temporary_exports;

create policy temporary_exports_select_property_access
on public.temporary_exports
for select
to authenticated
using (
    deleted_at is null
    and public.has_property_access(org_id, property_id)
);

drop policy if exists deliverable_objects_select_with_visible_row on storage.objects;

create policy deliverable_objects_select_with_visible_row
on storage.objects
for select
to authenticated
using (
    bucket_id = 'scoutcapture-deliverables'
    and (
        exists (
            select 1
            from public.report_package_files file_row
            join public.report_packages package_row
              on package_row.id = file_row.package_id
            where file_row.storage_bucket = bucket_id
              and file_row.storage_path = name
              and file_row.deleted_at is null
              and file_row.storage_deleted_at is null
              and package_row.deleted_at is null
              and package_row.status = 'ready'
              and public.has_property_access(file_row.org_id, file_row.property_id)
        )
        or exists (
            select 1
            from public.temporary_exports export_row
            where export_row.storage_bucket = bucket_id
              and export_row.storage_path = name
              and export_row.deleted_at is null
              and export_row.status = 'ready'
              and export_row.expires_at > timezone('utc', now())
              and public.has_property_access(export_row.org_id, export_row.property_id)
        )
    )
);

drop policy if exists deliverable_objects_insert_denied on storage.objects;

create policy deliverable_objects_insert_denied
on storage.objects
for insert
to authenticated
with check (bucket_id = 'scoutcapture-deliverables' and false);

drop policy if exists deliverable_objects_update_denied on storage.objects;

create policy deliverable_objects_update_denied
on storage.objects
for update
to authenticated
using (bucket_id = 'scoutcapture-deliverables' and false)
with check (bucket_id = 'scoutcapture-deliverables' and false);

drop policy if exists deliverable_objects_delete_denied on storage.objects;

create policy deliverable_objects_delete_denied
on storage.objects
for delete
to authenticated
using (bucket_id = 'scoutcapture-deliverables' and false);

comment on table public.report_packages is
    'Server-generated PDF report package/job metadata. Source truth remains sealed session_snapshots plus original media.';

comment on table public.report_package_files is
    'PDF files belonging to a report package. Rows may remain after storage objects are pruned for regeneration metadata.';

comment on table public.temporary_exports is
    'Short-lived on-demand exports such as stamped JPG ZIPs. No permanent stamped JPG storage.';
