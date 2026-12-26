# Clean Arch - KDE system setup:

Dotfiles and setup scripts for an Arch + KDE Plasma machine

## Automated setup:

```sh
git clone https://github.com/MrFacundo/dotfiles.git ~/dotfiles
~/dotfiles/scripts/install.sh
```

```sh
./scripts/install.sh --list          # the steps, in order
./scripts/install.sh --skip aur      # skip one (repeatable)
./scripts/install.sh --only stow     # run one and stop
```

| Step | Does |
|---|---|
| `preflight` | git, curl, python, sudo; caches the sudo credential |
| `install_pacman_packages` | refreshes `archlinux-keyring`, installs `pacman_pkgs`; anything the repos do not carry is deferred to the AUR step |
| `install_yay` | builds yay from the AUR when it is missing |
| `install_aur_packages` | prompts, then installs `aur_pkgs` (`INSTALL_AUR=y` answers for a non-interactive run) |
| `install_lazyvim` | clones the LazyVim starter, skipped when already present |
| `update_kwinrc` | krohnkite, blur and focus settings, backing up `kwinrc` first |
| `setup_firefox_config` | links `~/.config/firefox` to the profile, enables custom CSS |
| `install_plasmoids` (`plasmoids`) | installs the third-party Plasma widgets the panel layout needs, at pinned tags |
| `run_stow` | backs up the files KDE writes on first login, then stows `shared` and `kde` |
| `enable_services` (`services`) | enables `bluetooth` and `docker` (system) and `syncthing` (user), adds you to the `docker` group |
| `gh_auth_login` | `gh auth login`, skipped when already authenticated |

Every step is idempotent. Package lists live in `scripts/packages.sh`.
Third-party Plasma widgets are pinned in `scripts/install-plasmoids.sh`.

## Manual setup:

### Install Yay:
```sh
cd
sudo pacman -S --needed git base-devel && git clone https://aur.archlinux.org/yay.git && cd yay && makepkg -si
```

### Install packages:

The lists are the `pacman_pkgs`, `aur_pkgs` and `flatpak_pkgs` arrays in
[`scripts/packages.sh`](scripts/packages.sh):

```sh
source scripts/packages.sh
yay -S "${pacman_pkgs[@]}" "${aur_pkgs[@]}"
flatpak install flathub "${flatpak_pkgs[@]}"
```

### Github setup

```sh
gh auth login
```

In case manual setup is needed:

```sh
ssh-keygen -t ed25519 -C "<EMAIL>"
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub
```
Manually add the key on GitHub.

### Clone this repository:

```sh
git clone git@github.com:MrFacundo/dotfiles.git
cd dotfiles
```

### Install OhMyZsh and plugins:
Run `scripts/ohMyZshInstall.sh`

### Install Lazyvim:

```sh
git clone https://github.com/LazyVim/starter ~/.config/nvim
rm -rf ~/.config/nvim/.git
```

### Stow: run inside the dotfiles directory

```sh
stow --no-folding -t $HOME shared kde
```

`shared` holds what both desktops use, `kde` the Plasma-only files, and
`hypr` the Hyprland ones.

### Extra configurations:
  
Adjust permissions for the Custom CSS extension:

```sh
  ccss
```

Add API keys for aichat at `~/.config/aichat/.env`:

```env
GEMINI_API_KEY=api_key_here
```

Still manual after the script:

- KDE Store KWin scripts and effects: krohnkite, geometry change (the panel
  widgets are installed by the `plasmoids` step)
- apply the Plasma global theme
- `ccss` for the VS Code custom CSS permissions
- printer, bluetooth and kdeconnect pairing
- first Timeshift snapshot

---

# Arch - Hyprland system setup:

Dotfiles and setup scripts for an Arch + Hyprland machine

## Automated setup:

```sh
git clone https://github.com/MrFacundo/dotfiles.git ~/dotfiles
~/dotfiles/scripts/install-hypr.sh
```

```sh
./scripts/install-hypr.sh --list          # the steps, in order
./scripts/install-hypr.sh --skip aur      # skip one (repeatable)
./scripts/install-hypr.sh --only stow     # run one and stop
```

| Step | Does |
|---|---|
| `shell` | Oh My Zsh and its plugins, zsh as the login shell |
| `pacman` | the repository lists below, plus `qemu-guest-agent` inside a VM |
| `yay` | builds yay from the AUR when it is missing |
| `aur` | the AUR list, in two transactions so a broken provider cannot take wayle and walker down with it |
| `flatpak` | the flathub remote, then the flatpaks |
| `lazyvim` | clones the LazyVim starter |
| `fonts` | copies `fonts/` into `~/.local/share/fonts` |
| `stow` | stows `shared` and `hypr`, adopting any real file already at one of their paths (`git diff` shows what it took) |
| `yazi` | `ya pkg install`, fetching the plugins pinned in the stowed `package.toml` |
| `elephant` | writes and starts walker's backend user unit |
| `services` | the system and user units, the docker group, and ufw with ssh and kdeconnect open |
| `session` | enables `ly@tty2` and clears any old tty1 autologin |

Every step is idempotent. Package lists live in `scripts/install-hypr.sh`, not
in `scripts/packages.sh`, so the two desktops stay independent.

## From nothing, on a VM:

```sh
scripts/vm/make-vm.sh
```

- serves `scripts/vm/provision.sh` to the Arch ISO over the libvirt bridge
- wipes `/dev/vda`, installs a minimal Arch
- arms a one-shot unit that runs `scripts/install-hypr.sh` on the first boot
- watch it with `virt-viewer --connect qemu:///system <guest>`

Bare metal, same ISO and script; disk, microcode and GPU driver are detected:

```sh
curl -fLO https://raw.githubusercontent.com/MrFacundo/dotfiles/main/scripts/vm/provision.sh
DISK=/dev/nvme0n1 bash provision.sh
```

## Manual setup:

### Install Yay:
```sh
cd
sudo pacman -S --needed git base-devel && git clone https://aur.archlinux.org/yay.git && cd yay && makepkg -si
```

### Install packages (Hyprland):

The lists are the package arrays at the top of
[`scripts/install-hypr.sh`](scripts/install-hypr.sh). Install them with the
script's own steps:

```sh
./scripts/install-hypr.sh --only pacman
./scripts/install-hypr.sh --only aur
./scripts/install-hypr.sh --only flatpak
```

### Clone this repository:

```sh
git clone git@github.com:MrFacundo/dotfiles.git
cd dotfiles
```

### Install OhMyZsh and plugins:
Run `scripts/ohMyZshInstall.sh`

### Install Lazyvim:

```sh
git clone https://github.com/LazyVim/starter ~/.config/nvim
rm -rf ~/.config/nvim/.git
```

### Stow: run inside the dotfiles directory

```sh
stow --no-folding -t $HOME shared hypr
```

### Session:

```sh
sudo systemctl enable ly@tty2.service
```

Still manual after the script:

- wallpaper: drop images into `~/wallpapers`; wpaperd rotates them
- GTK/Qt theming through nwg-look and qt6ct, palette in `leafcolors.md`
- `gh auth login`, and kdeconnect pairing with the phone
- the login shell changed to zsh: it takes effect at the next login
