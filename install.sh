#!/bin/sh
# stratpick installer
# Run as root. Installs the picker, optional Bedrock adapter, and optional NVIDIA compat.

set -eu

PREFIX=${PREFIX:-/usr/local}
BINDIR=$PREFIX/bin
SHAREDIR=$PREFIX/share/stratpick
SYSTEMD_DIR=/etc/systemd/system
GETTY_DROPIN=$SYSTEMD_DIR/getty@tty1.service.d
USERNAME=""
INSTALL_BEDROCK=0
INSTALL_NVIDIA=0
DRY_RUN=0

usage() {
    cat <<EOF
Usage: $0 [options]

Options:
  --user NAME       Enable tty1 autologin for USER (required for picker to start)
  --bedrock         Install Bedrock adapter (strata discovery, NVIDIA env)
  --nvidia          Install NVIDIA compat service/timer (requires --bedrock)
  --prefix PATH     Install prefix (default: /usr/local)
  --dry-run         Show what would be done
  -h, --help        Show this help

Examples:
  # Generic install (no Bedrock, no autologin)
  sudo $0

  # Bedrock single-user laptop
  sudo $0 --user m2 --bedrock

  # Bedrock + NVIDIA
  sudo $0 --user m2 --bedrock --nvidia
EOF
}

log() { printf '  %s\n' "$*"; }
err() { printf 'ERROR: %s\n' "$*" >&2; }

# Run command in dry-run mode or for real
# If DRY_RUN is set, only log what would be done; otherwise execute
do_run() {
    if [ "$DRY_RUN" = 1 ]; then
        log "DRY-RUN: $*"
    else
        log "$*"
        "$@"
    fi
}

# Verify we are running as root
if [ "$(id -u)" != 0 ]; then
    err "Must be run as root"
    exit 1
fi

while [ $# -gt 0 ]; do
    case "$1" in
        --user) USERNAME=$2; shift 2 ;;
        --bedrock) INSTALL_BEDROCK=1; shift ;;
        --nvidia) INSTALL_NVIDIA=1; shift ;;
        --prefix) PREFIX=$2; BINDIR=$PREFIX/bin; SHAREDIR=$PREFIX/share/stratpick; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) err "Unknown option: $1"; usage; exit 1 ;;
    esac
done

if [ "$(id -u)" != 0 ]; then
    err "Must be run as root"
    exit 1
fi

if [ "$INSTALL_NVIDIA" = 1 ] && [ "$INSTALL_BEDROCK" = 0 ]; then
    err "--nvidia requires --bedrock"
    exit 1
fi

if [ -n "$USERNAME" ] && ! id "$USERNAME" >/dev/null 2>&1; then
    err "User '$USERNAME' does not exist"
    exit 1
fi

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
SRC_PICKER=$SCRIPT_DIR/src/stratpick/stratpick

if [ ! -f "$SRC_PICKER" ]; then
    err "Source picker not found at $SRC_PICKER"
    exit 1
fi

log "Installing stratpick to $BINDIR"
run install -d "$BINDIR"
run install -m 755 "$SRC_PICKER" "$BINDIR/stratpick"

# Install getty drop-in autologin if --user was given (works with or without --bedrock)
if [ -n "$USERNAME" ]; then
    log "Installing tty1 autologin for user: $USERNAME"
    run install -d "$GETTY_DROPIN"
    run install -m 644 "$SCRIPT_DIR/src/bedrock-adapter/autologin.conf" "$GETTY_DROPIN/autologin.conf"

    # Update autologin user if provided
    if [ "$DRY_RUN" = 1 ]; then
        log "DRY-RUN: sed -i 's/--autologin .*/--autologin $USERNAME/' $GETTY_DROPIN/autologin.conf"
    else
        sed -i "s/--autologin .*/--autologin $USERNAME/" "$GETTY_DROPIN/autologin.conf"
    fi
fi

if [ "$INSTALL_BEDROCK" = 1 ]; then
    log "Installing Bedrock adapter to $SHAREDIR"
    run install -d "$SHAREDIR"

    # Session discovery helper (embedded in picker via SESSION_PICKER_DIRS)
    # but we also install the NVIDIA env for convenience
    # NVIDIA environment helper (sourced by picker when NVIDIA detected)
    # Not strictly needed — picker sets vars internally — but kept for reference
    run install -d "$SHAREDIR/nvidia-env"
    if [ "$DRY_RUN" = 1 ]; then
        log "DRY-RUN: create $SHAREDIR/nvidia-env/10-nvidia.sh"
    else
        cat > "$SHAREDIR/nvidia-env/10-nvidia.sh" <<'ENVEOF'
#!/bin/sh
# NVIDIA environment for Wayland sessions.
# The picker sets these automatically when /proc/driver/nvidia/version exists.
# This file is kept for reference and manual sourcing if needed.

if [ -r /proc/driver/nvidia/version ]; then
    export GBM_BACKEND=${GBM_BACKEND:-nvidia-drm}
    export WLR_NO_HARDWARE_CURSORS=${WLR_NO_HARDWARE_CURSORS:-1}
    export __GLX_VENDOR_LIBRARY_NAME=${__GLX_VENDOR_LIBRARY_NAME:-nvidia}
    export __GL_GSYNC_ALLOWED=${__GL_GSYNC_ALLOWED:-0}
    export __GL_VRR_ALLOWED=${__GL_VRR_ALLOWED:-0}
fi
ENVEOF
        run chmod 644 "$SHAREDIR/nvidia-env/10-nvidia.sh"
    fi

    log "Bedrock adapter installed. Remember to run 'brl apply' after changes."
fi

if [ "$INSTALL_NVIDIA" = 1 ]; then
    log "Installing NVIDIA compat service/timer"

    # Install service and timer
    run install -m 644 "$SCRIPT_DIR/src/bedrock-adapter/bedrock-nvidia-compat.service" "$SYSTEMD_DIR/"
    run install -m 644 "$SCRIPT_DIR/src/bedrock-adapter/bedrock-nvidia-compat.timer" "$SYSTEMD_DIR/"

    # Install refresh-nvidia-compat script
    # Use Bedrock-specific path when --bedrock is active, otherwise use prefix path
    if [ "$INSTALL_BEDROCK" = 1 ]; then
        NVDIR=/bedrock/share/session-picker/nvidia-compat
    else
        NVDIR="$SHAREDIR/nvidia-compat"
    fi
    run install -d "$NVDIR"
    run install -m 755 "$SCRIPT_DIR/contrib/nvidia-compat/refresh-nvidia-compat" "$NVDIR/"
    run install -m 644 "$SCRIPT_DIR/contrib/nvidia-compat/nvidia-compat.conf" "$NVDIR/"

    if [ "$DRY_RUN" = 0 ]; then
        systemctl daemon-reload
        systemctl enable --now bedrock-nvidia-compat.timer
        log "NVIDIA compat timer enabled"
    else
        log "DRY-RUN: systemctl daemon-reload && systemctl enable --now bedrock-nvidia-compat.timer"
    fi
fi

if [ -n "$USERNAME" ]; then
    log ""
    log "Autologin configured for user: $USERNAME"
    log "The picker will start on tty1 after reboot."
    log ""
    log "To also start from your shell (fish/zsh/bash), add to your login config:"
    log "  if [ -z \"\$WAYLAND_DISPLAY\" ] && [ -z \"\$DISPLAY\" ] && [ -z \"\$STRATPICK_ACTIVE\" ] && [ \"\$XDG_VTNR\" = 1 ]; then"
    log "      exec /usr/local/bin/stratpick"
    log "  fi"
fi

if [ "$INSTALL_BEDROCK" = 1 ]; then
    log ""
    log "Bedrock notes:"
    log "  - Run 'brl apply' to propagate symlinks to all strata"
    log "  - Run 'sudo $SHAREDIR/nvidia-compat/refresh-nvidia-compat' after driver updates"
    log "  - Session files are discovered from each stratum automatically"
fi

log ""
log "Install complete."