#!/usr/bin/env bash
# Start the production Host Compose stack using the pair CI will publish.
set -euo pipefail
repo="$(git rev-parse --show-toplevel)"
app="$repo/backend/arkham-host/app"
[[ "$GIT_SHA" == "$(git -C "$repo" rev-parse HEAD)" && "$GIT_SHA" =~ ^[0-9a-f]{40}$ ]]
[[ "$SCHEMA_REVISION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]

labels='{{index .Config.Labels "org.opencontainers.image.revision"}}|{{index .Config.Labels "io.arkhamhorror.schemaRevision"}}'
for image in "$WEB_SHA" "$MIGRATE_SHA"; do
  [[ "$(docker image inspect --format "$labels" "$image")" == "$GIT_SHA|$SCHEMA_REVISION" ]]
done

temp_parent="$(realpath "${RUNNER_TEMP:-/tmp}")"
temp_dir="$(mktemp -d "${temp_parent}/arkham-host-smoke.XXXXXXXXXX")"
temp_id="$(stat -c %d:%i -- "$temp_dir")"
suffix="${temp_dir##*.}"
project="arkham-host-smoke-${suffix,,}"
image_tag="$project:localized"
image_id=""
compose_owned=false
image_owned=false

export AH_WEB="$image_tag" AH_MIGRATE="$MIGRATE_SHA" AH_DATABASE=arkham-horror-backend
export AH_DB_FILE="$temp_dir/db.txt" AH_IMAGES="$temp_dir/img"
export AH_PORT=0 AH_ASSET_MODE=offline
compose=(docker compose --env-file "$temp_dir/empty.env" -p "$project" -f "$app/compose.yaml" -f "$app/live.yaml")
export AH_PLATFORM="linux/$(docker image inspect --format '{{.Architecture}}' "$WEB_SHA")"
if [[ "$AH_PLATFORM" == linux/arm64 ]]; then
  compose+=(-f "$repo/infra/vps/compose.yaml")
fi

resources() {
  local kind="$1"
  local options=()
  if [[ "$kind" == container ]]; then options=(--all); fi
  docker "$kind" ls --quiet --filter "label=com.docker.compose.project=$project" "${options[@]}"
}

cleanup() {
  local status=$? cleanup_failed=0 leftover info recorded kind
  trap - EXIT
  set +e

  if [[ "$compose_owned" == true ]]; then
    if (( status != 0 )); then
      "${compose[@]}" ps --all
      "${compose[@]}" logs --no-color --tail=100
    fi
    "${compose[@]}" down --volumes --timeout 30 || cleanup_failed=1
    for kind in container network volume; do
      leftover="$(resources "$kind")"
      if (( $? != 0 )) || [[ -n "$leftover" ]]; then
        echo "Host smoke test could not remove all $kind resources for $project." >&2
        cleanup_failed=1
      fi
    done
  fi

  if [[ "$image_owned" == true ]]; then
    leftover="$(docker image ls "$image_tag" --quiet --no-trunc)"
    if (( $? != 0 )); then
      cleanup_failed=1
    elif [[ -n "$leftover" ]]; then
      # The build may have tagged the image before its CLI returned an error.
      recorded="${image_id:-$leftover}"
      info="$(docker image inspect --format '{{.Id}}|{{index .Config.Labels "io.arkhamhost.smoke-project"}}' "$image_tag")"
      if [[ "$leftover" != "$recorded" || "$info" != "$recorded|$project" ]] ||
         ! docker image rm --no-prune "$image_tag"; then
        echo "Could not safely remove Host smoke test tag $image_tag." >&2
        cleanup_failed=1
      fi
    fi
  fi

  if [[ "$(realpath -- "$temp_dir")" == "$temp_dir" &&
        "${temp_dir%/*}" == "$temp_parent" && ! -L "$temp_dir" &&
        "$(stat -c %d:%i -- "$temp_dir")" == "$temp_id" && ! -L "$temp_dir/img" ]]; then
    rm -f -- "$temp_dir/db.txt" "$temp_dir/empty.env" \
      "$temp_dir/index.html" "$temp_dir/capabilities.json" "$temp_dir/zh-tw-status.json"
    if [[ -d "$temp_dir/img" ]]; then
      rmdir -- "$temp_dir/img" || cleanup_failed=1
    fi
    rmdir -- "$temp_dir" || cleanup_failed=1
  else
    echo "Could not verify the Host smoke test directory. Preserving it." >&2
    cleanup_failed=1
  fi
  if (( status == 0 && cleanup_failed != 0 )); then
    status=1
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for kind in container network volume; do
  existing="$(resources "$kind")"
  [[ -z "$existing" ]]
done
existing="$(docker image ls "$image_tag" --quiet)"
[[ -z "$existing" ]]
image_owned=true

umask 077
openssl rand -hex 32 | tr -d '\n' > "$AH_DB_FILE"
# Docker mounts this file inside containers whose service users differ.
chmod 0644 "$AH_DB_FILE"
mkdir -m 2750 "$AH_IMAGES"
: > "$temp_dir/empty.env"
AH_ART_GID="$(stat -c %g -- "$AH_IMAGES")"
AH_JWT="$(openssl rand -hex 48)"
export AH_ART_GID AH_JWT

docker buildx build --platform "$AH_PLATFORM" --load --progress plain \
  --build-context "game-source=$repo" --build-arg "GAME=$WEB_SHA" \
  --label "io.arkhamhost.smoke-project=$project" --tag "$image_tag" "$app/native"
image_id="$(docker image inspect --format '{{.Id}}' "$image_tag")"
[[ "$image_id" =~ ^sha256:[0-9a-f]{64}$ ]]
echo "Host test project $project built $image_tag as $image_id"
[[ "$(docker image inspect --format "$labels" "$image_tag")" == "$GIT_SHA|$SCHEMA_REVISION" ]]

"${compose[@]}" pull db
compose_owned=true
"${compose[@]}" up -d --pull never --wait --wait-timeout 150 db
"${compose[@]}" up -d --pull never web
address="$("${compose[@]}" port web 3000)"
[[ "$address" =~ ^127\.0\.0\.1:[1-9][0-9]{0,4}$ ]]
url="http://$address"
curl --noproxy '*' -fsS --retry 60 --retry-delay 2 --retry-all-errors \
  --retry-max-time 125 --max-time 5 "$url/health" > /dev/null
curl --noproxy '*' -fsS --max-time 5 "$url/" -o "$temp_dir/index.html"
curl --noproxy '*' -fsS --max-time 5 "$url/api/v1/capabilities" -o "$temp_dir/capabilities.json"
curl --noproxy '*' -fsS --max-time 5 "$url/zh-tw-status.json" -o "$temp_dir/zh-tw-status.json"

python3 -B - "$temp_dir" "$SCHEMA_REVISION" <<'PY'
import json
from pathlib import Path
import sys

directory, schema = Path(sys.argv[1]), sys.argv[2]
if b"<html" not in (directory / "index.html").read_bytes().lower():
    raise SystemExit("Host did not serve an HTML page")
capabilities = json.loads((directory / "capabilities.json").read_bytes())
if capabilities["schemaRevision"] != schema:
    raise SystemExit("Host API schema does not match the published pair")
report = json.loads((directory / "zh-tw-status.json").read_bytes())
primary = report["primary"]
if (report["edition"] != "native-zh-tw-1"
        or not 0 < primary["cards"] == primary["names"] <= report["total"]
        or primary["absent"] != 0):
    raise SystemExit("Host Traditional Chinese frontend did not pass its coverage check")
PY

expected="$(grep -vE '^[[:space:]]*(%|#|$)' "$repo/migrations/sqitch.plan" | awk '{print $1}' | LC_ALL=C sort)"
actual="$("${compose[@]}" exec -T db psql -v ON_ERROR_STOP=1 -U arkham_pg_user \
    -d "$AH_DATABASE" -qtA -c 'SELECT name FROM arkham_schema_migrations ORDER BY name COLLATE "C"')"
diff -u <(printf '%s\n' "$expected") <(printf '%s\n' "$actual")
echo "Arkham Host startup passed for $GIT_SHA (schema $SCHEMA_REVISION)."
