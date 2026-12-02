# stratpick

A small TTY session picker for Bedrock Linux and other logind-based systems. Fully vibecoded but ideologically fully unique.

It replaces a display manager by running from a tty1 autologin shell, presenting a text menu, and launching the selected Wayland session inside the real logind session. No X server, no greeter daemon.

## What it does

- Scans `.desktop` session files from configured directories
- Filters to Wayland sessions only (X11 entries are hidden)
- Handles Bedrock Linux strata: runs sessions in their native stratum, prefixes cross-stratum sessions with `/bedrock/bin/strat <stratum>`
- Adds `--unsupported-gpu` to native Sway entries when the NVIDIA driver is loaded
- Sets up a clean Wayland/NVIDIA environment per session
- Synchronizes the systemd user-manager session identity before launch (needed by Plasma/KWin and Niri)
- Avoids the `niri-session` login-shell re-exec loop with `STRATPICK_ACTIVE`
- Logs picker decisions and session output to `~/.local/state/stratpicker/`
- Provides `--list`, `--test`, `--dry-run` for scripting and debugging

## What it doesn't do

- **No X11 support**: the picker runs inside a tty login session and does not start an X server. X11 entries in session directories are silently ignored.
- **No display manager features**: no greeter, no user switching, no remote login, no theming.
- **Requires systemd/logind**: needs a real logind session (the tty1 autologin provides this).
- **Autologin = physical access**: anyone at the console gets a session. This is intentional for single-user machines.

## Requirements

- `sh` (dash/bash), `awk`, `sed`, `readlink`, `mktemp`, `tty`, `stty`
- `logind` (systemd) for session tracking
- `dbus-run-session` (optional, for sessions without a bus)
- Bedrock Linux 0.7.x (for strata support; otherwise runs as a generic picker)
- NVIDIA proprietary driver (only if you use the NVIDIA compat module)

## Quick start (Bedrock Linux)

```bash
# As root
sudo ./install.sh

# Enable tty1 autologin for your user
sudo ./install.sh --user yourusername
```

This installs:

- `/usr/local/bin/stratpick` — the picker
- `/etc/systemd/system/getty@tty1.service.d/autologin.conf` — autologin drop-in
- `/usr/local/share/stratpick/` — Bedrock adapter files (strata session discovery, NVIDIA env)
- Optional: NVIDIA compat service/timer

After install, reboot. At tty1 you'll see the menu.

## Manual install (generic, no Bedrock)

```bash
sudo install -m 755 src/stratpick/stratpick /usr/local/bin/stratpick
```

Then add to your shell login (`.profile`, `.zprofile`, fish `config.fish`):

```sh
if [ -z "$WAYLAND_DISPLAY" ] && [ -z "$DISPLAY" ] && \
   [ -z "$STRATPICK_ACTIVE" ] && [ "$XDG_VTNR" = 1 ]; then
    exec /usr/local/bin/stratpick
fi
```

The `STRATPICK_ACTIVE` guard is important: some session helpers (notably
`niri-session`) re-exec a login shell to import the user environment. Without
the guard that shell would start the picker again instead of the session.

Session directories default to:

```
/usr/share/wayland-sessions
/usr/local/share/wayland-sessions
```

Override with `SESSION_PICKER_DIRS`.

## Usage

```bash
stratpick                    # interactive menu
stratpick --list             # machine-readable list
stratpick --test             # show menu + diagnostics without launching
stratpick --dry-run N        # show parsed command/env for entry N
```

Environment variables:

| Variable | Purpose |
|---|---|
| `SESSION_PICKER_LOG=path` | Log file (default: `~/.local/state/stratpick/picker.log`) |
| `SESSION_PICKER_LOG=none` | Disable all logging |
| `SESSION_PICKER_DIRS` | Custom session dirs: `wayland\|/path\|x11\|/path...`  (deprecated format) |
| `STRATPICK_DIRS_WAYLAND` | Space-separated wayland session dirs (preferred new format) |
| `STRATPICK_DIRS_X11` | Space-separated x11 session dirs (preferred new format) |
| `SESSION_PICKER_CHOICE=N` | Answer for `--dry-run`/autorun |
| `SESSION_PICKER_AUTORUN=1` | Launch `CHOICE` without prompting |
| `SESSION_PICKER_NO_PAUSE=1` | Don't wait for Enter after failed session |

## NVIDIA on Bedrock (optional)

Bedrock shares one NVIDIA kernel module across strata, but each stratum may ship a different userspace. `contrib/nvidia-compat/refresh-nvidia-compat` creates a symlink farm from the matching stratum and adds it to the linker cache of mismatched strata.

```bash
# After a kernel or driver update
sudo /usr/local/share/stratpick/nvidia-compat/refresh-nvidia-compat
```

Install the service/timer for automatic refresh:

```bash
sudo install -m 644 src/bedrock-adapter/bedrock-nvidia-compat.service /etc/systemd/system/
sudo install -m 644 src/bedrock-adapter/bedrock-nvidia-compat.timer /etc/systemd/system/
sudo systemctl enable --now bedrock-nvidia-compat.timer
```

## Session log location

```
~/.local/state/stratpicker/
├── picker.log              # picker decisions
├── session-<stamp>-<id>.log # per-session output
└── last-session.log        # symlink to most recent session log
```

Set `SESSION_PICKER_LOG=none` to disable.

## Testing without reboot

```bash
# Simulate an Arch boot on current system
SESSION_PICKER_INIT_STRATUM=arch SESSION_PICKER_LOG=none stratpick --list

# Dry-run entry 3
SESSION_PICKER_INIT_STRATUM=arch SESSION_PICKER_LOG=none stratpick --dry-run 3

# Full test (shows menu, doesn't launch)
SESSION_PICKER_LOG=none stratpick --test

# Attribute a custom session directory to a stratum (test hook)
SESSION_PICKER_SESSION_STRATUM=arch SESSION_PICKER_DIRS="wayland|/path" \
    stratpick --list
```

## Comparison

| Feature | stratpick | greetd + tuigreet | SDDM | ly |
|---|---|---|---|---|
| Bedrock strata | ✓ | manual | manual | manual |
| No X server | ✓ | ✓ | ✗ | ✗ |
| No daemon | ✓ | ✗ (greeter) | ✗ | ✗ |
| Wayland | ✓ | ✓ | ✓ | ✓ |
| Xorg support | ✗ | ✓ | ✓ | ✓ |
| Tiny ≤600 lines | ✓ | medium | large | small |
| Autologin required | ✓ | optional | optional | optional |

For a typical single-distro system, **greetd + tuigreet** is usually a better choice. stratpick exists for Bedrock multi-stratum setups and minimal TTY-only machines.

## Security note

Autologin on tty1 means anyone with physical access gets a user session. This is acceptable for single-user laptops/desktops. Do not use on shared or public machines.

## Troubleshooting

### Session not appearing in list
- Ensure `.desktop` files have `TryExec` or `Exec` fields pointing to existing binaries
- Verify the session is in a Wayland `.desktop` directory (X11 entries are hidden)
- Check `SESSION_PICKER_DIRS` points to valid directories
- Run `stratpick --test` to see diagnostics

### Wayland session fails to start
- Run `stratpick --dry-run N` to see the exact exec command
- Check `GBM_BACKEND`, `WLR_NO_HARDWARE_CURSORS`, `__GL_X*` env vars
- Ensure NVIDIA driver is properly loaded: `modprobe nvidia`
- Run `sudo /usr/local/share/stratpick/nvidia-compat/refresh-nvidia-compat` after driver updates

### No sessions available
- Verify `brl list` returns expected strata
- Check `SESSION_PICKER_SESSION_STRATUM` is set correctly for your setup
- Run `stratpick --test` to see the init stratum and diagnostics

### NVIDIA compat issues
- Ensure `/bedrock/share/session-picker/nvidia-compat/` exists and has files
- Run `sudo /usr/local/share/stratpick/nvidia-compat/refresh-nvidia-compat` after driver updates
- Check `cat /bedrock/share/session-picker/nvidia-compat/VERSION` matches kernel module version

### Autologin not working
- Verify `GETTY_DROPIN` exists: `ls -l /etc/systemd/system/getty@tty1.service.d/`
- Check autologin.conf: `cat /etc/systemd/system/getty@tty1.service.d/autologin.conf`
- Ensure `brl apply` has been run after adding strata

For additional help, check the GitHub Issues or Discussions.

Session logs may contain program output. Set `SESSION_PICKER_LOG=none` if this is a concern.

## License

MIT — see [LICENSE](LICENSE).

## Troubleshooting

### Session not appearing in list
- Ensure `.desktop` files have `TryExec` or `Exec` fields pointing to existing binaries
- Verify the session is in a Wayland `.desktop` directory (X11 entries are hidden)
- Check `SESSION_PICKER_DIRS` points to valid directories
- Run `stratpick --test` to see diagnostics

### Wayland session fails to start
- Run `stratpick --dry-run N` to see the exact exec command
- Check `GBM_BACKEND=nvidia-drm`, `WLR_NO_HARDWARE_CURSORS=1`, and `__GL_*` env vars
- Ensure NVIDIA driver is properly loaded: `modprobe nvidia`
- Run `sudo /usr/local/share/stratpick/nvidia-compat/refresh-nvidia-compat` after driver updates

### No sessions available
- Verify `brl list` returns expected strata
- Check `SESSION_PICKER_SESSION_STRATUM` is set correctly for your setup
- Run `stratpick --test` to see the init stratum and diagnostics

### NVIDIA compat issues
- Ensure `/bedrock/share/session-picker/nvidia-compat/` exists and has files
- Run `sudo /usr/local/share/stratpick/nvidia-compat/refresh-nvidia-compat` after driver updates
- Check `cat /bedrock/share/session-picker/nvidia-compat/VERSION` matches kernel module version

### Autologin not working
- Verify `GETTY_DROPIN` exists: `ls -l /etc/systemd/system/getty@tty1.service.d/`
- Check autologin.conf: `cat /etc/systemd/system/getty@tty1.service.d/autologin.conf`
- Ensure `brl apply` has been run after adding strata
