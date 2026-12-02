#!/usr/bin/env bash

install_starship_seed() {
    local source="$1"
    local target="$2"

    [[ -f "$source" ]] || return 0
    [[ ! -e "$target" && ! -L "$target" ]] || return 0
    backup_dotfiles_target "$target" || return
    install -m 0644 -T -- "$source" "$target" || return
    echo "    copied runtime seed: $target"
}

activate_dotfiles() {
    dotfiles_transaction activate_dotfiles_targets
}

validate_niri_candidate() {
    local niri_dir="$1" before_create="$2"
    local niri_config="$niri_dir/config.kdl"

    if [[ ! -e "$niri_dir/noctalia.kdl" && ! -L "$niri_dir/noctalia.kdl" ]]; then
        "$before_create" "$niri_dir/noctalia.kdl" || return
        cat > "$niri_dir/noctalia.kdl" <<'EOF' || return
// Bootstrap fallback. Noctalia replaces this file when it applies templates.
EOF
    fi

    if [[ ! -e "$niri_config" && ! -L "$niri_config" ]]; then
        "$before_create" "$niri_config" || return
        cat > "$niri_config" <<'EOF' || return
// Minimal fallback niri config.
// Normally restore your real config from your dotfiles repository.

spawn-at-startup "noctalia"

binds {
    Mod+P { spawn-sh "noctalia msg session-toggle"; }
}
EOF
    fi

    echo "==> Validating selected Niri configuration"
    niri validate -c "$niri_config"
}

activate_dotfiles_targets() {
    local skill_dir

    validate_niri_candidate "$DOTFILES_DIR/niri" backup_dotfiles_target || return

    echo "==> Seeding generated theme files for first login"
    if [[ ! -e "$DOTFILES_DIR/kitty/themes/noctalia.conf" && ! -L "$DOTFILES_DIR/kitty/themes/noctalia.conf" ]]; then
        backup_dotfiles_target "$DOTFILES_DIR/kitty/themes/noctalia.conf" || return
        cat > "$DOTFILES_DIR/kitty/themes/noctalia.conf" <<'EOF' || return
# Bootstrap fallback. Noctalia replaces this file when it applies templates.
foreground #f8f8f2
background #282a36
EOF
    fi

    if [[ ! -e "$DOTFILES_DIR/btop/themes/noctalia.theme" && ! -L "$DOTFILES_DIR/btop/themes/noctalia.theme" ]]; then
        backup_dotfiles_target "$DOTFILES_DIR/btop/themes/noctalia.theme" || return
        cat > "$DOTFILES_DIR/btop/themes/noctalia.theme" <<'EOF' || return
# Bootstrap fallback. Noctalia replaces this file when it applies templates.
theme[main_bg]="#282a36"
theme[main_fg]="#f8f8f2"
EOF
    fi

    echo "==> Linking dotfiles"

    backup_and_link "$DOTFILES_DIR/.zshrc"        "$HOME/.zshrc" || return
    install_starship_seed "$DOTFILES_DIR/starship.toml" "$HOME/.config/starship.toml" || return
    backup_and_link "$DOTFILES_DIR/kitty"         "$HOME/.config/kitty" || return
    backup_and_link "$DOTFILES_DIR/niri"          "$HOME/.config/niri" || return
    backup_and_link "$DOTFILES_DIR/nvim"          "$HOME/.config/nvim" || return
    backup_and_link "$DOTFILES_DIR/btop"          "$HOME/.config/btop" || return
    backup_and_link "$DOTFILES_DIR/noctalia"      "$HOME/.config/noctalia" || return
    backup_and_link "$DOTFILES_DIR/satty"         "$HOME/.config/satty" || return
    if (( ! ${LIGHTWEIGHT:-0} )); then
        backup_and_link "$DOTFILES_DIR/webapps/fedora-web-app" "$HOME/.local/bin/fedora-web-app" || return
    fi
    for skill_dir in "$DOTFILES_DIR"/codex/skills/*; do
        [[ -d "$skill_dir" ]] || continue
        backup_and_link "$skill_dir" "$HOME/.codex/skills/${skill_dir##*/}" || return
    done
    if (( ! ${LIGHTWEIGHT:-0} )); then
        backup_and_link "$DOTFILES_DIR/chatgpt/chatgpt.desktop" "$HOME/.local/share/applications/chatgpt.desktop" || return
    fi
}
