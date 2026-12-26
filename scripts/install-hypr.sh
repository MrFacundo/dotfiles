#!/usr/bin/env bash
# Arch / Hyprland setup. Installs the Hyprland desktop and stows the configs
# from hypr/. Run by hand on a fresh Arch install, or unattended by the
# hypr-firstboot unit that scripts/vm/provision.sh arms.
#
#   ./scripts/install-hypr.sh                  every step, in order
#   ./scripts/install-hypr.sh --skip aur       skip a step (repeatable)
#   ./scripts/install-hypr.sh --only stow      run one step and stop
#   ./scripts/install-hypr.sh --list           show the steps
#
# Every step is idempotent. Package lists are copied from scripts/packages.sh,
# not sourced: the two desktops stay independent.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="${DOTFILES_DIR:-$(dirname "$SCRIPT_DIR")}"
STOW_PKGS=(shared hypr)

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as your normal user, not root: makepkg refuses to run as root" >&2
  exit 1
fi

# ---------------------------------------------------------------- packages

# compositor, session and shell
hypr_pkgs=(
  hyprland
  ly
  hyprlock
  hypridle
  wpaperd
  hyprpolkitagent
  hyprshot
  xdg-desktop-portal-hyprland
  xdg-desktop-portal-gtk
  xorg-xwayland
  qt5-wayland
  qt6-wayland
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
  libnotify
  fzf
  glib2
  nwg-look
  qt6ct
  kvantum
  jq
  mesa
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

# wayle's build-time libraries; wayle-bin pulls them itself
wayle_lib_pkgs=(
  gtk4
  gtk4-layer-shell
  gtksourceview5
  libpulse
  fftw
  libpipewire
)

# what the keybinds and window rules in hyprland.lua call
app_pkgs=(
  ghostty
  yazi
  htop
  pavucontrol
  bluetui
)

# the command line
cli_pkgs=(
  7zip
  aichat
  bat
  bc
  cava
  clang
  cmake
  cmatrix
  cowsay
  docker
  docker-compose
  eza
  fastfetch
  fd
  ffmpeg
  flatpak
  github-cli
  glow
  lazygit
  less
  man-db
  man-pages
  ncdu
  neovim
  npm
  python
  spotify-player
  starship
  syncthing
  tree
  ufw
  unrar
  unzip
  xdg-utils
  zoxide
  zsh
)

# graphical applications
gui_pkgs=(
  chromium
  firefox
  gthumb
  imv
  kdeconnect
  libreoffice-fresh
  musescore
  qbittorrent
  timeshift
  vlc
)

# host <-> guest integration, installed only inside a VM
vm_pkgs=(
  qemu-guest-agent
)

aur_pkgs=(
  wayle-bin
  walker-bin
  brave-bin
  cliamp
  visual-studio-code-bin
  wifitui-bin
)

flatpak_pkgs=(
  com.usebottles.bottles
  com.github.tchx84.Flatseal
  com.stremio.Stremio
)

# only the providers walker/config.toml queries; elephant-all-bin pulls all 26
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
  docker.service
  systemd-timesyncd.service
  fstrim.timer
)

user_units=(
  pipewire.service
  wireplumber.service
  syncthing.service
)

# ---------------------------------------------------------------- helpers

say() { echo "==> $*"; }

have() { command -v "$1" >/dev/null 2>&1; }

# pacman fails the whole transaction on one unknown name.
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
  # one slow mirror aborts the whole transaction; the cache makes a retry cheap
  local try
  for try in 1 2 3; do
    sudo pacman -S --needed --noconfirm --disable-download-timeout \
      "${available[@]}" && return 0
    echo "    pacman attempt $try failed; retrying in 10s"
    sleep 10
  done
  echo "    pacman failed three times" >&2
  return 1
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
  # an interrupted pacman leaves the lock behind; a live one holds the file open
  if [ -e /var/lib/pacman/db.lck ] && ! pgrep -x 'pacman|pacman-key' >/dev/null; then
    say "Removing a stale pacman lock left by an interrupted run"
    sudo rm -f /var/lib/pacman/db.lck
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
  # a stale keyring fails every signature check
  sudo pacman -Sy --needed --noconfirm archlinux-keyring ||
    echo "    keyring refresh failed; continuing"
  pacman_install "${hypr_pkgs[@]}" "${wayle_service_pkgs[@]}" \
    "${wayle_lib_pkgs[@]}" "${app_pkgs[@]}" "${cli_pkgs[@]}" "${gui_pkgs[@]}"
  if in_vm; then
    say "VM guest packages"
    pacman_install "${vm_pkgs[@]}"
  fi
}

# .zshenv puts ~/.local/bin on PATH
setup_login_shell() {
  say "Login shell"
  have zsh || sudo pacman -S --needed --noconfirm zsh
  RUNZSH=no CHSH=no bash "$SCRIPT_DIR/ohMyZshInstall.sh" ||
    echo "    Oh My Zsh install failed; re-run: scripts/ohMyZshInstall.sh"
  local zsh_path login_shell
  zsh_path="$(command -v zsh)"
  login_shell="$(getent passwd "$USER" | cut -d: -f7)"
  if [ "$login_shell" = "$zsh_path" ]; then
    echo "    zsh is already the login shell"
  else
    sudo chsh -s "$zsh_path" "$USER" && echo "    zsh set as the login shell"
  fi
}

# Super+V and finder's fallback both open nvim.
install_lazyvim() {
  say "LazyVim"
  if [ -f "$HOME/.config/nvim/lua/config/lazy.lua" ]; then
    echo "    already installed"
    return 0
  fi
  if [ -d "$HOME/.config/nvim" ]; then
    mv "$HOME/.config/nvim" "$HOME/.config/nvim.backup.$(date +%s)"
    echo "    moved the existing ~/.config/nvim aside"
  fi
  if git clone https://github.com/LazyVim/starter.git "$HOME/.config/nvim"; then
    rm -rf "$HOME/.config/nvim/.git"
    echo "    cloned the LazyVim starter"
  else
    echo "    clone failed; re-run: git clone https://github.com/LazyVim/starter.git ~/.config/nvim"
  fi
}

install_flatpak_packages() {
  if ! have flatpak; then
    say "flatpak not installed; skipping"
    return 0
  fi
  say "Flatpak packages"
  if ! flatpak remote-list | grep -q '^flathub\b'; then
    sudo flatpak remote-add --if-not-exists flathub \
      https://dl.flathub.org/repo/flathub.flatpakrepo
  fi
  sudo flatpak install --noninteractive flathub "${flatpak_pkgs[@]}" ||
    echo "    some flatpaks failed. Re-run: sudo flatpak install flathub ${flatpak_pkgs[*]}"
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
  # Two transactions: yay aborts the whole list on one failure. elephant first,
  # or walker-bin's 'elephant' dependency is met by the source build, which
  # conflicts with elephant-bin and takes every provider down with it.
  local group
  for group in elephant aur; do
    local -n pkgs="${group}_pkgs"
    say "AUR packages ($group): ${pkgs[*]}"
    yay -S --aur --needed --noconfirm --norebuild --noredownload \
      --noansweredit --noanswerdiff --answerclean N --sudoloop=true "${pkgs[@]}" ||
      echo "    some $group packages failed. Re-run: yay -S --aur --needed ${pkgs[*]}"
  done
}

install_fonts() {
  say "Fonts"
  # hypr/.config/wayle/config.toml asks for CaskaydiaMono Nerd Font Mono
  if [ -d "$DOTFILES_DIR/fonts" ]; then
    mkdir -p "$HOME/.local/share/fonts"
    cp -n "$DOTFILES_DIR"/fonts/*.ttf "$HOME/.local/share/fonts/" 2>/dev/null || true
    fc-cache -f >/dev/null 2>&1 || true
    echo "    copied $DOTFILES_DIR/fonts to ~/.local/share/fonts"
  fi
}

run_stow() {
  say "Stowing ${STOW_PKGS[*]} into $HOME"
  have stow || sudo pacman -S --needed --noconfirm stow

  # Written during this run -- oh-my-zsh and LazyVim create them -- so --adopt
  # would pull them into the repo over the tracked version.
  local backup="$DOTFILES_DIR/.stow_backups/$(date +%s)" p dest
  for p in "$HOME/.zshrc" "$HOME/.config/nvim/lua/config/keymaps.lua"; do
    [ -e "$p" ] && [ ! -L "$p" ] || continue
    [ -e "$DOTFILES_DIR/shared${p#"$HOME"}" ] || [ -e "$DOTFILES_DIR/hypr${p#"$HOME"}" ] || continue
    dest="$backup${p#"$HOME"}"
    mkdir -p "$(dirname "$dest")"
    cp -a "$p" "$dest"
    rm -rf "$p"
    echo "    removed $p (backup in $dest)"
  done

  # --adopt pulls a real file at one of our paths into the repo, git is the backup
  local pkg
  for pkg in "${STOW_PKGS[@]}"; do
    # .config/firefox/chrome is linked into the profile by setup_firefox
    if (cd "$DOTFILES_DIR" && stow --no-folding --adopt \
      --ignore='^\.config/firefox$' -t "$HOME" "$pkg"); then
      echo "    stowed $pkg"
      if ! git -C "$DOTFILES_DIR" diff --quiet -- "$pkg" 2>/dev/null; then
        echo "    it adopted files that differ from the repo. Review, then keep"
        echo "    or discard them:"
        echo "      git -C $DOTFILES_DIR diff -- $pkg"
        echo "      git -C $DOTFILES_DIR checkout -- $pkg"
      fi
    else
      echo
      echo "WARNING: stow reported conflicts on $pkg and overwrote nothing."
      echo "Remove the conflicting path it named, then re-run:"
      echo "  (cd \"$DOTFILES_DIR\" && stow --no-folding --adopt -t \"$HOME\" $pkg)"
    fi
  done

  # untracked stub for the per-machine overrides hyprland.lua loads last
  [ -e "$HOME/.config/hypr/local.lua" ] || {
    printf -- '-- Per-machine Hyprland overrides. Not tracked by the dotfiles repo.\n' \
      >"$HOME/.config/hypr/local.lua"
    echo "    created ~/.config/hypr/local.lua"
  }
}

setup_yazi_plugins() {
  if ! have ya; then
    say "yazi not installed; skipping its plugins"
    return 0
  fi
  if [ ! -f "$HOME/.config/yazi/package.toml" ]; then
    say "no ~/.config/yazi/package.toml; skipping yazi plugins"
    return 0
  fi
  say "Yazi plugins"
  ya pkg install ||
    echo "    ya pkg install failed; re-run it by hand"
}

setup_elephant() {
  if ! have elephant; then
    say "elephant not installed; skipping"
    return 0
  fi
  say "Elephant (walker backend)"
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
      # --no-block: a unit ordered after multi-user.target would wait on the
      # hypr-firstboot unit running this script, and deadlock
      sudo systemctl enable --now --no-block "$unit" && echo "    enabled $unit" ||
        echo "    could not enable $unit - check: systemctl status $unit"
    fi
  done

  # user units: --now needs a session bus that may not be up
  systemctl --user daemon-reload 2>/dev/null || true
  for unit in "${user_units[@]}"; do
    if ! systemctl --user list-unit-files --no-legend "$unit" 2>/dev/null | grep -q .; then
      echo "    $unit (user) not installed; skipping"
      continue
    fi
    if systemctl --user is-enabled --quiet "$unit" 2>/dev/null; then
      echo "    $unit (user) already enabled"
    else
      systemctl --user enable --now "$unit" >/dev/null 2>&1 &&
        echo "    enabled $unit (user)" ||
        echo "    could not enable $unit - check: systemctl --user status $unit"
    fi
  done

  # docker is useless until the next login either way, so no --now here
  if getent group docker >/dev/null 2>&1; then
    if id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
      echo "    $USER already in the docker group"
    else
      sudo usermod -aG docker "$USER" &&
        echo "    added $USER to the docker group (log out and back in to use it)"
    fi
  fi

  # ssh stays open: it is the only way into a guest with no session yet.
  if have ufw; then
    sudo ufw allow 22/tcp >/dev/null
    sudo ufw allow 1714:1764/tcp >/dev/null
    sudo ufw allow 1714:1764/udp >/dev/null
    if sudo ufw status | grep -q '^Status: active'; then
      echo "    ufw already active (ssh and kdeconnect allowed)"
    else
      sudo ufw --force enable >/dev/null &&
        echo "    enabled ufw (ssh and kdeconnect allowed)"
    fi
  fi

  # low battery warnings; the unit arrives with the stow step
  if [ -f "$HOME/.config/systemd/user/leaf-lowbat.service" ]; then
    systemctl --user daemon-reload
    systemctl --user enable leaf-lowbat.service >/dev/null 2>&1 &&
      echo "    enabled leaf-lowbat.service (user)"
  fi

  # writes walker's colour link, so nothing starts with a missing colors.css
  if [ -x "$HOME/.local/bin/leaf-theme" ]; then
    "$HOME/.local/bin/leaf-theme" apply >/dev/null 2>&1 &&
      echo "    applied the stored light/dark mode"
  fi
}

# Links the repo's chrome/ into the Firefox profile and turns on userChrome.css.
# Re-run by hand with --only firefox, e.g. after resetting the profile.
setup_firefox() {
  if ! have firefox; then
    say "Firefox not installed; skipping its CSS"
    return 0
  fi
  local base profile
  find_profile() {
    for base in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
      profile="$(find "$base" -maxdepth 1 -type d -name '*.default-release' 2>/dev/null | head -n1)"
      [ -n "$profile" ] && return 0
    done
    return 1
  }
  if ! find_profile; then
    say "Creating a Firefox profile (headless first run)"
    timeout 20 firefox --headless about:blank >/dev/null 2>&1 || true
    find_profile || {
      echo "    no Firefox profile found; open Firefox once, then: $0 --only firefox"
      return 0
    }
  fi

  say "Firefox CSS -> $profile"
  local chrome="$profile/chrome"
  if [ -e "$chrome" ] && [ ! -L "$chrome" ]; then
    mv "$chrome" "$chrome.backup.$(date +%s)"
  fi
  ln -sfn "$DOTFILES_DIR/shared/.config/firefox/chrome" "$chrome"

  local pref='user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);'
  grep -qxF "$pref" "$profile/user.js" 2>/dev/null || echo "$pref" >>"$profile/user.js"
}

setup_spicetify() {
  # AUR spotify repackages the official .deb from repository.spotify.com (the
  # same build Ubuntu's spotify-client ships): no compiling, installs to /opt/spotify
  if ! pacman -Qi spotify >/dev/null 2>&1; then
    if ! command -v yay >/dev/null 2>&1; then
      echo "==> yay not available; skipping Spotify and spicetify"
      return 0
    fi
    # makepkg verifies the .deb against Spotify's repo key; import the one the PKGBUILD names
    local fpr
    fpr="$(curl -fsSL 'https://aur.archlinux.org/cgit/aur.git/plain/.SRCINFO?h=spotify' |
      sed -n 's/^\tvalidpgpkeys = //p' | head -n1)"
    if [ -n "$fpr" ] && ! gpg --list-keys "$fpr" >/dev/null 2>&1; then
      curl -fsSL "https://download.spotify.com/debian/pubkey_${fpr: -16}.gpg" | gpg --import - ||
        echo "    importing Spotify's signing key failed"
    fi
    echo "==> Installing Spotify (AUR)"
    yay -S --aur --needed --noconfirm spotify || {
      echo "    Spotify install failed; re-run: yay -S spotify"
      return 0
    }
  fi

  # what the official installer does, minus its shell-rc edit and Marketplace
  # prompt: ~/.spicetify is on PATH via .zshenv, Marketplace is in the dotfiles
  local spicetify="$HOME/.spicetify/spicetify"
  if [ ! -x "$spicetify" ]; then
    echo "==> Installing spicetify"
    local tag
    tag="$(curl -fsSLo /dev/null -w '%{url_effective}' https://github.com/spicetify/cli/releases/latest)"
    tag="${tag##*/v}"
    mkdir -p "$HOME/.spicetify"
    curl -fsSL "https://github.com/spicetify/cli/releases/download/v$tag/spicetify-$tag-linux-amd64.tar.gz" |
      tar -xz -C "$HOME/.spicetify" || {
        echo "    spicetify download failed; see https://spicetify.app/docs/getting-started"
        return 0
      }
  fi

  local spotify_dir=/opt/spotify
  if [ ! -w "$spotify_dir/Apps" ]; then
    echo "==> Spicetify needs write access to $spotify_dir (sudo may prompt for password)"
    sudo chmod a+wr "$spotify_dir"
    sudo chmod a+wr -R "$spotify_dir/Apps"
  fi

  # config-xpui.ini is untracked: spicetify keeps per-machine state in it
  local prefs="$HOME/.config/spotify/prefs"
  "$spicetify" config \
    spotify_path "$spotify_dir" prefs_path "$prefs" \
    current_theme text color_scheme Spotify \
    inject_theme_js 1 inject_css 1 replace_colors 1 \
    experimental_features 1 custom_apps marketplace

  if [ ! -f "$prefs" ]; then
    echo "    Spotify has never been launched; open it, log in, wait a minute,"
    echo "    then run: spicetify backup apply"
    return 0
  fi

  echo "==> Applying spicetify theme"
  "$spicetify" backup apply ||
    echo "    spicetify backup apply failed; re-run manually once Spotify has run at least once"
}

setup_session() {
  say "Login session"
  if ! has_unit ly@.service; then
    echo "    ly not installed; skipping (pacman -S ly)"
    return 0
  fi

  # a tty1 autologin drop-in and a display manager both claim the session
  local autologin=/etc/systemd/system/getty@tty1.service.d/autologin.conf
  if [ -e "$autologin" ]; then
    sudo rm -f "$autologin"
    sudo systemctl daemon-reload
    echo "    removed the tty1 autologin drop-in"
  fi

  if grep -q 'exec Hyprland' "$HOME/.bash_profile" 2>/dev/null; then
    cp -a "$HOME/.bash_profile" "$HOME/.bash_profile.pre-hypr"
    sed -i '/^if \[\[ -z \$WAYLAND_DISPLAY && \$(tty) == \/dev\/tty1 \]\]; then$/,/^fi$/d' \
      "$HOME/.bash_profile"
    echo "    removed the 'exec Hyprland' block from ~/.bash_profile"
    echo "    (original kept as ~/.bash_profile.pre-hypr)"
  fi

  # ly draws in a tty; the getty on that tty is stopped by Conflicts= in the unit
  if systemctl is-enabled --quiet ly@tty2.service 2>/dev/null; then
    echo "    ly@tty2.service already enabled"
  else
    sudo systemctl enable ly@tty2.service && echo "    enabled ly@tty2.service"
  fi

  echo "    Hyprland appears as a session via /usr/share/wayland-sessions/hyprland.desktop"
}

print_manual_steps() {
  cat <<'EOT'

Setup complete. Log out and pick Hyprland at the display manager.

Still manual:
  - wallpaper: drop images into ~/wallpapers; wpaperd rotates them
  - GTK/Qt theming: nwg-look and qt6ct read the Leaf palette from
    leafcolors.md; neither is scripted here
  - gh auth login, and kdeconnect pairing with the phone
  - the login shell changed to zsh: it takes effect at the next login
EOT
}

# ---------------------------------------------------------------- driver

steps=(
  "shell:setup_login_shell"
  "pacman:install_pacman_packages"
  "yay:install_yay"
  "aur:install_aur_packages"
  "flatpak:install_flatpak_packages"
  "lazyvim:install_lazyvim"
  "fonts:install_fonts"
  "stow:run_stow"
  "yazi:setup_yazi_plugins"
  "firefox:setup_firefox"
  "elephant:setup_elephant"
  "spicetify:setup_spicetify"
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
