#!/usr/bin/env bash
set -euo pipefail

test_root="$(mktemp -d)"
trap 'rm -rf -- "$test_root"' EXIT
export HOME="$test_root/home"
export TMPDIR="$test_root/downloads"
mkdir -p "$HOME" "$TMPDIR" "$test_root/fixtures" "$test_root/bin" "$test_root/icons"
export PATH="$test_root/bin:$PATH"

source "$(dirname "${BASH_SOURCE[0]}")/../download-installers.sh"

mode=''
events="$test_root/events"
output="$test_root/output"
fixtures="$test_root/fixtures"
theme='BreezeX-RosePine-Linux'
icons="$test_root/icons"
asset='CodexBarCLI-v1-linux-x86_64.tar.gz'

fail() {
    echo "FAIL: $*" >&2
    cat "$output" >&2
    exit 1
}

assert_clean() {
    [[ -z "$(find "$TMPDIR" -mindepth 1 -print -quit)" ]] || fail "download workspace leaked"
    [[ -z "$(find "$icons" -name '.rose-pine-*' -print -quit)" ]] || fail "cursor stage leaked"
}

expect_failure() {
    if "$@" >"$output" 2>&1; then
        fail "expected failure from $*"
    fi
    assert_clean
}

uname() { printf 'x86_64\n'; }

curl() {
    local url='' dest='' arg options="$*"
    while (( $# > 0 )); do
        arg="$1"
        shift
        case "$arg" in
            -o) dest="$1"; shift ;;
            https://*) url="$arg" ;;
        esac
    done
    case "$url" in
        https://api.github.com/repos/steipete/CodexBar/releases/latest)
            printf '{"tag_name":"v1","assets":[{"name":"%s","browser_download_url":"https://fixture/codexbar"},{"name":"%s.sha256","browser_download_url":"https://fixture/checksum"}]}\n' "$asset" "$asset"
            ;;
        https://fixture/codexbar)
            if [[ "$mode" == download-fail ]]; then
                printf partial >"$dest"
                return 22
            fi
            cp "$fixtures/$asset" "$dest"
            ;;
        https://fixture/checksum)
            if [[ "$mode" == bad-checksum ]]; then
                printf 'not a checksum\n' >"$dest"
            else
                sha256sum "$fixtures/$asset" | sed "s|$fixtures/||" >"$dest"
            fi
            ;;
        */protonup-rs-linux-amd64.tar.gz|*/JetBrainsMono.tar.xz)
            printf 'broken archive' >"$dest"
            [[ "$mode" != download-fail ]]
            ;;
        */teams-for-linux.asc)
            printf 'partial signing key' >"$dest"
            return 22
            ;;
        */BreezeX-RosePine-Linux.tar.xz)
            echo cursor-fetch >>"$events"
            case "$mode" in
                extraction-fail) printf 'broken archive' >"$dest" ;;
                unexpected-theme) cp "$fixtures/unexpected.tar.xz" "$dest" ;;
                *) cp "$fixtures/cursor.tar.xz" "$dest" ;;
            esac
            ;;
        https://get.containerlab.dev)
            [[ "$options" == *-f* ]] || return 99
            case "$mode" in
                transport-fail) return 56 ;;
                http-fail)
                    printf '%s\n' 'echo executed >>"$FIXTURE_EVENTS"' >"$dest"
                    return 22
                    ;;
                empty) : >"$dest" ;;
                *)
                    printf '%s\n' 'echo executed >>"$FIXTURE_EVENTS"' >"$dest"
                    ;;
            esac
            ;;
        *) fail "unexpected network URL $url" ;;
    esac
}

sudo() {
    case "$1" in
        bash|mkdir) command "$@" ;;
        *) fail "unexpected privileged command $*" ;;
    esac
}

getent() { [[ "$*" == 'group docker' ]]; }
ensure_install_user_group() { printf 'group %s\n' "$1" >>"$events"; }
export FIXTURE_EVENTS="$events"

mode=download-fail
expect_failure install_protonup_rs
expect_failure install_codexbar
expect_failure install_teams_for_linux
mode=extraction-fail
expect_failure install_protonup_rs
expect_failure install_nerd_font
printf 'invalid gzip' >"$fixtures/$asset"
expect_failure install_codexbar
mode=bad-checksum
expect_failure install_codexbar
[[ ! -e "$HOME/.local/bin/codexbar" ]] || fail "failed CodexBar was published"

mkdir -p "$fixtures/$theme/cursors" "$fixtures/unexpected"
printf 'fixture cursor\n' >"$fixtures/$theme/cursors/left_ptr"
tar -cJf "$fixtures/cursor.tar.xz" -C "$fixtures" "$theme"
tar -cJf "$fixtures/unexpected.tar.xz" -C "$fixtures" unexpected
mode=extraction-fail
expect_failure install_rose_pine_cursor "$icons"
[[ ! -e "$icons/$theme" ]] || fail "failed extraction published a theme"
mode=unexpected-theme
expect_failure install_rose_pine_cursor "$icons"
grep -q 'missing the expected theme' "$output" || fail "missing theme diagnostic"
[[ ! -e "$icons/$theme" ]] || fail "unexpected archive published a theme"
mode=success
install_rose_pine_cursor "$icons" >"$output"
cmp "$fixtures/$theme/cursors/left_ptr" "$icons/$theme/cursors/left_ptr"
assert_clean
printf 'preserve installed cursor\n' >"$icons/$theme/cursors/left_ptr"
mode=extraction-fail
install_rose_pine_cursor "$icons" >"$output"
grep -q 'already installed' "$output"
grep -q 'preserve installed cursor' "$icons/$theme/cursors/left_ptr"
[[ "$(wc -l <"$events")" -eq 3 ]] || fail "existing theme triggered a download"

# Recover a legacy partial theme left by direct extraction in older bootstrap.
mv "$icons/$theme/cursors/left_ptr" "$icons/$theme/legacy-file"
mode=extraction-fail
expect_failure install_rose_pine_cursor "$icons"
[[ -s "$icons/$theme/legacy-file" ]] || fail "failed repair removed the previous theme"
mode=success
install_rose_pine_cursor "$icons" >"$output"
cmp "$fixtures/$theme/cursors/left_ptr" "$icons/$theme/cursors/left_ptr"
assert_clean

: >"$events"
mode=transport-fail
expect_failure install_containerlab
grep -q 'Could not download' "$output" || fail "missing transport failure diagnostic"
mode=http-fail
expect_failure install_containerlab
grep -q 'Could not download' "$output" || fail "missing HTTP failure diagnostic"
mode=empty
expect_failure install_containerlab
grep -q 'download was empty' "$output" || fail "missing empty response diagnostic"
[[ ! -s "$events" ]] || fail "failed or empty fetch executed installer or changed groups"
mode=success
install_containerlab >"$output"
diff -u <(printf 'executed\ngroup clab_admins\ngroup docker\n') "$events"
assert_clean

echo 'Download installer fixtures passed.'
