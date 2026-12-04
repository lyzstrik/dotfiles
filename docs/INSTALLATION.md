# Arch Linux From-Zero Installation Guide

## 1. Boot the Arch ISO & Connect Network

```bash
# Wi-Fi (if not on Ethernet)
iwctl
station wlan0 scan
station wlan0 get-networks
station wlan0 connect "YOUR_SSID"
exit

ping -c 2 archlinux.org
```

## 2. Base Installation via `archinstall`

Run `archinstall` interactively (recommended) or load a minimal preset:

```bash
archinstall --config https://raw.githubusercontent.com/lyzstrik/dotfiles/main/archinstall/base-btrfs.json
```

Recommended choices in `archinstall`:
- **Disk layout:** BTRFS with default subvolumes (`@`, `@home`, `@snapshots`, `@var_log`) + optional LUKS encryption on laptops.
- **Bootloader:** GRUB (for `grub-btrfs` snapshot rollback entries).
- **Kernel:** `linux-zen` (plus `linux-lts` as fallback if desired).
- **Profile:** `Minimal` (let `dotfiles` install and configure Hyprland cleanly).
- **Network:** `NetworkManager`
- **Audio:** `PipeWire`
- **Additional packages:** `git stow zsh curl wget jq python sudo openssh`

Reboot after installation completes.

## 3. Bootstrap Dotfiles & Machine Profile

Log into your new user account and clone over **HTTPS** (no SSH key needed yet):

```bash
git clone https://github.com/lyzstrik/dotfiles.git ~/dotfiles
cd ~/dotfiles
./dotfiles install
```

Or pass your profile & private profiles repo directly:

```bash
./dotfiles install --profile laptop --profiles-repo https://github.com/<user>/dotfiles-profiles.git
```

## 4. Optional Hardening & Rollback Setup

```bash
# Automated BTRFS pre/post pacman snapshots + GRUB boot entries
sudo ~/dotfiles/system/setup-snapshots.sh

# UFW firewall + optional TPM2 LUKS auto-unlock
sudo ~/dotfiles/system/setup-security.sh

# Custom UEFI Secure Boot keys via sbctl (requires BIOS Setup Mode)
sudo ~/dotfiles/system/setup-secureboot.sh
```

## 5. Final Verification

```bash
chsh -s "$(which zsh)"
~/dotfiles/dotfiles doctor
```
