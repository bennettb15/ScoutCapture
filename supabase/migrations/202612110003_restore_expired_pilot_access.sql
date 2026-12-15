-- Recovered from the production migration ledger; previously applied.
-- Version 202612110003; original migration source is unavailable in this checkout.

-- Clearing an expired pilot restores only memberships revoked by that exact
-- expiration. Keep the lifecycle edit and the restoration in one transaction.
create or replace function public.clear_expired_customer_pilot(
    target_org_id uuid,
    expected_access_ended_at timestamptz,
    expected_updated_at timestamptz,
    actor_user_id uuid,
    next_ongoing_started_at timestamptz,
    next_ongoing_expires_at timestamptz,
    next_internal_notes text,
    trusted_admin_emails text[]
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    previous_lifecycle public.customer_lifecycle%rowtype;
    membership_count integer;
    invite_count integer;
begin
    if cardinality(trusted_admin_emails) = 0 then
        raise exception 'Platform admin exclusion list is required';
    end if;
    perform 1 from public.orgs
     where id = target_org_id and deleted_at is null
     for update;
    if not found then
        raise exception 'Organization is no longer available';
    end if;

    select * into previous_lifecycle
      from public.customer_lifecycle
     where org_id = target_org_id
     for update;
    if not found
       or previous_lifecycle.access_ended_at is distinct from expected_access_ended_at
       or previous_lifecycle.updated_at is distinct from expected_updated_at
       or previous_lifecycle.pilot_expires_at is null
       or previous_lifecycle.pilot_expires_at > previous_lifecycle.access_ended_at
       or previous_lifecycle.ongoing_started_at <= previous_lifecycle.access_ended_at then
        raise exception 'Pilot expiration changed; refresh the customer before saving';
    end if;

    update public.customer_lifecycle
       set pilot_signed_at = null,
           pilot_expires_at = null,
           ongoing_started_at = next_ongoing_started_at,
           ongoing_expires_at = next_ongoing_expires_at,
           internal_notes = next_internal_notes,
           updated_at = now(),
           updated_by = actor_user_id
     where org_id = target_org_id;

    update public.org_memberships member
       set deleted_at = null,
           updated_by = actor_user_id
     where member.org_id = target_org_id
       and member.deleted_at = previous_lifecycle.access_ended_at
       and exists (
           select 1 from public.users_profile profile
            where profile.id = member.user_id
              and profile.deleted_at is null
       );
    get diagnostics membership_count = row_count;

    update public.portal_invites invite
       set revoked_at = null,
           revoked_reason = null,
           updated_at = now()
     where invite.org_id = target_org_id
       and invite.accepted_at is null
       and invite.revoked_at = previous_lifecycle.access_ended_at
       and invite.revoked_reason = 'customer_term_expired'
       and invite.expires_at > now();
    get diagnostics invite_count = row_count;

    perform public.reconcile_org_retention_schedule(trusted_admin_emails);
    return jsonb_build_object(
        'restoredMemberships', membership_count,
        'restoredInvites', invite_count
    );
end;
$$;

revoke all on function public.clear_expired_customer_pilot(uuid,timestamptz,timestamptz,uuid,timestamptz,timestamptz,text,text[])
    from public, anon, authenticated;

grant execute on function public.clear_expired_customer_pilot(uuid,timestamptz,timestamptz,uuid,timestamptz,timestamptz,text,text[])
    to service_role;
