# Envoy API gateway (upstream default since self-hosted 0.8.0) with its config baked in.
# The entrypoint renders lds.yaml from env (ANON_KEY, SERVICE_ROLE_KEY, DASHBOARD_* ...) at start.
FROM envoyproxy/envoy:v1.39.6

COPY upstream/volumes/api/envoy/envoy.yaml          /etc/envoy/envoy.yaml
COPY upstream/volumes/api/envoy/cds.yaml            /etc/envoy/cds.yaml
COPY upstream/volumes/api/envoy/lds.template.yaml   /etc/envoy/lds.template.yaml
COPY upstream/volumes/api/envoy/docker-entrypoint.sh /docker-entrypoint.sh

ENTRYPOINT ["/bin/sh", "/docker-entrypoint.sh"]
