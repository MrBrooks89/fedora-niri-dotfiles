#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$root/bootstrap/provisioning-plan.sh"

fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
trace="$fixture/trace"
export HOME="$fixture/home"
mkdir "$HOME" "$fixture/bin"
export PATH="$fixture/bin:$PATH"

# Keep account discovery deterministic and fail if a preview invokes sudo.
getent() { printf 'fixture:x:1000:1000::%s:/bin/bash\n' "$HOME"; }
sudo() { touch "$HOME/unexpected-mutation"; return 96; }
export -f getent sudo

STATIC_IP=192.168.4.112/24
default='update_fedora install_base_utilities configure_network_manager install_desktop_packages install_chatgpt configure_ddc install_teams_for_linux install_joplin install_starship prepare_desktop install_rose_pine_cursor configure_cursor provision_desktop install_greeter'
gaming='update_fedora install_base_utilities configure_network_manager install_desktop_packages install_chatgpt configure_ddc install_teams_for_linux install_joplin install_starship install_protonup_rs prepare_desktop install_rose_pine_cursor configure_cursor provision_desktop install_steam install_lact install_heroic configure_controllers install_greeter'
all='update_fedora install_base_utilities configure_network_manager install_desktop_packages install_chatgpt configure_ddc install_teams_for_linux install_joplin install_localsend configure_github install_starship install_nerd_font install_protonup_rs install_codex prepare_desktop install_rose_pine_cursor configure_cursor provision_desktop install_satty install_steam install_lact install_heroic configure_controllers install_docker install_containerlab configure_static_network install_greeter'
lightweight='update_fedora install_base_utilities configure_network_manager install_desktop_packages configure_ddc install_starship prepare_desktop install_rose_pine_cursor configure_cursor provision_desktop install_greeter'
lightweight_addons='update_fedora install_base_utilities configure_network_manager install_desktop_packages configure_ddc install_localsend configure_github install_starship install_nerd_font install_protonup_rs install_codex prepare_desktop install_rose_pine_cursor configure_cursor provision_desktop install_satty install_steam install_lact install_heroic configure_controllers install_docker install_containerlab configure_static_network install_greeter'

check_plan() {
    local expected="$1" action
    shift
    build_provisioning_plan
    [[ "${plan_actions[*]}" == "$expected" ]]

    for action in "${plan_actions[@]}"; do
        # Every fixture action returns its Bash function name.
        eval "$action"'() { printf "%s\n" "${FUNCNAME[0]}"; }'
    done
    apply_provisioning_plan > "$trace"
    [[ "$(paste -sd ' ' "$trace")" == "$expected" ]]

    if (( EUID != 0 )); then
        bash "$root/bootstrap-fedora44-niri-v3.sh" --dry-run "$@" </dev/null > "$fixture/preview"
        preview_provisioning_plan > "$fixture/expected"
        tail -n "${#plan_actions[@]}" "$fixture/preview" | cmp "$fixture/expected" -
        [[ -z "$(ls -A "$HOME")" ]]
    fi
}

WITH_GAMING=0 WITH_LOCALSEND=0 WITH_NERD_FONT=0 WITH_CODEX=0 WITH_SATTY_COPR=0
WITH_DOCKER=0 WITH_CONTAINERLAB=0 CONFIGURE_GITHUB=0 CONFIGURE_NETWORK=0
check_plan "$default"
default_packages=("${base_packages[@]}" "${desktop_packages[@]}")
for package in python3 python3-pip ruff make golang chromium libreoffice; do
    [[ " ${default_packages[*]} " == *" $package "* ]]
done

LIGHTWEIGHT=1
check_plan "$lightweight" --lightweight
lightweight_packages=("${base_packages[@]}" "${desktop_packages[@]}")
for package in "${default_packages[@]}"; do
    case "$package" in
        python3|python3-pip|ruff|make|golang|chromium|libreoffice)
            [[ " ${lightweight_packages[*]} " != *" $package "* ]] ;;
        *)
            [[ " ${lightweight_packages[*]} " == *" $package "* ]] ;;
    esac
done
for package in niri noctalia kitty firefox zsh eza neovim btop dolphin gcc gcc-c++ \
    NetworkManager NetworkManager-wifi linux-firmware iwlwifi-mvm-firmware ddcutil i2c-tools \
    grim slurp wl-clipboard tesseract tesseract-langpack-eng libnotify; do
    [[ " ${lightweight_packages[*]} " == *" $package "* ]]
done
[[ " ${lightweight_packages[*]} " != *' satty '* && " ${lightweight_packages[*]} " != *' gpu-screen-recorder '* ]]

WITH_SATTY_COPR=1
check_plan "${lightweight% install_greeter} install_satty install_greeter" --lightweight --with-satty-copr
LIGHTWEIGHT=0 WITH_SATTY_COPR=0
WITH_GAMING=1
check_plan "$gaming" --with-gaming
WITH_GAMING=0 WITH_DOCKER=1
check_plan "${default% install_greeter} install_docker install_greeter" --with-docker
WITH_GAMING=1 WITH_LOCALSEND=1 WITH_NERD_FONT=1 WITH_CODEX=1 WITH_SATTY_COPR=1
WITH_CONTAINERLAB=1 CONFIGURE_GITHUB=1 CONFIGURE_NETWORK=1
check_plan "$all" --all
LIGHTWEIGHT=1
check_plan "$lightweight_addons" --with-gaming --with-localsend --with-nerd-font --with-codex \
    --with-satty-copr --with-docker --with-containerlab --configure-github --configure-network --lightweight

bootstrap="$root/bootstrap-fedora44-niri-v3.sh"
bash "$bootstrap" --help --unknown > "$fixture/help"
grep -Fq -- '--lightweight' "$fixture/help"
for first in --all --lightweight; do
    second=--all
    if [[ "$first" == --all ]]; then
        second=--lightweight
    fi
    for preview_flag in '' --dry-run; do
        status=0
        bash "$bootstrap" "$first" "$second" ${preview_flag:+"$preview_flag"} </dev/null > "$fixture/error" 2>&1 || status=$?
        [[ "$status" == 2 && "$(cat "$fixture/error")" == 'ERROR: --all and --lightweight cannot be combined.' ]]
        [[ -z "$(ls -A "$HOME")" ]]
    done
done

if (( EUID != 0 )); then
    for option in --configure-github --configure-network --all; do
        if bash "$root/bootstrap-fedora44-niri-v3.sh" "$option" </dev/null > "$fixture/error" 2>&1; then
            printf 'Expected noninteractive rejection for %s\n' "$option" >&2
            exit 1
        fi
        grep -F 'requires an interactive terminal on stdin.' "$fixture/error"
        [[ -z "$(ls -A "$HOME")" ]]
    done
fi

printf 'PASS: provisioning selections, execution order, and noninteractive preflight\n'
