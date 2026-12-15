-- Original photos are private to the property that owns each shot. A bucket-only
-- policy lets any signed-in account read or replace another organization's files.
drop policy if exists scoutcapture_originals_authenticated_select on storage.objects;
drop policy if exists scoutcapture_originals_authenticated_insert on storage.objects;
drop policy if exists scoutcapture_originals_authenticated_update on storage.objects;

create policy scoutcapture_originals_authenticated_select
on storage.objects for select to authenticated
using (
    bucket_id = 'scoutcapture-originals'
    and exists (
        select 1 from public.shots shot
        where name like (
            'sessions/' || shot.session_id::text || '/shots/' || shot.id::text || '/%'
        )
          and shot.deleted_at is null
          and public.has_shot_access(shot.org_id, shot.id)
    )
);

-- The shot row is created before its original file is uploaded. Match its
-- session/shot path rather than storage_path, which is filled after upload.
create policy scoutcapture_originals_authenticated_insert
on storage.objects for insert to authenticated
with check (
    bucket_id = 'scoutcapture-originals'
    and exists (
        select 1 from public.shots shot
        where name like (
            'sessions/' || shot.session_id::text || '/shots/' || shot.id::text || '/%'
        )
          and shot.deleted_at is null
          and public.has_org_role(shot.org_id, array['owner', 'manager', 'field'])
          and public.has_shot_access(shot.org_id, shot.id)
    )
);

-- Upload retry uses an upsert, so it needs UPDATE as well as INSERT.
create policy scoutcapture_originals_authenticated_update
on storage.objects for update to authenticated
using (
    bucket_id = 'scoutcapture-originals'
    and exists (
        select 1 from public.shots shot
        where name like (
            'sessions/' || shot.session_id::text || '/shots/' || shot.id::text || '/%'
        )
          and shot.deleted_at is null
          and public.has_org_role(shot.org_id, array['owner', 'manager', 'field'])
          and public.has_shot_access(shot.org_id, shot.id)
    )
)
with check (
    bucket_id = 'scoutcapture-originals'
    and exists (
        select 1 from public.shots shot
        where name like (
            'sessions/' || shot.session_id::text || '/shots/' || shot.id::text || '/%'
        )
          and shot.deleted_at is null
          and public.has_org_role(shot.org_id, array['owner', 'manager', 'field'])
          and public.has_shot_access(shot.org_id, shot.id)
    )
);

-- This maintenance RPC uses elevated privileges and must not be callable with
-- an app key, even though the organization trigger can still invoke it.
revoke execute on function public.ensure_required_admin_owner_memberships(uuid)
    from public, anon, authenticated;
grant execute on function public.ensure_required_admin_owner_memberships(uuid)
    to service_role;
