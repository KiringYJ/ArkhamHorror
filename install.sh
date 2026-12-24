#!/usr/bin/env bash
#
# Arkham Horror LCG — one-shot installer
#
# Usage (no git required):
#   curl -fsSL https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/zh-tw-windows-v1.2.1/install.sh | bash
#
# What this does:
#   1. Creates an arkham-horror/ directory
#   2. Downloads the upgrader and uses it to install and start the services
#   3. Optionally caches card images via Docker
#
set -euo pipefail

REPO_RAW="https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/${ARKHAM_SOURCE_REF:-zh-tw-windows-v1.2.1}"
INSTALL_DIR="${ARKHAM_INSTALL_DIR:-arkham-horror}"

# ── Helpers ──────────────────────────────────────────────────────────────────

info()    { printf '\033[0;32m==> %s\033[0m\n' "$*"; }
warn()    { printf '\033[0;33mWARN: %s\033[0m\n' "$*" >&2; }
die()     { printf '\033[0;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

command -v docker >/dev/null 2>&1 || die "Docker is not installed. Get it from https://www.docker.com/"
docker info >/dev/null 2>&1      || die "Docker daemon is not running. Please start Docker and try again."

# Detect whether we are running interactively (e.g. piped from curl)
is_interactive() {
  [ -t 0 ] && [ -t 1 ]
}

# ── Setup directory ───────────────────────────────────────────────────────────

info "Preparing $INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

# ── Download required files ───────────────────────────────────────────────────

info "Downloading upgrade.sh"
staged="$(mktemp ./upgrade.sh.XXXXXX)"
trap 'rm -f -- "$staged"' EXIT
curl -fsSL "$REPO_RAW/upgrade.sh" -o "$staged"
bash -n "$staged"
chmod +x "$staged"
mv -f "$staged" upgrade.sh
ARKHAM_INSTALL_BOOTSTRAP=1 ARKHAM_SKIP_SELF_UPDATE=1 bash ./upgrade.sh

# ── Optionally fetch images ───────────────────────────────────────────────────

fetch_target=""

if is_interactive; then
  echo ""
  echo "Images are served from the CDN by default — local download is optional."
  echo ""
  echo "  en       English only (~1.3 GB)  ← recommended"
  echo "  en+fr    English + French"
  echo "  en+es    English + Spanish"
  echo "  en+ita   English + Italian"
  echo "  en+ko    English + Korean"
  echo "  en+zh    English + Chinese"
  echo "  all      Everything (~2.9 GB)"
  echo ""
  printf "Download images now? Enter a target above, or press Enter to skip: "
  read -r fetch_target </dev/tty
else
  warn "Non-interactive mode (curl | bash): skipping image download."
  warn "Images will load from the CDN automatically until you fetch them locally."
  warn "To fetch English images and switch to local serving:"
  warn "  cd $INSTALL_DIR && docker compose --profile fetch-images run --rm fetch-images && docker compose restart web"
  warn "To fetch English + a language (e.g. French):"
  warn "  cd $INSTALL_DIR && docker compose --profile fetch-images run --rm fetch-images en+fr && docker compose restart web"
fi

if [ -n "$fetch_target" ]; then
  info "Fetching images: $fetch_target (this may take a while)..."
  docker compose --profile fetch-images run --rm fetch-images "$fetch_target"
  docker compose restart web
fi

echo ""
echo "Installation complete!"
echo ""
echo "  App:     http://localhost:3000"
echo ""
echo "  Stop:    cd $INSTALL_DIR && docker compose down"
echo "  Restart: cd $INSTALL_DIR && docker compose restart web"
echo "  Upgrade: cd $INSTALL_DIR && ./upgrade.sh   # pulls images, runs migrations, re-syncs local images"
echo ""
if [ -z "$fetch_target" ]; then
  echo "Images are currently loading from the CDN."
  echo ""
  echo "To fetch images locally (English only, ~1.3 GB) and switch to local serving:"
  echo "  cd $INSTALL_DIR && docker compose --profile fetch-images run --rm fetch-images && docker compose restart web"
  echo ""
  echo "To include a language (e.g. French):"
  echo "  cd $INSTALL_DIR && docker compose --profile fetch-images run --rm fetch-images en+fr && docker compose restart web"
  echo ""
else
  echo "Run 'docker compose restart web' any time to pick up newly fetched images."
  echo ""
fi
