#!/bin/sh
# Same steps as the upstream compose `command`: migrate, create/update the tenant, start.
set -e
/app/bin/migrate
/app/bin/supavisor eval "$(cat /etc/pooler/pooler.exs)"
exec /app/bin/server
