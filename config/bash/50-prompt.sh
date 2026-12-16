# 50-prompt.sh: two-line prompt
#   [HH:MM:SS] user@host ~/path (branch) [failed, exit 1] [3.2s]
#   >                                  ('#' as root)
# The failure and duration parts appear once per command, not on an empty Enter.
# The window title shows "~/path [MM/DD HH:MM:SS]" ("ADMIN: ..." as root).

# Commands that take at least this long show their duration
_P_SLOW_MS=2000

# ── Colors ────────────────────────────────────────────────────────────────────
# _p_color <name> [SGR codes]: store a color escape in variable <name>.
# Each color resets first, so bold doesn't carry over into the next part.
# \001..\002 mark it as taking no space on screen; unlike \[ \], they also work
# inside variables that PS1 expands.
_p_color() { printf -v "$1" '\001\e[0%sm\002' "${2:+;$2}"; }

_p_color _P_RESET
_p_color _P_GRAY     90
_p_color _P_PURPLE   '1;38;5;99'  # bold #63F, from the old .psrc
_p_color _P_MINT     '1;38;5;85'  # bold #3F9, from the old .psrc
_p_color _P_MAGENTA  95
_p_color _P_RED      91
_p_color _P_BOLD_RED '1;91'
_p_color _P_YELLOW   93
_P_NONE=''  # no color: for parts that set their own color, or none

# ── Helpers ───────────────────────────────────────────────────────────────────
# _p_no_ctrl <name> <text>: store <text> in <name> with control characters
# replaced, so a crafted folder or branch name can't inject terminal escapes
_p_no_ctrl() { printf -v "$1" '%s' "${2//[[:cntrl:]]/?}"; }

# Format milliseconds as seconds, rounded to one decimal
_ms_as_s() {
    local tenths=$(( ($1 + 50) / 100 ))
    printf '%d.%ds' $(( tenths / 10 )) $(( tenths % 10 ))
}

# Current time in milliseconds (EPOCHREALTIME is seconds.microseconds)
_p_now_ms() { _p_now=$(( ${EPOCHREALTIME//[!0-9]/} / 1000 )); }

# ── Prompt parts (each sets one _p_ variable) ─────────────────────────────────
# _p_path: working folder, with ~ for home
_prompt_set_path() {
    local p=$PWD
    if [[ $p == "$HOME" || $p == "$HOME"/* ]]; then
        p="~${p#"$HOME"}"
    fi
    _p_no_ctrl _p_path "$p"
}

# _p_branch: current git branch, read straight from .git/HEAD (no git process)
_prompt_set_branch() {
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
        _p_no_ctrl _p_branch "${ref#ref: refs/heads/}"
    elif (( ${#ref} >= 7 )); then
        _p_branch=${ref:0:7}  # detached HEAD: short commit hash
    fi
}

# _p_status: " [failed, exit N]" and " [3.2s]" for the command that just ran.
# _p_t0 is set by PS0 (below) only when a command runs, so an empty Enter or
# Ctrl-C at the prompt shows neither.
_prompt_set_status() {
    local code=$1
    _p_status=
    [[ -n $_p_t0 ]] || return

    _p_now_ms
    local ms=$(( _p_now - _p_t0 ))
    _p_t0=

    if (( code != 0 )); then
        _p_status+=" ${_P_RED}[failed, exit $code]"
    fi
    if (( ms >= _P_SLOW_MS )); then
        _p_status+=" ${_P_YELLOW}[$(_ms_as_s "$ms")]"
    fi
}

# _p_title_seq: escape sequence that sets the window title
_prompt_set_title() {
    _p_title_seq=
    case "$TERM" in linux|dumb) return ;; esac

    local title
    printf -v title '%s [%(%m/%d %H:%M:%S)T]' "$_p_path" -1
    (( EUID == 0 )) && title="ADMIN: $title"
    # OSC 0 (ESC ] 0 ; title BEL) sets the title
    printf -v _p_title_seq '\001\e]0;%s\a\002' "$title"
}

_prompt_update() {
    local code=$?  # must be first
    _prompt_set_path
    _prompt_set_branch
    _prompt_set_status "$code"
    _prompt_set_title
}

# ── Wiring ────────────────────────────────────────────────────────────────────
# Record when each command starts. PS0 is expanded in this shell just before a
# command runs; the arithmetic sets _p_t0, and taking a zero-length substring
# keeps PS0 from printing anything. (Needs bash 5+ for EPOCHREALTIME; older bash
# just skips the failure and duration parts.)
if [[ -n $EPOCHREALTIME ]]; then
    _p_z=x
    PS0='${_p_z:0:$(( _p_t0 = ${EPOCHREALTIME//[!0-9]/} / 1000, 0 ))}'
fi

if (( EUID == 0 )); then
    _p_who=$_P_BOLD_RED _p_char='#'
else
    _p_who=$_P_PURPLE _p_char='>'
fi

# _ps1_add <color variable> <text>: append text to PS1 in a color.
# Single-quote <text> so its variables expand each time the prompt is shown.
_ps1_add() { PS1+="\${$1}$2"; }

PS1=''
_ps1_add _P_NONE    '${_p_title_seq}' # Window title
_ps1_add _P_GRAY    '[\t] '           # Time
_ps1_add _p_who     '\u@\h '          # User and host
_ps1_add _P_MINT    '${_p_path}'      # Current path
_ps1_add _P_MAGENTA '${_p_branch:+ ($_p_branch)}'  # Git branch
_ps1_add _P_NONE    '${_p_status}'    # Command status
_ps1_add _P_RESET   '\n'              # Newline
_ps1_add _P_NONE    '${_p_char} '     # Prompt char

# Run _prompt_update first, so it sees the last command's exit status
if [[ "$(declare -p PROMPT_COMMAND 2> /dev/null)" == "declare -a"* ]]; then
    if [[ " ${PROMPT_COMMAND[*]} " != *" _prompt_update "* ]]; then
        PROMPT_COMMAND=(_prompt_update "${PROMPT_COMMAND[@]}")
    fi
else
    case ";${PROMPT_COMMAND:-};" in
        *";_prompt_update;"*) ;;
        *) PROMPT_COMMAND="_prompt_update${PROMPT_COMMAND:+;$PROMPT_COMMAND}" ;;
    esac
fi
