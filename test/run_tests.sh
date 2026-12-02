#!/bin/sh
# stratpick test runner

set -eu

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
PROJECT_ROOT=$(cd "$SCRIPT_DIR/.." && pwd)
PICKER=$PROJECT_ROOT/src/stratpick/stratpick
FIXTURES=${TMPDIR:-/tmp}/stratpick-test

# Support under-test NVIDIA version file (for hermetic testing without /proc)
if [ -n "${STRATPICK_NVIDIA_VERSION_FILE:-}" ] && [ -f "${STRATPICK_NVIDIA_VERSION_FILE}" ]; then
    # shellcheck source=/dev/null
    . "${STRATPICK_NVIDIA_VERSION_FILE}"
fi

rm -rf "$FIXTURES"
mkdir -p "$FIXTURES"
cp -R "$SCRIPT_DIR/fixtures/." "$FIXTURES/"

# Prepend fake bin directory so tests work without Bedrock strata installed.
# Fake 'strat' and 'brl' commands are in $FIXTURES/fakebin/.
export PATH="$FIXTURES/fakebin:$PATH"

# The fixtures live outside /bedrock/strata, so tell the picker which stratum
# they represent.  This keeps the expected exec prefix stable across boots.
export SESSION_PICKER_SESSION_STRATUM=arch

PASS=0
FAIL=0

assert_eq() {
    if [ "$1" = "$2" ]; then
        printf '  \033[32mPASS\033[0m %s\n' "$3"
        PASS=$((PASS + 1))
    else
        printf '  \033[31mFAIL\033[0m %s\n' "$3"
        printf '    expected: %s\n' "$2"
        printf '    got:      %s\n' "$1"
        FAIL=$((FAIL + 1))
    fi
}

assert_contains() {
    case "$1" in
        *"$2"*)
            printf '  \033[32mPASS\033[0m %s\n' "$3"
            PASS=$((PASS + 1))
            ;;
        *)
            printf '  \033[31mFAIL\033[0m %s\n' "$3"
            printf '    expected to contain: %s\n' "$2"
            printf '    in: %s\n' "$1"
            FAIL=$((FAIL + 1))
            ;;
    esac
}

assert_not_contains() {
    case "$1" in
        *"$2"*)
            printf '  \033[31mFAIL\033[0m %s\n' "$3"
            printf '    expected NOT to contain: %s\n' "$2"
            FAIL=$((FAIL + 1))
            ;;
        *)
            printf '  \033[32mPASS\033[0m %s\n' "$3"
            PASS=$((PASS + 1))
            ;;
    esac
}

run_picker() {
    SESSION_PICKER_LOG=none SESSION_PICKER_DIRS="wayland|$FIXTURES/wayland-sessions" "$PICKER" "$@" 2>&1 || true
}

run_picker_x11() {
    SESSION_PICKER_LOG=none SESSION_PICKER_DIRS="x11|$FIXTURES/xsessions" "$PICKER" "$@" 2>&1 || true
}

run_picker_broken() {
    SESSION_PICKER_LOG=none SESSION_PICKER_DIRS="wayland|$FIXTURES/broken" "$PICKER" "$@" 2>&1 || true
}

picker_index() {
    run_picker --list | awk -F '\t' -v name="$1" '$4 == name { print $1; exit }'
}

echo "Test 1: --list shows valid sessions, filters Hidden/NoDisplay/missing-TryExec"
out=$(run_picker --list)
assert_contains "$out" "Sway" "sway appears"
assert_contains "$out" "Niri" "niri appears"
assert_contains "$out" "Quoted" "quoted appears"
assert_not_contains "$out" "Hidden" "hidden filtered"
assert_not_contains "$out" "NoDisplay" "nodisplay filtered"
assert_not_contains "$out" "Missing TryExec" "missing TryExec filtered"
# Plasma is listed when the host has startplasma-wayland installed; the
# remaining tests therefore resolve entries by name instead of by position.

echo ""
echo "Test 2: X11 sessions are hidden"
out=$(run_picker_x11 --list)
assert_not_contains "$out" "XTerm" "X11 session not in list"

echo ""
echo "Test 3: Broken sessions filtered (no Exec, empty Exec)"
out=$(run_picker_broken --list)
assert_not_contains "$out" "No Exec" "no-exec filtered"
assert_not_contains "$out" "Empty Exec" "empty-exec filtered"

sway_idx=$(picker_index Sway)
niri_idx=$(picker_index Niri)
quoted_idx=$(picker_index "Quoted Exec")

echo ""
echo "Test 4: --dry-run Sway shows correct env"
out=$(run_picker --dry-run "$sway_idx")
assert_contains "$out" "name=Sway" "dry-run shows sway name"
assert_contains "$out" "sway --unsupported-gpu" "dry-run adds --unsupported-gpu to sway"
assert_contains "$out" "XDG_SESSION_TYPE=wayland" "dry-run shows XDG_SESSION_TYPE"
assert_contains "$out" "GBM_BACKEND=nvidia-drm" "dry-run shows NVIDIA env"
assert_contains "$out" "WLR_NO_HARDWARE_CURSORS=1" "dry-run shows WLR env"
# Exec includes strat prefix because fixtures visible in Arch stratum
assert_contains "$out" "exec=/bedrock/bin/strat arch sway --unsupported-gpu" "dry-run shows full exec with strat prefix"

echo ""
echo "Test 5: --dry-run Niri"
out=$(run_picker --dry-run "$niri_idx")
assert_contains "$out" "name=Niri" "dry-run shows niri name"
assert_contains "$out" "exec=/bedrock/bin/strat arch niri-session -l" "dry-run adds -l to niri-session"
assert_contains "$out" "STRATPICK_ACTIVE=1" "dry-run marks picker as active"

echo ""
echo "Test 6: --dry-run Quoted Exec - codes stripped"
out=$(run_picker --dry-run "$quoted_idx")
assert_contains "$out" "name=Quoted Exec" "dry-run shows quoted name"
assert_contains "$out" 'exec=/bedrock/bin/strat arch sh -c "echo  "' "desktop codes %f %u stripped"

echo ""
echo "Test 7: --test mode shows menu and diagnostics"
out=$(run_picker --test)
assert_contains "$out" "Bedrock Linux session picker" "test shows header"
assert_contains "$out" "Sway" "test shows sway"
assert_contains "$out" "X11 sessions: hidden" "test shows X11 hidden note"
assert_contains "$out" "init stratum:" "test shows init stratum"
assert_contains "$out" "NVIDIA module:" "test shows NVIDIA module info"

echo ""
echo "Test 8: Invalid choice handling"
out=$(run_picker --dry-run 99 2>&1) || true
assert_contains "$out" "Invalid choice" "invalid choice gives error"

echo ""
echo "Test 9: Invalid flag"
out=$("$PICKER" --bogus 2>&1) || true
assert_contains "$out" "Usage:" "invalid flag shows usage"

echo ""
echo "Test 10: Help flag"
out=$("$PICKER" --help 2>&1)
assert_contains "$out" "Usage:" "help shows usage"
assert_contains "$out" "--list" "help shows --list"
assert_contains "$out" "--test" "help shows --test"

echo ""
echo "Test 11: Sway gets --unsupported-gpu only once"
out=$(run_picker --dry-run "$sway_idx")
count=$(echo "$out" | grep -c 'unsupported-gpu' || true)
assert_eq "$count" "1" "unsupported-gpu appears exactly once"

echo ""
echo "Test 12: logind session lookup uses the tty column"
mkdir -p "$FIXTURES/fakebin"
cat >"$FIXTURES/fakebin/tty" <<'EOF'
#!/bin/sh
printf '/dev/tty9\n'
EOF
cat >"$FIXTURES/fakebin/loginctl" <<'EOF'
#!/bin/sh
printf ' 99 1000 m2 seat0 12345 user tty9 no -\n'
EOF
chmod +x "$FIXTURES/fakebin/tty" "$FIXTURES/fakebin/loginctl"
out=$(env -u XDG_SESSION_ID -u XDG_VTNR PATH="$FIXTURES/fakebin:$PATH" \
    SESSION_PICKER_LOG=none SESSION_PICKER_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$niri_idx" 2>&1 || true)
assert_contains "$out" "XDG_SESSION_ID=99" "logind lookup finds session id from tty column"
assert_contains "$out" "XDG_VTNR=9" "tty name also provides VT number"

echo ""
echo "Test 13: stale session identity is dropped when logind has no match"
mkdir -p "$FIXTURES/fakebin-nomatch"
cat >"$FIXTURES/fakebin-nomatch/tty" <<'EOF'
#!/bin/sh
printf '/dev/tty9\n'
EOF
cat >"$FIXTURES/fakebin-nomatch/loginctl" <<'EOF'
#!/bin/sh
printf ' 99 1000 m2 seat0 12345 user tty1 no -\n'
EOF
chmod +x "$FIXTURES/fakebin-nomatch/tty" "$FIXTURES/fakebin-nomatch/loginctl"
out=$(env XDG_SESSION_ID=77 XDG_SESSION_PATH=/org/freedesktop/login1/session/_77 \
    XDG_VTNR=9 PATH="$FIXTURES/fakebin-nomatch:$PATH" \
    SESSION_PICKER_LOG=none SESSION_PICKER_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$niri_idx" 2>&1 || true)
assert_not_contains "$out" "XDG_SESSION_ID=77" "stale session id is not reused"
assert_contains "$out" "XDG_SESSION_ID=" "session id is present but empty"
assert_not_contains "$out" "XDG_SESSION_PATH=/org" "stale session path is not reused"

echo ""
echo "Test 14: init-stratum sessions use stratum paths and keep the strat prefix"
mkdir -p "$FIXTURES/arch-only"
cat >"$FIXTURES/arch-only/arch-only.desktop" <<'EOF'
[Desktop Entry]
Name=Arch Only
Exec=/usr/lib/plasma-dbus-run-session-if-needed /bin/true
TryExec=/usr/lib/plasma-dbus-run-session-if-needed
Type=Application
DesktopNames=arch-only
EOF
out=$(SESSION_PICKER_INIT_STRATUM=arch SESSION_PICKER_LOG=none \
    SESSION_PICKER_DIRS="wayland|$FIXTURES/arch-only" \
    "$PICKER" --list 2>&1 || true)
assert_contains "$out" "Arch Only" "TryExec is checked inside the init stratum"

arch_sway_idx=$(SESSION_PICKER_INIT_STRATUM=arch SESSION_PICKER_LOG=none \
    SESSION_PICKER_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --list | awk -F '\t' -v name=Sway '$4 == name { print $1; exit }')
out=$(SESSION_PICKER_INIT_STRATUM=arch SESSION_PICKER_LOG=none \
    SESSION_PICKER_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$arch_sway_idx" 2>&1 || true)
assert_contains "$out" "exec=/bedrock/bin/strat arch sway --unsupported-gpu" \
    "init stratum sessions keep their strat prefix"

# Summary
echo ""
echo "=== Summary ==="
printf '  Passed: %d\n' "$PASS"
printf '  Failed: %d\n' "$FAIL"
if [ "$FAIL" -gt 0 ]; then
    exit 1
fi