#!/usr/bin/env bash
# Profile backend abstraction (private Git repo today; extensible to encrypted S3/cloud).

PROFILES_BACKEND="local"
PROFILES_REPO_URL=""
PROFILES_LOCAL_DIR="$DEFAULT_PROFILES_LOCAL_DIR"

# Loaded profile variables (defaults)
PROFILE_NAME=""
PROFILE_DESCRIPTION=""
FORM_FACTOR="desktop"
GPU_PROFILE="auto"
PKG_BUNDLES=()
EXTRA_PKGS=()
EXCLUDE_PKGS=()
IGNORED_PKGS=()
STOW_PACKAGES=()
SYSTEM_SERVICES=()

load_backend_config() {
    mkdir -p "$STATE_DIR"
    PROFILES_BACKEND="local"
    PROFILES_REPO_URL=""
    PROFILES_LOCAL_DIR="$DEFAULT_PROFILES_LOCAL_DIR"

    if [ -f "$BACKEND_CONFIG_FILE" ]; then
        # shellcheck source=/dev/null
        source "$BACKEND_CONFIG_FILE"
    fi
}

save_backend_config() {
    local backend="$1"
    local repo_url="${2:-}"
    local local_dir="${3:-$DEFAULT_PROFILES_LOCAL_DIR}"

    mkdir -p "$STATE_DIR"
    cat > "$BACKEND_CONFIG_FILE" <<EOF
# Dotfiles personal profiles backend configuration (machine-local)
# Supported backends: git | local (planned: s3-encrypted)
PROFILES_BACKEND="$backend"
PROFILES_REPO_URL="$repo_url"
PROFILES_LOCAL_DIR="$local_dir"
EOF
    PROFILES_BACKEND="$backend"
    PROFILES_REPO_URL="$repo_url"
    PROFILES_LOCAL_DIR="$local_dir"
}

init_profiles_backend() {
    local repo_url="${1:-}"
    load_backend_config

    if [ -z "$repo_url" ] && [ -n "$PROFILES_REPO_URL" ]; then
        repo_url="$PROFILES_REPO_URL"
    fi

    if [ -z "$repo_url" ]; then
        log_info "No private profiles repository configured yet."
        echo "  Enter your private profiles Git URL (e.g. git@github.com:user/dotfiles-profiles.git or https://...)"
        echo "  or leave empty to use local example profiles."
        read -rp "Private profiles repo URL (optional): " repo_url
    fi

    if [ -z "$repo_url" ]; then
        save_backend_config "local" "" "$DEFAULT_PROFILES_LOCAL_DIR"
        log_warn "Using built-in example profiles (profiles/examples/)."
        return 0
    fi

    save_backend_config "git" "$repo_url" "$DEFAULT_PROFILES_LOCAL_DIR"

    if [ -d "$PROFILES_LOCAL_DIR/.git" ]; then
        log_info "Updating existing private profiles repo at $PROFILES_LOCAL_DIR..."
        git -C "$PROFILES_LOCAL_DIR" remote set-url origin "$repo_url" 2>/dev/null || true
        git -C "$PROFILES_LOCAL_DIR" pull --rebase || log_warn "Could not pull private profiles repo."
    else
        log_info "Cloning private profiles repo into $PROFILES_LOCAL_DIR..."
        mkdir -p "$(dirname "$PROFILES_LOCAL_DIR")"
        git clone "$repo_url" "$PROFILES_LOCAL_DIR"
    fi
    log_ok "Private profiles backend ready ($PROFILES_LOCAL_DIR)."
}

get_profiles_dir() {
    load_backend_config
    if [ "$PROFILES_BACKEND" = "git" ] && [ -d "$PROFILES_LOCAL_DIR/profiles" ]; then
        echo "$PROFILES_LOCAL_DIR/profiles"
    elif [ -d "$PROFILES_LOCAL_DIR/profiles" ]; then
        echo "$PROFILES_LOCAL_DIR/profiles"
    else
        echo "$DOTFILES_DIR/profiles/examples"
    fi
}

get_profiles_root() {
    load_backend_config
    if [ -d "$PROFILES_LOCAL_DIR/profiles" ]; then
        echo "$PROFILES_LOCAL_DIR"
    else
        echo ""
    fi
}

pull_profiles_backend() {
    load_backend_config
    case "$PROFILES_BACKEND" in
        git)
            if [ -d "$PROFILES_LOCAL_DIR/.git" ]; then
                log_info "Pulling private profiles repo..."
                git -C "$PROFILES_LOCAL_DIR" pull --rebase
                log_ok "Private profiles repo is up to date."
            else
                log_warn "Private profiles repo not cloned yet. Run: ./dotfiles profile init"
            fi
            ;;
        s3-encrypted)
            log_warn "Encrypted S3 backend is planned (see docs/ROADMAP-BACKUP.md)."
            ;;
        local)
            log_info "Profiles backend is local (no remote pull needed)."
            ;;
    esac
}

push_profiles_backend() {
    local commit_msg="${1:-Update machine profiles}"
    load_backend_config

    if [ "$PROFILES_BACKEND" != "git" ] || [ ! -d "$PROFILES_LOCAL_DIR/.git" ]; then
        log_warn "No Git private profiles repo configured. Changes remain local."
        return 0
    fi

    if [ -z "$(git -C "$PROFILES_LOCAL_DIR" status --short)" ]; then
        log_ok "Private profiles repo has no pending changes."
        return 0
    fi

    # Scan for forbidden key files / tokens (personal home paths are not checked here, only secrets)
    scan_repo_for_secrets "$PROFILES_LOCAL_DIR" "false"

    git -C "$PROFILES_LOCAL_DIR" status --short
    if confirm "Commit and push private profiles repo ($PROFILES_LOCAL_DIR)?" "Y"; then
        git -C "$PROFILES_LOCAL_DIR" add -A
        git -C "$PROFILES_LOCAL_DIR" commit -m "$commit_msg"
        git -C "$PROFILES_LOCAL_DIR" push
        log_ok "Pushed updates to private profiles repository."
    fi
}

list_available_profiles() {
    local pdir
    pdir=$(get_profiles_dir)
    if [ -d "$pdir" ]; then
        find "$pdir" -maxdepth 1 -name '*.conf' -printf '%f\n' | sed 's/\.conf$//' | LC_ALL=C sort
    fi
}

get_profile_file() {
    local name="$1"
    local pdir
    pdir=$(get_profiles_dir)
    if [ -f "$pdir/${name}.conf" ]; then
        echo "$pdir/${name}.conf"
    elif [ -f "$DOTFILES_DIR/profiles/examples/${name}.conf" ]; then
        echo "$DOTFILES_DIR/profiles/examples/${name}.conf"
    else
        return 1
    fi
}

load_profile() {
    local name="$1"
    local pfile
    if ! pfile=$(get_profile_file "$name"); then
        log_err "Profile '$name' not found."
        return 1
    fi

    # shellcheck disable=SC2034
    PROFILE_NAME=""
    # shellcheck disable=SC2034
    PROFILE_DESCRIPTION=""
    # shellcheck disable=SC2034
    FORM_FACTOR="desktop"
    # shellcheck disable=SC2034
    GPU_PROFILE="auto"
    # shellcheck disable=SC2034
    PKG_BUNDLES=()
    # shellcheck disable=SC2034
    EXTRA_PKGS=()
    # shellcheck disable=SC2034
    EXCLUDE_PKGS=()
    # shellcheck disable=SC2034
    IGNORED_PKGS=()
    # shellcheck disable=SC2034
    STOW_PACKAGES=()
    # shellcheck disable=SC2034
    SYSTEM_SERVICES=()

    # shellcheck source=/dev/null
    source "$pfile"
    PROFILE_NAME="${PROFILE_NAME:-$name}"
}

get_active_profile() {
    if [ -f "$ACTIVE_PROFILE_FILE" ]; then
        tr -d '[:space:]' < "$ACTIVE_PROFILE_FILE"
    fi
}

save_active_profile() {
    local name="$1"
    mkdir -p "$STATE_DIR"
    printf '%s\n' "$name" > "$ACTIVE_PROFILE_FILE"
}

# Mutate a bash array variable inside a profile .conf cleanly via python3
modify_profile_array() {
    local profile_name="$1"
    local array_name="$2"   # EXTRA_PKGS | EXCLUDE_PKGS | IGNORED_PKGS | PKG_BUNDLES | STOW_PACKAGES
    local action="$3"       # add | remove
    local item="$4"

    local pfile
    if ! pfile=$(get_profile_file "$profile_name"); then
        log_err "Profile '$profile_name' not found."
        return 1
    fi

    python3 - "$pfile" "$array_name" "$action" "$item" <<'PYEOF'
import re
import sys

path, var, action, item = sys.argv[1:5]
with open(path, "r", encoding="utf-8") as f:
    content = f.read()

pattern = re.compile(rf'^({re.escape(var)}=\()(.*?)(\))$', re.MULTILINE | re.DOTALL)
m = pattern.search(content)

if m:
    existing = [x.strip().strip('"').strip("'") for x in m.group(2).split() if x.strip()]
else:
    existing = []

if action == "add":
    if item not in existing:
        existing.append(item)
elif action == "remove":
    existing = [x for x in existing if x != item]

existing = sorted(set(existing))
if existing:
    formatted = f"{var}=(\n" + "\n".join(f"    {x}" for x in existing) + "\n)"
else:
    formatted = f"{var}=()"

if m:
    new_content = content[:m.start()] + formatted + content[m.end():]
else:
    new_content = content.rstrip() + "\n\n" + formatted + "\n"

with open(path, "w", encoding="utf-8") as f:
    f.write(new_content)
PYEOF
}

# Choose the best available SSH signing key on THIS machine and write ~/.gitconfig.machine
sync_git_signing_config() {
    local machine_cfg="$HOME/.gitconfig.machine"
    local selected_key=""
    local candidate

    for candidate in \
        "$HOME/.ssh/id_tpm_workstation.pub" \
        "$HOME/.ssh/id_ed25519_sk_bio.pub" \
        "$HOME/.ssh/id_ed25519_sk_5nfc.pub" \
        "$HOME/.ssh/id_ed25519.pub"; do
        if [ -f "$candidate" ]; then
            # shellcheck disable=SC2088
            selected_key="~/.ssh/$(basename "$candidate")"
            break
        fi
    done

    if [ -n "$selected_key" ]; then
        cat > "$machine_cfg" <<EOF
# Auto-managed per-machine Git signing key (generated by dotfiles)
[user]
	signingkey = $selected_key
EOF
        log_ok "Configured per-machine Git signing key ($selected_key) -> ~/.gitconfig.machine"
    else
        cat > "$machine_cfg" <<'EOF'
# No local SSH signing key found yet; run './dotfiles setup-tpm' or add a hardware key
[commit]
	gpgsign = false
[tag]
	gpgsign = false
EOF
        log_warn "No SSH signing key found yet; disabled gpgsign in ~/.gitconfig.machine until './dotfiles setup-tpm'."
    fi
}

# Merge unique non-empty lines from src into dst (preserving dst permissions)
merge_unique_lines_file() {
    local src="$1"
    local dst="$2"
    local mode="${3:-600}"
    [ -f "$src" ] || return 0
    mkdir -p "$(dirname "$dst")"
    if [ ! -f "$dst" ]; then
        install -m "$mode" "$src" "$dst"
        return 0
    fi
    local tmp
    tmp=$(mktemp)
    awk 'NF && !seen[$0]++' "$dst" "$src" > "$tmp"
    install -m "$mode" "$tmp" "$dst"
    rm -f "$tmp"
}

# Re-encrypt ~/.config/rclone/rclone.conf to shared/rclone.conf.age using all PQ recipients from zkeep
encrypt_rclone_to_profiles() {
    local proot="$1"
    local rclone_src="$HOME/.config/rclone/rclone.conf"
    local zkeep_cfg="$HOME/.config/zkeep/config.toml"
    local rclone_dst="$proot/shared/rclone.conf.age"

    [ -f "$rclone_src" ] && [ -f "$zkeep_cfg" ] || return 0
    command -v age >/dev/null 2>&1 || return 0

    if [ -f "$rclone_dst" ] && [ "$rclone_dst" -nt "$rclone_src" ]; then
        return 0
    fi

    local -a recipients=()
    local rec
    while IFS= read -r rec; do
        [ -n "$rec" ] && recipients+=(-r "$rec")
    done < <(grep -oE 'age1[a-z0-9]+' "$zkeep_cfg" | awk '!seen[$0]++')

    if [ "${#recipients[@]}" -eq 0 ]; then
        log_warn "No age recipients found in $zkeep_cfg — skipping rclone.conf encryption."
        return 0
    fi

    mkdir -p "$proot/shared"
    local tmp
    tmp=$(mktemp)
    if age "${recipients[@]}" -o "$tmp" "$rclone_src"; then
        mv "$tmp" "$rclone_dst"
        log_ok "Encrypted ~/.config/rclone/rclone.conf -> profiles/shared/rclone.conf.age ($(( ${#recipients[@]} / 2 )) recipients)"
    else
        rm -f "$tmp"
        log_warn "Failed to encrypt rclone.conf to profiles repo."
    fi
}

# Export safe hardware-bound / encrypted personal configs from this machine into private profiles repo
export_personal_configs_to_profiles() {
    local proot
    proot=$(get_profiles_root)
    [ -z "$proot" ] && return 0

    # 1. SSH config, allowed_signers, and FIDO2 hardware stubs (never software private keys or machine .tpm blobs)
    if [ -d "$HOME/.ssh" ]; then
        mkdir -p "$proot/shared/ssh"
        [ -f "$HOME/.ssh/config" ] && install -m 600 "$HOME/.ssh/config" "$proot/shared/ssh/config"
        [ -f "$HOME/.ssh/allowed_signers" ] && merge_unique_lines_file "$HOME/.ssh/allowed_signers" "$proot/shared/ssh/allowed_signers" 600
        local f
        for f in "$HOME"/.ssh/id_*_sk_*; do
            [ -f "$f" ] || continue
            if [[ "$f" == *.pub ]]; then
                install -m 644 "$f" "$proot/shared/ssh/$(basename "$f")"
            else
                install -m 600 "$f" "$proot/shared/ssh/$(basename "$f")"
            fi
        done
    fi

    # 2. Zero-knowledge zkeep config, PQ secrets.age, and FIDO2 .identity stubs
    if [ -d "$HOME/.config/zkeep" ]; then
        mkdir -p "$proot/shared/zkeep/keys"
        chmod 700 "$proot/shared/zkeep" "$proot/shared/zkeep/keys"
        [ -f "$HOME/.config/zkeep/config.toml" ] && install -m 600 "$HOME/.config/zkeep/config.toml" "$proot/shared/zkeep/config.toml"
        [ -f "$HOME/.config/zkeep/secrets.age" ] && install -m 600 "$HOME/.config/zkeep/secrets.age" "$proot/shared/zkeep/secrets.age"
        local idf
        for idf in "$HOME"/.config/zkeep/keys/*.identity; do
            [ -f "$idf" ] || continue
            install -m 600 "$idf" "$proot/shared/zkeep/keys/$(basename "$idf")"
        done
    fi

    # 3. Encrypted rclone.conf (PQ age ciphertext)
    encrypt_rclone_to_profiles "$proot"
}

apply_profile_personal_overrides() {
    local profile_name="$1"
    local proot
    proot=$(get_profiles_root)
    [ -z "$proot" ] && return 0

    if [ -f "$proot/shared/gitconfig.local" ]; then
        ln -sfn "$proot/shared/gitconfig.local" "$HOME/.gitconfig.local"
        log_ok "Linked personal Git identity -> ~/.gitconfig.local"
    fi

    # Sync SSH config, allowed_signers, and FIDO2 hardware stubs with strict permissions
    if [ -d "$proot/shared/ssh" ]; then
        mkdir -p "$HOME/.ssh"
        chmod 700 "$HOME/.ssh"
        if [ -f "$proot/shared/ssh/config" ]; then
            if [ ! -f "$HOME/.ssh/config" ] || [ "$proot/shared/ssh/config" -nt "$HOME/.ssh/config" ]; then
                install -m 600 "$proot/shared/ssh/config" "$HOME/.ssh/config"
                log_ok "Synced ~/.ssh/config from private profiles repo"
            fi
        fi
        if [ -f "$proot/shared/ssh/allowed_signers" ]; then
            merge_unique_lines_file "$proot/shared/ssh/allowed_signers" "$HOME/.ssh/allowed_signers" 600
            log_ok "Synced ~/.ssh/allowed_signers from private profiles repo"
        fi
        local sk
        for sk in "$proot"/shared/ssh/id_*_sk_*; do
            [ -f "$sk" ] || continue
            local base dst
            base=$(basename "$sk")
            dst="$HOME/.ssh/$base"
            if [ ! -f "$dst" ] || [ "$sk" -nt "$dst" ]; then
                if [[ "$base" == *.pub ]]; then
                    install -m 644 "$sk" "$dst"
                else
                    install -m 600 "$sk" "$dst"
                fi
                log_ok "Installed FIDO2 SSH key stub -> ~/.ssh/$base"
            fi
        done
    fi

    # Configure per-machine Git signing key (TPM if available, else YubiKey fallback)
    sync_git_signing_config

    # Sync zero-knowledge zkeep config, secrets.age, and FIDO2 .identity stubs
    if [ -d "$proot/shared/zkeep" ]; then
        mkdir -p "$HOME/.config/zkeep/keys"
        chmod 700 "$HOME/.config/zkeep" "$HOME/.config/zkeep/keys"
        local zf
        for zf in config.toml secrets.age; do
            if [ -f "$proot/shared/zkeep/$zf" ]; then
                if [ ! -f "$HOME/.config/zkeep/$zf" ] || [ "$proot/shared/zkeep/$zf" -nt "$HOME/.config/zkeep/$zf" ]; then
                    install -m 600 "$proot/shared/zkeep/$zf" "$HOME/.config/zkeep/$zf"
                    log_ok "Synced ~/.config/zkeep/$zf from private profiles repo"
                fi
            fi
        done
        local idf
        for idf in "$proot"/shared/zkeep/keys/*.identity; do
            [ -f "$idf" ] || continue
            local ibase idst
            ibase=$(basename "$idf")
            idst="$HOME/.config/zkeep/keys/$ibase"
            if [ ! -f "$idst" ] || [ "$idf" -nt "$idst" ]; then
                install -m 600 "$idf" "$idst"
                log_ok "Installed zkeep FIDO2 identity -> ~/.config/zkeep/keys/$ibase"
            fi
        done
    fi

    # Hint if encrypted rclone.conf.age is available but local rclone.conf is not unlocked yet
    if [ -f "$proot/shared/rclone.conf.age" ] && [ ! -f "$HOME/.config/rclone/rclone.conf" ]; then
        log_info "Encrypted rclone config available — run './dotfiles unlock-rclone' with a YubiKey to restore ~/.config/rclone/rclone.conf"
    fi

    if [ -f "$proot/overrides/$profile_name/zshrc.local" ]; then
        ln -sfn "$proot/overrides/$profile_name/zshrc.local" "$HOME/.zshrc.local"
        log_ok "Linked personal zsh overrides -> ~/.zshrc.local"
    fi
}
