# Attach to (or create) a tmux session; inside tmux, switch to it.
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

# yazi, then cd to the directory it was in on quit.
y() {
  local tmp cwd
  tmp="$(mktemp -t yazi-cwd.XXXXXX)"
  yazi "$@" --cwd-file="$tmp"
  IFS= read -r -d '' cwd < "$tmp"
  [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
  rm -f -- "$tmp"
}

# Fuzzy-pick any aerospace window and focus it ({1} is the window id).
ff() {
  aerospace list-windows --all |
    fzf --bind 'enter:become(aerospace focus --window-id {1})'
}

_nv_open() { nvim "$1/$2" }
nvw() { _nv_open "$HOME/work" "$1" }
nvp() { _nv_open "$HOME/personal" "$1" }

_nv_dir_completion() {
  local base
  case $service in
    nvw) base=$HOME/work ;;
    nvp) base=$HOME/personal ;;
  esac
  local -a subdirs
  subdirs=(${base}/*(N/:t))
  _describe "${base:t} subdirectory" subdirs
}
compdef _nv_dir_completion nvw nvp

# Load a tmuxp workspace: `tp cip`, or pick one with fzf.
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
