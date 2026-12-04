# Two-Repo Profile Architecture (Public Dotfiles + Private Profiles)

## Why Two Repositories?

| Concern | Repository | Visibility | Examples |
| :--- | :--- | :--- | :--- |
| Reusable configs, scripts, thematic package bundles | `dotfiles` | Public | `configs/`, `pkgs/*.txt`, `lib/`, `system/` |
| Machine profiles, per-PC exclusions, personal overrides | `dotfiles-profiles` | **Private** (or future S3) | `profiles/desktop.conf`, `profiles/laptop.conf`, `shared/gitconfig.local`, `overrides/*/hypr-local.conf` |

This guarantees:
- **Zero personal leakage** in the public repo (no personal Git email, monitor serials, private hostnames, or API keys).
- **Clean multi-PC sync**: adding `asusctl` or `fprintd` on your laptop never pollutes your desktop; adding `steam` or `freecad` on your desktop never pollutes your laptop.

## Private Profiles Repository Layout

```text
dotfiles-profiles/
├── README.md
├── shared/
│   └── gitconfig.local          # Personal git user.name, user.email, SSH URL rules
├── profiles/
│   ├── desktop.conf             # Bundles + EXTRA_PKGS + EXCLUDE_PKGS + STOW_PACKAGES
│   └── laptop.conf
└── overrides/
    ├── desktop/
    │   └── hypr-local.lua       # e.g. hl.monitor({ output = "DP-1", mode = "3440x1440@160", ... })
    └── laptop/
        ├── hypr-local.lua       # e.g. eDP-1 display + ROG tweaks
        └── hyprlock-local.conf  # e.g. fingerprint sensor auth block
```

## Package Resolution Formula

For any machine with active profile `<P>`:

```text
Resolved Packages = (Union of PKG_BUNDLES) + (gpu/<GPU_PROFILE>.txt) + EXTRA_PKGS - EXCLUDE_PKGS
```

## Common Operations

```bash
# Connect private profiles repo on a machine
./dotfiles profile init git@github.com:<user>/dotfiles-profiles.git

# Switch active profile
./dotfiles profile use laptop

# Inspect resolved package counts & exclusions
./dotfiles profile show laptop

# Add or exclude a single package for a specific machine
./dotfiles profile add-pkg desktop freecad
./dotfiles profile exclude-pkg laptop freecad

# Export changes from current PC (interactively choose public bundle vs private profile)
./dotfiles sync

# Import updates on another PC
./dotfiles pull
```
