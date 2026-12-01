# 00-init.sh: shell options, history and completion. Loaded first.

# Where the bashrc repo is checked out (~/.config/bash is a link into it)
DOTFILES="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
export DOTFILES

# History
HISTCONTROL=ignoreboth      # skip duplicates and lines starting with a space
HISTSIZE=1000
HISTFILESIZE=2000
shopt -s histappend         # append to the history file instead of overwriting it

shopt -s checkwinsize       # update LINES and COLUMNS after each command
shopt -s extglob            # extended patterns, used by the l. alias

# Colors for ls (and anything else that reads LS_COLORS)
if command -v dircolors &> /dev/null; then
    if [ -r ~/.dircolors ]; then
        eval "$(dircolors -b ~/.dircolors)"
    else
        eval "$(dircolors -b)"
    fi
fi

# Programmable completion
if ! shopt -oq posix; then
    if [ -f /usr/share/bash-completion/bash_completion ]; then
        . /usr/share/bash-completion/bash_completion
    elif [ -f /etc/bash_completion ]; then
        . /etc/bash_completion
    fi
fi
