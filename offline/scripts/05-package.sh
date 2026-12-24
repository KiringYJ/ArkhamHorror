#!/usr/bin/env bash
# =============================================================================
# 05-package.sh - Package the offline distribution
# Architecture: Nginx (3000) → static frontend/dist/ files + /api proxy → backend (3002)
#       PostgreSQL (5433)
# Supports macOS / Linux / WSL
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/utils.sh"

init_paths

OS="$(detect_os)"
ARCH="$(detect_arch)"
PLATFORM="$(detect_platform)"

BACKEND_BIN="${DEPS_DIR}/arkham-api"
FRONTEND_SRC="${DEPS_DIR}/frontend"
SETUP_SQL="${PROJECT_ROOT}/setup.sql"
PG_BIN_DIR="${DEPS_DIR}/postgres/bin"
PG_LIB_DIR="${DEPS_DIR}/postgres/lib"
NGINX_BIN="${DEPS_DIR}/nginx/bin/nginx"

PKG_NAME="ArkhamHorror-${PLATFORM}"
PKG_DIR="${_DIST_DIR}/${PKG_NAME}"

# ═════════════════════════════════════════════════════════════════════════════
# Generate start.sh (launcher script) — supports macOS / Linux / WSL
# ═════════════════════════════════════════════════════════════════════════════

generate_launch_script() {
    substep "Generating start.sh ..."

    cat > "${PKG_DIR}/game/start.sh" << 'LAUNCHSCRIPT'
#!/usr/bin/env bash
set -euo pipefail

# ── Root check: PostgreSQL must not run as root ───────────────────────────────
if [ "$(id -u)" = "0" ]; then
    echo "[ARKHAM] Error: running as root is not allowed." >&2
    echo "         PostgreSQL refuses to run initdb/pg_ctl as root." >&2
    if grep -qi microsoft /proc/version 2>/dev/null; then
        echo "         Run ./Start-Host.ps1 --user NAME with a non-root WSL account." >&2
    else
        echo "         Please run as a regular user: bash start.sh" >&2
    fi
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DATA_DIR="$SCRIPT_DIR/data"
NGINX_PID="$DATA_DIR/nginx.pid"
NGINX_LOG_DIR="$DATA_DIR"
API_PID_FILE="$DATA_DIR/arkham-api.pid"
PG_LOG="$DATA_DIR/pg.log"

NGINX_PORT="${ARKHAM_PORT:-3000}"
API_PORT="${ARKHAM_API_PORT:-3002}"
PG_PORT="${ARKHAM_PG_PORT:-5433}"
PG_USER="arkham_user"
PG_DB="arkham-horror-backend"

# Runtime pgdata directory: keep it under the OS user data directory to avoid WSL/NTFS permission issues
# macOS: ~/Library/Application Support/ArkhamHorror/pgdata/
# Linux/WSL: ~/.local/share/ArkhamHorror/pgdata/
case "$(uname -s)" in
    Darwin) PGDATA_OS="$HOME/Library/Application Support/ArkhamHorror/pgdata" ;;
    Linux)  PGDATA_OS="$HOME/.local/share/ArkhamHorror/pgdata" ;;
esac
PGDATA_OS_PARENT="$(dirname "$PGDATA_OS")"
PGDATA_LOCAL="$DATA_DIR/pgdata"        # Legacy physical backup location from older builds
BACKUP_DIR="$SCRIPT_DIR/../backup"
PG_DUMP_FILE="$BACKUP_DIR/latest.dump"
PG_DUMP_PREV="$BACKUP_DIR/previous.dump"
PG_DUMP_TMP="$BACKUP_DIR/latest.dump.tmp"
PG_DUMP_PENDING="$BACKUP_DIR/pre-migration.pending.dump"
PG_DUMP_BEFORE="$BACKUP_DIR/pre-migration.dump"
PG_DUMP_LOG="$DATA_DIR/pg_dump.log"
PG_RESTORE_LOG="$DATA_DIR/pg_restore.log"
VERSION_FILE="$PGDATA_OS_PARENT/pgdata_version"
VERSION_FILE_LOCAL="$DATA_DIR/pgdata_version"
PG_DATA="$PGDATA_OS"                    # Actual pgdata path used at runtime
START_LOCK_DIR="$PGDATA_OS_PARENT/start.lock"
START_LOCK_PID="$START_LOCK_DIR/pid"
START_LOCK_TS="$START_LOCK_DIR/timestamp"

# Unix domain socket directory:
# - macOS: distribution paths can be long; a Unix socket path longer than 103 bytes can make PostgreSQL fail to start
# - WSL/NTFS (DrvFS): Unix sockets are not supported, so the socket must live on the native Linux filesystem
# Detection rule: paths starting with /mnt/ are usually Windows drive mounts (DrvFS)
if [ "$(uname -s)" = "Darwin" ]; then
    PG_SOCKET_DIR="/tmp/arkham-pg-${PG_PORT}"
    mkdir -p "$PG_SOCKET_DIR" 2>/dev/null || PG_SOCKET_DIR="/tmp"
elif [[ "$DATA_DIR" == /mnt/* ]] && grep -qi microsoft /proc/version 2>/dev/null; then
    PG_SOCKET_DIR="/tmp/arkham-pg-${PG_PORT}"
    mkdir -p "$PG_SOCKET_DIR" 2>/dev/null || PG_SOCKET_DIR="/tmp"
else
    PG_SOCKET_DIR="$DATA_DIR"
fi

GREEN=$'\033[0;32m'
YELLOW=$'\033[0;33m'
RED=$'\033[0;31m'
CYAN=$'\033[0;36m'
MAGENTA=$'\033[0;35m'
BOLD=$'\033[1m'
RESET=$'\033[0m'

info()  { printf '%s[ARKHAM]%s %s\n' "$GREEN" "$RESET" "$*"; }
warn()  { printf '%s[ARKHAM]%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
die() {
    local code="$1" msg="$2" log="${3:-}"
    printf '%s[ARKHAM]%s [Error Code %s] %s\n' "$RED" "$RESET" "$code" "$msg" >&2
    if [ -n "$log" ] && [ -f "$log" ] && [ -s "$log" ]; then
        warn "Last 20 log lines:"
        tail -20 "$log" 2>/dev/null | while IFS= read -r line; do
            echo "  $line" >&2
        done
        echo "Full log: $log" >&2
    fi
    exit "$code"
}

# Open a URL in the default browser (cross-platform, silently ignore failures)
open_browser() {
    [ "$NO_BROWSER" = 0 ] || return 0
    warn_localhost_fallback_if_needed
    local url
    url="$(get_browser_url)"
    if grep -qi microsoft /proc/version 2>/dev/null; then
        # /init consumes the executable path. Supply argv[0] before the URL.
        /init /mnt/c/Windows/explorer.exe explorer.exe "$url" >/dev/null 2>&1 || warn "Open $url in your browser."
    elif [ "$(uname -s)" = "Darwin" ]; then
        open "$url" >/dev/null 2>&1 || true
    elif command -v xdg-open >/dev/null 2>&1; then
        xdg-open "$url" >/dev/null 2>&1 || true
    fi
}

get_primary_url() {
    echo "http://localhost:${NGINX_PORT}"
}

get_local_ipv4() {
    local candidate=""
    case "$(uname -s)" in
        Darwin)
            local iface=""
            iface="$(route -n get default 2>/dev/null | awk '/interface: / { print $2; exit }')"
            if [ -n "$iface" ] && command -v ipconfig >/dev/null 2>&1; then
                candidate="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
            fi
            if [ -z "$candidate" ] && command -v ifconfig >/dev/null 2>&1; then
                candidate="$(ifconfig 2>/dev/null | awk '
                    /^[a-z0-9]/ { iface=$1; sub(":", "", iface) }
                    /inet / && $2 != "127.0.0.1" {
                        if (iface !~ /^(lo|utun|awdl|llw|bridge)/) { print $2; exit }
                    }')"
            fi
            ;;
        Linux)
            if grep -qi microsoft /proc/version 2>/dev/null; then
                candidate="$(hostname -I 2>/dev/null | awk '{ for (i = 1; i <= NF; i++) if ($i !~ /^127\./) { print $i; exit } }')"
            elif command -v ip >/dev/null 2>&1; then
                candidate="$(ip -4 route get 1 2>/dev/null | awk '{ for (i = 1; i <= NF; i++) if ($i == "src") { print $(i + 1); exit } }')"
            fi
            if [ -z "$candidate" ]; then
                candidate="$(hostname -I 2>/dev/null | awk '{ for (i = 1; i <= NF; i++) if ($i !~ /^127\./) { print $i; exit } }')"
            fi
            ;;
    esac
    printf '%s\n' "$candidate"
}

get_fallback_url() {
    local ip=""
    ip="$(get_local_ipv4)"
    [ -n "$ip" ] || return 1
    printf 'http://%s:%s\n' "$ip" "$NGINX_PORT"
}

is_wsl() {
    grep -qi microsoft /proc/version 2>/dev/null
}

can_host_reach_localhost() {
    # Test whether the host browser can reach localhost:<NGINX_PORT>.
    # On WSL, use /init to call Windows-side curl.exe — this tests the actual
    # WSL2 localhost forwarding path from the Windows network stack.
    # /init bypasses binfmt_misc interop (which is often missing for non-default
    # users) and correctly propagates exit codes.
    # curl.exe is guaranteed present on Windows 10 1803+; WSL2 requires 1903+.
    if is_wsl; then
        /init /mnt/c/Windows/System32/curl.exe curl.exe -sI --max-time 3 \
            "http://localhost:${NGINX_PORT}" >/dev/null 2>&1 && return 0 || return 1
    fi
    return 0
}

get_browser_url() {
    if can_host_reach_localhost; then
        get_primary_url
    else
        local fallback
        fallback="$(get_fallback_url || true)"
        if [ -n "$fallback" ]; then
            printf '%s\n' "$fallback"
        else
            get_primary_url
        fi
    fi
}

print_access_urls() {
    local primary fallback
    primary="$(get_primary_url)"
    printf '  %-14s %s%s%s\n' "URL" "$GREEN" "$primary" "$RESET"
    fallback="$(get_fallback_url || true)"
    if [ -n "$fallback" ] && [ "$fallback" != "$primary" ]; then
        printf '  %-14s %s%s%s\n' "Fallback URL" "$GREEN" "$fallback" "$RESET"
    fi
}

warn_localhost_fallback_if_needed() {
    can_host_reach_localhost && return 0
    local fallback
    fallback="$(get_fallback_url || true)"
    [ -n "$fallback" ] || return 0
    warn "localhost:${NGINX_PORT} is not reachable from this host; opening fallback URL instead: ${fallback}"
}

# If startup exits abnormally, automatically clean up all started services
_CLEANUP_ON_EXIT=0
_STARTUP_SUCCEEDED=0
_cleanup_on_exit() {
    if [ "$_CLEANUP_ON_EXIT" = "1" ]; then
        _CLEANUP_ON_EXIT=0          # Prevent re-triggering if do_stop itself fails
        warn "Startup did not finish; cleaning up any started services ..."
        (do_stop startup-failed) 2>/dev/null || true
    fi
    release_start_lock
}
trap '_cleanup_on_exit' EXIT

pg_bin()  { echo "$SCRIPT_DIR/pgsql/bin"; }
pg_ctl()  { "$(pg_bin)/pg_ctl" "$@"; }
pg_ready(){ { "$(pg_bin)/pg_isready" -h 127.0.0.1 -p "$PG_PORT" -q; } 2>/dev/null; }
psql_cmd(){ "$(pg_bin)/psql" -w -h 127.0.0.1 -p "$PG_PORT" -U "$PG_USER" "$@"; }
pg_dump_cmd(){ "$(pg_bin)/pg_dump" -w -h 127.0.0.1 -p "$PG_PORT" -U "$PG_USER" "$@"; }
pg_restore_cmd(){ "$(pg_bin)/pg_restore" -w -h 127.0.0.1 -p "$PG_PORT" -U "$PG_USER" "$@"; }

# On WSL/NTFS (DrvFS), mkdir can fail because of timing issues, so retry
ensure_dir() {
    local target="$1" i=0
    while [ ! -d "$target" ] && [ $i -lt 5 ]; do
        mkdir -p "$target" 2>&1 || true
        [ -d "$target" ] && return 0
        i=$((i + 1))
        warn "Failed to create directory $target (retry $i/5) ..."
        sleep 1
    done
    [ -d "$target" ] || die 1008 "Unable to create directory: $target"
}

configure_runtime_env() {
    export PATH="$SCRIPT_DIR/bin:$(pg_bin):$PATH"
    case "$(uname -s)" in
        Linux)  export LD_LIBRARY_PATH="$SCRIPT_DIR/lib:$SCRIPT_DIR/pgsql/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
        Darwin) export DYLD_LIBRARY_PATH="$SCRIPT_DIR/lib:$SCRIPT_DIR/pgsql/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" ;;
    esac

    # Fix library symlinks: Windows extraction (zip/tar) often destroys symlinks,
    # turning them into copies or broken files. Recreate the expected versioned symlinks.
    _fix_lib_symlinks "$SCRIPT_DIR/pgsql/lib"
    _fix_lib_symlinks "$SCRIPT_DIR/lib"
}

close_terminal_window_if_needed() {
    if [ "$(uname -s)" = "Darwin" ]; then
        ( sleep 0.5; osascript -e "tell application \"Terminal\" to close front window" 2>/dev/null ) &
        disown 2>/dev/null
    fi
}

_START_LOCK_HELD=0
_STARTED_BY_OTHER=0

release_start_lock() {
    if [ "$_START_LOCK_HELD" = "1" ]; then
        rm -rf "$START_LOCK_DIR" 2>/dev/null || true
        _START_LOCK_HELD=0
    fi
}

acquire_start_lock() {
    if mkdir "$START_LOCK_DIR" 2>/dev/null; then
        echo "$$" > "$START_LOCK_PID"
        date +%s > "$START_LOCK_TS"
        _START_LOCK_HELD=1
        return 0
    fi

    local lock_pid=""
    lock_pid="$(cat "$START_LOCK_PID" 2>/dev/null || echo "")"
    if [ -n "$lock_pid" ] && kill -0 "$lock_pid" 2>/dev/null; then
        return 1
    fi

    warn "Detected a stale startup lock; removing it ..."
    rm -rf "$START_LOCK_DIR" 2>/dev/null || true
    if mkdir "$START_LOCK_DIR" 2>/dev/null; then
        echo "$$" > "$START_LOCK_PID"
        date +%s > "$START_LOCK_TS"
        _START_LOCK_HELD=1
        return 0
    fi
    return 1
}

wait_for_existing_startup() {
    local waited=0
    warn "Another startup is already in progress; waiting for it to finish ..."
    while [ -d "$START_LOCK_DIR" ] && [ "$waited" -lt 90 ]; do
        if is_all_services_running; then
            _STARTED_BY_OTHER=1
            info "Another launcher finished startup successfully."
            return 0
        fi
        waited=$((waited + 1))
        sleep 1
    done

    if is_all_services_running; then
        _STARTED_BY_OTHER=1
        info "Services became healthy while waiting."
        return 0
    fi

    return 1
}

cluster_is_valid() {
    local cluster_dir="$1"
    [ -d "$cluster_dir" ] || return 1
    [ -f "$cluster_dir/PG_VERSION" ] || return 1
    [ -f "$cluster_dir/global/pg_control" ] || return 1
    [ -d "$cluster_dir/base" ] || return 1
    [ -d "$cluster_dir/pg_wal" ] || return 1
    [ -f "$cluster_dir/postgresql.conf" ] || return 1
    [ -f "$cluster_dir/pg_hba.conf" ] || return 1
}

dump_file_is_valid() {
    local dump_file="$1"
    [ -s "$dump_file" ] || return 1
    pg_restore_cmd --file=/dev/null "$dump_file" 2>/dev/null
}

database_exists() {
    psql_cmd -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$PG_DB'" 2>/dev/null | grep -q 1
}

cleanup_invalid_cluster() {
    local cluster_dir="$1"
    [ -e "$cluster_dir" ] || return 0
    warn "Removing invalid PostgreSQL cluster: $cluster_dir"
    rm -rf "$cluster_dir" 2>/dev/null || die 2008 "Failed to remove invalid PostgreSQL cluster"
}

backup_database_dump() {
    [ -d "$PG_DATA" ] || return 0
    pg_ready || return 0
    database_exists || return 0

    ensure_dir "$BACKUP_DIR"
    rm -f "$PG_DUMP_TMP" 2>/dev/null || true

    info "Exporting database backup ..."
    if ! pg_dump_cmd -d "$PG_DB" -Fc -f "$PG_DUMP_TMP" > "$PG_DUMP_LOG" 2>&1; then
        warn "[4006] Logical backup failed during pg_dump"
        return 1
    fi
    if ! dump_file_is_valid "$PG_DUMP_TMP"; then
        warn "[4006] Logical backup validation failed"
        rm -f "$PG_DUMP_TMP" 2>/dev/null || true
        return 1
    fi

    rm -f "$PG_DUMP_PREV" 2>/dev/null || true
    [ -f "$PG_DUMP_FILE" ] && mv "$PG_DUMP_FILE" "$PG_DUMP_PREV" 2>/dev/null || true
    mv "$PG_DUMP_TMP" "$PG_DUMP_FILE" || {
        warn "[4006] Failed to publish logical backup"
        rm -f "$PG_DUMP_TMP" 2>/dev/null || true
        return 1
    }

    date +%s > "$VERSION_FILE"
    date +%s > "$VERSION_FILE_LOCAL"
    rm -f "$PG_DUMP_BEFORE" || warn "Could not remove the superseded pre-migration backup"
    info "Database backup written to $PG_DUMP_FILE"
}

archive_pending_migration_backup() {
    [ -e "$PG_DUMP_PENDING" ] || [ -L "$PG_DUMP_PENDING" ] || return 0
    if [ -L "$PG_DUMP_PENDING" ] || [ ! -f "$PG_DUMP_PENDING" ] || ! dump_file_is_valid "$PG_DUMP_PENDING" ||
       [ -d "$PG_DUMP_BEFORE" ] || ! mv -f "$PG_DUMP_PENDING" "$PG_DUMP_BEFORE"; then
        die 2007 "Unable to archive $PG_DUMP_PENDING. Preserve the file and check backup permissions and available space."
    fi
}

start_postgres() {
    if pg_ready; then
        get_pg_pid >/dev/null || die 2009 "PostgreSQL port $PG_PORT belongs to another host"
        return 0
    fi

    info "Starting PostgreSQL ..."
    if ! pg_ctl -D "$PG_DATA" -l "$PG_LOG" -o "-k '$PG_SOCKET_DIR'" start; then
        die 2004 "PostgreSQL failed to start" "$PG_LOG"
    fi
    local tries=0
    while ! pg_ready; do
        tries=$((tries + 1)); [ "$tries" -gt 30 ] && die 2005 "PostgreSQL startup timed out" "$PG_LOG"
        sleep 1
    done
    info "PostgreSQL started (port $PG_PORT, PID $(get_pg_pid))"
}

restore_database_from_dump() {
    local dump_file="$1"

    info "Restoring database from logical backup: $(basename "$dump_file") ..."

    # Initialize a fresh cluster (inline; must not die so caller can fall back)
    ensure_dir "$DATA_DIR"
    rm -f "$PG_LOG" "$DATA_DIR/psql.log" "$DATA_DIR/initdb.log" "$PG_RESTORE_LOG" 2>/dev/null || true
    ensure_dir "$PG_DATA"
    if ! "$(pg_bin)/initdb" -D "$PG_DATA" -U "$PG_USER" --no-locale -E UTF8 \
        > "$DATA_DIR/initdb.log" 2>&1; then
        warn "initdb failed during restore (see $DATA_DIR/initdb.log)"
        return 1
    fi
    cat > "$PG_DATA/pg_hba.conf" << HBA_EOF
local   all   all                 trust
host    all   all   127.0.0.1/32  trust
host    all   all   ::1/128       trust
HBA_EOF

    # Configure socket directory
    cat >> "$PG_DATA/postgresql.conf" << PG_CONF_EOF

port = $PG_PORT
unix_socket_directories = '$PG_SOCKET_DIR'
listen_addresses = '127.0.0.1'
PG_CONF_EOF

    # Start PostgreSQL (inline; must not die)
    if ! pg_ctl -D "$PG_DATA" -l "$PG_LOG" -o "-k '$PG_SOCKET_DIR'" start; then
        warn "PostgreSQL failed to start during restore (see $PG_LOG)"
        return 1
    fi
    local tries=0
    while ! pg_ready; do
        tries=$((tries + 1))
        if [ "$tries" -gt 30 ]; then
            warn "PostgreSQL startup timed out during restore (see $PG_LOG)"
            return 1
        fi
        sleep 1
    done

    # Create database and restore dump
    if ! psql_cmd -d postgres -c "CREATE DATABASE \"$PG_DB\";" \
        > "$DATA_DIR/psql.log" 2>&1; then
        warn "Failed to create database during restore (see $DATA_DIR/psql.log)"
        return 1
    fi
    if ! pg_restore_cmd -d "$PG_DB" --clean --if-exists --no-owner "$dump_file" \
        > "$PG_RESTORE_LOG" 2>&1; then
        warn "pg_restore failed for $(basename "$dump_file") (see $PG_RESTORE_LOG)"
        return 1
    fi
    info "Logical backup restore complete."
    return 0
}

# Scan a directory for versioned .so files (lib*.so.X.Y) and recreate short symlinks:
#   lib*.so.X.Y  →  lib*.so   and  lib*.so.X
# On NTFS/DrvFS (WSL /mnt/ paths) symlinks are not supported; fall back to copying.
_fix_lib_symlinks() {
    local dir="$1"
    [ -d "$dir" ] || return 0

    # Short-circuit: if the first versioned .so already has valid soname and bare symlinks, skip
    local first_versioned
    first_versioned="$(find "$dir" -maxdepth 1 -name 'lib*.so.*' -print -quit 2>/dev/null)"
    if [ -n "$first_versioned" ]; then
        local bn="${first_versioned##*/}"
        local sn="${bn%.*}"
        local bare="${sn%.*}"
        # Verify soname link (e.g. libpq.so.5 -> libpq.so.5.14)
        local soname_ok=false
        if [ -L "$dir/$sn" ] && [ "$(readlink "$dir/$sn")" = "$bn" ]; then
            soname_ok=true
        fi
        # Verify bare link if applicable (e.g. libpq.so -> libpq.so.5.14)
        local bare_ok=false
        if [[ "$bare" == *.so ]]; then
            if [ -L "$dir/$bare" ]; then
                bare_ok=true
            fi
        else
            bare_ok=true  # no bare link expected for this file
        fi
        if $soname_ok && $bare_ok; then
            return 0
        fi
    fi

    local f basename linkname
    # Match versioned .so files: lib*.so.X, lib*.so.X.Y, lib*.so.X.Y.Z, etc.
    # Glob returns entries in lexicographic order, so libpq.so.5 comes before libpq.so.5.14;
    # later iterations naturally overwrite earlier symlinks with the correct longest target.
    for f in "$dir"/lib*.so.*; do
        [ -f "$f" ] || continue
        basename="$(basename "$f")"
        # e.g. libpq.so.5.14 → soname=libpq.so.5, bare=libpq.so
        #      libpq.so.5.14.3 → soname=libpq.so.5.14, bare=libpq.so.5 (not .so, skip bare link)
        local soname="${basename%.*}"      # strip last .N segment
        local bare="${soname%.*}"          # strip one more segment
        # Recreate the soname link (libpq.so.5 -> libpq.so.5.14)
        linkname="$dir/$soname"
        if [ ! -L "$linkname" ] || [ "$(readlink "$linkname")" != "$basename" ]; then
            # Try symlink first; fall back to copy if filesystem doesn't support symlinks
            # (e.g. NTFS via DrvFS without Developer Mode / SeCreateSymbolicLinkPrivilege)
            if ! ln -sf "$basename" "$linkname" 2>/dev/null; then
                cp -f "$f" "$linkname"
            fi
        fi
        # Recreate the bare link (libpq.so -> libpq.so.5.14) only if bare ends with .so
        if [[ "$bare" == *.so ]]; then
            linkname="$dir/$bare"
            if [ ! -L "$linkname" ] || [ "$(readlink "$linkname")" != "$basename" ]; then
                if ! ln -sf "$basename" "$linkname" 2>/dev/null; then
                    cp -f "$f" "$linkname"
                fi
            fi
        fi
    done
}

# ── macOS Gatekeeper: ad-hoc sign all binaries and clear quarantine ───────────
# Order: 1) make writable → 2) clear quarantine with xattr → 3) remove old signatures and re-sign ad-hoc → 4) clear xattr again
# Homebrew-bundled dylib source files may be read-only (0444), so chmod u+w is required first.
ensure_macos_signing() {
    if [ "$(uname -s)" != "Darwin" ]; then
        return 0
    fi
    if ! command -v codesign >/dev/null 2>&1; then
        warn "codesign not found; skipping signing (manual approval may be needed on macOS)"
        return 0
    fi

    # Skip if binaries haven't changed since last successful signing,
    # but verify the signature is still intact (user may have tampered with binaries)
    local marker="$DATA_DIR/signed.marker"
    local ref_bin="$SCRIPT_DIR/bin/arkham-api"
    if [ -f "$marker" ] && [ -f "$ref_bin" ] && [ "$marker" -nt "$ref_bin" ]; then
        if codesign --verify -q "$ref_bin" 2>/dev/null; then
            return 0
        fi
        # Signature broken; remove stale marker and re-sign
        rm -f "$marker"
    fi

    # 1) Ensure all files that need signing are writable (Homebrew dylibs may be read-only)
    for dir in bin pgsql/bin pgsql/lib lib; do
        local d="${SCRIPT_DIR}/${dir}"
        [ -d "$d" ] && chmod -R u+w "$d" 2>/dev/null || true
    done

    # 2) Clear all quarantine attributes first
    if ! xattr -rd com.apple.quarantine "$SCRIPT_DIR"; then
        warn "Failed to clear quarantine attributes with xattr (safe to ignore; continuing signing)"
    fi

    info "Applying ad-hoc signatures to all binaries and dynamic libraries ..."
    local cs_ok=0 cs_fail=0
    for dir in bin pgsql/bin pgsql/lib lib; do
        local d="${SCRIPT_DIR}/${dir}"
        [ ! -d "$d" ] && continue
        # lib/ contains Homebrew-bundled dylibs; remove signatures twice to ensure the original signature is fully stripped
        if [ "$dir" = "lib" ]; then
            find "$d" -name '*.dylib' -exec codesign --remove-signature {} \; 2>/dev/null || true
            find "$d" -name '*.dylib' -exec codesign --remove-signature {} \; 2>/dev/null || true
        fi
        while IFS= read -r -d '' f; do
            codesign --remove-signature "$f" 2>/dev/null || true
            if codesign --force --sign - "$f"; then cs_ok=$((cs_ok + 1))
            else cs_fail=$((cs_fail + 1)); warn "Signing failed: $f"
            fi
        done < <(find "$d" -type f \( -perm -a=x -o -name '*.so' -o -name '*.dylib' \) -print0 2>/dev/null)
    done
    info "  Signing complete: ${cs_ok} succeeded"$([ $cs_fail -gt 0 ] && echo ", ${cs_fail} failed")

    # 3) Clear quarantine attributes again after signing (codesign may re-trigger them)
    xattr -rd com.apple.quarantine "$SCRIPT_DIR" 2>/dev/null || true

    # Record successful signing so subsequent starts can skip this step
    touch "$marker"
}

# A Docker host or a second package can listen on the same default ports.
# Only manage processes belonging to the executables in this package.
owned_pid() {
    local file="$1" binary="$2" pid
    [ -f "$file" ] || return 1
    pid="$(head -n 1 "$file")" || return 1
    [[ "$pid" =~ ^[1-9][0-9]+$ ]] && [ "$pid" -gt 1 ] || return 1
    if [ "$(uname -s)" = Linux ]; then
        [ "/proc/$pid/exe" -ef "$binary" ] || return 1
    else
        [ "$(ps -p "$pid" -o comm=)" = "$binary" ] || return 1
    fi
    printf '%s\n' "$pid"
}

get_pg_pid()    { owned_pid "$PG_DATA/postmaster.pid" "$(pg_bin)/postgres"; }
get_api_pid()   { owned_pid "$API_PID_FILE" "$SCRIPT_DIR/bin/arkham-api"; }
get_nginx_pid() { owned_pid "$NGINX_PID" "$SCRIPT_DIR/bin/nginx"; }
is_pg_running()    { get_pg_pid >/dev/null && pg_ready; }
is_api_running()   { get_api_pid >/dev/null; }
is_nginx_running() { get_nginx_pid >/dev/null; }
is_all_services_running() { is_pg_running && is_api_running && is_nginx_running; }

# Wait for a PID to exit (up to max_wait seconds), then force-kill with SIGKILL on timeout
wait_pid_exit() {
    local pid="$1" label="${2:-}" max_wait="${3:-5}"
    local i=0
    while kill -0 "$pid" 2>/dev/null && [ $i -lt $((max_wait * 2)) ]; do
        i=$((i + 1)); sleep 0.5
    done
    if kill -0 "$pid" 2>/dev/null; then
        kill -9 "$pid" 2>/dev/null && \
            warn "${label} SIGTERM timed out; sent SIGKILL (PID $pid)"
        i=0
        while kill -0 "$pid" 2>/dev/null && [ $i -lt 6 ]; do
            i=$((i + 1)); sleep 0.5
        done
    fi
}

# Check whether a port is in use (without relying on PID files)
is_port_in_use() {
    if [ "$(uname -s)" = "Darwin" ]; then
        lsof -i ":$1" -sTCP:LISTEN >/dev/null 2>&1
    else
        ( : >"/dev/tcp/127.0.0.1/$1" ) 2>/dev/null
    fi
}


# Detect system DNS resolvers for nginx.
# Prefers non-loopback entries from /etc/resolv.conf (Linux/WSL),
# falls back to scutil --dns (macOS), then to public DNS as last resort.
detect_resolvers() {
    local resolvers=""
    if [ -r /etc/resolv.conf ]; then
        resolvers=$(grep -E '^nameserver' /etc/resolv.conf \
            | awk '{print $2}' \
            | grep -vE '^(127\.|::1$)' \
            | head -3 \
            | sed -E '/:/ s/.*/[&]/' \
            | tr '\n' ' ')
    fi
    if [ -z "$resolvers" ] && [ "$(uname -s)" = "Darwin" ]; then
        resolvers=$(scutil --dns 2>/dev/null \
            | grep 'nameserver\[' \
            | awk '{print $3}' \
            | grep -vE '^(127\.|::1$)' \
            | sort -u \
            | head -3 \
            | sed -E '/:/ s/.*/[&]/' \
            | tr '\n' ' ')
    fi
    if [ -z "$resolvers" ]; then
        resolvers="223.5.5.5 8.8.8.8"
    fi
    echo "$resolvers"
}

generate_nginx_conf() {
    local conf="$SCRIPT_DIR/config/nginx.conf"
    local mime="$SCRIPT_DIR/config/mime.types"
    local frontend_root="$SCRIPT_DIR/frontend/dist"
    local pkg_root="$SCRIPT_DIR/.."
    local dns_resolvers
    dns_resolvers="$(detect_resolvers)"
    cat > "$conf" << NGINX_EOF
worker_processes auto;
pid "$NGINX_PID";
error_log "$NGINX_LOG_DIR/error.log" warn;
events { worker_connections 256; }
http {
  include "$mime";
  default_type application/octet-stream;
  access_log "$NGINX_LOG_DIR/access.log";
  sendfile on;
  keepalive_timeout 65;
  client_body_temp_path "$DATA_DIR/nginx_temp";
  proxy_temp_path       "$DATA_DIR/nginx_temp";
  map \$http_upgrade \$connection_upgrade { default upgrade; '' close; }
  server {
    listen $NGINX_PORT;
    server_name localhost;
    client_max_body_size 5M;
    location / {
      root "$frontend_root";
      try_files \$uri \$uri/ /index.html;
    }
    # Card image routing:
    # 1. user cards/
    # 2. user cards_en/
    # 3. built-in frontend/dist/img/arkham/{lang}/cards/
    # 4. built-in frontend/dist/img/arkham/cards/
    # 5. CDN fallback
    location ~ ^/img/arkham/(?<request_lang>zh|fr|es|ko)/cards/(?<card_path>.+)$ {
      root "$pkg_root";
      try_files /cards/\$card_path
                /cards_en/\$card_path
                /game/frontend/dist/img/arkham/\$request_lang/cards/\$card_path
                /game/frontend/dist/img/arkham/cards/\$card_path
                @img_cdn;
    }
    location ~ ^/img/arkham/ita/cards/(?<card_path>.+)$ {
      root "$pkg_root";
      try_files /cards/\$card_path
                /cards_en/\$card_path
                /game/frontend/dist/img/arkham/ita/cards/\$card_path
                /game/frontend/dist/img/arkham/cards/\$card_path
                @img_cdn;
    }
    location ~ ^/img/arkham/cards/(?<card_path>.+)$ {
      root "$pkg_root";
      try_files /cards/\$card_path
                /cards_en/\$card_path
                /game/frontend/dist/img/arkham/cards/\$card_path
                @img_cdn;
    }
    # Localized non-card arkham images (e.g. /img/arkham/fr/tarot/tarot-0.jpg):
    # Priority: user cards/{path} > cards_en/{path} > dist/{lang}/{path} > dist/{path} > CDN
    location ~ ^/img/arkham/(?<request_lang>zh|fr|es|ko|ita)/(?<img_path>.+)$ {
      root "$pkg_root";
      try_files /cards/\$img_path
                /cards_en/\$img_path
                /game/frontend/dist/img/arkham/\$request_lang/\$img_path
                /game/frontend/dist/img/arkham/\$img_path
                @img_cdn;
    }
    # All other arkham images (portraits, boxes, sets, tarot, encounter-sets, root-level, etc.):
    # Priority: user cards/{path} > cards_en/{path} > dist/{path} > CDN
    location ~ ^/img/arkham/(?<img_path>.+)$ {
      root "$pkg_root";
      try_files /cards/\$img_path
                /cards_en/\$img_path
                /game/frontend/dist/img/arkham/\$img_path
                @img_cdn;
    }
    # Non-arkham images (e.g. /img/icons/favicon.ico)
    location /img/ {
      root "$frontend_root";
      try_files \$uri @img_cdn;
    }
    location @img_cdn {
      # Use a variable so nginx resolves the hostname at request time, not at startup.
      # This prevents nginx from failing to start when DNS is unavailable (e.g. offline WSL).
      set \$cdn_upstream "http://assets.arkhamhorror.app";
      resolver $dns_resolvers valid=300s ipv6=off;
      resolver_timeout 5s;
      expires 10m;
      add_header Server-Timing "cdn" always;
      proxy_pass \$cdn_upstream\$request_uri;
      proxy_set_header Host assets.arkhamhorror.app;
    }
    location /api {
      proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
      proxy_set_header Host \$http_host;
      proxy_redirect off;
      proxy_pass http://127.0.0.1:$API_PORT;
      proxy_set_header X-Real-IP \$remote_addr;
      proxy_http_version 1.1;
      proxy_set_header Upgrade \$http_upgrade;
      proxy_set_header Connection \$connection_upgrade;
    }
    location /health {
      proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
      proxy_set_header Host \$http_host;
      proxy_redirect off;
      proxy_pass http://127.0.0.1:$API_PORT;
      proxy_set_header X-Real-IP \$remote_addr;
      proxy_http_version 1.1;
      proxy_set_header Upgrade \$http_upgrade;
      proxy_set_header Connection \$connection_upgrade;
    }
  }
}
NGINX_EOF
}

# ── Stop ─────────────────────────────────────────────────────────────────────
do_stop() {
    info "Stopping services ..."

    # --- nginx ---
    local nginx_pid api_pid
    if nginx_pid="$(get_nginx_pid)"; then
        "$SCRIPT_DIR/bin/nginx" -e "$NGINX_LOG_DIR/error.log" \
            -c "$SCRIPT_DIR/config/nginx.conf" -s stop 2>/dev/null || true
        [ -n "$nginx_pid" ] && wait_pid_exit "$nginx_pid" "nginx" 5
        info "nginx stopped"
    fi

    # --- arkham-api ---
    if api_pid="$(get_api_pid)"; then
        kill "$api_pid" 2>/dev/null || true
        [ -n "$api_pid" ] && wait_pid_exit "$api_pid" "arkham-api" 5
        rm -f "$API_PID_FILE"
        info "arkham-api stopped"
    fi
    # Back up and stop only this package's PostgreSQL process.
    if get_pg_pid >/dev/null; then
        if [ "${1:-}" != startup-failed ] && [ ! -e "$PG_DUMP_PENDING" ] && [ ! -L "$PG_DUMP_PENDING" ]; then
            backup_database_dump || true
        fi
        pg_ctl -D "$PG_DATA" -m fast -w stop || die 4004 "PostgreSQL did not stop"
        info "PostgreSQL stopped"
    fi

    # Clear runtime logs after a normal shutdown (keep them when startup fails for troubleshooting)
    if [ "$_STARTUP_SUCCEEDED" = "1" ]; then
        for f in "$PG_LOG" \
                 "$DATA_DIR/initdb.log" \
                 "$DATA_DIR/psql.log" \
                 "$PG_DUMP_LOG" \
                 "$PG_RESTORE_LOG" \
                 "$DATA_DIR/arkham-api.log" \
                 "$NGINX_LOG_DIR/error.log" \
                 "$NGINX_LOG_DIR/access.log"; do
            [ -f "$f" ] && :> "$f"
        done
    fi


    # WSL/NTFS: file handles may linger briefly after process exit, so wait a bit
    if grep -qi microsoft /proc/version 2>/dev/null; then
        sleep 1
    fi

    info "All services stopped."
}

# ── Status ───────────────────────────────────────────────────────────────────
do_status() {
    echo ""
    printf '%sService Status%s\n\n' "$BOLD" "$RESET"
    if is_pg_running; then
        printf '  %s●%s PostgreSQL   %sRunning%s (Port %s, PID %s)\n' "$GREEN" "$RESET" "$GREEN" "$RESET" "$PG_PORT" "$(get_pg_pid)"
    else
        printf '  %s●%s PostgreSQL   %sStopped%s\n' "$RED" "$RESET" "$RED" "$RESET"
    fi
    if is_api_running; then
        printf '  %s●%s arkham-api   %sRunning%s (Port %s, PID %s)\n' "$GREEN" "$RESET" "$GREEN" "$RESET" "$API_PORT" "$(get_api_pid)"
    else
        printf '  %s●%s arkham-api   %sStopped%s\n' "$RED" "$RESET" "$RED" "$RESET"
    fi
    if is_nginx_running; then
        printf '  %s●%s nginx        %sRunning%s (Port %s, PID %s)\n' "$GREEN" "$RESET" "$GREEN" "$RESET" "$NGINX_PORT" "$(get_nginx_pid)"
    else
        printf '  %s●%s nginx        %sStopped%s\n' "$RED" "$RESET" "$RED" "$RESET"
    fi
    echo ""
}

# ── Initialize database ──────────────────────────────────────────────────────
init_database() {
    info "First run detected, initializing database ..."
    ensure_dir "$DATA_DIR"
    rm -f "$PG_LOG" "$DATA_DIR/psql.log" "$DATA_DIR/initdb.log" "$PG_RESTORE_LOG" 2>/dev/null || true
    ensure_dir "$PG_DATA"
    "$(pg_bin)/initdb" -D "$PG_DATA" -U "$PG_USER" --no-locale -E UTF8 \
        > "$DATA_DIR/initdb.log" 2>&1 \
        || die 2003 "initdb initialization failed" "$DATA_DIR/initdb.log"

    cat > "$PG_DATA/pg_hba.conf" << HBA_EOF
local   all   all                 trust
host    all   all   127.0.0.1/32  trust
host    all   all   ::1/128       trust
HBA_EOF

    cat >> "$PG_DATA/postgresql.conf" << PG_CONF_EOF

port = $PG_PORT
unix_socket_directories = '$PG_SOCKET_DIR'
listen_addresses = '127.0.0.1'
PG_CONF_EOF

    info "Database schema initialization complete."
}

# ── Start ────────────────────────────────────────────────────────────────────
do_start() {
    # Record start time. GNU date supports %N (nanoseconds); macOS date does not, falls back to integer seconds.
    local _start_epoch; _start_epoch="$(date +%s.%N 2>/dev/null)"; _start_epoch="${_start_epoch/N/0}"
    [ -x "$SCRIPT_DIR/bin/arkham-api" ] || die 1002 "bin/arkham-api not found"
    [ -x "$SCRIPT_DIR/bin/nginx" ]      || die 1003 "bin/nginx not found"
    [ -d "$SCRIPT_DIR/pgsql/bin" ]      || die 1004 "pgsql/bin/ not found"
    [ -d "$SCRIPT_DIR/frontend/dist" ]  || die 1005 "frontend/dist/ not found"

    if is_nginx_running || is_api_running || get_pg_pid >/dev/null; then
        die 1010 "Part of this package is running. Use --stop before restarting."
    fi
    for port in "$NGINX_PORT" "$API_PORT" "$PG_PORT"; do
        if is_port_in_use "$port"; then
            die 1010 "Port $port is already occupied. Stop the other host before starting this package."
        fi
    done

    # macOS: sign all binaries + clear quarantine (only performed at startup)
    ensure_macos_signing

    ensure_dir "$DATA_DIR"

    # 1. PostgreSQL
    # Store pgdata under the OS user data directory to avoid WSL/NTFS permission issues.
    # Restore from logical backup when the live cluster is missing or invalid.
    ensure_dir "$PGDATA_OS_PARENT" || die 2001 "Unable to create user data directory"
    ensure_dir "$BACKUP_DIR"

    if ! acquire_start_lock; then
        wait_for_existing_startup || die 2010 "Another startup is already in progress"
        return 0
    fi
    # Shut down partial startup while still holding the lock on failure.
    _CLEANUP_ON_EXIT=1

    # ── Handle force_init.dump: forced re-initialization from a user-supplied dump ──
    local FORCE_INIT_DUMP="$BACKUP_DIR/force_init.dump"
    local is_fresh=0
    if [ -f "$FORCE_INIT_DUMP" ]; then
        # An explicitly restored database starts a new migration attempt.
        archive_pending_migration_backup
        info "Detected force_init.dump; will re-initialize the database cluster ..."

        # If the current cluster is valid, export a backup as old.dump before destroying it
        if cluster_is_valid "$PG_DATA"; then
            info "Backing up current cluster before forced re-initialization ..."
            # Temporarily start PostgreSQL to perform the backup
            start_postgres
            if database_exists; then
                local OLD_DUMP="$BACKUP_DIR/old.dump"
                rm -f "$OLD_DUMP" 2>/dev/null || true
                if pg_dump_cmd -d "$PG_DB" -Fc -f "$OLD_DUMP" > "$PG_DUMP_LOG" 2>&1 \
                   && dump_file_is_valid "$OLD_DUMP"; then
                    info "Current database backed up to $OLD_DUMP"
                else
                    warn "Failed to back up current database (continuing with forced init anyway)"
                    rm -f "$OLD_DUMP" 2>/dev/null || true
                fi
            fi
            pg_ctl -D "$PG_DATA" -m fast -w stop 2>/dev/null || true
        fi

        # Destroy existing cluster
        cleanup_invalid_cluster "$PG_DATA"

        if dump_file_is_valid "$FORCE_INIT_DUMP"; then
            # Restore from force_init.dump
            if restore_database_from_dump "$FORCE_INIT_DUMP"; then
                info "Forced initialization from force_init.dump complete."
            else
                warn "Restore from force_init.dump failed; falling back to fresh initialization ..."
                pg_ctl -D "$PG_DATA" -m immediate stop 2>/dev/null || true
                cleanup_invalid_cluster "$PG_DATA"
                init_database
                is_fresh=1
            fi
        else
            warn "force_init.dump is invalid; starting fresh initialization ..."
            init_database
            is_fresh=1
        fi

        # Remove force_init.dump after processing (one-shot trigger)
        rm -f "$FORCE_INIT_DUMP" 2>/dev/null || true
        date +%s > "$VERSION_FILE"
        date +%s > "$VERSION_FILE_LOCAL"
    fi

    if [ "$is_fresh" != "1" ] && ! cluster_is_valid "$PG_DATA"; then
        [ -e "$PG_DATA" ] && cleanup_invalid_cluster "$PG_DATA"

        local restored=0
        # A pending checkpoint may be newer than the normal shutdown backups.
        for _dump_candidate in "$PG_DUMP_PENDING" "$PG_DUMP_FILE" "$PG_DUMP_PREV" "$PG_DUMP_BEFORE"; do
            [ "$restored" = "1" ] && break
            if dump_file_is_valid "$_dump_candidate"; then
                if restore_database_from_dump "$_dump_candidate"; then
                    restored=1
                else
                    warn "Restore from $(basename "$_dump_candidate") failed; cleaning up ..."
                    # Stop PG if it was started during the failed restore, then wipe the broken cluster
                    pg_ctl -D "$PG_DATA" -m immediate stop 2>/dev/null || true
                    cleanup_invalid_cluster "$PG_DATA"
                fi
            fi
        done

        if [ "$restored" = "0" ]; then
            if cluster_is_valid "$PGDATA_LOCAL"; then
                info "Legacy physical backup detected; migrating it to the user data directory ..."
                cp -a "$PGDATA_LOCAL" "$PG_DATA" || die 2002 "Old data migration failed"
                date +%s > "$VERSION_FILE"
                date +%s > "$VERSION_FILE_LOCAL"
            else
                init_database
                is_fresh=1
                date +%s > "$VERSION_FILE"
                date +%s > "$VERSION_FILE_LOCAL"
            fi
        fi
        archive_pending_migration_backup
    fi

    # Check and repair pgdata permissions (PostgreSQL requires 0700 or 0750)
    local pg_perms
    if [ "$(uname -s)" = "Darwin" ]; then
        pg_perms="$(stat -f '%Lp' "$PG_DATA" 2>/dev/null || echo "000")"
    else
        pg_perms="$(stat -c '%a' "$PG_DATA" 2>/dev/null || echo "000")"
    fi
    if [ "$pg_perms" != "700" ] && [ "$pg_perms" != "750" ]; then
        warn "pgdata permissions are invalid ($pg_perms); fixing to 0700 ..."
        chmod 700 "$PG_DATA" 2>/dev/null || true
        find "$PG_DATA" -type d -exec chmod 700 {} \; 2>/dev/null || true
        find "$PG_DATA" -type f -exec chmod 600 {} \; 2>/dev/null || true
    fi

    # Ensure unix_socket_directories points to the current PG_SOCKET_DIR
    if grep -q 'unix_socket_directories' "$PG_DATA/postgresql.conf" 2>/dev/null; then
        if [ "$(uname -s)" = "Darwin" ]; then
            sed -i '' "s|^unix_socket_directories = .*|unix_socket_directories = '$PG_SOCKET_DIR'|" "$PG_DATA/postgresql.conf"
        else
            sed -i "s|^unix_socket_directories = .*|unix_socket_directories = '$PG_SOCKET_DIR'|" "$PG_DATA/postgresql.conf"
        fi
    fi

    # Unified PostgreSQL startup (restore_database_from_dump starts PostgreSQL already)
    start_postgres

    # A fresh cluster and an interrupted start may both lack the database.
    if ! database_exists; then
        info "Creating database ..."
        psql_cmd -d postgres -c "CREATE DATABASE \"$PG_DB\";" \
            > "$DATA_DIR/psql.log" 2>&1 \
            || die 2006 "Failed to create database" "$DATA_DIR/psql.log"
    fi

    # The baseline lacks columns required for registration. Apply pending
    # changes to fresh, existing and restored databases before the API starts.
    info "Checking database migrations ..."
    PGHOST=127.0.0.1 PGPORT="$PG_PORT" PGUSER="$PG_USER" PGDATABASE="$PG_DB" \
        PGSSLMODE=disable ARKHAM_FORCE_MIGRATIONS=0 sh "$DATA_DIR/migrate.sh" \
        --backup-before-migration "$PG_DUMP_PENDING" \
        >> "$DATA_DIR/psql.log" 2>&1 \
        || die 2007 "Database migration failed" "$DATA_DIR/psql.log"

    # 2. arkham-api (port 3002)
    info "Starting backend API ..."
    export DATABASE_URL="postgres://${PG_USER}@127.0.0.1:${PG_PORT}/${PG_DB}"
    export PORT="$API_PORT"
    export PGHOST="127.0.0.1" PGPORT="$PG_PORT" PGSSLMODE="disable"
    # Auto-detect: use local relative paths when local images exist; fall back to the CDN otherwise (same behavior as web-entrypoint.sh)
    if [ -z "${ASSET_HOST+x}" ]; then
      if [ -n "$(ls -A "$SCRIPT_DIR/frontend/dist/img" 2>/dev/null)" ]; then
        export ASSET_HOST=""
      else
        export ASSET_HOST="https://assets.arkhamhorror.app"
      fi
    fi
    # nohup prevents SIGHUP; redirect stdout/stderr to log files so SIGPIPE cannot kill the process when the pipe closes
    ( cd "$SCRIPT_DIR"; nohup "$SCRIPT_DIR/bin/arkham-api" >> "$DATA_DIR/arkham-api.log" 2>&1 & echo $! > "$API_PID_FILE" )

    local tries=0
    while ! curl -fs "http://127.0.0.1:${API_PORT}/health" > /dev/null 2>&1; do
        tries=$((tries + 1)); [ "$tries" -gt 150 ] && die 3003 "Backend API startup timed out" "$DATA_DIR/arkham-api.log"; sleep 0.2
    done
    info "Backend API started (port $API_PORT, PID $(get_api_pid))"

    # 3. nginx (port 3000)
    info "Configuring and starting nginx ..."

    # Ensure user-facing card image directories exist (at pkg root, one level above game/)
    ensure_dir "$SCRIPT_DIR/../cards"
    ensure_dir "$SCRIPT_DIR/../cards_en"

    ensure_dir "$DATA_DIR/nginx_temp"
    generate_nginx_conf
    touch "$NGINX_LOG_DIR/error.log" "$NGINX_LOG_DIR/access.log" 2>/dev/null || true
    sync 2>/dev/null || true
    if ! "$SCRIPT_DIR/bin/nginx" -e "$NGINX_LOG_DIR/error.log" -c "$SCRIPT_DIR/config/nginx.conf" 2>&1; then
        die 3002 "nginx failed to start" "$NGINX_LOG_DIR/error.log"
    fi
    info "nginx started (port $NGINX_PORT, PID $(get_nginx_pid))"

    # ── Post-start health check: wait 2 seconds, then verify all services are still alive ─
    # Prevent a silent crash (for example, delayed termination by macOS Gatekeeper) from being treated as a successful startup
    sleep 0.5
    if ! is_pg_running;  then die 3004 "PostgreSQL crashed after startup" "$PG_LOG"; fi
    if ! is_api_running; then die 3005 "arkham-api crashed after startup" "$DATA_DIR/arkham-api.log"; fi
    if ! is_nginx_running; then die 3006 "nginx crashed after startup" "$NGINX_LOG_DIR/error.log"; fi

    archive_pending_migration_backup

    # Startup succeeded completely; disable cleanup protection
    _CLEANUP_ON_EXIT=0
    _STARTUP_SUCCEEDED=1
    release_start_lock

    echo ""
    printf '%s============================================%s\n' "$CYAN" "$RESET"
    printf '%s  Arkham Horror LCG Started!%s\n' "$BOLD" "$RESET"
    printf '%s============================================%s\n' "$CYAN" "$RESET"
    echo ""
    print_access_urls
    echo ""
    printf '  %-14s PID %-8s Port %s\n' "PostgreSQL" "$(get_pg_pid)" "$PG_PORT"
    printf '  %-14s PID %-8s Port %s\n' "arkham-api" "$(get_api_pid)" "$API_PORT"
    printf '  %-14s PID %-8s Port %s\n' "nginx" "$(get_nginx_pid)" "$NGINX_PORT"
    echo ""
    local launcher=./start-host.sh
    if is_wsl; then launcher=./Start-Host.ps1; fi
    printf '  Status: %s%s --status%s\n' "$CYAN" "$launcher" "$RESET"
    printf '  Stop:   %s%s --stop%s\n' "$CYAN" "$launcher" "$RESET"

    # Display current version from marker file (absent before first update → show "dev")
    local _cur_ver="dev"
    for _marker in "$SCRIPT_DIR"/current_v[0-9]*; do
        [ -e "$_marker" ] || continue
        _cur_ver="$(basename "$_marker")"
        _cur_ver="${_cur_ver#current_}"
        break
    done
    printf '  Version: %s%s%s\n' "$GREEN" "$_cur_ver" "$RESET"
    local _end_epoch; _end_epoch="$(date +%s.%N 2>/dev/null)"; _end_epoch="${_end_epoch/N/0}"
    local _elapsed; _elapsed="$(awk "BEGIN{printf \"%.1f\", ${_end_epoch} - ${_start_epoch}}")"
    printf '  Started in %s%ss%s\n' "$MAGENTA" "$_elapsed" "$RESET"
    echo ""

    # Open the browser automatically (silent; failure does not affect services)
    open_browser
}

# ── Foreground keepalive: keep the terminal window open and stop all services automatically when the window closes ─
run_foreground() {
    # Graceful shutdown handler for HUP/INT/TERM signals.
    # When the terminal is already dead (e.g. Command+Q on macOS closes pty before
    # delivering SIGHUP), writing to stdout/stderr returns EIO. Under set -e this would
    # abort the handler before do_stop runs. Detect and redirect to avoid this.
    _on_exit_signal() {
        if ! : >/dev/tty 2>/dev/null; then
            # Terminal is gone; redirect all output to prevent EIO failures
            exec >/dev/null 2>&1
        fi
        info "Exit signal received, stopping all services ..."
        do_stop
        trap - EXIT
        close_terminal_window_if_needed
        exit 0
    }
    trap '_on_exit_signal' HUP INT TERM
    trap 'do_stop >/dev/null 2>&1 || true' EXIT

    echo ""
    printf '%s────────────────────────────────────────────%s\n' "$CYAN" "$RESET"
    printf '  Keep this terminal window open to keep the services running.\n'
    printf '  Press %sCtrl+C%s or %sclose this window%s to stop all services automatically.\n' "$BOLD" "$RESET" "$BOLD" "$RESET"
    printf '%s────────────────────────────────────────────%s\n' "$CYAN" "$RESET"
    echo ""

    # All platforms: poll /dev/tty every 5 seconds as a safety net.
    #
    # WSL:         Windows terminates wsl.exe without delivering any signal — polling
    #              is the ONLY cleanup mechanism.
    # macOS/Linux: SIGHUP is normally delivered on terminal close, but Command+Q or
    #              force-quit may bypass it. If SIGHUP works, the trap fires first and
    #              the poll never triggers; otherwise the poll catches it within 5s.
    #
    # Why not `read -t N </dev/tty`: bash's read -t uses alarm()/SIGALRM internally.
    # On WSL2 bash, when redirected from a pty device, SIGALRM can escape the internal
    # handler and kill the script (exit 142).
    #
    # Cost: one fork(sleep) every 5s — negligible next to PG + API + nginx.
    while true; do
        sleep 5 || true
        # A second launcher can stop the package from another terminal.
        if ! is_api_running && ! is_nginx_running && ! get_pg_pid >/dev/null; then
            trap - EXIT
            return 0
        fi
        if ! : < /dev/tty 2>/dev/null; then
            exec >/dev/null 2>&1
            info "Terminal disconnected (window closed), stopping all services ..."
            do_stop
            trap - EXIT
            exit 0
        fi
    done
}

# ── Argument parsing ──────────────────────────────────────────────────────────
# Ensure the runtime environment (library paths) is ready before any action; signing only happens for actual startup
configure_runtime_env

ACTION="start"
NO_BROWSER=0
while [ $# -gt 0 ]; do
    case "$1" in
        --no-browser) NO_BROWSER=1; shift ;;
        --stop)   ACTION="stop"; shift ;;
        --status) ACTION="status"; shift ;;
        --help|-h)
            echo "Usage: bash start.sh [--no-browser|--stop|--status|--help]"; exit 0 ;;
        *) die 1099 "Unknown argument: $1" ;;
    esac
done

case "$ACTION" in
    start)
        # First check whether all services are already healthy and running
        if is_all_services_running; then
            info "All services are already running."
            echo ""
            printf '%s============================================%s\n' "$CYAN" "$RESET"
            printf '%s  Arkham Horror LCG (Already Running)%s\n' "$BOLD" "$RESET"
            printf '%s============================================%s\n' "$CYAN" "$RESET"
            echo ""
            print_access_urls
            echo ""
            printf '  %-14s PID %-8s Port %s\n' "PostgreSQL" "$(get_pg_pid)" "$PG_PORT"
            printf '  %-14s PID %-8s Port %s\n' "arkham-api" "$(get_api_pid)" "$API_PORT"
            printf '  %-14s PID %-8s Port %s\n' "nginx" "$(get_nginx_pid)" "$NGINX_PORT"
            echo ""
            printf '  This window will close automatically in 10 seconds.\n'
            echo ""
            open_browser
            sleep 10
            close_terminal_window_if_needed
            exit 10
        else
            do_start
            if [ "$_STARTED_BY_OTHER" = "1" ]; then
                echo ""
                printf '  Services are already running. This window will close automatically in 10 seconds.\n'
                echo ""
                open_browser
                sleep 10
                close_terminal_window_if_needed
                exit 10
            fi
            run_foreground
        fi
        ;;
    stop)   do_stop ;;
    status) do_status ;;
esac
LAUNCHSCRIPT

    chmod +x "${PKG_DIR}/game/start.sh"
    info "  ✓ start.sh generated"
}

# ── Generate mime.types ───────────────────────────────────────────────────────

generate_mime_types() {
    ensure_dir "${PKG_DIR}/game/config"
    cat > "${PKG_DIR}/game/config/mime.types" << 'MIME_EOF'
types {
  text/html                             html htm shtml;
  text/css                              css;
  text/xml                              xml;
  application/javascript                js mjs;
  application/json                      json;
  image/png                             png;
  image/jpeg                            jpeg jpg;
  image/gif                             gif;
  image/svg+xml                         svg svgz;
  image/webp                            webp;
  image/x-icon                          ico;
  application/font-woff                 woff;
  application/font-woff2                woff2;
  font/ttf                              ttf;
  font/otf                              otf;
  application/wasm                      wasm;
  application/octet-stream              bin;
  text/plain                            txt;
}
MIME_EOF
    substep "mime.types generated"
}

# ── Generate Start-ArkhamHorror.command ───────────────────────────────────────

generate_macos_command() {
    cat > "${PKG_DIR}/Start-ArkhamHorror.command" << 'MACCOMMAND'
#!/bin/bash
cd "$(dirname "$0")/game" && bash start.sh
MACCOMMAND
    chmod +x "${PKG_DIR}/Start-ArkhamHorror.command"
    info "  ✓ Start-ArkhamHorror.command generated"
}

# ═════════════════════════════════════════════════════════════════════════════
# Generate update.sh — in-place upgrade script
# ═════════════════════════════════════════════════════════════════════════════

generate_update_script() {
    substep "Generating update.sh ..."

    cat > "${PKG_DIR}/game/update.sh" << 'UPDATESCRIPT'
#!/usr/bin/env bash
# =============================================================================
# update.sh — In-place upgrade for Arkham Horror LCG offline distribution
#
# Validate the archive before stopping the game. Preserve the previous game/
# directory and keep cards/, cards_en/ and backup/ in place.
# =============================================================================
set -euo pipefail

# ── Helpers ──────────────────────────────────────────────────────────────────
RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'; CYAN='\033[36m'; RESET='\033[0m'
die()  { printf "${RED}[ERROR]${RESET} %s\n" "$*" >&2; exit 1; }
info() { printf "${CYAN}[info]${RESET} %s\n" "$*"; }
warn() { printf "${YELLOW}[warn]${RESET} %s\n" "$*"; }
ok()   { printf "${GREEN}[ok]${RESET} %s\n" "$*"; }

# ── Determine BASE_DIR ───────────────────────────────────────────────────────
# BASE_DIR is the directory containing game/, cards/, backup/, etc.
# This script receives BASE_DIR as the first argument (set by the launcher).
if [ $# -ge 1 ] && [ -n "$1" ]; then
    BASE_DIR="$1"
else
    # Fallback: assume script is inside game/
    BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
fi

GAME_DIR="${BASE_DIR}/game"

if [ ! -d "$GAME_DIR" ]; then
    die "game/ directory not found at: $GAME_DIR"
fi

echo ""
echo "  ============================================"
echo "    Arkham Horror LCG — Update"
echo "  ============================================"
echo ""

# ── 2. Read current version ─────────────────────────────────────────────────
# Version is stored as a marker filename: game/current_v<VERSION>
# Before first update, no marker exists → treat as "dev"
CURRENT_VERSION="dev"
for marker in "${GAME_DIR}"/current_v[0-9]*; do
    [ -e "$marker" ] || continue
    # Extract version from filename: current_v20260528.1 → v20260528.1
    fname="$(basename "$marker")"
    CURRENT_VERSION="${fname#current_}"
    break
done
info "Current version: ${CURRENT_VERSION}"

# ── 3. Find the latest release archive ──────────────────────────────────────
# Pattern: ArkhamHorror-<platform>-v<YYYYMMDD>.<N>.tar.gz
# We look for the archive with the highest version number in BASE_DIR.
ARCHIVE=""
ARCHIVE_VERSION=""

# Detect platform from existing archive names
for f in "${BASE_DIR}"/ArkhamHorror-*-v*.tar.gz; do
    [ -f "$f" ] || continue
    # Extract version: everything between the last "-v" and ".tar.gz"
    fname="$(basename "$f")"
    ver="$(printf '%s' "$fname" | sed -E 's/.*-v([0-9]+\.[0-9]+)\.tar\.gz$/\1/')"
    if [ -z "$ver" ] || [ "$ver" = "$fname" ]; then
        continue
    fi
    # Compare: pick the one with the largest version (YYYYMMDD.N → lexicographic sort works)
    if [ -z "$ARCHIVE_VERSION" ] || [ "$ver" \> "$ARCHIVE_VERSION" ]; then
        ARCHIVE="$f"
        ARCHIVE_VERSION="$ver"
    fi
done

if [ -z "$ARCHIVE" ]; then
    printf "${RED}[ERROR]${RESET} No release archive found in: %s/\n" "$BASE_DIR" >&2
    printf "    Expected pattern: ArkhamHorror-<platform>-v<YYYYMMDD.N>.tar.gz\n" >&2
    echo "" >&2
    printf "    Download the latest release from:\n" >&2
    printf "      ${GREEN}https://github.com/KiringYJ/ArkhamHorror/releases${RESET}\n" >&2
    exit 1
fi

NEW_VERSION="v${ARCHIVE_VERSION}"
info "Found archive: $(basename "$ARCHIVE")"
info "New version:   ${NEW_VERSION}"

# Compare versions: only upgrade, never downgrade
# Strip leading "v" for comparison; format is YYYYMMDD.N so lexicographic works
CURRENT_VER_CMP="$(printf '%s' "$CURRENT_VERSION" | sed 's/^v//')"
NEW_VER_CMP="$ARCHIVE_VERSION"

if [ "$NEW_VERSION" = "$CURRENT_VERSION" ]; then
    warn "Current version is already ${CURRENT_VERSION}. Nothing to do."
    echo ""
    info "Download newer releases from:"
    printf "  ${GREEN}https://github.com/KiringYJ/ArkhamHorror/releases${RESET}\n"
    exit 0
fi

if [ "$CURRENT_VER_CMP" != "dev" ] && [ "$CURRENT_VER_CMP" \> "$NEW_VER_CMP" ]; then
    warn "Archive version ${NEW_VERSION} is older than current ${CURRENT_VERSION}. Skipping."
    echo ""
    info "Download newer releases from:"
    printf "  ${GREEN}https://github.com/KiringYJ/ArkhamHorror/releases${RESET}\n"
    exit 0
fi

# ── 3.5. Extract to temp dir and validate before making any changes ──────────
TMPDIR_UPDATE="$(mktemp -d)"

info "Extracting archive to temporary directory for validation ..."
if ! tar -xzf "$ARCHIVE" -C "$TMPDIR_UPDATE" 2>&1; then
    rm -rf "$TMPDIR_UPDATE"
    die "Failed to extract archive: $(basename "$ARCHIVE")
    The file may be corrupted. Please re-download the release package."
fi

# Verify that game/ with start.sh exists in the extracted content
if [ ! -d "${TMPDIR_UPDATE}/game" ] || [ ! -f "${TMPDIR_UPDATE}/game/start.sh" ]; then
    rm -rf "$TMPDIR_UPDATE"
    die "Archive does not contain a valid game/ directory: $(basename "$ARCHIVE")
    This does not look like a valid release package."
fi

ok "Archive validated: game/ directory with start.sh confirmed"
info "Stopping running services ..."
bash "${GAME_DIR}/start.sh" --stop || die "Could not stop the current game"
echo ""

# ── 4. Rename game/ → game_v{old_version} ───────────────────────────────────
# When no marker exists (first update, CURRENT_VERSION="dev"), name the backup
# using the new version's date with suffix .0 (releases always start at .1)
if [ "$CURRENT_VERSION" = "dev" ]; then
    BACKUP_NAME="game_v$(printf '%s' "$ARCHIVE_VERSION" | sed 's/\.[0-9]*$/.0/')"
else
    BACKUP_NAME="game_${CURRENT_VERSION}"
fi
# Avoid collision if backup already exists
if [ -d "${BASE_DIR}/${BACKUP_NAME}" ]; then
    BACKUP_NAME="${BACKUP_NAME}_$(date +%Y%m%d%H%M%S)"
fi

info "Renaming game/ → ${BACKUP_NAME}/ ..."
if ! mv "${GAME_DIR}" "${BASE_DIR}/${BACKUP_NAME}"; then
    rm -rf "$TMPDIR_UPDATE"
    die "Failed to rename game/ — are services still running?"
fi

ok "Old version preserved at: ${BACKUP_NAME}/"

# ── Rollback helper: restore game/ from backup if anything fails below ──────
rollback() {
    warn "Rolling back: restoring ${BACKUP_NAME}/ → game/ ..."
    if [ -d "${BASE_DIR}/game" ]; then
        rm -rf "${BASE_DIR}/game"
    fi
    mv "${BASE_DIR}/${BACKUP_NAME}" "${GAME_DIR}"
    warn "Rollback complete. game/ has been restored to the previous state."
}

# ── 5. Move validated game/ from temp to BASE_DIR ────────────────────────────
info "Installing new game/ ..."
if ! mv "${TMPDIR_UPDATE}/game" "${BASE_DIR}/game" 2>/dev/null; then
    # mv across filesystems may fail; fall back to cp
    if ! cp -r "${TMPDIR_UPDATE}/game" "${BASE_DIR}/game"; then
        rollback
        rm -rf "$TMPDIR_UPDATE"
        die "Failed to install new game/ directory"
    fi
fi

# ── 6. Write new version marker ─────────────────────────────────────────────
# Remove old marker(s) and create new one
rm -f "${BASE_DIR}/game"/current_v* 2>/dev/null || true
if ! touch "${BASE_DIR}/game/current_${NEW_VERSION}" 2>/dev/null; then
    rollback
    rm -rf "$TMPDIR_UPDATE"
    die "Failed to write version marker"
fi

rm -rf "$TMPDIR_UPDATE"

echo ""
ok "Update complete: ${CURRENT_VERSION} → ${NEW_VERSION}"
echo ""
info "The old version is preserved at: ${BACKUP_NAME}/"
info "You can delete it manually once you confirm the update works."
echo ""
UPDATESCRIPT

    chmod +x "${PKG_DIR}/game/update.sh"
    info "  ✓ game/update.sh generated"
}

# ═════════════════════════════════════════════════════════════════════════════
# Generate Update-ArkhamHorror.command (macOS launcher for update)
# ═════════════════════════════════════════════════════════════════════════════

generate_update_command() {
    cat > "${PKG_DIR}/Update-ArkhamHorror.command" << 'MACCOMMAND'
#!/bin/bash
# Copy update.sh to a temp location and execute from there
# (because update.sh renames the game/ directory during the upgrade)
BASE_DIR="$(cd "$(dirname "$0")" && pwd)"
cp "${BASE_DIR}/game/update.sh" /tmp/arkham-update.sh
bash /tmp/arkham-update.sh "$BASE_DIR"
ret=$?
rm -f /tmp/arkham-update.sh
if [ $ret -ne 0 ]; then
    echo ""
    echo "Update failed. Please check the error messages above."
fi
echo ""
echo "Press Enter to close..."
read -r
exit $ret
MACCOMMAND
    chmod +x "${PKG_DIR}/Update-ArkhamHorror.command"
    info "  ✓ Update-ArkhamHorror.command generated"
}

# ═════════════════════════════════════════════════════════════════════════════

main() {
    step "Packaging distribution: ${PKG_NAME}"
    echo ""

    [ -f "$BACKEND_BIN" ]   || die "Backend binary does not exist: $BACKEND_BIN"
    [ -d "$FRONTEND_SRC" ]  || die "Frontend artifacts do not exist: $FRONTEND_SRC"
    [ -d "$PG_BIN_DIR" ]    || die "PostgreSQL does not exist: $PG_BIN_DIR"
    [ -f "$NGINX_BIN" ]     || die "Nginx does not exist: $NGINX_BIN"

    # If an old distribution exists and has start.sh, stop any possibly running services first (to avoid NTFS file locks)
    if [ -d "$PKG_DIR" ] && [ -f "${PKG_DIR}/game/start.sh" ]; then
        substep "Old distribution detected; stopping any possibly running services first ..."
        bash "${PKG_DIR}/game/start.sh" --stop 2>/dev/null || true
    fi

    # Remove old distribution directory
    # Older Windows packages ran PostgreSQL initdb as a separate arkham user,
    # so the created pgdata directory is 0700 and owned by arkham; the current dev user may not be allowed to delete it.
    # Solution: try normal rm first, then fall back to sudo rm if needed.
    if [ -d "$PKG_DIR" ]; then
        if ! rm -rf "$PKG_DIR" 2>/dev/null; then
            warn "Normal deletion failed (data/pgdata may have been created by another user); sudo is required ..."
            sudo rm -rf "$PKG_DIR" \
                || die "Unable to delete old distribution directory: $PKG_DIR\n  Manual fix: sudo rm -rf $PKG_DIR"
        fi
    fi
    ensure_dir "${PKG_DIR}/game/bin"
    ensure_dir "${PKG_DIR}/game/pgsql/bin"
    ensure_dir "${PKG_DIR}/game/pgsql/lib"
    ensure_dir "${PKG_DIR}/game/frontend/dist"
    ensure_dir "${PKG_DIR}/game/config"
    ensure_dir "${PKG_DIR}/game/data"
    ensure_dir "${PKG_DIR}/backup"

    # Copy backend
    substep "Copy: ${BACKEND_BIN} → ${PKG_DIR}/game/bin/arkham-api"
    cp "$BACKEND_BIN" "${PKG_DIR}/game/bin/arkham-api"
    chmod +x "${PKG_DIR}/game/bin/arkham-api"

    # Copy Nginx
    substep "Copy: ${NGINX_BIN} → ${PKG_DIR}/game/bin/nginx"
    cp "$NGINX_BIN" "${PKG_DIR}/game/bin/nginx"
    chmod +x "${PKG_DIR}/game/bin/nginx"

    # Copy frontend
    substep "Copy: ${FRONTEND_SRC}/ → ${PKG_DIR}/game/frontend/dist/"
    cp -r "${FRONTEND_SRC}/"* "${PKG_DIR}/game/frontend/dist/"

    # Copy PostgreSQL
    substep "Copy PostgreSQL binaries ..."
    for b in postgres initdb pg_ctl pg_isready psql pg_dump pg_restore; do
        [ -x "${PG_BIN_DIR}/${b}" ] && cp "${PG_BIN_DIR}/${b}" "${PKG_DIR}/game/pgsql/bin/"
    done
    [ -d "$PG_LIB_DIR" ] && cp -r "${PG_LIB_DIR}/"* "${PKG_DIR}/game/pgsql/lib/" 2>/dev/null || true
    local pg_share="${DEPS_DIR}/postgres/share"
    [ -d "$pg_share" ] && { ensure_dir "${PKG_DIR}/game/pgsql/share"; cp -r "${pg_share}/"* "${PKG_DIR}/game/pgsql/share/" 2>/dev/null || true; }

    # Ship the same baseline, plan and deploy scripts as the migration image.
    cp "$SETUP_SQL" "$PROJECT_ROOT/migrate.sh" "$PKG_DIR/game/data/"
    ensure_dir "$PKG_DIR/game/data/migrations"
    cp "$PROJECT_ROOT/migrations/sqitch.plan" "$PKG_DIR/game/data/migrations/"
    cp -R "$PROJECT_ROOT/migrations/deploy" "$PKG_DIR/game/data/migrations/"

    # Config files
    local config_src="${PROJECT_ROOT}/backend/arkham-api/config"
    for f in settings.yml client_session_key.aes favicon.ico robots.txt routes; do
        [ -f "${config_src}/$f" ] && cp "${config_src}/$f" "${PKG_DIR}/game/config/" 2>/dev/null || true
    done

    # Generate nginx/mime runtime files
    generate_mime_types
    generate_launch_script

    # Use the same host entry points in checkouts and extracted packages.
    cp "$PROJECT_ROOT/start-host.sh" "$PKG_DIR/"
    chmod +x "$PKG_DIR/start-host.sh"
    if [ "$OS" = "linux" ]; then
        cp "$PROJECT_ROOT/Start-Host.ps1" "$PKG_DIR/"
    elif [ "$OS" = "macos" ]; then
        generate_macos_command
    fi

    # Generate update scripts
    generate_update_script
    if [ "$OS" = "macos" ]; then
        generate_update_command
    fi

    # No version marker written at build time.
    # The first update.sh run will create game/current_v<VERSION> automatically.

    # ── Collect dynamic library dependencies (self-contained distribution; target environment needs no dev packages) ─
    if [ "$OS" = "macos" ]; then
        substep "Bundling macOS dynamic library dependencies ..."
        ensure_dir "${PKG_DIR}/game/lib"

        # Use otool -L to scan non-system dylib dependencies of arkham-api and nginx
        # System libraries under /usr/lib/ and /System/Library/ are not bundled
        # Homebrew libraries (/opt/homebrew/ or /usr/local/) must be bundled
        local bundled=0
        for bin in "${PKG_DIR}/game/bin/arkham-api" "${PKG_DIR}/game/bin/nginx"; do
            while IFS= read -r line; do
                local lib_path
                lib_path="$(echo "$line" | sed 's/^[[:space:]]*//;s/ (compatibility.*//;s/ (.*//')"
                # Skip system libraries
                case "$lib_path" in
                    /usr/lib/*|/System/Library/*) continue ;;
                    @rpath/*|@executable_path/*)  continue ;;  # already using relative paths
                esac
                local lib_name="$(basename "$lib_path")"
                [ -f "${PKG_DIR}/game/lib/${lib_name}" ] && continue  # already bundled
                if [ -f "$lib_path" ]; then
                    cp "$lib_path" "${PKG_DIR}/game/lib/"
                    # Homebrew source dylibs may be read-only (0444); chmod is required before signing
                    chmod u+w "${PKG_DIR}/game/lib/${lib_name}"
                    # Strip the original Homebrew signature (it will be invalid on another machine and can block replacement with a fresh ad-hoc signature)
                    codesign --remove-signature "${PKG_DIR}/game/lib/${lib_name}" || warn "Failed to remove signature: ${lib_name}"
                    # Rewrite absolute library references to @rpath (paired with -add_rpath)
                    install_name_tool -change "$lib_path" "@rpath/${lib_name}" "$bin" || warn "install_name_tool failed: ${lib_name}"
                    bundled=$((bundled + 1))
                    substep "  + ${lib_name} ← ${lib_path}"
                fi
            done < <(otool -L "$bin" 2>/dev/null | tail -n +2)
        done

        # Fix rpath so binaries prefer dylibs from the bundled lib/ directory
        for bin in "${PKG_DIR}/game/bin/arkham-api" "${PKG_DIR}/game/bin/nginx"; do
            install_name_tool -add_rpath "@executable_path/../lib" "$bin" 2>/dev/null || true
        done

        info "  ✓ Bundled ${bundled} macOS dynamic libraries → ${PKG_DIR}/game/lib/"
    elif [ "$OS" = "linux" ]; then
        substep "Collecting dynamic library dependencies ..."
        ensure_dir "${PKG_DIR}/game/lib"

        # Collect direct + transitive dependencies for all binaries and already bundled .so files
        # Exclude glibc core libraries (libc/libm/libdl/libpthread/librt/ld-linux/linux-vdso)
        #   because they are present on any Linux distribution and must match the target system kernel
        # Exclude libraries already present under pgsql/lib/ (for example libpq.so.5 from our own build)
        local bins_to_scan=(
            "${PKG_DIR}/game/bin/arkham-api"
            "${PKG_DIR}/game/bin/nginx"
        )
        # Also scan .so files under pgsql/lib (for example uuid-ossp.so depends on libuuid.so.1)
        while IFS= read -r extra_so; do
            bins_to_scan+=("$extra_so")
        done < <(find "${PKG_DIR}/game/pgsql/lib" -name '*.so' -type f 2>/dev/null)

        # First scan the NEEDED entries of binaries (direct dependencies)
        local needed_libs=()
        for bin_file in "${bins_to_scan[@]}"; do
            while IFS= read -r lib_name; do
                needed_libs+=("$lib_name")
            done < <(readelf -d "$bin_file" 2>/dev/null | grep NEEDED | sed 's/.*\[\(.*\)\]/\1/')
        done

        # For each NEEDED library, find the system path and copy it (excluding glibc core libs and already bundled ones)
        local copied_count=0
        for lib_name in "${needed_libs[@]}"; do
            # Skip glibc core libraries
            if echo "$lib_name" | grep -qE "^(libc\.so|libm\.so|libdl\.so|libpthread\.so|librt\.so)"; then
                continue
            fi
            # Skip libraries already under pgsql/lib (our self-built libpq must not be overridden by the system version)
            if [ -f "${PKG_DIR}/game/pgsql/lib/${lib_name}" ]; then
                continue
            fi
            # Skip libraries already copied
            if [ -f "${PKG_DIR}/game/lib/${lib_name}" ]; then
                continue
            fi
            # Find the system path
            local lib_path
            lib_path="$(ldconfig -p 2>/dev/null | grep -F "$lib_name" | head -1 | sed 's/.*=> //')"
            if [ -z "$lib_path" ] || [ ! -f "$lib_path" ]; then
                # Also try searching standard paths directly
                lib_path="$(find /lib /usr/lib -name "$lib_name" 2>/dev/null | head -1)"
            fi
            if [ -n "$lib_path" ] && [ -f "$lib_path" ]; then
                cp "$lib_path" "${PKG_DIR}/game/lib/"
                copied_count=$((copied_count + 1))
                info "    Bundled: ${lib_name} ← ${lib_path}"

                # Recurse into this library's own NEEDED entries (transitive dependencies)
                while IFS= read -r transitive_lib; do
                    if echo "$transitive_lib" | grep -qE "^(libc\.so|libm\.so|libdl\.so|libpthread\.so|librt\.so)"; then
                        continue
                    fi
                    if [ -f "${PKG_DIR}/game/lib/${transitive_lib}" ] || [ -f "${PKG_DIR}/game/pgsql/lib/${transitive_lib}" ]; then
                        continue
                    fi
                    local t_path
                    t_path="$(ldconfig -p 2>/dev/null | grep -F "$transitive_lib" | head -1 | sed 's/.*=> //')"
                    if [ -z "$t_path" ] || [ ! -f "$t_path" ]; then
                        t_path="$(find /lib /usr/lib -name "$transitive_lib" 2>/dev/null | head -1)"
                    fi
                    if [ -n "$t_path" ] && [ -f "$t_path" ]; then
                        cp "$t_path" "${PKG_DIR}/game/lib/"
                        copied_count=$((copied_count + 1))
                        info "    Bundled: ${transitive_lib} ← ${t_path} (transitive dependency)"
                    fi
                done < <(readelf -d "$lib_path" 2>/dev/null | grep NEEDED | sed 's/.*\[\(.*\)\]/\1/')
            else
                warn "    Not found: ${lib_name} (must be installed on the target system)"
            fi
        done

        info "  Bundled ${copied_count} dynamic libraries into game/lib/"
    fi

    # ── macOS Gatekeeper: ad-hoc signing after library collection ─────────────
    # Key point: Homebrew dylibs carry original signatures that must be fully stripped before re-signing with a clean file.
    # Order: strip lib/ dylibs first (twice to ensure completeness) → sign other binaries → strip lib/ dylibs again
    # → finally clear quarantine. The target Mac's start.sh will re-sign lib/ dylibs.
    if [ "$OS" = "macos" ]; then
        # Step 1: ensure dylibs under lib/ are writable first (Homebrew sources may be read-only)
        if [ -d "${PKG_DIR}/game/lib" ]; then
            chmod -R u+w "${PKG_DIR}/game/lib/" 2>/dev/null || true
            # Fully strip the original Homebrew signatures (run twice to be safe)
            find "${PKG_DIR}/game/lib" -name '*.dylib' -exec codesign --remove-signature {} \; >/dev/null 2>&1 || true
            find "${PKG_DIR}/game/lib" -name '*.dylib' -exec codesign --remove-signature {} \; >/dev/null 2>&1 || true
            substep "Original signatures stripped from bundled dylibs"
        fi

        # Step 2: ad-hoc sign all binaries (including lib/ dylibs, which will be stripped again in the next step)
        substep "Ad-hoc signing all binaries ..."
        local signed=0
        while IFS= read -r -d '' f; do
            if codesign --force --sign - "$f" >/dev/null 2>&1; then signed=$((signed + 1))
            else warn "Signing failed: $f"
            fi
        done < <(find "${PKG_DIR}" -type f \( -perm -a=x -o -name '*.so' -o -name '*.dylib' \) -print0 2>/dev/null)
        info "  ✓ Signed ${signed} files"

        # Step 3: strip signatures from lib/ dylibs again (they will always be invalid after cross-machine transfer)
        find "${PKG_DIR}/game/lib" -name '*.dylib' -exec codesign --remove-signature {} \; >/dev/null 2>&1 || true

        # Step 4: clear all quarantine attributes
        xattr -rd com.apple.quarantine "${PKG_DIR}" || true
    fi

    # Verification
    echo ""
    substep "Verifying distribution integrity ..."
    local required=("game/bin/arkham-api" "game/bin/nginx" "game/pgsql/bin/postgres" "game/pgsql/bin/initdb" "game/pgsql/bin/pg_ctl" "game/pgsql/bin/pg_dump" "game/pgsql/bin/pg_restore" "game/frontend/dist/index.html" "game/start.sh" "game/update.sh")
    required+=("start-host.sh")
    if [ "$OS" = "linux" ]; then
        required+=("Start-Host.ps1")
    elif [ "$OS" = "macos" ]; then
        required+=("Start-ArkhamHorror.command" "Update-ArkhamHorror.command")
    fi
    local ok=true
    for f in "${required[@]}"; do
        [ -e "${PKG_DIR}/${f}" ] || { warn "  Missing: $f"; ok=false; }
    done
    [ "$ok" = true ] && info "  ✓ All core files are present" || die "  ✗ Distribution is incomplete"

    # Create empty card image directories (users can drop custom card images here)
    ensure_dir "${PKG_DIR}/cards"
    ensure_dir "${PKG_DIR}/cards_en"

    echo ""
    local sz; sz="$(du -sh "$PKG_DIR" | cut -f1)"
    info "  ✓ Distribution ready: ${PKG_DIR} ($sz)"
    echo ""
    info "Usage: cd ${PKG_NAME} && ./start-host.sh"
}

main "$@"
