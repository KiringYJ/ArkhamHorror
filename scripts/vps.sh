#!/usr/bin/env bash
# Run from a Linux checkout. Keep the VPS independent of desktop Host rooms.
set -euo pipefail
umask 077
die() { printf '%s\n' "$*" >&2; exit 1; }
cd "$(dirname "$0")/.."
app="$PWD/backend/arkham-host/app"
data="${ARKHAM_VPS_DATA:-$HOME/.local/share/arkham-vps}"
[[ "$data" == /* && "$data" != / && ! -L "$data" ]] || die "Choose a private absolute ARKHAM_VPS_DATA directory."
case "${1:-}" in
  init)
    [[ $# == 1 ]] || die "Usage: bash scripts/vps.sh init"
    mkdir -p -- "$(dirname "$data")"
    mkdir -- "$data" || die "Use a new data directory. Existing keys were not changed."
    openssl rand -hex 32 > "$data/postgres"
    # The parent is private. The secret mount must be readable by both container users.
    chmod 644 "$data/postgres"
    openssl rand -hex 48 > "$data/jwt"
    mkdir -p "$data/img"
    chmod 2750 "$data/img"
    openssl rand -hex 6 > "$data/project"
    echo "VPS data initialized. Keep this directory private and back it up."
    exit 0 ;;
  build|pull|up|stop|status|backup|bootstrap|promote|update) ;;
  *) die "Usage: bash scripts/vps.sh init|build|pull|up|stop|status|backup|bootstrap|promote|update" ;;
esac
[[ $# == 1 && -d "$data" && -O "$data" && $(stat -c %a "$data") == 700 ]] ||
  die "Run init first or check ownership and mode 0700 of ARKHAM_VPS_DATA."
for file in project jwt postgres; do
  [[ -f "$data/$file" && ! -L "$data/$file" ]] || die "Missing or invalid VPS configuration: $file"
done
project="ahvps$(<"$data/project")"
AH_JWT=$(<"$data/jwt")
[[ "$project" =~ ^ahvps[0-9a-f]{12}$ && "$AH_JWT" =~ ^[0-9a-f]{96}$ && $(<"$data/postgres") =~ ^[0-9a-f]{64}$ ]] ||
  die "Invalid VPS configuration. Recover the original keys before starting."
if [[ "$1" != status ]]; then
  exec 9>"$data/operation.lock"
  flock -n 9 || die "Another VPS operation is running."
fi
if [[ "$1" == update ]]; then
  source scripts/vps-update.sh
  select_release
else
  revision=$(git rev-parse --verify --end-of-options "${ARKHAM_VPS_REF:-HEAD}")
fi
schema=$(git show "$revision":backend/arkham-api/library/Base/Api/Types/Capabilities.hs | sed -n 's/.*schemaRevision = "\([^"]*\)".*/\1/p')
[[ "$schema" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Cannot identify the API schema."
AH_WEB="arkham-vps-web:$project-$revision"
AH_MIGRATE="arkham-vps-migrate:$project-$revision"
export AH_PLATFORM=linux/amd64
if [[ $(uname -m) == aarch64 ]]; then
  AH_PLATFORM=linux/arm64
fi
if [[ "$AH_PLATFORM" != linux/arm64 && ( "$1" == pull || "$1" == update ) ]]; then
  die "Published VPS releases require ARM64. Use build on x86-64."
fi
# A release uses immutable commit tags. A source build never overwrites registry tags.
if [[ "$1" == pull || "$1" == update || ( "$1" != build && -f "$data/source" && $(<"$data/source") == release ) ]]; then
  AH_WEB="ghcr.io/kiringyj/arkham-horror:sha-$revision"
  AH_MIGRATE="ghcr.io/kiringyj/arkham-horror:migrate-sha-$revision"
fi
verify_pair() {
  local image
  [[ "$(printf '%s\n' 0.1.68 "$schema" | sort -V | head -1)" == 0.1.68 ]] ||
    die "Use a release with invitation-only registration support."
  for image in "$AH_WEB" "$AH_MIGRATE"; do
    [[ "$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}|{{index .Config.Labels "io.arkhamhorror.schemaRevision"}}' "$image")" == "$revision|$schema" ]] ||
      die "Image revision or schema mismatch. Build or pull a matching pair."
  done
}
build_image() {
  local -a options=()
  if [[ "$AH_PLATFORM" == linux/arm64 ]]; then
    options+=(--build-arg ARKHAM_BUILD_JOBS=2)
  fi
  git archive "$revision" | docker buildx build --load --platform "$AH_PLATFORM" "${options[@]}" \
    --label "org.opencontainers.image.revision=$revision" \
    --label "io.arkhamhorror.schemaRevision=$schema" \
    --label "io.arkhamhost.project=$project" --file "$1" --tag "$2" -
}
build_pair() {
  build_image infra/migrate.Dockerfile "$AH_MIGRATE"
  build_image Dockerfile "$AH_WEB"
}
pull_pair() {
  local -a options=()
  local socket
  if [[ -n ${AH_PULL_CONFIG:-} ]]; then
    socket=$(docker context inspect --format '{{.Endpoints.docker.Host}}')
    [[ "$socket" == unix://* ]] || die "Expected a local Docker socket."
    options=(--config "$AH_PULL_CONFIG" --host "$socket")
  fi
  docker "${options[@]}" pull --platform "$AH_PLATFORM" "$AH_MIGRATE"
  docker "${options[@]}" pull --platform "$AH_PLATFORM" "$AH_WEB"
}
case "$1" in
  build)
    build_pair
    verify_pair
    echo local > "$data/source"
    exit 0 ;;
  pull)
    pull_pair
    verify_pair
    echo release > "$data/source"
    exit 0 ;;
esac
export AH_WEB AH_MIGRATE AH_JWT
export AH_PORT="${ARKHAM_VPS_PORT:-3000}" AH_DATABASE=arkham-horror-backend
export AH_DB_FILE="$data/postgres" AH_IMAGES="$data/img" AH_ASSET_MODE=online
[[ "$AH_PORT" =~ ^[1-9][0-9]{0,4}$ && "$AH_PORT" -le 65535 ]] || die "Invalid ARKHAM_VPS_PORT."
AH_ART_GID=$(stat -c %g "$AH_IMAGES")
if [[ $(docker context show) == rootless ]]; then AH_ART_GID=0; fi
export AH_ART_GID
compose() {
  docker compose --env-file /dev/null -p "$project" -f "$app/compose.yaml" \
    -f "$app/live.yaml" -f "$PWD/infra/vps/compose.yaml" "$@"
}
sql() {
  compose exec -T db psql -X -qAt -v ON_ERROR_STOP=1 -U arkham_pg_user -d "$AH_DATABASE" "$@"
}
case "$1" in
  status) compose ps --all ;;
  stop) compose stop --timeout 45 ;;
  bootstrap)
    # Only the VPS operator can create this first link. Never promote the first visitor.
    [[ $(sql -c 'SELECT EXISTS (SELECT FROM users)') == f ]] ||
      die "Bootstrap is only available before the first account."
    code=$(openssl rand -hex 32)
    digest=$(printf %s "$code" | sha256sum)
    created=$(sql -v digest="${digest%% *}" <<'SQL'
BEGIN;
LOCK TABLE registration_invitations, users IN EXCLUSIVE MODE NOWAIT;
DELETE FROM registration_invitations WHERE NOT EXISTS (SELECT FROM users);
INSERT INTO registration_invitations(code_digest, expires_at)
SELECT :'digest', CURRENT_TIMESTAMP + INTERVAL '15 minutes'
WHERE NOT EXISTS (SELECT FROM users) RETURNING 1;
COMMIT;
SQL
    )
    [[ "$created" == 1 ]] || die "Bootstrap is only available before the first account."
    printf 'Private first registration path (15 minutes): /#/sign-up?invite=%s\n' "$code" ;;
  promote)
    read -r -p 'Email of the sole account to make administrator: ' email
    [[ -n "$email" ]] || die "Email is required."
    updated=$(sql -v email="$email" <<'SQL'
BEGIN;
LOCK TABLE users IN EXCLUSIVE MODE;
UPDATE users SET admin = TRUE
WHERE email = :'email' AND NOT admin AND (SELECT count(*) FROM users) = 1
RETURNING 1;
COMMIT;
SQL
    )
    [[ "$updated" == 1 ]] || die "Expected a single non-admin account with that exact email."
    echo 'Administrator enabled. Sign in again.' ;;
  backup|update)
    if [[ "$1" == update ]]; then prepare_update; fi
    part=$(mktemp "$data/backup-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX.partial")
    trap 'rm -f -- "$part"' EXIT
    compose exec -T db pg_dump -Fc -U arkham_pg_user "$AH_DATABASE" > "$part"
    compose exec -T db pg_restore --file=/dev/null < "$part"
    dump="${part%.partial}.dump"
    mv -n -- "$part" "$dump"
    [[ ! -e "$part" ]] || die "Backup already exists."
    trap - EXIT
    printf 'Verified backup: %s\n' "$dump"
    [[ "$1" == update ]] || exit 0
    apply_update
    ;&
  up)
    if [[ "$1" == up ]]; then
      verify_pair
      compose up -d --no-build --pull missing
    fi
    for attempt in {1..60}; do
      if curl --noproxy '*' -fsS --max-time 3 "http://127.0.0.1:$AH_PORT/health" >/dev/null 2>&1 &&
         curl --noproxy '*' -fsS --max-time 3 "http://127.0.0.1:$AH_PORT/api/v1/capabilities" |
           grep -F "\"schemaRevision\":\"$schema\"" >/dev/null; then
        if [[ "$1" == update ]]; then
          [[ "$(running_revision)" == "$revision" ]] || die "Unexpected web revision."
          unlink "$data/update.pending"
          trap - EXIT
        fi
        echo "Game ready at http://127.0.0.1:$AH_PORT (schema $schema)"
        exit 0
      fi
      sleep 2
    done
    die "Game health or schema check failed. Inspect the VPS service status." ;;
esac
