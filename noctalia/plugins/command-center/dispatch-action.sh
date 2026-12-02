#!/usr/bin/env bash
set -u

capture_tools="$HOME/.config/noctalia/plugins/command-center/capture-tools.sh"
reminder="$HOME/.local/bin/fedora-reminder"
web_app="$HOME/.local/bin/fedora-web-app"

launch_localsend() {
    if ! command -v flatpak >/dev/null 2>&1 || ! flatpak info org.localsend.localsend_app >/dev/null 2>&1; then
        notify-send --app-name="LocalSend" --urgency=normal \
            "LocalSend is not installed" \
            "Install it with bootstrap-fedora44-niri-v3.sh --with-localsend, then choose Sharing again."
        return 0
    fi

    flatpak run org.localsend.localsend_app
}

launch_outlook_web_app() {
    if [[ ! -x "$web_app" ]]; then
        notify-send --app-name="Web Apps" --urgency=normal \
            "Web app manager is unavailable" \
            "Run the Fedora bootstrap to install the managed Outlook launcher."
        return 0
    fi

    "$web_app" launch --id outlook
}

case "${1:-}" in
    control-center) noctalia msg panel-toggle control-center ;;
    audio) noctalia msg panel-toggle control-center audio ;;
    network) noctalia msg panel-toggle control-center network ;;
    bluetooth) noctalia msg panel-toggle control-center bluetooth ;;
    activity) noctalia msg panel-toggle control-center system ;;
    clipboard) noctalia msg panel-toggle clipboard ;;
    caffeine) noctalia msg caffeine-toggle ;;
    dnd) noctalia msg notification-dnd-toggle ;;
    region) "$capture_tools" screenshot region ;;
    window) "$capture_tools" screenshot window ;;
    output) "$capture_tools" screenshot output ;;
    all-outputs) "$capture_tools" screenshot all ;;
    annotate) "$capture_tools" screenshot region annotate ;;
    record) noctalia msg plugin mrbrooks/screen_recorder:service all toggle ;;
    pause-recording) noctalia msg plugin mrbrooks/screen_recorder:service all pause-toggle ;;
    color) "$capture_tools" color ;;
    ocr) "$capture_tools" ocr ;;
    screenshots) "$capture_tools" open-folder ;;
    themes) noctalia msg settings-open theme ;;
    wallpapers) noctalia msg panel-toggle wallpaper ;;
    mode) noctalia msg theme-mode-toggle ;;
    settings) noctalia msg settings-open ;;
    terminal) kitty ;;
    btop) kitty --class btop btop ;;
    files) dolphin ;;
    niri-config) kitty nvim "$HOME/.config/niri/config.kdl" ;;
    noctalia-config) kitty nvim "$HOME/.config/noctalia/config.toml" ;;
    updates) kitty --hold --title "Fedora Updates" sudo dnf upgrade --refresh ;;
    localsend) launch_localsend ;;
    outlook-web-app) launch_outlook_web_app ;;
    reminder-5m) "$reminder" add 5m "Five-minute reminder" ;;
    reminder-15m) "$reminder" add 15m "Fifteen-minute reminder" ;;
    reminder-30m) "$reminder" add 30m "Thirty-minute reminder" ;;
    reminders-list) kitty --hold --title "Active Reminders" "$reminder" list ;;
    reminders-clear) "$reminder" clear ;;
    lock) noctalia msg session lock ;;
    suspend) noctalia msg session suspend ;;
    logout) noctalia msg session logout ;;
    restart) noctalia msg session reboot ;;
    shutdown) noctalia msg session shutdown ;;
    *)
        printf 'Unknown command-center action: %s\n' "${1:-<empty>}" >&2
        exit 2
        ;;
esac
