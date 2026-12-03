#!/bin/sh
# Shared helpers for stratpick shell scripts.
#
# This file is sourced, not executed.  It keeps logging, dry-run handling,
# privilege checks and user lookup consistent across install.sh, uninstall.sh
# and the helper scripts in scripts/.

# Colour is used only for interactive terminals.  NO_COLOR is honoured:
# https://no-color.org/
if [ -t 2 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != "dumb" ]; then
	SP_RED=$(printf '\033[31m')
	SP_GREEN=$(printf '\033[32m')
	SP_YELLOW=$(printf '\033[33m')
	SP_BLUE=$(printf '\033[34m')
	SP_RESET=$(printf '\033[0m')
else
	SP_RED=
	SP_GREEN=
	SP_YELLOW=
	SP_BLUE=
	SP_RESET=
fi

# Print an informational message to stderr.
log() {
	printf '%s%s%s\n' "$SP_BLUE" "$*" "$SP_RESET" >&2
}

# Print a success message to stderr.
ok() {
	printf '%s%s%s\n' "$SP_GREEN" "$*" "$SP_RESET" >&2
}

# Print a warning to stderr.
warn() {
	printf '%sWARNING:%s %s\n' "$SP_YELLOW" "$SP_RESET" "$*" >&2
}

# Print an error to stderr.
err() {
	printf '%sERROR:%s %s\n' "$SP_RED" "$SP_RESET" "$*" >&2
}

# Print an error and exit.
die() {
	err "$*"
	exit 1
}

# Return success when a command is available.
have() {
	command -v "$1" >/dev/null 2>&1
}

# Require root unless DESTDIR is used (staged/packaging installs do not touch
# the live system) or the caller is doing a dry run.
require_root_for_live_system() {
	[ "${DESTDIR:-}" != "" ] && return 0
	[ "${DRY_RUN:-0}" = 1 ] && return 0
	[ "$(id -u)" = 0 ] && return 0
	die "must be run as root (or use --dry-run / --destdir)"
}

# Run a command, or print it in dry-run mode.
# The caller must set DRY_RUN (0/1).  VERBOSE=1 prints commands as they run.
run() {
	if [ "${DRY_RUN:-0}" = 1 ]; then
		log "DRY-RUN: $*"
		return 0
	fi
	if [ "${VERBOSE:-0}" = 1 ]; then
		log "+ $*"
	fi
	"$@"
}

# Ask a yes/no question.  ASSUME_YES=1 skips the prompt.  When stdin is not a
# terminal the caller must decide whether that is safe; this helper returns
# failure instead of silently assuming "yes".
confirm() {
	[ "${ASSUME_YES:-0}" = 1 ] && return 0
	[ -t 0 ] || return 1
	printf '%s [y/N] ' "$1" >&2
	answer=
	IFS= read -r answer || return 1
	case "$answer" in
		y|Y|yes|YES) return 0 ;;
		*) return 1 ;;
	esac
}

# Resolve the invoking user when the script runs through sudo.
invoking_user() {
	if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != root ]; then
		printf '%s\n' "$SUDO_USER"
	elif [ -n "${STRATPICK_USER:-}" ]; then
		printf '%s\n' "$STRATPICK_USER"
	elif [ "$(id -u)" != 0 ]; then
		id -un
	else
		printf '\n'
	fi
}

# Home directory of a user, without requiring the caller to be that user.
user_home() {
	user=$1
	[ -n "$user" ] || return 1
	if have getent; then
		home=$(getent passwd "$user" 2>/dev/null | cut -d: -f6)
		[ -n "$home" ] && { printf '%s\n' "$home"; return 0; }
	fi
	eval "home=\${HOME_$user:-}"
	[ -n "$home" ] && { printf '%s\n' "$home"; return 0; }
	return 1
}

# Read the project version from the VERSION file next to the repository root.
# Usage: project_version /path/to/repo-root
project_version() {
	root=$1
	if [ -r "$root/VERSION" ]; then
		cat "$root/VERSION"
	else
		printf 'dev\n'
	fi
}
