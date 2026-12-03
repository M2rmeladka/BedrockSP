#!/bin/sh
# stratpick installer
#
# Installs the picker, optional tty1 autologin, optional Bedrock integration
# and optional NVIDIA userspace compatibility units.
#
# Run as root for a live install.  Use --dry-run to preview every change, or
# --destdir DIR to stage files for a package without touching the live system.

set -eu

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=scripts/lib/common.sh
# shellcheck disable=SC1091
. "$SCRIPT_DIR/scripts/lib/common.sh"

PREFIX=${PREFIX:-/usr/local}
DESTDIR=${DESTDIR:-}
BINDIR=$PREFIX/bin
SHAREDIR=$PREFIX/share/stratpick
MANDIR=$PREFIX/share/man/man1
BEDROCK_SHARE=${BEDROCK_SHARE:-/bedrock/share/session-picker}
SYSTEMD_DIR=/etc/systemd/system
GETTY_DROPIN=$SYSTEMD_DIR/getty@tty1.service.d

USERNAME=${STRATPICK_USER:-${SUDO_USER:-}}
INSTALL_BEDROCK=0
INSTALL_NVIDIA=0
DRY_RUN=0
VERBOSE=${VERBOSE:-0}
export DRY_RUN

usage() {
	cat <<EOF
Usage: $0 [options]

Options:
  --user NAME        Enable tty1 autologin for NAME (default: \$SUDO_USER)
  --bedrock          Install Bedrock integration (shared picker, adapter files)
  --nvidia           Install NVIDIA compat service/timer (requires --bedrock)
  --prefix PATH      Install prefix for generic files (default: /usr/local)
  --destdir PATH     Stage everything under PATH instead of /
  --dry-run          Show what would be done without changing anything
  --yes              Accepted for non-interactive use (installer has no prompts)
  -h, --help         Show this help

Environment:
  PREFIX, DESTDIR, BEDROCK_SHARE, STRATPICK_USER, VERBOSE=1

Examples:
  sudo $0 --user m2 --bedrock
  sudo $0 --user m2 --bedrock --nvidia
  $0 --destdir /tmp/stratpick-stage --prefix /usr
EOF
}

dest() {
	printf '%s%s\n' "$DESTDIR" "$1"
}

install_dir() {
	run install -d -m 755 "$(dest "$1")"
}

install_file() {
	mode=$1
	src=$2
	dst=$3
	destpath=$(dest "$dst")
	# Remove an existing file or symlink first: install(1) would otherwise
	# follow a symlink and can create a self-referential loop.
	run rm -f "$destpath"
	run install -m "$mode" "$src" "$destpath"
}

# Create a symlink, but do not fail when the existing link already points at
# the requested target (GNU ln treats that as "same file").
link_to() {
	target=$1
	link=$2
	if [ -L "$link" ] && [ "$(readlink "$link" 2>/dev/null)" = "$target" ]; then
		return 0
	fi
	run rm -f "$link"
	run ln -s "$target" "$link"
}

while [ $# -gt 0 ]; do
	case "$1" in
		--user)
			[ $# -ge 2 ] || die "--user requires a name"
			USERNAME=$2
			shift 2
			;;
		--bedrock)
			INSTALL_BEDROCK=1
			shift
			;;
		--nvidia)
			INSTALL_NVIDIA=1
			shift
			;;
		--prefix)
			[ $# -ge 2 ] || die "--prefix requires a path"
			PREFIX=$2
			BINDIR=$PREFIX/bin
			SHAREDIR=$PREFIX/share/stratpick
			MANDIR=$PREFIX/share/man/man1
			shift 2
			;;
		--destdir)
			[ $# -ge 2 ] || die "--destdir requires a path"
			DESTDIR=$2
			shift 2
			;;
		--dry-run)
			DRY_RUN=1
			shift
			;;
		--yes|-y)
			# Accepted for symmetry with uninstall.sh; install has no prompts.
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			err "unknown option: $1"
			usage >&2
			exit 1
			;;
	esac
done

case "$PREFIX" in
	/*) ;;
	*) die "--prefix must be an absolute path" ;;
esac

if [ "$INSTALL_NVIDIA" = 1 ] && [ "$INSTALL_BEDROCK" = 1 ]; then
	:
elif [ "$INSTALL_NVIDIA" = 1 ]; then
	die "--nvidia requires --bedrock"
fi

require_root_for_live_system

if [ "$INSTALL_BEDROCK" = 1 ] && [ "$DESTDIR" = "" ] && [ ! -d /bedrock ]; then
	die "--bedrock requires a Bedrock Linux system (/bedrock is missing)"
fi

if [ -n "$USERNAME" ] && [ "$DESTDIR" = "" ]; then
	id -u "$USERNAME" >/dev/null 2>&1 || die "unknown user: $USERNAME"
fi

VERSION=$(project_version "$SCRIPT_DIR")
[ -n "$VERSION" ] || VERSION=dev

log "stratpick $VERSION"
log "prefix:        $PREFIX"
[ -n "$DESTDIR" ] && log "destdir:       $DESTDIR"
[ "$INSTALL_BEDROCK" = 1 ] && log "bedrock share: $BEDROCK_SHARE"
[ -n "$USERNAME" ] && log "autologin user: $USERNAME"
log ""

# ---------------------------------------------------------------------------
# Picker binary
# ---------------------------------------------------------------------------
log "Installing picker"
install_dir "$BINDIR"
install_file 755 "$SCRIPT_DIR/src/stratpick/stratpick" "$BINDIR/stratpicker"
link_to stratpicker "$(dest "$BINDIR")/stratpick"
install_dir "$SHAREDIR"
install_file 644 "$SCRIPT_DIR/VERSION" "$SHAREDIR/VERSION"
install_file 644 "$SCRIPT_DIR/README.md" "$SHAREDIR/README.md"
install_file 644 "$SCRIPT_DIR/LICENSE" "$SHAREDIR/LICENSE"
install_file 644 "$SCRIPT_DIR/examples/stratpick.conf" \
	"$SHAREDIR/stratpick.conf.example"
install_dir "$MANDIR"
install_file 644 "$SCRIPT_DIR/docs/stratpicker.1" "$MANDIR/stratpicker.1"
link_to stratpicker.1 "$(dest "$MANDIR")/stratpick.1"

# ---------------------------------------------------------------------------
# Bedrock integration
# ---------------------------------------------------------------------------
if [ "$INSTALL_BEDROCK" = 1 ]; then
	log "Installing Bedrock integration to $BEDROCK_SHARE"
	install_dir "$BEDROCK_SHARE"
	install_file 755 "$SCRIPT_DIR/src/stratpick/stratpick" "$BEDROCK_SHARE/session-picker"
	link_to session-picker "$(dest "$BEDROCK_SHARE")/stratpicker"
	install_file 644 "$SCRIPT_DIR/VERSION" "$BEDROCK_SHARE/VERSION"
	install_file 644 "$SCRIPT_DIR/README.md" "$BEDROCK_SHARE/README.md"
	install_file 644 "$SCRIPT_DIR/LICENSE" "$BEDROCK_SHARE/LICENSE"

	# The refresh helper is useful even without the timer.
	install_file 755 "$SCRIPT_DIR/contrib/nvidia-compat/refresh-nvidia-compat" \
		"$BEDROCK_SHARE/refresh-nvidia-compat"
	install_file 644 "$SCRIPT_DIR/contrib/nvidia-compat/nvidia-compat.conf" \
		"$BEDROCK_SHARE/nvidia-compat.conf"
	install_file 644 "$SCRIPT_DIR/contrib/nvidia-compat/README.md" \
		"$BEDROCK_SHARE/nvidia-compat.README.md"
fi

# ---------------------------------------------------------------------------
# tty1 autologin
# ---------------------------------------------------------------------------
if [ -n "$USERNAME" ]; then
	log "Configuring tty1 autologin for $USERNAME"
	tmp=$(mktemp "${TMPDIR:-/tmp}/stratpick-autologin.XXXXXX") ||
		die "cannot create temporary file"
	{
		printf '# Managed by stratpick. Remove with uninstall.sh.\n'
		sed "s/--autologin [^ ]*/--autologin $USERNAME/" \
			"$SCRIPT_DIR/src/bedrock-adapter/autologin.conf"
	} >"$tmp"

	if [ "$INSTALL_BEDROCK" = 1 ]; then
		install_dir "$BEDROCK_SHARE/getty@tty1.service.d"
		autologin_target=$(dest "$BEDROCK_SHARE/getty@tty1.service.d/autologin.conf")
		run rm -f "$autologin_target"
		run install -m 644 "$tmp" "$autologin_target"
	fi
	getty_dir=$(dest "$GETTY_DROPIN")
	install_dir "$GETTY_DROPIN"
	if [ "$DESTDIR" = "" ] && [ "$INSTALL_BEDROCK" = 1 ] && [ ! -L "$getty_dir" ]; then
		# No directory-level symlink: point the individual drop-in at the
		# shared file so brl apply can propagate it.
		link_to "$BEDROCK_SHARE/getty@tty1.service.d/autologin.conf" \
			"$getty_dir/autologin.conf"
	elif [ "$DESTDIR" != "" ] || [ "$INSTALL_BEDROCK" != 1 ]; then
		autologin_link=$(dest "$GETTY_DROPIN/autologin.conf")
		run rm -f "$autologin_link"
		run install -m 644 "$tmp" "$autologin_link"
	else
		log "getty drop-in directory is already a symlink; using shared file"
	fi
	rm -f "$tmp"
fi

# ---------------------------------------------------------------------------
# NVIDIA compatibility units
# ---------------------------------------------------------------------------
if [ "$INSTALL_BEDROCK" = 1 ] && [ "$INSTALL_NVIDIA" = 1 ]; then
	log "Installing NVIDIA compatibility units"
	install_file 644 "$SCRIPT_DIR/src/bedrock-adapter/bedrock-nvidia-compat.service" \
		"$BEDROCK_SHARE/bedrock-nvidia-compat.service"
	install_file 644 "$SCRIPT_DIR/src/bedrock-adapter/bedrock-nvidia-compat.timer" \
		"$BEDROCK_SHARE/bedrock-nvidia-compat.timer"

	if [ "$DESTDIR" = "" ]; then
		install_dir "$SYSTEMD_DIR"
		link_to "$BEDROCK_SHARE/bedrock-nvidia-compat.service" \
			"$SYSTEMD_DIR/bedrock-nvidia-compat.service"
		link_to "$BEDROCK_SHARE/bedrock-nvidia-compat.timer" \
			"$SYSTEMD_DIR/bedrock-nvidia-compat.timer"
		if have systemctl; then
			run systemctl daemon-reload
			run systemctl enable bedrock-nvidia-compat.service \
				bedrock-nvidia-compat.timer
			run systemctl restart bedrock-nvidia-compat.timer
			run systemctl start bedrock-nvidia-compat.service
		else
			warn "systemctl not found; enable the units manually"
		fi
	else
		install_dir "$SYSTEMD_DIR"
		run install -m 644 "$SCRIPT_DIR/src/bedrock-adapter/bedrock-nvidia-compat.service" \
			"$(dest "$SYSTEMD_DIR/bedrock-nvidia-compat.service")"
		run install -m 644 "$SCRIPT_DIR/src/bedrock-adapter/bedrock-nvidia-compat.timer" \
			"$(dest "$SYSTEMD_DIR/bedrock-nvidia-compat.timer")"
	fi
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
log ""
ok "Install complete."
log "Picker:  $(dest "$BINDIR")/stratpicker"
[ "$INSTALL_BEDROCK" = 1 ] && log "Bedrock: $(dest "$BEDROCK_SHARE")/session-picker"
[ "$INSTALL_NVIDIA" = 1 ] && log "NVIDIA:  $(dest "$BEDROCK_SHARE")/refresh-nvidia-compat"
[ -n "$USERNAME" ] && log "Autologin: $(dest "$GETTY_DROPIN")/autologin.conf"
log ""
log "Next steps:"
log "  - Run 'stratpicker --test' to verify session discovery."
log "  - Reboot to start the picker on tty1."
if [ "$INSTALL_BEDROCK" = 1 ]; then
	log "  - Run 'brl apply' after adding or removing strata."
	log "  - Run 'sudo $BEDROCK_SHARE/refresh-nvidia-compat' after driver updates."
fi
