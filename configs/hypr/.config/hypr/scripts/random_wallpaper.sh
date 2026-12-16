#!/usr/bin/env bash
set -euo pipefail

WORKSHOP_PATH="$HOME/.local/share/Steam/steamapps/workshop/content/431960"
WALLPAPER_DIR="$HOME/.config/hypr/wallpaper"

MAIN_MONITOR=$(hyprctl monitors -j 2>/dev/null | jq -r '.[0].name // empty' 2>/dev/null || true)

if command -v linux-wallpaperengine >/dev/null 2>&1 && [ -d "$WORKSHOP_PATH" ] && [ -n "$(ls -A "$WORKSHOP_PATH" 2>/dev/null)" ]; then
    RANDOM_WALL=$(find "$WORKSHOP_PATH" -mindepth 1 -maxdepth 1 -type d | shuf -n 1)
    TITLE=$(jq -r '.title // "Wallpaper Engine"' "$RANDOM_WALL/project.json" 2>/dev/null || echo "Wallpaper Engine")

    pkill -x linux-wallpaperengine 2>/dev/null || true
    notify-send "Wallpaper Engine" "Loading: $TITLE" -i steam 2>/dev/null || true
    if [ -n "$MAIN_MONITOR" ]; then
        linux-wallpaperengine --screen-root "$MAIN_MONITOR" "$RANDOM_WALL" --no-audio --fps 60 &
    fi
    exit 0
fi

# Static wallpaper from ~/.config/hypr/wallpaper via wayle (preferred) -> awww -> swww
# Use `find -L` because GNU Stow (--no-folding) links each wallpaper as a symlink.
WALLPAPER=$(find -L "$WALLPAPER_DIR" -type f \( -name "*.jpg" -o -name "*.png" -o -name "*.webp" \) 2>/dev/null | shuf -n 1 || true)
[ -z "$WALLPAPER" ] && exit 0

if command -v wayle >/dev/null 2>&1; then
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -f "wayle (shell|panel)" >/dev/null 2>&1 && break
        sleep 0.15
    done
fi

SET_OK=false
if command -v wayle >/dev/null 2>&1 && pgrep -f "wayle (shell|panel)" >/dev/null 2>&1; then
    if wayle wallpaper set --fit fill "$WALLPAPER" 2>/dev/null; then
        SET_OK=true
    fi
fi

if [ "$SET_OK" = false ] && command -v awww >/dev/null 2>&1; then
    pgrep -x awww-daemon >/dev/null 2>&1 || (awww-daemon >/dev/null 2>&1 & sleep 0.5)
    awww img "$WALLPAPER" --transition-type fade --transition-fps 60 2>/dev/null || true
elif [ "$SET_OK" = false ] && command -v swww >/dev/null 2>&1; then
    pgrep -x swww-daemon >/dev/null 2>&1 || (swww-daemon >/dev/null 2>&1 & sleep 0.5)
    swww img "$WALLPAPER" --transition-type fade --transition-fps 60 2>/dev/null || true
fi

if command -v hyprgreet-sync >/dev/null 2>&1; then
    hyprgreet-sync "$HOME/.face" "$WALLPAPER" >/dev/null 2>&1 &
fi
