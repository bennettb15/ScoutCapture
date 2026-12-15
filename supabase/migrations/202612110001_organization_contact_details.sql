-- Recovered from the production migration ledger; previously applied.
-- Version 202612110001; original migration source is unavailable in this checkout.

-- Private contact details used by the two owner-only Customers admin pages.
create table if not exists public.organization_contact_details (
    org_id uuid primary key references public.orgs(id) on delete cascade,
    contact_name text not null default '',
    contact_phone text not null default '',
    updated_at timestamptz not null default now(),
    updated_by uuid,
    constraint organization_contact_name_length check (char_length(contact_name) <= 120),
    constraint organization_contact_phone_length check (char_length(contact_phone) <= 40)
);

alter table public.organization_contact_details enable row level security;

revoke all on public.organization_contact_details from anon, authenticated;

grant select, insert, update, delete on public.organization_contact_details to service_role;

notify pgrst, 'reload schema';
