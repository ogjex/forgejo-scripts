#!/usr/bin/env bash
# Marks every repo in a text file as protected, by adding a topic (default: "protected").
# delete-repos.sh refuses to delete a repo that has this topic.
# NOTE: Forgejo has no "undeletable" setting; this only protects against delete-repos.sh.
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)"   # follow symlinks to the real folder
source "$HERE/forgejo-lib.sh"

usage() {
  cat <<'USAGE'
Usage:
  protect-repos.sh file=<path> [org=<org>] [mode=add|remove]
  protect-repos.sh help

  file=<path>   Text file with one repo name per line (# comments and blank lines allowed). Required
  org=<org>     Organisation of the repos.   Default: ORG from .env
  mode=add      Mark as protected (default).   mode=remove   Remove the mark again.

The mark is a repo topic, named by PROTECT_TOPIC in .env (default: protected).
Anyone with admin rights on a repo can still delete it in the web UI, or remove the topic.
USAGE
}

org=""; file=""; mode="add"
for arg in "$@"; do
  case "$arg" in
    -h|--help|help) usage; exit 0 ;;
    org=*)  org="${arg#org=}" ;;
    file=*) file="${arg#file=}" ;;
    mode=*) mode="${arg#mode=}" ;;
    *) echo "unknown argument: $arg" >&2; echo >&2; usage >&2; exit 2 ;;
  esac
done
[ -n "$file" ] || { echo "file=<path> is required" >&2; echo >&2; usage >&2; exit 2; }
[ -f "$file" ] || DIE_CODE=2 die "file not found: $file"
[ "$mode" = add ] || [ "$mode" = remove ] || DIE_CODE=2 die "mode must be add or remove"
load_env
ORG="${org:-${ORG:-}}"
[ -n "$ORG" ] || { echo "org=<org> is required (or set ORG in $ENV_FILE)" >&2; usage >&2; exit 2; }
topic="${PROTECT_TOPIC:-protected}"
safe_name "$ORG" || DIE_CODE=2 die "invalid org: '$ORG'"
[[ "$topic" =~ ^[a-z0-9][a-z0-9-]{0,34}$ ]] || DIE_CODE=2 die "invalid PROTECT_TOPIC '$topic' (lowercase letters, digits, dashes)"

mapfile -t names < <(read_names "$file")
[ "${#names[@]}" -gt 0 ] || DIE_CODE=2 die "no repo names in $file"
for n in "${names[@]}"; do safe_name "$n" || DIE_CODE=2 die "invalid repo name in $file: '$n'"; done

ok=0; failed=0
for n in "${names[@]}"; do
  if [ "$mode" = add ]; then call PUT "/repos/$ORG/$n/topics/$topic"; else call DELETE "/repos/$ORG/$n/topics/$topic"; fi
  case "$API_CODE" in
    2*) echo "ok       $n"; ok=$((ok+1)) ;;
    404) echo "NOT FOUND $n (or no permission)" >&2; failed=$((failed+1)) ;;
    *) echo "FAILED   $n -> HTTP $API_CODE: $API_BODY" >&2; failed=$((failed+1)) ;;
  esac
done
echo "Done: $ok ${mode}ed, $failed failed (topic '$topic', org '$ORG')"
[ "$failed" -eq 0 ]
