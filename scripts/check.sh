#!/usr/bin/env bash
# Static checks that run locally and in CI before anything reaches the VPS.
set -euo pipefail
cd "$(dirname "$0")/.."
fail=0

# 1. Compose file parses with placeholder values for every required variable.
if docker compose version >/dev/null 2>&1; then
  tmp=$(mktemp)
  grep -Eo '^[A-Z0-9_]+=' .env.example | sed 's/=$/=check/' > "$tmp"
  if docker compose --env-file "$tmp" -f docker-compose.yml config -q; then
    echo "ok   compose config"
  else
    echo "FAIL compose config"; fail=1
  fi
  rm -f "$tmp"
else
  echo "skip compose config (docker compose v2 not installed)"
fi

# 2. Every ${VAR} without a default is listed in .env.example.
required=$(grep -v '^\s*#' docker-compose.yml | grep -Eo '\$\{[A-Z0-9_]+\}' | tr -d '${}' | sort -u)
for v in $required; do
  if ! grep -q "^$v=" .env.example; then
    echo "FAIL $v is required by docker-compose.yml but missing from .env.example"; fail=1
  fi
done
echo "ok   required env documented"

# 3. Pinned tags match the vendored upstream compose (catches half-done upgrades).
python3 - <<'PY' || fail=1
import re, glob, sys
up = {m.group(1): m.group(2) for m in re.finditer(r'^\s*image:\s*([^\s:#]+):([^\s#]+)', open("upstream/docker-compose.yml").read(), re.M)}
pat = re.compile(r'^\s*(?:image:|FROM)\s+([^\s:#]+):([^\s#]+)', re.M)
bad = 0
for path in ["docker-compose.yml", *glob.glob("images/*/Dockerfile")]:
    for m in pat.finditer(open(path).read()):
        repo, tag = m.groups()
        if repo in up and up[repo] != tag:
            print(f"FAIL {path}: {repo}:{tag} but upstream pins {up[repo]}"); bad = 1
print("ok   image tags match upstream" if not bad else "", end="")
sys.exit(bad)
PY
echo

# 4. No bind mounts from the repo folder (Openship deploys images, not this checkout).
if grep -Eq '^\s*-\s*\./' docker-compose.yml; then
  echo "FAIL docker-compose.yml bind-mounts a repo path; bake the file into an image instead"; fail=1
else
  echo "ok   no repo bind mounts"
fi

# 5. Our gateway patch (/mcp behind the dashboard login) applies to the vendored config.
tmpd=$(mktemp -d)
cp upstream/volumes/api/envoy/lds.template.yaml "$tmpd/"
if (cd "$tmpd" && patch -p1 --dry-run -s < "$OLDPWD/images/gateway/mcp-basic-auth.patch" >/dev/null); then
  echo "ok   gateway patch applies"
else
  echo "FAIL images/gateway/mcp-basic-auth.patch no longer applies to upstream lds.template.yaml"; fail=1
fi
rm -rf "$tmpd"

exit $fail
