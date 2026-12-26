# Sourced only by the locked "update" operation in vps.sh.
select_release() {
  [[ ! -e "$data/update.pending" && ! -L "$data/update.pending" ]] ||
    die "Previous update incomplete. Inspect update.pending and the backup before recovery."
  [[ -z ${ARKHAM_VPS_REF:-} && $(git branch --show-current) == main ]] ||
    die "Automatic updates require main without ARKHAM_VPS_REF."
  local changes release run
  changes=$(git status --porcelain)
  [[ -z "$changes" ]] || die "Use a clean, dedicated VPS checkout."
  # Ignore manual publications, unfinished builds and failed startup tests.
  release=$(curl -fsS --max-time 30 \
    'https://api.github.com/repos/KiringYJ/ArkhamHorror/actions/workflows/publish-image.yml/runs?branch=main&event=push&status=success&per_page=1' |
    python3 -c 'import json,sys; r=json.load(sys.stdin)["workflow_runs"][0]; print(r["head_sha"], r["id"])')
  read -r revision run <<< "$release"
  [[ "$revision" =~ ^[0-9a-f]{40}$ && "$run" =~ ^[0-9]+$ ]] || die "Invalid release revision."
  [[ ${ARKHAM_EXPECTED_RELEASE:-latest} == latest || "$ARKHAM_EXPECTED_RELEASE" == "$revision" ]] ||
    die "The triggering build is no longer the latest successful publication."
  # A successful publication workflow can have skipped the startup job.
  curl -fsS --max-time 30 "https://api.github.com/repos/KiringYJ/ArkhamHorror/actions/runs/$run/jobs" |
    python3 -c 'import json,sys
jobs = json.load(sys.stdin)["jobs"]
if not any(j["name"] == "Start the published pair in a fresh room" and j["conclusion"] == "success" for j in jobs):
    sys.exit("Published Host startup did not pass.")'
  git fetch --no-tags origin refs/heads/main
  git merge-base --is-ancestor "$revision" FETCH_HEAD || die "Release is outside origin/main."
  if git merge-base --is-ancestor "$revision" HEAD && [[ "$revision" != "$(git rev-parse HEAD)" ]]; then
    die "Checkout is ahead of the published release."
  fi
  git merge-base --is-ancestor HEAD "$revision" || die "Cannot fast-forward to release."
}

running_revision() {
  local web
  web=$(compose ps -q --status running web) || return 1
  [[ -n "$web" ]] || return 1
  docker inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$web"
}

ledger() {
  sql -c 'SELECT name FROM public.arkham_schema_migrations ORDER BY name COLLATE "C"'
}

# Reuse the original table list so a dropped table fails even if it was empty.
# Sort row hashes to include duplicates without relying on primary keys or heap order.
snapshot_queries() {
  sql <<'SQL'
SELECT format(
  'SELECT %L, sha256(convert_to((%s)::text, ''UTF8'')) FROM public.%I t ORDER BY 2;',
  tablename,
  CASE WHEN tablename = 'registration_invitations'
    THEN 'jsonb_build_object(''created_by'', NULL) || to_jsonb(t)'
    ELSE 'to_jsonb(t)' END,
  tablename)
FROM pg_tables
WHERE schemaname = 'public' AND tablename <> 'arkham_schema_migrations'
ORDER BY tablename COLLATE "C";
SQL
}

fingerprint() {
  sql <<< "$queries" | sha256sum
}

prepare_update() {
  local current applied unknown
  current=$(running_revision) || die "Expected an existing running VPS."
  [[ "$current" =~ ^[0-9a-f]{40}$ ]] || die "Missing current revision."
  if [[ -f "$data/adopt-revision" && $(<"$data/adopt-revision") == "$current" ]]; then
    echo "Adopting an operator-verified local build."
  else
    git merge-base --is-ancestor "$current" "$revision" || die "Refusing a downgrade or unrelated release."
  fi
  if [[ "$current" == "$revision" ]]; then
    echo "Already running $revision."
    exit 0
  fi
  if [[ "$AH_PLATFORM" == linux/arm64 ]]; then
    build_pair
  else
    docker pull --platform linux/amd64 "$AH_MIGRATE"
    docker pull --platform linux/amd64 "$AH_WEB"
  fi
  verify_pair
  expected=$(git show "$revision":migrations/sqitch.plan |
    awk 'NF && $1 !~ /^[%#]/ {print $1}' | LC_ALL=C sort)
  applied=$(ledger)
  [[ -n "$expected" && -n "$applied" ]] || die "Missing migration plan or history."
  unknown=$(LC_ALL=C comm -23 <(printf '%s\n' "$applied") <(printf '%s\n' "$expected"))
  [[ -z "$unknown" ]] || die "Database contains unknown migrations."
  queries=$(snapshot_queries)
  [[ -n "$queries" ]] || die "No application tables to verify."
  printf '%s -> %s\n' "$current" "$revision" > "$data/update.pending"
  compose stop --timeout 45 web
  before=$(fingerprint)
}

apply_update() {
  git merge --ff-only "$revision"
  [[ "$(git rev-parse HEAD)" == "$revision" ]] || die "Unexpected checkout revision."
  compose run --rm --no-deps --pull never -T migrate </dev/null
  local actual after
  actual=$(ledger)
  [[ "$actual" == "$expected" ]] || die "Migration ledger differs from the release plan."
  after=$(fingerprint)
  [[ "$before" == "$after" ]] || die "Protected player data changed during migration."
  if [[ "$AH_PLATFORM" == linux/arm64 ]]; then
    echo local > "$data/source"
  else
    echo release > "$data/source"
  fi
  trap 'compose stop --timeout 45 web' EXIT
  compose up -d --no-deps --force-recreate --no-build --pull never web
}
