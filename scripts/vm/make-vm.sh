#!/usr/bin/env bash
# Host-side launcher: serve provision.sh, zero-touch install, boot. The guest
# finishes itself on first boot; watch it with
#   virt-viewer --connect qemu:///system <guest>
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
# libvirtd is socket-activated: nothing autostarts the network until asked
if ! ip -4 addr show virbr0 2>/dev/null | grep -q "$GW"; then
  sudo virsh net-start default >/dev/null 2>&1 || true
  ip -4 addr show virbr0 2>/dev/null | grep -q "$GW" || {
    echo "libvirt 'default' network is not up; try: sudo virsh net-start default"; exit 1; }
fi

sudo mkdir -p "$D"
# an interrupted download leaves a truncated ISO that bsdtar cannot read
if ! sudo bsdtar -tf "$ISO" 2>/dev/null | grep -q 'arch/boot/x86_64/vmlinuz-linux'; then
  echo "fetching the Arch ISO"
  [[ -f $ISO ]] && sudo mv "$ISO" "$ISO.part" || true
  sudo curl -fL --retry 3 -C - --progress-bar -o "$ISO.part" \
    https://geo.mirror.pkgbuild.com/iso/latest/archlinux-x86_64.iso
  sudo mv "$ISO.part" "$ISO"
fi

# kernel + initramfs for direct boot. Extracted read-only, so a stale copy
# from a bad ISO would survive: clear it, then check the boot header.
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

# virt-install refuses to reuse the disk of a domain that still exists
if sudo virsh --connect qemu:///system dominfo "$VM" >/dev/null 2>&1; then
  state=$(sudo virsh --connect qemu:///system domstate "$VM")
  if [[ $state != "shut off" ]]; then
    echo "domain '$VM' is $state; stop it first: virsh --connect qemu:///system destroy $VM" >&2
    exit 1
  fi
  echo "removing the leftover '$VM' domain"
  # not --remove-all-storage: the attached ISO counts as a disk
  sudo virsh --connect qemu:///system undefine "$VM" --nvram
  sudo rm -f "$D/$VM.qcow2"
fi

# no gl.enable: qemu:///system cannot open an EGL render node.
# --install, not --boot kernel=: virt-install 4.x counts only the former as an
# install method. Secure Boot off: the installed systemd-boot is unsigned.
sudo virt-install --connect qemu:///system --name "$VM" \
  --memory "$RAM" --vcpus "$CPUS" --cpu host-passthrough --machine q35 \
  --osinfo archlinux \
  --boot uefi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=no \
  --install kernel="$KERNEL",initrd="$INITRD",kernel_args="archisobasedir=arch archisolabel=$LABEL script=http://$GW:$PORT/provision.sh console=tty0",kernel_args_overwrite=yes \
  --disk path="$D/$VM.qcow2",size="$SIZE",format=qcow2,bus=virtio \
  --disk path="$ISO",device=cdrom,bus=sata,readonly=on \
  --network network=default,model=virtio \
  --memorybacking access.mode=shared,source.type=memfd \
  --filesystem type=mount,accessmode=passthrough,driver.type=virtiofs,source.dir="$DOTFILES",target.dir=dotfiles \
  --video virtio --graphics spice,listen=none \
  --console pty,target_type=serial \
  --noreboot --wait -1 --noautoconsole

# drop the ISO and kernel override, boot for real
sudo virt-xml "$VM" --edit --boot kernel=,initrd=,kernel_args=
sudo virt-xml "$VM" --remove-device --disk target=sda || true
sudo virsh start "$VM"
echo "Installed. The installer now runs on the guest's first boot and reboots it."
echo "Console: virt-viewer --attach --connect qemu:///system $VM"
