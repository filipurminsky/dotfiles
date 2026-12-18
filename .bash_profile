# The following lines were added by Docker Desktop to add commands to your PATH.
export PATH="$PATH:/Users/furminsky/.docker/bin"
# End of Docker Desktop section.

command -v mise >/dev/null 2>&1 && eval "$(mise activate bash --shims)"

export PATH="$HOME/.local/bin:$PATH"
