#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
bootstrap="$repo_dir/bootstrap-fedora44-niri-v3.sh"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
cd -- "$scratch"

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

mkdir bin
cat >bin/sudo <<'EOF'
#!/bin/bash
touch "$BOOTSTRAP_HOST_CHANGE"
exit 99
EOF
chmod +x bin/sudo
export BOOTSTRAP_HOST_CHANGE="$scratch/host-change"
export PATH="$scratch/bin:$PATH"

git init -q -b main source
printf 'fixture config\n' >source/config
git -C source add config
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid \
    commit -qm initial

preview="$(bash "$bootstrap" --dry-run --dotfiles-repo ./source \
    --dotfiles-dir 'checkouts/workstation config' --dotfiles-branch main)"
[[ "$preview" == *"Dotfiles source: $scratch/source"* ]] || fail 'preview source differs'
[[ "$preview" == *"Destination: $scratch/checkouts/workstation config"* ]] || fail 'preview destination differs'
[[ "$preview" == *"Branch: main"* ]] || fail 'preview branch differs'
[[ ! -e checkouts && ! -e "$BOOTSTRAP_HOST_CHANGE" ]] || fail 'preview changed the fixture'

if output="$(bash "$bootstrap" --dry-run --dotfiles-repo ./source \
    --dotfiles-dir invalid-branch --dotfiles-branch 'bad branch' 2>&1)"; then
    fail 'fresh preview accepted an invalid branch name'
fi
[[ "$output" == *'Invalid dotfiles branch'* ]] || fail 'preview did not explain the invalid branch'

git clone -q ./source wrong-checkout
git -C wrong-checkout remote set-url origin "$scratch/different-source"
if output="$(bash "$bootstrap" --dotfiles-repo ./source --dotfiles-dir wrong-checkout 2>&1)"; then
    fail 'install accepted the wrong origin'
fi
[[ "$output" == *'origin does not match --dotfiles-repo'* ]] || fail 'install did not reject the wrong origin'
[[ ! -e "$BOOTSTRAP_HOST_CHANGE" ]] || fail 'install advanced to host changes'

# Use the same checkout and linking code as install, with an isolated home.
source "$repo_dir/bootstrap/dotfiles-checkout.sh"
install_home="$HOME"
export HOME="$scratch/home"
mkdir -- "$HOME"
BACKUP_DIR="$HOME/backup"
DOTFILES_REPO=./source
DOTFILES_BRANCH=main
EXTERNAL_DOTFILES_DIR='checkouts/workstation config'
REUSE_DOTFILES_CHECKOUT=0
resolve_dotfiles_checkout
selection="$(report_dotfiles_checkout)"
[[ "$preview" == *"$selection"* ]] || fail 'preview and install disagree'
prepare_dotfiles_checkout
dotfiles_transaction backup_and_link "$DOTFILES_DIR/config" "$HOME/.config/workstation"
[[ "$(readlink -f -- "$HOME/.config/workstation")" == "$scratch/$EXTERNAL_DOTFILES_DIR/config" ]] ||
    fail 'generated link did not resolve to the selected checkout'

reused_preview="$(HOME="$install_home" bash "$bootstrap" --dry-run --dotfiles-repo "$scratch/source" \
    --dotfiles-dir "$EXTERNAL_DOTFILES_DIR")"
[[ "$reused_preview" == *"$selection"* ]] || fail 'preview disagreed for the matching checkout'

git -C "$DOTFILES_DIR" remote set-url origin ../../source
git init -q -b main other
git -C other -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm unrelated --allow-empty
git -C "$DOTFILES_DIR" remote add other "$scratch/other"
git -C "$DOTFILES_DIR" fetch -q other
git -C "$DOTFILES_DIR" branch -q --set-upstream-to=other/main main
printf 'updated config\n' >source/config
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qam update

DOTFILES_REPO=./source
DOTFILES_BRANCH=
REUSE_DOTFILES_CHECKOUT=0
resolve_dotfiles_checkout
[[ "$REUSE_DOTFILES_CHECKOUT" -eq 1 && "$DOTFILES_BRANCH" == main ]] || fail 'matching checkout was not reused'
prepare_dotfiles_checkout
[[ "$(cat "$HOME/.config/workstation")" == 'updated config' ]] || fail 'reuse did not update from selected origin'

export GIT_CONFIG_GLOBAL="$scratch/gitconfig"
git config --global "url.$scratch/.insteadOf" fixture:
git -C "$DOTFILES_DIR" remote set-url origin fixture:source
reused_preview="$(HOME="$install_home" bash "$bootstrap" --dry-run --dotfiles-repo fixture:source \
    --dotfiles-dir "$EXTERNAL_DOTFILES_DIR")"
[[ "$reused_preview" == *"Branch: main"* ]] || fail 'preview rejected a matching Git URL alias'

git -C "$DOTFILES_DIR" config "url.$scratch/other.insteadOf" fixture:source
if output="$(HOME="$install_home" bash "$bootstrap" --dry-run --dotfiles-repo fixture:source \
    --dotfiles-dir "$EXTERNAL_DOTFILES_DIR" 2>&1)"; then
    fail 'preview accepted a checkout-local rewrite to a different origin'
fi
[[ "$output" == *'origin does not match --dotfiles-repo'* ]] || fail 'preview did not explain the rewritten origin mismatch'

git -C source tag release-tag
DOTFILES_REPO=./source
DOTFILES_BRANCH=release-tag
EXTERNAL_DOTFILES_DIR=tag-checkout
REUSE_DOTFILES_CHECKOUT=0
resolve_dotfiles_checkout
if output="$(prepare_dotfiles_checkout 2>&1)"; then
    fail 'fresh checkout accepted a tag instead of a named branch'
fi
[[ "$output" == *'did not provide a branch named release-tag'* ]] || fail 'checkout did not explain the tag rejection'

printf 'Bootstrap checkout tests passed\n'
