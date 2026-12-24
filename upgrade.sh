#!/usr/bin/env bash
#
# Arkham Horror LCG — in-place upgrader (companion to install.sh)
#
# Usage:
#   # Docker self-host (the install.sh layout) — from anywhere:
#   curl -fsSL https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/zh-tw-windows-v1.2.1/upgrade.sh | bash
#   # ...or from inside the install dir / a git checkout:
#   ./upgrade.sh
#
# What this does (auto-detected per install type):
#   * git checkout   — git pull --ff-only, migrate, (optional) image sync
#   * docker install — refresh control files, docker compose pull, migrate,
#                      recreate web, re-sync local images if present
#
# Migrations are applied by the compose `migrate` one-shot service (see
# migrate.sh / docker-compose.yml), so `docker compose up` self-migrates too;
# this script just invokes it so the upgrade is deterministic.
#
# This script keeps itself up to date: a docker install re-fetches upgrade.sh
# and re-execs if it changed, and a git checkout re-execs if the pull rewrote
# it. Set ARKHAM_SKIP_SELF_UPDATE=1 to disable.
#
set -euo pipefail

REPO_RAW="https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/${ARKHAM_SOURCE_REF:-zh-tw-windows-v1.2.1}"
INSTALL_DIR="${ARKHAM_INSTALL_DIR:-arkham-horror}"

info() { printf '\033[0;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[0;33mWARN: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[0;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# ── Locate ourselves (before any cd, so a relative $0 still resolves) ────────
#
# Empty when piped from curl (`curl … | bash`). The install directory can still
# contain a persisted copy to update.
SELF="${BASH_SOURCE[0]:-}"
if [ -n "$SELF" ] && [ -f "$SELF" ]; then
  SELF="$(cd "$(dirname "$SELF")" && pwd)/$(basename "$SELF")"
else
  SELF=""
fi

# ── Detect install type ─────────────────────────────────────────────────────

MODE=""
if [ "${ARKHAM_INSTALL_BOOTSTRAP:-0}" = "1" ]; then
  MODE="docker"
elif [ -f docker-compose.yml ] && [ ! -f Dockerfile ]; then
  MODE="docker"
elif repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -f "$repo_root/upgrade.sh" ] && [ -f "$repo_root/Dockerfile" ]; then
  cd "$repo_root"
  MODE="git"
elif [ -f docker-compose.yml ]; then
  MODE="docker"
elif [ -f "$INSTALL_DIR/docker-compose.yml" ]; then
  cd "$INSTALL_DIR"
  MODE="docker"
else
  die "Nothing to upgrade here. Run from a git checkout or the install dir (or set ARKHAM_INSTALL_DIR)."
fi
info "Detected install type: $MODE  (in $(pwd))"

# ── Self-update ─────────────────────────────────────────────────────────────
#
# install.sh drops a copy of this script into the install dir, so a docker
# install can be running an arbitrarily old upgrade.sh. Re-fetch it, and if it
# differs, swap it in and re-exec so the rest of the upgrade runs on new logic.
#
# Skipped in git checkouts, where `git pull` owns the file.
# Set ARKHAM_SKIP_SELF_UPDATE=1 to opt out; ARKHAM_UPGRADE_REEXEC guards against
# an update loop if the fetched copy never compares equal.

reexec_self() {
  export ARKHAM_UPGRADE_REEXEC=1
  exec bash "$SELF" "$@"
}

self_update() {
  [ -n "$SELF" ]                  || return 0
  command -v curl >/dev/null 2>&1 || return 0
  if [ "${ARKHAM_SKIP_SELF_UPDATE:-0}" = "1" ] || [ "${ARKHAM_UPGRADE_REEXEC:-0}" = "1" ]; then
    return 0
  fi

  info "Checking for a newer upgrade.sh..."

  # Staged alongside $SELF so the swap is an atomic same-filesystem rename: the
  # running bash keeps reading the old inode, which is what makes this safe to
  # do to a script that is currently executing.
  local staged
  staged="$(mktemp "$SELF.XXXXXX" 2>/dev/null)" || return 0

  if ! curl -fsSL "$REPO_RAW/upgrade.sh" -o "$staged" || [ ! -s "$staged" ]; then
    rm -f "$staged"
    warn "Couldn't fetch the latest upgrade.sh — continuing with this copy."
    return 0
  fi

  # Guard against a truncated/HTML response replacing a working script.
  if ! head -n1 "$staged" | grep -q '^#!.*sh' || ! bash -n "$staged"; then
    rm -f "$staged"
    warn "Fetched upgrade.sh doesn't look like a shell script — continuing with this copy."
    return 0
  fi

  if cmp -s "$staged" "$SELF"; then
    rm -f "$staged"
    return 0
  fi

  chmod +x "$staged"
  mv -f "$staged" "$SELF" || { rm -f "$staged"; warn "Couldn't replace $SELF — continuing with this copy."; return 0; }
  info "Updated upgrade.sh — restarting with the new version..."
  reexec_self "$@"
}

if [ "$MODE" = "docker" ]; then
  if [ -z "$SELF" ] && [ -f upgrade.sh ]; then
    SELF="$(pwd)/upgrade.sh"
  fi
  self_update "$@"
fi

# ── Postgres password secret ────────────────────────────────────────────────
#
# docker-compose.yml mounts config/postgres_password.txt as a secret, which in
# non-swarm compose is a plain bind mount. When the source path is missing,
# dockerd materialises it — as an empty DIRECTORY — and Postgres then starts
# with no usable password. install.sh generates the file, but a git checkout
# never has it (gitignored) and neither does a hand-made install dir, so
# upgrade.sh has to guarantee it before touching compose.

ensure_password_file() {
  local f=config/postgres_password.txt
  mkdir -p config
  if [ -d "$f" ]; then
    rmdir "$f" 2>/dev/null || die "$f is a non-empty directory (Docker created it) — remove it and re-run."
    warn "$f existed as a directory (Docker created it for the missing secret) — removed."
  fi
  [ -s "$f" ] && return 0
  # Compose bind-mounts the file for two different container users. Protect
  # the parent on the host and allow both services to read the mount.
  chmod 700 config
  info "Generating Postgres password ($f)..."
  # hex, not base64: +/= break DATABASE_URL
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 32 > "$f"
  else
    head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$f"
    echo "" >> "$f"
  fi
  chmod 644 "$f"
  if [ "${ARKHAM_INSTALL_BOOTSTRAP:-0}" != "1" ]; then
    warn "If the database is already initialized, restore its original password before upgrading."
  fi
}

if command -v docker >/dev/null 2>&1; then ensure_password_file; fi

# ── Migrations: delegate to the compose one-shot `migrate` service ──────────

apply_migrations() {
  if command -v docker >/dev/null 2>&1 && docker compose config --services 2>/dev/null | grep -qx migrate; then
    info "Applying migrations (compose migrate service)..."
    # -T + </dev/null: this script is usually run via `curl … | bash`, where stdin
    # is the pipe — `compose run` would otherwise fail with "the input device is
    # not a TTY" (and could swallow the rest of the piped script).
    docker compose build migrate
    docker compose run --pull never --rm -T migrate </dev/null
  else
    warn "No docker compose 'migrate' service here — apply migrations manually (sqitch/psql)."
  fi
}

verify_release_images() {
  local images web migrate web_labels migrate_labels
  local labels='{{index .Config.Labels "org.opencontainers.image.revision"}}|{{index .Config.Labels "io.arkhamhorror.schemaRevision"}}'
  images="$("$@" config --images web migrate)"
  web="$(grep -E '^ghcr\.io/kiringyj/arkham-horror:' <<< "$images" | grep -v ':migrate-')" ||
    die "Could not resolve the game image from Docker Compose."
  migrate="$(grep -E '^ghcr\.io/kiringyj/arkham-horror:migrate-' <<< "$images")" ||
    die "Could not resolve the migration image from Docker Compose."
  web_labels="$(docker image inspect --format "$labels" "$web")"
  migrate_labels="$(docker image inspect --format "$labels" "$migrate")"
  if ! [[ "$web_labels" =~ ^[[:xdigit:]]{40}\|[0-9]+\.[0-9]+\.[0-9]+$ ]] || [ "$web_labels" != "$migrate_labels" ]; then
    die "The game and migration images must carry the same Git revision and schema version. Retry after publication completes."
  fi
  local revision="${web_labels%%|*}"
  if [[ "${ARKHAM_SOURCE_REF:-}" =~ ^[0-9a-f]{40}$ && "$ARKHAM_SOURCE_REF" != "$revision" ]]; then
    die "The downloaded images do not match the pinned source commit."
  fi
  if [[ "$web" =~ :sha-([0-9a-f]{40})$ && "${BASH_REMATCH[1]}" != "$revision" ]]; then
    die "The image tag does not match the embedded commit."
  fi
}

# ── Image re-sync (only if local images are already present) ────────────────

resync_images() {
  local img_dir="frontend/public/img"
  [ -n "$(ls -A "$img_dir" 2>/dev/null)" ] || { info "No local images — serving from CDN, nothing to sync."; return 0; }

  # Pick a fetch target matching what's already on disk, override with env.
  local target="${ARKHAM_IMAGE_TARGET:-}"
  if [ -z "$target" ]; then
    local langs=() l
    for l in es fr ita ko zh; do [ -d "$img_dir/arkham/$l" ] && langs+=("$l"); done
    case "${#langs[@]}" in
      0) target="en" ;;
      1) target="en+${langs[0]}" ;;
      *) target="all" ;;   # multiple translations on disk → only "all" covers them
    esac
  fi

  info "Re-syncing local images (target: $target)..."
  if [ "$MODE" = "docker" ]; then
    "$@" --profile fetch-images run --rm -T fetch-images "$target" </dev/null
  elif [ -x scripts/fetch-assets.sh ] && command -v aws >/dev/null 2>&1; then
    ./scripts/fetch-assets.sh "$target"
  else
    warn "Local images present but no aws CLI — run: make fetch-images-docker (or scripts/fetch-assets.sh $target)"
  fi
}

# ── Drive the upgrade ───────────────────────────────────────────────────────

if [ "$MODE" = "git" ]; then
  info "Pulling latest source (git pull --ff-only)..."
  self_before=""
  [ -n "$SELF" ] && self_before="$(cksum < "$SELF")"
  git pull --ff-only || die "git pull failed (uncommitted changes or diverged branch). Resolve, then re-run."

  # The pull may have rewritten this very script. bash reads a script from disk
  # incrementally, so continuing here can execute garbage — re-exec instead.
  if [ -n "$SELF" ] && [ -f "$SELF" ] && [ "${ARKHAM_UPGRADE_REEXEC:-0}" != "1" ] \
     && [ "$(cksum < "$SELF")" != "$self_before" ]; then
    info "upgrade.sh changed in that pull — restarting with the new version..."
    reexec_self "$@"
  fi

  apply_migrations
  resync_images
  echo ""
  info "Source updated. Rebuild to pick up changes:"
  echo "  backend:  cd backend && make api.watch        # (you build; engine errors report back)"
  echo "  frontend: cd frontend && npm install && npm run build"
  echo "  or, if you run via Docker: docker compose build && docker compose up -d"
else
  command -v docker >/dev/null 2>&1 || die "Docker is not installed."
  docker info >/dev/null 2>&1      || die "Docker daemon is not running."

  info "Refreshing control files from GitHub..."
  mkdir -p scripts frontend/public/img
  staged_compose="$(mktemp "$PWD/.arkham-compose.XXXXXX")"
  staged_assets=""
  trap 'rm -f -- "$staged_compose"; if [ -n "$staged_assets" ]; then rm -f -- "$staged_assets"; fi' EXIT
  staged_assets="$(mktemp "$PWD/scripts/.arkham-fetch-assets.XXXXXX")"
  curl -fsSL "$REPO_RAW/docker-compose.yml" -o "$staged_compose"
  curl -fsSL "$REPO_RAW/scripts/fetch-assets.sh" -o "$staged_assets"
  chmod +x "$staged_assets"

  info "Pulling game and migration images..."
  # Resolve install-relative paths and the image pair from the staged Compose file.
  compose=(docker compose --project-directory "$PWD" -f "$staged_compose")
  "${compose[@]}" pull db web migrate
  verify_release_images "${compose[@]}"

  if [ -f docker-compose.yml ] && ! cmp -s docker-compose.yml "$staged_compose"; then
    cp docker-compose.yml docker-compose.yml.bak
    warn "docker-compose.yml changed. Your previous version is saved as docker-compose.yml.bak."
  fi
  mv -f "$staged_compose" docker-compose.yml
  mv -f "$staged_assets" scripts/fetch-assets.sh

  info "Starting services and applying migrations..."
  compose=(docker compose --project-directory "$PWD" -f "$PWD/docker-compose.yml")
  "${compose[@]}" up -d --no-build --pull never

  # img is a live volume mount, so re-synced files are served without a restart.
  if [ "${ARKHAM_INSTALL_BOOTSTRAP:-0}" != "1" ]; then resync_images "${compose[@]}"; fi

  if [ "${ARKHAM_INSTALL_BOOTSTRAP:-0}" != "1" ]; then
    echo ""
    info "Upgrade complete — http://localhost:3000"
  fi
fi
