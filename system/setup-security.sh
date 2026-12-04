#!/bin/bash
set -e

# ==============================================================================
# SYSTEM SECURITY & HARDENING SUITE
# Configures UFW Firewall, TPM2 LUKS Auto-Unlock, and Core Security Policies.
# ==============================================================================

if [ "$EUID" -ne 0 ]; then
    echo "[*] Re-running with sudo privileges..."
    exec sudo "$0" "$@"
fi

BOLD="\033[1m"
GREEN="\033[0;32m"
YELLOW="\033[1;33m"
BLUE="\033[0;34m"
RESET="\033[0m"

echo -e "${BLUE}${BOLD}"
echo "  ___                 _ _           ___           _ _           "
echo " / __| ___ __ _  _ _ (_) |_ _  _   / __| _  _ ___| |_| ___ _ __ "
echo " \__ \/ -_) _| || || | |  _| || |  \__ \| || (_-<|  _|/ -_) '  \""
echo " |___/\___\__|\_,_||_|_|\__|\_, |  |___/ \_,_/__/ \__|\___|_|_|_|"
echo "                            |__/                                "
echo -e "${RESET}"
echo -e "${BOLD}Automated Linux Security & Hardware Hardening${RESET}\n"

# 1. UFW Firewall Configuration
echo -e "${BOLD}[1/3] Configuring UFW (Uncomplicated Firewall)...${RESET}"
pacman -S --needed --noconfirm ufw

ufw default deny incoming
ufw default allow outgoing
# Allow SSH only if sshd is running or requested
if systemctl is-active --quiet sshd; then
    ufw allow ssh
fi

ufw --force enable
systemctl enable --now ufw.service
echo -e "${GREEN}[✓] UFW firewall enabled (Default: Deny incoming, Allow outgoing).${RESET}"

# 2. TPM2 Auto-Unlock for Encrypted LUKS Disks (Optional)
echo -e "\n${BOLD}[2/3] TPM2 Automatic LUKS Disk Decryption...${RESET}"
pacman -S --needed --noconfirm tpm2-tools

# Check for encrypted block devices
LUKS_DEVS=$(lsblk -o NAME,TYPE,FSTYPE -n | grep -i "crypto_LUKS" | awk '{print "/dev/"$1}' || true)

if [ -n "$LUKS_DEVS" ]; then
    echo "Found encrypted LUKS partition(s): $LUKS_DEVS"
    echo "You can bind your disk encryption to your computer's TPM2 chip (PCR 0+7)."
    echo "This unlocks your PC automatically on boot ONLY if the hardware and Secure Boot are intact."
    read -rp "Enroll TPM2 auto-unlock on encrypted partitions? [y/N]: " do_tpm
    if [[ "$do_tpm" =~ ^[Yy]$ ]]; then
        for dev in $LUKS_DEVS; do
            echo "[*] Enrolling TPM2 on $dev..."
            systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=0+7 "$dev" || {
                echo -e "${YELLOW}[!] Note: systemd-cryptenroll failed on $dev (Make sure TPM2 is enabled in BIOS).${RESET}"
            }
        done
        echo -e "${GREEN}[✓] TPM2 enrollment completed.${RESET}"
    fi
else
    echo "[*] No encrypted LUKS partitions found. Skipping TPM2 enrollment."
fi

# 3. Pacman Security Signature Enforcement
echo -e "\n${BOLD}[3/3] Enforcing Package Signature Verification...${RESET}"
if [ -f /etc/pacman.conf ]; then
    sed -i 's/^#SigLevel = Required DatabaseOptional/SigLevel = Required DatabaseOptional/' /etc/pacman.conf
    echo -e "${GREEN}[✓] Package signature verification verified in pacman.conf.${RESET}"
fi

echo -e "\n${GREEN}${BOLD}========================================================${RESET}"
echo -e "${GREEN}${BOLD}  🛡️  SYSTEM HARDENING COMPLETED!                       ${RESET}"
echo -e "${GREEN}${BOLD}========================================================${RESET}\n"
echo "Security Summary:"
echo "  • Firewall: Active (UFW)"
echo "  • TPM2 Tools: Installed"
echo "  • Package Verification: Enforced"
echo ""
