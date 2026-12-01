# Changelog

All notable changes to this project will be documented in this format.

## [Unreleased]

### Added
- Initial release of stratpick TTY session picker
- Bedrock Linux strata support with automatic session discovery
- NVIDIA proprietary driver compatibility via symlink farm
- Interactive menu with `--list`, `--test`, `--dry-run` modes
- Session logging to `~/.local/state/stratpick/`
- Automatic `--unsupported-gpu` for Sway on NVIDIA
- Clean Wayland/NVIDIA environment per session
- install.sh / uninstall.sh with dry-run support
- Comprehensive test suite
- shellcheck-clean POSIX sh code

### Security
- Autologin requires explicit user configuration
- Session logs may contain program output (opt-out via `SESSION_PICKER_LOG=none`)

## [0.1.0] - 2024-12-02

Initial public release.