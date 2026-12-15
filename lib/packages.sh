#!/usr/bin/env bash
# Modular package resolution, multilib handling, AUR bootstrap, and sync diffing.

RESOLVED_PACMAN_PKGS=()
RESOLVED_AUR_PKGS=()

list_available_bundles() {
    find "$DOTFILES_DIR/pkgs" -maxdepth 1 -name '*.txt' -printf '%f\n' | sed 's/\.txt$//' | LC_ALL=C sort
}

read_pkg_file_entries() {
    local file="$1"
    [ -f "$file" ] || return 0
    grep -vE '^[[:space:]]*(#|$)' "$file" | sed 's/[[:space:]]*#.*$//' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

resolve_profile_packages() {
    local profile_name="$1"
    local gpu_override="${2:-}"

    load_profile "$profile_name"

    local resolved_gpu="$GPU_PROFILE"
    if [ -n "$gpu_override" ]; then
        resolved_gpu="$gpu_override"
    elif [ "$resolved_gpu" = "auto" ]; then
        resolved_gpu=$(detect_gpu_profile)
    fi

    local -A excluded=()
    local p
    for p in "${EXCLUDE_PKGS[@]}"; do
        excluded["${p#aur:}"]=1
    done

    local -a raw_pacman=()
    local -a raw_aur=()

    local entry pkg bundle bfile
    for bundle in "${PKG_BUNDLES[@]}"; do
        bfile="$DOTFILES_DIR/pkgs/${bundle}.txt"
        if [ ! -f "$bfile" ]; then
            log_warn "Bundle not found: $bfile"
            continue
        fi
        while IFS= read -r entry; do
            [ -z "$entry" ] && continue
            if [[ "$entry" == aur:* ]]; then
                pkg="${entry#aur:}"
                [ -z "${excluded[$pkg]:-}" ] && raw_aur+=("$pkg")
            else
                [ -z "${excluded[$entry]:-}" ] && raw_pacman+=("$entry")
            fi
        done < <(read_pkg_file_entries "$bfile")
    done

    # Add GPU drivers when not minimal
    if [ "$FORM_FACTOR" != "minimal" ] && [ "$resolved_gpu" != "generic" ]; then
        local gpu_file="$DOTFILES_DIR/pkgs/gpu/${resolved_gpu}.txt"
        if [ -f "$gpu_file" ]; then
            while IFS= read -r entry; do
                [ -z "$entry" ] && continue
                if [[ "$entry" == aur:* ]]; then
                    pkg="${entry#aur:}"
                    [ -z "${excluded[$pkg]:-}" ] && raw_aur+=("$pkg")
                else
                    [ -z "${excluded[$entry]:-}" ] && raw_pacman+=("$entry")
                fi
            done < <(read_pkg_file_entries "$gpu_file")
        fi
    fi

    # Add profile-specific EXTRA_PKGS
    for entry in "${EXTRA_PKGS[@]}"; do
        [ -z "$entry" ] && continue
        if [[ "$entry" == aur:* ]]; then
            pkg="${entry#aur:}"
            [ -z "${excluded[$pkg]:-}" ] && raw_aur+=("$pkg")
        else
            [ -z "${excluded[$entry]:-}" ] && raw_pacman+=("$entry")
        fi
    done

    RESOLVED_PACMAN_PKGS=()
    RESOLVED_AUR_PKGS=()

    if [ ${#raw_pacman[@]} -gt 0 ]; then
        mapfile -t RESOLVED_PACMAN_PKGS < <(printf '%s\n' "${raw_pacman[@]}" | LC_ALL=C sort -u)
    fi
    if [ ${#raw_aur[@]} -gt 0 ]; then
        mapfile -t RESOLVED_AUR_PKGS < <(printf '%s\n' "${raw_aur[@]}" | LC_ALL=C sort -u)
    fi
}

ensure_multilib_enabled() {
    local needs_multilib=false
    local p
    for p in "${RESOLVED_PACMAN_PKGS[@]}" "${RESOLVED_AUR_PKGS[@]}"; do
        if [[ "$p" == lib32-* || "$p" == "steam" || "$p" == "wine-staging" ]]; then
            needs_multilib=true
            break
        fi
    done

    [ "$needs_multilib" = false ] && return 0

    if ! grep -Eq '^\[multilib\]' /etc/pacman.conf 2>/dev/null; then
        log_info "Enabling [multilib] repository in /etc/pacman.conf (required for lib32/steam/wine)..."
        sudo sed -i '/^#\[multilib\]/,/^#Include = \/etc\/pacman.d\/mirrorlist/ s/^#//' /etc/pacman.conf
        sudo pacman -Sy
        log_ok "[multilib] enabled and package database refreshed."
    fi
}

ensure_aur_helper() {
    if command -v paru >/dev/null 2>&1; then
        echo "paru"
        return 0
    elif command -v yay >/dev/null 2>&1; then
        echo "yay"
        return 0
    fi

    log_info "No AUR helper found. Bootstrapping yay-bin..." >&2
    local tmp_dir
    tmp_dir=$(mktemp -d)
    git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$tmp_dir/yay-bin" >&2
    (cd "$tmp_dir/yay-bin" && makepkg -si --noconfirm) >&2
    rm -rf "$tmp_dir"
    log_ok "Installed yay-bin." >&2
    echo "yay"
}

install_package_lists() {
    local -n _pacman_ref="$1"
    local -n _aur_ref="$2"

    ensure_multilib_enabled

    if [ ${#_pacman_ref[@]} -gt 0 ]; then
        log_info "Validating ${#_pacman_ref[@]} official packages against pacman repositories..."
        local -A repo_pkgs=()
        local rp
        while IFS= read -r rp; do
            repo_pkgs["$rp"]=1
        done < <(pacman -Ssq 2>/dev/null || true)

        local -a valid_pkgs=()
        local -a missing_pkgs=()
        local p
        for p in "${_pacman_ref[@]}"; do
            if [ -n "${repo_pkgs[$p]:-}" ] || pacman -Sg "$p" >/dev/null 2>&1; then
                valid_pkgs+=("$p")
            else
                missing_pkgs+=("$p")
            fi
        done

        if [ ${#missing_pkgs[@]} -gt 0 ]; then
            log_warn "Skipping ${#missing_pkgs[@]} unavailable repo package(s): ${missing_pkgs[*]}"
        fi

        if [ ${#valid_pkgs[@]} -gt 0 ]; then
            log_info "Installing ${#valid_pkgs[@]} official packages..."
            if ! sudo pacman -S --needed --noconfirm "${valid_pkgs[@]}"; then
                log_warn "Non-interactive pacman install hit a conflict or prompt; retrying interactively so you can confirm replacements..."
                sudo pacman -S --needed "${valid_pkgs[@]}"
            fi
            log_ok "Official packages installed."
        fi
    fi

    if [ ${#_aur_ref[@]} -gt 0 ]; then
        local aur_helper
        aur_helper=$(ensure_aur_helper)
        log_info "Installing ${#_aur_ref[@]} AUR packages via $aur_helper..."
        "$aur_helper" -S --needed --noconfirm "${_aur_ref[@]}" || {
            log_warn "Batch AUR install had errors; retrying one by one to isolate failures..."
            local ap
            for ap in "${_aur_ref[@]}"; do
                "$aur_helper" -S --needed --noconfirm "$ap" || log_warn "Failed to install AUR package: $ap"
            done
        }
        log_ok "AUR packages step complete."
    fi
}

add_pkg_to_bundle() {
    local bundle="$1"
    local pkg_entry="$2"
    local bfile="$DOTFILES_DIR/pkgs/${bundle}.txt"

    if [ ! -f "$bfile" ]; then
        printf '# %s bundle\n' "$bundle" > "$bfile"
    fi

    python3 - "$bfile" "$pkg_entry" <<'PYEOF'
import sys

path, entry = sys.argv[1:3]
with open(path, "r", encoding="utf-8") as f:
    lines = f.read().splitlines()

comments = [l for l in lines if l.strip().startswith("#")]
pkgs = [l.strip() for l in lines if l.strip() and not l.strip().startswith("#")]
if entry not in pkgs:
    pkgs.append(entry)

native = sorted(set(p for p in pkgs if not p.startswith("aur:")))
aur = sorted(set(p for p in pkgs if p.startswith("aur:")))

out = comments + native + aur
with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(out) + "\n")
PYEOF
}

# Print installed packages not yet tracked by ANY bundle, GPU list, or active profile
find_unclassified_packages() {
    local profile_name="$1"
    load_profile "$profile_name"

    local -A known=()
    local f entry
    for f in "$DOTFILES_DIR"/pkgs/*.txt "$DOTFILES_DIR"/pkgs/gpu/*.txt; do
        [ -f "$f" ] || continue
        while IFS= read -r entry; do
            known["${entry#aur:}"]=1
        done < <(read_pkg_file_entries "$f")
    done

    for entry in "${EXTRA_PKGS[@]}" "${EXCLUDE_PKGS[@]}" "${IGNORED_PKGS[@]}"; do
        known["${entry#aur:}"]=1
    done

    # Built-in ignores (debug packages, kernels, AUR helpers themselves)
    local p
    while IFS= read -r p; do
        [[ "$p" == *-debug ]] && continue
        [[ "$p" == linux || "$p" == linux-headers || "$p" == linux-zen || "$p" == linux-zen-headers || "$p" == linux-lts || "$p" == linux-lts-headers ]] && continue
        [ -n "${known[$p]:-}" ] && continue
        echo "$p"
    done < <(pacman -Qqen 2>/dev/null | LC_ALL=C sort)

    while IFS= read -r p; do
        [[ "$p" == *-debug ]] && continue
        [[ "$p" == "yay-bin" || "$p" == "yay" || "$p" == "paru" || "$p" == "paru-bin" ]] && continue
        [ -n "${known[$p]:-}" ] && continue
        echo "aur:$p"
    done < <(pacman -Qqem 2>/dev/null | LC_ALL=C sort)
}
