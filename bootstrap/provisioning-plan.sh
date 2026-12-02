#!/usr/bin/env bash

build_provisioning_plan() {
    plan_actions=()
    plan_descriptions=()
    plan_interactive=()

    base_packages=(
        zsh git curl wget vim-enhanced nano tmux btop neovim eza
        # The configured Neovim builds Tree-sitter parsers.
        gcc gcc-c++
        dnf-plugins-core unzip tar rsync jq ripgrep fd-find
        pciutils usbutils rfkill NetworkManager NetworkManager-wifi
        wpa_supplicant wireless-regdb linux-firmware iwlwifi-mvm-firmware
        jetbrains-mono-fonts zsh-autosuggestions zsh-syntax-highlighting
        google-noto-color-emoji-fonts
    )
    desktop_packages=(
        niri noctalia kitty firefox dolphin libnotify desktop-file-utils
        libcanberra-gtk3 sound-theme-freedesktop pipewire wireplumber
        xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-kde
        xdg-user-dirs polkit power-profiles-daemon
        grim slurp wl-clipboard tesseract tesseract-langpack-eng ddcutil i2c-tools
    )
    local base_description='Install base CLI and networking packages'
    local desktop_components='Niri, Noctalia, Firefox, Dolphin, and capture tools'
    local provision_description='Activate dotfiles and configure desktop defaults'
    if (( ! ${LIGHTWEIGHT:-0} )); then
        base_packages+=(python3 python3-pip ruff make golang)
        desktop_packages+=(chromium libreoffice)
        base_description='Install base CLI, development, and networking packages'
        desktop_components+=', plus Chromium and LibreOffice'
        provision_description+=' and provision Outlook and reminders'
    fi

    plan_add update_fedora 'Update Fedora'
    plan_add install_base_utilities "$base_description"
    plan_add configure_network_manager 'Enable NetworkManager and reload iwlwifi when Intel wireless is present'
    plan_add install_desktop_packages "Install desktop packages ($desktop_components) and enable power-profiles-daemon"
    if (( ! ${LIGHTWEIGHT:-0} )); then
        plan_add install_chatgpt 'Install ChatGPT from the official OpenAI RPM repository'
    fi
    plan_add configure_ddc 'Stage DDC/CI brightness support'
    if (( ! ${LIGHTWEIGHT:-0} )); then
        plan_add install_teams_for_linux 'Install Teams for Linux'
        plan_add install_joplin 'Install Joplin from COPR'
    fi
    if (( WITH_LOCALSEND )); then
        plan_add install_localsend 'Install LocalSend and configure firewalld'
    fi
    if (( CONFIGURE_GITHUB )); then
        plan_add configure_github 'Configure Git identity and GitHub authentication' --configure-github
    fi
    plan_add install_starship 'Install Starship and initialize the Zsh login profile'
    if (( WITH_NERD_FONT )); then
        plan_add install_nerd_font 'Install JetBrainsMono Nerd Font'
    fi
    if (( WITH_GAMING )); then
        plan_add install_protonup_rs 'Install ProtonUp-rs'
    fi
    if (( WITH_CODEX )); then
        plan_add install_codex 'Install Codex CLI and CodexBar'
    fi
    plan_add prepare_desktop 'Set the Zsh login shell and create XDG directories'
    plan_add install_rose_pine_cursor 'Install the system-wide Rosé Pine cursor theme'
    plan_add configure_cursor 'Select the Rosé Pine cursor theme'
    plan_add provision_desktop "$provision_description"
    if (( WITH_SATTY_COPR )); then
        plan_add install_satty 'Install Satty from COPR'
    fi
    if (( WITH_GAMING )); then
        plan_add install_steam 'Install Steam and gaming support from RPM Fusion'
        plan_add install_lact 'Install LACT from COPR and enable its daemon'
        plan_add install_heroic 'Install Heroic Games Launcher from Flathub'
        plan_add configure_controllers 'Enable USB and Bluetooth Xbox controller support'
    fi
    if (( WITH_DOCKER )); then
        plan_add install_docker 'Install Docker CE and configure the docker group'
    fi
    if (( WITH_CONTAINERLAB )); then
        plan_add install_containerlab 'Install containerlab and configure the clab_admins group'
    fi
    if (( CONFIGURE_NETWORK )); then
        plan_add configure_static_network "Configure static IP $STATIC_IP with NetworkManager" --configure-network
    fi
    plan_add install_greeter 'Install Noctalia Greeter and stage greetd and graphical.target for next boot'
}

plan_add() {
    plan_actions+=("$1")
    plan_descriptions+=("$2")
    plan_interactive+=("${3:-}")
}

preview_provisioning_plan() {
    local index
    for index in "${!plan_actions[@]}"; do
        printf '  - %s' "${plan_descriptions[index]}"
        if [[ -n "${plan_interactive[index]}" ]]; then
            printf ' (interactive: %s)' "${plan_interactive[index]}"
        fi
        printf '\n'
    done
}

check_provisioning_terminal() {
    local flag
    [[ ! -t 0 ]] || return 0
    for flag in "${plan_interactive[@]}"; do
        if [[ -n "$flag" ]]; then
            printf 'ERROR: %s requires an interactive terminal on stdin.\n' "$flag" >&2
            return 1
        fi
    done
}

apply_provisioning_plan() {
    local action
    for action in "${plan_actions[@]}"; do
        # Keep errexit active inside the provisioning action.
        "$action"
    done
}
