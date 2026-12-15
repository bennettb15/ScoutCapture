-- Follow Up Property Reports share the temporary report queue but have their own kind.
alter table public.on_demand_report_requests
    drop constraint if exists on_demand_report_requests_kind_check;
alter table public.on_demand_report_requests
    add constraint on_demand_report_requests_kind_check
    check (kind in ('tenant_comparison', 'follow_up_property', 'punchlist_all'));

alter table public.on_demand_report_requests
    drop constraint if exists on_demand_report_requests_check;
alter table public.on_demand_report_requests
    add constraint on_demand_report_requests_check
    check ((kind in ('tenant_comparison', 'follow_up_property')
            and before_package_id is not null and after_package_id is not null
            and before_package_id <> after_package_id)
           or (kind = 'punchlist_all' and before_package_id is null and after_package_id is null));
