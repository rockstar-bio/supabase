# Postgres with the upstream Supabase init SQL baked in.
# Init scripts only run on an EMPTY data volume, so changing them never touches an existing database.
# NEVER change the Postgres MAJOR version here (17 -> 18) without the upgrade runbook in UPGRADING.md.
FROM supabase/postgres:17.6.1.136

COPY upstream/volumes/db/realtime.sql  /docker-entrypoint-initdb.d/migrations/99-realtime.sql
COPY upstream/volumes/db/webhooks.sql  /docker-entrypoint-initdb.d/init-scripts/98-webhooks.sql
COPY upstream/volumes/db/roles.sql     /docker-entrypoint-initdb.d/init-scripts/99-roles.sql
COPY upstream/volumes/db/jwt.sql       /docker-entrypoint-initdb.d/init-scripts/99-jwt.sql
COPY upstream/volumes/db/_supabase.sql /docker-entrypoint-initdb.d/migrations/97-_supabase.sql
COPY upstream/volumes/db/logs.sql      /docker-entrypoint-initdb.d/migrations/99-logs.sql
COPY upstream/volumes/db/pooler.sql    /docker-entrypoint-initdb.d/migrations/99-pooler.sql

# log_min_messages=fatal keeps Realtime polling queries out of the logs (same as upstream).
CMD ["postgres", "-c", "config_file=/etc/postgresql/postgresql.conf", "-c", "log_min_messages=fatal"]
