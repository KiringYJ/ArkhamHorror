#!/bin/sh
# Keep the image entrypoint (DB settings and locale catalog). Serve only
# this version's own bundles. Stale JS should not come from an unrelated site.
set -eu
source_file=/opt/arkham/src/backend/prod.nginxconf
test -f "$source_file"
case "${AH_ASSET_MODE:-online}" in
  online)
    # Variable-based resolution lets the game start while DNS is unavailable.
    printf '%s\n' 'set $room_asset_origin https://assets.arkhamhorror.app;' ;;
  offline)
    printf '%s\n' 'set $room_asset_origin http://unix:/tmp/arkham-assets-offline.sock:;' ;;
  *)
    echo 'Invalid Arkham Host asset mode' >&2
    exit 1 ;;
esac > /tmp/room-asset-origin.conf
sed -e '/^http {/a\
  access_log off;\
  include /opt/room-assets-http.conf;
' -e '/^    location @cdn_assets {/,/^    }/c\
    location @cdn_assets { return 404; }
' -e '/^    location \^~ \/mcp {/,/^    }/c\
    location ^~ /mcp { return 404; }
' -e '/^    location \^~ \/api {/a\
        error_log /dev/null;\
        proxy_read_timeout 3600s;
' -e '/^    location \/ {/i\
    include /opt/room-assets-server.conf;
' "$source_file" > /tmp/room-nginx.conf
nginx -t -c /tmp/room-nginx.conf
if [ "${1:-}" = "--supervise" ]; then
  # The VPS uses Bash and Docker restart policies. Exit when either service
  # fails so a surviving nginx cannot mask a dead game server.
  PORT=3002 /opt/arkham/bin/arkham-api &
  api=$!
  nginx -c /tmp/room-nginx.conf -g 'daemon off;' &
  proxy=$!
  trap 'kill "$api" "$proxy" 2>/dev/null || true; wait' EXIT
  trap 'exit 0' TERM INT
  wait -n
  exit 1
fi
PORT=3002 /opt/arkham/bin/arkham-api &
exec nginx -c /tmp/room-nginx.conf -g 'daemon off;'
