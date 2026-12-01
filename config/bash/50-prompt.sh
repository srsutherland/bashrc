# 50-prompt.sh: two-line prompt matching win/profile.ps1
#   [HH:MM:SS] user@host ~/path branch [failed, exit 1] [3.2s]
#   >                                  ('#' as root)
# The failure and duration parts appear once per command, not on an empty Enter.
# The window title shows "~/path [MM/DD HH:MM:SS]" ("ADMIN: ..." as root).

# Colors used inside variables need \001..\002 around them (\[ \] only works in PS1 itself)
_P_RED=$'\001\e[91m\002'
_P_YELLOW=$'\001\e[93m\002'

# Current git branch, read straight from .git/HEAD (no git process), into _p_branch
_prompt_git_branch() {
    _p_branch=
    local d=$PWD head ref
    while :; do
        if [[ -d $d/.git ]]; then
            head=$d/.git/HEAD
            break
        elif [[ -f $d/.git ]]; then
            # worktree/submodule: .git is a file containing "gitdir: <path>"
            read -r ref < "$d/.git"
            ref=${ref#gitdir: }
            [[ $ref == /* ]] || ref=$d/$ref
            head=$ref/HEAD
            break
        fi
        [[ -z $d ]] && return
        d=${d%/*}
    done
    [[ -r $head ]] || return
    read -r ref < "$head"
    if [[ $ref == "ref: refs/heads/"* ]]; then
        _p_branch=${ref#ref: refs/heads/}
    elif (( ${#ref} >= 7 )); then  # detached HEAD
        _p_branch=${ref:0:7}
    fi
}

_prompt_update() {
    local code=$?  # must be first

    local p=$PWD
    [[ $p == "$HOME" || $p == "$HOME"/* ]] && p="~${p#"$HOME"}"
    # Replace control characters so a crafted folder or branch name can't
    # inject terminal escape sequences into the prompt
    _p_path=${p//[[:cntrl:]]/?}
    _prompt_git_branch
    _p_branch=${_p_branch//[[:cntrl:]]/?}

    # _p_t0 is set by PS0 only when a command actually runs
    _p_status=
    if [[ -n $_p_t0 ]]; then
        (( code != 0 )) && _p_status+=" ${_P_RED}[failed, exit $code]"
        local dur=$(( ${EPOCHREALTIME//[!0-9]/} - _p_t0 ))
        if (( dur >= 2000000 )); then
            _p_status+=" ${_P_YELLOW}[$(( dur / 1000000 )).$(( dur % 1000000 / 100000 ))s]"
        fi
        _p_t0=
    fi

    printf -v _p_title '%s [%(%m/%d %H:%M:%S)T]' "$_p_path" -1
    (( EUID == 0 )) && _p_title="ADMIN: $_p_title"
}

# Record when each command starts. PS0 is expanded (in this shell) just before a
# command runs; the zero-length substring keeps it from printing anything.
# (Needs bash 5+ for EPOCHREALTIME; older bash just skips the failure/duration parts.)
if [[ -n $EPOCHREALTIME ]]; then
    _p_z=x
    PS0='${_p_z:0:$((_p_t0=${EPOCHREALTIME//[!0-9]/},0))}'
fi

# user@host: bold purple (#63F), bold red as root
if (( EUID == 0 )); then _p_who='1;91' _p_char='#'; else _p_who='1;38;5;99' _p_char='>'; fi
PS1=
case "$TERM" in
    linux|dumb) ;;
    *) PS1+='\[\e]0;${_p_title}\a\]' ;;  # window title
esac
PS1+='\[\e[90m\][\t] '
PS1+="\[\e[${_p_who}m\]\u@\h "
PS1+='\[\e[0;1;38;5;85m\]${_p_path}'  # bold mint (#3F9)
PS1+='\[\e[0;95m\]${_p_branch:+ $_p_branch}'
PS1+='${_p_status}\[\e[0m\]\n'
PS1+="${_p_char} "
unset _p_who _p_char

# Run _prompt_update first so it sees the command's exit status
if [[ "$(declare -p PROMPT_COMMAND 2> /dev/null)" == "declare -a"* ]]; then
    [[ " ${PROMPT_COMMAND[*]} " == *" _prompt_update "* ]] || PROMPT_COMMAND=(_prompt_update "${PROMPT_COMMAND[@]}")
else
    case ";${PROMPT_COMMAND:-};" in
        *";_prompt_update;"*) ;;
        *) PROMPT_COMMAND="_prompt_update${PROMPT_COMMAND:+;$PROMPT_COMMAND}" ;;
    esac
fi
