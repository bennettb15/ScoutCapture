-- Anonymous clients have no direct access to app tables, but PostgreSQL's
-- default PUBLIC function grant exposed SECURITY DEFINER helpers as RPCs.
-- Those helpers can bypass table RLS and some reveal membership or property
-- metadata when called with known IDs. Keep existing signed-in and internal
-- role access while removing execution from the anonymous API role.
do $migration$
declare
    function_signature text;
begin
    for function_signature in
        select p.oid::regprocedure::text
        from pg_proc p
        join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and p.prosecdef
          and has_function_privilege('anon', p.oid, 'EXECUTE')
        order by p.oid::regprocedure::text
    loop
        execute format(
            'revoke execute on function %s from public, anon',
            function_signature
        );
        execute format(
            'grant execute on function %s to authenticated, service_role, authenticator, supabase_auth_admin, supabase_storage_admin, supabase_realtime_admin',
            function_signature
        );
    end loop;
end;
$migration$;
