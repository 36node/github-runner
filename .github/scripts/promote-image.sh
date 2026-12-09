#!/usr/bin/env bash
set -euo pipefail
[[ "$RELEASE_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$RELEASE_SHA" =~ ^[a-f0-9]{40}$ ]]
[[ "$CI_RUN_ID" =~ ^[0-9]+$ && "$CI_ATTEMPT" =~ ^[0-9]+$ ]]
case "$PROFILE" in default) suffix='' ;; mekong) suffix='-mekong' ;; *) exit 1 ;; esac
# Read the digest recorded by this exact successful CI attempt, never a moving SHA tag.
digest="$(node -e '
const fs = require("node:fs"), assert = require("node:assert/strict");
const r = JSON.parse(fs.readFileSync(process.argv[1]));
for (const [k,v] of Object.entries({sha:process.env.RELEASE_SHA,run:process.env.CI_RUN_ID,attempt:process.env.CI_ATTEMPT,profile:process.env.PROFILE})) assert.equal(r[k],v);
assert.match(r.digest,/^sha256:[a-f0-9]{64}$/); process.stdout.write(r.digest);
' "$RECORD_PATH")"
inspect() { docker buildx imagetools inspect "$1" --format '{{.Manifest.Digest}}'; }
[[ "$(inspect "${DOCKER_IMAGE}@${digest}")" == "$digest" ]]
target="${DOCKER_IMAGE}:${RELEASE_TAG}${suffix}"
# Never overwrite an existing version with a different artifact; registry errors fail closed.
if existing="$(inspect "$target" 2>&1)"; then
  [[ "$existing" == "$digest" ]] || { echo 'Release tag digest conflict' >&2; exit 1; }
else
  case "$existing" in *'not found'*|*'manifest unknown'*|*'MANIFEST_UNKNOWN'*) ;; *) echo "$existing" >&2; exit 1 ;; esac
  docker buildx imagetools create --prefer-index=false -t "$target" "${DOCKER_IMAGE}@${digest}"
fi
[[ "$(inspect "$target")" == "$digest" ]]
if [[ "${PUBLISH_LATEST:-false}" == true ]]; then
  docker buildx imagetools create --prefer-index=false -t "${DOCKER_IMAGE}:latest${suffix}" "${DOCKER_IMAGE}@${digest}"
  [[ "$(inspect "${DOCKER_IMAGE}:latest${suffix}")" == "$digest" ]]
fi
printf '%s → %s (CI %s attempt %s)\n' "$digest" "$target" "$CI_RUN_ID" "$CI_ATTEMPT" >> "$GITHUB_STEP_SUMMARY"
