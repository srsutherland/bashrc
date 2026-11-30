#!/bin/bash
# ~/.bash_aliases : sourced by ~/.bashrc

# Homebrew (Linux default prefix, then Apple Silicon / Intel macOS)
for _brew in /home/linuxbrew/.linuxbrew/bin/brew /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$_brew" ]; then
        eval "$("$_brew" shellenv)"
        break
    fi
done
unset _brew

# Debian's apt package names fd "fdfind"; brew's is "fd"
if ! type -P fd &> /dev/null && type -P fdfind &> /dev/null; then
    alias fd='fdfind'
fi

# fzf key bindings (Ctrl-R history, Ctrl-T files, Alt-C cd) and ** completion
if command -v fzf &> /dev/null; then
    eval "$(fzf --bash 2> /dev/null)"

    # Use fd for file/dir lists: includes dotfiles, skips .git and .gitignore'd files
    if type -P fd &> /dev/null; then _fzf_fd=fd
    elif type -P fdfind &> /dev/null; then _fzf_fd=fdfind
    fi
    if [ -n "$_fzf_fd" ]; then
        export FZF_DEFAULT_COMMAND="$_fzf_fd --type f --hidden --exclude .git"
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
        export FZF_ALT_C_COMMAND="$_fzf_fd --type d --hidden --exclude .git"
        # ** completion
        _fzf_compgen_path() { "$_fzf_fd" --hidden --exclude .git . "$1"; }
        _fzf_compgen_dir()  { "$_fzf_fd" --type d --hidden --exclude .git . "$1"; }
    fi
fi

alias ls='ls --color=auto'
alias l='ls -CF --color=auto'
alias la='ls -A --color=auto'
alias ll='ls -AlF --color=auto'
alias l.='ls -d --color=auto .!(|.)'
alias ld='ls -d --color=auto */ 2> /dev/null' #Shadows built-in linker

alias cd..='cd ..'
alias cd...='cd ../..'
alias cd....='cd ../../..'
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias ls..='ls .. --color=auto'

#Lists links->targets, short format
alias llink="find . -maxdepth 1 -type l -printf '@ESC[1;96m%f@ESC[0m\t-> @ESC[93m%l@ESC[0m\n' | sed -e \"s|@ESC|\$(echo -e '\033')|g\" -e \"s|$HOME|~|g\" | column -t -s $'\t'"

alias cdd="cd \$XDG_DOWNLOAD_DIR"
if [ -d "$HOME/Downloads" ]; then
    export XDG_DOWNLOAD_DIR="$HOME/Downloads"
elif [ -d "$HOME/downloads" ]; then
    export XDG_DOWNLOAD_DIR="$HOME/downloads"
fi

function mkd() { mkdir $1 && cd $1; }

alias h='history'
alias pu='pushd'
alias po='popd'

alias sh=$SHELL

alias rc='ls ~/.*rc ~/.*_aliases ~/.config/sh/*'
alias catrc='if [ -f ~/.bash_aliases ]; then cat ~/.bash_aliases; else cat ~/.bashrc; fi'
alias realias='if [ -f ~/.bash_aliases ]; then source ~/.bash_aliases; else source ~/.bashrc; fi'
alias vilias='if [ -f ~/.bash_aliases ]; then vi ~/.bash_aliases; else vi ~/.bashrc; fi'
alias rctrace="/bin/bash -lixc exit 2>&1 | sed -n 's/^+* \\(source\\|\\.\\) //p' | sed \"s+\$HOME+~+\""

if declare -F aptdate > /dev/null; then
    alias upgrade='aptdate && sudo apt upgrade'
    alias install='aptdate && sudo apt install' #Shadows built-in "install"
    alias ai='aptdate && sudo apt install'
else
    alias upgrade='sudo apt update && sudo apt upgrade'
    alias aptdate='sudo apt update'
    alias install='sudo apt install' #Shadows built-in "install"
    alias ai='sudo apt install'
fi
if command -v brew &> /dev/null; then
    alias upgrade="${BASH_ALIASES[upgrade]}; brew upgrade"
fi

alias version="lsb_release -a || cat /etc/os-release || hostnamectl"
alias -- --version="lsb_release -a || cat /etc/os-release || hostnamectl"

alias gits='git cherry -v 2> /dev/null ||echo "Could not find remote branch"; git status -s'
alias gita='git status -s && read -p "Add all? " -n 1 -r; if [[ $REPLY =~ ^[Yy]$ ]]; then echo; git add .; fi; git status -s'
alias gitm='git commit -m'
alias gitc='git commit'

alias rot13='tr A-Za-z N-ZA-Mn-za-m'
alias rot47='tr ''!-~'' ''P-~!-O'

alias myip='curl icanhazip.com'
alias ip4='curl -4 icanhazip.com'
alias myip4='curl -4 icanhazip.com'
alias ip6='curl -6 icanhazip.com'
alias myip6='curl -6 icanhazip.com'

alias ccat='pygmentize'
if ! command -v bat &> /dev/null; then
    if command -v batcat &> /dev/null; then
        alias bat='batcat'
    fi
fi

alias grepath='echo $PATH | grep '
alias greph='history | grep '
function gran() { local cmd="$1"; shift; man $cmd | grep -B1 -A3 "$@"; }

function filesize() { ls -lah $1 | awk -F " " {'print $5'}; }

= () { bc -l <<< "$*"; }

alias ?='echo returned $?'
alias +x='chmod +x'

alias ffmpeg="ffmpeg -hide_banner"
alias ytdl="yt-dlp -4"

# aliases local to only this machine (untracked)
if [ -f ~/.local_aliases ]; then
    . ~/.local_aliases 
fi
