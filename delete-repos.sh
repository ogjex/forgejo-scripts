#!/usr/bin/env bash
# PERMANENTLY deletes every repo listed in a text file. Dry run unless apply=yes.
# Repos with the protect topic (see protect-repos.sh) are always skipped.
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)"   # follow symlinks to the real folder
source "$HERE/forgejo-lib.sh"

usage() {
  cat <<'USAGE'
Usage:
  delete-repos.sh file=<path> [org=<org>] [apply=yes] [force=yes]
  delete-repos.sh help

  file=<path>   Text file with one repo name per line (# comments and blank lines allowed). Required
  org=<org>     Organisation of the repos.   Default: ORG from .env
  apply=yes     Really delete. Without it you only get a dry run that shows the plan.
  force=yes     Skip the confirmation question (needed when there is no terminal).

Deletion is permanent: Forgejo has no recycle bin. Repos carrying the protect topic
(PROTECT_TOPIC in .env, default "protected") are skipped. Names not found are reported and skipped.
USAGE
}

org=""; file=""; apply="no"; force="no"
for arg in "$@"; do
  case "$arg" in
    -h|--help|help) usage; exit 0 ;;
    org=*)   org="${arg#org=}" ;;
    file=*)  file="${arg#file=}" ;;
    apply=*) apply="${arg#apply=}" ;;
    force=*) force="${arg#force=}" ;;
    *) echo "unknown argument: $arg" >&2; echo >&2; usage >&2; exit 2 ;;
  esac
done
[ -n "$file" ] || { echo "file=<path> is required" >&2; echo >&2; usage >&2; exit 2; }
[ -f "$file" ] || DIE_CODE=2 die "file not found: $file"
load_env
ORG="${org:-${ORG:-}}"
[ -n "$ORG" ] || { echo "org=<org> is required (or set ORG in $ENV_FILE)" >&2; usage >&2; exit 2; }
topic="${PROTECT_TOPIC:-protected}"
safe_name "$ORG" || DIE_CODE=2 die "invalid org: '$ORG'"

mapfile -t names < <(read_names "$file")
[ "${#names[@]}" -gt 0 ] || DIE_CODE=2 die "no repo names in $file"
for n in "${names[@]}"; do safe_name "$n" || DIE_CODE=2 die "invalid repo name in $file: '$n'"; done

# ---- pass 1: read-only, decide what would happen -------------------------
to_delete=(); n_protected=0; n_missing=0; n_error=0
for n in "${names[@]}"; do
  call GET "/repos/$ORG/$n"
  case "$API_CODE" in
    200) ;;
    404) echo "not found  $n (skipped)"; n_missing=$((n_missing+1)); continue ;;
    *)   echo "ERROR      $n -> HTTP $API_CODE (skipped)" >&2; n_error=$((n_error+1)); continue ;;
  esac
  call GET "/repos/$ORG/$n/topics"
  if [ "$API_CODE" != 200 ]; then
    echo "ERROR      $n: cannot read topics, HTTP $API_CODE (skipped)" >&2; n_error=$((n_error+1)); continue
  fi
  if echo "$API_BODY" | jq -e --arg t "$topic" '(.topics // []) | index($t)' >/dev/null; then
    echo "PROTECTED  $n (skipped)"; n_protected=$((n_protected+1)); continue
  fi
  echo "delete     $n"; to_delete+=("$n")
done
echo
echo "Org '$ORG': ${#names[@]} listed, ${#to_delete[@]} to delete, $n_protected protected, $n_missing not found, $n_error errors"

if [ "$apply" != yes ]; then echo "Dry run only. Nothing was deleted. Add apply=yes to delete."; [ "$n_error" -eq 0 ]; exit; fi
[ "${#to_delete[@]}" -gt 0 ] || { echo "Nothing to delete."; [ "$n_error" -eq 0 ]; exit; }

# ---- confirmation --------------------------------------------------------
if [ "$force" != yes ]; then
  [ -t 0 ] || die "no terminal to ask for confirmation; use force=yes to skip the question"
  read -r -p "This PERMANENTLY deletes ${#to_delete[@]} repos in '$ORG'. Type the org name to continue: " answer
  [ "$answer" = "$ORG" ] || die "aborted, nothing deleted"
fi

# ---- pass 2: delete ------------------------------------------------------
deleted=0; failed=0
for n in "${to_delete[@]}"; do
  call DELETE "/repos/$ORG/$n"
  case "$API_CODE" in
    2*) echo "deleted    $n"; deleted=$((deleted+1)) ;;
    *)  echo "FAILED     $n -> HTTP $API_CODE: $API_BODY" >&2; failed=$((failed+1)) ;;
  esac
done
echo "Done: $deleted deleted, $failed failed"
[ "$failed" -eq 0 ] && [ "$n_error" -eq 0 ]
