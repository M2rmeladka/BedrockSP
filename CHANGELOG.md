# Changelog

All notable changes to this project are documented here.

## [Unreleased]

## [0.1.6] - 2026-12-03

### Fixed

- Sessions with the same `.desktop` base name installed in different strata
  are no longer hidden. The picker now shows each stratum's session and
  disambiguates colliding display names as `Name (stratum)`, so a Bedrock
  system with Sway/Niri/Plasma installed in multiple distros can launch any of
  them.
- `STRATPICK_DIRS` accepts an optional third field, `type|path|stratum`, for
  custom directories that should be attributed to a specific stratum.
- Legacy `last-choice` files that stored ids without the stratum prefix still
  resolve to the matching cross-stratum session.

### Changed

- Session ids now include the stratum prefix when known (`debian:sway`),
  while remaining backward-compatible with old last-choice values.
- Test suite covers cross-stratum discovery and legacy last-choice resolution
  (110 assertions).

## [0.1.5] - 2026-12-03

### Added

- `install.sh` now installs a commented example configuration as
  `$PREFIX/share/stratpick/stratpick.conf.example`; `uninstall.sh` removes it.
- A test that the manual-page version matches `VERSION`, preventing release
  drift between the picker, the tarball and the documentation.

### Fixed

- An explicit `STRATPICK_CONFIG` path that is missing, and any existing
  configuration file that cannot be read, is now reported by `--test` and
  `--doctor` instead of being silently ignored.
- The staged install/uninstall test covers the example configuration.

### Changed

- The release notes for v0.1.4 record the 101-assertion count at that tag;
  v0.1.5 adds four consistency checks.

## [0.1.4] - 2026-12-03

### Added

- `--json` output for `--list`, `--dry-run N` and `--doctor`, with correct
  escaping of quotes, backslashes and control characters.
- `stratpicker --doctor`, a non-interactive health check covering Bedrock,
  `brl`/`strat`, the init stratum, session discovery, logind, configuration,
  the state directory, NVIDIA userspace compatibility, systemd units,
  autologin and the installed picker. Errors exit 1; warnings do not.
- Configuration validation: malformed lines, unknown `STRATPICK_*` keys,
  non-numeric values and invalid NVIDIA policies produce actionable warnings
  in `--test` and `--doctor` instead of being silently ignored.
- `docs/stratpicker.1` and a `stratpick.1` compatibility symlink, installed by
  `install.sh` and removed by `uninstall.sh`.
- Tests for JSON list/dry-run/doctor output, escaping, the empty JSON array,
  doctor exit status, config warnings, and man-page installation/removal.

### Changed

- CI now runs `make lint` and `make test`, so it cannot drift from local
  checks; `actions/checkout` is updated to v5.
- The suite is hermetic about stratum commands: the fake `strat` helper can
  simulate programs that only exist inside a stratum, so the TryExec test no
  longer depends on the host Arch installation.
- README documents JSON output, `--doctor`, config validation and the man page.

### Fixed

- CI shellcheck: silence SC2329 on the trap-driven `cleanup` function.
- CI tests: Test 27 previously depended on the host having
  `plasma-dbus-run-session-if-needed` inside the Arch stratum.

## [0.1.3] - 2026-12-03

This release is a full cleanup pass over the repository, installers, picker,
NVIDIA helper, tests and documentation.

### Added

- `VERSION` file, `stratpicker --version`, and a canonical `stratpicker`
  command with a `stratpick` compatibility symlink.
- Configuration files: `/etc/stratpick.conf` and
  `${XDG_CONFIG_HOME:-~/.config}/stratpick/config`, plus
  `STRATPICK_CONFIG` for an explicit file. Files are parsed as `KEY=VALUE`,
  never sourced.
- `STRATPICK_NVIDIA=auto|on|off` policy for the NVIDIA environment and the
  Sway `--unsupported-gpu` flag.
- Last-choice memory and `STRATPICK_TIMEOUT` auto-launch.
- Log rotation (`STRATPICK_LOG_MAX_KB`) and session-log pruning
  (`STRATPICK_LOG_KEEP`).
- Shared `scripts/lib/common.sh` helpers for logging, root checks, dry-run,
  confirmation and user lookup.
- `install.sh --destdir`, `--dry-run`, `--yes`, managed-autologin marker, and
  staged installs that do not call `systemctl` or `brl`.
- `uninstall.sh --yes`, `--dry-run`, `--purge`, `--keep-autologin`; it stops
  the NVIDIA units, removes per-stratum linker overrides, and preserves
  customised autologin files, logs and the generated NVIDIA farm by default.
- Tests for empty session directories, duplicate base/display names,
  non-executable `TryExec`, CRLF files, `[Desktop Action]` scoping, `%%`
  handling, NVIDIA policy/config, log rotation, sanitised session log names,
  staged install/uninstall, and custom-autologin preservation.
- `make check`, `make fmt`, `make dist`, `make release`, complete `.PHONY`,
  and `##` help text for every target.
- `examples/stratpick.conf` and `docs/releases/v0.1.3.md`.
- `scripts/setup-bedrock.sh` is now a `--check` / `--apply` / `--install`
  helper for Bedrock prerequisites, `brl apply`, and NVIDIA refresh.

### Changed

- Unified state/log naming under `~/.local/state/stratpicker/`; the
  `SESSION_PICKER_*` environment variables remain aliases for `STRATPICK_*`.
- The picker accepts `STRATPICK_DIRS_WAYLAND` / `STRATPICK_DIRS_X11` in
  addition to the legacy `STRATPICK_DIRS` format.
- NVIDIA service is enabled at `multi-user.target` and ordered before
  `getty@tty1.service`; the timer remains the periodic refresh.
- On Bedrock, systemd units and the autologin drop-in are installed in
  `/bedrock/share/session-picker/` and symlinked from `/etc/systemd/system/`,
  so `brl apply` can propagate them to every stratum.
- `contrib/nvidia-compat/refresh-nvidia-compat` is split into small functions
  with explicit root/tool/module checks, and parses the first
  `NNN.NN[.NN]` version from both open and closed kernel module layouts.
- README rewritten with one troubleshooting section, accurate install paths,
  configuration docs, uninstall behaviour, log rotation and last-choice
  details.
- `Makefile` is the single entry point for install, uninstall, lint, tests,
  packaging and release.

### Fixed

- `install.sh` no longer references an undefined `SCRIPT_DIR` and actually
  installs the picker.
- `uninstall.sh` no longer calls `run run ...`, which accidentally tried to
  execute a command named `run`.
- `.desktop` parsing is scoped to `[Desktop Entry]`, strips CRLF, handles
  `%%` as a literal percent, converts `DesktopNames` semicolons to colons,
  and ignores duplicate base or display names.
- NVIDIA version parsing no longer drops the major version or depends on the
  open-module wording.
- `--unsupported-gpu` and NVIDIA environment variables are conditional on the
  NVIDIA policy and module state.
- Empty session lists, Ctrl+C, SIGTERM and Ctrl+D exit cleanly with a useful
  message and a sane terminal.
- Session log filenames sanitise the session id before use.
- Removed SDDM/DHCP leftovers and the stale `/bedrock/share/session-picker`
  assumption from `setup-bedrock.sh`.

### Removed

- Out-of-scope SDDM theme, autologin and DHCP unit generation from
  `scripts/setup-bedrock.sh`.

## [0.1.2f2] - 2026-12-02

### Fixed

- CI: replaced the nonexistent `actions/setup-shell` action with
  `apt-get install shellcheck`.
- Installer and uninstaller rewrites for `--prefix`, `--dry-run`, service
  cleanup and clearer output.
- README troubleshooting section and X11 support row.

## [0.1.2] - 2026-12-02

### Fixed

- Plasma (Wayland) sessions launched from the TTY session picker now exit
  cleanly. Previously they exited with status `127` because init-stratum
  sessions were started without a stratum prefix, resolving
  `/usr/lib/plasma-dbus-run-session-if-needed` against the hijacked/Debian
  root instead of the Arch stratum.
- All sessions, including init-stratum ones, now launch through
  `/bedrock/bin/strat <stratum>`, and `TryExec` is checked inside the session
  stratum.
- Installer: `--user` works without `--bedrock`; autologin is installed
  independently.
- Installer: `make install-bedrock` uses `$(SUDO_USER)` instead of `$(USER)`.
- NVIDIA compat: service/timer paths unified under
  `/bedrock/share/session-picker/`; `uninstall.sh` checks both prefix and
  Bedrock locations.
- Picker: `--test` shows the init stratum and prints a hint for exit status
  `127`.

### Added

- Hermetic test infrastructure: mock `strat` and `brl` commands in
  `test/fixtures/fakebin/`.
- `STRATPICK_NVIDIA_VERSION_FILE` test hook for systems without NVIDIA.
- Regression tests for init-stratum session prefixes.
- `SESSION_PICKER_SESSION_STRATUM` test hook.

## [0.1.1f2] - 2026-12-02

### Fixed

- Plasma sessions on Bedrock now keep their `strat` prefix when launched from
  the init stratum.

### Added

- Regression tests for init-stratum sessions keeping the `strat` prefix.
- `SESSION_PICKER_SESSION_STRATUM` test hook.

## [0.1.1] - 2026-12-02

### Fixed

- Niri sessions no longer relaunch the picker: `niri-session` is started with
  `-l`, so its login-shell re-exec does not trigger shell startup hooks again.
- Plasma/KWin sessions synchronize the systemd user-manager environment with
  the current logind session before launch, removing stale session IDs,
  display variables and compositor sockets.
- The picker exports `STRATPICK_ACTIVE=1` while launching a session. Login
  shell hooks skip the picker when it is set.
- Stale `DISPLAY` and `WAYLAND_DISPLAY` values are cleared before a session
  starts.
- The logind fallback finds the session ID by searching the tty column instead
  of assuming a fixed column position.

### Added

- Regression tests for Niri's `-l` handling, the active-picker marker, and
  logind session lookup.
- The test runner populates its fixture directory from `test/fixtures`, so the
  suite works on a fresh clone.

## [0.1.0] - 2026-12-02

### Added

- Initial release of the TTY session picker.
- Bedrock Linux strata support with automatic session discovery.
- NVIDIA proprietary driver compatibility via a symlink farm.
- Interactive menu with `--list`, `--test` and `--dry-run`.
- Session logging.
- Automatic `--unsupported-gpu` for Sway on NVIDIA.
- Clean Wayland/NVIDIA environment per session.
- `install.sh` / `uninstall.sh` with dry-run support.
- Test suite and shellcheck-clean POSIX sh code.

### Security

- Autologin requires explicit user configuration.
- Session logs may contain program output (opt out via `STRATPICK_LOG=none`).
