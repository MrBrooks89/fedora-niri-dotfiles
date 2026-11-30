#!/usr/bin/env bash
set -euo pipefail

plugin_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export XDG_PICTURES_DIR="$scratch/Pictures"
export HOME="$scratch/home"
export TMPDIR="$scratch/tmp"
export PATH="$scratch/bin:$PATH"
export CLIPBOARD_FILE="$scratch/clipboard"
export NOTIFICATION_FILE="$scratch/notification"
mkdir -p "$TMPDIR" "$scratch/bin"
mkdir -p "$HOME/.config/noctalia/plugins"
ln -s "$plugin_dir" "$HOME/.config/noctalia/plugins/command-center"

cat >"$scratch/bin/slurp" <<'EOF'
#!/bin/bash
printf '0,0 2x2\n'
EOF
cat >"$scratch/bin/grim" <<'EOF'
#!/bin/bash
printf 'fixture image' >"${@: -1}"
EOF
cat >"$scratch/bin/tesseract" <<'EOF'
#!/bin/bash
[[ "$(cat "$1")" == 'fixture image' ]] || exit 2
printf '%s\n' "$OCR_TEXT"
exit "$OCR_EXIT"
EOF
cat >"$scratch/bin/wl-copy" <<'EOF'
#!/bin/bash
cat >"$CLIPBOARD_FILE"
EOF
cat >"$scratch/bin/notify-send" <<'EOF'
#!/bin/bash
printf '%s\n' "$2" "$3" >"$NOTIFICATION_FILE"
EOF
chmod +x "$scratch/bin/"*

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

assert_image_removed() {
    local files=("$TMPDIR"/*)
    (( ${#files[@]} == 0 )) || fail 'temporary image was left behind'
}

capture_ocr() {
    bash "$plugin_dir/dispatch-action.sh" 'Capture › OCR Region to Clipboard'
}

shopt -s nullglob dotglob
printf 'previous clipboard' >"$CLIPBOARD_FILE"
if OCR_TEXT='partial output' OCR_EXIT=1 capture_ocr; then
    fail 'OCR failure returned success'
fi
assert_image_removed
[[ "$(cat "$CLIPBOARD_FILE")" == 'previous clipboard' ]] || fail 'OCR failure changed the clipboard'
if ! grep -q '^OCR failed$' "$NOTIFICATION_FILE" ||
    ! grep -q 'Tesseract' "$NOTIFICATION_FILE"; then
    fail 'OCR failure did not explain what failed'
fi

OCR_TEXT='recognized text' OCR_EXIT=0 capture_ocr
assert_image_removed
[[ "$(cat "$CLIPBOARD_FILE")" == 'recognized text' ]] || fail 'successful OCR did not copy its result'
grep -q '^Text copied$' "$NOTIFICATION_FILE" || fail 'successful OCR did not report the copy'

OCR_TEXT='' OCR_EXIT=0 capture_ocr
assert_image_removed
[[ "$(cat "$CLIPBOARD_FILE")" == 'recognized text' ]] || fail 'empty OCR result changed the clipboard'
grep -q '^No text found$' "$NOTIFICATION_FILE" || fail 'empty OCR result was not reported'

printf 'Capture OCR tests passed\n'
