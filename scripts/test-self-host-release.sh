#!/usr/bin/env bash
set -euo pipefail

export REPO_ROOT
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
scratch_parent="$(cd -- "${TMPDIR:-/tmp}" && pwd -P)"
scratch="$(mktemp -d "$scratch_parent/arkham-release.XXXXXX")"
directory_identity() {
  stat -c '%d:%i' -- "$1" 2>/dev/null || stat -f '%d:%i' "$1"
}
scratch_identity="$(directory_identity "$scratch")"
cleanup() {
  if [[ "$scratch" == "$scratch_parent"/arkham-release.* && -d "$scratch" && ! -L "$scratch" ]] &&
    [ "$(cd -- "$scratch" && pwd -P)" = "$scratch" ] &&
    [ "$(directory_identity "$scratch")" = "$scratch_identity" ]; then
    rm -rf -- "$scratch"
  else
    printf 'Preserving test directory because its identity could not be verified: %s\n' "$scratch" >&2
  fi
}
trap cleanup EXIT
mkdir "$scratch/bin"
export PATH="$scratch/bin:$PATH"
export COMMAND_LOG="$scratch/commands"

cat > "$scratch/bin/curl" <<'SH'
#!/usr/bin/env bash
set -eu
printf 'download %s\n' "$2" >> "$COMMAND_LOG"
file="${2#https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/}"
file="${file#*/}"
if [[ "${FAIL_DOWNLOAD:-}" == "$file" ]]; then exit 22; fi
[ "$3" = "-o" ]
cp "$REPO_ROOT/$file" "$4"
SH

cat > "$scratch/bin/docker" <<'SH'
#!/usr/bin/env bash
set -eu
printf 'docker %s\n' "$*" >> "$COMMAND_LOG"
if [[ "${1:-}" == compose && "${2:-}" == --project-directory ]]; then
  [ "$3" = "$PWD" ] && [ "$4" = -f ] &&
    cmp -s "$REPO_ROOT/docker-compose.yml" "$5" ||
    { printf 'Docker Compose did not load the expected file from the install directory.\n' >&2; exit 2; }
  config_file="$5"
  shift 5
  case "$*" in
    'pull db web migrate')
      [[ "$config_file" == "$PWD"/.arkham-compose.* ]]
      exit 0
      ;;
    'config --images web migrate')
      [[ "$config_file" == "$PWD"/.arkham-compose.* ]]
      tag="${ARKHAM_IMAGE_TAG:-main}"
      printf '%s\n' "postgres:14.6-alpine" "ghcr.io/kiringyj/arkham-horror:$tag" "ghcr.io/kiringyj/arkham-horror:migrate-$tag"
      exit 0
      ;;
    'up -d --no-build --pull never'|'--profile fetch-images run --rm -T fetch-images en')
      [ "$config_file" = "$PWD/docker-compose.yml" ]
      exit 0
      ;;
  esac
  printf 'Unexpected Docker Compose invocation with explicit file: %s\n' "$*" >&2
  exit 2
fi
case "$*" in
  'info') ;;
  'compose config --services') printf '%s\n' db migrate web ;;
  'compose build migrate'|'compose run --pull never --rm -T migrate') ;;
  'image inspect --format '*)
    revision=0123456789012345678901234567890123456789
    schema=0.1.65
    if [[ "${5}" == *":migrate-"* ]]; then
      revision="${MIGRATE_REVISION:-$revision}"
      schema="${MIGRATE_SCHEMA:-$schema}"
    fi
    printf '%s|%s\n' "$revision" "$schema"
    ;;
  *) printf 'Unexpected Docker invocation: %s\n' "$*" >&2; exit 2 ;;
esac
SH

cat > "$scratch/bin/git" <<'SH'
#!/usr/bin/env bash
set -eu
case "$*" in
  'rev-parse --show-toplevel') [ -n "${CHECKOUT_ROOT:-}" ] && printf '%s\n' "$CHECKOUT_ROOT" ;;
  'pull --ff-only') printf 'git pull --ff-only\n' >> "$COMMAND_LOG" ;;
  *) exit 2 ;;
esac
SH
chmod +x "$scratch/bin/"*

fail() { printf '%s\n' "$*" >&2; exit 1; }

(
  cd "$scratch"
  ARKHAM_INSTALL_DIR=standalone bash "$REPO_ROOT/install.sh" </dev/null
)
for file in upgrade.sh docker-compose.yml scripts/fetch-assets.sh; do
  grep -Fx "download https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/main/$file" "$COMMAND_LOG"
done
grep -F 'ghcr.io/kiringyj/arkham-horror:main' "$COMMAND_LOG"
grep -F 'ghcr.io/kiringyj/arkham-horror:migrate-main' "$COMMAND_LOG"
grep -Fx "docker compose --project-directory $scratch/standalone -f $scratch/standalone/docker-compose.yml up -d --no-build --pull never" "$COMMAND_LOG"
secret="$scratch/standalone/config/postgres_password.txt"
[ -s "$secret" ]
original_secret="$(cksum < "$secret")"

# A fresh copy piped from main must replace an outdated installed script.
: > "$COMMAND_LOG"
printf '#!/bin/sh\nexit 1\n' > "$scratch/standalone/upgrade.sh"
(
  cd "$scratch/standalone"
  bash < "$REPO_ROOT/upgrade.sh"
)
cmp "$REPO_ROOT/upgrade.sh" "$scratch/standalone/upgrade.sh"
grep -Fx 'download https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/main/docker-compose.yml' "$COMMAND_LOG"
[ "$(cksum < "$secret")" = "$original_secret" ]

: > "$COMMAND_LOG"
(
  cd "$scratch/standalone"
  ARKHAM_SOURCE_REF=abc123 ARKHAM_IMAGE_TAG=sha-abc123 bash ./upgrade.sh
)
grep -Fx 'download https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/abc123/docker-compose.yml' "$COMMAND_LOG"
grep -F 'ghcr.io/kiringyj/arkham-horror:migrate-sha-abc123' "$COMMAND_LOG"
[ "$(cksum < "$secret")" = "$original_secret" ]

# Distinguish the current files from the downloaded replacements.
printf '\n# Existing local Compose settings\n' >> "$scratch/standalone/docker-compose.yml"
printf '\n# Existing local asset settings\n' >> "$scratch/standalone/scripts/fetch-assets.sh"
cp "$scratch/standalone/docker-compose.yml" "$scratch/original-compose.yml"
cp "$scratch/standalone/scripts/fetch-assets.sh" "$scratch/original-fetch-assets.sh"

for mismatch in revision schema source tag; do
  : > "$COMMAND_LOG"
  if (
    cd "$scratch/standalone"
    case "$mismatch" in
      revision) export MIGRATE_REVISION=9999999999999999999999999999999999999999 ;;
      schema) export MIGRATE_SCHEMA=0.1.66 ;;
      source) export ARKHAM_SOURCE_REF=9999999999999999999999999999999999999999 ;;
      tag) export ARKHAM_IMAGE_TAG=sha-9999999999999999999999999999999999999999 ;;
    esac
    bash ./upgrade.sh
  ); then
    fail "Upgrade with a mismatched $mismatch unexpectedly succeeded."
  fi
  if grep -Fq ' up -d --no-build --pull never' "$COMMAND_LOG"; then
    fail "The services started after a $mismatch mismatch."
  fi
  cmp -s "$scratch/original-compose.yml" "$scratch/standalone/docker-compose.yml" ||
    fail "The installed Compose file changed after a $mismatch mismatch."
  cmp -s "$scratch/original-fetch-assets.sh" "$scratch/standalone/scripts/fetch-assets.sh" ||
    fail "The installed asset script changed after a $mismatch mismatch."
  [ ! -e "$scratch/standalone/docker-compose.yml.bak" ] ||
    fail "A Compose backup was created after a $mismatch mismatch."
done

printf '\n# Preserved on download failure\n' >> "$scratch/standalone/docker-compose.yml"
if (
  cd "$scratch/standalone"
  FAIL_DOWNLOAD=scripts/fetch-assets.sh bash ./upgrade.sh
); then
  fail "Upgrade unexpectedly completed after a download failed."
fi
grep -Fx '# Preserved on download failure' "$scratch/standalone/docker-compose.yml"

: > "$COMMAND_LOG"
mkdir "$scratch/checkout"
cp "$REPO_ROOT/upgrade.sh" "$REPO_ROOT/Dockerfile" "$scratch/checkout/"
mv "$scratch/standalone" "$scratch/checkout/standalone"
standalone="$scratch/checkout/standalone"
# Existing translated artwork must not select a retired image target.
mkdir -p "$standalone/frontend/public/img/arkham/fr"
: > "$standalone/frontend/public/img/arkham/fr/local-artwork"
printf 'services: {}\n' > "$standalone/compose.override.yml"
(
  cd "$standalone"
  CHECKOUT_ROOT="$scratch/checkout" COMPOSE_FILE=compose.override.yml bash ./upgrade.sh
)
grep -Fx "docker compose --project-directory $standalone -f $standalone/docker-compose.yml up -d --no-build --pull never" "$COMMAND_LOG"
grep -Fx "docker compose --project-directory $standalone -f $standalone/docker-compose.yml --profile fetch-images run --rm -T fetch-images en" "$COMMAND_LOG"
cmp "$REPO_ROOT/docker-compose.yml" "$standalone/docker-compose.yml"
cmp "$REPO_ROOT/scripts/fetch-assets.sh" "$standalone/scripts/fetch-assets.sh"
if grep -q '^git pull ' "$COMMAND_LOG"; then
  fail "An installed copy inside a Git checkout upgraded that checkout."
fi

: > "$COMMAND_LOG"
(
  cd "$scratch/checkout"
  CHECKOUT_ROOT="$PWD" bash ./upgrade.sh
)
grep -Fx 'git pull --ff-only' "$COMMAND_LOG"
grep -Fx 'docker compose build migrate' "$COMMAND_LOG"
grep -Fx 'docker compose run --pull never --rm -T migrate' "$COMMAND_LOG"
if grep -q '^download ' "$COMMAND_LOG"; then
  fail "A Git upgrade downloaded standalone control files."
fi
