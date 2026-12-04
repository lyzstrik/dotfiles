# Side-Project Roadmap: Encrypted S3/Cloud PC Backup & Profile Backend

This document tracks the planned companion tool to back up personal machine state, secrets, AI agent configs, and dotfiles profiles to an **end-to-end encrypted S3/object-storage bucket** (R2, Backblaze B2, AWS S3, MinIO, Scaleway, etc.).

## Goals

1. **Zero-knowledge client-side encryption** before upload (e.g. `age` / X25519 + ChaCha20-Poly1305 or `restic` / `borg` style chunked dedup).
2. **Pluggable backend for `dotfiles` (`PROFILES_BACKEND="s3-encrypted"`)** in `lib/profiles.sh`:
   - `pull_profiles_backend()` -> download + decrypt profile bundle into `~/.config/dotfiles/profiles-repo`
   - `push_profiles_backend()` -> encrypt + upload diff to `s3://<bucket>/profiles/`
3. **Full PC personal state backup** (things that do **not** belong in Git dotfiles):
   - `~/.env.local`, `~/.ssh/` (encrypted), GPG keys
   - AI agent configurations (`~/.claude/settings.json`, `~/.config/opencode/`, custom skills/MCP definitions — excluding ephemeral caches/logs)
   - Selected app databases / project workspaces / browser profiles
4. **Automated scheduled backups** via `systemd --user` timers with retention policies (`keep-daily`, `keep-weekly`, `keep-monthly`) and restore verification (`backup verify`).

## Suggested Tech Stack

- **Language:** Rust or Go (single static binary, fast chunking & crypto, easy AUR/pacman packaging)
- **Crypto:** `age` / `argon2id` + `chacha20poly1305` (or wrapping `restic` for deduplicated encrypted snapshots + a thin declarative manifest `backup.toml`)
- **Storage:** S3-compatible API (Cloudflare R2 / Backblaze B2 / Scaleway Object Storage / MinIO)

## Integration Hook in `dotfiles`

`lib/profiles.sh` already reads `~/.config/dotfiles/backend.conf`:

```bash
PROFILES_BACKEND="s3-encrypted"
PROFILES_S3_URI="s3://my-encrypted-backups/dotfiles-profiles"
PROFILES_KEY_FILE="~/.config/dotfiles/age.key"
```

Once the backup CLI is built, only two functions in `lib/profiles.sh` (`pull_profiles_backend` and `push_profiles_backend`) need to delegate to it.
