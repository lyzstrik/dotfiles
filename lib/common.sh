#!/usr/bin/env bash
# Shared logging, paths, and safety helpers for the dotfiles CLI.

export LC_ALL=C

BOLD="\033[1m"
GREEN="\033[0;32m"
YELLOW="\033[1;33m"
BLUE="\033[0;34m"
CYAN="\033[0;36m"
RED="\033[0;31m"
RESET="\033[0m"

DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles"
# shellcheck disable=SC2034
ACTIVE_PROFILE_FILE="$STATE_DIR/active-profile"
# shellcheck disable=SC2034
BACKEND_CONFIG_FILE="$STATE_DIR/backend.conf"
# shellcheck disable=SC2034
DEFAULT_PROFILES_LOCAL_DIR="$STATE_DIR/profiles-repo"

log_section() { echo -e "\n${BLUE}${BOLD}==> $*${RESET}"; }
log_info()    { echo -e "${CYAN}[*]${RESET} $*"; }
log_ok()      { echo -e "${GREEN}[✓]${RESET} $*"; }
log_warn()    { echo -e "${YELLOW}[!]${RESET} $*"; }
log_err()     { echo -e "${RED}[✗]${RESET} $*" >&2; }

confirm() {
    local prompt="$1"
    local default="${2:-N}"
    local reply
    if [[ "$default" =~ ^[Yy]$ ]]; then
        read -rp "$prompt [Y/n]: " reply
        reply="${reply:-Y}"
    else
        read -rp "$prompt [y/N]: " reply
        reply="${reply:-N}"
    fi
    [[ "$reply" =~ ^[Yy]$ ]]
}

# Built-in secret & hardcoded-path scanner before any git commit/push
scan_repo_for_secrets() {
    local target_dir="${1:-$DOTFILES_DIR}"
    local check_home_paths="${2:-true}"
    local failed=0

    log_info "Scanning $target_dir for leaked secrets & unsafe files..."

    # 1. Forbidden credential filenames
    local forbidden_files
    forbidden_files=$(find "$target_dir" -not -path '*/.git/*' \
        \( -name ".credentials.json" -o -name "*.pem" -o -name "*.key" -o -name "*.pfx" -o -name "id_rsa" -o -name "id_ed25519" \) \
        2>/dev/null || true)
    if [ -n "$forbidden_files" ]; then
        log_err "Forbidden secret/key files detected:"
        echo "$forbidden_files" >&2
        failed=1
    fi

    # 2. High-confidence secret patterns in text files (skip .git, docs, .env.example, lib/common.sh)
    local secret_hits
    secret_hits=$(grep -rnE \
        --exclude-dir=.git \
        --exclude='.env.example' \
        --exclude='common.sh' \
        --exclude='ci.yml' \
        --exclude='*.md' \
        '(ctx7sk-[A-Za-z0-9_-]{10,}|sk-ant-[A-Za-z0-9_-]{10,}|sk-proj-[A-Za-z0-9_-]{10,}|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{30,}|rtsp://[^[:space:]]*password=[^&[:space:]<]+)' \
        "$target_dir" 2>/dev/null || true)
    if [ -n "$secret_hits" ]; then
        log_err "Potential API keys or plaintext passwords detected:"
        echo "$secret_hits" | cut -c1-120 >&2
        failed=1
    fi

    # 3. Hardcoded /home/<username>/ paths in public dotfiles repo
    if [ "$check_home_paths" = "true" ]; then
        local path_hits
        path_hits=$(grep -rnE \
            --exclude-dir=.git \
            --exclude='common.sh' \
            --exclude='ci.yml' \
            --exclude='*.md' \
            '/home/[a-zA-Z0-9._-]+/' \
            "$target_dir" 2>/dev/null || true)
        if [ -n "$path_hits" ]; then
            log_err "Hardcoded /home/<user>/ paths detected (use \$HOME or ~ instead):"
            echo "$path_hits" >&2
            failed=1
        fi
    fi

    if [ "$failed" -ne 0 ]; then
        log_err "Security scan FAILED. Aborting to prevent accidental leaks."
        return 1
    fi

    log_ok "Security scan passed cleanly."
    return 0
}
