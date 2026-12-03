# NVIDIA userspace compatibility for Bedrock

Bedrock shares one NVIDIA kernel module between strata, while each stratum may
ship a different NVIDIA userspace version. A mismatch makes EGL/NVML fail with
`Driver/library version mismatch` or `NVRM: API mismatch`.

`refresh-nvidia-compat`:

1. Reads the loaded kernel module version from
   `/proc/driver/nvidia/version`.
2. Finds a stratum whose `libEGL_nvidia.so.<version>` matches.
3. Builds a symlink farm in `/bedrock/share/session-picker/nvidia-compat/`.
4. Writes `/bedrock/share/session-picker/nvidia-compat.conf`.
5. Adds a `00-bedrock-nvidia-compat.conf` entry to `ld.so.conf.d` only in
   strata whose native userspace does not match, then runs `ldconfig` inside
   those strata.

The override uses `ld.so.conf.d`, not `LD_LIBRARY_PATH`, because Sway clears
`LD_LIBRARY_PATH`.

## Usage

```bash
sudo /bedrock/share/session-picker/refresh-nvidia-compat
```

Run it after a kernel or NVIDIA driver update, or after fetching a new stratum
that contains NVIDIA userspace.

The service `bedrock-nvidia-compat.service` runs before `getty@tty1.service`
at boot. `bedrock-nvidia-compat.timer` refreshes it every 30 minutes. Both are
installed by `make install-nvidia` and enabled at `multi-user.target`.

## Checking the result

```bash
cat /proc/driver/nvidia/version
cat /bedrock/share/session-picker/nvidia-compat/VERSION
ls /bedrock/share/session-picker/nvidia-compat/
systemctl status bedrock-nvidia-compat.service
systemctl status bedrock-nvidia-compat.timer
```

The two versions must match. If a stratum has been updated to the same
userspace version as the kernel module, the helper removes its override
automatically on the next run.

## Picker integration

The picker exports `GBM_BACKEND=nvidia-drm`, `WLR_NO_HARDWARE_CURSORS=1` and
the `__GL_*` variables when the module is loaded and
`STRATPICK_NVIDIA=auto` (the default). Set `STRATPICK_NVIDIA=off` in
`/etc/stratpick.conf` or `~/.config/stratpick/config` for hybrid/PRIME systems
where the integrated GPU must remain the default renderer.
