#!/usr/bin/env bash

backup_and_copy() {
    local source="$1"
    local target="$2"

    [[ -f "$source" ]] || return 0
    backup_dotfiles_target "$target" || return
    install -m 0644 -T -- "$source" "$target" || return
    echo "    copied runtime seed: $target"
}

activate_dotfiles() {
    dotfiles_transaction activate_dotfiles_targets
}

activate_dotfiles_targets() {
    local niri_dir="$DOTFILES_DIR/niri"
    local niri_config="$niri_dir/config.kdl"
    local skill_dir

    if [[ ! -e "$niri_dir/noctalia.kdl" && ! -L "$niri_dir/noctalia.kdl" ]]; then
        backup_dotfiles_target "$niri_dir/noctalia.kdl" || return
        cat > "$niri_dir/noctalia.kdl" <<'EOF' || return
// Bootstrap fallback. Noctalia replaces this file when it applies templates.
EOF
    fi

    if [[ ! -e "$niri_config" && ! -L "$niri_config" ]]; then
        backup_dotfiles_target "$niri_config" || return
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
    niri validate -c "$niri_config" || return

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
    backup_and_copy "$DOTFILES_DIR/starship.toml" "$HOME/.config/starship.toml" || return
    backup_and_link "$DOTFILES_DIR/kitty"         "$HOME/.config/kitty" || return
    backup_and_link "$DOTFILES_DIR/niri"          "$HOME/.config/niri" || return
    backup_and_link "$DOTFILES_DIR/nvim"          "$HOME/.config/nvim" || return
    backup_and_link "$DOTFILES_DIR/btop"          "$HOME/.config/btop" || return
    backup_and_link "$DOTFILES_DIR/noctalia"      "$HOME/.config/noctalia" || return
    backup_and_link "$DOTFILES_DIR/satty"         "$HOME/.config/satty" || return
    backup_and_link "$WEB_APP_SOURCE" "$HOME/.local/bin/fedora-web-app" || return
    for skill_dir in "$DOTFILES_DIR"/codex/skills/*; do
        [[ -d "$skill_dir" ]] || continue
        backup_and_link "$skill_dir" "$HOME/.codex/skills/${skill_dir##*/}" || return
    done
    backup_and_link "$DOTFILES_DIR/chatgpt/chatgpt.desktop" "$HOME/.local/share/applications/chatgpt.desktop"
}
