#!/bin/sh
set -eu

: "${PGHOST:?Set PGHOST for the target database}"
: "${PGPORT:?Set PGPORT for the target database}"
: "${PGUSER:?Set PGUSER for the target database}"
: "${PGDATABASE:?Set PGDATABASE for the target database}"
: "${PGPASSWORD:?Set PGPASSWORD for the target database}"
: "${SCOUT_REPORT_DISPATCH_URL:?Set the report dispatch function URL}"
: "${SCOUT_REPORT_DISPATCH_SECRET:?Set the report trigger secret}"

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec psql -X -v ON_ERROR_STOP=1 -f "$script_dir/restore_report_dispatch_trigger.sql"
