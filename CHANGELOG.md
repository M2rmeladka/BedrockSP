# Changelog

All notable changes to this project will be documented in this format.

## [Unreleased]

## [0.1.1f2] - 2026-12-02

### Fixed
- Plasma (Wayland) sessions launched from the TTY session picker exited with
  status `127` because init-stratum sessions were started without a stratum
  prefix, so `/usr/lib/plasma-dbus-run-session-if-needed` was resolved against
  the hijacked/Debian root instead of the Arch stratum.

### Added
- Regression tests for init-stratum sessions keeping the `strat` prefix.
- `SESSION_PICKER_SESSION_STRATUM` test hook for attributing fixture sessions
  to a stratum.

## [0.1.1] - 2026-12-02

### Fixed
- Niri sessions no longer relaunch the picker: `niri-session` is started with
  `-l`, so its login-shell re-exec does not trigger shell startup hooks again.
- Plasma/KWin sessions now start reliably from a tty. Before launch, the picker
  synchronizes the systemd user-manager environment with the current logind
  session, removing stale session IDs, display variables, and compositor
  sockets that could make KWin activate the wrong session or fail to open
  `/dev/dri/card0`.
- The picker exports `STRATPICK_ACTIVE=1` while launching a session. Login
  shell hooks should skip the picker when it is set (see README and
  `examples/fish/config.fish`).
- Stale `DISPLAY` and `WAYLAND_DISPLAY` values are always cleared before a
  session starts, preventing nested compositor launches.
- The logind fallback now finds the session ID by searching the tty column
  instead of assuming a fixed column position.

### Added
- Regression tests for Niri's `-l` handling, the active-picker marker, and
  logind session lookup.
- The test runner now populates its fixture directory from `test/fixtures`, so
  the suite works on a fresh clone.

## [0.1.0] - 2026-12-02

### Added
- Initial release of stratpick TTY session picker
- Bedrock Linux strata support with automatic session discovery
- NVIDIA proprietary driver compatibility via symlink farm
- Interactive menu with `--list`, `--test`, `--dry-run` modes
- Session logging to `~/.local/state/session-picker/`
- Automatic `--unsupported-gpu` for Sway on NVIDIA
- Clean Wayland/NVIDIA environment per session
- install.sh / uninstall.sh with dry-run support
- Comprehensive test suite
- shellcheck-clean POSIX sh code

### Security
- Autologin requires explicit user configuration
- Session logs may contain program output (opt-out via `SESSION_PICKER_LOG=none`)
