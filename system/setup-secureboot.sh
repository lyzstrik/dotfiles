#!/bin/bash
set -e

# ==============================================================================
# SECURE BOOT AUTOMATED SETUP WITH SBCTL
# Manages custom Secure Boot keys, kernel signing, and automatic pacman hooks.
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
echo "  ___                      ___             _   "
echo " / __| ___ __ _  _ _ _ ___| _ ) ___  ___ _| |_ "
echo " \__ \/ -_) _| || | '_/ -_) _ \/ _ \/ _ \_  _|"
echo " |___/\___\__|\_,_|_| \___|___/\___/\___/ \__| "
echo -e "${RESET}"
echo -e "${BOLD}Automated UEFI Secure Boot Provisioning (sbctl)${RESET}\n"

if ! command -v sbctl >/dev/null 2>&1; then
    echo "[*] Installing sbctl..."
    pacman -S --needed --noconfirm sbctl
fi

echo -e "${BOLD}[1/4] Checking Secure Boot Status...${RESET}"
sbctl status || true

echo -e "\n${BOLD}[2/4] Generating Secure Boot Keys...${RESET}"
if [ ! -d /usr/share/secureboot/keys ]; then
    sbctl create-keys
    echo -e "${GREEN}[✓] Custom Secure Boot keys created.${RESET}"
else
    echo -e "${GREEN}[✓] Secure Boot keys already exist.${RESET}"
fi

echo -e "\n${BOLD}[3/4] Signing Bootloader & Kernels...${RESET}"
# Sign all kernels in /boot
for kernel in /boot/vmlinuz-*; do
    if [ -f "$kernel" ]; then
        if sbctl sign -s "$kernel" 2>/dev/null; then
            echo "    Signed $kernel"
        fi
    fi
done

# Sign EFI binaries in /boot/EFI
find /boot/EFI -name "*.efi" 2>/dev/null | while read -r efi; do
    if sbctl sign -s "$efi" 2>/dev/null; then
        echo "    Signed $efi"
    fi
done

echo -e "\n${BOLD}[4/4] Enrolling Keys into UEFI Firmware...${RESET}"
echo "To enroll keys, your BIOS/UEFI must be in 'Setup Mode' (Clear keys in BIOS settings)."
read -rp "Enroll custom keys into UEFI now? [y/N]: " do_enroll
if [[ "$do_enroll" =~ ^[Yy]$ ]]; then
    # Enroll custom keys while keeping Microsoft UEFI CA for GPU/firmware compatibility
    sbctl enroll-keys -m || {
        echo -e "${YELLOW}[!] Note: If this fails, reboot into BIOS, set Secure Boot to 'Setup Mode' / 'Clear Keys', and re-run this script.${RESET}"
    }
fi

echo -e "\n${GREEN}${BOLD}========================================================${RESET}"
echo -e "${GREEN}${BOLD}  🔒 SECURE BOOT CONFIGURATION COMPLETE!                 ${RESET}"
echo -e "${GREEN}${BOLD}========================================================${RESET}\n"
echo "Status verification:"
sbctl status || true
echo ""
echo "Note: The sbctl pacman hook will automatically sign kernel updates on every upgrade."
