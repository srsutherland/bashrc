# 20-functions.sh: shell functions. Topic-specific ones live in the repo's func/ folder.

# Colored messages
function einfo() { echo -e "\e[1;36m${@}\e[0m" 2>&1; }
function ewarn() { echo -e "\e[1;33m${@}\e[0m" 2>&1; }
function eerror() { echo -e "\e[1;31m${@}\e[0m" 2>&1; }

# Run sudo apt update if it has not run in the last day (or the given number of seconds)
function aptdate() {
    local updateInterval="${1:-$((24 * 60 * 60))}"
    local aptDate="$(stat -c %Y /tmp/apt_updated 2> /dev/null || echo 0)"
    local nowDate="$(date +'%s')"
    local lastAptGetUpdate=$((nowDate - aptDate))

    if [[ "${lastAptGetUpdate}" -gt "${updateInterval}" ]]; then
        einfo "apt update"
        sudo apt update -m
        touch /tmp/apt_updated
    else
        local lastUpdate="$(date -u -d @"${lastAptGetUpdate}" +'%-Hh %-Mm %-Ss')"
        einfo "Skip apt-get update because its last run was '${lastUpdate}' ago"
    fi
}

function mkd() { mkdir $1 && cd $1; }

# grep a man page: gran <command> <grep args>
function gran() { local cmd="$1"; shift; man $cmd | grep -B1 -A3 "$@"; }

function filesize() { ls -lah $1 | awk -F " " {'print $5'}; }

# Calculator: = 2/3
= () { bc -l <<< "$*"; }

# List a map of colors used by ls
lsmap() {
  declare -A groups
  local re='^[0-9;]+$'
  while read -r key val rest; do
    [[ -z "$key" || "$key" == \#* ]] && continue
    [[ "$val" =~ $re ]] || continue
    groups["$val"]+=" $key"
  done < <(dircolors -p)

  for val in "${!groups[@]}"; do
    echo -e "\e[${val}m${groups[$val]}\e[0m"
  done
}

# Tree with file counts
dtree() {
  local a pargs=() color=() y= r=
  for a; do [[ $a == -C || $a == -n ]] || pargs+=("$a"); done
  if [[ -t 1 || " $* " == *" -C "* ]] && [[ " $* " != *" -n "* ]]; then
    color=(-C); y=$'\e[33m'; r=$'\e[0m'
  fi
  paste -d' ' <(tree -dN --noreport "${color[@]}" "$@") \
    <(tree -dfiN --noreport -n "${pargs[@]}" | while IFS= read -r p; do
        printf '(%s%d%s)\n' "$y" "$(find "$p" -maxdepth 1 -type f | wc -l)" "$r"; done)
}

# Everything in the repo's func/ folder
for _f in "$DOTFILES"/func/*.sh; do
    [ -r "$_f" ] && . "$_f"
done
unset _f
