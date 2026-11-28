#!/usr/bin/env bash
# reclaim.sh — interactive, modular disk-space reclaimer for Ubuntu/Debian-ish systems.
#
# For each module: explains what it is, estimates what it would free, asks,
# then reports actual space freed and re-prints the relevant df line.
#
# Usage:
#   ./reclaim.sh               run all modules interactively
#   ./reclaim.sh -n            estimate only (no changes, no prompts)
#   ./reclaim.sh -l            list modules
#   ./reclaim.sh journal apt_cache   run only the named modules
#
# Run as your normal user; it calls sudo where needed (brew and ~ need to be you).
#
# Tunables (env vars):
#   JOURNAL_KEEP=50M   size to vacuum the systemd journal down to
#   RESERVE_PCT=1      ext4 reserved-blocks percentage to set
#
# Adding a module: define the functions below for a new name, then add the
# name to MODULES — or drop a file defining them (and doing MODULES+=(name))
# into reclaim.d/ next to this script.
#
#   <m>_title       one-line name                         (required)
#   <m>_describe    what it is / risks                    (required)
#   <m>_applicable  return 0 if relevant on this machine  (optional, default yes)
#   <m>_details     print what would be removed           (optional)
#   <m>_estimate    echo bytes it'd free; echo nothing if unknown  (required)
#   <m>_run         do it; wrap changing commands in `x`  (required unless manual)
#   <m>_path        echo a path on the affected filesystem (optional, default /)
#   <m>_manual      if defined, the module only prints advice; never runs anything

MODULES=(
    snap_revisions
    snap_snapshots
    apt_cache
    apt_autoremove
    journal
    thumbnails
    trash
    dev_caches
    flatpak_unused
    brew
    docker
    crash_dumps
    old_kernels
    ext4_reserved
)

JOURNAL_KEEP=${JOURNAL_KEEP:-50M}
RESERVE_PCT=${RESERVE_PCT:-1}

# ───────────────────────────── helpers ─────────────────────────────

if [[ -t 1 ]]; then
    B=$'\e[1m'; D=$'\e[2m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
else
    B='' D='' G='' Y='' C='' N=''
fi

SUDO=sudo
if ! command -v sudo >/dev/null 2>&1 && command -v doas >/dev/null 2>&1; then SUDO=doas; fi
[[ $EUID -eq 0 ]] && SUDO=

human() { LC_ALL=C numfmt --to=iec --suffix=B --format='%.1f' -- "${1:-0}" 2>/dev/null || echo "${1}B"; }

avail_bytes() { df --output=avail -B1 -- "${1:-/}" | tail -n1 | tr -d ' '; }

df_header() { df -h --output=source,size,used,avail,pcent,target / | head -n1; }
df_line()   { df -h --output=source,size,used,avail,pcent,target -- "${1:-/}" | tail -n1; }

# du in bytes, total of all args; missing paths count as 0
du_bytes()  { du -sbc -- "$@" 2>/dev/null | tail -n1 | cut -f1; }
sdu_bytes() { $SUDO du -sbc -- "$@" 2>/dev/null | tail -n1 | cut -f1; }

# "12.3 MB" / "1,024 kB" (apt, SI units) -> bytes
si_to_bytes() {
    local s=${1//,/} num unit sfx=
    num=${s% *}; unit=${s#* }
    case $unit in
        B) ;; kB|KB) sfx=K ;; MB) sfx=M ;; GB) sfx=G ;; TB) sfx=T ;;
        *) return 1 ;;
    esac
    LC_ALL=C numfmt --from=si -- "${num}${sfx}"
}

# "64.0M" (journalctl / brew style, binary units) -> bytes
iec_to_bytes() { local s=${1%B}; LC_ALL=C numfmt --from=iec -- "$s" 2>/dev/null; }

confirm() {
    local ans
    read -r -p "  ${B}Do it?${N} [y/N] " ans </dev/tty || return 1
    [[ $ans == [yY] || $ans == [yY][eE][sS] ]]
}

indent() { sed 's/^/    /'; }

have() { command -v "$1" >/dev/null 2>&1; }

# x CMD...  — echo the command, then run it (or only echo it when PREVIEW=1).
# Wrap every state-changing command in a module's _run with this; read-only
# commands (listing, du) stay unwrapped so previews can still enumerate work.
PREVIEW=0
x() {
    local q; q=$(printf '%q ' "$@")
    if ((PREVIEW)); then
        echo "    ${D}\$${N} ${q% }"
        return 0
    fi
    echo "  ${C}\$ ${q% }${N}"
    "$@"
}

defined() { declare -F "$1" >/dev/null; }

# ───────────────────────────── modules ─────────────────────────────

# ── snap: disabled revisions ──
snap_revisions_title()      { echo "Old (disabled) snap revisions"; }
snap_revisions_describe()   { echo "snapd keeps previous revisions of each snap for rollback. Removing disabled ones is safe; you lose the ability to 'snap revert'."; }
snap_revisions_applicable() { have snap; }
_snap_disabled()            { snap list --all 2>/dev/null | awk '/disabled/{print $1, $3}'; }
snap_revisions_details()    { _snap_disabled | while read -r n r; do printf '%s rev %s  (%s)\n' "$n" "$r" "$(human "$(stat -c %s "/var/lib/snapd/snaps/${n}_${r}.snap" 2>/dev/null || echo 0)")"; done; }
snap_revisions_estimate() {
    local total=0 n r sz
    while read -r n r; do
        [[ -z $n ]] && continue
        sz=$(stat -c %s "/var/lib/snapd/snaps/${n}_${r}.snap" 2>/dev/null || echo 0)
        total=$((total + sz))
    done < <(_snap_disabled)
    echo "$total"
}
snap_revisions_run() {
    local n r
    while read -r n r; do
        x $SUDO snap remove "$n" --revision="$r"
    done < <(_snap_disabled)
    ((PREVIEW)) || echo "  (tip: 'sudo snap set system refresh.retain=2' keeps only 2 revisions going forward)"
}

# ── snap: saved snapshots ──
snap_snapshots_title()      { echo "Saved snap snapshots"; }
snap_snapshots_describe()   { echo "Data snapshots snapd saves automatically when you remove a snap. Forgetting them deletes that saved app data."; }
snap_snapshots_applicable() { have snap; }
snap_snapshots_details()    { snap saved 2>/dev/null; }
snap_snapshots_estimate()   { sdu_bytes /var/lib/snapd/snapshots; }
snap_snapshots_run() {
    local id
    for id in $(snap saved 2>/dev/null | awk 'NR>1{print $1}' | sort -u); do
        x $SUDO snap forget "$id"
    done
}

# ── apt: package cache ──
apt_cache_title()      { echo "APT downloaded-package cache"; }
apt_cache_describe()   { echo "Downloaded .deb files in /var/cache/apt/archives. Safe; apt re-downloads if needed."; }
apt_cache_applicable() { have apt-get; }
apt_cache_estimate()   { shopt -s nullglob; local f=(/var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/*); shopt -u nullglob; ((${#f[@]})) && du_bytes "${f[@]}" || echo 0; }
apt_cache_run()        { x $SUDO apt-get clean; }

# ── apt: autoremove ──
apt_autoremove_title()      { echo "Unneeded packages (apt autoremove --purge)"; }
apt_autoremove_describe()   { echo "Packages installed as dependencies that nothing needs anymore (often old kernels). Review the list."; }
apt_autoremove_applicable() { have apt-get; }
_apt_ar_sim()               { $SUDO env LC_ALL=C apt-get --assume-no autoremove --purge 2>/dev/null; }
apt_autoremove_details()    { _apt_ar_sim | sed -n '/will be REMOVED/,/^[0-9]* upgraded/p'; }
apt_autoremove_estimate() {
    local s
    s=$(_apt_ar_sim | sed -n 's/^After this operation, \(.*\) disk space will be freed\..*/\1/p')
    if [[ -n $s ]]; then si_to_bytes "$s"; else echo 0; fi
}
apt_autoremove_run() { x $SUDO apt-get -y autoremove --purge; }

# ── systemd journal ──
journal_title()      { echo "systemd journal (vacuum to ${JOURNAL_KEEP})"; }
journal_describe()   { echo "Old system logs. Only archived journal files are removed; the active one stays. You lose old log history."; }
journal_applicable() { have journalctl; }
journal_details()    { $SUDO env LC_ALL=C journalctl --disk-usage 2>/dev/null; }
journal_estimate() {
    local s used keep
    s=$($SUDO env LC_ALL=C journalctl --disk-usage 2>/dev/null | sed -n 's/.*take up \([0-9.]*[KMGTPE]\{0,1\}\).*/\1/p')
    [[ -z $s ]] && return
    used=$(iec_to_bytes "$s"); keep=$(iec_to_bytes "$JOURNAL_KEEP")
    (( used > keep )) && echo $((used - keep)) || echo 0
}
journal_run() { x $SUDO journalctl --vacuum-size="$JOURNAL_KEEP"; }

# ── thumbnails ──
thumbnails_title()    { echo "Thumbnail cache (~/.cache/thumbnails)"; }
thumbnails_describe() { echo "Image previews generated by file managers. Safe; regenerated on demand."; }
thumbnails_path()     { echo "$HOME"; }
thumbnails_estimate() { du_bytes "$HOME/.cache/thumbnails"; }
thumbnails_run()      { x find "$HOME/.cache/thumbnails" -mindepth 1 -delete; }

# ── trash ──
trash_title()    { echo "Trash (~/.local/share/Trash)"; }
trash_describe() { echo "Files you deleted in the file manager. PERMANENTLY deletes them."; }
trash_path()     { echo "$HOME"; }
trash_details()  { local n; n=$(find "$HOME/.local/share/Trash/files" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l); echo "$n top-level item(s) in trash"; }
trash_estimate() { du_bytes "$HOME/.local/share/Trash"; }
trash_run()      { x find "$HOME/.local/share/Trash" -mindepth 2 -delete; true; }

# ── developer caches ──
DEV_CACHE_DIRS=("$HOME/.cache/pip" "$HOME/.npm/_cacache" "$HOME/.cache/yarn" "$HOME/.cache/go-build")
dev_caches_title()    { echo "Developer package caches (pip, npm, yarn, go)"; }
dev_caches_describe() { echo "Download/build caches for package managers. Safe; things just re-download next install."; }
dev_caches_path()     { echo "$HOME"; }
dev_caches_details()  { local d; for d in "${DEV_CACHE_DIRS[@]}"; do [[ -d $d ]] && printf '%-40s %s\n' "${d/#$HOME/~}" "$(human "$(du_bytes "$d")")"; done; true; }
dev_caches_estimate() { du_bytes "${DEV_CACHE_DIRS[@]}"; }
dev_caches_run()      { local d; for d in "${DEV_CACHE_DIRS[@]}"; do [[ -d $d ]] && x rm -rf -- "$d"; done; true; }

# ── flatpak ──
flatpak_unused_title()      { echo "Unused Flatpak runtimes/extensions"; }
flatpak_unused_describe()   { echo "Runtimes no installed app depends on anymore. Flatpak will show the list and ask again."; }
flatpak_unused_applicable() { have flatpak; }
flatpak_unused_path()       { echo /var/lib/flatpak; }
flatpak_unused_details()    { echo "Total flatpak storage: $(human "$(sdu_bytes /var/lib/flatpak "$HOME/.local/share/flatpak")") (apps + runtimes, not just unused)"; }
flatpak_unused_estimate()   { :; }  # flatpak can't report this in advance
flatpak_unused_run()        { x flatpak uninstall --unused; }

# ── homebrew ──
BREW=$(command -v brew 2>/dev/null || { [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]] && echo /home/linuxbrew/.linuxbrew/bin/brew; })
brew_title()      { echo "Homebrew old versions & orphans (cleanup --prune=all, autoremove)"; }
brew_describe()   { echo "Old formula versions, download cache, and unneeded dependencies. Safe for normal use."; }
brew_applicable() { [[ -n $BREW && $EUID -ne 0 ]]; }
brew_path()       { "$BREW" --prefix 2>/dev/null || echo /; }
brew_details()    { local a; a=$("$BREW" autoremove --dry-run 2>/dev/null); [[ -n $a ]] && echo "$a"; echo "Homebrew prefix total: $(human "$(du_bytes "$("$BREW" --prefix)")")"; }
brew_estimate() {
    local s
    s=$(LC_ALL=C "$BREW" cleanup --prune=all -n 2>/dev/null | sed -n 's/.*approximately \([0-9.]*[KMGT]\{0,1\}\)B.*/\1/p' | tail -n1)
    if [[ -n $s ]]; then iec_to_bytes "$s"; else echo 0; fi
}
brew_run() { x "$BREW" cleanup --prune=all; x "$BREW" autoremove; }

# ── docker ──
docker_title()      { echo "Docker unused images/containers/build cache (system prune -a)"; }
docker_describe()   { echo "Stopped containers, unused images and networks, build cache. Volumes are NOT touched. Docker asks again."; }
docker_applicable() { have docker && $SUDO docker info >/dev/null 2>&1; }
docker_path()       { echo /var/lib/docker; }
docker_details()    { $SUDO docker system df; }
docker_estimate()   { :; }
docker_run()        { x $SUDO docker system prune -a; }

# ── crash dumps ──
crash_dumps_title()    { echo "Crash reports (/var/crash)"; }
crash_dumps_describe() { echo "apport crash dumps. Safe unless you're about to file a bug report."; }
crash_dumps_details()  { ls -lh /var/crash 2>/dev/null | tail -n +2; }
crash_dumps_estimate() { sdu_bytes /var/crash; }
crash_dumps_run()      { x $SUDO find /var/crash -mindepth 1 -delete; }

# ── old kernels (advice only) ──
old_kernels_title()      { echo "Old kernels (advice only — never removed automatically)"; }
old_kernels_describe()   { echo "Kernel images/modules/headers other than the running one ($(uname -r)). Keep at least one known-good fallback."; }
old_kernels_applicable() { have dpkg-query; }
old_kernels_manual()     { :; }
_old_kernel_pkgs() {
    local base; base=$(uname -r); base=${base%-*}
    dpkg-query -W -f='${db:Status-Abbrev} ${Package} ${Installed-Size}\n' \
        'linux-image-[0-9]*' 'linux-modules-[0-9]*' 'linux-modules-extra-[0-9]*' 'linux-headers-[0-9]*' 2>/dev/null |
        awk -v base="$base" '$1=="ii" && index($2, base)==0 {print $2, $3}'
}
old_kernels_details() {
    local p; p=$(_old_kernel_pkgs)
    if [[ -z $p ]]; then echo "No old kernel packages found."; else
        echo "$p" | awk '{printf "%-45s %6.1f MiB\n", $1, $2/1024}'
        echo
        echo "To remove (keep one fallback!), e.g.:"
        echo "  sudo apt-get purge $(echo "$p" | awk '{print $1}' | tr '\n' ' ')"
    fi
    echo
    echo "/lib/modules:"; du -sh /lib/modules/* 2>/dev/null
}
old_kernels_estimate() { _old_kernel_pkgs | awk '{s+=$2} END{print s*1024+0}'; }

# ── ext4 reserved blocks ──
_root_dev()   { findmnt -no SOURCE /; }
_tune2fs_val(){ $SUDO tune2fs -l "$(_root_dev)" 2>/dev/null | sed -n "s/^$1:[[:space:]]*//p"; }
ext4_reserved_title()      { echo "ext4 reserved blocks on / (set to ${RESERVE_PCT}%)"; }
ext4_reserved_describe()   { echo "ext4 reserves space only root can use (default 5%). Lowering it deletes nothing; it just makes that space usable. Keep some reserve."; }
ext4_reserved_applicable() { [[ $(findmnt -no FSTYPE /) == ext[234] ]] && have tune2fs; }
ext4_reserved_details() {
    local bc rc
    bc=$(_tune2fs_val 'Block count'); rc=$(_tune2fs_val 'Reserved block count')
    [[ -n $bc && $bc -gt 0 ]] && awk -v r="$rc" -v b="$bc" 'BEGIN{printf "Currently reserved: %.1f%% (%d of %d blocks)\n", 100*r/b, r, b}'
}
ext4_reserved_estimate() {
    local bc rc bs target
    bc=$(_tune2fs_val 'Block count'); rc=$(_tune2fs_val 'Reserved block count'); bs=$(_tune2fs_val 'Block size')
    [[ -z $bc || -z $rc || -z $bs ]] && return
    target=$((bc * RESERVE_PCT / 100))
    (( rc > target )) && echo $(((rc - target) * bs)) || echo 0
}
ext4_reserved_run() { x $SUDO tune2fs -m "$RESERVE_PCT" "$(_root_dev)"; }

# ───────────────────────────── drop-ins ─────────────────────────────

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ -d $SCRIPT_DIR/reclaim.d ]]; then
    for f in "$SCRIPT_DIR"/reclaim.d/*.sh; do [[ -r $f ]] && source "$f"; done
fi

# ───────────────────────────── main ─────────────────────────────

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; }

DRY=0 LIST=0 SELECTED=()
while (($#)); do
    case $1 in
        -n|--dry-run) DRY=1 ;;
        -l|--list)    LIST=1 ;;
        -h|--help)    usage; exit 0 ;;
        -*)           echo "Unknown option: $1" >&2; usage; exit 2 ;;
        *)            SELECTED+=("$1") ;;
    esac
    shift
done

if ((LIST)); then
    for m in "${MODULES[@]}"; do printf '  %-16s %s\n' "$m" "$("${m}_title")"; done
    exit 0
fi

if ((${#SELECTED[@]})); then
    for m in "${SELECTED[@]}"; do
        defined "${m}_title" || { echo "Unknown module: $m (try -l)" >&2; exit 2; }
    done
    RUN=("${SELECTED[@]}")
else
    RUN=("${MODULES[@]}")
fi

if [[ $EUID -eq 0 && -z ${ALLOW_ROOT:-} ]]; then
    echo "Run this as your normal user; it uses sudo where needed (brew and ~ must be you)." >&2
    exit 1
fi

[[ $SUDO == sudo ]] && { sudo -v || exit 1; }

START_AVAIL=$(avail_bytes /)
START_HOME_AVAIL=$(avail_bytes "$HOME")

echo
echo "${B}Starting disk usage${N}"
df_header
df_line /
[[ $(df --output=target -- "$HOME" | tail -n1) != / ]] && df_line "$HOME"

i=0 total=${#RUN[@]}
for m in "${RUN[@]}"; do
    i=$((i + 1))
    echo
    echo "${C}${B}━━ [$i/$total] $("${m}_title") ━━${N}"

    if defined "${m}_applicable" && ! "${m}_applicable"; then
        echo "  ${D}not applicable on this system — skipping${N}"
        continue
    fi

    echo "  $("${m}_describe")"

    if defined "${m}_details"; then
        details=$("${m}_details" 2>/dev/null)
        [[ -n $details ]] && echo "$details" | indent
    fi

    est=$("${m}_estimate" 2>/dev/null)
    if [[ -z $est ]]; then
        echo "  Estimated: ${Y}unknown${N}"
    elif (( est <= 0 )); then
        echo "  ${G}Nothing to free.${N}"
        continue
    else
        echo "  Estimated: ${B}~$(human "$est")${N}"
    fi

    if defined "${m}_manual"; then
        echo "  ${D}(advice only — run the command above yourself if you want)${N}"
        continue
    fi

    echo "  Will run:"
    preview=$(PREVIEW=1 "${m}_run" 2>/dev/null)
    if [[ -n $preview ]]; then echo "$preview"; else echo "    ${D}(nothing)${N}"; fi

    ((DRY)) && continue
    confirm || { echo "  ${D}skipped${N}"; continue; }

    path=/
    defined "${m}_path" && path=$("${m}_path")
    [[ -e $path ]] || path=/

    before=$(avail_bytes "$path")
    # not piped: interactive tools (flatpak, docker, apt) need a real terminal
    "${m}_run"
    after=$(avail_bytes "$path")
    freed=$((after - before))

    if (( freed > 0 )); then
        echo "  ${G}Freed: $(human "$freed")${N}"
    else
        echo "  ${Y}Freed: $(human "$freed") (some tools free space lazily, or nothing was removed)${N}"
    fi
    df_line "$path" | indent
done

echo
echo "${B}Final disk usage${N}"
df_header
df_line /
end=$(avail_bytes /)
echo "${B}Total freed on /: $(human $((end - START_AVAIL)))${N}"
if [[ $(df --output=target -- "$HOME" | tail -n1) != / ]]; then
    df_line "$HOME"
    echo "${B}Total freed on $HOME's filesystem: $(human $(( $(avail_bytes "$HOME") - START_HOME_AVAIL )))${N}"
fi
