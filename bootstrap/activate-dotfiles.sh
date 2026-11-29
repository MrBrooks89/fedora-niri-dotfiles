#!/usr/bin/env bash

backup_and_copy() {
    local source="$1"
    local target="$2"

    [[ -f "$source" ]] || return 0
    mkdir -p "$(dirname "$target")"

    if [[ -e "$target" || -L "$target" ]]; then
        local relative="${target#$HOME/}"
        mkdir -p "$BACKUP_DIR/$(dirname "$relative")"
        mv "$target" "$BACKUP_DIR/$relative"
        echo "    backed up: $target -> $BACKUP_DIR/$relative"
    fi

    install -m 0644 "$source" "$target"
    echo "    copied runtime seed: $target"
}

activate_dotfiles() {
    local niri_dir="$DOTFILES_DIR/niri"
    local niri_config="$niri_dir/config.kdl"
    local skill_dir

    mkdir -p "$niri_dir"
    if [[ ! -e "$niri_dir/noctalia.kdl" && ! -L "$niri_dir/noctalia.kdl" ]]; then
        cat > "$niri_dir/noctalia.kdl" <<'EOF'
// Bootstrap fallback. Noctalia replaces this file when it applies templates.
EOF
    fi

    if [[ ! -e "$niri_config" && ! -L "$niri_config" ]]; then
        cat > "$niri_config" <<'EOF'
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
    mkdir -p "$DOTFILES_DIR/kitty/themes" "$DOTFILES_DIR/btop/themes"

    if [[ ! -e "$DOTFILES_DIR/kitty/themes/noctalia.conf" ]]; then
        cat > "$DOTFILES_DIR/kitty/themes/noctalia.conf" <<'EOF'
# Bootstrap fallback. Noctalia replaces this file when it applies templates.
foreground #f8f8f2
background #282a36
EOF
    fi

    if [[ ! -e "$DOTFILES_DIR/btop/themes/noctalia.theme" ]]; then
        cat > "$DOTFILES_DIR/btop/themes/noctalia.theme" <<'EOF'
# Bootstrap fallback. Noctalia replaces this file when it applies templates.
theme[main_bg]="#282a36"
theme[main_fg]="#f8f8f2"
EOF
    fi

    echo "==> Linking dotfiles"

    backup_and_link "$DOTFILES_DIR/.zshrc"        "$HOME/.zshrc"
    backup_and_copy "$DOTFILES_DIR/starship.toml" "$HOME/.config/starship.toml"
    backup_and_link "$DOTFILES_DIR/kitty"         "$HOME/.config/kitty"
    backup_and_link "$DOTFILES_DIR/niri"          "$HOME/.config/niri"
    backup_and_link "$DOTFILES_DIR/nvim"          "$HOME/.config/nvim"
    backup_and_link "$DOTFILES_DIR/btop"          "$HOME/.config/btop"
    backup_and_link "$DOTFILES_DIR/noctalia"      "$HOME/.config/noctalia"
    backup_and_link "$DOTFILES_DIR/satty"         "$HOME/.config/satty"
    backup_and_link "$WEB_APP_SOURCE" "$HOME/.local/bin/fedora-web-app"
    for skill_dir in "$DOTFILES_DIR"/codex/skills/*; do
        [[ -d "$skill_dir" ]] || continue
        backup_and_link "$skill_dir" "$HOME/.codex/skills/$(basename "$skill_dir")"
    done
    backup_and_link "$DOTFILES_DIR/chatgpt/chatgpt.desktop" "$HOME/.local/share/applications/chatgpt.desktop"
}
