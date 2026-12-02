#!/usr/bin/env bash

# Each download owns its workspace through the end of its install, including
# early returns. The subshell keeps these traps local to the download.
with_download_workspace() (
    local workspace
    workspace="$(mktemp -d)" || return
    trap 'rm -rf -- "$workspace"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    "$1" "$workspace" "${@:2}"
)

install_teams_for_linux() {
    echo "==> Installing Teams for Linux from its official repository"
    with_download_workspace install_teams_from_download
}

install_teams_from_download() {
    local signing_key="$1/teams-for-linux.asc"
    curl -1sSfL -o "$signing_key" \
        https://repo.teamsforlinux.de/teams-for-linux.asc || return
    sudo rpm --import "$signing_key" || return
    sudo curl -1sSfL -o /etc/yum.repos.d/teams-for-linux.repo \
        https://repo.teamsforlinux.de/rpm/teams-for-linux.repo || return
    sudo dnf -y install teams-for-linux
}

install_nerd_font() {
    echo "==> Installing JetBrainsMono Nerd Font"
    with_download_workspace install_nerd_font_from_download
}

install_nerd_font_from_download() {
    local archive="$1/JetBrainsMono.tar.xz"
    local font_dir="$HOME/.local/share/fonts/JetBrainsMonoNerd"
    mkdir -p "$font_dir" || return
    curl -fL \
        "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz" \
        -o "$archive" || return
    tar -xJf "$archive" -C "$font_dir" || return
    fc-cache -f "$font_dir"
}

install_protonup_rs() {
    echo "==> Installing ProtonUp-rs"
    local machine arch
    machine="$(uname -m)" || return
    case "$machine" in
        x86_64) arch=amd64 ;;
        aarch64) arch=arm64 ;;
        *)
            echo "ERROR: Unsupported architecture for ProtonUp-rs: $machine" >&2
            return 1
            ;;
    esac
    with_download_workspace install_protonup_from_download "$arch"
}

install_protonup_from_download() {
    local workspace="$1" artifact="protonup-rs-linux-$2.tar.gz"
    curl -fL --connect-timeout 60 \
        "https://github.com/auyer/Protonup-rs/releases/latest/download/$artifact" \
        -o "$workspace/$artifact" || return
    tar -xzf "$workspace/$artifact" -C "$workspace" || return
    mkdir -p "$HOME/.local/bin" || return
    install -m 755 "$workspace/protonup-rs" "$HOME/.local/bin/protonup-rs" || return
    echo "    Installed: $HOME/.local/bin/protonup-rs"
}

install_codexbar() {
    echo "==> Installing CodexBar CLI for the Noctalia usage widget"
    local machine
    machine="$(uname -m)" || return
    case "$machine" in
        x86_64|aarch64) ;;
        *)
            echo "ERROR: Unsupported architecture for CodexBar: $machine" >&2
            return 1
            ;;
    esac
    with_download_workspace install_codexbar_from_download "$machine" || return
    "$HOME/.local/bin/codexbar" config enable --provider codex || return
    echo "    Codex and CodexBar are installed. Run 'codex' once to sign in."
    echo "    Install CodexBar Meter from Noctalia Settings -> Plugins, then"
    echo "    add 'salemsayed/codexbar-meter:bar' to the desired bar section."
}

install_codexbar_from_download() {
    local workspace="$1" machine="$2" release tag asset url checksum_url install_dir
    release="$(curl -fsSL https://api.github.com/repos/steipete/CodexBar/releases/latest)" || return
    tag="$(jq -er '.tag_name' <<<"$release")" || return
    asset="CodexBarCLI-${tag}-linux-${machine}.tar.gz"
    url="$(jq -r --arg name "$asset" \
        '.assets[] | select(.name == $name) | .browser_download_url' <<<"$release")" || return
    checksum_url="$(jq -r --arg name "$asset.sha256" \
        '.assets[] | select(.name == $name) | .browser_download_url' <<<"$release")" || return
    if [[ -z "$url" || -z "$checksum_url" ]]; then
        echo "ERROR: Could not find the CodexBar Linux release assets." >&2
        return 1
    fi

    curl -fL "$url" -o "$workspace/$asset" || return
    curl -fL "$checksum_url" -o "$workspace/$asset.sha256" || return
    (
        cd "$workspace" &&
            sha256sum -c "$asset.sha256" &&
            tar -xzf "$asset"
    ) || return

    local binary="$workspace/CodexBarCLI"
    local bundle="$workspace/CodexBar_CodexBarCore.bundle"
    if [[ ! -x "$binary" || ! -d "$bundle" ]]; then
        echo "ERROR: CodexBar executable or resource bundle missing from archive." >&2
        return 1
    fi

    # The Swift resource bundle must remain beside the executable.
    install_dir="$HOME/.local/lib/codexbar/$tag"
    mkdir -p "$install_dir" "$HOME/.local/bin" || return
    install -m 755 "$binary" "$install_dir/CodexBarCLI" || return
    cp -a "$bundle" "$install_dir/" || return
    ln -sfn "$install_dir/CodexBarCLI" "$HOME/.local/bin/codexbar"
}

install_rose_pine_cursor() {
    echo "==> Installing Rosé Pine cursor theme"
    local icon_dir="${1:-/usr/share/icons}"
    local theme="BreezeX-RosePine-Linux"
    if rose_pine_theme_complete "$icon_dir/$theme"; then
        echo "    Rosé Pine cursor already installed."
        return 0
    fi
    with_download_workspace install_cursor_from_download "$icon_dir" "$theme"
}

rose_pine_theme_complete() {
    [[ -d "$1/cursors" && -s "$1/cursors/left_ptr" ]]
}

install_cursor_from_download() {
    local workspace="$1" icon_dir="$2" theme="$3"
    local archive="$workspace/$theme.tar.xz"
    curl -fL --connect-timeout 60 \
        "https://github.com/rose-pine/cursors/releases/latest/download/$theme.tar.xz" \
        -o "$archive" || return
    sudo mkdir -p "$icon_dir" || return
    # Stage on the destination filesystem so publication is a rename.
    sudo bash -s -- "$archive" "$icon_dir" "$theme" <<'BASH'
set -euo pipefail
archive="$1"
icon_dir="$2"
theme="$3"
target="$icon_dir/$theme"
exec 9<"$icon_dir"
flock 9
if [[ -d "$target/cursors" && -s "$target/cursors/left_ptr" ]]; then
    exit 0
fi
stage="$(mktemp -d -- "$icon_dir/.rose-pine-XXXXXX")"
cleanup_cursor_stage() {
    if [[ ( -e "$stage/previous" || -L "$stage/previous" ) && ! -e "$target" && ! -L "$target" ]]; then
        if ! mv -T -- "$stage/previous" "$target"; then
            echo "ERROR: Cursor theme backup remains at $stage/previous." >&2
            return 1
        fi
    fi
    rm -rf -- "$stage"
}
trap cleanup_cursor_stage EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
tar -xJf "$archive" --no-same-owner -C "$stage"
if [[ ! -d "$stage/$theme/cursors" || ! -s "$stage/$theme/cursors/left_ptr" || -L "$stage/$theme" ]]; then
    echo "ERROR: Rosé Pine cursor archive is missing the expected theme." >&2
    exit 1
fi
if [[ -e "$target" || -L "$target" ]]; then
    mv -T -- "$target" "$stage/previous"
fi
mv -T -- "$stage/$theme" "$target"
BASH
}

install_containerlab() {
    echo "==> Installing containerlab"
    with_download_workspace run_containerlab_installer || return
    ensure_install_user_group clab_admins || return
    if getent group docker >/dev/null; then
        ensure_install_user_group docker || return
    fi
}

run_containerlab_installer() {
    local installer="$1/install.sh"
    if ! curl -fsSL https://get.containerlab.dev -o "$installer"; then
        echo "ERROR: Could not download the containerlab installer." >&2
        return 1
    fi
    if [[ ! -s "$installer" ]]; then
        echo "ERROR: The containerlab installer download was empty." >&2
        return 1
    fi
    bash "$installer"
}
