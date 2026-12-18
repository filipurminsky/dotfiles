export EDITOR="nvim"
export VISUAL="nvim"

# Without this, macOS tools (e.g. aerc) read config from ~/Library/Preferences.
export XDG_CONFIG_HOME="$HOME/.config"

# Bare Linux/SSH/docker sessions leave LANG unset, which breaks Nerd Font icons.
if [[ -z "$LANG" && -z "$LC_ALL" && -z "$LC_CTYPE" ]]; then
  export LANG="C.UTF-8"
fi

export MANPAGER='nvim +Man!'

export PATH="$HOME/.local/bin:$PATH"

# libpq is keg-only in Homebrew; this exposes psql.
if [[ -n "$HOMEBREW_PREFIX" && -d "$HOMEBREW_PREFIX/opt/libpq/bin" ]]; then
  export PATH="$HOMEBREW_PREFIX/opt/libpq/bin:$PATH"
fi

export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'
# Catppuccin Mocha, matching ghostty/tmux/nvim/yazi.
export FZF_DEFAULT_OPTS='--height 40% --layout reverse --border
  --color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8
  --color=fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc
  --color=marker:#b4befe,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8
  --color=selected-bg:#45475a
  --color=border:#6c7086,label:#cdd6f4'
export FZF_CTRL_T_OPTS="--preview 'bat --color=always --style=numbers --line-range :200 {}'"
export FZF_ALT_C_OPTS="--preview 'eza --tree --color=always --level=2 {}'"

export BAT_THEME="Catppuccin Mocha"
