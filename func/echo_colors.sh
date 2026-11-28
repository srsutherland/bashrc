#!/bin/bash

function echoe() {
    local m_="\e["
    local reset="${m_}0m"

    local color="$1"
    local bold=""
    local bg=""
    # convert arg to lowercase
    color="${color,,}"
    shift

    if [[ "$color" == "bold" ]]; then
        bold="1;"
        color="$1"
        color="${color,,}"
        shift
    fi

    # If color starts with "bg-" or "bg", set background color
    if [[ "$color" == bg* ]]; then
        color="${color#bg-}"
        color="${color#bg}"
        case "$color" in
            black) bg="40" ;;
            red) bg="41" ;;
            green) bg="42" ;;
            yellow) bg="43" ;;
            blue) bg="44" ;;
            cyan) bg="46" ;;
            white) bg="47" ;;
            # Extended colors
            gray) bg="48;5;240" ;;
            purple) bg="48;5;99" ;; # Cool Purple #63F
            lblue) bg="48;5;69" ;;   # Light Blue #36F
            lime) bg="48;5;41" ;;  # Lime Green #0C3
            mint) bg="48;5;85" ;;  # Light Mint #3F9
            orange) bg="48;5;208" ;; # Orange #F60
            pink) bg="48;5;205" ;;   # Pink #F3F
            *) bg="" ;;
        esac

        color="$1"
        color="${color,,}"
        shift
    fi

    case "$color" in
        black) color="30" ;;
        red) color="31" ;;
        green) color="32" ;;
        yellow) color="33" ;;
        blue) color="34" ;;
        cyan) color="36" ;;
        white) color="37" ;;
        # Extended colors
        gray) color="38;5;240" ;;
        purple) color="38;5;99" ;; # Cool Purple #63F
        lblue) color="38;5;69" ;;   # Light Blue #36F
        lime) color="38;5;41" ;;  # Lime Green #0C3
        mint) color="38;5;85" ;;  # Light Mint #3F9
        orange) color="38;5;208" ;; # Orange #F60
        pink) color="38;5;205" ;;   # Pink #F3F
        # Descriptive names
        info) color="36" ;;
        warn) color="33" ;;
        error) color="31" ;;
        *) color="0" ;;
    esac

    echo -e "${m_}${bold}${bg:+${bg};}${color}m${@}${reset}"
}
