#!/usr/bin/env bash
set -euo pipefail

plugin_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
niri_config="$plugin_dir/../../../niri/config.kdl"
shortcut_binding=$(sed -n '/^[[:space:]]*Mod+S[[:space:]]/p' "$niri_config")
spawn_sh='^[[:space:]]*Mod\+S[[:space:]][^{]*\{[[:space:]]*spawn-sh "([^[:cntrl:]]*)";[[:space:]]*\}$'
if [[ ! "$shortcut_binding" =~ $spawn_sh ]]; then
    printf 'Expected a single Mod+S spawn-sh binding in %s\n' "$niri_config" >&2
    exit 1
fi
# Decode the escaped quotes in the KDL string before running its shell command.
shortcut=${BASH_REMATCH[1]//\\\"/\"}
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home with spaces %Y"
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
if [[ -n "${REGION_GRIM_LOG:-}" ]]; then
    printf '%s\n' called >>"$REGION_GRIM_LOG"
    [[ $# -eq 3 && "$1" == -g && "$2" == '0,0 2x2' ]] || exit 2
fi
if [[ "${@: -1}" == "-" ]]; then
    printf '%s' "$CAPTURE_CONTENT"
    exit
fi
printf '%s' "$CAPTURE_CONTENT" >"${@: -1}"
EOF
cat >"$scratch/bin/slurp" <<'EOF'
#!/bin/bash
[[ $# -eq 1 && "$1" == -d ]] || exit 2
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
        bash "$plugin_dir/dispatch-action.sh" all-outputs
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

unset XDG_PICTURES_DIR
export SATTY_LOG="$scratch/satty.log"
export REGION_GRIM_LOG="$scratch/region-grim.log"
CAPTURE_CONTENT=menu bash "$plugin_dir/dispatch-action.sh" annotate & menu_pid=$!
CAPTURE_CONTENT=shortcut sh -c "$shortcut" & shortcut_pid=$!
wait "$menu_pid"
wait "$shortcut_pid"

CAPTURE_CONTENT=cancel CANCEL_ANNOTATION=1 bash "$plugin_dir/dispatch-action.sh" annotate
CAPTURE_CONTENT=cancel CANCEL_ANNOTATION=1 sh -c "$shortcut"
CAPTURE_CONTENT=cancel CANCEL_SELECTION=1 bash "$plugin_dir/dispatch-action.sh" annotate
CAPTURE_CONTENT=cancel CANCEL_SELECTION=1 sh -c "$shortcut"
[[ "$(wc -l <"$REGION_GRIM_LOG")" -eq 4 ]]
[[ "$(wc -l <"$SATTY_LOG")" -eq 4 ]]

files=("$HOME/Pictures/Screenshots/"*.png)
[[ "${#files[@]}" -eq 2 ]]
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
