#!/usr/bin/env bash
set -euo pipefail

export REPO_ROOT
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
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
case "$*" in
  'info'|'compose pull db web migrate'|'compose up -d --no-build --pull never') ;;
  'compose config --images web migrate')
    tag="${ARKHAM_IMAGE_TAG:-zh-tw-windows-v1.2.1}"
    printf '%s\n' "postgres:14.6-alpine" "ghcr.io/kiringyj/arkham-horror:$tag" "ghcr.io/kiringyj/arkham-horror:migrate-$tag"
    ;;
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
grep -Fx 'download https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/zh-tw-windows-v1.2.1/upgrade.sh' "$COMMAND_LOG"
grep -F 'ghcr.io/kiringyj/arkham-horror:zh-tw-windows-v1.2.1' "$COMMAND_LOG"
grep -Fx 'docker compose up -d --no-build --pull never' "$COMMAND_LOG"
secret="$scratch/standalone/config/postgres_password.txt"
[ -s "$secret" ]
original_secret="$(cksum < "$secret")"

: > "$COMMAND_LOG"
(
  cd "$scratch/standalone"
  ARKHAM_SOURCE_REF=abc123 ARKHAM_IMAGE_TAG=sha-abc123 bash ./upgrade.sh
)
grep -Fx 'download https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/abc123/docker-compose.yml' "$COMMAND_LOG"
grep -F 'ghcr.io/kiringyj/arkham-horror:migrate-sha-abc123' "$COMMAND_LOG"
[ "$(cksum < "$secret")" = "$original_secret" ]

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
  if grep -Fq 'docker compose up' "$COMMAND_LOG"; then
    fail "The services started after a $mismatch mismatch."
  fi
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
(
  cd "$scratch/checkout/standalone"
  CHECKOUT_ROOT="$scratch/checkout" bash ./upgrade.sh
)
grep -Fx 'docker compose up -d --no-build --pull never' "$COMMAND_LOG"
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
