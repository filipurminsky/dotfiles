# Custom shell functions
# Auto-sourced by Oh My Zsh from $ZSH_CUSTOM during `source $ZSH/oh-my-zsh.sh`.

# Attach to (or create) a persistent tmux session by name. Work and personal
# projects live in separate sessions so their windows never mix.
# Inside tmux: switch to the target session, or just restart the shell if
# already in it.
_ts_attach() {
  local name="$1"

  if ! tmux has-session -t "=$name" 2>/dev/null; then
    tmux new-session -d -s "$name"
  fi

  if [ -n "$TMUX" ]; then
    if [ "$(tmux display-message -p '#S')" = "$name" ]; then
      exec zsh
    fi
    tmux switch-client -t "=$name"
    return
  fi

  exec tmux attach -t "=$name"
}

ts_work()     { _ts_attach work; }
ts_personal() { _ts_attach personal; }

# Launch yazi as a navigation tool: on quit, cd the shell into the directory
# yazi was last in (via --cwd-file). Official wrapper from the yazi docs.
y() {
  local tmp cwd
  tmp="$(mktemp -t yazi-cwd.XXXXXX)"
  yazi "$@" --cwd-file="$tmp"
  IFS= read -r -d '' cwd < "$tmp"
  [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
  rm -f -- "$tmp"
}

# Fuzzy-pick any open window (across all workspaces) and focus it.
# aerospace prints "<window-id> | <app> | <title>", so {1} is the window id.
# `become` replaces fzf with the focus call, so nothing lingers on screen.
ff() {
  aerospace list-windows --all |
    fzf --bind 'enter:become(aerospace focus --window-id {1})'
}

# Open a repo under ~/git in nvim, with tab-completion of subdirectories.
nv() {
  nvim "$HOME/git/$1"
}

_nv_completion() {
  local -a subdirs
  subdirs=(${HOME}/git/*(N/))
  subdirs=(${subdirs:t})
  _describe 'git subdirectory' subdirs
}
compdef _nv_completion nv

# Pick a private tmuxp workspace, or open one directly with `tp cip`.
# tmuxp attaches/switches to existing sessions and creates missing ones.
tp() {
  local config_dir="${TMUXP_CONFIGDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/tmuxp}"
  local workspace
  if (( $# )); then
    tmuxp load --yes "$@"
    return
  fi
  local -a configs
  configs=("$config_dir"/*.(yaml|yml|json)(N))
  if (( ! $#configs )); then
    print -u2 "No tmuxp workspaces in $config_dir"
    return 1
  fi
  workspace=$(printf '%s\n' "${configs[@]:t}" | fzf --prompt='Workspace> ') || return
  tmuxp load --yes "$config_dir/$workspace"
}
