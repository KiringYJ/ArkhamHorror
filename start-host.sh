#!/bin/sh
# Launch the private host panel or an extracted offline distribution.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)

rebuild=false
browser=
data_dir=
offline=
action=
while [ "$#" -gt 0 ]; do
    option=$1
    shift
    case "$option" in
        --offline)
            if [ -n "$offline" ] || [ -z "${1-}" ]; then
                echo 'Supply one package directory after --offline.' >&2; exit 2
            fi
            offline=$(CDPATH= cd -- "$1" && pwd)
            shift ;;
        --status|--stop|--update)
            if [ -n "$action" ]; then echo 'Choose one offline action.' >&2; exit 2; fi
            action=$option ;;
        --rebuild) rebuild=true ;;
        --no-browser) browser=--no-browser ;;
        --data-dir)
            case "$data_dir:${1-}" in
                :/*) data_dir=$1; shift ;;
                *) echo 'Supply one absolute path after --data-dir.' >&2; exit 2 ;;
            esac ;;
        --help)
            echo 'Host panel: ./start-host.sh [--rebuild] [--no-browser] [--data-dir ABSOLUTE_PATH]'
            echo 'Offline: ./start-host.sh [--offline DIRECTORY] [--no-browser | --status | --stop | --update]'
            exit 0 ;;
        *) echo "Unknown option: $option. Use --help for usage." >&2; exit 2 ;;
    esac
done

if [ -z "$offline" ] && [ -f "$root/game/start.sh" ]; then offline=$root; fi
if [ -n "$offline" ]; then
    if [ "$rebuild" = true ] || [ -n "$data_dir" ] || { [ -n "$action" ] && [ -n "$browser" ]; }; then
        echo 'Invalid offline options. Use --help for usage.' >&2; exit 2
    fi
    cd "$offline"
    if [ ! -f game/start.sh ] || [ ! -f game/update.sh ]; then
        echo 'Select an extracted offline package containing game/.' >&2; exit 2
    fi
    if [ "$action" = --update ]; then
        exec bash game/update.sh "$offline"
    fi
    exec bash game/start.sh ${action:+"$action"} ${browser:+"$browser"}
fi
if [ -n "$action" ]; then echo 'Select a package with --offline DIRECTORY.' >&2; exit 2; fi
cd "$root"

manager=backend/arkham-host/bin/arkham-host
# Image selection and invitation policy must match the checkout.
for source in Images.hs Controller.hs Tunnel.hs Verify.hs; do
    if [ -f "$manager" ] && [ "backend/arkham-host/src/$source" -nt "$manager" ]; then
        rebuild=true
    fi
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

if [ "$rebuild" = true ] || [ ! -x "$manager" ]; then
    echo 'Building the Haskell host manager...'
    (
        cd backend/arkham-host
        stack build --copy-bins --local-bin-path bin
    )
fi
if [ -n "$data_dir" ]; then set -- --data-dir "$data_dir"; fi
exec "$manager" ${browser:+"$browser"} "$@"
