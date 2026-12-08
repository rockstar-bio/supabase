# Upgrading without breaking

This repo follows the official Supabase self-hosted releases (`self-hosted/vX.Y.Z` tags in `supabase/supabase`). Those releases pin a tested combination of service versions, so we never bump a single image on its own.

## The routine path (most weeks)

1. On Monday the `upstream-update` workflow runs `scripts/update-upstream.sh` and opens a PR titled **Update Supabase to self-hosted/vX.Y.Z**. You can also run it from the **Actions** tab, or locally:
   ```bash
   bash scripts/update-upstream.sh --check   # read-only report
   bash scripts/update-upstream.sh           # apply on a branch
   ```
2. Read the PR body. It contains:
   - **Upgrade notes** from upstream `upgrades.json` (anything marked `BREAKING`, plus gate scripts).
   - **New env keys**. Add them to the Openship environment and `.env.example` when a service needs them.
   - **Upstream compose diff**. Port any new env vars or commands for our services into `docker-compose.yml`. The image tags are already copied for you.
3. CI (`check`) has to pass: compose parses, tags match upstream, and every custom image builds.
4. Take an on-demand backup of `db` (and `storage` if you have large uploads) in Openship.
5. Merge. Openship sees that the compose file changed, so the deploy waits for review (`COMPOSE_REVIEW_REQUIRED`). Open the project, check the changed services under **Configure**, then deploy.
6. Check Studio, `/rest/v1/`, a login and one storage download.

**Rollback.** Use Openship **Rollback** to the previous deployment. This only works when the release notes don't say the migration is one-way (for example storage 1.81 in 0.8.3). For a one-way release, restore the backup from step 4 instead.

## What makes this safe

- **Data never lives in the repo or the image.** It lives in named volumes (`db-data`, `db-config`, `storage-data`), which survive every rebuild.
- **Init SQL only runs on an empty database**, so changes to `upstream/volumes/db/*.sql` don't touch an existing install. Supabase's services run their own schema migrations at start.
- **Breaking releases stop the script.** Without `--allow-breaking` it refuses to apply them. The workflow applies them but labels the PR `breaking` and puts the manual steps at the top.
- **Postgres major versions are blocked.** A major change (17 to 18) needs a dump and restore (see below), so the script won't do it.
- **Downgrades are refused.** Many Supabase migrations are one-way.
- **Openship's compose review** stops an unreviewed compose change from deploying automatically. Your saved environment values are kept across redeploys.

## Our gateway patch

`images/gateway/mcp-basic-auth.patch` changes one route in upstream's `lds.template.yaml` (`/mcp` needs the dashboard login). `scripts/check.sh` and the gateway image build both fail if an update moves those lines. To redo it, edit the `/mcp` route in a copy of the new file: remove its `envoy.filters.http.basic_auth` `disabled: true` block, and change its RBAC `action` from `DENY` to `ALLOW`. Then save `diff -u a/lds.template.yaml b/lds.template.yaml` over the patch.

## Never change after the first deploy

`POSTGRES_PASSWORD`, `JWT_SECRET`, `VAULT_ENC_KEY`, `REALTIME_DB_ENC_KEY`, `PG_META_CRYPTO_KEY`, the `db-config` volume, and the volume names in `docker-compose.yml`.

- To change the database password, use `upstream/utils/db-passwd.sh` inside the `db` container. It updates every role at once.
- To rotate JWT or API keys, follow `upstream/utils/rotate-new-api-keys.sh` and the Supabase guide. Rotating them signs out every user.

## Postgres major upgrade (rare)

1. Read the upstream guide (for 15 to 17 it was `upstream/utils/upgrade-pg17.sh`, <https://supabase.com/docs/guides/self-hosting/postgres-upgrade-17>).
2. Back up `db-data` and `db-config` and download the backup.
3. Run the upstream upgrade script against the `db-data` volume on the VPS, during a maintenance window.
4. Only then change the `FROM supabase/postgres:<major>…` line in `images/db/Dockerfile`, run `bash scripts/check.sh`, and merge.

## Adding an optional upstream service

Upstream offers analytics/logs, S3 (RustFS) and pgbouncer as compose overrides (`upstream/docker-compose.*.yml`). To enable one, copy its service into `docker-compose.yml`. Bake any `./volumes/...` file it needs into an image under `images/`, because Openship ignores repo bind mounts and `entrypoint`, `networks` and `container_name`. Then add its env keys to `.env.example`.
