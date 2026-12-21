#!/usr/bin/env bash
# Removes symlinks in $HOME that point into this repo but no longer resolve,
# and only when another stow package now holds the same path: what a file
# moved between packages leaves behind on a machine that pulls the move. The
# stow step then recreates them from the package that owns the file.
#
# Broken links whose file is gone from the repo entirely are left alone.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_DIR:-$(dirname "$SCRIPT_DIR")}"
PKGS=(shared kde hypr)

removed=0
kept=0
while IFS= read -r -d '' link; do
  target="$(readlink "$link")"
  # realpath -m normalises ../ without needing the path to exist
  abs="$(realpath -m "$(dirname "$link")/$target")"
  case "$abs" in
  "$DOTFILES_DIR"/*) ;;
  *) continue ;;
  esac
  rel="${abs#"$DOTFILES_DIR"/}"
  rel="${rel#*/}" # strip the package name
  found=""
  for pkg in "${PKGS[@]}"; do
    [ -e "$DOTFILES_DIR/$pkg/$rel" ] && found="$pkg" && break
  done
  if [ -n "$found" ]; then
    rm -f "$link"
    removed=$((removed + 1))
  else
    kept=$((kept + 1))
  fi
done < <(find "$HOME" -xdev -path "$DOTFILES_DIR" -prune -o -xtype l -print0 2>/dev/null)

echo "    removed $removed stale link(s); left $kept whose file is gone from the repo"
