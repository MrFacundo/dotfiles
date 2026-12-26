#!/usr/bin/env bash
set -uo pipefail

payload="$(cat)"
f="$(printf '%s' "$payload" | jq -r '.tool_response.filePath // .tool_input.file_path // empty')"
[ -n "$f" ] && [ -f "$f" ] || exit 0

case "${f##*/}" in
  Makefile|makefile) ;;
  *.*)
    case "${f##*.}" in
      sh|bash|zsh|lua|py|js|jsx|ts|tsx|go|rs|c|h|cc|cpp|hpp|java|rb|pl|php|vim|nix|toml|yaml|yml|conf|ini|css|scss|sql|tf|hcl) ;;
      *) exit 0 ;;
    esac ;;
  *) exit 0 ;;
esac

dir="$(dirname "$f")"
git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

if git -C "$dir" ls-files --error-unmatch "$f" >/dev/null 2>&1; then
  added="$(git -C "$dir" diff -U0 HEAD -- "$f" | sed -n 's/^+\([^+].*\)/\1/p')"
else
  added="$(cat "$f")"
fi
[ -n "$added" ] || exit 0

hits="$(printf '%s\n' "$added" | grep -nE '^[[:space:]]*(#|//|--|/\*|\*|;|<!--)' | head -20)"
[ -n "$hits" ] || exit 0

printf '%s' "$hits" | jq -Rs --arg f "$f" '{
  decision: "block",
  reason: ("Rule 6: comment lines added to \($f). Remove them unless the user asked for comments:\n" + .)
}'
