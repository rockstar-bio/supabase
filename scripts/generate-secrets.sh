#!/bin/sh
# Print a fresh set of secrets for a NEW install, in .env format.
# Uses the same generators as upstream utils/generate-keys.sh.
# Run once. Store the output in Openship's project environment and your password manager.
set -e
command -v openssl >/dev/null 2>&1 || { echo "openssl is required" >&2; exit 1; }

b64url() { openssl enc -base64 -A | tr '+/' '-_' | tr -d '='; }
jwt() {
  h=$(printf '%s' '{"alg":"HS256","typ":"JWT"}' | b64url)
  p=$(printf '%s' "$1" | b64url)
  s=$(printf '%s' "$h.$p" | openssl dgst -binary -sha256 -hmac "$JWT_SECRET" | b64url)
  printf '%s.%s.%s' "$h" "$p" "$s"
}

JWT_SECRET=$(openssl rand -base64 30)
iat=$(date +%s); exp=$((iat + 5 * 365 * 24 * 3600))

echo "POSTGRES_PASSWORD=$(openssl rand -hex 16)"
echo "JWT_SECRET=$JWT_SECRET"
# Build payloads in variables: an inline {"a",...} inside $(...) gets brace-expanded by bash.
anon_payload=$(printf '{"role":"anon","iss":"supabase","iat":%s,"exp":%s}' "$iat" "$exp")
service_payload=$(printf '{"role":"service_role","iss":"supabase","iat":%s,"exp":%s}' "$iat" "$exp")
echo "ANON_KEY=$(jwt "$anon_payload")"
echo "SERVICE_ROLE_KEY=$(jwt "$service_payload")"
echo "DASHBOARD_PASSWORD=$(openssl rand -hex 16)"
echo "SECRET_KEY_BASE=$(openssl rand -base64 48 | tr -d '\n')"
echo "REALTIME_DB_ENC_KEY=$(openssl rand -hex 8)"
echo "VAULT_ENC_KEY=$(openssl rand -hex 16)"
echo "PG_META_CRYPTO_KEY=$(openssl rand -base64 24)"
echo "S3_PROTOCOL_ACCESS_KEY_ID=$(openssl rand -hex 16)"
echo "S3_PROTOCOL_ACCESS_KEY_SECRET=$(openssl rand -hex 32)"
