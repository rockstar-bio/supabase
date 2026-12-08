#!/usr/bin/env bash
# Move this repo to a newer upstream Supabase self-hosted release, safely.
#
#   bash scripts/update-upstream.sh                 # latest self-hosted/v* tag
#   bash scripts/update-upstream.sh self-hosted/v0.9.0
#   bash scripts/update-upstream.sh --check         # only report, change nothing
#   bash scripts/update-upstream.sh --allow-breaking <tag>
#
# What it does:
#   1. Reads the current release from upstream/UPSTREAM_REF.
#   2. Shows every upgrades.json entry between current and target. Stops on a
#      breaking entry or a gate script unless --allow-breaking is given.
#   3. Refuses a Postgres MAJOR version change (needs a dump/restore runbook).
#   4. Replaces upstream/ with the target snapshot (vendor files only).
#   5. Copies each image tag from the upstream compose into docker-compose.yml
#      and images/*/Dockerfile, matching by image repository.
#   6. Prints new upstream env keys and the upstream compose diff to review.
#
# It never touches data, the Openship environment, or functions/.
# Commit the result on a branch, review the diff, then merge to deploy.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
REPO_URL="${SUPABASE_REPO_URL:-https://github.com/supabase/supabase.git}"
CACHE="$ROOT/.upstream-cache"
CHECK_ONLY=0
ALLOW_BREAKING=0
TARGET=""

for arg in "$@"; do
  case "$arg" in
    --check) CHECK_ONLY=1 ;;
    --allow-breaking) ALLOW_BREAKING=1 ;;
    -h|--help) sed -n 2,22p "$0"; exit 0 ;;
    *) TARGET="$arg" ;;
  esac
done

CURRENT=$(tr -d '[:space:]' < upstream/UPSTREAM_REF)
if [ -z "$TARGET" ]; then
  TARGET=$(git ls-remote --tags --refs "$REPO_URL" 'self-hosted/v*' \
    | awk '{print $2}' | sed 's#refs/tags/##' | sort -V | tail -1)
fi
semver() { echo "${1#self-hosted/v}"; }

echo "current: $CURRENT"
echo "target:  $TARGET"
if [ "$CURRENT" = "$TARGET" ]; then
  echo "Already on $TARGET. Nothing to do."
  exit 0
fi
if [ "$(printf '%s\n%s\n' "$(semver "$CURRENT")" "$(semver "$TARGET")" | sort -V | tail -1)" != "$(semver "$TARGET")" ]; then
  echo "Refusing to downgrade ($TARGET is older than $CURRENT)." >&2
  exit 1
fi

# --- fetch target snapshot ---------------------------------------------------
rm -rf "$CACHE"
git -c advice.detachedHead=false clone -q --depth 1 --branch "$TARGET" --filter=blob:none --sparse "$REPO_URL" "$CACHE" 2>&1 | grep -v "is not a commit" || true
git -C "$CACHE" sparse-checkout set docker >/dev/null
NEW="$CACHE/docker"

# --- breaking-change gate (upgrades.json) ------------------------------------
GATE_OUT=$(python3 - "$NEW/upgrades.json" "$(semver "$CURRENT")" "$(semver "$TARGET")" <<'PY'
import json, sys
path, cur, tgt = sys.argv[1:]
def key(v): return tuple(int(x) for x in v.split("."))
data = json.load(open(path))
blocking = False
for ver in sorted((k for k in data if not k.startswith("_")), key=key):
    if key(cur) < key(ver) <= key(tgt):
        e = data[ver]
        flag = "BREAKING" if e.get("breaking") else "note"
        if e.get("breaking") or e.get("gate"):
            blocking = True
        print(f"## {ver} [{flag}]")
        if e.get("gate"):
            print(f"   gate script: {e['gate']}")
        for r in e.get("requires", []):
            print(f"   - {r}")
        if e.get("migration_guide_url"):
            print(f"   guide: {e['migration_guide_url']}")
print("BLOCKING" if blocking else "OK")
PY
)
echo
echo "== Upgrade notes ($CURRENT -> $TARGET) =="
echo "$GATE_OUT" | sed '$d'
if [ "$(echo "$GATE_OUT" | tail -1)" = "BLOCKING" ] && [ "$ALLOW_BREAKING" -ne 1 ]; then
  echo
  echo "This range contains a breaking change or gate script. Read the notes above,"
  echo "back up the database, then re-run with --allow-breaking." >&2
  [ "$CHECK_ONLY" -eq 1 ] || exit 2
fi

# --- Postgres major guard ----------------------------------------------------
pg_major() { grep -Eo 'supabase/postgres:[0-9]+' "$1" | head -1 | sed 's/.*://'; }
OLD_PG=$(pg_major images/db/Dockerfile)
NEW_PG=$(pg_major "$NEW/docker-compose.yml")
if [ -n "$NEW_PG" ] && [ "$OLD_PG" != "$NEW_PG" ]; then
  echo "Postgres major version changes ($OLD_PG -> $NEW_PG). Follow the major upgrade" >&2
  echo "runbook in UPGRADING.md; this script will not do it automatically." >&2
  exit 3
fi

# --- report env + compose changes --------------------------------------------
keys() { grep -Eo '^[A-Z0-9_]+=' "$1" | tr -d '=' | sort -u; }
echo
echo "== New upstream env keys (add to Openship env + .env.example if needed) =="
comm -13 <(keys upstream/.env.example) <(keys "$NEW/.env.example") || true
echo
echo "== Upstream docker-compose.yml diff (port relevant config changes by hand) =="
diff -u upstream/docker-compose.yml "$NEW/docker-compose.yml" || true

if [ "$CHECK_ONLY" -eq 1 ]; then
  echo
  echo "--check: no files changed."
  exit 0
fi

# --- replace vendored upstream ------------------------------------------------
rsync -a --delete --exclude tests --exclude dev --exclude UPSTREAM_REF "$NEW/" upstream/
printf '%s\n' "$TARGET" > upstream/UPSTREAM_REF

# --- copy image tags by repository -------------------------------------------
python3 - "$NEW/docker-compose.yml" docker-compose.yml images/*/Dockerfile <<'PY'
import re, sys
src, *targets = sys.argv[1:]
tags = {}
for m in re.finditer(r'^\s*image:\s*([^\s:#]+):([^\s#]+)', open(src).read(), re.M):
    tags[m.group(1)] = m.group(2)
pat = re.compile(r'^(\s*(?:image:|FROM)\s+)([^\s:#]+):([^\s#]+)', re.M)
for path in targets:
    text = open(path).read()
    def sub(m):
        repo, old = m.group(2), m.group(3)
        new = tags.get(repo)
        if new and new != old:
            print(f"  {path}: {repo} {old} -> {new}")
            return f"{m.group(1)}{repo}:{new}"
        return m.group(0)
    out = pat.sub(sub, text)
    if out != text:
        open(path, "w").write(out)
missing = set()
for path in targets:
    for m in pat.finditer(open(path).read()):
        if m.group(2) not in tags:
            missing.add(m.group(2))
for repo in sorted(missing):
    print(f"  warning: {repo} is not in the upstream compose; its tag was left as is")
PY

# --- our gateway patch must still apply --------------------------------------
tmpd=$(mktemp -d)
cp upstream/volumes/api/envoy/lds.template.yaml "$tmpd/"
if (cd "$tmpd" && patch -p1 --dry-run -s < "$OLDPWD/images/gateway/mcp-basic-auth.patch" >/dev/null); then
  echo "  images/gateway/mcp-basic-auth.patch still applies"
else
  echo "  WARNING: images/gateway/mcp-basic-auth.patch no longer applies to the new"
  echo "  lds.template.yaml. Redo it against the new file (see UPGRADING.md) before merging."
fi
rm -rf "$tmpd"

rm -rf "$CACHE"
echo
echo "Updated to $TARGET. Next: bash scripts/check.sh, review 'git diff', commit on a branch, open a PR."
