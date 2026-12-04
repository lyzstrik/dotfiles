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

apply_profile_personal_overrides() {
    local profile_name="$1"
    local proot
    proot=$(get_profiles_root)
    [ -z "$proot" ] && return 0

    if [ -f "$proot/shared/gitconfig.local" ]; then
        ln -sfn "$proot/shared/gitconfig.local" "$HOME/.gitconfig.local"
        log_ok "Linked personal Git identity -> ~/.gitconfig.local"
    fi

    if [ -f "$proot/overrides/$profile_name/zshrc.local" ]; then
        ln -sfn "$proot/overrides/$profile_name/zshrc.local" "$HOME/.zshrc.local"
        log_ok "Linked personal zsh overrides -> ~/.zshrc.local"
    fi
}
