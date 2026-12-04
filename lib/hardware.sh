#!/usr/bin/env bash
# Hardware, GPU (including hybrid AMD+NVIDIA laptops), and chassis detection.

detect_form_factor() {
    local chassis_type="0"
    local battery_count=0

    if [ -r /sys/class/dmi/id/chassis_type ]; then
        chassis_type=$(cat /sys/class/dmi/id/chassis_type 2>/dev/null || echo "0")
    fi
    if [ -d /sys/class/power_supply ]; then
        battery_count=$(find /sys/class/power_supply -maxdepth 1 -name 'BAT*' 2>/dev/null | wc -l)
    fi

    case "$chassis_type" in
        8|9|10|14|30|31|32)
            echo "laptop"
            return 0
            ;;
    esac

    if [ "$battery_count" -gt 0 ]; then
        echo "laptop"
    else
        echo "desktop"
    fi
}

detect_is_asus_rog() {
    local product=""
    if [ -r /sys/class/dmi/id/product_name ]; then
        product=$(tr '[:upper:]' '[:lower:]' < /sys/class/dmi/id/product_name 2>/dev/null || true)
    fi
    if echo "$product" | grep -Eq 'rog|zephyrus|strix|tuf'; then
        return 0
    fi
    return 1
}

detect_gpu_profile() {
    local gpu_raw lower_gpu has_nvidia=false has_amd=false has_intel=false

    gpu_raw=$(lspci -nn 2>/dev/null | grep -Ei 'vga compatible controller|3d controller|display controller' || true)
    lower_gpu=$(echo "$gpu_raw" | tr '[:upper:]' '[:lower:]')

    echo "$lower_gpu" | grep -q 'nvidia' && has_nvidia=true
    echo "$lower_gpu" | grep -Eq 'radeon|amd|advanced micro devices' && has_amd=true
    echo "$lower_gpu" | grep -q 'intel' && has_intel=true

    if [ "$has_nvidia" = true ] && [ "$has_amd" = true ]; then
        echo "hybrid-amd-nvidia"
        return 0
    fi

    if [ "$has_nvidia" = true ]; then
        if echo "$lower_gpu" | grep -Eq 'gtx[[:space:]]*10[5-8]0|1060|1070|1080|titan[[:space:]]*x|gp10[0-8]'; then
            echo "nvidia-pascal"
        else
            echo "nvidia-open"
        fi
        return 0
    fi

    if [ "$has_amd" = true ]; then
        echo "amd"
        return 0
    fi

    if [ "$has_intel" = true ]; then
        echo "intel"
        return 0
    fi

    echo "generic"
}

map_gpu_to_hypr_template() {
    local gpu_profile="$1"
    case "$gpu_profile" in
        nvidia-pascal|nvidia-modern|nvidia-open) echo "nvidia" ;;
        hybrid-amd-nvidia) echo "hybrid-amd-nvidia" ;;
        amd) echo "amd" ;;
        intel) echo "intel" ;;
        *) echo "generic" ;;
    esac
}

apply_hypr_hardware_configs() {
    local gpu_profile="$1"
    local form_factor="$2"
    local profiles_dir="${3:-}"
    local profile_name="${4:-}"

    [ "$form_factor" = "minimal" ] && return 0

    local hypr_dir="$HOME/.config/hypr"
    mkdir -p "$hypr_dir"

    local gpu_tpl
    gpu_tpl=$(map_gpu_to_hypr_template "$gpu_profile")
    if [ -f "$DOTFILES_DIR/hosts/gpu/${gpu_tpl}.lua" ]; then
        cp "$DOTFILES_DIR/hosts/gpu/${gpu_tpl}.lua" "$hypr_dir/gpu.lua"
        log_ok "Applied GPU Hyprland Lua config ($gpu_tpl) -> ~/.config/hypr/gpu.lua"
    fi

    if [ -f "$DOTFILES_DIR/hosts/form-factor/${form_factor}.lua" ]; then
        cp "$DOTFILES_DIR/hosts/form-factor/${form_factor}.lua" "$hypr_dir/host.lua"
        log_ok "Applied form-factor Hyprland Lua config ($form_factor) -> ~/.config/hypr/host.lua"
    fi

    # Machine-specific overrides from private profiles repo (loaded optionally by hyprland.lua)
    if [ -n "$profiles_dir" ] && [ -n "$profile_name" ] && [ -f "$profiles_dir/overrides/$profile_name/hypr-local.lua" ]; then
        ln -sfn "$profiles_dir/overrides/$profile_name/hypr-local.lua" "$hypr_dir/local.lua"
        log_ok "Linked personal override -> ~/.config/hypr/local.lua"
    elif [ ! -e "$hypr_dir/local.lua" ]; then
        printf '%s\n' '-- Local machine-specific Hyprland overrides (e.g. monitor rules)' > "$hypr_dir/local.lua"
    fi

    # Clean up legacy .conf files so Hyprland stays strictly on Lua
    rm -f "$hypr_dir/hyprland.conf" "$hypr_dir/gpu.conf" "$hypr_dir/host.conf" "$hypr_dir/local.conf"

    if [ -n "$profiles_dir" ] && [ -n "$profile_name" ] && [ -f "$profiles_dir/overrides/$profile_name/hyprlock-local.conf" ]; then
        ln -sfn "$profiles_dir/overrides/$profile_name/hyprlock-local.conf" "$hypr_dir/hyprlock-local.conf"
        log_ok "Linked personal hyprlock override -> ~/.config/hypr/hyprlock-local.conf"
    elif [ ! -e "$hypr_dir/hyprlock-local.conf" ]; then
        printf '# Local machine-specific hyprlock overrides (e.g. fingerprint auth)\n' > "$hypr_dir/hyprlock-local.conf"
    fi
}
