# 10-env.sh: environment variables and PATH.
# Machine-specific variables go in an untracked 15-env-local.sh next to this file.

# Add a directory to PATH if it exists and isn't there already.
# path_add <dir> puts it first; path_add <dir> after puts it last.
path_add() {
    [ -d "$1" ] || return 0
    case ":$PATH:" in
        *":$1:"*) ;;
        *) if [ "$2" = after ]; then PATH="$PATH:$1"; else PATH="$1:$PATH"; fi ;;
    esac
}
path_add "$HOME/.local/bin"
path_add "$HOME/bin"
path_add "$DOTFILES/bin" after
export PATH

# Homebrew (Linux default prefix, then Apple Silicon / Intel macOS)
for _brew in /home/linuxbrew/.linuxbrew/bin/brew /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$_brew" ]; then
        eval "$("$_brew" shellenv)"
        break
    fi
done
unset _brew

if [ -d "$HOME/Downloads" ]; then
    export XDG_DOWNLOAD_DIR="$HOME/Downloads"
elif [ -d "$HOME/downloads" ]; then
    export XDG_DOWNLOAD_DIR="$HOME/downloads"
fi

# Colors for man pages (less)
export LESS_TERMCAP_mb=$'\e[1;32m'
export LESS_TERMCAP_md=$'\e[1;32m'
export LESS_TERMCAP_me=$'\e[0m'
export LESS_TERMCAP_se=$'\e[0m'
export LESS_TERMCAP_so=$'\e[01;33m'
export LESS_TERMCAP_ue=$'\e[0m'
export LESS_TERMCAP_us=$'\e[1;4;36m'
