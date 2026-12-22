#!/bin/sh
# Keep the image entrypoint (DB settings and locale catalog). Serve only
# this version's own bundles. Stale JS should not come from an unrelated site.
set -eu
source_file=/opt/arkham/src/backend/prod.nginxconf
test -f "$source_file"
sed -e '/^http {/a\
  access_log off;
' -e '/^    location @cdn_assets {/,/^    }/c\
    location @cdn_assets { return 404; }
' -e '/^    location \^~ \/mcp {/,/^    }/c\
    location ^~ /mcp { return 404; }
' -e '/^    location \^~ \/api {/a\
        proxy_read_timeout 3600s;
' "$source_file" > /tmp/room-nginx.conf
nginx -t -c /tmp/room-nginx.conf
PORT=3002 /opt/arkham/bin/arkham-api &
exec nginx -c /tmp/room-nginx.conf -g 'daemon off;'
