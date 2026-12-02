#!/usr/bin/env bash
set -euo pipefail

# The login account comes from the installer and the session is set here.
# The tracked greeter template owns appearance and other static settings.
validate_login_user() {
    [[ "$1" =~ ^[a-z_][a-z0-9_-]*$ ]] || {
        echo "error: invalid login user: $1" >&2
        return 2
    }
}

stage_login_configs() {
    local login_user="$1" template="$2" destination="$3"
    local session="Niri"
    cat -- "$template" > "$destination/greeter.toml"
    cat >> "$destination/greeter.toml" <<GREETER_CONFIG

[session]
default = "$session"

[user]
default = "$login_user"
GREETER_CONFIG
    cat > "$destination/greetd.toml" <<GREETD_CONFIG
[terminal]
vt = 1

[default_session]
command = "/usr/local/bin/noctalia-greeter-session -- --session $session --user $login_user"
user = "greetd"
GREETD_CONFIG
}

if [[ ${1:-} == --stage-login ]]; then
    if [[ $# -ne 4 ]]; then
        echo "Usage: $0 --stage-login LOGIN_USER GREETER_TEMPLATE STAGING_DIRECTORY" >&2
        exit 2
    fi
    validate_login_user "$2"
    stage_login_configs "$2" "$3" "$4"
    exit
fi

if [[ "$EUID" -ne 0 ]]; then
    echo "error: run as root (use sudo)." >&2
    exit 1
fi

if [[ $# -ne 2 || ! -x "$1" ]]; then
    echo "Usage: sudo $0 /path/to/setup_greeter_system.sh LOGIN_USER" >&2
    exit 2
fi

readonly OFFICIAL_SETUP="$1"
readonly LOGIN_USER="$2"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly TRACKED_CONFIG="$SCRIPT_DIR/noctalia-greeter/greeter.toml"
readonly TRACKED_SYNC_DEFAULTS="$SCRIPT_DIR/noctalia-greeter/sync.toml"
readonly TRACKED_TMPFILES="$SCRIPT_DIR/noctalia-greeter/noctalia-greeter.conf"
readonly TRACKED_USER_SESSIONS="$SCRIPT_DIR/noctalia-greeter/systemd-user-sessions.service"
readonly GREETD_USER="greetd"
readonly GREETER_STATE_DIR="/var/lib/noctalia-greeter"

validate_login_user "$LOGIN_USER"
getent passwd "$LOGIN_USER" >/dev/null || {
    echo "error: login user does not exist: $LOGIN_USER" >&2
    exit 2
}
getent passwd "$GREETD_USER" >/dev/null || {
    echo "error: greeter account does not exist: $GREETD_USER" >&2
    exit 2
}
command -v python3 >/dev/null || {
    echo "error: python3 is required to validate tracked greeter TOML." >&2
    exit 2
}
command -v runuser >/dev/null || {
    echo "error: runuser is required to install initial greeter state safely." >&2
    exit 2
}

# Bind validation and every later read to one root-owned snapshot. The source
# checkout may be writable by the invoking account while this script runs as
# root, so never validate a tracked pathname and then reopen it for installation.
snapshot_dir="$(mktemp -d)"
trap 'rm -rf -- "$snapshot_dir"' EXIT
chmod 0755 "$snapshot_dir"
python3 - \
    "$TRACKED_CONFIG" "$snapshot_dir/greeter-template.toml" \
    "$TRACKED_SYNC_DEFAULTS" "$snapshot_dir/sync.toml" \
    "$TRACKED_TMPFILES" "$snapshot_dir/noctalia-greeter.conf" \
    "$TRACKED_USER_SESSIONS" "$snapshot_dir/systemd-user-sessions.service" <<'PY'
import os
import stat
import sys

for source, destination in zip(sys.argv[1::2], sys.argv[2::2], strict=True):
    try:
        source_fd = os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError as error:
        raise SystemExit(f"error: cannot securely open tracked input {source}: {error}") from error

    try:
        if not stat.S_ISREG(os.fstat(source_fd).st_mode):
            raise SystemExit(f"error: tracked input is not a regular file: {source}")
        destination_fd = os.open(
            destination,
            os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
            0o600,
        )
        try:
            with os.fdopen(source_fd, "rb", closefd=False) as source_file:
                with os.fdopen(destination_fd, "wb", closefd=False) as destination_file:
                    destination_file.write(source_file.read())
            os.fchmod(destination_fd, 0o644)
        finally:
            os.close(destination_fd)
    finally:
        os.close(source_fd)
PY

readonly SNAPSHOT_CONFIG="$snapshot_dir/greeter.toml"
readonly SNAPSHOT_SYNC_DEFAULTS="$snapshot_dir/sync.toml"
readonly SNAPSHOT_TMPFILES="$snapshot_dir/noctalia-greeter.conf"
readonly SNAPSHOT_USER_SESSIONS="$snapshot_dir/systemd-user-sessions.service"

stage_login_configs "$LOGIN_USER" "$snapshot_dir/greeter-template.toml" "$snapshot_dir"

python3 - "$SNAPSHOT_CONFIG" "$SNAPSHOT_SYNC_DEFAULTS" "$SNAPSHOT_TMPFILES" "$SNAPSHOT_USER_SESSIONS" <<'PY'
import sys
import tomllib

with open(sys.argv[1], "rb") as config_file:
    config = tomllib.load(config_file)
with open(sys.argv[2], "rb") as sync_file:
    sync = tomllib.load(sync_file)

if not isinstance(config.get("user", {}).get("default"), str):
    raise SystemExit("error: greeter.toml must define user.default as a string")

actions = sync.get("session", {}).get("actions")
expected_actions = [
    {"action": "shutdown", "label": "Shut down", "glyph": "power"},
    {"action": "reboot", "label": "Restart", "glyph": "reload"},
]
if actions != expected_actions:
    raise SystemExit("error: sync.toml does not contain the expected power actions")

expected_tmpfiles = (
    "# Override the upstream /usr/local/lib rule, which assumes greeter:greeter.\n"
    "d /var/lib/noctalia-greeter 0750 greetd greetd -\n"
)
with open(sys.argv[3], encoding="utf-8") as tmpfiles_file:
    if tmpfiles_file.read() != expected_tmpfiles:
        raise SystemExit("error: unexpected noctalia-greeter tmpfiles directive")

# The systemd-user-sessions override must keep the vendor unit's ordering minus
# network.target, and must keep executing the vendor binary. Anything else means
# the tracked file drifted from the reviewed override.
with open(sys.argv[4], encoding="utf-8") as user_sessions_file:
    user_sessions_lines = user_sessions_file.read().splitlines()
expected_after = "After=remote-fs.target nss-user-lookup.target home.mount"
after_lines = [line for line in user_sessions_lines if line.startswith("After=")]
if after_lines != [expected_after]:
    raise SystemExit(
        "error: systemd-user-sessions override must order exactly "
        f"{expected_after} (network.target removed)"
    )
expected_exec_lines = [
    "ExecStart=/usr/lib/systemd/systemd-user-sessions start",
    "ExecStop=/usr/lib/systemd/systemd-user-sessions stop",
]
exec_lines = [
    line
    for line in user_sessions_lines
    if line.startswith(("ExecStart=", "ExecStop="))
]
if exec_lines != expected_exec_lines:
    raise SystemExit(
        "error: systemd-user-sessions override must execute "
        "/usr/lib/systemd/systemd-user-sessions start and stop"
    )
PY

# /var/lib is root-owned, so reject a replaced state-directory entry before
# reading anything beneath it or invoking upstream's privileged setup.
if [[ -e "$GREETER_STATE_DIR" || -L "$GREETER_STATE_DIR" ]]; then
    [[ -d "$GREETER_STATE_DIR" && ! -L "$GREETER_STATE_DIR" ]] || {
        echo "error: greeter state path is not a regular directory: $GREETER_STATE_DIR" >&2
        exit 1
    }
fi

# Reconcile state left by an earlier upstream setup.  The greeter writes its
# sync state as greetd, so merely installing the tmpfiles rule is not enough
# for an already-existing directory or sync file.
install -d -m 0750 -o "$GREETD_USER" -g "$GREETD_USER" "$GREETER_STATE_DIR"
if [[ -e "$GREETER_STATE_DIR/sync.toml" || -L "$GREETER_STATE_DIR/sync.toml" ]]; then
    [[ -f "$GREETER_STATE_DIR/sync.toml" && ! -L "$GREETER_STATE_DIR/sync.toml" ]] || {
        echo "error: greeter sync state is not a regular file: $GREETER_STATE_DIR/sync.toml" >&2
        exit 1
    }
    chown --no-dereference "$GREETD_USER:$GREETD_USER" "$GREETER_STATE_DIR/sync.toml"
    chmod --no-dereference 0640 "$GREETER_STATE_DIR/sync.toml"
fi

# Upstream migrates state.toml and runtime greeter.toml keys, and preserves an
# existing regular sync.toml. Identify a truly clean install before setup so its
# seed can be created exclusively without displacing existing or legacy state.
seed_initial_sync=true
for state_file in sync.toml state.toml appearance.json greeter.toml; do
    if [[ -e "$GREETER_STATE_DIR/$state_file" || -L "$GREETER_STATE_DIR/$state_file" ]]; then
        seed_initial_sync=false
        break
    fi
done
install -d -m 0755 /etc/tmpfiles.d
install -m 0644 "$SNAPSHOT_TMPFILES" /etc/tmpfiles.d/noctalia-greeter.conf

# Stage the full systemd-user-sessions override (vendor unit minus the
# network.target wait) for the next boot. Files only: no daemon-reload or
# service restart is issued from inside the graphical session.
install -d -m 0755 /etc/systemd/system
install -m 0644 "$SNAPSHOT_USER_SESSIONS" /etc/systemd/system/systemd-user-sessions.service

if [[ "$seed_initial_sync" == true ]]; then
    if runuser -u "$GREETD_USER" -- python3 -c '
import errno
import os
import secrets
import sys

source, destination = sys.argv[1:]
state_directory, destination_name = os.path.split(destination)
directory_fd = os.open(state_directory, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
temporary_name = None
try:
    for _ in range(128):
        candidate = f".{destination_name}.seed-{os.getpid()}-{secrets.token_hex(8)}"
        try:
            temporary_fd = os.open(
                candidate,
                os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                0o640,
                dir_fd=directory_fd,
            )
            temporary_name = candidate
            break
        except FileExistsError:
            continue
    else:
        raise RuntimeError("could not allocate a unique greeter seed file")

    with os.fdopen(temporary_fd, "wb") as temporary_file, open(source, "rb") as source_file:
        temporary_file.write(source_file.read())
        temporary_file.flush()
        os.fsync(temporary_file.fileno())

    try:
        os.link(
            temporary_name,
            destination_name,
            src_dir_fd=directory_fd,
            dst_dir_fd=directory_fd,
            follow_symlinks=False,
        )
    except FileExistsError:
        raise SystemExit(errno.EEXIST)
    os.fsync(directory_fd)
finally:
    if temporary_name is not None:
        try:
            os.unlink(temporary_name, dir_fd=directory_fd)
        except FileNotFoundError:
            pass
    os.close(directory_fd)
' "$SNAPSHOT_SYNC_DEFAULTS" "$GREETER_STATE_DIR/sync.toml"; then
        :
    else
        seed_status=$?
        if [[ "$seed_status" -ne 17 ]]; then
            echo "error: failed to create initial greeter sync state." >&2
            exit "$seed_status"
        fi
    fi
fi

GREETER_USER="$GREETD_USER" "$OFFICIAL_SETUP"

# The upstream setup may recreate or retouch the state path after the preflight
# reconciliation above. Reassert ownership after setup so the greeter can
# persist its last-used session and display state.
if [[ -e "$GREETER_STATE_DIR" || -L "$GREETER_STATE_DIR" ]]; then
    [[ -d "$GREETER_STATE_DIR" && ! -L "$GREETER_STATE_DIR" ]] || {
        echo "error: greeter state path is not a regular directory: $GREETER_STATE_DIR" >&2
        exit 1
    }
fi
install -d -m 0750 -o "$GREETD_USER" -g "$GREETD_USER" "$GREETER_STATE_DIR"
if [[ -e "$GREETER_STATE_DIR/sync.toml" || -L "$GREETER_STATE_DIR/sync.toml" ]]; then
    [[ -f "$GREETER_STATE_DIR/sync.toml" && ! -L "$GREETER_STATE_DIR/sync.toml" ]] || {
        echo "error: greeter sync state is not a regular file: $GREETER_STATE_DIR/sync.toml" >&2
        exit 1
    }
    chown --no-dereference "$GREETD_USER:$GREETD_USER" "$GREETER_STATE_DIR/sync.toml"
    chmod --no-dereference 0640 "$GREETER_STATE_DIR/sync.toml"
fi

chmod 0644 "$SNAPSHOT_CONFIG"
runuser -u "$GREETD_USER" -- \
    install -m 0640 "$SNAPSHOT_CONFIG" "$GREETER_STATE_DIR/greeter.toml"

cp -a /etc/greetd/config.toml /etc/greetd/config.toml.bak 2>/dev/null || true
install -m 0644 "$snapshot_dir/greetd.toml" /etc/greetd/config.toml

echo "Noctalia Greeter system configuration staged. GDM and greetd service state is unchanged."
echo "The systemd-user-sessions override in /etc/systemd/system takes effect on the next boot."
echo "Re-diff noctalia-greeter/systemd-user-sessions.service against the vendor unit on major systemd updates."
