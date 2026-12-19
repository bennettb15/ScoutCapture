-- These identities are final only after the original device verified the
-- recovered visit. A paused visit may still resume and must stay out of this set.
create function public.verified_gallery_photo_ids(pid uuid)
returns jsonb language sql stable security definer set search_path='' as $$
    select coalesce(jsonb_object_agg(photo->>'id',g.session_id),'{}'::jsonb)
    from public.gallery_recoveries g
    cross join lateral jsonb_array_elements(g.manifest) photo
    where g.property_id=pid and g.verified_at is not null
      and public.property_status_actor_can_write(g.org_id,pid)
      and not exists (
          select from public.shots live where live.id=(photo->>'id')::uuid
            and live.session_id<>g.session_id and live.deleted_at is null
      );
$$;
revoke all on function public.verified_gallery_photo_ids(uuid) from public,anon;
grant execute on function public.verified_gallery_photo_ids(uuid) to authenticated;
