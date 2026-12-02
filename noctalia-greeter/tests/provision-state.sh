#!/usr/bin/env bash
set -euo pipefail

# Run from Fedora with the pinned greeter installed. Production paths are
# scratch mounts inside a user namespace and the rest of the host is read-only.
readonly setup=/usr/local/share/noctalia-greeter/setup_greeter_system.sh
readonly state=/var/lib/noctalia-greeter

if [[ ${1:-} != --isolated ]]; then
    [[ $# == 0 ]] || exit 2
    repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
    [[ -x "$setup" ]] || { echo "Pinned Noctalia Greeter setup is required." >&2; exit 2; }
    for scenario in clean upgrade repeat incomplete; do
        unshare --map-auto --map-root-user --fork bwrap --unshare-pid --die-with-parent \
            --ro-bind / / --dev /dev --tmpfs /dev/shm --proc /proc --tmpfs /run --tmpfs /tmp \
            --ro-bind "$repo" /tmp/repo \
            --tmpfs "$state" --tmpfs /etc/greetd --tmpfs /etc/tmpfiles.d \
            --tmpfs /etc/systemd/system --tmpfs /etc/pam.d \
            -- bash /tmp/repo/noctalia-greeter/tests/provision-state.sh --isolated "$scenario"
    done
    exit
fi

[[ "$EUID" == 0 && ",$(findmnt -n -o OPTIONS --mountpoint /)," == *,ro,* ]] || exit 2
for path in "$state" /etc/greetd /etc/tmpfiles.d /etc/systemd/system /etc/pam.d /dev/shm /tmp; do
    [[ "$(findmnt -n -o FSTYPE --mountpoint "$path" | sort -u)" == tmpfs ]] || exit 2
done

# PAM session modules for a real login cannot run in a user namespace.
printf '%s\n' 'auth sufficient pam_rootok.so' 'account sufficient pam_permit.so' \
    'session required pam_permit.so' > /etc/pam.d/runuser

provision() {
    bash /tmp/repo/configure-noctalia-greeter.sh "$1" root > /tmp/provision.log 2>&1 || {
        cat /tmp/provision.log >&2
        return 1
    }
}

case "$2" in
    clean)
        provision "$setup"
        grep -Fq 'label = "Restart"' "$state/sync.toml"
        grep -Fq 'label = "Shut down"' "$state/sync.toml"
        ;;
    upgrade)
        printf '[session]\nlast = "Niri"\n' > "$state/state.toml"
        provision "$setup"
        grep -Fq 'last = "Niri"' "$state/sync.toml"
        ;;
    repeat)
        provision "$setup"
        runuser -u greetd -- sh -c 'printf "\n# preserved state\n" >> "$1"' -- "$state/sync.toml"
        cp "$state/sync.toml" /tmp/before.toml
        chown root:root "$state/sync.toml"
        chmod 0600 "$state/sync.toml"
        provision "$setup"
        cmp /tmp/before.toml "$state/sync.toml"
        chmod 1777 /dev/shm
        install -d -m 0700 -o greetd -g greetd /tmp/greeter-runtime
        runuser -u greetd -- env -u WAYLAND_DISPLAY -u DISPLAY \
            XDG_RUNTIME_DIR=/tmp/greeter-runtime GREETD_SOCK=/tmp/unused-greetd.sock \
            NOCTALIA_GREETER_STATE_DIR="$state" NOCTALIA_GREETER_LOG=stderr \
            WLR_BACKENDS=headless WLR_RENDERER=pixman \
            timeout 12s noctalia-greeter-compositor -- --session Niri --user root \
            >/tmp/preview.log 2>&1 &
        preview_pid=$!
        for ((attempt = 0; attempt < 50; ++attempt)); do
            grep -Fq 'presented first frame' /tmp/preview.log && break
            kill -0 "$preview_pid" 2>/dev/null || break
            sleep 0.2
        done
        if ! grep -Fq 'presented first frame' /tmp/preview.log; then
            cat /tmp/preview.log >&2
            exit 1
        fi
        kill "$preview_pid" 2>/dev/null || true
        ;;
    incomplete)
        printf '[session]\nlast = "Niri"\n' > "$state/state.toml"
        if provision /usr/bin/true; then
            echo 'Provisioning reported success without migrated sync.toml.' >&2
            exit 1
        fi
        grep -Fq 'error: upstream setup did not provision greeter sync state' /tmp/provision.log
        exit
        ;;
    *) exit 2 ;;
esac

runuser -u greetd -- test -w "$state"
runuser -u greetd -- test -w "$state/sync.toml"
printf 'PASS %s\n' "$2"
