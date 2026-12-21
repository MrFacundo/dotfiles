#!/usr/bin/env bash
# Rewrites README.md's package lists from scripts/packages.sh (KDE) and the
# arrays at the top of scripts/install-hypr.sh (Hyprland). Run after editing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/packages.sh"

README="$SCRIPT_DIR/../README.md"

pacman_list="${pacman_pkgs[*]}"
aur_list="${aur_pkgs[*]}"

# Sourcing install-hypr.sh would run the installer; its package block is
# array assignments only, so that slice alone is evaluated.
hypr_block="$(sed -n '/^# -* packages$/,/^# -* helpers$/p' "$SCRIPT_DIR/install-hypr.sh")"
if [ -z "$hypr_block" ]; then
  echo "no package block found in install-hypr.sh; its banner comments changed" >&2
  exit 1
fi
eval "$hypr_block"

hypr_pacman_list="$(printf '%s\n' \
  "${hypr_pkgs[@]}" "${wayle_service_pkgs[@]}" "${wayle_lib_pkgs[@]}" \
  "${app_pkgs[@]}" "${cli_pkgs[@]}" "${gui_pkgs[@]}" | sort -u | tr '\n' ' ')"
hypr_pacman_list="${hypr_pacman_list% }"
hypr_aur_list="$(printf '%s\n' "${aur_pkgs[@]}" "${elephant_pkgs[@]}" |
  sort -u | tr '\n' ' ')"
hypr_aur_list="${hypr_aur_list% }"

python3 - "$README" "$pacman_list" "$aur_list" "$hypr_pacman_list" "$hypr_aur_list" <<'PY'
import re
import sys

path, pacman_list, aur_list, hypr_pacman_list, hypr_aur_list = sys.argv[1:6]

with open(path) as f:
    content = f.read()

blocks = [
    ('Install Pacman packages:', pacman_list),
    ('Install AUR packages:', aur_list),
    ('Install Pacman packages (Hyprland):', hypr_pacman_list),
    ('Install AUR packages (Hyprland):', hypr_aur_list),
]

# A silent no-op means the lists drift apart unnoticed.
for heading, packages in blocks:
    pattern = r'### %s\n```sh\nyay -S [^`]*\n```' % re.escape(heading)
    replacement = '### %s\n```sh\nyay -S %s\n```' % (heading, packages)
    content, n = re.subn(pattern, lambda _m, r=replacement: r, content)
    if n != 1:
        print(f'no match for "{heading}" in {path}: found {n}', file=sys.stderr)
        print('the heading or its fenced block changed; fix the regex or the README',
              file=sys.stderr)
        raise SystemExit(1)

with open(path, 'w') as f:
    f.write(content)

print("README.md updated")
PY
