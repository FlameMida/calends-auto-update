#!/usr/bin/env bash
set -euo pipefail

if ! active=$(curl -fsS --retry 3 --max-time 20 \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/workers/scripts/$WORKER_NAME/deployments" 2>/dev/null |
  jq -er '.result.deployments[0] | select(.versions | length == 1 and .[0].percentage == 100) | .annotations["workers/message"]' 2>/dev/null); then
  echo "Could not read a single active Cloudflare Worker deployment." >&2
  exit 1
fi

if [[ ! "$active" =~ ^Calends\ (v[0-9]+\.[0-9]+\.[0-9]+)\  ]]; then
  echo "The active deployment does not identify a Calends release." >&2
  exit 1
fi
installed=${BASH_REMATCH[1]}

latest=$(curl -fsS --retry 3 --max-time 20 'https://api.github.com/repos/imetn/calends/releases/latest' |
  jq -er 'select(.draft == false and .prerelease == false) | .tag_name')
[[ "$latest" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
echo "Active release: $installed. Latest stable release: $latest."

if [[ "${VALIDATE_ONLY:-false}" == true ]]; then
  echo "tag=$installed" >> "$GITHUB_OUTPUT"
elif [[ "$latest" != "$installed" && "$(printf '%s\n' "$installed" "$latest" | sort -V | tail -1)" == "$latest" ]]; then
  echo "tag=$latest" >> "$GITHUB_OUTPUT"
else
  echo "No newer stable release to deploy."
fi
