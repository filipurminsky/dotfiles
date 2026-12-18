# mise in shims mode: `mise activate` costs ~35ms per shell plus ~12ms per prompt.
# Shims don't put mise's [env] into the shell, so per-directory env vars stay with
# direnv. Run `mise reshim` after `npm install -g`.
# Moved to the front because path_helper pushes it behind /usr/bin in login shells.
if (( $+commands[mise] )); then
  () {
    local shims=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims
    path=($shims ${path:#$shims})
  }
fi

_cached_eval zoxide init zsh
_cached_eval direnv hook zsh
