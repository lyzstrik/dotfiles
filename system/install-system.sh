#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# SYSTEM PROVISIONING & /etc CONFIGURATION (ROOT / SUDO REQUIRED)
# ==============================================================================

if [ "$EUID" -ne 0 ]; then
    echo "[*] Re-running script with sudo privileges..."
    exec sudo "$0" "$@"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_USER="${SUDO_USER:-}"
PROFILE_FILE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --user)         TARGET_USER="${2:-}"; shift 2 ;;
        --profile-file) PROFILE_FILE="${2:-}"; shift 2 ;;
        *) shift ;;
    esac
done

GREEN="\033[0;32m"
BOLD="\033[1m"
RESET="\033[0m"

echo -e "${BOLD}=== System Configuration & Service Provisioning ===${RESET}\n"

# 1. Greetd Login Manager Setup (only if greetd AND hyprgreet launcher are installed)
echo -e "${BOLD}[1/4] Configuring Greetd Display Manager...${RESET}"
if command -v greetd >/dev/null 2>&1; then
    if [ -x /usr/lib/hyprgreet/hyprgreet-launcher ]; then
        mkdir -p /etc/greetd /usr/share/backgrounds
        [ -f "$SCRIPT_DIR/etc/greetd/config.toml" ] && cp -v "$SCRIPT_DIR/etc/greetd/config.toml" /etc/greetd/config.toml
        [ -f "$SCRIPT_DIR/etc/greetd/regreet.toml" ] && cp -v "$SCRIPT_DIR/etc/greetd/regreet.toml" /etc/greetd/regreet.toml
        [ -f "$SCRIPT_DIR/backgrounds/login-bg.png" ] && cp -v "$SCRIPT_DIR/backgrounds/login-bg.png" /usr/share/backgrounds/login-bg.png
        if id "greeter" >/dev/null 2>&1; then
            chown -R greeter:greeter /etc/greetd 2>/dev/null || true
        fi
        systemctl enable greetd.service 2>/dev/null || true
        echo -e "${GREEN}[✓] Greetd configured for hyprgreet and enabled.${RESET}"
    else
        echo "[!] hyprgreet is not installed (/usr/lib/hyprgreet/hyprgreet-launcher missing) — skipping /etc/greetd/config.toml to avoid breaking boot."
    fi
else
    echo "[*] greetd not installed — skipping login manager setup."
fi

# 2. NVIDIA Kernel Modesetting (if applicable)
echo -e "\n${BOLD}[2/4] GPU Kernel Module Configuration...${RESET}"
if lspci 2>/dev/null | grep -iq "nvidia"; then
    mkdir -p /etc/modprobe.d
    cp -v "$SCRIPT_DIR/etc/modprobe.d/nvidia.conf" /etc/modprobe.d/nvidia.conf
    echo -e "${GREEN}[✓] NVIDIA DRM modesetting configured (/etc/modprobe.d/nvidia.conf).${RESET}"
else
    echo "[*] Non-NVIDIA GPU detected — skipping nvidia.conf."
fi

# 3. User Groups (docker, libvirt, video, input)
echo -e "\n${BOLD}[3/4] Configuring User Groups...${RESET}"
if [ -n "$TARGET_USER" ] && id "$TARGET_USER" >/dev/null 2>&1; then
    for grp in docker libvirt video input tss; do
        if getent group "$grp" >/dev/null 2>&1; then
            usermod -aG "$grp" "$TARGET_USER"
            echo "    Added '$TARGET_USER' to group '$grp'"
        fi
    done
    echo -e "${GREEN}[✓] User groups updated.${RESET}"
fi

# 4. Enable Profile-Aware System Daemons
echo -e "\n${BOLD}[4/4] Enabling System Daemons & Timers...${RESET}"
SYSTEM_SERVICES=(
    "NetworkManager.service"
    "bluetooth.service"
    "systemd-resolved.service"
    "systemd-timesyncd.service"
    "power-profiles-daemon.service"
    "docker.service"
    "libvirtd.service"
)

if [ -n "$PROFILE_FILE" ] && [ -f "$PROFILE_FILE" ]; then
    # shellcheck source=/dev/null
    source "$PROFILE_FILE"
fi

for s in "${SYSTEM_SERVICES[@]}"; do
    if systemctl list-unit-files "$s" >/dev/null 2>&1; then
        if systemctl enable "$s" 2>/dev/null; then
            echo "    Enabled $s"
        fi
    fi
done

# Optional BTRFS snapshot timers if installed
for s in grub-btrfsd.service snapper-timeline.timer snapper-cleanup.timer; do
    if systemctl list-unit-files "$s" >/dev/null 2>&1; then
        if systemctl enable "$s" 2>/dev/null; then
            echo "    Enabled $s"
        fi
    fi
done

echo -e "\n${GREEN}${BOLD}[✓] System provisioning complete!${RESET}"
