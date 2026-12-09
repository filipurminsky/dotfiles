# The following lines were added by Docker Desktop to add commands to your PATH.
export PATH="$PATH:/Users/furminsky/.docker/bin"
# End of Docker Desktop section.

# ~/.zprofile — login-shell setup (tracked in dotfiles).
#
# Put Homebrew on PATH portably. macOS gets brew via /etc/paths.d, but Linux
# (Linuxbrew) has no such mechanism, so we eval `brew shellenv` for whichever
# prefix exists. Harmless re-affirm on macOS; essential on Linux.
for _b in /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew "$HOME/.linuxbrew"; do
  if [[ -x "$_b/bin/brew" ]]; then
    eval "$("$_b/bin/brew" shellenv)"
    break
  fi
done
unset _b


# ~/.local/bin (hand-written scripts, Antigravity CLI)
export PATH="$HOME/.local/bin:$PATH"

eval "$(/opt/homebrew/bin/brew shellenv zsh)"
