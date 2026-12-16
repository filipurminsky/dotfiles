# ~/.zshrc — Oh My Zsh bootstrap.
#
# Personal config is split into auto-loaded files under $ZSH_CUSTOM
# (~/.config/zsh/*.zsh), which Oh My Zsh sources for you:
#   exports.zsh    environment variables
#   aliases.zsh    personal aliases
#   functions.zsh  shell functions (ts_work, ts_personal, nvw, nvp, y, ...)
#   tools.zsh      tool init (fnm, sdkman, zoxide, iterm2)
# Only theme-dependent prompt code lives here (see bottom), because it
# must run after Oh My Zsh loads the theme.

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# NOTE: ZSH_DISABLE_COMPFIX=true is deliberately NOT set. It skips Oh My Zsh's
# compaudit check for group/world-writable fpath dirs, and is widely cited as a
# startup win — but measured here (20 warm runs, A/B via ZDOTDIR) it saves only
# ~8ms of CPU per shell, which does not pay for losing the check. Startup is
# ~200ms and dominated by _omz_source, not compaudit; look there first if this
# ever needs trimming.

# Keep personal customizations OUTSIDE the OMZ install (which is its own git
# repo) so they can be tracked in the dotfiles repo. Must be set before
# sourcing oh-my-zsh.sh. Plugins/completions/themes live here too.
export ZSH_CUSTOM="$HOME/.config/zsh"

# Theme — see https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
ZSH_THEME="agnoster"
DEFAULT_USER=${USER:-$(whoami)}   # $USER avoids forking whoami; fallback for containers

# Run a tool's shell-init command (e.g. `zoxide init zsh`) via a cached copy of
# its output instead of forking it on every shell start. The cache is rebuilt
# when the tool's resolved binary path or mtime changes (i.e. on upgrade), so it
# never goes stale. Only use for tools whose init output is static — NOT fnm,
# whose output embeds a per-shell path. Returns 1 if the tool isn't installed.
# Clear by hand with: rm -rf ~/.cache/zsh-init
_cached_eval() {
  local bin=${commands[$1]:A}
  [[ -n $bin ]] || return 1
  zmodload -F zsh/stat b:zstat
  local stamp="# $bin $(zstat +mtime $bin)" line
  local cache=${XDG_CACHE_HOME:-$HOME/.cache}/zsh-init/${(j:_:)${@//\//_}}.zsh
  [[ -r $cache ]] && read -r line < $cache
  if [[ $line != $stamp ]]; then
    mkdir -p ${cache:h}
    { print -r -- $stamp; "$@" } >| $cache || { rm -f $cache; return 1; }
  fi
  source $cache
}

# Which plugins to load (standard plugins in $ZSH/plugins/, custom in
# $ZSH_CUSTOM/plugins/). Add wisely — too many slow down shell startup.
#
# zsh-vi-mode is skipped inside Neovim's terminal ($NVIM is set there): nvim
# already provides modal editing for the terminal buffer, and two vi layers
# fight over Esc. In a real terminal / tmux it loads normally.
plugins=(fzf-tab zsh-syntax-highlighting zsh-autosuggestions git aws kubectl docker terraform)
[[ -z $NVIM ]] && plugins+=(zsh-vi-mode)

# zsh-vi-mode treats a lone Esc as "exit insert mode" once ZVM_ESCAPE_KEYTIMEOUT
# elapses (default 0.03s) -- far too short to also type Esc+. (insert-last-word,
# bound in the post-init hook below), so that chord never registers. Widen the
# window so Esc-prefixed insert bindings are reachable. Trade-off: a bare
# Esc->normal now waits this long. 0.2s balances both; raise toward 0.3 if Esc+.
# gets missed, lower for snappier mode switches.
ZVM_ESCAPE_KEYTIMEOUT=0.2

source $ZSH/oh-my-zsh.sh

# Commands typed with a leading space stay out of history (for one-off
# secrets). Oh My Zsh's lib/history.zsh sets this too; stated here so it
# doesn't depend on that default. Atuin honours the leading space as well.
setopt HIST_IGNORE_SPACE

# --- Theme-dependent prompt config ----------------------------------------
# Must stay here: it wraps the agnoster theme's build_prompt, so the theme
# has to be loaded first (Oh My Zsh loads it inside the source line above,
# after the $ZSH_CUSTOM/*.zsh files).

# zsh-vi-mode: single-char mode indicator (i/n/v/V/r) as the leftmost
# agnoster segment. Drawn via a wrapper around build_prompt so we don't
# edit the theme file (survives Oh My Zsh updates).
prompt_vi_mode() {
  [[ -n $ZVM_MODE ]] || return   # no segment when zsh-vi-mode isn't loaded (inside nvim)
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

# Date/time segment. Defined here (not in the theme file) so it survives Oh My
# Zsh updates and is tracked in the dotfiles repo.
prompt_time() {
  prompt_segment black cyan "%D{%Y-%m-%d %H:%M:%S}"
}

# "Where am I" context: replace agnoster's subtle user@host with a clear,
# distinctly-colored segment for Docker containers and SSH sessions. Nothing
# shows in a normal local shell. agnoster already calls prompt_context inside
# build_prompt, so overriding it here (after the theme) is all that's needed.
#   - container name isn't visible from inside Docker; we show $HOST (the
#     container hostname/ID) unless $PROMPT_BOX_NAME is set for a friendly label.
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

# Wrap agnoster's build_prompt, preserving $? so the error/status segment
# still works ( exit $ret restores the exit code build_prompt reads).
if (( ! ${+functions[_agnoster_orig_build_prompt]} )); then
  functions[_agnoster_orig_build_prompt]=${functions[build_prompt]}
fi
build_prompt() {
  local ret=$?
  prompt_vi_mode
  prompt_time
  ( exit $ret )
  _agnoster_orig_build_prompt
}

# Redraw the prompt the moment the mode changes.
function zvm_after_select_vi_mode() { zle reset-prompt; }

# fzf + atuin key tools. Defined once, initialized differently depending on
# whether zsh-vi-mode is loaded.
_init_keytools() {
  # fzf completion + key bindings (Ctrl-T files, Alt-C cd, Ctrl-R history).
  # Sourced first so atuin can override Ctrl-R below.
  _cached_eval fzf --zsh
  # zsh-vi-mode and fzf's ** completion can both replace Tab. Restore
  # fzf-tab after their initialization; keep fzf's Ctrl-T and Alt-C bindings.
  if (( $+widgets[fzf-tab-complete] )); then
    bindkey -M emacs '^I' fzf-tab-complete
    bindkey -M viins '^I' fzf-tab-complete
  fi
  # atuin: SQLite-backed history search. Owns Ctrl-R (overrides fzf's).
  # --disable-up-arrow keeps Up as plain previous-command (predictable in vi).
  _cached_eval atuin init zsh --disable-up-arrow
}

if [[ -z $NVIM ]]; then
  # zsh-vi-mode is loaded: its keymaps are applied AFTER .zshrc, so key setup
  # must run in its post-init hook or it gets clobbered.
  function zvm_after_init() {
    zvm_bindkey viins '^U' kill-whole-line   # restore Ctrl+U = kill whole line
    # Esc+. = insert last word of previous command (readline's yank-last-arg);
    # repeat to cycle through earlier commands. insert-last-word stays in insert
    # mode and inserts only the last word. Relies on the widened
    # ZVM_ESCAPE_KEYTIMEOUT above so the '.' is read before zsh-vi-mode decides
    # the lone Esc meant "exit insert mode".
    zvm_bindkey viins '^[.' insert-last-word
    _init_keytools
    # atuin binds Ctrl-R in BOTH viins and vicmd, clobbering vi's redo in
    # command mode. Give command-mode Ctrl-R back to redo (atuin keeps insert).
    bindkey -M vicmd '^R' redo
  }
else
  # Inside Neovim's terminal: no zsh-vi-mode, so init fzf/atuin directly now.
  _init_keytools
fi

# Fabric: quick raw question against the LiteLLM/Bedrock endpoint.
# -r omits temperature/top_p (Bedrock Claude Sonnet 5 rejects them);
# -s streams; raw_query sends the prompt with no extra system prompt.
#   Usage:  ?? explain the CAP theorem
# '??' must be an ALIAS, not a function: a bare ?? command word is a glob and
# zsh would expand it to 2-char filenames in $PWD (e.g. ~/go -> "go") before
# ever finding a function. Alias expansion happens before globbing, so it wins;
# noglob then keeps the question text from being globbed too.
_fabric_ask() { echo "$*" | fabric -r -sp raw_query; }
alias -- '??'='noglob _fabric_ask'

# Open a PDF in zathura, detached and focused.
#   Usage:  pdf report.pdf
# Shares ~/.local/bin/zathura-open with yazi's opener rule; see that script for
# why it execs the in-bundle binary and nudges the window to the front.
alias pdf='zathura-open'

#THIS MUST BE AT THE END OF THE FILE FOR SDKMAN TO WORK!!!
export SDKMAN_DIR="$HOME/.sdkman"
[[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"

# agent-portunus sandbox
export PATH="$HOME/personal/agent-portunus/bin:$PATH"
