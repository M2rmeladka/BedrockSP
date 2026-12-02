#!/bin/sh
# stratpick uninstaller
# Run as root. Removes all installed files.

set -eu

PREFIX=${PREFIX:-/usr/local}
BINDIR=$PREFIX/bin
SHAREDIR=$PREFIX/share/stratpick
SYSTEMD_DIR=/etc/systemd/system
GETTY_DROPIN=$SYSTEMD_DIR/getty@tty1.service.d
DRY_RUN=0

usage() {
    cat <<EOF
Usage: $0 [options]

Options:
  --prefix PATH     Install prefix (default: /usr/local)
  --dry-run         Show what would be done
  -h, --help        Show this help
EOF
}

log() { printf '  %s\n' "$*"; }
run() {
    if [ "$DRY_RUN" = 1 ]; then
        log "DRY-RUN: $*"
    else
        log "$*"
        "$@"
    fi
}

while [ $# -gt 0 ]; do
    case "$1" in
        --prefix) PREFIX=$2; BINDIR=$PREFIX/bin; SHAREDIR=$PREFIX/share/stratpick; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1"; usage; exit 1 ;;
    esac
done

if [ "$(id -u)" != 0 ]; then
    echo "ERROR: Must be run as root" >&2
    exit 1
fi

log "Removing stratpick from $PREFIX"

# Ask for confirmation unless --dry-run is used
if [ "$DRY_RUN" = 0 ]; then
    printf 'This will remove:\n'
    printf '  - %s/stratpick\n' "$BINDIR"
    printf '  - %s' "$SHAREDIR"
    if [ -f "$GETTY_DROPIN/autologin.conf" ]; then
        printf '  - %s' "$GETTY_DROPIN/autologin.conf"
    fi
    printf '  - systemd services/timers: bedrock-nvidia-compat.*\n'
    printf '\nProceed? [y/N] ' >&2
    read -r yn <&2
    case "$yn" in
        y|Y) : ;;
        *) log "Aborted by user"; exit 0 ;;
    esac
fi

# Stop and disable services first
if [ "$DRY_RUN" = 0 ]; then
    systemctl disable --now bedrock-nvidia-compat.timer 2>/dev/null || true
    systemctl disable --now bedrock-nvidia-compat.service 2>/dev/null || true
    systemctl daemon-reload 2>/dev/null || true
else
    log "DRY-RUN: systemctl disable --now bedrock-nvidia-compat.timer bedrock-nvidia-compat.service"
    log "DRY-RUN: systemctl daemon-reload"
fi

# Remove files
run rm -f "$BINDIR/stratpick"
run rm -rf "$SHAREDIR"
run rm -f "$GETTY_DROPIN/autologin.conf"
run rmdir "$GETTY_DROPIN" 2>/dev/null || true
run rm -f "$SYSTEMD_DIR/bedrock-nvidia-compat.service"
run rm -f "$SYSTEMD_DIR/bedrock-nvidia-compat.timer"
run rm -f "$SYSTEMD_DIR/multi-user.target.wants/bedrock-nvidia-compat.service"
run rm -f "$SYSTEMD_DIR/timers.target.wants/bedrock-nvidia-compat.timer"

# Remove NVIDIA compat farm
# Check both possible locations and remove empty directories
# Only remove if they exist and are empty (don't touch user data)
if [ "$DRY_RUN" = 0 ]; then
    # Bedrock-specific path
    if [ -d /bedrock/share/session-picker/nvidia-compat ]; then
        if [ -z "$(ls -A /bedrock/share/session-picker/nvidia-compat 2>/dev/null)" ]; then
            rmdir /bedrock/share/session-picker/nvidia-compat 2>/dev/null || true
            log "Removed Bedrock nvidia-compat farm"
        fi
    fi
    # Prefix path
    if [ -d "$SHAREDIR/nvidia-compat" ]; then
        # Only remove if it's empty and was created by this installer
        # (check for our marker file or the conf file)
        if [ -f "$SHAREDIR/nvidia-compat/nvidia-compat.conf" ]; then
            if [ -z "$(ls -A "$SHAREDIR/nvidia-compat" 2>/dev/null)" ]; then
                rmdir "$SHAREDIR/nvidia-compat" 2>/dev/null || true
                log "Removed prefix nvidia-compat farm"
            fi
        fi
    fi
else
    log "DRY-RUN: (would remove empty nvidia-compat farm if applicable)"
fi

log "Uninstall complete."
log "Note: User session logs in ~/.local/state/stratpick/ were NOT removed."
# ldconfig is typically run by the system, not by uninstall scripts
# If needed, run: sudo ldconfig