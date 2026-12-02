#!/usr/bin/env bash
set -euo pipefail

panel_ids="$1"
plugin_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT

export HOME="$scratch/home"
export ACTION_LOG="$scratch/command"
capture_tools="$HOME/.config/noctalia/plugins/command-center/capture-tools.sh"
reminder="$HOME/.local/bin/fedora-reminder"
web_app="$HOME/.local/bin/fedora-web-app"
mkdir -p -- "$scratch/bin" "${capture_tools%/*}" "${reminder%/*}"

# An isolated PATH and HOME capture the exact argv without opening any desktop
# application, running a capture, or changing the current session.
cat > "$scratch/stub" <<'EOF'
#!/usr/bin/bash
if [[ ${0##*/} == flatpak && ${1:-} == info ]]; then
    exit 0
fi
printf '%s\0' "${0##*/}" "$@" >> "$ACTION_LOG"
EOF
chmod +x "$scratch/stub"
for command in noctalia kitty dolphin flatpak notify-send; do
    ln -s -- "$scratch/stub" "$scratch/bin/$command"
done
for command in "$capture_tools" "$reminder" "$web_app"; do
    ln -s -- "$scratch/stub" "$command"
done

check() {
    local id="$1" expected_command="$2"
    shift 2
    printf '%s\n' "$id" >> "$scratch/expected-ids"
    printf '%s\0' "${expected_command##*/}" "$@" > "$scratch/expected-command"
    : > "$ACTION_LOG"
    PATH="$scratch/bin" /usr/bin/bash "$plugin_dir/dispatch-action.sh" "$id"
    if ! cmp -s "$scratch/expected-command" "$ACTION_LOG"; then
        printf 'Wrong or missing command for %s\n' "$id" >&2
        return 1
    fi
}

check control-center noctalia msg panel-toggle control-center
check audio noctalia msg panel-toggle control-center audio
check network noctalia msg panel-toggle control-center network
check bluetooth noctalia msg panel-toggle control-center bluetooth
check activity noctalia msg panel-toggle control-center system
check clipboard noctalia msg panel-toggle clipboard
check caffeine noctalia msg caffeine-toggle
check dnd noctalia msg notification-dnd-toggle
check region "$capture_tools" screenshot region
check window "$capture_tools" screenshot window
check output "$capture_tools" screenshot output
check all-outputs "$capture_tools" screenshot all
check annotate "$capture_tools" screenshot region annotate
check record noctalia msg plugin mrbrooks/screen_recorder:service all toggle
check pause-recording noctalia msg plugin mrbrooks/screen_recorder:service all pause-toggle
check color "$capture_tools" color
check ocr "$capture_tools" ocr
check screenshots "$capture_tools" open-folder
check themes noctalia msg settings-open theme
check wallpapers noctalia msg panel-toggle wallpaper
check mode noctalia msg theme-mode-toggle
check settings noctalia msg settings-open
check terminal kitty
check btop kitty --class btop btop
check files dolphin
check niri-config kitty nvim "$HOME/.config/niri/config.kdl"
check noctalia-config kitty nvim "$HOME/.config/noctalia/config.toml"
check updates kitty --hold --title "Fedora Updates" sudo dnf upgrade --refresh
check reminder-5m "$reminder" add 5m "Five-minute reminder"
check reminder-15m "$reminder" add 15m "Fifteen-minute reminder"
check reminder-30m "$reminder" add 30m "Thirty-minute reminder"
check reminders-list kitty --hold --title "Active Reminders" "$reminder" list
check reminders-clear "$reminder" clear
check localsend flatpak run org.localsend.localsend_app
check outlook-web-app "$web_app" launch --id outlook
check lock noctalia msg session lock
check suspend noctalia msg session suspend
check logout noctalia msg session logout
check restart noctalia msg session reboot
check shutdown noctalia msg session shutdown

diff -u <(sort "$scratch/expected-ids") <(sort "$panel_ids")
: > "$ACTION_LOG"
for invalid_id in unknown-id 'System › Control Center' ''; do
    status=0
    PATH="$scratch/bin" /usr/bin/bash "$plugin_dir/dispatch-action.sh" "$invalid_id" 2>"$scratch/error" || status=$?
    [[ "$status" == 2 && ! -s "$ACTION_LOG" ]] || {
        printf 'Unknown action was not rejected: %s\n' "$invalid_id" >&2
        exit 1
    }
done
