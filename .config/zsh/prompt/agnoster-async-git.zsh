# agnoster's git segment, computed asynchronously with Oh My Zsh's async prompt
# lib and drawn from a cache: no git runs while the prompt is built (was 16 git
# processes, ~150ms, per prompt). Must be sourced after the theme loads, hence
# not directly in $ZSH_CUSTOM where Oh My Zsh would source it too early.

[[ $AGNOSTER_GIT_INLINE == true ]] && return   # keep the theme's synchronous version
(( ${+functions[_omz_register_handler]} )) || return   # Oh My Zsh async lib missing

# Prints: PWD, work-tree top, bg, fg, text, separated by \x1f (can't occur in ref names).
_agnoster_git_async() {
  emulate -L zsh
  (( $+commands[git] )) || return
  local -x GIT_OPTIONAL_LOCKS=0   # never hold index.lock while the user runs git
  local -a info lines
  info=("${(@f)$(command git rev-parse --show-toplevel --git-dir 2>/dev/null)}") || return
  local top=$info[1] gitdir=$info[2]

  local -A cfg
  local line
  for line in "${(@f)$(command git config --get-regexp '^oh-my-zsh\.hide-(status|dirty)$' 2>/dev/null)}"; do
    [[ -n $line ]] && cfg[${line%% *}]=${line#* }   # last value wins, like `git config --get`
  done
  [[ $cfg[oh-my-zsh.hide-status] == 1 ]] && return

  # One status call replaces agnoster's dirty, staged, unstaged and ahead/behind checks.
  local -a flags=(--porcelain=v2 --branch --ignore-submodules=dirty)
  [[ $cfg[oh-my-zsh.hide-dirty] == 1 || $DISABLE_UNTRACKED_FILES_DIRTY == true ]] && flags+=(--untracked-files=no)
  lines=("${(@f)$(command git status $flags 2>/dev/null)}") || return

  local head ab
  local -i dirty=0 staged=0 unstaged=0
  for line in $lines; do
    case $line in
      ('# branch.head '*) head=${line#\# branch.head } ;;
      ('# branch.ab '*)   ab=${line#\# branch.ab } ;;
      ([12u]' '*)
        dirty=1
        [[ $line[3] != . ]] && staged=1
        [[ $line[4] != . ]] && unstaged=1
        # `git add -N`: agnoster shows ✚ for it too
        [[ $line[4] == A ]] && staged=1 ;;
      ('? '*)             dirty=1 ;;
    esac
  done
  [[ $cfg[oh-my-zsh.hide-dirty] == 1 ]] && dirty=0   # affects the colour only, as in agnoster

  local PL_BRANCH_CHAR ref mode
  () {
    local LC_ALL="" LC_CTYPE="en_US.UTF-8"
    PL_BRANCH_CHAR=$'\ue0a0'
  }
  if [[ $head == '(detached)' ]]; then
    ref="◈ $(command git describe --exact-match --tags HEAD 2>/dev/null)" ||
      ref="➦ $(command git rev-parse --short HEAD 2>/dev/null)"
  else
    ref=refs/heads/$head
    if [[ $AGNOSTER_GIT_BRANCH_STATUS == true && $ab == '+'<->' -'<-> ]]; then
      local -i ahead=${${ab%% *}#+} behind=${ab##*-}
      if (( ahead && behind )); then PL_BRANCH_CHAR=$'\u21c5'
      elif (( ahead ));         then PL_BRANCH_CHAR=$'\u21b1'
      elif (( behind ));        then PL_BRANCH_CHAR=$'\u21b0'
      fi
    fi
  fi

  if [[ -e $gitdir/BISECT_LOG ]]; then mode=" <B>"
  elif [[ -e $gitdir/MERGE_HEAD ]]; then mode=" >M<"
  elif [[ -e $gitdir/rebase || -e $gitdir/rebase-apply || -e $gitdir/rebase-merge || -e $gitdir/../.dotest ]]; then mode=" >R>"
  fi

  local bg=$AGNOSTER_GIT_CLEAN_BG fg=$AGNOSTER_GIT_CLEAN_FG
  (( dirty )) && bg=$AGNOSTER_GIT_DIRTY_BG fg=$AGNOSTER_GIT_DIRTY_FG
  local vcs=" "
  (( unstaged )) && vcs+='±'
  (( staged )) && vcs+='✚'
  local text="${${ref:gs/%/%%}/refs\/heads\//$PL_BRANCH_CHAR }${vcs%% }${mode}"
  print -rn -- "$PWD"$'\x1f'"$top"$'\x1f'"$bg"$'\x1f'"$fg"$'\x1f'"$text"
}
_omz_register_handler _agnoster_git_async

# Overrides the theme's prompt_git. Uses the cache only while $PWD is in the same
# work tree, so another repo's state is never shown after a cd.
prompt_git() {
  local -a c=("${(@ps:\x1f:)_OMZ_ASYNC_OUTPUT[_agnoster_git_async]}")
  (( $#c == 5 )) || return
  if [[ $PWD != $c[1] ]]; then
    local d=${PWD:A}
    [[ $d == $c[2] || $d == $c[2]/* ]] || return
    while [[ $d != $c[2] ]]; do
      [[ -e $d/.git ]] && return         # nested repo or submodule
      d=${d:h}
    done
  fi
  prompt_segment "$c[3]" "$c[4]"
  echo -n "$c[5]"
}
