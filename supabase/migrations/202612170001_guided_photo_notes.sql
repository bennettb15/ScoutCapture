-- Operational annotations stay with a single photo, outside draft and report snapshots.
create table public.guided_photo_notes (
    id uuid primary key default gen_random_uuid(),
    org_id uuid not null references public.orgs(id),
    property_id uuid not null references public.properties(id),
    shot_id uuid not null references public.shots(id) on delete cascade,
    created_by uuid references public.users_profile(id) on delete set null,
    created_at timestamptz not null default now(),
    activity_type text not null default 'note_added' check (activity_type = 'note_added'),
    from_value text check (from_value = 'scout_capture'),
    note text not null check (length(btrim(note)) between 1 and 1000),
    deleted_at timestamptz
);

create index guided_photo_notes_property_idx on public.guided_photo_notes (property_id, shot_id, created_at desc);
create index guided_photo_notes_shot_idx on public.guided_photo_notes (shot_id);

-- Validate service writes too. Earlier Android originals can lack the Guided flag.
create function public.validate_guided_photo_note() returns trigger
language plpgsql set search_path = '' as $$
begin
    if new.created_by is null or not exists (
        select 1 from public.shots s
        where s.id = new.shot_id and s.org_id = new.org_id and s.property_id = new.property_id
          and s.deleted_at is null and not s.is_flagged and s.issue_id is null
          and (s.is_guided or nullif(btrim(s.reason), '') is null)
          and coalesce(lower(s.issue_status), '') not in ('active','pending_review','resolution_required','resolved')
          and coalesce(lower(s.capture_kind), '') not in ('resolved_capture','follow_up_capture','reference','reclassified')
    ) then
        raise exception 'Invalid Guided photo or author' using errcode = '23514';
    end if;
    return new;
end;
$$;
revoke execute on function public.validate_guided_photo_note() from public, anon, authenticated;
create trigger validate_guided_photo_note before insert or update of org_id, property_id, shot_id
on public.guided_photo_notes for each row execute function public.validate_guided_photo_note();

alter table public.guided_photo_notes enable row level security;
revoke all on public.guided_photo_notes from public, anon, authenticated;
grant select, insert on public.guided_photo_notes to authenticated;
grant select, insert, update, delete on public.guided_photo_notes to service_role;
create policy read_guided_notes on public.guided_photo_notes for select to authenticated
using (deleted_at is null and public.has_shot_access(org_id, shot_id)
       and public.has_property_access(org_id, property_id));
create policy add_guided_notes on public.guided_photo_notes for insert to authenticated
with check (deleted_at is null and from_value = 'scout_capture'
            and public.has_org_role(org_id, array['owner','manager','field'])
            and public.has_shot_access(org_id, shot_id)
            and public.has_property_access(org_id, property_id)
            and public.updated_by_matches_actor(created_by));
