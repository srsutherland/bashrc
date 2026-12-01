#!/bin/bash
# Set up this machine from the repo:
#   - offer to install Homebrew and the tools in install/Brewfile
#   - link config files, and replace ~/.bashrc with one that loads ~/.config/bash/
#   - clean up what the old link_rc_files.sh / srsrc.sh setup left behind
#   - offer to set up git and GitHub
# Safe to re-run: anything already in place is skipped, and anything it replaces
# is moved to ~/.config/bak/ first.
set -euo pipefail

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
BAK="$CONFIG/bak"
STUB_MARKER="# Written by bashrc/bootstrap.sh"

function einfo() { echo -e "\033[1;36m${*}\033[0m"; }
function ewarn() { echo -e "\033[1;33m${*}\033[0m"; }
function tilde() { echo "${1/#$HOME/\~}"; }

# ask "Question?" -> true if the answer starts with y
function ask() {
    local ans
    read -rp "$1 [y/N] " ans || ans=""
    [[ $ans =~ ^[Yy] ]]
}

# Move a file or folder into ~/.config/bak/, keeping its path relative to ~.
# Sets BACKED_UP to where it went.
function backup() {
    local rel="${1#"$HOME"/}"
    BACKED_UP="$BAK/$rel"
    if [ -e "$BACKED_UP" ] || [ -L "$BACKED_UP" ]; then
        BACKED_UP="$BACKED_UP.$(date +%Y%m%d-%H%M%S)"
    fi
    mkdir -p "$(dirname "$BACKED_UP")"
    mv "$1" "$BACKED_UP"
    echo "  backed up $(tilde "$1") -> $(tilde "$BACKED_UP")"
}

# link <repo path> <destination>: make destination a link to the repo file or folder
function link() {
    local src="$DIR/$1" dest="$2"
    if [ "$(readlink "$dest")" = "$src" ]; then
        echo "  ok $(tilde "$dest")"
        return
    fi
    if [ -L "$dest" ]; then
        rm "$dest"  # a link to somewhere else
    elif [ -d "$dest" ] && [ -z "$(ls -A "$dest")" ]; then
        rmdir "$dest"  # an empty folder
    elif [ -f "$dest" ] && cmp -s "$dest" "$src"; then
        rm "$dest"  # an identical copy
    elif [ -e "$dest" ]; then
        backup "$dest"
    fi
    mkdir -p "$(dirname "$dest")"
    ln -s "$src" "$dest"
    echo "  linked $(tilde "$dest") -> $1"
}

function load_brew() {
    local b
    for b in /home/linuxbrew/.linuxbrew/bin/brew /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [ -x "$b" ]; then eval "$("$b" shellenv)"; return; fi
    done
}

# ── Homebrew ──────────────────────────────────────────────────────────────────
einfo "Homebrew"
load_brew
if command -v brew &> /dev/null; then
    question="Homebrew is installed. Install anything missing from install/Brewfile?"
else
    question="Install Homebrew and the tools in install/Brewfile?"
fi
if ask "$question"; then
    "$DIR/install/install-brew.sh" || ewarn "install-brew.sh failed; carrying on with the rest"
    load_brew
fi

# ── Config files ──────────────────────────────────────────────────────────────
einfo "Linking config files"
link config/bash                     "$CONFIG/bash"
link .inputrc                        "$HOME/.inputrc"
link .vimrc                          "$HOME/.vimrc"
link candyfang.vim                   "$HOME/.vim/colors/candyfang.vim"
link .npmrc                          "$HOME/.npmrc"
link config/fastfetch/config.jsonc   "$CONFIG/fastfetch/config.jsonc"

# ── ~/.bashrc ─────────────────────────────────────────────────────────────────
einfo "~/.bashrc"
if [ -f "$HOME/.bashrc" ] && grep -qF "$STUB_MARKER" "$HOME/.bashrc"; then
    echo "  ok ~/.bashrc"
else
    old_bashrc=
    if [ -e "$HOME/.bashrc" ]; then
        backup "$HOME/.bashrc"
        old_bashrc="$BACKED_UP"
    fi
    cat > "$HOME/.bashrc" <<EOF
$STUB_MARKER
# Settings live in ~/.config/bash/*.sh, a link into the bashrc repo.
# For settings only this machine should have, add an untracked *-local.sh file
# there, e.g. ~/.config/bash/15-env-local.sh.

# Non-interactive shells (scp, scripts) skip all of this
case \$- in *i*) ;; *) return ;; esac

for _f in "\${XDG_CONFIG_HOME:-\$HOME/.config}"/bash/*.sh; do
    [ -r "\$_f" ] && . "\$_f"
done
unset _f

# Installers that add lines below (nvm, pipx, ...) still work; they run after the files above.
EOF
    echo "  wrote a new ~/.bashrc that loads ~/.config/bash/*.sh"

    # Show what the old one added on top of the distro default, so nothing gets lost
    if [ -n "$old_bashrc" ] && [ -f /etc/skel/.bashrc ]; then
        added="$(diff /etc/skel/.bashrc "$old_bashrc" | sed -n 's/^> //p' | grep -v '^[[:space:]]*$' || true)"
        if [ -n "$added" ]; then
            ewarn "  Your old ~/.bashrc had these lines the default doesn't. Most are now handled"
            ewarn "  by ~/.config/bash; move any you still need into a *-local.sh file:"
            echo "$added" | sed 's/^/    | /'
        fi
    fi
fi

# ── Leftovers from link_rc_files.sh / srsrc.sh ────────────────────────────────
einfo "Cleaning up the old setup"
cleaned=0
for old in "$HOME/.bash_aliases" "$HOME/.psrc" "$CONFIG/sh"; do
    if [ -L "$old" ]; then
        rm "$old"
        echo "  removed old link $(tilde "$old")"
        cleaned=1
    elif [ -e "$old" ]; then
        backup "$old"
        cleaned=1
    fi
done
if [ -f "$HOME/.local_aliases" ]; then
    if ask "  Move ~/.local_aliases to ~/.config/bash/45-aliases-local.sh (untracked)?"; then
        mv "$HOME/.local_aliases" "$CONFIG/bash/45-aliases-local.sh"
        echo "  moved"
    fi
    cleaned=1
fi
(( cleaned )) || echo "  nothing to clean up"

# ── git and GitHub ────────────────────────────────────────────────────────────
einfo "git and GitHub"
if command -v git &> /dev/null; then
    if [ -z "$(git config --global user.name || true)" ] && ask "Set your git name and email?"; then
        read -rp "  Name: " name
        read -rp "  Email: " email
        git config --global user.name "$name"
        git config --global user.email "$email"
    fi
    if command -v delta &> /dev/null && [ "$(git config --global core.pager || true)" != delta ] \
            && ask "Use delta to show git diffs?"; then
        git config --global core.pager delta
        git config --global interactive.diffFilter "delta --color-only"
        git config --global delta.navigate true
        git config --global merge.conflictStyle zdiff3
    fi
fi
if command -v gh &> /dev/null && ! gh auth status &> /dev/null && ask "Log in to GitHub with gh?"; then
    gh auth login
fi

einfo "Done. Open a new terminal to load the new setup."
