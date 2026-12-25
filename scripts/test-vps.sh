#!/usr/bin/env bash
# Full local Docker check. No public listener, domain or registry login required.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
[[ "$(docker context inspect --format '{{.Endpoints.docker.Host}}')" == unix://* &&
   "${DOCKER_HOST:-unix://}" == unix://* ]] || { echo 'Use a local Linux Docker socket.' >&2; exit 1; }
parent=$(realpath -e -- "${TMPDIR:-/tmp}")
scratch=$(mktemp -d "$parent/arkham-vps.XXXXXXXX")
identity=$(stat -c '%d:%i' "$scratch")
export ARKHAM_VPS_DATA="$scratch/data"
export ARKHAM_VPS_PORT
ARKHAM_VPS_PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
vps() { bash scripts/vps.sh "$@"; }
vps init
project="ahvps$(<"$scratch/data/project")"
[[ "$project" =~ ^ahvps[0-9a-f]{12}$ ]]
revision=$(git rev-parse --verify --end-of-options "${ARKHAM_VPS_REF:-HEAD}")
filter="label=com.docker.compose.project=$project"
tags=("arkham-vps-migrate:$project-$revision" "arkham-vps-web:$project-$revision")
for tag in "${tags[@]}"; do
  if docker image inspect "$tag" >/dev/null 2>&1; then exit 1; fi
done
[[ -z "$(docker ps -aq --filter "$filter")$(docker network ls -q --filter "$filter")$(docker volume ls -q --filter "$filter")" ]]
echo "Testing $project on loopback port $ARKHAM_VPS_PORT"
declare -A ids
record() {
  local tag
  for tag in "${tags[@]}"; do
    if [[ -z "${ids[$tag]:-}" ]] && docker image inspect "$tag" >/dev/null 2>&1; then
      ids[$tag]=$(docker image inspect --format '{{.Id}}' "$tag")
      echo "$tag ${ids[$tag]}"
    fi
  done
}
cleanup() {
  record
  if [[ -n "$(docker ps -aq --filter "$filter")" ]]; then vps stop; fi
  for kind in container network volume; do
    if [[ "$kind" == container ]]; then
      resources=$(docker ps -aq --filter "$filter")
    else
      resources=$(docker "$kind" ls -q --filter "$filter")
    fi
    for id in $resources; do
      label='{{index .Labels "com.docker.compose.project"}}'
      if [[ "$kind" == container ]]; then label='{{index .Config.Labels "com.docker.compose.project"}}'; fi
      [[ "$(docker "$kind" inspect --format "$label" "$id")" == "$project" ]]
      docker "$kind" rm "$id"
    done
  done
  for tag in "${tags[@]}"; do
    [[ -n "${ids[$tag]:-}" ]] || continue
    [[ "$(docker image inspect --format '{{index .Config.Labels "io.arkhamhost.project"}}' "$tag")" == "$project" ]]
    [[ -z "$(docker ps -aq --filter "ancestor=${ids[$tag]}")" ]]
    [[ "$(docker image inspect --format '{{.Id}}' "$tag")" == "${ids[$tag]}" ]]
    docker image rm --no-prune "$tag"
  done
  [[ -z "$(docker ps -aq --filter "$filter")$(docker network ls -q --filter "$filter")$(docker volume ls -q --filter "$filter")$(docker image ls -q --filter "label=io.arkhamhost.project=$project")" ]]
  [[ "$scratch" == "$parent"/arkham-vps.* && ! -L "$scratch" && "$(realpath -e "$scratch")" == "$scratch" &&
     "$(stat -c '%d:%i' "$scratch")" == "$identity" ]]
  rm -rf -- "$scratch"
  echo "Removed $project test resources"
}
trap cleanup EXIT
if vps init 2>/dev/null; then exit 1; fi
vps build
record
vps up
vps status
web=$(docker ps -q --filter "$filter" --filter label=com.docker.compose.service=web)
db=$(docker ps -q --filter "$filter" --filter label=com.docker.compose.service=db)
[[ "$(docker port "$web")" == "3000/tcp -> 127.0.0.1:$ARKHAM_VPS_PORT" && -z "$(docker port "$db")" ]]
docker exec "$web" test -w /opt/arkham/src/frontend/dist/img/custom
base="http://127.0.0.1:$ARKHAM_VPS_PORT"
curl --noproxy '*' -fsS "$base/try-decks/wendy.json" >/dev/null
[[ "$(curl --noproxy '*' -sS -o /dev/null -w '%{http_code}' "$base/mcp")" == 404 ]]
vps bootstrap > "$scratch/invite"
python3 - "$base" "$scratch" <<'PY'
import json, secrets, sys, urllib.request, urllib.error, subprocess
from pathlib import Path
request = urllib.request.build_opener(urllib.request.ProxyHandler({}))
scratch = Path(sys.argv[2])
def call(method, path, payload=None, token=None, status=200):
    headers = {'Content-Type':'application/json', 'Accept':'application/json'}
    if token:
        headers['Authorization'] = 'Token ' + token
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(sys.argv[1]+'/api/v1/'+path, data=data, headers=headers, method=method)
    try:
        response = request.open(req, timeout=30)
    except urllib.error.HTTPError as err:
        response = err
    with response:
        assert response.status == status, (method, path, response.status, status)
        return json.loads(response.read() or 'null')
admin = dict(username='first',email='owner@example.com',password=secrets.token_hex(20))
guest = dict(username='guest',email='player@example.com',password=secrets.token_hex(20))
endpoint = 'admin/registration-invites'
assert call('POST','register',admin,status=403)['code']=='registrationInvitationRequired'
bootstrap = (scratch/'invite').read_text().strip().split('?invite=')[1]
token=call('POST','register',dict(admin,invitationCode=bootstrap))['token']
assert not call('GET','whoami',token=token)['admin']
assert subprocess.run(['bash','scripts/vps.sh','bootstrap'],capture_output=True).returncode
promote=['bash','scripts/vps.sh','promote']
assert subprocess.run(promote,input=b'wrong@example.com\n',capture_output=True).returncode
subprocess.run(promote,input=b'owner@example.com\n',check=True)
admin.pop('username')
token=call('POST','authenticate',admin)['token']
assert call('GET','whoami',token=token)['admin']
assert call('GET',endpoint,token=token)=={'enabled':True,'invitations':[]}
created=call('POST',endpoint,{},token)
code=created['code']
entry,=call('GET',endpoint,token=token)['invitations']
assert set(entry)=={'id','expiresAt'} and entry['id']==created['id']
call('DELETE',endpoint,{'id':entry['id']},token)
call('POST','register',dict(guest,invitationCode=code),status=403)
code=call('POST',endpoint,{},token)['code']
guest_token=call('POST','register',dict(guest,invitationCode=code))['token']
call('POST','register',dict(guest,invitationCode=code),status=403)
assert not call('GET',endpoint,token=token)['invitations']

def invite_ids(credential):
    return {entry['id'] for entry in call('GET',endpoint,token=credential)['invitations']}

guest_row,=call('GET','admin/users?q=guest',token=token)['users']
grant_endpoint=f"admin/users/{guest_row['id']}/features"
grant=dict(features=['registrationInvites'])
call('POST',endpoint,{},guest_token,status=403)
call('PUT',grant_endpoint,grant,guest_token,status=403)
assert call('PUT',grant_endpoint,grant,token)['features']==grant['features']
guest_profile=call('GET','whoami',token=guest_token)
assert not guest_profile['admin'] and 'registrationInvites' in guest_profile['features']
call('GET','admin/users',token=guest_token,status=403)
call('GET','api-keys',token=guest_token,status=403)
call('PUT',grant_endpoint,dict(features=[]),guest_token,status=403)

admin_invite=call('POST',endpoint,{},token)
guest_invite=call('POST',endpoint,{},guest_token)
assert invite_ids(guest_token)=={guest_invite['id']}
assert invite_ids(token)=={admin_invite['id'], guest_invite['id']}
call('DELETE',endpoint,{'id':admin_invite['id']},guest_token)
assert admin_invite['id'] in invite_ids(token)
call('DELETE',endpoint,{'id':guest_invite['id']},guest_token)
assert not invite_ids(guest_token)

friend=dict(username='friend',email='friend@example.com',password=secrets.token_hex(20))
delegated_link=call('POST',endpoint,{},guest_token)['code']
friend_token=call('POST','register',dict(friend,invitationCode=delegated_link))['token']
call('POST','register',dict(friend,invitationCode=delegated_link),status=403)

pending=call('POST',endpoint,{},guest_token)
assert call('PUT',grant_endpoint,dict(features=[]),token)['features']==[]
call('GET',endpoint,token=guest_token,status=403)
call('POST',endpoint,{},guest_token,status=403)
call('DELETE',endpoint,{'id':pending['id']},guest_token,status=403)
assert invite_ids(token)=={admin_invite['id']}
assert call('GET','whoami',token=friend_token)['username']==friend['username']
new_player=dict(username='new-player',email='new-player@example.com',password=secrets.token_hex(20))
call('POST','register',dict(new_player,invitationCode=pending['code']),status=403)
call('POST','register',dict(new_player,invitationCode=admin_invite['code']))
assert not invite_ids(token)

(scratch/'auth').write_text('Authorization: Token '+guest_token+'\n')
print('Verified closed registration, administrator bootstrap and delegated invitation permissions')
PY
vps backup
# Terminate only the API process in the disposable project's own web
# container. Docker must restart it even if nginx was still responding.
[[ "$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project"}}' "$web")" == "$project" ]]
previous=$(docker inspect --format '{{.RestartCount}}' "$web")
docker exec -i "$web" python3 - <<'PY'
import os, signal
from pathlib import Path
pids = [int(p.parent.name) for p in Path('/proc').glob('[0-9]*/comm')
        if p.read_text().strip() == 'arkham-api']
assert len(pids) == 1
os.kill(pids[0], signal.SIGTERM)
PY
for attempt in {1..60}; do
  if [[ $(docker inspect --format '{{.RestartCount}}' "$web") -gt "$previous" ]] &&
    curl --noproxy '*' -fsS --max-time 3 "$base/health" >/dev/null 2>&1; then
    echo 'Verified automatic service recovery'
    break
  fi
  sleep 1
done
[[ $(docker inspect --format '{{.RestartCount}}' "$web") -gt "$previous" ]]
curl --noproxy '*' -fsS --max-time 3 "$base/health" >/dev/null
vps stop
if vps backup >/dev/null 2>&1 || compgen -G "$scratch/data/*.partial" >/dev/null; then exit 1; fi
archives=("$scratch"/data/*.dump)
[[ ${#archives[@]} == 1 && -s "${archives[0]}" ]]
vps up
curl --noproxy '*' -fsS -H "@$scratch/auth" "$base/api/v1/whoami" | python3 -c 'import json,sys;assert json.load(sys.stdin)["username"]=="guest"'
echo 'VPS checks passed'
