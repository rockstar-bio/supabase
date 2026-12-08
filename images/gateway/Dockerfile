# Envoy API gateway (upstream default since self-hosted 0.8.0) with its config baked in.
# The entrypoint renders lds.yaml from env (ANON_KEY, SERVICE_ROLE_KEY, DASHBOARD_* ...) at start.

# Our one change to upstream's gateway config: /mcp needs the dashboard login instead of
# being blocked outright. If an upstream update moves those lines, this step fails the
# build (CI and deploy), so the change is never silently lost.
FROM busybox:1.37 AS lds
COPY upstream/volumes/api/envoy/lds.template.yaml /work/lds.template.yaml
COPY images/gateway/mcp-basic-auth.patch          /work/mcp-basic-auth.patch
RUN cd /work && patch -p1 < mcp-basic-auth.patch

FROM envoyproxy/envoy:v1.39.6

COPY upstream/volumes/api/envoy/envoy.yaml          /etc/envoy/envoy.yaml
COPY upstream/volumes/api/envoy/cds.yaml            /etc/envoy/cds.yaml
COPY --from=lds /work/lds.template.yaml             /etc/envoy/lds.template.yaml
COPY upstream/volumes/api/envoy/docker-entrypoint.sh /docker-entrypoint.sh

ENTRYPOINT ["/bin/sh", "/docker-entrypoint.sh"]
