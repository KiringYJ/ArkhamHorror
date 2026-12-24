#!/bin/sh
# Launch the private host panel from a checkout or a prebuilt bundle.
set -eu
cd "$(dirname "$0")"

rebuild=false
browser=
data_dir=
while [ "$#" -gt 0 ]; do
    option=$1
    shift
    case "$option" in
        --rebuild) rebuild=true ;;
        --no-browser) browser=--no-browser ;;
        --data-dir)
            case "$data_dir:${1-}" in
                :/*) data_dir=$1; shift ;;
                *) echo 'Supply one absolute path after --data-dir.' >&2; exit 2 ;;
            esac ;;
        --help) echo 'Usage: ./start-host.sh [--rebuild] [--no-browser] [--data-dir ABSOLUTE_PATH]'; exit 0 ;;
        *) echo "Unknown option: $option. Use --help for usage." >&2; exit 2 ;;
    esac
done

for file in index.html panel.js panel.css mark.svg; do
    if [ "$rebuild" = true ] || [ ! -f "frontend/dist-host/$file" ]; then
        echo 'Building the Vue host panel...'
        (
            cd frontend
            if [ ! -x node_modules/.bin/vite ]; then npm ci; fi
            npm run build:host
        )
        break
    fi
done

manager=backend/arkham-host/bin/arkham-host
if [ "$rebuild" = true ] || [ ! -x "$manager" ]; then
    echo 'Building the Haskell host manager...'
    (
        cd backend/arkham-host
        stack build --copy-bins --local-bin-path bin
    )
fi
if [ -n "$data_dir" ]; then set -- --data-dir "$data_dir"; fi
exec "$manager" ${browser:+"$browser"} "$@"
