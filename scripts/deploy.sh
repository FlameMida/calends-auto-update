#!/usr/bin/env bash
set -euo pipefail

# Wrangler diagnostics can contain production identifiers. Keep them out of public logs.
run_private() {
  local step=$1
  shift
  if ! "$@" >/dev/null 2>&1; then
    echo "$step failed. Inspect the target in the Cloudflare dashboard." >&2
    exit 1
  fi
  echo "$step passed."
}

wrangler=(node node_modules/wrangler/bin/wrangler.js)
run_private "Prepare deployment configuration" node ../scripts/configure.mjs
run_private "Worker deployment preflight" "${wrangler[@]}" deploy --dry-run
run_private "D1 migration status check" "${wrangler[@]}" d1 migrations list DB --remote

asset=
if [[ "${VALIDATE_ONLY:-false}" != true ]]; then
  asset=$(sed -nE 's/.*<script type="module"[^>]*src="([^"]+)".*/\1/p' dist/index.html | head -1)
  [[ "$asset" == /assets/*.js ]]
  commit=$(git rev-parse --short HEAD)
  run_private "D1 migration" "${wrangler[@]}" d1 migrations apply DB --remote
  run_private "Worker deployment" "${wrangler[@]}" deploy --message "Calends $RELEASE_TAG ($commit)"
fi

base=${APP_URL%/}
for attempt in {1..6}; do
  if html=$(curl -fsS --max-time 15 "$base/login" 2>/dev/null) &&
    [[ "$html" == *"${asset:-/assets/}"* ]] &&
    curl -fsS --max-time 15 "$base/api/auth/status" 2>/dev/null | jq -e '.needsSetup == false' >/dev/null 2>&1; then
    echo "Online login page and auth status verified."
    exit 0
  fi
  sleep 10
done
echo "Online validation failed." >&2
exit 1
