# stratpick

A small TTY session picker for Bedrock Linux and other logind-based systems.
It replaces a display manager: tty1 autologin starts `stratpicker`, the picker
shows a text menu, and the selected Wayland session runs inside the real
logind session. No X server, no greeter daemon.

The canonical command is **`stratpicker`**. The installer also creates a
`stratpick` symlink for compatibility with earlier releases.

## What it does

- Discovers `.desktop` session files from every enabled stratum.
- Lists Wayland sessions only; X11 entries are hidden.
- Runs each session in its native stratum and prefixes cross-stratum sessions
  with `/bedrock/bin/strat <stratum>`.
- Adds `--unsupported-gpu` to native Sway entries when the NVIDIA driver is
  loaded and the NVIDIA policy is enabled.
- Sets a clean Wayland/NVIDIA environment per session.
- Synchronizes the systemd user-manager identity before launch (needed by
  Plasma/KWin and Niri).
- Avoids the `niri-session` login-shell re-exec loop with `STRATPICK_ACTIVE`.
- Remembers the last choice and can auto-launch it after a configurable
  timeout.
- Logs picker decisions and session output to `~/.local/state/stratpicker/`,
  with log rotation and pruning.
- Provides `--list`, `--test`, `--doctor`, `--dry-run`, `--json`, `--version`
  for scripting and debugging.

## What it doesn't do

- **No X11 support**: the picker runs inside a tty login session and does not
  start an X server. X11 entries are silently ignored.
- **No display manager features**: no greeter, no user switching, no remote
  login, no theming.
- **Requires systemd/logind**: a real logind session is needed (the tty1
  autologin provides one).
- **Autologin means physical access**: anyone at the console gets a session.
  This is intentional for single-user machines.

## Requirements

- `sh` (dash/bash), `awk`, `sed`, `grep`, `readlink`, `mktemp`, `tty`, `stty`
- `logind` (systemd) for session tracking
- `dbus-run-session` (optional, for sessions without a bus)
- Bedrock Linux 0.7.x for strata support; otherwise it runs as a generic
  Wayland session picker
- NVIDIA proprietary driver only if you use the NVIDIA compat helper

## Install

### Bedrock Linux

```bash
# Picker + Bedrock integration + tty1 autologin for your user
sudo make install-bedrock

# Same, plus the NVIDIA userspace compatibility service/timer
sudo make install-nvidia
```

`make` uses `$SUDO_USER` for autologin, so do not run it from a root login.
The equivalent direct commands are:

```bash
sudo ./install.sh --user "$USER" --bedrock
sudo ./install.sh --user "$USER" --bedrock --nvidia
```

Installed paths:

| Path | Purpose |
|---|---|
| `/usr/local/bin/stratpicker` | canonical picker command |
| `/usr/local/bin/stratpick` | compatibility symlink |
| `/usr/local/share/stratpick/` | version, README, license, example config |
| `/usr/local/share/man/man1/stratpicker.1` | manual page |
| `/bedrock/share/session-picker/session-picker` | shared cross-stratum picker |
| `/bedrock/share/session-picker/stratpicker` | symlink to the shared picker |
| `/bedrock/share/session-picker/refresh-nvidia-compat` | NVIDIA compat helper |
| `/bedrock/share/session-picker/nvidia-compat.conf` | linker path for `ld.so.conf.d` |
| `/etc/systemd/system/getty@tty1.service.d/autologin.conf` | tty1 autologin |
| `/etc/systemd/system/bedrock-nvidia-compat.*` | optional NVIDIA units |

On Bedrock the autologin drop-in and the systemd units are symlinks into
`/bedrock/share/session-picker/`, so `brl apply` can propagate them to every
stratum. Run `sudo brl apply` after adding or removing strata.

### Generic system

```bash
sudo ./install.sh
```

This installs the picker and documentation but does not touch getty. Add the
picker to your login shell manually:

```sh
if [ -z "$WAYLAND_DISPLAY" ] && [ -z "$DISPLAY" ] && \
   [ -z "$STRATPICK_ACTIVE" ] && [ "$XDG_VTNR" = 1 ]; then
    exec /usr/local/bin/stratpicker
fi
```

The `STRATPICK_ACTIVE` guard is important: some session helpers (notably
`niri-session`) re-exec a login shell to import the user environment. Without
the guard that shell would start the picker again instead of the session.

### Staged install

`--destdir` and `--prefix` allow packaging without touching the live system:

```bash
./install.sh --destdir /tmp/stage --prefix /usr --bedrock --nvidia --user alice
./uninstall.sh --destdir /tmp/stage --prefix /usr --yes
```

`--dry-run` prints every change. The installer requires root only for a live
install; staged installs do not call `systemctl` or `brl`.

### Uninstall

```bash
sudo make uninstall
# or
sudo ./uninstall.sh
```

The uninstaller asks for confirmation, stops and disables the NVIDIA units,
removes the linker overrides from each stratum, and preserves:

- a customised `autologin.conf` (it only removes files marked as managed by
  stratpick),
- session logs,
- the generated NVIDIA symlink farm.

Use `--purge` to remove the farm and the invoking user's
`~/.local/state/stratpicker/` logs. Use `--keep-autologin` to leave the
drop-in in place.

## Usage

```bash
stratpicker                    # interactive menu
stratpicker --list             # machine-readable TSV list
stratpicker --list --json      # machine-readable JSON list
stratpicker --test             # menu + diagnostics without launching
stratpicker --doctor           # health checks; exit 1 on errors
stratpicker --dry-run N        # parsed command/env for entry N
stratpicker --version
```

`--list` columns are:

```
number  type  stratum  name  exec  desktop-names  id
```

`--json` is supported with `--list`, `--dry-run N` and `--doctor`.
The flag may appear before or after the mode option.

### JSON and health checks

```bash
# All sessions as JSON (numbers, strata, exec commands, desktop names)
stratpicker --list --json

# Exact command and environment for entry 3 as JSON
stratpicker --dry-run 3 --json

# Pre-flight checks as JSON; exit status is 1 if an error was found
stratpicker --doctor --json
```

`--doctor` checks the Bedrock root, `brl`/`strat`, the init stratum, session
discovery, the logind session, configuration warnings, the state directory,
the NVIDIA module/userspace match, the systemd units, the tty1 autologin
drop-in and the installed picker. Warnings do not fail the check; errors do.
The same information is available to humans from `--test` and to scripts from
the JSON doctor output.

## Configuration

Configuration files are optional and use `KEY=VALUE` lines (they are parsed,
not sourced):

```
/etc/stratpick.conf
${XDG_CONFIG_HOME:-~/.config}/stratpick/config
```

The user file overrides the system file; environment variables override both.
An explicit `STRATPICK_CONFIG=/path` file is loaded last among files.

| Key | Default | Meaning |
|---|---|---|
| `STRATPICK_NVIDIA` | `auto` | `auto`, `on` or `off`; controls NVIDIA env and the Sway flag |
| `STRATPICK_TIMEOUT` | `0` | seconds before auto-launching the last choice; `0` disables |
| `STRATPICK_LAST_CHOICE` | `1` | remember the last selection |
| `STRATPICK_LOG` | auto | log path, or `none` to disable logging |
| `STRATPICK_LOG_KEEP` | `20` | number of session logs to keep |
| `STRATPICK_LOG_MAX_KB` | `1024` | rotate `picker.log` above this size |

`STRATPICK_NVIDIA=auto` enables the NVIDIA environment when
`/proc/driver/nvidia/version` exists. Set it to `off` for hybrid/PRIME
machines that must keep the integrated GPU as the default renderer, or when
the NVIDIA userspace does not match the kernel module.

See `examples/stratpick.conf` for a commented example; installs also place a
copy at `/usr/local/share/stratpick/stratpick.conf.example`.

Configuration files are validated. Unknown `STRATPICK_*` keys, malformed
lines and invalid numeric or policy values are reported by `--test` and
`--doctor` without preventing the picker from starting.

### Environment variables

| Variable | Purpose |
|---|---|
| `STRATPICK_LOG=path` | Picker log (default: `~/.local/state/stratpicker/picker.log`) |
| `STRATPICK_LOG=none` | Disable all logging |
| `STRATPICK_DIRS` | Custom dirs: `type\|path` or `type\|path\|stratum`, one entry per line |
| `STRATPICK_DIRS_WAYLAND` | Space-separated Wayland session directories |
| `STRATPICK_DIRS_X11` | Space-separated X11 session directories |
| `STRATPICK_CHOICE=N` | Answer for `--dry-run`/autorun |
| `STRATPICK_AUTORUN=1` | Launch `CHOICE` without prompting |
| `STRATPICK_TIMEOUT=N` | Auto-launch the last choice after N seconds |
| `STRATPICK_LAST_CHOICE=0` | Do not remember the last choice |
| `STRATPICK_NVIDIA=auto\|on\|off` | NVIDIA policy |
| `STRATPICK_NO_PAUSE=1` | Do not wait for Enter after a failed session |
| `STRATPICK_CONFIG=path` | Extra configuration file |

The old `SESSION_PICKER_*` names (`SESSION_PICKER_LOG`, `SESSION_PICKER_DIRS`,
`SESSION_PICKER_CHOICE`, `SESSION_PICKER_AUTORUN`,
`SESSION_PICKER_NO_PAUSE`, `SESSION_PICKER_TEST`, `SESSION_PICKER_DRY_RUN`,
`SESSION_PICKER_INIT_STRATUM`, `SESSION_PICKER_SESSION_STRATUM`) still work as
aliases. The `STRATPICK_*` name wins when both are set.

Session directories default to:

```
/usr/share/wayland-sessions
/usr/local/share/wayland-sessions
/bedrock/strata/<stratum>/usr/share/wayland-sessions
/bedrock/strata/<stratum>/usr/local/share/wayland-sessions
/bedrock/cross/wayland-sessions
```

## NVIDIA on Bedrock

Bedrock shares one NVIDIA kernel module across strata, but each stratum may
ship a different userspace. `contrib/nvidia-compat/refresh-nvidia-compat`
creates a symlink farm from the stratum whose userspace matches the loaded
module, writes `nvidia-compat.conf`, and adds a linker-cache override only to
strata whose native userspace does not match.

```bash
# After a kernel or driver update
sudo /bedrock/share/session-picker/refresh-nvidia-compat
```

`make install-nvidia` installs and enables:

- `bedrock-nvidia-compat.service` — runs before `getty@tty1.service` at boot;
- `bedrock-nvidia-compat.timer` — refreshes every 30 minutes.

The override is installed through `ld.so.conf.d`, not `LD_LIBRARY_PATH`,
because Sway clears `LD_LIBRARY_PATH`.

## Logs and last choice

```
~/.local/state/stratpicker/
├── picker.log                  # picker decisions; rotated to picker.log.1
├── session-<stamp>-<id>-<pid>.log
├── last-session.log            # symlink to the most recent session log
└── last-choice                 # id of the last launched session
```

Session ids are sanitised before being used in filenames. Old session logs are
pruned to `STRATPICK_LOG_KEEP` files. Set `STRATPICK_LOG=none` to disable
logging; the last-choice file is still kept unless
`STRATPICK_LAST_CHOICE=0`.

## Testing without reboot

```bash
# Simulate an Arch boot on the current system
STRATPICK_INIT_STRATUM=arch STRATPICK_LOG=none stratpicker --list

# Dry-run entry 3
STRATPICK_INIT_STRATUM=arch STRATPICK_LOG=none stratpicker --dry-run 3

# Full test (shows menu and diagnostics, does not launch)
STRATPICK_LOG=none stratpicker --test

# Attribute a custom session directory to a stratum (test hook)
STRATPICK_SESSION_STRATUM=arch STRATPICK_DIRS="wayland|/path" \
    stratpicker --list
```

## Troubleshooting

### Session not appearing in the list

- Check that the file is in a **Wayland** session directory; X11 entries are
  hidden by design.
- Check `Hidden=true`, `NoDisplay=true`, an empty `Exec=`, or a `TryExec=`
  that does not exist inside the session's stratum.
- If the same desktop is installed in multiple strata, the picker lists each
  variant as `Name (stratum)` with ids such as `fedora:sway`.
- Run `stratpicker --test` and inspect the init stratum and log path.
- Run `stratpicker --list` and check the `stratum` column.
- Run `stratpicker --doctor` to check discovery, config and logind in one pass.
- Verify `brl list` returns the expected strata. After `brl fetch`, run
  `sudo brl apply`.

### Wayland session fails to start

- Run `stratpicker --dry-run N` to see the exact exec command and environment.
- A status `127` means the command was not found in its stratum. Check the
  `exec=` line and whether the binary exists under
  `/bedrock/strata/<stratum>/`.
- Check `GBM_BACKEND`, `WLR_NO_HARDWARE_CURSORS`, and `__GL_*` values in the
  dry-run output. On hybrid systems try `STRATPICK_NVIDIA=off`.
- Ensure the NVIDIA module is loaded: `cat /proc/driver/nvidia/version`.
- Read the session log printed after a failure, or
  `~/.local/state/stratpicker/last-session.log`.

### No sessions available

- Verify `brl list` returns expected strata.
- Check that `/bedrock/strata/<stratum>/usr/share/wayland-sessions/` contains
  `.desktop` files.
- Run `stratpicker --test` to see the init stratum and diagnostics.
- Run `stratpicker --doctor` for a non-interactive health check.
- On a non-Bedrock system, install a Wayland session under
  `/usr/share/wayland-sessions/`.

### NVIDIA compat issues

- Check `/bedrock/share/session-picker/nvidia-compat/VERSION` matches the
  module version from `/proc/driver/nvidia/version`.
- Re-run `sudo /bedrock/share/session-picker/refresh-nvidia-compat`.
- Check that the farm contains `libEGL_nvidia.so.0`, `libGLX_nvidia.so.0`, and
  `libnvidia-ml.so.1`.
- Check `systemctl status bedrock-nvidia-compat.service` and
  `systemctl status bedrock-nvidia-compat.timer`.
- If a stratum's native userspace matches, the helper removes its override
  automatically.

### Autologin not working

- Check the drop-in:
  `ls -l /etc/systemd/system/getty@tty1.service.d/`.
- Check `cat /etc/systemd/system/getty@tty1.service.d/autologin.conf`; the
  `--autologin` value must be your user.
- Run `sudo systemctl daemon-reload` after changing units.
- On Bedrock, run `sudo brl apply` after adding strata.
- Check the login shell hook starts `stratpicker` only when
  `XDG_VTNR=1`, no display is set, and `STRATPICK_ACTIVE` is empty.

### Terminal looks broken after a session

The picker restores the terminal with `stty sane` after a session, on
Ctrl+C/SIGTERM, and on normal exit. If a compositor left the tty in a strange
state, run `stty sane` or `reset` manually. Check the session log for the
program that failed.

For additional help, open a GitHub issue with the output of
`stratpicker --test`, `stratpicker --list`, and the relevant session log.

## Comparison

| Feature | stratpick | greetd + tuigreet | SDDM | ly |
|---|---|---|---|---|
| Bedrock strata | ✓ | manual | manual | manual |
| No X server | ✓ | ✓ | ✗ | ✗ |
| No daemon | ✓ | ✗ (greeter) | ✗ | ✗ |
| Wayland | ✓ | ✓ | ✓ | ✓ |
| Xorg support | ✗ | ✓ | ✓ | ✓ |
| Tiny implementation | ✓ | medium | large | small |
| Autologin required | ✓ | optional | optional | optional |

For a typical single-distro system, **greetd + tuigreet** is usually a better
choice. stratpick exists for Bedrock multi-stratum setups and minimal TTY-only
machines.

## Development

```bash
make check     # shellcheck + test suite
make test      # test suite only
make lint      # shellcheck only
make dist      # release tarball in dist/
make release   # publish the GitHub release for VERSION
```

The test suite is hermetic: it uses fixture `.desktop` files and fake `strat`
and `brl` commands. `STRATPICK_NVIDIA_VERSION_FILE` replaces
`/proc/driver/nvidia/version` so NVIDIA behaviour is testable without the
proprietary driver.

## Security note

Autologin on tty1 means anyone with physical access gets a user session. This
is acceptable for single-user laptops/desktops. Do not use on shared or public
machines. Session logs may contain program output; set `STRATPICK_LOG=none` if
this is a concern.

## License

MIT — see [LICENSE](LICENSE).
