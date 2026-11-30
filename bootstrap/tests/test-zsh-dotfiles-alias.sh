#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
home="$scratch/home"
checkout="$scratch/alternate checkout"
mkdir -p "$home/.local/bin" "$checkout" "$scratch/outside"
cp "$repo_dir/.zshrc" "$checkout/.zshrc"
ln -s "$checkout/.zshrc" "$home/.zshrc"
git -C "$checkout" init -q
git -C "$scratch/outside" init -q
touch "$checkout/configured-checkout-marker" "$scratch/outside/unrelated-repo-marker"
printf '#!/bin/sh\nexit 0\n' >"$home/.local/bin/starship"
chmod +x "$home/.local/bin/starship"

cd -- "$scratch/outside"
actual="$(env -i HOME="$home" ZDOTDIR="$home" PATH=/usr/bin:/bin TERM=dumb \
    zsh -ic 'dotfiles status --short --untracked-files=all')"
expected="$(git -C "$checkout" status --short --untracked-files=all)"
if [[ "$actual" != "$expected" || "$actual" != *configured-checkout-marker* ]]; then
    printf 'Expected status for the configured checkout, got:\n%s\n' "$actual" >&2
    exit 1
fi
printf 'Dotfiles alias test passed\n'
