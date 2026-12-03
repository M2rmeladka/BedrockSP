#!/bin/sh
# Bedrock integration helper for stratpick.
#
# The picker discovers sessions directly from every stratum, so this script no
# longer installs SDDM themes or DHCP units.  It checks the Bedrock-specific
# prerequisites, applies the cross-stratum configuration, and refreshes the
# NVIDIA userspace farm after a driver update.

set -eu

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
ROOT_DIR=$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)
# shellcheck source=scripts/lib/common.sh
# shellcheck disable=SC1091
. "$SCRIPT_DIR/lib/common.sh"

BEDROCK_SHARE=${BEDROCK_SHARE:-/bedrock/share/session-picker}
ACTION=check

usage() {
	cat <<EOF
Usage: $0 [--check | --apply | --install] [--help]

  --check    Verify Bedrock, the picker, sessions and NVIDIA compat (default)
  --apply    Run 'brl apply', reload systemd, refresh NVIDIA compat
  --install  Delegate to install.sh --bedrock --nvidia for \$SUDO_USER
EOF
}

while [ $# -gt 0 ]; do
	case "$1" in
		--check) ACTION=check ;;
		--apply) ACTION=apply ;;
		--install) ACTION=install ;;
		-h|--help) usage; exit 0 ;;
		*) err "unknown option: $1"; usage >&2; exit 1 ;;
	esac
	shift
done

check_bedrock() {
	status=0

	if [ -d /bedrock ]; then
		ok "Bedrock root: /bedrock"
	else
		err "Bedrock root /bedrock is missing"
		return 1
	fi

	if command -v brl >/dev/null 2>&1; then
		ok "brl found: $(command -v brl)"
	else
		err "brl not found in PATH"
		status=1
	fi

	if command -v strat >/dev/null 2>&1; then
		ok "strat found: $(command -v strat)"
	else
		err "strat not found in PATH"
		status=1
	fi

	init=$(basename "$(readlink -f /bedrock/run/init-alias 2>/dev/null)" 2>/dev/null)
	if [ -n "$init" ]; then
		ok "init stratum: $init"
	else
		warn "cannot resolve /bedrock/run/init-alias"
	fi

	if [ -x "$BEDROCK_SHARE/session-picker" ]; then
		ok "picker: $BEDROCK_SHARE/session-picker"
	else
		err "picker missing: run 'sudo make install-bedrock'"
		status=1
	fi

	sessions=0
	for f in /bedrock/strata/*/usr/share/wayland-sessions/*.desktop; do
		[ -f "$f" ] && sessions=$((sessions + 1))
	done
	if [ "$sessions" -gt 0 ]; then
		ok "Wayland session files: $sessions"
	else
		warn "no Wayland session files found in /bedrock/strata"
	fi

	if [ -r /proc/driver/nvidia/version ]; then
		kver=$(grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' \
			/proc/driver/nvidia/version 2>/dev/null | head -n 1)
		ok "NVIDIA module: ${kver:-unknown}"
		if [ -r "$BEDROCK_SHARE/nvidia-compat/VERSION" ]; then
			cver=$(cat "$BEDROCK_SHARE/nvidia-compat/VERSION" 2>/dev/null)
			if [ -n "$kver" ] && [ "$kver" = "$cver" ]; then
				ok "NVIDIA compat: $cver"
			else
				warn "NVIDIA compat mismatch: module=$kver compat=$cver"
				warn "run: sudo $BEDROCK_SHARE/refresh-nvidia-compat"
			fi
		else
			warn "NVIDIA compat farm is missing"
			warn "run: sudo $BEDROCK_SHARE/refresh-nvidia-compat"
		fi
	else
		ok "NVIDIA module: not loaded (compat not needed)"
	fi

	if have systemctl && [ -d /run/systemd/system ]; then
		for unit in bedrock-nvidia-compat.service bedrock-nvidia-compat.timer; do
			if systemctl is-enabled "$unit" >/dev/null 2>&1; then
				ok "systemd: $unit enabled"
			else
				warn "systemd: $unit is not enabled"
			fi
		done
	fi

	return "$status"
}

apply() {
	require_root_for_live_system

	if ! command -v brl >/dev/null 2>&1; then
		die "brl not found; is this a Bedrock system?"
	fi

	log "Applying Bedrock cross-stratum configuration"
	run brl apply

	if have systemctl && [ -d /run/systemd/system ]; then
		run systemctl daemon-reload
		if [ -f /etc/systemd/system/bedrock-nvidia-compat.timer ]; then
			run systemctl enable --now bedrock-nvidia-compat.timer
		fi
		if [ -f /etc/systemd/system/bedrock-nvidia-compat.service ]; then
			run systemctl start bedrock-nvidia-compat.service
		fi
	fi

	if [ -x "$BEDROCK_SHARE/refresh-nvidia-compat" ]; then
		log "Refreshing NVIDIA userspace compatibility"
		run "$BEDROCK_SHARE/refresh-nvidia-compat"
	fi

	ok "Bedrock setup applied."
}

install_bedrock() {
	user=${SUDO_USER:-$(invoking_user)}
	[ -n "$user" ] || die "cannot determine the user for tty1 autologin; set SUDO_USER"
	exec "$ROOT_DIR/install.sh" --bedrock --nvidia --user "$user"
}

case "$ACTION" in
	check)
		check_bedrock
		;;
	apply)
		apply
		;;
	install)
		install_bedrock
		;;
esac
