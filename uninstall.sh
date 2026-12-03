#!/bin/sh
# stratpick uninstaller
#
# Removes files installed by install.sh.  User session logs and the generated
# NVIDIA symlink farm are kept unless --purge is given.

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

DRY_RUN=0
ASSUME_YES=0
PURGE=0
KEEP_AUTOLOGIN=0
VERBOSE=${VERBOSE:-0}

usage() {
	cat <<EOF
Usage: $0 [options]

Options:
  --prefix PATH       Install prefix used at install time (default: /usr/local)
  --destdir PATH      Staged root used at install time
  --yes               Do not ask for confirmation
  --dry-run           Show what would be removed
  --purge             Also remove session logs and the generated NVIDIA farm
  --keep-autologin    Leave getty@tty1.service.d/autologin.conf in place
  -h, --help          Show this help

Environment:
  PREFIX, DESTDIR, BEDROCK_SHARE, VERBOSE=1
EOF
}

dest() {
	printf '%s%s\n' "$DESTDIR" "$1"
}

remove_file() {
	path=$1
	[ -e "$path" ] || [ -L "$path" ] || return 0
	run rm -f "$path"
}

remove_dir_if_empty() {
	path=$1
	[ -d "$path" ] || return 0
	run rmdir "$path" 2>/dev/null || true
}

while [ $# -gt 0 ]; do
	case "$1" in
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
		--yes|-y)
			ASSUME_YES=1
			shift
			;;
		--dry-run)
			DRY_RUN=1
			shift
			;;
		--purge)
			PURGE=1
			shift
			;;
		--keep-autologin)
			KEEP_AUTOLOGIN=1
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

require_root_for_live_system

if [ "$DRY_RUN" = 0 ] && [ "$ASSUME_YES" = 0 ]; then
	if [ ! -t 0 ]; then
		die "refusing to uninstall without --yes (stdin is not a terminal)"
	fi
	log "This will remove:"
	log "  - $(dest "$BINDIR")/stratpicker and stratpick"
	log "  - $(dest "$SHAREDIR")"
	log "  - $(dest "$BEDROCK_SHARE")/session-picker (if present)"
	log "  - Bedrock NVIDIA compat files and systemd units"
	log "  - $(dest "$GETTY_DROPIN")/autologin.conf (if managed by stratpick)"
	log "  - NVIDIA ld.so.conf.d overrides in each stratum"
	log ""
	if ! confirm "Proceed?"; then
		log "Aborted by user."
		exit 0
	fi
fi

# ---------------------------------------------------------------------------
# Stop units before removing their definitions.
# ---------------------------------------------------------------------------
if [ "$DESTDIR" = "" ] && have systemctl; then
	run systemctl disable --now bedrock-nvidia-compat.timer 2>/dev/null || true
	run systemctl stop bedrock-nvidia-compat.service 2>/dev/null || true
	run systemctl disable bedrock-nvidia-compat.service 2>/dev/null || true
	run systemctl daemon-reload 2>/dev/null || true
fi

# ---------------------------------------------------------------------------
# Picker and shared data.
# ---------------------------------------------------------------------------
remove_file "$(dest "$BINDIR/stratpicker")"
remove_file "$(dest "$BINDIR/stratpick")"
for f in VERSION README.md LICENSE stratpick.conf.example; do
	remove_file "$(dest "$SHAREDIR/$f")"
done
remove_dir_if_empty "$(dest "$SHAREDIR")"
for f in stratpicker.1 stratpick.1; do
	remove_file "$(dest "$MANDIR/$f")"
done
remove_dir_if_empty "$(dest "$MANDIR")"

# ---------------------------------------------------------------------------
# Bedrock integration.
# ---------------------------------------------------------------------------
for f in \
	session-picker stratpicker refresh-nvidia-compat nvidia-compat.conf \
	nvidia-compat.README.md bedrock-nvidia-compat.service \
	bedrock-nvidia-compat.timer VERSION README.md LICENSE
do
	remove_file "$(dest "$BEDROCK_SHARE/$f")"
done
remove_file "$(dest "$BEDROCK_SHARE/getty@tty1.service.d/autologin.conf")"
remove_dir_if_empty "$(dest "$BEDROCK_SHARE/getty@tty1.service.d")"

# Systemd links/files.
for f in \
	bedrock-nvidia-compat.service bedrock-nvidia-compat.timer \
	multi-user.target.wants/bedrock-nvidia-compat.service \
	timers.target.wants/bedrock-nvidia-compat.timer
do
	remove_file "$(dest "$SYSTEMD_DIR/$f")"
done

# ---------------------------------------------------------------------------
# Autologin drop-in.  Only remove files that carry the stratpick marker (or
# everything with --purge); otherwise a user-customised file is preserved.
# ---------------------------------------------------------------------------
if [ "$KEEP_AUTOLOGIN" = 0 ]; then
	for f in \
		"$(dest "$GETTY_DROPIN/autologin.conf")" \
		"$(dest "$BEDROCK_SHARE/getty@tty1.service.d/autologin.conf")"
	do
		[ -e "$f" ] || [ -L "$f" ] || continue
		if [ "$PURGE" = 1 ] || grep -q 'Managed by stratpick' "$f" 2>/dev/null; then
			remove_file "$f"
		else
			warn "keeping customised autologin file: $f (use --purge to remove)"
		fi
	done
	remove_dir_if_empty "$(dest "$GETTY_DROPIN")"
fi

# ---------------------------------------------------------------------------
# NVIDIA linker overrides inside each stratum.
# ---------------------------------------------------------------------------
if [ "$DESTDIR" = "" ] && [ -d /bedrock/strata ]; then
	if [ -x /bedrock/bin/brl ]; then
		strata=$(/bedrock/bin/brl list 2>/dev/null || true)
	elif have brl; then
		strata=$(brl list 2>/dev/null || true)
	else
		strata=
	fi
	for s in $strata; do
		[ "$s" = bedrock ] && continue
		conf=/bedrock/strata/$s/etc/ld.so.conf.d/00-bedrock-nvidia-compat.conf
		if [ -e "$conf" ] || [ -L "$conf" ]; then
			run rm -f "$conf"
			if [ -x /bedrock/bin/strat ]; then
				run /bedrock/bin/strat "$s" ldconfig >/dev/null 2>&1 || true
			fi
		fi
	done

	if [ "$PURGE" = 1 ]; then
		run rm -rf "$(dest "$BEDROCK_SHARE/nvidia-compat")"
	else
		if [ -d "$BEDROCK_SHARE/nvidia-compat" ]; then
			log "Keeping generated NVIDIA farm: $BEDROCK_SHARE/nvidia-compat (use --purge)"
		fi
	fi
fi

# ---------------------------------------------------------------------------
# Optional user-state purge.
# ---------------------------------------------------------------------------
if [ "$PURGE" = 1 ]; then
	user=$(invoking_user)
	if [ -n "$user" ] && home=$(user_home "$user"); then
		for d in "$home/.local/state/stratpicker" "$home/.local/state/session-picker"; do
			[ -d "$d" ] && run rm -rf "$d"
		done
	fi
fi

log ""
ok "Uninstall complete."
if [ "$PURGE" = 0 ]; then
	log "Session logs were kept.  Re-run with --purge to remove them."
fi
