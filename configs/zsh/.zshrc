# ==============================================================================
# ZSH CONFIGURATION (Portable, Hardware-Agnostic)
# ==============================================================================

export ZSH="$HOME/.oh-my-zsh"
plugins=(git)

if [ -f "$ZSH/oh-my-zsh.sh" ]; then
    source "$ZSH/oh-my-zsh.sh"
fi

# Prompt & Multiplexer
export STARSHIP_CONFIG="$HOME/.config/starship/starship.toml"
export TMUX_CONF="$HOME/.config/tmux/tmux.conf"

if command -v starship >/dev/null 2>&1; then
    eval "$(starship init zsh)"
fi

if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init zsh)"
fi

# Locale & Editor
export LANG="${LANG:-en_US.UTF-8}"
if [[ -n "${SSH_CONNECTION:-}" ]]; then
    export EDITOR='vim'
else
    export EDITOR='nvim'
fi

# Aliases
alias vim="nvim"
alias vi="nvim"
alias zed="zeditor"
alias k="kubectl"

# PATH Helpers (guarded so missing toolchains never error on fresh machines)
if [ -f "$HOME/.local/bin/env" ]; then
    . "$HOME/.local/bin/env"
elif [ -d "$HOME/.local/bin" ]; then
    export PATH="$HOME/.local/bin:$PATH"
fi

if [ -d "$HOME/.cargo/bin" ]; then
    export PATH="$HOME/.cargo/bin:$PATH"
fi

if [ -d "$HOME/Android/Sdk" ]; then
    export ANDROID_HOME="$HOME/Android/Sdk"
    export PATH="$ANDROID_HOME/platform-tools:$PATH"
fi

if [ -d "$HOME/fvm/default/bin" ]; then
    export PATH="$HOME/fvm/default/bin:$PATH"
fi

# Yazi cwd-switching wrapper
function y() {
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
    command yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd"
    rm -f -- "$tmp"
}

# FNM (Fast Node Manager)
if command -v fnm >/dev/null 2>&1; then
    eval "$(fnm env --use-on-cd)"
fi

# Kubernetes quick helpers
export do="--dry-run=client -o yaml"
export now="--force --grace-period=0"

# ArchKeeper optional post-update hook (toggle ON/OFF inside `archkeeper` -> Settings tab)
_archkeeper_maybe_launch() {
    local exit_code=$1
    shift
    [ "$exit_code" -ne 0 ] && return "$exit_code"
    command -v archkeeper >/dev/null 2>&1 || return 0
    archkeeper --check-hook || return 0

    local should_trigger=false
    if [ $# -eq 0 ]; then
        should_trigger=true
    else
        case "$1" in
            -S|-Sy|-Syu|-Su|-Syyu|-R|-Rs|-Rns|-U) should_trigger=true ;;
            -S*) [[ "$1" != *s* && "$1" != *i* && "$1" != *l* ]] && should_trigger=true ;;
        esac
    fi

    if [ "$should_trigger" = true ]; then
        local reply
        printf '\n\033[1;34m[ArchKeeper]\033[0m Open TUI to triage packages / clean caches? [Y/n]: '
        read -r reply
        if [[ -z "$reply" || "$reply" =~ ^[Yy]$ ]]; then
            archkeeper --post-update
        fi
    fi
}

if command -v paru >/dev/null 2>&1; then
    paru() {
        command paru "$@"
        _archkeeper_maybe_launch $? "$@"
    }
fi

if command -v yay >/dev/null 2>&1; then
    yay() {
        command yay "$@"
        _archkeeper_maybe_launch $? "$@"
    }
fi

# Machine-specific environment & secrets (never committed to Git)
[ -f "$HOME/.env.local" ] && source "$HOME/.env.local"
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"

# >>> zkeep dynamic completions >>>
if command -v zkeep >/dev/null 2>&1; then source <(COMPLETE=zsh zkeep); fi
# <<< zkeep dynamic completions <<<
