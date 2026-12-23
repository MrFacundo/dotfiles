1. Commit and push every pending fix.
2. Write Arch ISO to USB.
3. Plug ethernet cable into laptop. Desktop stays on wifi.
4. Boot laptop from USB. UEFI mode, Secure Boot off.
5. On laptop keyboard: passwd, then ip -4 addr. Note address.
6. From desktop: `ssh root@<laptop-ip>`, using the address from step 5.
7. On the laptop, before starting anything: `tmux`. A dropped ssh otherwise kills the install mid-run; after a drop, reconnect and `tmux attach`.
8. lsblk. Read the target disk name. The USB is the RM 1 disk with a ventoy node under it, not the target.
9. timedatectl set-ntp true, then date. Wrong clock fails every package signature as "unknown trust".
10. pacman-key --init && pacman-key --populate archlinux && pacman -Sy --noconfirm archlinux-keyring. Stale ISO keyring fails the same way, after a full download.
11. curl -fLO https://raw.githubusercontent.com/MrFacundo/dotfiles/main/scripts/vm/provision.sh
12. `DISK=/dev/nvme0n1 PASS='<better-than-test>' bash provision.sh` — substitute the name from step 8. This wipes that whole disk: provision.sh:48 runs sgdisk -Z. Nothing on it survives, and there is no dual boot.
13. On a failed run: umount -R /mnt before retrying. provision.sh never unmounts, so mkfs.fat refuses the still-mounted ESP.
14. Wait for systemctl poweroff at the end.
15. Pull USB. Power on.
16. Find new IP. Router lease table, or ping-sweep 192.168.1.0/24 and read `ip -4 neigh`. The laptop is the one whose ssh-keyscan banner says OpenSSH_10 or later.
17. `ssh-copy-id facu@<new-ip>`. Everything after this needs no password.
18. From desktop: `ssh facu@<new-ip> 'journalctl -fu hypr-firstboot'`.
19. Leave laptop alone until it reboots itself. Quiet journal means downloading.
20. ly greeter appears after that reboot. Pick Hyprland.
21. Pair syncthing with scripts/syncthing-pair.sh, then delete the stale device entry for this machine's old install.
