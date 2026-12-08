# Realtime with the upstream entrypoint (generates an Erlang cookie when RELEASE_COOKIE is unset).
FROM supabase/realtime:v2.177.1

COPY upstream/volumes/realtime/docker-entrypoint.sh /docker-entrypoint.sh

ENTRYPOINT ["/bin/sh", "/docker-entrypoint.sh"]
CMD ["/app/bin/server"]
