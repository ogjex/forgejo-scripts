# Shared helpers, sourced by the other scripts. Needs: bash 4+, curl, jq.

die() { echo "$*" >&2; exit "${DIE_CODE:-1}"; }

# load_env: sources $ENV_FILE (default ./.env) and checks the basics
load_env() {
  # the config lives next to the real scripts (HERE is set by the caller), unless ENV_FILE says otherwise
  ENV_FILE="${ENV_FILE:-${HERE:?HERE must be set}/.env}"
  [ -f "$ENV_FILE" ] || die "missing $ENV_FILE (copy env.example to .env next to the scripts, or set ENV_FILE)"
  set -a; source "$ENV_FILE"; set +a
  local v
  for v in FORGEJO_URL FORGEJO_API_TOKEN; do
    [ -n "${!v:-}" ] || die "missing $v in $ENV_FILE"
  done
  API="${FORGEJO_URL%/}/api/v1"
}

# call METHOD PATH [json] -> sets API_CODE and API_BODY, exits only if the server is unreachable
call() {
  local method="$1" path="$2" body="${3:-}" out
  local args=(-sS -w '\n%{http_code}' -X "$method" -H "Authorization: token $FORGEJO_API_TOKEN")
  if [ -n "$body" ]; then args+=(-H 'Content-Type: application/json' -d @-); fi
  out=$(printf '%s' "$body" | curl "${args[@]}" "$API$path") || die "cannot reach $API"
  API_CODE=${out##*$'\n'}; API_BODY=${out%$'\n'*}
}
# must METHOD PATH [json] -> like call, but exits on a non-2xx status
must() {
  call "$@"
  case "$API_CODE" in 2*) ;; *) die "FAILED $1 $2 -> HTTP $API_CODE: $API_BODY" ;; esac
}

# names end up in URL paths, so only allow safe characters
safe_name() { [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]]; }

# read_names FILE -> one name per line; drops comments (#), blank lines, CRs and duplicates
read_names() {
  tr -d '\r' < "$1" | sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | awk 'NF && !seen[$0]++'
}
