# The following lines were added by Docker Desktop to add commands to your PATH.
export PATH="$PATH:/Users/furminsky/.docker/bin"
# End of Docker Desktop section.

#THIS MUST BE AT THE END OF THE FILE FOR SDKMAN TO WORK!!!
export SDKMAN_DIR="$HOME/.sdkman"
[[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"


# ~/.local/bin (hand-written scripts, Antigravity CLI)
export PATH="$HOME/.local/bin:$PATH"
