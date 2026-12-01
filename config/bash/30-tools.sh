# 30-tools.sh: shell integration for installed tools. Each part is skipped if the tool is missing.

# nvm (Node version manager): its installer uses ~/.config/nvm or ~/.nvm
for NVM_DIR in "${XDG_CONFIG_HOME:-$HOME/.config}/nvm" "$HOME/.nvm"; do
    [ -s "$NVM_DIR/nvm.sh" ] && break
done
if [ -s "$NVM_DIR/nvm.sh" ]; then
    export NVM_DIR
    . "$NVM_DIR/nvm.sh"
    [ -s "$NVM_DIR/bash_completion" ] && . "$NVM_DIR/bash_completion"
else
    unset NVM_DIR
fi

# fzf key bindings (Ctrl-R history, Ctrl-T files, Alt-C cd) and ** completion
if command -v fzf &> /dev/null; then
    eval "$(fzf --bash 2> /dev/null)"

    # Use fd for file/dir lists: includes dotfiles, skips .git and .gitignore'd files.
    # (Debian's apt package names fd "fdfind".)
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
