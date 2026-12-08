# Supabase on Openship

Self-hosted Supabase for the Rockstar VPS. [Openship](https://vps.rockstar.bio) deploys it from this repo. Upgrades arrive as reviewed pull requests, so a new Supabase release never reaches the server until someone merges it.

## What's in here

| Path | Purpose |
| --- | --- |
| `docker-compose.yml` | The stack Openship deploys: db, api-gw (Envoy), auth, rest, realtime, storage, imgproxy, meta, studio, functions, supavisor |
| `images/*/Dockerfile` | Small images that bake in the upstream config files. Upstream bind-mounts these files, but Openship deploys images, not this folder |
| `upstream/` | Untouched copy of `supabase/supabase` `docker/` at the release in `upstream/UPSTREAM_REF`. Don't edit it by hand |
| `functions/` | Edge Functions, baked into the `functions` image on every deploy |
| `.env.example` | Every variable the Openship project environment needs |
| `scripts/generate-secrets.sh` | Generates secrets for a **new** install |
| `scripts/update-upstream.sh` | Moves the repo to a newer Supabase release |
| `images/gateway/mcp-basic-auth.patch` | Our only change to upstream config: `/mcp` needs the dashboard login instead of being blocked |
| `scripts/check.sh` | Static checks (compose parses, env is documented, tags match upstream, no repo bind mounts, gateway patch applies) |
| `.github/workflows/upstream-update.yml` | Each Monday it opens a PR when Supabase publishes a new self-hosted release |

## First install on the VPS

1. **Secrets.** Run `sh scripts/generate-secrets.sh` and save the output in your password manager. These values are permanent (see UPGRADING.md).
2. **Project.** In Openship, create a project from GitHub repo `rockstar-bio/supabase`, branch `main`. Openship reads `openship.json` and `docker-compose.yml` and creates one service per compose service.
3. **Environment.** Paste the generated secrets into the project environment, along with `SUPABASE_PUBLIC_URL`, `API_EXTERNAL_URL` and `SITE_URL` (see `.env.example`). You can also use **Upload .env**.
4. **Domain.** Attach a domain (for example `supabase.rockstar.bio`) to the **api-gw** service, container port **8000**. No other service is public.
5. **Deploy.** The first boot initialises Postgres from the SQL baked into `images/db`.
6. **Backups.** In Openship, turn on scheduled backups for the `db` service (volumes `db-data` and `db-config`) and for `storage` (volume `storage-data`).
7. **Check it.** Open `https://<domain>` and sign in to Studio with `DASHBOARD_USERNAME` / `DASHBOARD_PASSWORD`. Then call `https://<domain>/rest/v1/` with the anon key.

Resources: Supabase needs about 4 vCPU and 8 GB RAM for the full stack.

### Reaching Postgres

Supavisor is published on the VPS loopback only (`127.0.0.1:5432` session, `127.0.0.1:6543` transaction). Connect over an SSH tunnel:

```bash
ssh -L 6543:127.0.0.1:6543 <vps>
```

Then connect to `postgres://postgres.<POOLER_TENANT_ID>:<POSTGRES_PASSWORD>@127.0.0.1:6543/postgres`. Other Openship services reach it at `supavisor:6543`.

### MCP server

Studio's MCP server is at `https://<domain>/mcp`. Upstream blocks it, because it gives full database access. Here it is open, but only with the dashboard login (`DASHBOARD_USERNAME` / `DASHBOARD_PASSWORD`). Add it to Claude Code with **local** scope, so the login never lands in a committed `.mcp.json`:

```bash
claude mcp add --scope local --transport http supabase-self "https://<domain>/mcp?features=docs%2Cdatabase%2Cdebugging%2Cdevelopment" --header "Authorization: Basic $(printf '%s' 'USER:PASSWORD' | base64)"
```

Changing `DASHBOARD_PASSWORD` changes this login too.

## Day to day

- **Edge Functions.** Add `functions/<name>/index.ts` and push to `main`. Openship rebuilds only the `functions` image.
- **Settings** (SMTP, sign-up toggles and so on). Change them in the Openship environment and redeploy. Openship keeps your dashboard edits when it redeploys a new commit.
- **Updates.** See [UPGRADING.md](UPGRADING.md).
