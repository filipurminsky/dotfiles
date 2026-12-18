# The following lines were added by Docker Desktop to add commands to your PATH.
export PATH="$PATH:/Users/furminsky/.docker/bin"
# End of Docker Desktop section.

# Homebrew on PATH (needed on Linux; macOS has /etc/paths.d). `brew shellenv` is
# a ~17ms fork, so its output is cached until brew or its shellenv script changes.
for _b in /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew "$HOME/.linuxbrew"; do
  if [[ -x "$_b/bin/brew" ]]; then
    _bc="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-init/brew_shellenv${_b//\//_}.zsh"
    _bs=("$_b"/{,Homebrew/}Library/Homebrew/cmd/shellenv.sh(N))
    if (( $#_bs )) && [[ ! -s $_bc || $_bs[1] -nt $_bc || $_b/bin/brew -nt $_bc ]]; then
      # temp file + mv: a shell starting meanwhile never reads a half-written cache
      mkdir -p "${_bc:h}" && "$_b/bin/brew" shellenv zsh >| "$_bc.$$" && mv -f "$_bc.$$" "$_bc"
    fi
    if (( $#_bs )) && [[ -s $_bc ]]; then
      source "$_bc"
    else
      eval "$("$_b/bin/brew" shellenv)"
    fi
    break
  fi
done
unset _b _bc _bs

export PATH="$HOME/.local/bin:$PATH"
