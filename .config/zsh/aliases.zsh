alias v=nvim
alias vim=nvim
alias h='history'
alias hsi='history | grep -i'
alias fabric='fabric-ai'

alias ls='eza --group-directories-first --icons=auto'
alias ll='eza -l --git --group-directories-first --icons=auto'
alias la='eza -la --git --group-directories-first --icons=auto'
alias lt='eza --tree --level=2 --icons=auto'

alias cat='bat --paging=never'

alias lg='lazygit'

alias kubectl='kubecolor'
alias k='kubecolor'
(( $+functions[_kubectl] )) && compdef kubecolor=kubectl

# Bare repo: git dir ~/.dotfiles, work tree $HOME.
alias dotfiles='git --git-dir=$HOME/.dotfiles --work-tree=$HOME'
