#!/usr/bin/env bash
set -euo pipefail

worker_api="https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/workers/scripts/$WORKER_NAME"
get_worker() {
  curl -fsS --retry 3 --max-time 20 -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" "$worker_api/$1" 2>/dev/null
}

if ! deployments=$(get_worker deployments |
  jq -ce '.result.deployments | sort_by(.created_on) | reverse | select(length > 0)' 2>/dev/null); then
  echo "Could not read a single active Cloudflare Worker deployment." >&2
  exit 1
fi

release_message='^Calends (v[0-9]+\.[0-9]+\.[0-9]+) '
installed=
mail_version_created=
while IFS=$'\t' read -r version source deployed_at message; do
  [[ -z "$mail_version_created" || "$deployed_at" < "$mail_version_created" ]] || break
  if [[ "$message" =~ $release_message ]]; then
    installed=${BASH_REMATCH[1]}
    break
  fi
  # Dashboard mail settings create versions with new annotations but retain the release code.
  [[ "$source" == dash && "$message" == "Deployed version ${version:0:8}" ]] || break
  metadata=$(get_worker "versions/$version" | jq -er '.result |
    [.metadata.created_on, .annotations["workers/message"]] | select(all(type == "string")) | @tsv' 2>/dev/null) || break
  IFS=$'\t' read -r mail_version_created change <<< "$metadata"
  case "$change" in
    'Added Email Service binding EMAIL' | 'Add variable: MAIL_FROM') ;;
    *) break ;;
  esac
done < <(jq -r '.[] | if (.versions | length == 1 and .[0].percentage == 100)
  then [.versions[0].version_id, (.source // "unknown"), .created_on, (.annotations["workers/message"] // "unknown")] | @tsv
  else "split\tunknown\tunknown\tunknown" end' <<< "$deployments")

if [[ -z "$installed" ]]; then
  echo "The active deployment does not identify a Calends release." >&2
  exit 1
fi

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
