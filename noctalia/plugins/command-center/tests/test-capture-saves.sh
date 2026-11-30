#!/usr/bin/env bash
set -euo pipefail

capture="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/capture-tools.sh"
plugin_dir="${capture%/*}"
shortcut="$(cd -- "$plugin_dir/../../.." && pwd)/niri/screenshot.sh"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home"
export XDG_CONFIG_HOME="$scratch/alternate-config"
export XDG_PICTURES_DIR="$scratch/Pictures with spaces %Y"
export TMPDIR="$scratch/tmp"
export BASH_ENV="$scratch/fixed-clock"
export PATH="$scratch/bin:$PATH"
mkdir -p "$TMPDIR" "$scratch/bin"
mkdir -p "$HOME/.config/noctalia/plugins"
ln -s "$plugin_dir" "$HOME/.config/noctalia/plugins/command-center"

cat >"$BASH_ENV" <<'EOF'
printf() {
    if [[ "$1" == *'%Y-%m-%d %H-%M-%S'* ]]; then
        set -- "${1/"%(%Y-%m-%d %H-%M-%S)T"/2026-01-02 03-04-05}" "$2"
    fi
    builtin printf "$@"
}
EOF

cat >"$scratch/bin/grim" <<'EOF'
#!/bin/bash
if [[ "${@: -1}" == "-" ]]; then
    printf '%s' "$CAPTURE_CONTENT"
    exit
fi
printf '%s' "$CAPTURE_CONTENT" >"${@: -1}"
EOF
cat >"$scratch/bin/slurp" <<'EOF'
#!/bin/bash
[[ "${CANCEL_SELECTION:-0}" == 0 ]] || exit 1
printf '0,0 2x2\n'
EOF
cat >"$scratch/bin/satty" <<'EOF'
#!/bin/bash
set -eu
while (( $# > 0 )); do
    case "$1" in
        --filename) image="$2"; shift ;;
        --output-filename) destination="$2"; shift ;;
    esac
    shift
done
[[ "$(cat -- "$image")" == "$CAPTURE_CONTENT" ]]
printf '%s\n' called >>"$SATTY_LOG"
# Satty interprets percent escapes in the output filename.
[[ "${destination//%%/}" != *%* ]]
destination="${destination//%%/%}"
[[ -f "$destination" && ! -s "$destination" ]]
[[ "${CANCEL_ANNOTATION:-0}" == 0 ]] || exit 0
touch "$SATTY_LOG.$CAPTURE_CONTENT.ready"
for ((waited = 0; waited < 200; waited++)); do
    [[ -f "$SATTY_LOG.menu.ready" && -f "$SATTY_LOG.shortcut.ready" ]] && break
    sleep 0.01
done
[[ -f "$SATTY_LOG.menu.ready" && -f "$SATTY_LOG.shortcut.ready" ]]
printf 'annotated %s' "$CAPTURE_CONTENT" >"$destination"
EOF
cat >"$scratch/bin/notify-send" <<'EOF'
#!/bin/bash
[[ "$2" == 'Screenshot saved' ]] || exit 1
printf '%s\n' "$3" >"$NOTIFICATION_FILE"
EOF
chmod +x "$scratch/bin/"*

save_capture() {
    CAPTURE_CONTENT="$1" NOTIFICATION_FILE="$scratch/$1.notification" \
        bash "$plugin_dir/dispatch-action.sh" 'Capture › All Outputs Screenshot'
}

save_capture first
save_capture second
save_capture third & third_pid=$!
save_capture fourth & fourth_pid=$!
wait "$third_pid"
wait "$fourth_pid"

shopt -s nullglob dotglob
files=("$XDG_PICTURES_DIR/Screenshots/"*.png)
if [[ "${#files[@]}" -ne 4 ]]; then
    printf 'Expected four screenshots, found %s\n' "${#files[@]}" >&2
    exit 1
fi

for capture_content in first second third fourth; do
    destination="$(cat "$scratch/$capture_content.notification")"
    [[ "$destination" == "$XDG_PICTURES_DIR/Screenshots/"*.png ]]
    [[ "$destination" == *'/Screenshot 2026-01-02 03-04-05.'*.png ]]
    [[ "$(cat -- "$destination")" == "$capture_content" ]]
done

export SATTY_LOG="$scratch/satty.log"
CAPTURE_CONTENT=menu bash "$plugin_dir/dispatch-action.sh" 'Capture › Annotate Region' & menu_pid=$!
CAPTURE_CONTENT=shortcut bash "$shortcut" & shortcut_pid=$!
wait "$menu_pid"
wait "$shortcut_pid"

CAPTURE_CONTENT=cancel CANCEL_ANNOTATION=1 bash "$plugin_dir/dispatch-action.sh" 'Capture › Annotate Region'
CAPTURE_CONTENT=cancel CANCEL_ANNOTATION=1 bash "$shortcut"
CAPTURE_CONTENT=cancel CANCEL_SELECTION=1 bash "$plugin_dir/dispatch-action.sh" 'Capture › Annotate Region'
CAPTURE_CONTENT=cancel CANCEL_SELECTION=1 bash "$shortcut"
[[ "$(wc -l <"$SATTY_LOG")" -eq 4 ]]

files=("$XDG_PICTURES_DIR/Screenshots/"*.png)
[[ "${#files[@]}" -eq 6 ]]
for annotated in menu shortcut; do
    matches=0
    for image in "${files[@]}"; do
        if [[ "$(cat -- "$image")" == "annotated $annotated" ]]; then
            [[ "$image" == *'/Screenshot 2026-01-02 03-04-05.'*.png ]]
            (( matches += 1 ))
        fi
    done
    [[ "$matches" -eq 1 ]]
done
temporary_images=("$TMPDIR"/*)
[[ "${#temporary_images[@]}" -eq 0 ]]
printf 'Capture save tests passed\n'
