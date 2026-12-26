#!/usr/bin/env bash
# Forced command for the dedicated Actions key. Never evaluate client input.
set -euo pipefail
umask 077
[[ ${SSH_ORIGINAL_COMMAND:-} =~ ^deploy\ (latest|[0-9a-f]{40})$ ]] || exit 64
export ARKHAM_EXPECTED_RELEASE="${BASH_REMATCH[1]}" GIT_TERMINAL_PROMPT=0
cd "$(dirname "$0")/.."
data="${ARKHAM_VPS_DATA:-$HOME/.local/share/arkham-vps}"
[[ "$data" == /* && -d "$data" && ! -L "$data" && -O "$data" && $(stat -c %a "$data") == 700 ]] || exit 1
# The repository has public Actions logs. Keep Docker, SQL and Git output private.
if bash scripts/vps.sh update </dev/null >>"$data/deploy.log" 2>&1; then
  echo "VPS update completed."
else
  echo "VPS update failed. Check the private deploy.log before retrying." >&2
  exit 1
fi
