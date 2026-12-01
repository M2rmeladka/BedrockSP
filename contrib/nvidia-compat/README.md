# Bedrock session picker

A small text-mode replacement for a display manager.  tty1 autologin starts
`session-picker` from the fish login hook, and the picker runs the selected
compositor inside the real logind session.

## Usage

- `session-picker` — interactive menu (or `q` to drop to the login shell).
- `session-picker --list` — machine-readable session list.
- `session-picker --test` — show the menu and diagnostics without starting a session.
- `session-picker --dry-run N` — show the parsed command and environment for entry N.

Only Wayland sessions are offered.  The picker runs inside the tty login
session and does not start an X server, so X11 entries would always fail.
Plasma is available through its Wayland session.

Sessions found in the booted stratum run directly.  Sessions from other strata
are prefixed with `/bedrock/bin/strat <stratum>`.  Native Sway entries get
`--unsupported-gpu` when the NVIDIA module is loaded; the Debian
`sway-nvidia` wrapper already adds it.

## Logs

By default the picker logs to `~/.local/state/session-picker/`:

- `picker.log` — picker decisions and exit statuses.
- `session-*.log` — output of each launched session.
- `last-session.log` — symlink to the most recent session log.

Set `SESSION_PICKER_LOG=path` to choose another file, or
`SESSION_PICKER_LOG=none` to disable logging.  On failure the last 40 lines of
the session log are printed before returning to the menu.

## NVIDIA userspace compatibility

Bedrock shares one NVIDIA kernel module between strata, while each stratum may
ship a different NVIDIA userspace.  `refresh-nvidia-compat` creates the
`nvidia-compat` symlink farm from the stratum whose userspace matches the
loaded module, writes `nvidia-compat.conf`, and adds a linker-cache override
only to strata whose native userspace does not match.

The override is installed through `ld.so.conf.d`, not `LD_LIBRARY_PATH`,
because Sway clears `LD_LIBRARY_PATH`.  `bedrock-nvidia-compat.service` runs
before `getty@tty1.service` and `bedrock-nvidia-compat.timer` refreshes it every
30 minutes.  Run it manually after a driver update:

    sudo refresh-nvidia-compat

## SDDM

SDDM is not used.  `[etc-symlinks]` in `/bedrock/etc/bedrock.conf` masks
`display-manager.service`, installs the tty1 autologin drop-in, and applies the
NVIDIA compatibility units to every stratum.  Re-run
`/bedrock/share/universal-sddm/setup.sh` after `brl fetch` to refresh shared
session files and networking without recreating SDDM.
