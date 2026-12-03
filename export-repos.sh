#!/usr/bin/env bash
# Writes the names of all repos in an organisation to a text file, one per line.
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)"   # follow symlinks to the real folder
source "$HERE/forgejo-lib.sh"

usage() {
  cat <<'USAGE'
Usage:
  export-repos.sh [org=<org>] [file=<path>]
  export-repos.sh help

  org=<org>    Organisation to list.        Default: ORG from .env
  file=<path>  Output file (overwritten).   Default: repos-<org>.txt

Reads FORGEJO_URL and FORGEJO_API_TOKEN from the .env next to the real script (or the file named in $ENV_FILE).
USAGE
}

org=""; file=""
for arg in "$@"; do
  case "$arg" in
    -h|--help|help) usage; exit 0 ;;
    org=*)  org="${arg#org=}" ;;
    file=*) file="${arg#file=}" ;;
    *) echo "unknown argument: $arg" >&2; echo >&2; usage >&2; exit 2 ;;
  esac
done
load_env
ORG="${org:-${ORG:-}}"
[ -n "$ORG" ] || { echo "org=<org> is required (or set ORG in $ENV_FILE)" >&2; usage >&2; exit 2; }
safe_name "$ORG" || DIE_CODE=2 die "invalid org: '$ORG'"
file="${file:-repos-$ORG.txt}"

tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
for page in $(seq 1 200); do                       # stop at the first empty page
  must GET "/orgs/$ORG/repos?page=$page&limit=50"
  [ "$(echo "$API_BODY" | jq 'length')" -gt 0 ] || break
  echo "$API_BODY" | jq -r '.[].name' >> "$tmp"
done
sort -fu "$tmp" > "$file"
echo "Wrote $(wc -l < "$file" | tr -d ' ') repo names from '$ORG' to $file"
