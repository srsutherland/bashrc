#!/bin/bash
# Install Homebrew on Debian/Ubuntu, then everything in the repo's Brewfile.
# ~/.config/bash/10-env.sh loads brew's environment in new shells, so don't add the
# lines the Homebrew installer suggests for ~/.bashrc.
set -euo pipefail

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
BREWFILE="$DIR/Brewfile"
MEDIA_BREWFILE="$DIR/Brewfile.media"
BREW=/home/linuxbrew/.linuxbrew/bin/brew

function einfo() { echo -e "\033[1;36m${@}\033[0m"; }

if [ -x "$BREW" ]; then
    einfo "Homebrew is already installed: $("$BREW" --version | head -1)"
else
    einfo "Installing Homebrew's prerequisites"
    sudo apt update
    sudo apt install -y build-essential procps curl file git

    einfo "Installing Homebrew"
    sudo -v  # NONINTERACTIVE needs sudo already authorized
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

eval "$("$BREW" shellenv)"

einfo "Installing the Brewfile"
brew bundle --file="$BREWFILE"

read -rp "Install media tools (ffmpeg, yt-dlp; ~85 MB)? [y/N] " ans || ans=""
if [[ $ans =~ ^[Yy] ]]; then
    einfo "Installing Brewfile.media"
    brew bundle --file="$MEDIA_BREWFILE"
fi

einfo "Done. Open a new shell to pick up brew's PATH."
