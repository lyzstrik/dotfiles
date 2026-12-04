#!/bin/bash
set -e

# ==============================================================================
# BTRFS + SNAPPER + SNAP-PAC + GRUB-BTRFS AUTOMATED SETUP
# Creates an indestructible Arch setup with automated rollback boot entries.
# ==============================================================================

if [ "$EUID" -ne 0 ]; then
    echo "[*] Re-running with sudo privileges..."
    exec sudo "$0" "$@"
fi

BOLD="\033[1m"
GREEN="\033[0;32m"
BLUE="\033[0;34m"
RED="\033[0;31m"
RESET="\033[0m"

echo -e "${BLUE}${BOLD}"
echo "  ___ _   _ ___ ___ ___   ___                     _           "
echo " | _ ) |_| | _ \ __/ __| / __|_ _  __ _ _ __  ___| |_ ___ _ _ "
echo " | _ \  _| |   / _|\__ \ \__ \ ' \/ _\` | '_ \/ _ \  _/ _ \ '_|"
echo " |___/\__|_|_|_|_| |___/ |___/_||_\__,_| .__/\___/\__\___/_|  "
echo "                                       |_|                    "
echo -e "${RESET}"
echo -e "${BOLD}Automated BTRFS Snapshot & Instant Rollback System${RESET}\n"

# 1. Verify Filesystem
ROOT_FSTYPE=$(findmnt -n -o FSTYPE /)
if [ "$ROOT_FSTYPE" != "btrfs" ]; then
    echo -e "${RED}[✗] Error: Root filesystem is '$ROOT_FSTYPE', not BTRFS.${RESET}"
    echo "    Snapshots require a BTRFS filesystem."
    exit 1
fi
echo -e "${GREEN}[✓] Root is on BTRFS.${RESET}"

# 2. Install Tools
echo -e "\n${BOLD}[1/4] Installing Snapper, snap-pac, and grub-btrfs...${RESET}"
pacman -S --needed --noconfirm snapper snap-pac grub-btrfs inotify-tools

# 3. Configure Snapper for Root
echo -e "\n${BOLD}[2/4] Configuring Snapper for Root Subvolume...${RESET}"
if [ ! -f /etc/snapper/configs/root ]; then
    # If /.snapshots already exists, temporarily remove directory for config creation
    if [ -d "/.snapshots" ]; then
        if mountpoint -q "/.snapshots"; then
            umount /.snapshots
        fi
        rm -rf /.snapshots
    fi
    snapper -c root create-config /
    echo -e "${GREEN}[✓] Snapper root config created.${RESET}"
else
    echo -e "${GREEN}[✓] Snapper root config already exists.${RESET}"
fi

# Set safe retention limits so snapshots never fill the drive
CONFIG_FILE="/etc/snapper/configs/root"
if [ -f "$CONFIG_FILE" ]; then
    sed -i 's/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY="5"/' "$CONFIG_FILE"
    sed -i 's/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY="7"/' "$CONFIG_FILE"
    sed -i 's/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY="2"/' "$CONFIG_FILE"
    sed -i 's/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY="0"/' "$CONFIG_FILE"
    sed -i 's/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY="0"/' "$CONFIG_FILE"
    sed -i 's/^NUMBER_LIMIT=.*/NUMBER_LIMIT="10"/' "$CONFIG_FILE"
    sed -i 's/^NUMBER_LIMIT_IMPORTANT=.*/NUMBER_LIMIT_IMPORTANT="5"/' "$CONFIG_FILE"
    echo -e "${GREEN}[✓] Snapshot retention limits optimized (max 10 pacman snapshots).${RESET}"
fi

# Allow wheel group to list snapshots without root
chmod 750 /.snapshots 2>/dev/null || true
chown :wheel /.snapshots 2>/dev/null || true

# 4. Enable Snapper Timers & Grub Daemon
echo -e "\n${BOLD}[3/4] Enabling Snapshot Timers & Boot Daemon...${RESET}"
systemctl enable --now snapper-timeline.timer snapper-cleanup.timer
systemctl enable --now grub-btrfsd.service

# Generate first snapshot
echo -e "\n${BOLD}[4/4] Creating Initial Snapshot Baseline...${RESET}"
snapper -c root create -d "Baseline Setup (Initial Dotfiles)"
grub-mkconfig -o /boot/grub/grub.cfg 2>/dev/null || true

echo -e "\n${GREEN}${BOLD}========================================================${RESET}"
echo -e "${GREEN}${BOLD}  🛡️  INDESTRUCTIBLE ARCH SETUP ACTIVATED!              ${RESET}"
echo -e "${GREEN}${BOLD}========================================================${RESET}\n"
echo "How this protects your PC:"
echo "  1. Every pacman install/update automatically creates a pre/post snapshot."
echo "  2. If an update breaks your system, simply reboot and select the snapshot in GRUB."
echo "  3. To list all snapshots:"
echo "     snapper list"
echo "  4. To roll back to any snapshot while inside your system:"
echo "     sudo snapper rollback <SNAPSHOT_NUMBER>"
echo ""
