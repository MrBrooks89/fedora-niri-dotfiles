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

mkdir bin cli-home
export HOME="$scratch/cli-home"
cat >bin/sudo <<'EOF'
#!/bin/bash
touch "$BOOTSTRAP_HOST_CHANGE"
exit 99
EOF
cat >bin/getent <<'EOF'
#!/bin/bash
if [[ $# -eq 2 && "$1" == passwd && "$2" == "$(id -un)" ]]; then
    printf '%s:x:%s:%s::%s:/bin/bash\n' "$2" "$(id -u)" "$(id -g)" "$HOME"
else
    exec /usr/bin/getent "$@"
fi
EOF
chmod +x bin/sudo bin/getent
export BOOTSTRAP_HOST_CHANGE="$scratch/host-change"
export PATH="$scratch/bin:$PATH"

git init -q -b main source
printf 'fixture config\n' >source/config
for path in webapps/fedora-web-app reminders/install.sh reminders/fedora-reminder \
    install-noctalia-greeter.sh configure-noctalia-greeter.sh; do
    install -D -m 755 /dev/null "source/$path"
done
for path in noctalia-greeter/greeter.toml noctalia-greeter/sync.toml \
    noctalia-greeter/noctalia-greeter.conf noctalia-greeter/password-hint-contrast.patch \
    chatgpt/chatgpt.desktop; do
    install -D -m 644 /dev/null "source/$path"
done
git -C source add .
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
source "$repo_dir/bootstrap/activate-dotfiles.sh"
DOTFILES_REPO=
DOTFILES_DIR="$repo_dir"
prepare_dotfiles_checkout
default_preview="$(bash "$bootstrap" --dry-run)"
[[ "$default_preview" == *"Destination: $repo_dir"* ]] || fail 'default preview selected another checkout'
[[ ! -e "$BOOTSTRAP_HOST_CHANGE" ]] || fail 'default preview advanced to host changes'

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

mkdir -- source/niri
printf 'include "noctalia.kdl"\n' >source/niri/config.kdl
git -C source add niri/config.kdl
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'Add a Niri configuration'
prepare_dotfiles_checkout
ln -s -- "$DOTFILES_DIR/niri" "$HOME/.config/niri"
printf '// live generated theme\n' >"$DOTFILES_DIR/niri/noctalia.kdl"
previous_revision="$(git -C "$DOTFILES_DIR" rev-parse HEAD)"
niri() {
    [[ $# -eq 3 && "$1" == validate && "$2" == -c && "$3" != "$DOTFILES_DIR/niri/config.kdl" ]] ||
        fail 'validation did not use an isolated candidate'
    [[ "$(cat -- "${3%/*}/noctalia.kdl")" == '// live generated theme' ]] || fail 'validation lost the live theme'
    if grep -q '^invalid-niri-setting$' "$3"; then
        printf 'fixture Niri validator rejected invalid-niri-setting\n' >&2
        return 1
    fi
}
printf 'invalid-niri-setting\n' >>source/niri/config.kdl
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qam 'Break Niri configuration'
if output="$(prepare_dotfiles_checkout 2>&1)"; then
    fail 'reuse applied an invalid update to active Niri configuration'
fi
[[ "$output" == *'fixture Niri validator rejected invalid-niri-setting'* ]] || fail 'invalid Niri update was not validated'
[[ "$(git -C "$DOTFILES_DIR" rev-parse HEAD)" == "$previous_revision" ]] || fail 'invalid Niri update advanced the checkout'
[[ "$(cat "$HOME/.config/niri/config.kdl")" == 'include "noctalia.kdl"' ]] || fail 'invalid Niri update changed active files'

printf 'include "noctalia.kdl"\n// updated Niri configuration\n' >source/niri/config.kdl
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qam 'Repair Niri configuration'
prepare_dotfiles_checkout
grep -q '^// updated Niri configuration$' "$HOME/.config/niri/config.kdl" || fail 'valid Niri update was not applied'
[[ "$(cat "$HOME/.config/niri/noctalia.kdl")" == '// live generated theme' ]] || fail 'update changed the live theme'

git -C "$DOTFILES_DIR" branch selected
git -C source switch -q -c selected
printf '// selected branch\n' >>source/niri/config.kdl
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qam 'Update selected branch'
DOTFILES_BRANCH=selected
prepare_dotfiles_checkout
[[ "$(git -C "$DOTFILES_DIR" symbolic-ref --short HEAD)" == selected ]] || fail 'active checkout did not switch to the selected branch'
grep -q '^// selected branch$' "$HOME/.config/niri/config.kdl" || fail 'active checkout switched to an old branch revision'
DOTFILES_BRANCH=main
prepare_dotfiles_checkout
git -C source switch -q main
unset -f niri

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

git -C source rm -q reminders/install.sh
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'Remove required input'
DOTFILES_REPO=./source
DOTFILES_BRANCH=main
EXTERNAL_DOTFILES_DIR=missing-input
REUSE_DOTFILES_CHECKOUT=0
resolve_dotfiles_checkout
if output="$(prepare_dotfiles_checkout 2>&1)"; then
    fail 'bootstrap accepted a checkout missing the reminder installer'
fi
[[ "$output" == *'Required dotfiles input'*'reminders/install.sh'* ]] || fail 'missing input did not identify the required file'
if [[ -r /etc/fedora-release && "$(rpm -E %fedora)" == 44 ]]; then
    if output="$(HOME="$install_home" bash "$bootstrap" --dotfiles-repo ./source \
        --dotfiles-dir missing-input --dotfiles-branch main 2>&1)"; then
        fail 'bootstrap continued after checkout preparation failed'
    fi
    [[ "$output" == *'Required dotfiles input'*'reminders/install.sh'* ]] || fail 'bootstrap did not report the missing input'
fi
[[ ! -e "$BOOTSTRAP_HOST_CHANGE" ]] || fail 'missing input advanced to host changes'
[[ -z "$(find "$install_home" -mindepth 1 -print -quit)" ]] || fail 'bootstrap modified the fixture home'

git clone -q ./source lightweight-reuse
git -C source rm -q webapps/fedora-web-app reminders/fedora-reminder chatgpt/chatgpt.desktop
git -C source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'Remove skipped applications'
LIGHTWEIGHT=1
EXTERNAL_DOTFILES_DIR=lightweight-reuse
resolve_dotfiles_checkout
(
    export HOME="$scratch/lightweight-reuse-home"
    mkdir -p "$HOME/.config" "$HOME/.local/bin" "$HOME/.local/share/applications"
    before="$(git -C "$DOTFILES_DIR" rev-parse HEAD)"
    for launcher in webapps/fedora-web-app reminders/fedora-reminder chatgpt/chatgpt.desktop; do
        case "$launcher" in
            webapps/*)
                ln -s "$DOTFILES_DIR/niri" "$HOME/.config/niri"
                link="$HOME/.local/bin/${launcher##*/}"
                ;;
            reminders/*)
                rm -- "$HOME/.config/niri"
                link="$HOME/.local/bin/${launcher##*/}"
                ;;
            chatgpt/*) link="$HOME/.local/share/applications/${launcher##*/}" ;;
        esac
        ln -s "$DOTFILES_DIR/$launcher" "$link"
        if output="$(prepare_dotfiles_checkout 2>&1)"; then
            fail "lightweight update broke the installed launcher $launcher"
        fi
        [[ "$output" == *'would break an installed launcher'*"$launcher"* ]] ||
            fail "lightweight update did not explain the risk to $launcher"
        [[ -f "$link" && "$(git -C "$DOTFILES_DIR" rev-parse HEAD)" == "$before" ]] ||
            fail "lightweight rejection changed the installed launcher or checkout"
        rm -- "$link"
    done
    prepare_dotfiles_checkout
    [[ "$(git -C "$DOTFILES_DIR" rev-parse HEAD)" != "$before" ]] ||
        fail 'lightweight update rejected absent launchers after their links were removed'
)
EXTERNAL_DOTFILES_DIR=lightweight-checkout
REUSE_DOTFILES_CHECKOUT=0
resolve_dotfiles_checkout
prepare_dotfiles_checkout
rm -- "$DOTFILES_DIR/configure-noctalia-greeter.sh"
if output="$(validate_dotfiles_inputs 2>&1)"; then
    fail 'lightweight profile accepted a checkout missing a greeter input'
fi
[[ "$output" == *'Required dotfiles input'*'configure-noctalia-greeter.sh'* ]] ||
    fail 'lightweight profile did not identify the missing greeter input'

printf 'Bootstrap checkout tests passed\n'
