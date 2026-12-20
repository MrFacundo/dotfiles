#!/usr/bin/env bash
# Arch / Hyprland setup. Installs the desktop that replaces the KDE Plasma
# session and stows the configs from arch-hypr/.
#
#   ./scripts/install-hypr.sh                  every step, in order
#   ./scripts/install-hypr.sh --skip aur       skip a step (repeatable)
#   ./scripts/install-hypr.sh --only stow      run one step and stop
#   ./scripts/install-hypr.sh --list           show the steps
#
# Every step is idempotent; re-running picks up where it left off.
# scripts/install.sh, scripts/packages.sh and README.md belong to the KDE
# setup and are read-only here.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_DIR:-$(dirname "$SCRIPT_DIR")}"
STOW_PKG="arch-hypr"

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as your normal user, not root: makepkg refuses to run as root" >&2
  exit 1
fi

# ---------------------------------------------------------------- packages

# compositor, session, shell replacements for Plasma
hypr_pkgs=(
  hyprland
  sddm
  hyprlock
  hypridle
  hyprpaper
  hyprpolkitagent
  hyprshot
  xdg-desktop-portal-hyprland
  xdg-desktop-portal-gtk
  xorg-xwayland
  qt5-wayland
  qt6-wayland
  swaync
  wl-clipboard
  cliphist
  grim
  slurp
  satty
  brightnessctl
  playerctl
  mpv-mpris
  polkit
  gnome-keyring
  nwg-look
  qt6ct
  kvantum
  ttf-cascadia-code-nerd
  noto-fonts
  noto-fonts-emoji
  stow
)

# daemons the wayle modules read: battery, network, bluetooth, volume, power
wayle_service_pkgs=(
  bluez
  bluez-utils
  networkmanager
  upower
  power-profiles-daemon
  pipewire
  pipewire-pulse
  wireplumber
)

# build-time libraries wayle links against; wayle-bin pulls these itself,
# listing them keeps a source build working too
wayle_lib_pkgs=(
  gtk4
  gtk4-layer-shell
  gtksourceview5
  libpulse
  fftw
  libpipewire
)

# applications the keybinds in arch-hypr/.config/hypr/hyprland.lua call
app_pkgs=(
  ghostty
  yazi
  dolphin
  htop
)

aur_pkgs=(
  wayle-bin
  walker-bin
  wlogout
)

# Only the providers arch-hypr/.config/walker/config.toml queries: its
# `default` list plus every [[providers.prefixes]] entry. elephant-all-bin
# would instead pull all 26, including elephant-protonpass-bin, which drags
# in proton-pass-cli as a source build.
elephant_pkgs=(
  elephant-bin
  elephant-desktopapplications-bin
  elephant-calc-bin
  elephant-clipboard-bin
  elephant-files-bin
  elephant-runner-bin
  elephant-symbols-bin
  elephant-playerctl-bin
  elephant-bookmarks-bin
  elephant-websearch-bin
  elephant-bluetooth-bin
  elephant-menus-bin
  elephant-providerlist-bin
  elephant-unicode-bin
  elephant-windows-bin
  elephant-wireplumber-bin
)

# system units to enable
system_units=(
  NetworkManager.service
  bluetooth.service
  upower.service
  power-profiles-daemon.service
)

# ---------------------------------------------------------------- helpers

say() { echo "==> $*"; }

have() { command -v "$1" >/dev/null 2>&1; }

# pacman fails the whole transaction on one unknown name, so split the list
# against the sync database first and report what is missing.
pacman_install() {
  local available=() missing=() p
  for p in "$@"; do
    if pacman -Si "$p" >/dev/null 2>&1; then available+=("$p"); else missing+=("$p"); fi
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    echo "    not in the sync database, skipped: ${missing[*]}"
    echo "    (run 'sudo pacman -Sy' if the database is stale, or move them to aur_pkgs)"
  fi
  [ "${#available[@]}" -gt 0 ] || return 0
  sudo pacman -S --needed --noconfirm "${available[@]}"
}

has_unit() { systemctl list-unit-files --no-legend "$1" 2>/dev/null | grep -q .; }

in_vm() { systemd-detect-virt --quiet; }

# ---------------------------------------------------------------- steps

preflight() {
  local missing="" c
  for c in git curl sudo; do have "$c" || missing="$missing $c"; done
  if [ -n "$missing" ]; then
    say "Installing prerequisites:$missing"
    sudo pacman -S --needed --noconfirm git curl sudo
  fi
  if [ -z "${DOTFILES_SUDO_KEEPALIVE_PID:-}" ]; then
    sudo -v
    (
      while kill -0 "$$" 2>/dev/null; do
        sudo -n -v || exit
        sleep 30
      done
    ) &
    export DOTFILES_SUDO_KEEPALIVE_PID=$!
  fi
}

install_pacman_packages() {
  say "Repository packages"
  pacman_install "${hypr_pkgs[@]}" "${wayle_service_pkgs[@]}" \
    "${wayle_lib_pkgs[@]}" "${app_pkgs[@]}"
}

install_yay() {
  if have yay; then
    say "yay already installed"
    return 0
  fi
  say "Installing yay AUR helper"
  sudo pacman -S --needed --noconfirm git base-devel
  local tmpdir
  tmpdir=$(mktemp -d)
  if git clone https://aur.archlinux.org/yay.git "$tmpdir/yay" &&
    (cd "$tmpdir/yay" && makepkg -si --noconfirm); then
    rm -rf "$tmpdir"
  else
    rm -rf "$tmpdir"
    echo "yay build failed; AUR packages will be skipped" >&2
  fi
}

install_aur_packages() {
  if ! have yay; then
    say "yay not available; skipping AUR installs"
    return 0
  fi
  # Installed as two transactions: yay aborts the whole list on one failure,
  # so a broken provider cannot take wayle and walker down with it.
  local group
  for group in aur elephant; do
    local -n pkgs="${group}_pkgs"
    say "AUR packages ($group): ${pkgs[*]}"
    yay -S --aur --needed --noconfirm --norebuild --noredownload \
      --noansweredit --noanswerdiff --answerclean N --sudoloop=true "${pkgs[@]}" ||
      echo "    some $group packages failed. Re-run: yay -S --aur --needed ${pkgs[*]}"
  done
}

install_fonts() {
  say "Fonts"
  # arch-hypr/.config/wayle/config.toml asks for CaskaydiaMono Nerd Font Mono
  if [ -d "$DOTFILES_DIR/fonts" ]; then
    mkdir -p "$HOME/.local/share/fonts"
    cp -n "$DOTFILES_DIR"/fonts/*.ttf "$HOME/.local/share/fonts/" 2>/dev/null || true
    fc-cache -f >/dev/null 2>&1 || true
    echo "    copied $DOTFILES_DIR/fonts to ~/.local/share/fonts"
  fi
}

run_stow() {
  say "Stowing $STOW_PKG into $HOME"

  # A config this package owns but that a program already wrote as a real
  # file would make stow refuse the whole package.
  local backup paths p
  backup="$DOTFILES_DIR/.stow_backups/$(date +%s)-hypr"
  paths=(
    "$HOME/.config/wayle/config.toml"
    "$HOME/.config/walker/config.toml"
    "$HOME/.config/elephant/websearch.toml"
    "$HOME/.config/hypr/hyprland.lua"
    "$HOME/.config/swaync/config.json"
    "$HOME/.config/swaync/style.css"
    "$HOME/.config/wlogout/layout"
    "$HOME/.config/wlogout/style.css"
  )
  for p in "${paths[@]}"; do
    [ -e "$p" ] || continue
    [ -L "$p" ] && continue # already stowed, or pointed elsewhere on purpose
    mkdir -p "$backup/$(dirname "${p#"$HOME"/}")"
    cp -a "$p" "$backup/${p#"$HOME"/}"
    rm -f "$p"
    echo "    moved $p to $backup/${p#"$HOME"/}"
  done

  # A symlink left over from when these lived under home/ points at a path
  # that no longer exists.
  for p in "${paths[@]}"; do
    if [ -L "$p" ] && [ ! -e "$p" ]; then
      rm -f "$p"
      echo "    removed dangling symlink $p"
    fi
  done

  have stow || sudo pacman -S --needed --noconfirm stow
  if (cd "$DOTFILES_DIR" && stow --no-folding -t "$HOME" "$STOW_PKG"); then
    echo "    stow completed"
  else
    echo
    echo "WARNING: stow reported conflicts and overwrote nothing."
    echo "Remove the conflicting file it named, then re-run:"
    echo "  (cd \"$DOTFILES_DIR\" && stow --no-folding -t \"$HOME\" $STOW_PKG)"
  fi

  # hyprland.lua ends with pcall(require, "local"); a stub documents where
  # per-machine monitor and scale lines go. Untracked on purpose.
  [ -e "$HOME/.config/hypr/local.lua" ] || {
    printf -- '-- Per-machine Hyprland overrides. Not tracked by the dotfiles repo.\n' \
      >"$HOME/.config/hypr/local.lua"
    echo "    created ~/.config/hypr/local.lua"
  }
}

setup_elephant() {
  if ! have elephant; then
    say "elephant not installed; skipping"
    return 0
  fi
  say "Elephant (walker backend)"
  # writes and enables the user unit, without starting it
  elephant service enable || true
  systemctl --user start elephant.service ||
    echo "    could not start elephant.service - check: systemctl --user status elephant"
}

enable_services() {
  say "Services"
  local unit
  for unit in "${system_units[@]}"; do
    if [ "$unit" = "bluetooth.service" ] && [ ! -e /sys/class/bluetooth ]; then
      echo "    no bluetooth adapter; skipping $unit"
      continue
    fi
    if ! has_unit "$unit"; then
      echo "    $unit not installed; skipping"
      continue
    fi
    if systemctl is-enabled --quiet "$unit" 2>/dev/null; then
      echo "    $unit already enabled"
    else
      sudo systemctl enable --now "$unit" && echo "    enabled $unit" ||
        echo "    could not enable $unit - check: systemctl status $unit"
    fi
  done

  # host <-> guest clipboard, only meaningful under SPICE
  if in_vm && has_unit spice-vdagentd.service; then
    if systemctl is-enabled --quiet spice-vdagentd.service 2>/dev/null; then
      echo "    spice-vdagentd.service already enabled"
    else
      sudo systemctl enable --now spice-vdagentd.service &&
        echo "    enabled spice-vdagentd.service"
    fi
  fi
}

setup_session() {
  say "Login session"
  if ! has_unit sddm.service; then
    echo "    sddm not installed; skipping (install it, or use greetd)"
    return 0
  fi

  # provision.sh starts Hyprland from a tty1 autologin; a display manager
  # and that drop-in would both claim the session.
  local autologin=/etc/systemd/system/getty@tty1.service.d/autologin.conf
  if [ -e "$autologin" ]; then
    sudo rm -f "$autologin"
    sudo systemctl daemon-reload
    echo "    removed the tty1 autologin drop-in"
  fi

  # provision.sh also added an 'exec Hyprland' block to ~/.bash_profile for
  # that autologin; with a display manager it would start a second session
  # on any manual tty login.
  if grep -q 'exec Hyprland' "$HOME/.bash_profile" 2>/dev/null; then
    cp -a "$HOME/.bash_profile" "$HOME/.bash_profile.pre-hypr"
    sed -i '/^if \[\[ -z \$WAYLAND_DISPLAY && \$(tty) == \/dev\/tty1 \]\]; then$/,/^fi$/d' \
      "$HOME/.bash_profile"
    echo "    removed the 'exec Hyprland' block from ~/.bash_profile"
    echo "    (original kept as ~/.bash_profile.pre-hypr)"
  fi

  if systemctl is-enabled --quiet sddm.service 2>/dev/null; then
    echo "    sddm.service already enabled"
  else
    sudo systemctl enable sddm.service && echo "    enabled sddm.service"
  fi
  echo "    Hyprland appears as a session via /usr/share/wayland-sessions/hyprland.desktop"
}

print_manual_steps() {
  cat <<'EOT'

Setup complete. Log out and pick Hyprland at the display manager.

Keybinds (arch-hypr/.config/hypr/hyprland.lua) follow the KDE map:
  Super+Space      walker            (was KRunner)
  Alt+C / Alt+Z    clipboard history (was Klipper)
  Super+X          hyprlock          (was Lock Session)
  Super+Esc        wlogout           (was the powermenu script)
  Super+Return/C/B/D  ghostty / code / firefox / dolphin
  Print            region screenshot (was Spectacle)

Still manual:
  - wallpaper: set paths in ~/.config/hypr/hyprpaper.conf, or run
    scripts/setup-wallpaper.sh
  - GTK/Qt theming: nwg-look and qt6ct read the Leaf palette from
    leafcolors.md; neither is scripted here
  - inside a VM the wayle battery, brightness and bluetooth modules stay
    empty: no battery, no backlight and no adapter are emulated
EOT
}

# ---------------------------------------------------------------- driver

steps=(
  "pacman:install_pacman_packages"
  "yay:install_yay"
  "aur:install_aur_packages"
  "fonts:install_fonts"
  "stow:run_stow"
  "elephant:setup_elephant"
  "services:enable_services"
  "session:setup_session"
)

skip=()
only=""
original_args=("$@")

while [ "$#" -gt 0 ]; do
  case "$1" in
  --skip)
    skip+=("${2:?--skip needs a step name}")
    shift 2
    ;;
  --only)
    only="${2:?--only needs a step name}"
    shift 2
    ;;
  --list)
    for entry in "${steps[@]}"; do echo "${entry%%:*}"; done
    exit 0
    ;;
  -h | --help)
    sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
  *)
    echo "unknown argument: $1 (see --help)" >&2
    exit 1
    ;;
  esac
done

known_step() {
  local entry
  for entry in "${steps[@]}"; do [ "${entry%%:*}" = "$1" ] && return 0; done
  return 1
}

for name in ${skip[@]+"${skip[@]}"} "$only"; do
  [ -n "$name" ] || continue
  known_step "$name" || {
    echo "unknown step: $name (see --list)" >&2
    exit 1
  }
done

is_skipped() {
  local s
  for s in ${skip[@]+"${skip[@]}"}; do [ "$s" = "$1" ] && return 0; done
  return 1
}

preflight
trap 'kill "${DOTFILES_SUDO_KEEPALIVE_PID:-}" 2>/dev/null || true' EXIT

for entry in "${steps[@]}"; do
  name="${entry%%:*}"
  fn="${entry##*:}"
  if [ -n "$only" ] && [ "$only" != "$name" ]; then continue; fi
  if is_skipped "$name"; then
    echo "### skipping $name"
    continue
  fi
  "$fn"
done
[ -n "$only" ] || print_manual_steps
