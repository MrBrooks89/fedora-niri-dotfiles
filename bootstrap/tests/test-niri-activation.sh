#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$repo_dir/bootstrap/dotfiles-checkout.sh"
source "$repo_dir/bootstrap/activate-dotfiles.sh"

scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home"
export XDG_CONFIG_HOME="$HOME/.config"
DOTFILES_DIR="$scratch/candidate"
BACKUP_DIR="$scratch/backup"
WEB_APP_SOURCE="$DOTFILES_DIR/webapps/fedora-web-app"
previous="$scratch/previous"

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

mkdir -p "$HOME/.config" "$previous/niri" "$previous/kitty" \
    "$DOTFILES_DIR/niri" "$DOTFILES_DIR/kitty" "$(dirname "$WEB_APP_SOURCE")"
printf '// Previous Niri config\n' >"$previous/niri/config.kdl"
printf 'old shell\n' >"$previous/zshrc"
printf 'old prompt\n' >"$HOME/.config/starship.toml"
printf 'new shell\n' >"$DOTFILES_DIR/.zshrc"
printf 'new prompt\n' >"$DOTFILES_DIR/starship.toml"
touch "$WEB_APP_SOURCE"
ln -s "$previous/niri" "$HOME/.config/niri"
ln -s "$previous/kitty" "$HOME/.config/kitty"
ln -s "$previous/zshrc" "$HOME/.zshrc"

printf 'include "noctalia.kdl"\n' >"$DOTFILES_DIR/niri/config.kdl"
printf 'invalid-niri-setting\n' >"$DOTFILES_DIR/niri/noctalia.kdl"
if output="$(activate_dotfiles 2>&1)"; then
    fail 'invalid Niri include was accepted'
fi
[[ "$output" == *invalid-niri-setting* ]] || fail 'validation did not report the invalid include'
[[ "$(readlink "$HOME/.config/niri")" == "$previous/niri" ]] || fail 'Niri link changed on validation failure'
[[ "$(readlink "$HOME/.config/kitty")" == "$previous/kitty" ]] || fail 'Kitty link changed on validation failure'
[[ "$(readlink "$HOME/.zshrc")" == "$previous/zshrc" ]] || fail 'Zsh link changed on validation failure'
[[ "$(cat "$HOME/.config/starship.toml")" == 'old prompt' ]] || fail 'Starship seed changed on validation failure'
[[ ! -e "$BACKUP_DIR" && ! -e "$HOME/.local/bin/fedora-web-app" ]] || fail 'activation started before validation'

rm -- "$DOTFILES_DIR/niri/noctalia.kdl"
activate_dotfiles
[[ -f "$DOTFILES_DIR/niri/noctalia.kdl" ]] || fail 'missing Niri theme include was not seeded'
[[ "$(readlink "$HOME/.config/niri")" == "$DOTFILES_DIR/niri" ]] || fail 'valid Niri config was not linked'
[[ "$(readlink "$HOME/.config/kitty")" == "$DOTFILES_DIR/kitty" ]] || fail 'valid checkout did not link Kitty'
[[ "$(cat "$HOME/.config/starship.toml")" == 'new prompt' ]] || fail 'Starship seed was not copied'
[[ "$(readlink "$BACKUP_DIR/.config/niri")" == "$previous/niri" ]] || fail 'prior Niri link was not backed up'
niri validate -c "$HOME/.config/niri/config.kdl"

export HOME="$scratch/fallback-home"
export XDG_CONFIG_HOME="$HOME/.config"
DOTFILES_DIR="$scratch/fallback"
BACKUP_DIR="$scratch/fallback-backup"
WEB_APP_SOURCE="$DOTFILES_DIR/webapps/fedora-web-app"
activate_dotfiles
[[ -f "$HOME/.config/niri/config.kdl" ]] || fail 'minimal config was not activated'
niri validate -c "$HOME/.config/niri/config.kdl"
printf 'Niri activation tests passed\n'
