#!/bin/bash

DEST_DIR="$HOME/.local/share/applications/steam-games"
mkdir -p "$DEST_DIR"
rm -f "$DEST_DIR"/*.desktop

echo "Génération des icônes officielles natives pour Rofi..."

for acf in ~/.local/share/Steam/steamapps/*.acf /mnt/games/SteamLibrary/steamapps/*.acf; do
    [ -f "$acf" ] || continue

    appid=$(awk -F'"' '/"appid"/ {print $4}' "$acf")
    name=$(awk -F'"' '/"name"/ {print $4}' "$acf")

    # 🛑 LE FILTRE
    if [[ "$name" == *"Proton"* ]] || [[ "$name" == *"Steam Linux Runtime"* ]] || [[ "$name" == *"Steamworks"* ]]; then
        continue
    fi

    if [ -n "$appid" ] && [ -n "$name" ]; then
        safe_name=$(echo "$name" | tr -cd 'a-zA-Z0-9_-')

        # 1. La méthode propre : On demande à Rofi de chercher l'icône système HD de Steam
        ICON="steam_icon_${appid}"

        # 2. Si l'icône système HD n'est pas encore générée, on va chercher l'icône de ta liste Steam (Image 1)
        if ! ls ~/.local/share/icons/hicolor/*/apps/steam_icon_"${appid}".* 1> /dev/null 2>&1; then
            CACHE_ICON="$HOME/.local/share/Steam/appcache/librarycache/${appid}_icon.jpg"
            if [ -f "$CACHE_ICON" ]; then
                ICON="$CACHE_ICON"
            else
                ICON="steam" # Secours absolu
            fi
        fi

        cat <<EOF > "$DEST_DIR/${safe_name}_${appid}.desktop"
[Desktop Entry]
Name=$name
Exec=steam steam://rungameid/$appid
Icon=$ICON
Terminal=false
Type=Application
Categories=Game;
EOF
        echo "✔ Raccourci mis à jour : $name"
    fi
done

update-desktop-database ~/.local/share/applications
echo "Terminé ! Les icônes de ton Rofi seront maintenant identiques à celles de Steam."
