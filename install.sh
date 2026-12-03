#!/usr/bin/env bash
# Links the scripts of this folder into a directory that is already on your PATH,
# so you can run them from anywhere while they stay in this repo.
#   ./install.sh [install|uninstall|list]       BIN_DIR defaults to ~/.local/bin
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
cmd="${1:-install}"

usage() {
  cat <<'USAGE'
Usage: install.sh [install|uninstall|list]

  install     Symlink every script here into BIN_DIR, without the .sh (export-repos.sh -> export-repos).
  uninstall   Remove those symlinks again. Only links that point into this folder are touched.
  list        Show what is linked.

BIN_DIR defaults to ~/.local/bin; use e.g. BIN_DIR=~/bin ./install.sh to choose another one.
Existing files with the same name are never overwritten.
USAGE
}
case "$cmd" in install|uninstall|list) ;; help|-h|--help) usage; exit 0 ;; *) usage >&2; exit 2 ;; esac
[ "$cmd" != install ] || mkdir -p "$BIN_DIR"

for f in "$HERE"/*.sh; do
  base=$(basename "$f" .sh)
  case "$base" in forgejo-lib|install) continue ;; esac     # helpers, not commands
  link="$BIN_DIR/$base"
  ours=false; if [ -L "$link" ] && [ "$(readlink -f "$link")" = "$f" ]; then ours=true; fi
  case "$cmd" in
    install)
      if [ "$ours" = true ]; then echo "already linked  $link"
      elif [ -e "$link" ] || [ -L "$link" ]; then echo "SKIPPED         $link exists and is not a link to this repo" >&2
      else ln -s "$f" "$link"; echo "linked          $link -> $f"; fi ;;
    uninstall) if [ "$ours" = true ]; then rm "$link"; echo "removed         $link"; fi ;;
    list)      if [ "$ours" = true ]; then echo "$link -> $f"; fi ;;
  esac
done
if [ "$cmd" = install ]; then
  case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "warning: $BIN_DIR is not on your PATH" >&2 ;; esac
fi
