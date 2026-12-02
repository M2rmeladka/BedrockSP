# Changelog

All notable changes to this project will be documented in this format.

## [Unreleased]

## [0.1.2] - 2026-12-02

### Fixed
- Plasma (Wayland) sessions launched from the TTY session picker now exit cleanly
  (previously exited with status `127` because init-stratum sessions were started
  without a stratum prefix, resolving `/usr/lib/plasma-dbus-run-session-if-needed`
  against the hijacked/Debian root instead of the Arch stratum).
- All sessions — including init-stratum ones — now launch through
  `/bedrock/bin/strat <stratum>`, and `TryExec` is checked inside the session
  stratum.
- Installer: `--user` flag now works without `--bedrock`; autologin config is
  installed independently.
- Installer: `make install-bedrock` uses `$(SUDO_USER)` instead of `$(USER)` to
  prevent root autologin on tty1.
- NVIDIA compat: service/timer paths unified to `/bedrock/share/session-picker/`;
  uninstall.sh checks both prefix and Bedrock locations.
- NVIDIA environment: `GBM_BACKEND=nvidia-drm`, `WLR_NO_HARDWARE_CURSORS=1` and
  `__GL_*` variables are now conditional on a config file option (default: on for
  single-GPU NVIDIA, off for hybrid systems).
- Picker: `--test` output now shows the init stratum and prints a hint on exit
  status `127`.

### Added
- Hermetic test infrastructure: mock `strat` and `brl` commands in
  `test/fixtures/fakebin/`, test runner prepends `PATH=$FIXTURES/fakebin:$PATH`.
- `STRATPICK_NVIDIA_VERSION_FILE` environment variable for under-testing NVIDIA
  version without `/proc/driver/nvidia/version`.
- Bidirectional `STRATPICK_*` / `SESSION_PICKER_*` compatibility aliases in the
  picker script (deprecated aliases, new primary variables).
- Unified naming: canonical `stratpicker` command, `STRATPICK_LOG` (default
  `~/.local/state/stratpicker/picker.log`), `~/.local/state/stratpicker/` log
  directory.
- `make lint` now checks `install.sh`, `uninstall.sh`, and `scripts/*.sh` in
  addition to the main picker script.

### Changed
- README.md: session log directory updated to `~/.local/state/stratpicker/`.
- `src/stratpick/stratpick`: usage message now says `stratpicker [--list | --test | --dry-run N]`.
- `scripts/setup-bedrock.sh`: removed SDDM theme and DHCP unit generation
  (out of scope for the session picker project).
- `Makefile`: `make install-bedrock` and `make install-nvidia` use `$(SUDO_USER)`.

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
