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

# Machine-specific environment & secrets (never committed to Git)
[ -f "$HOME/.env.local" ] && source "$HOME/.env.local"
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"
