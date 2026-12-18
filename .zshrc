# Oh My Zsh bootstrap. Personal config lives in $ZSH_CUSTOM/*.zsh (auto-sourced);
# only code that must run after the theme loads is here.

export ZSH="$HOME/.oh-my-zsh"
export ZSH_CUSTOM="$HOME/.config/zsh"

# Keep fpath identical in every shell (login, nested, nvim). Oh My Zsh rebuilds
# its completion dump (~0.85s) whenever fpath differs from the last shell's, and
# the FPATH exported by `brew shellenv` made nested shells stack duplicates.
typeset -U fpath
fpath=(${fpath:#($ZSH|$ZSH_CUSTOM)/*})
() {
  local d=${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions
  [[ -d $d ]] && fpath=($d ${fpath:#$d})
}

ZSH_THEME="agnoster"
DEFAULT_USER=${USER:-$(whoami)}

# Source a tool's shell-init output from a cache, rebuilt when the binary changes.
# Only for static output (not `mise activate`, which embeds PATH).
# Clear with: rm -rf ~/.cache/zsh-init
_cached_eval() {
  local bin=${commands[$1]:A}
  [[ -n $bin ]] || return 1
  zmodload -F zsh/stat b:zstat
  local -a mtime; zstat -A mtime +mtime $bin
  local stamp="# $bin $mtime" line
  local cache=${XDG_CACHE_HOME:-$HOME/.cache}/zsh-init/${(j:_:)${@//\//_}}.zsh
  [[ -r $cache ]] && read -r line < $cache
  if [[ $line != $stamp ]]; then
    mkdir -p ${cache:h}
    { print -r -- $stamp; "$@" } >| $cache || { rm -f $cache; return 1; }
  fi
  source $cache
}

plugins=(fzf-tab zsh-syntax-highlighting zsh-autosuggestions git aws kubectl docker terraform)
# Inside nvim's terminal a second vi layer fights nvim over Esc.
[[ -z $NVIM ]] && plugins+=(zsh-vi-mode)

# Long enough to type Esc+. (insert-last-word) before Esc alone switches to normal mode.
ZVM_ESCAPE_KEYTIMEOUT=0.2

# zsh-vi-mode.zsh is 270K; loading a byte-compiled copy skips ~9ms of parsing.
# zsh ignores a .zwc older than its source, so this can never run stale code.
() {
  local f=$ZSH_CUSTOM/plugins/zsh-vi-mode/zsh-vi-mode.zsh
  [[ -r $f && -w ${f:h} && ! $f.zwc -nt $f ]] && zcompile -- $f 2>/dev/null
}

# Wrap widgets once (in zvm_after_init below) instead of on every prompt (~11ms).
ZSH_AUTOSUGGEST_MANUAL_REBIND=1

source $ZSH/oh-my-zsh.sh

setopt HIST_IGNORE_SPACE

# --- Prompt: must come after the theme is loaded ---------------------------

prompt_vi_mode() {
  [[ -n $ZVM_MODE ]] || return
  local char bg
  case $ZVM_MODE in
    $ZVM_MODE_NORMAL)      char='n'; bg='blue'   ;;
    $ZVM_MODE_INSERT)      char='i'; bg='green'  ;;
    $ZVM_MODE_VISUAL)      char='v'; bg='yellow' ;;
    $ZVM_MODE_VISUAL_LINE) char='V'; bg='yellow' ;;
    $ZVM_MODE_REPLACE)     char='r'; bg='red'    ;;
    *)                     char='i'; bg='green'  ;;
  esac
  prompt_segment "$bg" black "$char"
}

prompt_time() {
  prompt_segment black cyan "%D{%Y-%m-%d %H:%M:%S}"
}

# Overrides agnoster's: a visible segment in containers and over SSH only.
prompt_context() {
  if [[ -f /.dockerenv || -f /run/.containerenv ]]; then
    prompt_segment blue white " ${PROMPT_BOX_NAME:-$HOST}"
  fi
  if [[ -n "$SSH_CONNECTION" || -n "$SSH_TTY" ]]; then
    prompt_segment yellow black " %n@%m"
  elif [[ "$USERNAME" != "$DEFAULT_USER" ]]; then
    prompt_segment "${AGNOSTER_CONTEXT_BG:-black}" "${AGNOSTER_CONTEXT_FG:-default}" "%n@%m"
  fi
}

if (( ! ${+functions[_agnoster_orig_build_prompt]} )); then
  functions[_agnoster_orig_build_prompt]=${functions[build_prompt]}
fi
build_prompt() {
  local ret=$?
  prompt_vi_mode
  prompt_time
  ( exit $ret )   # restore $? for agnoster's status segment
  _agnoster_orig_build_prompt
}

source $ZSH_CUSTOM/prompt/agnoster-async-git.zsh

function zvm_after_select_vi_mode() { zle reset-prompt; }

_init_keytools() {
  _cached_eval fzf --zsh
  # zsh-vi-mode and fzf both take Tab; give it back to fzf-tab.
  if (( $+widgets[fzf-tab-complete] )); then
    bindkey -M emacs '^I' fzf-tab-complete
    bindkey -M viins '^I' fzf-tab-complete
  fi
  # After fzf, so atuin owns Ctrl-R.
  _cached_eval atuin init zsh --disable-up-arrow
}

if [[ -z $NVIM ]]; then
  # zsh-vi-mode applies its keymaps after .zshrc; bindings made earlier get clobbered.
  function zvm_after_init() {
    zvm_bindkey viins '^U' kill-whole-line
    zvm_bindkey viins '^[.' insert-last-word
    _init_keytools
    bindkey -M vicmd '^R' redo   # atuin takes ^R in vicmd too
    # Now that zsh-vi-mode, fzf and atuin have created their widgets.
    (( $+functions[_zsh_autosuggest_bind_widgets] )) && _zsh_autosuggest_bind_widgets
  }
  # Bound in zvm_after_init instead. Kept when re-sourcing, as that hook won't run again.
  if (( $+functions[_zsh_autosuggest_start] )) && [[ $ZVM_INIT_DONE != true ]]; then
    add-zsh-hook -d precmd _zsh_autosuggest_start
  fi
else
  _init_keytools
fi

# -r: Bedrock's Claude rejects temperature/top_p. Usage: ?? explain the CAP theorem
# An alias, not a function: a bare ?? would be globbed to 2-char filenames first.
_fabric_ask() { echo "$*" | fabric -r -sp raw_query; }
alias -- '??'='noglob _fabric_ask'

alias pdf='zathura-open'

export PATH="$HOME/personal/agent-portunus/bin:$PATH"
