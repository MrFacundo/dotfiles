#!/usr/bin/env bash
# Host-side launcher: serve provision.sh, zero-touch install, boot. The guest
# finishes itself on first boot; follow it with
#   journalctl -M <guest> -fu hypr-firstboot
# VM= picks the domain name, DOTFILES= the checkout shared into the guest.
set -euo pipefail

VM=${VM:-hypr}
RAM=${RAM:-8192}
CPUS=${CPUS:-4}
SIZE=${SIZE:-40}
PORT=${PORT:-8111}
GW=192.168.122.1
D=/var/lib/libvirt/images
S="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # this script + provision.sh
DOTFILES="${DOTFILES:-$HOME/dotfiles}"               # shared into the guest
# ISO= points at a copy you already have, anywhere readable by qemu
ISO="${ISO:-$D/archlinux-x86_64.iso}"

command -v virt-install >/dev/null || { echo "virt-install missing; run setup first"; exit 1; }
ip -4 addr show virbr0 | grep -q "$GW" || { echo "libvirt 'default' network is not up"; exit 1; }

sudo mkdir -p "$D"
# An interrupted download leaves a truncated file that bsdtar cannot read, so
# the ISO is checked, not merely tested for existence. Downloads go to .part
# and are moved into place only when complete.
if ! sudo bsdtar -tf "$ISO" 2>/dev/null | grep -q 'arch/boot/x86_64/vmlinuz-linux'; then
  echo "fetching the Arch ISO"
  # a partial file becomes the resume target rather than a blocker
  [[ -f $ISO ]] && sudo mv "$ISO" "$ISO.part" || true
  sudo curl -fL --retry 3 -C - --progress-bar -o "$ISO.part" \
    https://geo.mirror.pkgbuild.com/iso/latest/archlinux-x86_64.iso
  sudo mv "$ISO.part" "$ISO"
fi

# kernel + initramfs for direct boot; libarchive needs no mount. The files
# come out read-only, so a stale extraction from a bad ISO would survive and
# qemu would reject the kernel: clear it first, then check the boot header.
KERNEL="$D/arch/boot/x86_64/vmlinuz-linux"
INITRD="$D/arch/boot/x86_64/initramfs-linux.img"
sudo rm -rf "$D/arch"
sudo bsdtar -xf "$ISO" -C "$D" arch/boot/x86_64/vmlinuz-linux arch/boot/x86_64/initramfs-linux.img
if [[ $(sudo dd if="$KERNEL" bs=1 skip=514 count=4 status=none) != HdrS ]]; then
  echo "extracted kernel is not a bzImage; the ISO at $ISO is damaged" >&2
  exit 1
fi
LABEL=$(sudo blkid -o value -s LABEL "$ISO")
echo "ISO label: $LABEL"

# serve provision.sh on the guest-facing bridge only
if ! ss -ltn "sport = :$PORT" | grep -q "$GW"; then
  (cd "$S" && setsid python3 -m http.server "$PORT" --bind "$GW" >/dev/null 2>&1 &)
  sleep 1
fi
trap 'pkill -f "http.server $PORT" || true' EXIT

sudo virt-install --connect qemu:///system --name "$VM" \
  --memory "$RAM" --vcpus "$CPUS" --cpu host-passthrough --machine q35 \
  --osinfo archlinux \
  --boot uefi,kernel="$KERNEL",initrd="$INITRD",kernel_args="archisobasedir=arch archisolabel=$LABEL script=http://$GW:$PORT/provision.sh console=tty0" \
  --disk path="$D/$VM.qcow2",size="$SIZE",format=qcow2,bus=virtio \
  --disk path="$ISO",device=cdrom,bus=sata,readonly=on \
  --network network=default,model=virtio \
  --memorybacking access.mode=shared,source.type=memfd \
  --filesystem type=mount,accessmode=passthrough,driver.type=virtiofs,source.dir="$DOTFILES",target.dir=dotfiles \
  # no gl.enable: qemu under qemu:///system cannot open an EGL render node,
  # and the guest renders in software anyway
  --video virtio --graphics spice,listen=none \
  --console pty,target_type=serial \
  --wait -1 --noautoconsole

# guest powered itself off after install: drop ISO + kernel override, boot for real
sudo virt-xml "$VM" --edit --boot kernel=,initrd=,kernel_args=
sudo virt-xml "$VM" --remove-device --disk target=sda || true
sudo virsh start "$VM"
echo "Installed. The installer now runs on the guest's first boot and reboots it."
echo "Console: virt-viewer --attach --connect qemu:///system $VM"
