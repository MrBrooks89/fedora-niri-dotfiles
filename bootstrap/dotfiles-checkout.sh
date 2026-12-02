#!/usr/bin/env bash

# Resolve local Git paths in the directory where Git would interpret them.
dotfiles_source_path() {
    local directory="$1" source="$2"
    case "$source" in
        /*) realpath -m -- "$source" ;;
        ./*|../*) realpath -m -- "$directory/$source" ;;
        *:*) printf '%s\n' "$source" ;;
        *) realpath -m -- "$directory/$source" ;;
    esac
}

verify_dotfiles_origin() {
    local checkout origin requested_source
    if ! command -v git >/dev/null; then
        printf 'ERROR: Git is required to verify an existing dotfiles checkout.\n' >&2
        return 1
    fi
    if ! checkout="$(git -C "$DOTFILES_DIR" rev-parse --show-toplevel 2>/dev/null)" ||
        [[ "$checkout" != "$DOTFILES_DIR" ]]; then
        printf 'ERROR: Dotfiles destination is not a Git checkout root: %s\n' "$DOTFILES_DIR" >&2
        return 1
    fi
    if ! origin="$(git -C "$DOTFILES_DIR" remote get-url origin 2>/dev/null)" ||
        ! origin="$(dotfiles_source_path "$DOTFILES_DIR" "$origin")" ||
        ! requested_source="$(git ls-remote --get-url -- "$DOTFILES_REPO")" ||
        ! requested_source="$(dotfiles_source_path "$PWD" "$requested_source")" ||
        [[ "$origin" != "$requested_source" ]]; then
        printf 'ERROR: Dotfiles checkout origin does not match --dotfiles-repo: %s\n' "$DOTFILES_DIR" >&2
        return 1
    fi
}

validate_dotfiles_branch() {
    if [[ "$DOTFILES_BRANCH" == -* ]] || ! git check-ref-format "refs/heads/$DOTFILES_BRANCH"; then
        printf 'ERROR: Invalid dotfiles branch: %s\n' "$DOTFILES_BRANCH" >&2
        return 1
    fi
}

resolve_dotfiles_checkout() {
    [[ -n "$DOTFILES_REPO" ]] || return 0

    DOTFILES_REPO="$(dotfiles_source_path "$PWD" "$DOTFILES_REPO")" || return
    DOTFILES_DIR="$(realpath -m -- "$EXTERNAL_DOTFILES_DIR")" || return
    if [[ -n "$DOTFILES_BRANCH" ]] && command -v git >/dev/null; then
        validate_dotfiles_branch || return
    fi
    [[ -e "$DOTFILES_DIR" ]] || return 0

    local head
    verify_dotfiles_origin || return
    if [[ -z "$DOTFILES_BRANCH" ]]; then
        if ! head="$(git -C "$DOTFILES_DIR" symbolic-ref --quiet HEAD)"; then
            printf 'ERROR: Dotfiles checkout is detached. Supply --dotfiles-branch.\n' >&2
            return 1
        fi
        DOTFILES_BRANCH="${head#refs/heads/}"
    fi
    REUSE_DOTFILES_CHECKOUT=1
}

report_dotfiles_checkout() {
    printf '  - Dotfiles source: %s\n' "${DOTFILES_REPO:-$DOTFILES_DIR}"
    printf '    Destination: %s\n' "$DOTFILES_DIR"
    if [[ -n "$DOTFILES_REPO" ]]; then
        printf '    Branch: %s\n' "${DOTFILES_BRANCH:-remote default}"
    fi
}

prepare_dotfiles_checkout() {
    if [[ -n "$DOTFILES_REPO" ]]; then
        if ! command -v git >/dev/null; then
            printf 'ERROR: Git is required before bootstrap when using --dotfiles-repo.\n' >&2
            return 1
        fi
        update_dotfiles_checkout || return
    fi
    validate_dotfiles_inputs
}

update_dotfiles_checkout() {
    if [[ "$REUSE_DOTFILES_CHECKOUT" -eq 1 ]]; then
        verify_dotfiles_origin || return
        git -C "$DOTFILES_DIR" fetch -- origin "refs/heads/$DOTFILES_BRANCH" || return
        local niri_active=0 link path
        local -a installed_inputs=()
        if [[ -L "$HOME/.config/niri" && -d "$HOME/.config/niri" &&
            "$(readlink -f -- "$HOME/.config/niri")" == "$DOTFILES_DIR/niri" ]]; then
            niri_active=1
        fi
        if (( ${LIGHTWEIGHT:-0} )); then
            for path in webapps/fedora-web-app reminders/fedora-reminder chatgpt/chatgpt.desktop; do
                case "$path" in
                    *.desktop) link="$HOME/.local/share/applications/${path##*/}" ;;
                    *) link="$HOME/.local/bin/${path##*/}" ;;
                esac
                if [[ -L "$link" && "$(readlink -m -- "$link")" == "$DOTFILES_DIR/$path" ]]; then
                    installed_inputs+=("$path")
                fi
            done
        fi
        if (( niri_active || ${#installed_inputs[@]} )); then
            update_active_dotfiles_checkout "$niri_active" "${installed_inputs[@]}"
            return
        fi
        if git -C "$DOTFILES_DIR" show-ref --verify --quiet "refs/heads/$DOTFILES_BRANCH"; then
            git -C "$DOTFILES_DIR" switch --no-guess -- "$DOTFILES_BRANCH" || return
            git -C "$DOTFILES_DIR" merge --ff-only FETCH_HEAD
        else
            git -C "$DOTFILES_DIR" switch -c "$DOTFILES_BRANCH" FETCH_HEAD
        fi
    else
        if [[ -z "$DOTFILES_BRANCH" ]]; then
            git clone -- "$DOTFILES_REPO" "$DOTFILES_DIR"
            return
        fi
        validate_dotfiles_branch || return
        # Cloning with --branch also accepts tags. Require a named branch.
        git clone --branch "$DOTFILES_BRANCH" -- "$DOTFILES_REPO" "$DOTFILES_DIR" || return
        if [[ "$(git -C "$DOTFILES_DIR" symbolic-ref --quiet HEAD)" != "refs/heads/$DOTFILES_BRANCH" ]]; then
            printf 'ERROR: Dotfiles source did not provide a branch named %s.\n' "$DOTFILES_BRANCH" >&2
            return 1
        fi
    fi
}

update_active_dotfiles_checkout() {
    local branch_ref="refs/heads/$DOTFILES_BRANCH" current_ref candidate
    current_ref="$(git -C "$DOTFILES_DIR" symbolic-ref --quiet HEAD)" || current_ref=
    candidate="$(git -C "$DOTFILES_DIR" rev-parse FETCH_HEAD)" || return

    if git -C "$DOTFILES_DIR" show-ref --verify --quiet "$branch_ref"; then
        if git -C "$DOTFILES_DIR" merge-base --is-ancestor "$candidate" "$branch_ref"; then
            candidate="$(git -C "$DOTFILES_DIR" rev-parse "$branch_ref")" || return
        elif ! git -C "$DOTFILES_DIR" merge-base --is-ancestor "$branch_ref" "$candidate"; then
            printf 'ERROR: Cannot fast-forward active dotfiles branch %s.\n' "$DOTFILES_BRANCH" >&2
            return 1
        fi
    fi

    validate_active_dotfiles_update "$candidate" "$@" || return
    if [[ "$current_ref" == "$branch_ref" ]]; then
        git -C "$DOTFILES_DIR" merge --ff-only "$candidate"
    elif git -C "$DOTFILES_DIR" show-ref --verify --quiet "$branch_ref"; then
        # Advance the inactive branch before switching to avoid exposing an unvalidated revision.
        git -C "$DOTFILES_DIR" fetch --no-tags --no-write-fetch-head . "$candidate:$branch_ref" || return
        git -C "$DOTFILES_DIR" switch --no-guess -- "$DOTFILES_BRANCH"
    else
        git -C "$DOTFILES_DIR" switch -c "$DOTFILES_BRANCH" "$candidate"
    fi
}

validate_active_dotfiles_update() (
    local candidate="$1" niri_active="$2" scratch path
    shift 2
    scratch="$(mktemp -d)" || return
    trap 'rm -rf -- "$scratch"' EXIT
    set -o pipefail

    git -C "$DOTFILES_DIR" archive "$candidate" | tar -xf - -C "$scratch" || return
    ( DOTFILES_DIR="$scratch"; validate_dotfiles_inputs ) || return
    for path in "$@"; do
        if [[ ! -f "$scratch/$path" || ! -r "$scratch/$path" || -L "$scratch/$path" ]] ||
            [[ "$path" != *.desktop && ! -x "$scratch/$path" ]]; then
            printf 'ERROR: Checkout update would break an installed launcher: %s\n' "$path" >&2
            return 1
        fi
    done

    if (( niri_active )) && ! git -C "$DOTFILES_DIR" diff --quiet HEAD "$candidate" -- niri; then
        # Apply the pending tracked changes to a copy of the actual config, including ignored theme files.
        mkdir -- "$scratch/live" || return
        cp -a -- "$DOTFILES_DIR/niri" "$scratch/live/niri" || return
        git -C "$DOTFILES_DIR" diff --binary --no-ext-diff --no-textconv HEAD "$candidate" -- niri |
            git -C "$scratch/live" apply --binary || return
        # An active link sees the Git update immediately. Validate exactly
        # what will be present then, including any generated theme already in use.
        echo "==> Validating candidate for the active Niri configuration"
        niri validate -c "$scratch/live/niri/config.kdl" || return
    fi
)

validate_dotfiles_inputs() {
    local path
    local -a executables=(install-noctalia-greeter.sh configure-noctalia-greeter.sh)
    if (( ! ${LIGHTWEIGHT:-0} )); then
        executables=(webapps/fedora-web-app reminders/install.sh reminders/fedora-reminder "${executables[@]}")
    fi
    for path in "${executables[@]}"; do
        if [[ ! -f "$DOTFILES_DIR/$path" || ! -x "$DOTFILES_DIR/$path" || -L "$DOTFILES_DIR/$path" ]]; then
            printf 'ERROR: Required dotfiles input is missing or not a regular executable: %s\n' "$DOTFILES_DIR/$path" >&2
            return 1
        fi
    done
    for path in noctalia-greeter/greeter.toml noctalia-greeter/sync.toml \
        noctalia-greeter/noctalia-greeter.conf noctalia-greeter/password-hint-contrast.patch; do
        if [[ ! -f "$DOTFILES_DIR/$path" || ! -r "$DOTFILES_DIR/$path" || -L "$DOTFILES_DIR/$path" ]]; then
            printf 'ERROR: Required dotfiles input is missing or not a readable regular file: %s\n' "$DOTFILES_DIR/$path" >&2
            return 1
        fi
    done
}

# Keep the journal and traps scoped to one activation.
dotfiles_transaction() (
    local lock_fd
    # Helpers share this journal. Each entry is a target, backup path, and phase.
    local -a journal=() created_dirs=()
    # Lock the home directory itself, so failed validation leaves no lockfile.
    exec {lock_fd}<"$HOME" || return
    if ! flock -n "$lock_fd"; then
        printf 'ERROR: Could not acquire dotfiles activation lock for %s.\n' "$HOME" >&2
        return 1
    fi
    trap 'rollback_dotfiles "$?"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    "$@"
)

rollback_dotfiles() {
    local status="$1" index target backup
    (( status != 0 )) || return 0
    trap '' INT TERM
    printf 'ERROR: Dotfiles activation failed; restoring previous targets.\n' >&2
    for ((index = ${#journal[@]} - 3; index >= 0; index -= 3)); do
        target="${journal[index]}"
        backup="${journal[index + 1]}"
        if [[ -n "$backup" ]]; then
            [[ -e "$backup" || -L "$backup" ]] || continue
            # A failed cross-filesystem move can leave a copy and the original.
            if [[ "${journal[index + 2]}" == pending && ( -e "$target" || -L "$target" ) ]]; then
                printf 'ERROR: Preserving %s and its backup at %s\n' "$target" "$backup" >&2
                continue
            fi
        fi
        if ! rm -f -- "$target"; then
            printf 'ERROR: Could not remove failed activation target: %s\n' "$target" >&2
        elif [[ -n "$backup" ]] && ! mv -T -- "$backup" "$target"; then
            printf 'ERROR: Could not restore %s; backup remains at %s\n' "$target" "$backup" >&2
        fi
    done
    for ((index = ${#created_dirs[@]} - 1; index >= 0; index--)); do
        # Keep any directories that still contain a backup or other files.
        rmdir -- "${created_dirs[index]}" 2>/dev/null || true
    done
    return "$status"
}

make_dotfiles_directory() {
    local directory="$1"
    [[ -d "$directory" ]] && return 0
    make_dotfiles_directory "$(dirname -- "$directory")" || return
    mkdir -- "$directory" || return
    created_dirs+=("$directory")
}

backup_dotfiles_target() {
    local target="$1" backup="" backup_parent relative
    make_dotfiles_directory "$(dirname -- "$target")" || return
    if [[ -e "$target" || -L "$target" ]]; then
        relative="${target#$HOME/}"
        backup="$BACKUP_DIR/$relative"
        backup_parent="$(dirname -- "$backup")"
        make_dotfiles_directory "$backup_parent" || return
        if [[ -e "$backup" || -L "$backup" ]]; then
            backup_parent="$(mktemp -d -- "$backup_parent/.activation-XXXXXX")" || return
            created_dirs+=("$backup_parent")
            backup="$backup_parent/${target##*/}"
        fi
    fi

    journal+=("$target" "$backup" pending)
    if [[ -n "$backup" ]]; then
        mv -T -- "$target" "$backup" || return
        echo "    backed up: $target -> $backup"
    fi
    journal[${#journal[@]}-1]=ready
}

backup_and_link() {
    local source="$1"
    local target="$2"

    [[ -e "$source" || -L "$source" ]] || return 0

    if [[ -L "$target" ]]; then
        local current desired
        current="$(readlink -f "$target" 2>/dev/null || true)"
        desired="$(readlink -f "$source" 2>/dev/null || true)"

        if [[ "$current" == "$desired" ]]; then
            echo "    already linked: $target"
            return 0
        fi
    fi

    backup_dotfiles_target "$target" || return
    ln -sT -- "$source" "$target" || return
    echo "    linked: $target -> $source"
}
