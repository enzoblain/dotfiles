export PATH="$PATH:/Users/enzoblain/.docker/bin"

starship init fish | source
zoxide init fish | source

alias homeserver='cd /Volumes/"Home Server Enzo"/'

export NARGO_HOME="/Users/enzoblain/.nargo"

export PATH="$PATH:$NARGO_HOME/bin"

fish_add_path -a ~/.ghcup/bin

eval (opam env)
set -gx PATH /Users/enzoblain/.bb $PATH
