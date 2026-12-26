#!/usr/bin/env bash
# Runs INSIDE the Arch live ISO, through make-vm.sh's script= kernel parameter.
# Wipes the target disk, installs a minimal Arch, and arms a one-shot unit that
# runs scripts/install-hypr.sh on the first boot. Bare metal runs it by hand:
#
#   curl -fLO https://raw.githubusercontent.com/MrFacundo/dotfiles/main/scripts/vm/provision.sh
#   DISK=/dev/nvme0n1 bash provision.sh
set -euxo pipefail
systemctl is-system-running --wait || true

REPO=${REPO:-https://github.com/MrFacundo/dotfiles.git}

# ---------------------------------------------------------------- identity

ask() { # var prompt regex default
  local v
  while :; do
    read -rp "$2" v
    [ -z "$v" ] && v=$4
    [[ $v =~ $3 ]] && break
    printf '  not a valid %s\n' "$1" >&2
  done
  printf -v "$1" '%s' "$v"
}

askpass() { # var
  local a b
  while :; do
    read -rsp 'password: ' a && echo
    read -rsp 'password again: ' b && echo
    [ -n "$a" ] && [ "$a" = "$b" ] && break
    echo '  empty or mismatched' >&2
  done
  printf -v "$1" '%s' "$a"
}

if [ -t 0 ] && [ -z "${NONINTERACTIVE:-}" ] && ! systemd-detect-virt --quiet; then
  set +x
  [ -n "${HOST:-}" ] ||
    ask HOST 'hostname [archhypr]: ' '^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$' archhypr
  [ -n "${NEWUSER:-}" ] ||
    ask NEWUSER 'username [facu]: ' '^[a-z_][a-z0-9_-]{0,31}$' facu
  [ -n "${PASS:-}" ] || askpass PASS
  set -x
fi

HOST=${HOST:-archhypr}
NEWUSER=${NEWUSER:-facu}
PASS=${PASS:-test}

# ---------------------------------------------------------------- hardware

# /dev/vda in a VM, the largest non-removable disk otherwise.
if [ -z "${DISK:-}" ]; then
  if [ -b /dev/vda ]; then
    DISK=/dev/vda
  else
    DISK=$(lsblk -dpnbo NAME,SIZE,TYPE,RM |
      awk '$3=="disk" && $4==0 {print $2, $1}' | sort -rn | head -1 | cut -d' ' -f2)
  fi
fi
[ -b "${DISK:?no disk found; pass DISK=/dev/...}" ]

case "$(grep -m1 '^vendor_id' /proc/cpuinfo)" in
*AuthenticAMD*) ucode=amd-ucode ;;
*) ucode=intel-ucode ;;
esac

# the vulkan driver is per vendor
gpu_pkgs=(mesa)
guest_pkgs=()
if systemd-detect-virt --quiet; then
  guest_pkgs=(qemu-guest-agent)
else
  gpus=$(lspci -nn | grep -iE 'vga|3d controller' || true)
  case "$gpus" in *[Ii]ntel*) gpu_pkgs+=(vulkan-intel) ;; esac
  case "$gpus" in *[Aa][Mm][Dd]* | *[Aa][Tt][Ii]*) gpu_pkgs+=(vulkan-radeon) ;; esac
  case "$gpus" in *NVIDIA* | *nVidia*) gpu_pkgs+=(nvidia-open nvidia-prime) ;; esac
fi

# ---------------------------------------------------------------- disk

sgdisk -Z "$DISK"
sgdisk -n1:0:+1G -t1:ef00 -c1:EFI -n2:0:0 -t2:8304 -c2:root "$DISK"
# /dev/vda1 but /dev/nvme0n1p1: ask lsblk rather than guess
partprobe "$DISK"
sleep 2
mapfile -t parts < <(lsblk -pnlo NAME "$DISK" | tail -n +2)
esp="${parts[0]}"
root="${parts[1]}"
mkfs.fat -F32 -n EFI "$esp"
mkfs.ext4 -F -L root "$root"
mount "$root" /mnt
mount --mkdir "$esp" /mnt/boot

# ---------------------------------------------------------------- base

# only what is needed to boot, reach the network and run the installer
pacstrap /mnt \
  base linux linux-firmware "$ucode" \
  networkmanager openssh sudo git base-devel man-db vim \
  "${gpu_pkgs[@]}" ${guest_pkgs[@]+"${guest_pkgs[@]}"}

genfstab -U /mnt >>/mnt/etc/fstab
# nofail keeps boot working without the share
if systemd-detect-virt --quiet; then
  echo 'dotfiles /mnt/dotfiles virtiofs defaults,nofail 0 0' >>/mnt/etc/fstab
  mkdir -p /mnt/mnt/dotfiles
  # mounted here too, so the chroot can clone from it
  mount -t virtiofs dotfiles /mnt/mnt/dotfiles || true
fi

# ---------------------------------------------------------------- system

cat >/mnt/root/stage2.sh <<'EOS'
set -euxo pipefail
ln -sf /usr/share/zoneinfo/UTC /etc/localtime
hwclock --systohc
sed -i 's/^#en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen
locale-gen
echo 'LANG=en_US.UTF-8' >/etc/locale.conf
echo "$HOST" >/etc/hostname
set +x
echo "root:$PASS" | chpasswd
useradd -m -G wheel -s /bin/bash "$USER"
echo "$USER:$PASS" | chpasswd
set -x
# install-hypr.sh runs unattended on first boot and calls sudo throughout
echo '%wheel ALL=(ALL:ALL) NOPASSWD: ALL' >/etc/sudoers.d/wheel
chmod 440 /etc/sudoers.d/wheel

# qemu-guest-agent is D-Bus activated and has no [Install] section
systemctl enable NetworkManager sshd serial-getty@ttyS0

# loginctl needs a logind the chroot has not got, so write its flag file
install -d /var/lib/systemd/linger
touch "/var/lib/systemd/linger/$USER"

# --- bootloader -------------------------------------------------------------
bootctl install
printf 'default arch\ntimeout 1\nconsole-mode max\n' >/boot/loader/loader.conf
{
  echo 'title   Arch Linux'
  echo 'linux   /vmlinuz-linux'
  [ -f "/boot/$UCODE.img" ] && echo "initrd  /$UCODE.img"
  echo 'initrd  /initramfs-linux.img'
  # the last console= is /dev/console, where the firstboot unit prints
  echo 'options root=LABEL=root rw console=ttyS0,115200 console=tty0'
} >/boot/loader/entries/arch.conf

# virtio-gpu may not give a working GL stack, and ly ignores ~/.bash_profile
if systemd-detect-virt --quiet; then
  echo 'WLR_RENDERER_ALLOW_SOFTWARE=1' >>/etc/environment
fi

# --- the dotfiles checkout --------------------------------------------------
# the attached share when there is one, so an uncommitted branch can be tested
cloned=0
if [ -d /mnt/dotfiles/.git ]; then
  # the share is owned by another uid, which git refuses by default
  if sudo -u "$USER" git -c safe.directory='*' clone /mnt/dotfiles \
    "/home/$USER/dotfiles"; then
    sudo -u "$USER" git -C "/home/$USER/dotfiles" remote set-url origin "$REPO"
    cloned=1
  fi
fi
[ "$cloned" -eq 1 ] || sudo -u "$USER" git clone "$REPO" "/home/$USER/dotfiles"

# --- run the installer on first boot ----------------------------------------
uid=$(id -u "$USER")
cat >/etc/systemd/system/hypr-firstboot.service <<EOU
[Unit]
Description=Run the hypr installer once, on the first boot
Wants=network-online.target
After=network-online.target systemd-user-sessions.service
ConditionPathExists=/home/$USER/dotfiles/scripts/install-hypr.sh

[Service]
Type=oneshot
User=$USER
WorkingDirectory=/home/$USER/dotfiles
Environment=HOME=/home/$USER
Environment=XDG_RUNTIME_DIR=/run/user/$uid
Environment=DOTFILES_DIR=/home/$USER/dotfiles
# the console shows progress; the journal keeps it
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=infinity
ExecStart=/home/$USER/dotfiles/scripts/install-hypr.sh
# once, then hand the machine to ly; + runs these as root despite User=
ExecStartPost=+/usr/bin/systemctl disable hypr-firstboot.service
ExecStartPost=+/usr/bin/systemctl reboot

[Install]
WantedBy=multi-user.target
EOU
systemctl enable hypr-firstboot.service
EOS

set +x
arch-chroot /mnt env HOST="$HOST" USER="$NEWUSER" PASS="$PASS" REPO="$REPO" \
  UCODE="$ucode" bash /root/stage2.sh
set -x
rm -f /mnt/root/stage2.sh
umount -R /mnt
systemctl poweroff
