#!/bin/bash

# Colors for echo
function einfo() { echo -e "\e[1;36m${@}\e[0m" 2>&1; }
function ewarn() { echo -e "\e[1;33m${@}\e[0m" 2>&1; }
function eerror() { echo -e "\e[1;31m${@}\e[0m" 2>&1; }

# Run sudo apt update if it has not run recently
function aptdate() {
    local updateInterval="${1}"
	
	local aptDate="$(stat -c %Y '/tmp/apt_updated')"
    local nowDate="$(date +'%s')"
	local lastAptGetUpdate=$((nowDate - aptDate))

    if [[ -z $updateInterval ]]
    then
        # Default To 24 hours
        updateInterval="$((24 * 60 * 60))"
    fi

    if [[ "${lastAptGetUpdate}" -gt "${updateInterval}" ]]
    then
        einfo "apt update"
        sudo apt update -m
        touch /tmp/apt_updated
    else
        local lastUpdate="$(date -u -d @"${lastAptGetUpdate}" +'%-Hh %-Mm %-Ss')"
        einfo "Skip apt-get update because its last run was '${lastUpdate}' ago"
    fi
}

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


