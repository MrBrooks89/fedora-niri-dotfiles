#!/usr/bin/env bash
set -euo pipefail

capture="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/capture-tools.sh"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export XDG_PICTURES_DIR="$scratch/Pictures with spaces"
export TMPDIR="$scratch/tmp"
export BASH_ENV="$scratch/fixed-clock"
export PATH="$scratch/bin:$PATH"
mkdir -p "$TMPDIR" "$scratch/bin"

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
printf '%s' "$CAPTURE_CONTENT" >"${@: -1}"
EOF
cat >"$scratch/bin/notify-send" <<'EOF'
#!/bin/bash
[[ "$2" == 'Screenshot saved' ]] || exit 1
printf '%s\n' "$3" >"$NOTIFICATION_FILE"
EOF
chmod +x "$scratch/bin/"*

save_capture() {
    CAPTURE_CONTENT="$1" NOTIFICATION_FILE="$scratch/$1.notification" bash "$capture" screenshot all
}

save_capture first
save_capture second
save_capture third & third_pid=$!
save_capture fourth & fourth_pid=$!
wait "$third_pid"
wait "$fourth_pid"

shopt -s nullglob
files=("$XDG_PICTURES_DIR/Screenshots/"*.png)
if [[ "${#files[@]}" -ne 4 ]]; then
    printf 'Expected four screenshots, found %s\n' "${#files[@]}" >&2
    exit 1
fi

for capture_content in first second third fourth; do
    destination="$(cat "$scratch/$capture_content.notification")"
    [[ "$destination" == "$XDG_PICTURES_DIR/Screenshots/"*.png ]]
    [[ "$(cat -- "$destination")" == "$capture_content" ]]
done
printf 'Capture save tests passed\n'
