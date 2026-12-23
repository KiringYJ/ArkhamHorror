#!/usr/bin/env bash
#
# Pre-commit hook: checks if image-manifest.json is out of date.
#
# If image files under frontend/public/img/ have been added, removed, or
# renamed without updating frontend/image-manifest.json, this hook blocks the commit.
#
# Install: make install-hooks
#

set -euo pipefail

manifest=frontend/image-manifest.json
# Custom art written by the dev server is local-only and never in the manifest.
if [ -n "$(git diff --cached --name-only -- frontend/public/img/ ':(exclude)frontend/public/img/custom/')" ] \
  && [ -z "$(git diff --cached --name-only -- "$manifest")" ]; then
  echo ""
  echo "⚠️  IMAGE MANIFEST OUT OF DATE"
  echo ""
  echo "You have staged changes to image files but $manifest"
  echo "has not been updated."
  echo ""
  echo "Run the following to fix:"
  echo ""
  echo "  make sync-and-manifest"
  echo "  git add $manifest"
  echo ""
  echo "Or to regenerate the manifest only (if images are already on S3):"
  echo ""
  echo "  make generate-manifest"
  echo "  git add $manifest"
  echo ""
  echo "To skip this check: git commit --no-verify"
  echo ""
  exit 1
fi
