#!/bin/sh
# Universal session-picker + networking setup for Bedrock Linux 0.7.x.
# The historical "universal-sddm" path is kept for compatibility, but SDDM is
# not used: tty1 autologin starts the session picker through fish.
# Safe to re-run after `brl fetch <distro>`.  Run as root.
set -eu

ROOT=/bedrock/share/universal-sddm
NET_UNIT=bedrock-universal-net.service
OLD_UNIT=bedrock-dhcpcd.service

mkdir -p "$ROOT/sddm.conf.d" "$ROOT/sessions/wayland" "$ROOT/sessions/x11" "$ROOT/themes"

# ---------------------------------------------------------------------------
# Canonical configuration (shared by every stratum)
# ---------------------------------------------------------------------------
if [ ! -f "$ROOT/sddm.conf" ]; then
    cat > "$ROOT/sddm.conf" <<'EOF'
# Universal Bedrock SDDM config. Shared by all strata via symlinks.
[General]
DisplayServer=x11
Numlock=none
EOF
fi

if [ ! -f "$ROOT/sddm.conf.d/autologin.conf" ]; then
    cat > "$ROOT/sddm.conf.d/autologin.conf" <<'EOF'
# Set User=m2 and Session=/usr/share/wayland-sessions/<name>.desktop to autologin.
[Autologin]
User=
Session=
Relogin=false
EOF
fi

if [ ! -f "$ROOT/sddm.conf.d/kde_settings.conf" ]; then
    cat > "$ROOT/sddm.conf.d/kde_settings.conf" <<'EOF'
[Theme]
Current=breeze
EOF
fi

if [ ! -f "$ROOT/sddm.conf.d/wayland.conf" ]; then
    cat > "$ROOT/sddm.conf.d/wayland.conf" <<'EOF'
[Wayland]
SessionDir=/usr/local/share/wayland-sessions,/usr/share/wayland-sessions
EOF
fi

# ---------------------------------------------------------------------------
# Canonical session files: harvest from crossfs and every stratum, dedupe.
# ---------------------------------------------------------------------------
for f in /bedrock/cross/wayland-sessions/*.desktop \
         /bedrock/strata/*/usr/share/wayland-sessions/*.desktop; do
    [ -f "$f" ] || continue
    b=$(basename "$f")
    [ -e "$ROOT/sessions/wayland/$b" ] || cp -p "$f" "$ROOT/sessions/wayland/$b"
done

for f in /bedrock/cross/xsessions/*.desktop \
         /bedrock/strata/*/usr/share/xsessions/*.desktop; do
    [ -f "$f" ] || continue
    b=$(basename "$f")
    case "$b" in *.desktop) ;; *) continue ;; esac
    [ -e "$ROOT/sessions/x11/$b" ] || cp -p "$f" "$ROOT/sessions/x11/$b"
done

# A common theme so every stratum has the same greeter look.
if [ ! -d "$ROOT/themes/breeze" ]; then
    for t in /bedrock/strata/*/usr/share/sddm/themes/breeze; do
        if [ -d "$t" ]; then cp -a "$t" "$ROOT/themes/breeze"; break; fi
    done
fi

# ---------------------------------------------------------------------------
# SDDM is intentionally not used. The tty session picker is global and is
# enabled for every stratum through bedrock.conf [etc-symlinks]. Do not
# recreate display-manager.service or point it back at SDDM here.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Apply to every non-bedrock stratum.
# ---------------------------------------------------------------------------
for s in $(/bedrock/bin/brl list); do
    [ "$s" = bedrock ] && continue
    st=/bedrock/strata/$s
    [ -d "$st" ] || continue

    # SDDM config
    ln -sfn "$ROOT/sddm.conf"     "$st/etc/sddm.conf"
    ln -sfn "$ROOT/sddm.conf.d"   "$st/etc/sddm.conf.d"

    # Sessions
    mkdir -p "$st/usr/share/wayland-sessions" "$st/usr/share/xsessions"
    for f in "$ROOT"/sessions/wayland/*.desktop; do
        [ -e "$f" ] || continue
        target="$st/usr/share/wayland-sessions/$(basename "$f")"
        # Never replace a stratum's native session file with the shared one.
        [ -e "$target" ] || ln -sfn "$f" "$target"
    done
    for f in "$ROOT"/sessions/x11/*.desktop; do
        [ -e "$f" ] || continue
        target="$st/usr/share/xsessions/$(basename "$f")"
        [ -e "$target" ] || ln -sfn "$f" "$target"
    done

    # Theme
    if [ -d "$ROOT/themes/breeze" ]; then
        mkdir -p "$st/usr/share/sddm/themes"
        ln -sfn "$ROOT/themes/breeze" "$st/usr/share/sddm/themes/breeze"
    fi
done

# ---------------------------------------------------------------------------
# Universal networking: run a DHCP client from whichever stratum owns one,
# through `strat` so the dynamic linker sees the right libraries.
# ---------------------------------------------------------------------------
provider=""
for s in $(/bedrock/bin/brl list); do
    [ "$s" = bedrock ] && continue
    st=/bedrock/strata/$s
    for p in /usr/sbin/dhcpcd /sbin/dhcpcd /usr/bin/dhclient /sbin/dhclient; do
        if [ -x "$st$p" ]; then
            provider="$s|$p"
            break 2
        fi
    done
done

if [ -n "$provider" ]; then
    pstratum=${provider%%|*}
    pbinary=${provider#*|}
    case "$pbinary" in
        *dhclient)
            start="/bedrock/bin/strat $pstratum $pbinary -d -q"
            stop="/bedrock/bin/strat $pstratum $pbinary -r"
            ;;
        *)
            start="/bedrock/bin/strat $pstratum $pbinary -B -q"
            stop="/bedrock/bin/strat $pstratum $pbinary -x"
            ;;
    esac

    for s in $(/bedrock/bin/brl list); do
        [ "$s" = bedrock ] && continue
        st=/bedrock/strata/$s
        [ -d "$st/etc/systemd/system" ] || continue

        # Remove the old broken unit and its enable links.
        rm -f "$st/etc/systemd/system/$OLD_UNIT"
        rm -f "$st/etc/systemd/system/multi-user.target.wants/$OLD_UNIT"

        cat > "$st/etc/systemd/system/$NET_UNIT" <<EOF
[Unit]
Description=Universal Bedrock DHCP ($pbinary from $pstratum)
After=network.target
Wants=network-online.target
StartLimitIntervalSec=60
StartLimitBurst=5

[Service]
Type=simple
ExecStart=$start
ExecStop=$stop
Restart=on-failure
RestartSec=2s

[Install]
WantedBy=multi-user.target
EOF
        mkdir -p "$st/etc/systemd/system/multi-user.target.wants"
        ln -sfn "$st/etc/systemd/system/$NET_UNIT" \
                "$st/etc/systemd/system/multi-user.target.wants/$NET_UNIT"
    done
    echo "Network provider: $pstratum:$pbinary"
else
    echo "WARNING: no dhcpcd/dhclient found in any stratum" >&2
fi

# Apply Bedrock configuration, including the picker getty autologin and
# the display-manager mask, to every stratum.
brl apply >/dev/null 2>&1 || true

# Apply immediately to the currently running init.
systemctl daemon-reload 2>/dev/null || true
systemctl stop "$OLD_UNIT" 2>/dev/null || true
systemctl disable "$OLD_UNIT" 2>/dev/null || true
if [ -n "$provider" ]; then
    systemctl enable "$NET_UNIT" 2>/dev/null || true
    systemctl restart "$NET_UNIT" 2>/dev/null || true
fi

# A new stratum may need its NVIDIA userspace adapted to the shared kernel
# module before the next session starts.
if [ -x /bedrock/share/session-picker/refresh-nvidia-compat ]; then
    /bedrock/share/session-picker/refresh-nvidia-compat || true
fi

if [ ! -x /bedrock/share/session-picker/session-picker ]; then
    echo "WARNING: /bedrock/share/session-picker/session-picker is missing" >&2
fi

echo "Universal session-picker setup applied to: $(/bedrock/bin/brl list | tr '\n' ' ')"
