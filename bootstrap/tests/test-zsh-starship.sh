#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
home="$(mktemp -d)"
trap 'rm -rf -- "$home"' EXIT
mkdir -p "$home/.local/bin"
ln -s "$repo_dir/.zshrc" "$home/.zshrc"

cat >"$home/.local/bin/starship" <<'EOF'
#!/bin/sh
[ "$*" = "init zsh" ] || exit 1
printf '%s\n' 'starship_fixture_initialized=yes'
EOF
chmod +x "$home/.local/bin/starship"

env -i PATH=/usr/bin:/bin HOME="$home" ZDOTDIR="$home" TERM=dumb zsh -ic '
    [[ ! -o login && $starship_fixture_initialized == yes &&
        $(command -v starship) == "$HOME/.local/bin/starship" ]] || {
        print -u2 "Non-login Zsh did not initialize Starship from ~/.local/bin"
        exit 1
    }
'
printf 'Non-login Starship test passed\n'
