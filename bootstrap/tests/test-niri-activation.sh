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

mkdir -p "$HOME/.config" "$previous/niri" \
    "$DOTFILES_DIR/niri" "$DOTFILES_DIR/kitty" "$DOTFILES_DIR/chatgpt" \
    "$DOTFILES_DIR/codex/skills/example" "$(dirname "$WEB_APP_SOURCE")"
printf '// Previous Niri config\n' >"$previous/niri/config.kdl"
printf 'old shell\n' >"$previous/zshrc"
printf 'old prompt\n' >"$HOME/.config/starship.toml"
printf 'new shell\n' >"$DOTFILES_DIR/.zshrc"
printf 'new prompt\n' >"$DOTFILES_DIR/starship.toml"
touch "$WEB_APP_SOURCE"
touch "$DOTFILES_DIR/chatgpt/chatgpt.desktop"
ln -s "$previous/niri" "$HOME/.config/niri"
mkdir "$HOME/.config/kitty"
printf 'old terminal\n' >"$HOME/.config/kitty/kitty.conf"
ln -s "$previous/zshrc" "$HOME/.zshrc"

printf 'include "noctalia.kdl"\n' >"$DOTFILES_DIR/niri/config.kdl"
printf 'invalid-niri-setting\n' >"$DOTFILES_DIR/niri/noctalia.kdl"
if output="$(activate_dotfiles 2>&1)"; then
    fail 'invalid Niri include was accepted'
fi
[[ "$output" == *invalid-niri-setting* ]] || fail 'validation did not report the invalid include'
[[ "$(readlink "$HOME/.config/niri")" == "$previous/niri" ]] || fail 'Niri link changed on validation failure'
[[ ! -L "$HOME/.config/kitty" && -f "$HOME/.config/kitty/kitty.conf" ]] || fail 'Kitty directory changed on validation failure'
[[ "$(readlink "$HOME/.zshrc")" == "$previous/zshrc" ]] || fail 'Zsh link changed on validation failure'
[[ "$(cat "$HOME/.config/starship.toml")" == 'old prompt' ]] || fail 'Starship seed changed on validation failure'
[[ ! -e "$BACKUP_DIR" && ! -e "$HOME/.local/bin/fedora-web-app" ]] || fail 'activation started before validation'

rm -- "$DOTFILES_DIR/niri/noctalia.kdl"
exec {held_lock}<"$HOME"
flock -n "$held_lock"
if output="$(activate_dotfiles 2>&1)"; then
    fail 'activation succeeded while another process held the home lock'
fi
exec {held_lock}<&-
[[ "$output" == *'activation lock'* && ! -e "$BACKUP_DIR" && ! -e "$DOTFILES_DIR/niri/noctalia.kdl" ]] ||
    fail 'activation did not stop before writes when the lock was busy'

mkdir -p "$BACKUP_DIR/.config/niri"
printf 'original backup\n' >"$BACKUP_DIR/.config/niri/config.kdl"
mkdir -p "$HOME/.local/share"
touch "$HOME/.local/share/applications"
if output="$(activate_dotfiles 2>&1)"; then
    fail 'activation reported success after the last target failed'
fi
[[ "$output" == *applications* ]] || fail 'activation did not report the failing path'
[[ "$output" == *"linked: $HOME/.codex/skills/example"* ]] || fail 'failure did not occur after earlier links'
[[ "$(readlink "$HOME/.config/niri")" == "$previous/niri" ]] || fail 'Niri link was not restored'
[[ "$(readlink "$HOME/.zshrc")" == "$previous/zshrc" ]] || fail 'Zsh link was not restored'
[[ ! -L "$HOME/.config/kitty" && "$(cat "$HOME/.config/kitty/kitty.conf")" == 'old terminal' ]] ||
    fail 'Kitty directory was not restored'
[[ "$(cat "$HOME/.config/starship.toml")" == 'old prompt' ]] || fail 'Starship seed was not restored'
[[ ! -e "$HOME/.local/bin" && ! -e "$HOME/.codex" && ! -L "$HOME/.config/btop" ]] ||
    fail 'new activation targets or their directories remain'
[[ "$(cat "$BACKUP_DIR/.config/niri/config.kdl")" == 'original backup' ]] || fail 'original backup was lost'
[[ -f "$HOME/.local/share/applications" ]] || fail 'the path that blocked activation was modified'
[[ ! -e "$DOTFILES_DIR/niri/noctalia.kdl" && ! -e "$DOTFILES_DIR/btop" ]] ||
    fail 'new generated theme seeds remain after failure'

rm -- "$HOME/.local/share/applications"
desktop_target="$HOME/.local/share/applications/chatgpt.desktop"
mkdir -- "${desktop_target%/*}"
ln -s "$previous/missing-desktop" "$desktop_target"
# Interrupt the replacement after the dangling link has been moved to backup.
ln() {
    if [[ "${!#}" == "$desktop_target" ]]; then
        [[ ! -L "$desktop_target" ]] || fail 'prior desktop link was not moved before the interruption'
        kill -TERM "$BASHPID"
        return 1
    fi
    command ln "$@"
}
status=0
output="$(activate_dotfiles 2>&1)" || status=$?
unset -f ln
[[ "$status" == 143 && "$output" == *'restoring previous targets'* ]] || fail 'TERM did not trigger rollback'
[[ "$(readlink "$desktop_target")" == "$previous/missing-desktop" ]] || fail 'dangling desktop link was not restored'
[[ "$(readlink "$HOME/.config/niri")" == "$previous/niri" ]] || fail 'Niri link was not restored after TERM'

activate_dotfiles
[[ -f "$DOTFILES_DIR/niri/noctalia.kdl" ]] || fail 'missing Niri theme include was not seeded'
[[ "$(readlink "$HOME/.config/niri")" == "$DOTFILES_DIR/niri" ]] || fail 'valid Niri config was not linked'
[[ "$(readlink "$HOME/.config/kitty")" == "$DOTFILES_DIR/kitty" ]] || fail 'valid checkout did not link Kitty'
[[ "$(cat "$HOME/.config/starship.toml")" == 'old prompt' ]] || fail 'existing Starship copy was replaced'
[[ ! -e "$BACKUP_DIR/.config/starship.toml" ]] || fail 'existing Starship copy was backed up'
[[ "$(cat "$BACKUP_DIR/.config/niri/config.kdl")" == 'original backup' ]] || fail 'retry replaced original backup'
mapfile -t niri_backups < <(find "$BACKUP_DIR/.config" -type l -lname "$previous/niri")
[[ "${#niri_backups[@]}" -eq 1 ]] || fail 'retry did not retain exactly one backup of the prior Niri link'
[[ "$(readlink "$BACKUP_DIR/.local/share/applications/chatgpt.desktop")" == "$previous/missing-desktop" ]] ||
    fail 'retry did not back up the dangling desktop link'
[[ "$(readlink "$HOME/.local/bin/fedora-web-app")" == "$WEB_APP_SOURCE" ]] ||
    fail 'default profile did not link the web app manager'
niri validate -c "$HOME/.config/niri/config.kdl"

(
    export HOME="$scratch/lightweight-home"
    BACKUP_DIR="$scratch/lightweight-backup"
    mkdir -- "$HOME" "$DOTFILES_DIR/satty"
    LIGHTWEIGHT=1
    activate_dotfiles
    [[ "$(readlink "$HOME/.config/niri")" == "$DOTFILES_DIR/niri" ]] ||
        fail 'lightweight profile did not link Niri'
    [[ "$(readlink "$HOME/.config/satty")" == "$DOTFILES_DIR/satty" ]] ||
        fail 'lightweight profile did not link available Satty config'
    [[ ! -L "$HOME/.local/bin/fedora-web-app" && ! -L "$HOME/.local/share/applications/chatgpt.desktop" ]] ||
        fail 'lightweight profile linked a skipped launcher'
)

export HOME="$scratch/partial-move-home"
BACKUP_DIR="$scratch/partial-move-backup"
mkdir -- "$HOME"
printf 'original\n' >"$HOME/target"
# Model a move that fails after creating a partial copy on a separate filesystem.
mv() {
    printf 'partial\n' >"${!#}"
    return 1
}
if output="$(dotfiles_transaction backup_and_link "$DOTFILES_DIR/starship.toml" "$HOME/target" 2>&1)"; then
    fail 'activation reported success after an incomplete backup move'
fi
unset -f mv
[[ "$output" == *'Preserving'* && "$(cat "$HOME/target")" == 'original' &&
    "$(cat "$BACKUP_DIR/target")" == 'partial' ]] || fail 'incomplete move replaced the original'

export HOME="$scratch/fallback-home"
export XDG_CONFIG_HOME="$HOME/.config"
DOTFILES_DIR="$scratch/fallback"
BACKUP_DIR="$scratch/fallback-backup"
mkdir -- "$HOME"
mkdir -- "$DOTFILES_DIR"
printf 'tracked Starship seed\n' >"$DOTFILES_DIR/starship.toml"
activate_dotfiles
[[ -f "$HOME/.config/niri/config.kdl" ]] || fail 'minimal config was not activated'
niri validate -c "$HOME/.config/niri/config.kdl"
starship_target="$HOME/.config/starship.toml"
[[ -f "$starship_target" && ! -L "$starship_target" && -O "$starship_target" ]] || fail 'fresh Starship seed is not a user-owned file'
cmp -- "$DOTFILES_DIR/starship.toml" "$starship_target"
printf 'Noctalia palette\n' >"$starship_target"
niri_link="$(stat -c '%i' -- "$HOME/.config/niri")"
activate_dotfiles
[[ "$(stat -c '%i' -- "$HOME/.config/niri")" == "$niri_link" ]] || fail 'correct Niri link was replaced'
[[ "$(cat "$starship_target")" == 'Noctalia palette' && ! -e "$BACKUP_DIR" ]] || fail 'rerun replaced or backed up the live Starship palette'
[[ "$(cat "$DOTFILES_DIR/starship.toml")" == 'tracked Starship seed' ]] || fail 'live Starship writes modified the source'
printf 'Niri activation tests passed\n'
