# Arch Linux Modular Dotfiles & Bootstrap Framework

A clean, hardware-agnostic, **two-repo** Arch Linux + Hyprland provisioning framework built with **GNU Stow (`--no-folding`)**, composable package bundles, and decoupled machine profiles.

## Architecture

This repository intentionally contains **zero personal data, zero hardcoded `/home/<user>` paths, and zero secrets**. Machine-specific profiles, personal overrides (monitors, fingerprint auth, Git identity), and per-PC package additions/exclusions live in a separate **private profiles repository** (or a future encrypted S3 backend).

```text
dotfiles/
├── dotfiles              # Unified CLI (install | pull | sync | stow | profile | doctor | check-secrets)
├── lib/                  # Modular bash libraries (common, hardware, profiles, packages)
├── configs/              # Stow packages (hypr, wayle, rofi, dunst, ghostty, zsh, tmux, zed, ...)
├── pkgs/                 # Composable thematic package bundles (base, desktop, dev, gaming, security, ...)
│   └── gpu/              # Hardware-specific drivers (amd, intel, nvidia-pascal, nvidia-open, hybrid-amd-nvidia)
├── hosts/                # Reusable Hyprland templates (gpu/, form-factor/, hyprlock/)
├── profiles/examples/    # Public example machine profiles (desktop, laptop, minimal)
├── system/               # /etc provisioning (greetd, NVIDIA modeset, Snapper BTRFS, sbctl Secure Boot, UFW/TPM2)
├── archinstall/          # Minimal Arch Linux ISO installation presets
└── docs/                 # Installation guide, multi-PC profile guide & encrypted backup roadmap
```

## Quick Start (Fresh Arch Linux Machine)

1. Boot the Arch ISO and install a minimal base system (see [docs/INSTALLATION.md](docs/INSTALLATION.md)).
2. Clone this repository via **HTTPS** (works before SSH keys exist) and run the bootstrap:

```bash
git clone https://github.com/lyzstrik/dotfiles.git ~/dotfiles
cd ~/dotfiles
./dotfiles install
```

During `./dotfiles install`, the installer will:
1. Verify base tools (`stow`, `git`, `zsh`, `jq`, `python`, `base-devel`, `pciutils`).
2. Connect your private profiles repository (e.g. `dotfiles-profiles`) or fall back to `profiles/examples/`.
3. Auto-detect form factor (desktop / laptop / ASUS ROG) and GPU (**AMD**, **Intel**, **NVIDIA Pascal**, **NVIDIA Open/Modern**, or **Hybrid AMD+NVIDIA**).
4. Let you pick a profile (`desktop`, `laptop`, `minimal`) and optionally toggle bundles.
5. Enable `[multilib]` automatically when needed, validate repo packages, bootstrap `yay-bin`, and install only the resolved packages for that profile.
6. Safely back up any conflicting files and link configs with `stow --no-folding`.
7. Optionally configure `/etc` (`greetd`, NVIDIA modeset, user groups, system services).

## Daily Multi-PC Workflow (Laptop <-> Desktop)

### Export changes from the current PC
```bash
./dotfiles sync
```
- Finds newly installed packages on this PC (ignoring kernels & `*-debug`).
- Interactively routes each new package to:
  - a **shared bundle** in `pkgs/*.txt` (public `dotfiles` repo),
  - a **personal profile** (`desktop`, `laptop`, or both -> private `dotfiles-profiles` repo), or
  - local ignore list.
- Runs the built-in secret & hardcoded-path scanner before committing and pushing.

### Import updates onto another PC
```bash
./dotfiles pull
```
- Pulls both the public `dotfiles` repo and the private `dotfiles-profiles` repo.
- Re-stows only the active profile's modules and refreshes personal overrides.
- Computes the package diff for **this PC's profile only** (respecting `EXCLUDE_PKGS`) and installs missing packages.
- Runs `./dotfiles doctor`.

### Manage profiles directly
```bash
./dotfiles profile list
./dotfiles profile show laptop
./dotfiles profile use desktop
./dotfiles profile add-pkg laptop aur:supergfxctl
./dotfiles profile exclude-pkg laptop freecad
./dotfiles doctor
./dotfiles check-secrets
```

## Documentation

- [docs/INSTALLATION.md](docs/INSTALLATION.md) — Complete zero-to-desktop Arch Linux installation guide.
- [docs/PROFILES.md](docs/PROFILES.md) — Two-repo profile design and multi-PC synchronization.
- [docs/ROADMAP-BACKUP.md](docs/ROADMAP-BACKUP.md) — Side-project blueprint for an encrypted S3/cloud PC backup & profile backend.
