#!/bin/bash

PORT=3002 /opt/arkham/bin/arkham-api &

config=/opt/arkham/src/backend/prod.nginxconf
if [[ -n "${ARKHAM_BUNDLE_HOST:-}" ]]; then
  if [[ ! "$ARKHAM_BUNDLE_HOST" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]]; then
    echo "ARKHAM_BUNDLE_HOST must be a hostname" >&2
    exit 1
  fi
  generated=$(mktemp) || exit 1
  sed -e '/^    location @cdn_assets {/,/^    }/s/return 404;/proxy_pass https:\/\/'"$ARKHAM_BUNDLE_HOST"';/' "$config" > "$generated" || exit 1
  config=$generated
fi
nginx -c "$config" -g 'daemon off;'
