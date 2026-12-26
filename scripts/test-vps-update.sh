#!/usr/bin/env bash
# Exercise update against disposable PostgreSQL. Stub registry, Git transport and web.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
image=${1:?Pass a local postgres:14-alpine compatible image ID}
[[ "$image" =~ ^(sha256:)?[0-9a-f]{12,64}$ ]]
[[ $(docker context inspect --format '{{.Endpoints.docker.Host}}') == unix://* && ${DOCKER_HOST:-unix://} == unix://* ]]
scratch=$(mktemp -d /tmp/arkham-update.XXXXXXXX)
identity=$(stat -c '%d:%i' "$scratch")
export scratch ARKHAM_VPS_DATA="$scratch/data"
db=$(docker run -d --rm --pull never --network none --tmpfs /var/lib/postgresql/data \
  -v "$PWD/migrations:/check/migrations:ro" -v "$PWD/setup.sql:/check/setup.sql:ro" \
  -v "$PWD/migrate.sh:/check/migrate.sh:ro" -e POSTGRES_HOST_AUTH_METHOD=trust \
  -e POSTGRES_USER=arkham_pg_user -e POSTGRES_DB=arkham-horror-backend \
  --entrypoint docker-entrypoint.sh "$image" postgres)
[[ "$db" =~ ^[a-f0-9]{64}$ ]]
cleanup() {
  command docker stop "$db" >/dev/null
  [[ $(realpath -e "$scratch") == "$scratch" && $(stat -c '%d:%i' "$scratch") == "$identity" &&
     ! -L "$scratch/data" ]] || exit 1
  rm -f -- "$scratch/events" "$scratch/data/"{project,jwt,postgres,operation.lock,source,update.pending,deploy.log} "$scratch/data/"*.dump
  rmdir "$scratch/data/img" "$scratch/data" "$scratch"
}
trap cleanup EXIT
export db
for attempt in {1..60}; do
  docker exec "$db" pg_isready -qh 127.0.0.1 && break
  sleep 1
done
query() { command docker exec -i "$db" psql -XqAt -v ON_ERROR_STOP=1 -U arkham_pg_user -d arkham-horror-backend "$@"; }
migrate() { command docker exec -e PGHOST=127.0.0.1 "$db" sh /check/migrate.sh; }
migrate
query <<'SQL'
INSERT INTO users (username,email,password_digest) VALUES ('test','test@example.invalid','fixture');
INSERT INTO registration_invitations(code_digest,expires_at) VALUES ('fixture',now());
ALTER TABLE registration_invitations DROP COLUMN created_by;
DELETE FROM arkham_schema_migrations WHERE name='invitation_owners';
SQL
bash scripts/vps.sh init
target=$(git rev-parse HEAD)
previous=$(git rev-parse HEAD^)
export target previous
uname() { echo aarch64; }
git() {
  case "$1" in
    branch) echo main ;;
    status|fetch|merge) return 0 ;;
    merge-base) [[ "$3" == "$target" && "$4" == FETCH_HEAD ]] || command git "$@" ;;
    *) command git "$@" ;;
  esac
}
curl() {
  case "$*" in
    */runs/123/jobs)
      printf '{"jobs":[{"name":"Start the published pair in a fresh room","conclusion":"%s"}]}' "${startup:-success}" ;;
    *api.github.com*) printf '{"workflow_runs":[{"head_sha":"%s","id":123}]}' "$target" ;;
    *capabilities*) printf '{"schemaRevision":"%s"}' "$schema" ;;
    *) return 0 ;;
  esac
}
docker() {
  case "$1" in
    context) if [[ "$2" == inspect ]]; then echo unix:///fixture; else echo default; fi ;;
    --config)
      [[ -s "$2/config.json" && "$4" == unix:///fixture && "$5" == pull && "$7" == linux/arm64 ]]
      echo "$2" > "$scratch/config-path" ;;
    image) echo "$target|$schema" ;;
    inspect)
      if [[ "$scenario" == current ]] || grep -qx up "$scratch/events"; then echo "$target"; else echo "$previous"; fi ;;
    compose)
      shift 11
      echo "$1" >> "$scratch/events"
      case "$1" in
        ps) echo web ;;
        stop|up) return 0 ;;
        exec)
          shift 3
          if [[ "$scenario" == backup && "$1" == pg_restore ]]; then return 1; fi
          command docker exec -i "$db" "$@" ;;
        run)
          case "$scenario" in
            migration) return 1 ;;
            ledger) return 0 ;;
            changed) migrate; query -c "UPDATE users SET username='changed'" ;;
            *) migrate ;;
          esac ;;
        *) return 1 ;;
      esac ;;
    *) return 1 ;;
  esac
}
export -f git curl docker query migrate uname
export scenario
scenario=current
: > "$scratch/events"
for request in '' 'deploy main' 'deploy latest; id' "deploy $previous" "deploy $target extra"; do
  if SSH_ORIGINAL_COMMAND="$request" bash scripts/vps-ssh.sh </dev/null; then exit 1; fi
done
if startup=skipped SSH_ORIGINAL_COMMAND="deploy $target" bash scripts/vps-ssh.sh </dev/null; then exit 1; fi
[[ ! -s "$scratch/events" ]]
SSH_ORIGINAL_COMMAND='deploy latest' bash scripts/vps-ssh.sh </dev/null
[[ $(<"$scratch/events") == ps ]]
for scenario in current backup migration ledger success changed; do
  : > "$scratch/events"
  result=0
  SSH_ORIGINAL_COMMAND="deploy $target" bash scripts/vps-ssh.sh <<< $'fixture\nfixture-token' || result=$?
  if [[ "$scenario" != current ]]; then
    [[ -s "$scratch/config-path" && ! -e $(<"$scratch/config-path") ]]
    unlink "$scratch/config-path"
  fi
  case "$scenario" in
    current) [[ "$result" == 0 && $(<"$scratch/events") == ps ]] ;;
    success)
      [[ "$result" == 0 && ! -e "$scratch/data/update.pending" ]]
      grep -qx up "$scratch/events"
      [[ $(query -c 'SELECT created_by IS NULL FROM registration_invitations') == t ]]
      command docker exec "$db" createdb -U arkham_pg_user rehearsal
      archives=("$scratch/data/"*.dump)
      command docker exec -i "$db" pg_restore --exit-on-error --single-transaction -U arkham_pg_user -d rehearsal < "${archives[-1]}"
      [[ $(command docker exec "$db" psql -U arkham_pg_user -d rehearsal -Atc \
        "SELECT username FROM users WHERE NOT EXISTS (SELECT FROM arkham_schema_migrations WHERE name='invitation_owners')") == test ]] ;;
    *)
      [[ "$result" != 0 && -s "$scratch/data/update.pending" ]]
      if grep -qx up "$scratch/events"; then exit 1; fi
      if bash scripts/vps.sh update; then exit 1; fi
      unlink "$scratch/data/update.pending"
      if [[ "$scenario" == backup ]]; then
        if grep -qx run "$scratch/events"; then exit 1; fi
      else
        grep -qx run "$scratch/events"
      fi ;;
  esac
done
echo 'VPS update checks passed'
