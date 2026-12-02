#!/bin/sh
# stratpick test runner

set -eu

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
PROJECT_ROOT=$(cd "$SCRIPT_DIR/.." && pwd)
PICKER=$PROJECT_ROOT/src/stratpick/stratpick
FIXTURES=${TMPDIR:-/tmp}/stratpick-test

rm -rf "$FIXTURES"
mkdir -p "$FIXTURES"
cp -R "$SCRIPT_DIR/fixtures/." "$FIXTURES/"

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

echo "Test 1: --list shows valid sessions, filters Hidden/NoDisplay/missing-TryExec"
out=$(run_picker --list)
assert_contains "$out" "Sway" "sway appears"
assert_contains "$out" "Niri" "niri appears"
assert_contains "$out" "Quoted" "quoted appears"
assert_not_contains "$out" "Hidden" "hidden filtered"
assert_not_contains "$out" "NoDisplay" "nodisplay filtered"
assert_not_contains "$out" "Missing TryExec" "missing TryExec filtered"
# Plasma is filtered because TryExec not found in Arch stratum (correct behavior)

echo ""
echo "Test 2: X11 sessions are hidden"
out=$(run_picker_x11 --list)
assert_not_contains "$out" "XTerm" "X11 session not in list"

echo ""
echo "Test 3: Broken sessions filtered (no Exec, empty Exec)"
out=$(run_picker_broken --list)
assert_not_contains "$out" "No Exec" "no-exec filtered"
assert_not_contains "$out" "Empty Exec" "empty-exec filtered"

echo ""
echo "Test 4: --dry-run entry 3 (Sway) shows correct env"
out=$(run_picker --dry-run 3)
assert_contains "$out" "name=Sway" "dry-run shows sway name"
assert_contains "$out" "sway --unsupported-gpu" "dry-run adds --unsupported-gpu to sway"
assert_contains "$out" "XDG_SESSION_TYPE=wayland" "dry-run shows XDG_SESSION_TYPE"
assert_contains "$out" "GBM_BACKEND=nvidia-drm" "dry-run shows NVIDIA env"
assert_contains "$out" "WLR_NO_HARDWARE_CURSORS=1" "dry-run shows WLR env"
# Exec includes strat prefix because fixtures visible in Arch stratum
assert_contains "$out" "exec=/bedrock/bin/strat arch sway --unsupported-gpu" "dry-run shows full exec with strat prefix"

echo ""
echo "Test 5: --dry-run entry 1 (Niri)"
out=$(run_picker --dry-run 1)
assert_contains "$out" "name=Niri" "dry-run shows niri name"
assert_contains "$out" "exec=/bedrock/bin/strat arch niri-session -l" "dry-run adds -l to niri-session"
assert_contains "$out" "STRATPICK_ACTIVE=1" "dry-run marks picker as active"

echo ""
echo "Test 6: --dry-run entry 2 (Quoted Exec) - codes stripped"
out=$(run_picker --dry-run 2)
assert_contains "$out" "name=Quoted Exec" "dry-run shows quoted name"
assert_contains "$out" 'exec=/bedrock/bin/strat arch sh -c "echo  "' "desktop codes %f %u stripped"

echo ""
echo "Test 7: --test mode shows menu and diagnostics"
out=$(run_picker --test)
assert_contains "$out" "Bedrock Linux session picker" "test shows header"
assert_contains "$out" "Sway" "test shows sway"
assert_contains "$out" "X11 sessions: hidden" "test shows X11 hidden note"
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
out=$(run_picker --dry-run 3)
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
    "$PICKER" --dry-run 1 2>&1 || true)
assert_contains "$out" "XDG_SESSION_ID=99" "logind lookup finds session id from tty column"
assert_contains "$out" "XDG_VTNR=9" "tty name also provides VT number"

# Summary
echo ""
echo "=== Summary ==="
printf '  Passed: %d\n' "$PASS"
printf '  Failed: %d\n' "$FAIL"
if [ "$FAIL" -gt 0 ]; then
    exit 1
fi