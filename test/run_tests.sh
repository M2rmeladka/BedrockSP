#!/bin/sh
# stratpick test runner

set -eu

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
PROJECT_ROOT=$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)
PICKER=$PROJECT_ROOT/src/stratpick/stratpick
FIXTURES=${TMPDIR:-/tmp}/stratpick-test
TEST_HOME=$FIXTURES/home
TEST_STATE=$FIXTURES/state

rm -rf "$FIXTURES"
mkdir -p "$FIXTURES" "$TEST_HOME/.config" "$TEST_STATE"
cp -R "$SCRIPT_DIR/fixtures/." "$FIXTURES/"

# Prepend fake bin directory so tests work without Bedrock strata installed.
# Fake 'strat' and 'brl' commands are in $FIXTURES/fakebin/.
export PATH="$FIXTURES/fakebin:$PATH"

# The fixtures live outside /bedrock/strata, so tell the picker which stratum
# they represent.  This keeps the expected exec prefix stable across boots.
export STRATPICK_SESSION_STRATUM=arch

# Hermetic NVIDIA detection: the picker reads this file instead of /proc.
NVIDIA_FILE=$FIXTURES/nvidia-version
cat >"$NVIDIA_FILE" <<'EOF'
NVRM version: NVIDIA UNIX Open Kernel Module for x86_64  550.54.14  Release Build
GCC version:  gcc version 14.2.0
EOF
export STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE"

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

# Run the picker with isolated state/config and optional session directories.
run_picker_env() {
    dirs=$1
    shift
    env \
        HOME="$TEST_HOME" \
        XDG_CONFIG_HOME="$TEST_HOME/.config" \
        XDG_STATE_HOME="$TEST_STATE" \
        STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
        STRATPICK_SESSION_STRATUM=arch \
        STRATPICK_LOG=none \
        STRATPICK_DIRS="$dirs" \
        "$PICKER" "$@" 2>&1 || true
}

run_picker() {
    run_picker_env "wayland|$FIXTURES/wayland-sessions" "$@"
}

run_picker_x11() {
    run_picker_env "x11|$FIXTURES/xsessions" "$@"
}

run_picker_broken() {
    run_picker_env "wayland|$FIXTURES/broken" "$@"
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
assert_contains "$out" "NVIDIA_VERSION=550.54.14" "dry-run parses three-part NVIDIA version"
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
assert_contains "$out" "NVIDIA module: 550.54.14" "test shows NVIDIA module info"
assert_contains "$out" "NVIDIA policy: auto" "test shows NVIDIA policy"

echo ""
echo "Test 8: Invalid choice handling"
out=$(run_picker --dry-run 99)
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
assert_contains "$out" "--version" "help shows --version"

echo ""
echo "Test 11: Sway gets --unsupported-gpu only once"
out=$(run_picker --dry-run "$sway_idx")
count=$(printf '%s\n' "$out" | grep -c 'unsupported-gpu' || true)
assert_eq "$count" "1" "unsupported-gpu appears exactly once"

echo ""
echo "Test 12: NVIDIA policy can be disabled"
out=$(env STRATPICK_NVIDIA=off HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" \
    XDG_STATE_HOME="$TEST_STATE" STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
    STRATPICK_LOG=none STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$sway_idx" 2>&1 || true)
assert_not_contains "$out" "unsupported-gpu" "NVIDIA=off accepted through environment"

echo ""
echo "Test 13: NVIDIA policy can be set in a config file"
cat >"$FIXTURES/stratpick.conf" <<'EOF'
# test configuration
STRATPICK_NVIDIA = off
STRATPICK_TIMEOUT = 0
EOF
out=$(env -u STRATPICK_NVIDIA STRATPICK_CONFIG="$FIXTURES/stratpick.conf" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_LOG=none STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$sway_idx" 2>&1 || true)
assert_not_contains "$out" "GBM_BACKEND=nvidia-drm" "config file disables NVIDIA env"
assert_not_contains "$out" "unsupported-gpu" "config file disables Sway flag"

echo ""
echo "Test 14: no NVIDIA module means no NVIDIA environment"
out=$(env STRATPICK_NVIDIA_VERSION_FILE="$FIXTURES/no-nvidia" STRATPICK_NVIDIA=auto \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_LOG=none STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$sway_idx" 2>&1 || true)
assert_not_contains "$out" "GBM_BACKEND=nvidia-drm" "no module disables GBM backend"
assert_not_contains "$out" "unsupported-gpu" "no module disables Sway flag"

echo ""
echo "Test 15: Desktop Entry group scoping, %% and DesktopNames"
mkdir -p "$FIXTURES/parsing"
printf '%s\n' \
    '[Desktop Action new]' \
    'Name=Wrong Action Name' \
    'Exec=/bin/false' \
    '' \
    '[Desktop Entry]' \
    'Name=Group Scoped' \
    'Exec=sh -c "printf %s ok"' \
    'DesktopNames=One;Two;' \
    'Type=Application' >"$FIXTURES/parsing/group.desktop"
printf '%s\n' \
    '[Desktop Action new]' \
    'Exec=/bin/false' \
    '' \
    '[Desktop Entry]' \
    'Name=Percent Escape' \
    'Exec=sh -c "printf %%s ok"' \
    'Type=Application' >"$FIXTURES/parsing/percent.desktop"
out=$(run_picker_env "wayland|$FIXTURES/parsing" --list)
assert_contains "$out" "Group Scoped" "main Desktop Entry name wins over action group"
assert_not_contains "$out" "Wrong Action Name" "action group name is ignored"
assert_contains "$out" "One:Two" "DesktopNames semicolons become colons"
assert_contains "$out" "sh -c \"printf %s ok\"" "%% becomes a literal percent"
assert_contains "$out" "Percent Escape" "percent fixture appears"

echo ""
echo "Test 16: CRLF desktop files are parsed"
printf '[Desktop Entry]\r\nName=CRLF Session\r\nExec=/bin/true\r\nDesktopNames=crlf\r\nType=Application\r\n' \
    >"$FIXTURES/parsing/crlf.desktop"
out=$(run_picker_env "wayland|$FIXTURES/parsing" --list)
assert_contains "$out" "CRLF Session" "CRLF name parsed"
assert_not_contains "$out" 'CRLF Session\r' "CRLF is stripped from values"

echo ""
echo "Test 17: non-executable TryExec is filtered"
printf '#!/bin/sh\n' >"$FIXTURES/not-executable"
chmod 644 "$FIXTURES/not-executable"
printf '%s\n' \
    '[Desktop Entry]' \
    'Name=Not Executable' \
    'Exec=/bin/true' \
    'TryExec='"$FIXTURES/not-executable" \
    'Type=Application' >"$FIXTURES/parsing/not-executable.desktop"
out=$(run_picker_env "wayland|$FIXTURES/parsing" --list)
assert_not_contains "$out" "Not Executable" "non-executable TryExec filtered"

echo ""
echo "Test 18: empty session directory"
mkdir -p "$FIXTURES/empty"
out=$(run_picker_env "wayland|$FIXTURES/empty" --list)
assert_eq "$out" "" "empty directory produces an empty list"
out=$(run_picker_env "wayland|$FIXTURES/empty")
assert_contains "$out" "No Wayland sessions found" "interactive empty list prints a message"

echo ""
echo "Test 19: duplicate handling and cross-stratum sessions"
mkdir -p "$FIXTURES/dups-a" "$FIXTURES/dups-b"
printf '%s\n' '[Desktop Entry]' 'Name=Duplicate One' 'Exec=/bin/true' 'Type=Application' \
    >"$FIXTURES/dups-a/same.desktop"
printf '%s\n' '[Desktop Entry]' 'Name=Duplicate Two' 'Exec=/bin/true' 'Type=Application' \
    >"$FIXTURES/dups-b/same.desktop"
printf '%s\n' '[Desktop Entry]' 'Name=Same Display' 'Exec=/bin/true' 'Type=Application' \
    >"$FIXTURES/dups-a/one.desktop"
printf '%s\n' '[Desktop Entry]' 'Name=Same Display' 'Exec=/bin/true' 'Type=Application' \
    >"$FIXTURES/dups-b/two.desktop"
out=$(run_picker_env "wayland|$FIXTURES/dups-a|wayland|$FIXTURES/dups-b" --list)
assert_contains "$out" "Duplicate One" "first duplicate basename in the same stratum wins"
assert_not_contains "$out" "Duplicate Two" "second duplicate basename in the same stratum is skipped"
count=$(printf '%s\n' "$out" | grep -c 'Same Display' || true)
assert_eq "$count" "2" "same-stratum duplicate display names are disambiguated"

# Same session base name in different strata must both be visible; this is
# the Bedrock case where Sway is installed in debian, arch, fedora, etc.
mkdir -p "$FIXTURES/cross-debian" "$FIXTURES/cross-arch"
printf '%s\n' '[Desktop Entry]' 'Name=Sway' 'Exec=sway' 'DesktopNames=sway' 'Type=Application' \
    >"$FIXTURES/cross-debian/sway.desktop"
printf '%s\n' '[Desktop Entry]' 'Name=Sway' 'Exec=sway' 'DesktopNames=sway' 'Type=Application' \
    >"$FIXTURES/cross-arch/sway.desktop"
cross_dirs="wayland|$FIXTURES/cross-debian|debian
wayland|$FIXTURES/cross-arch|arch"
out=$(run_picker_env "$cross_dirs" --list)
assert_contains "$out" "debian:sway" "debian sway id is present"
assert_contains "$out" "arch:sway" "arch sway id is present"
assert_contains "$out" "$(printf '\tdebian\tSway\t')" "debian sway keeps its name"
assert_contains "$out" "$(printf '\tarch\tSway (arch)\t')" "arch sway is disambiguated"
# Old last-choice files stored ids without the stratum prefix.
old_choice=$(printf '%s\n' "$out" | awk -F '\t' '$7=="debian:sway" { print $1; exit }')
mkdir -p "$TEST_STATE/stratpicker"
printf 'sway\n' >"$TEST_STATE/stratpicker/last-choice"
out=$(env \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_DIRS="$cross_dirs" \
    "$PICKER" --test 2>&1 || true)
assert_contains "$out" "last choice: sway (entry $old_choice)" \
    "legacy last-choice id resolves to a cross-stratum session"

echo ""
echo "Test 20: --version matches VERSION"
out=$("$PICKER" --version)
expected="stratpicker $(cat "$PROJECT_ROOT/VERSION")"
assert_eq "$out" "$expected" "version output matches VERSION file"

echo ""
echo "Test 21: legacy SESSION_PICKER_* aliases still work"
out=$(env \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
    SESSION_PICKER_SESSION_STRATUM=arch \
    SESSION_PICKER_LOG=none \
    SESSION_PICKER_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --list 2>&1 || true)
assert_contains "$out" "Sway" "legacy SESSION_PICKER_DIRS/LOG still work"

echo ""
echo "Test 22: Ctrl+D / EOF exits cleanly"
out=$(printf '' | env \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" 2>&1) || true
assert_contains "$out" "Select session number" "interactive mode reached the prompt"

echo ""
echo "Test 23: log rotation"
mkdir -p "$FIXTURES/logs"
dd if=/dev/zero of="$FIXTURES/logs/picker.log" bs=1024 count=2 2>/dev/null
out=$(env \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
    STRATPICK_LOG="$FIXTURES/logs/picker.log" STRATPICK_LOG_MAX_KB=1 \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --test 2>&1 || true)
[ -f "$FIXTURES/logs/picker.log.1" ] && rotated=yes || rotated=no
assert_eq "$rotated" "yes" "oversized picker log is rotated"

echo ""
echo "Test 24: session log id is sanitised"
printf '%s\n' '[Desktop Entry]' 'Name=Bad Id' 'Exec=/bin/false' 'Type=Application' \
    >"$FIXTURES/wayland-sessions/bad id.desktop"
bad_idx=$(picker_index "Bad Id")
env \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
    STRATPICK_LOG="$FIXTURES/logs/picker.log" \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    STRATPICK_AUTORUN=1 STRATPICK_CHOICE="$bad_idx" STRATPICK_NO_PAUSE=1 \
    "$PICKER" >/dev/null 2>&1 || true
found=$(find "$FIXTURES/logs" -name 'session-*bad_id*.log' -type f | head -n 1)
[ -n "$found" ] && sanitised=yes || sanitised=no
assert_eq "$sanitised" "yes" "session log filename contains a sanitised id"

echo ""
echo "Test 25: logind session lookup uses the tty column"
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
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
    STRATPICK_LOG=none STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$niri_idx" 2>&1 || true)
assert_contains "$out" "XDG_SESSION_ID=99" "logind lookup finds session id from tty column"
assert_contains "$out" "XDG_VTNR=9" "tty name also provides VT number"

echo ""
echo "Test 26: stale session identity is dropped when logind has no match"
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
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" \
    STRATPICK_LOG=none STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$niri_idx" 2>&1 || true)
assert_not_contains "$out" "XDG_SESSION_ID=77" "stale session id is not reused"
assert_contains "$out" "XDG_SESSION_ID=" "session id is present but empty"
assert_not_contains "$out" "XDG_SESSION_PATH=/org" "stale session path is not reused"

echo ""
echo "Test 27: init-stratum sessions use stratum paths and keep the strat prefix"
mkdir -p "$FIXTURES/arch-only"
cat >"$FIXTURES/arch-only/arch-only.desktop" <<'EOF'
[Desktop Entry]
Name=Arch Only
Exec=arch-only-binary
TryExec=arch-only-binary
Type=Application
DesktopNames=arch-only
EOF
out=$(env STRATPICK_INIT_STRATUM=arch \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/arch-only" \
    "$PICKER" --list 2>&1 || true)
assert_not_contains "$out" "Arch Only" "TryExec is not resolved on the host"

out=$(env STRATPICK_INIT_STRATUM=arch FAKE_STRAT_PROGRAMS_arch="arch-only-binary" \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/arch-only" \
    "$PICKER" --list 2>&1 || true)
assert_contains "$out" "Arch Only" "TryExec is checked inside the init stratum"

arch_sway_idx=$(env STRATPICK_INIT_STRATUM=arch \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --list | awk -F '\t' -v name=Sway '$4 == name { print $1; exit }')
out=$(env STRATPICK_INIT_STRATUM=arch \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --dry-run "$arch_sway_idx" 2>&1 || true)
assert_contains "$out" "exec=/bedrock/bin/strat arch sway --unsupported-gpu" \
    "init stratum sessions keep their strat prefix"

echo ""
echo "Test 28: staged install and uninstall"
STAGE=$FIXTURES/stage
"$PROJECT_ROOT/install.sh" --destdir "$STAGE" --prefix /usr \
    --bedrock --nvidia --user testuser >/dev/null 2>&1
[ -x "$STAGE/usr/bin/stratpicker" ] && installed=yes || installed=no
assert_eq "$installed" "yes" "staged picker installed"
[ -f "$STAGE/bedrock/share/session-picker/refresh-nvidia-compat" ] && nv=yes || nv=no
assert_eq "$nv" "yes" "staged NVIDIA refresh helper installed"
[ -f "$STAGE/etc/systemd/system/bedrock-nvidia-compat.timer" ] && timer=yes || timer=no
assert_eq "$timer" "yes" "staged systemd timer installed"
[ -f "$STAGE/etc/systemd/system/getty@tty1.service.d/autologin.conf" ] && auto=yes || auto=no
assert_eq "$auto" "yes" "staged autologin drop-in installed"
[ -f "$STAGE/usr/share/man/man1/stratpicker.1" ] && man=yes || man=no
assert_eq "$man" "yes" "staged man page installed"
[ -L "$STAGE/usr/share/man/man1/stratpick.1" ] && manlink=yes || manlink=no
assert_eq "$manlink" "yes" "staged stratpick man-page symlink installed"
[ -f "$STAGE/usr/share/stratpick/stratpick.conf.example" ] && example=yes || example=no
assert_eq "$example" "yes" "staged example config installed"

"$PROJECT_ROOT/uninstall.sh" --destdir "$STAGE" --prefix /usr --yes >/dev/null 2>&1
[ -e "$STAGE/usr/bin/stratpicker" ] && left=yes || left=no
assert_eq "$left" "no" "staged picker removed"
[ -e "$STAGE/bedrock/share/session-picker/session-picker" ] && left=yes || left=no
assert_eq "$left" "no" "staged Bedrock picker removed"
[ -e "$STAGE/etc/systemd/system/getty@tty1.service.d/autologin.conf" ] && left=yes || left=no
assert_eq "$left" "no" "staged managed autologin removed"
[ -e "$STAGE/usr/share/man/man1/stratpicker.1" ] && left=yes || left=no
assert_eq "$left" "no" "staged man page removed"
[ -e "$STAGE/usr/share/man/man1/stratpick.1" ] && left=yes || left=no
assert_eq "$left" "no" "staged man-page symlink removed"
[ -e "$STAGE/usr/share/stratpick/stratpick.conf.example" ] && left=yes || left=no
assert_eq "$left" "no" "staged example config removed"

echo ""
echo "Test 29: uninstall preserves a customised autologin file"
STAGE2=$FIXTURES/stage2
mkdir -p "$STAGE2/etc/systemd/system/getty@tty1.service.d"
printf "[Service]\nExecStart=-/sbin/agetty --autologin custom %%I \$TERM\n" \
    >"$STAGE2/etc/systemd/system/getty@tty1.service.d/autologin.conf"
"$PROJECT_ROOT/uninstall.sh" --destdir "$STAGE2" --prefix /usr --yes >/dev/null 2>&1
[ -f "$STAGE2/etc/systemd/system/getty@tty1.service.d/autologin.conf" ] && kept=yes || kept=no
assert_eq "$kept" "yes" "custom autologin file is preserved"

echo ""
echo "Test 30: --list --json"
out=$(run_picker --list --json)
assert_contains "$out" '"name":"Sway"' "JSON list contains Sway"
assert_contains "$out" '"name":"Niri"' "JSON list contains Niri"
assert_contains "$out" '"number":1' "JSON list contains numeric entries"
json_valid=yes
if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$out" | python3 -m json.tool >/dev/null 2>&1 || json_valid=no
fi
assert_eq "$json_valid" "yes" "JSON list is valid JSON"

mkdir -p "$FIXTURES/json"
printf '%s\n' \
    '[Desktop Entry]' \
    'Name=Quote "Session" \ Path' \
    'Exec=/bin/true' \
    'Type=Application' >"$FIXTURES/json/quote.desktop"
out=$(run_picker_env "wayland|$FIXTURES/json" --list --json)
assert_contains "$out" 'Quote \"Session\" \\ Path' \
    "JSON escapes quotes and backslashes"
json_valid=yes
if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$out" | python3 -m json.tool >/dev/null 2>&1 || json_valid=no
fi
assert_eq "$json_valid" "yes" "escaped JSON still parses"

out=$(run_picker_env "wayland|$FIXTURES/empty" --list --json)
assert_eq "$out" "[]" "empty JSON list is an empty array"

echo ""
echo "Test 31: --dry-run --json"
out=$(run_picker --dry-run "$sway_idx" --json)
assert_contains "$out" '"environment": {' "JSON dry-run has an environment object"
assert_contains "$out" '"GBM_BACKEND": "nvidia-drm"' "JSON dry-run has NVIDIA env"
assert_contains "$out" '"STRATPICK_ACTIVE": "1"' "JSON dry-run marks the picker active"
json_valid=yes
if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$out" | python3 -m json.tool >/dev/null 2>&1 || json_valid=no
fi
assert_eq "$json_valid" "yes" "JSON dry-run is valid JSON"

echo ""
echo "Test 32: --doctor"
out=$(run_picker --doctor)
assert_contains "$out" "ok    sessions" "doctor reports sessions"
assert_contains "$out" "0 error(s)" "doctor exits cleanly with fixtures"

out=$(run_picker --doctor --json)
assert_contains "$out" '"check":"sessions"' "JSON doctor contains the sessions check"
json_valid=yes
if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$out" | python3 -m json.tool >/dev/null 2>&1 || json_valid=no
fi
assert_eq "$json_valid" "yes" "JSON doctor is valid JSON"

rc=0
out=$(env \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_DIRS="wayland|$FIXTURES/empty" \
    "$PICKER" --doctor 2>&1) || rc=$?
assert_eq "$rc" "1" "doctor exits 1 when there are no sessions"
assert_contains "$out" "no Wayland session files found" "doctor names the missing sessions"
assert_contains "$out" "1 error(s)" "doctor counts the error"

echo ""
echo "Test 33: config validation warnings"
cat >"$FIXTURES/bad.conf" <<'EOF'
# invalid test configuration
STRATPICK_FOO=1
STRATPICK_TIMEOUT=never
STRATPICK_LOG_MAX_KB=-5
EOF
out=$(env STRATPICK_CONFIG="$FIXTURES/bad.conf" \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --test 2>&1 || true)
assert_contains "$out" "config warnings:" "test mode shows config warnings"
assert_contains "$out" "unknown key STRATPICK_FOO" "unknown STRATPICK_ key is reported"
assert_contains "$out" "STRATPICK_TIMEOUT must be a non-negative integer" \
    "non-numeric timeout is reported"
assert_contains "$out" "STRATPICK_LOG_MAX_KB must be a non-negative integer" \
    "negative log size is reported"

out=$(env STRATPICK_CONFIG="$FIXTURES/missing.conf" \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --test 2>&1 || true)
assert_contains "$out" "file not found" "missing explicit config file is reported"

out=$(env STRATPICK_CONFIG="$FIXTURES/bad.conf" \
    HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_HOME/.config" XDG_STATE_HOME="$TEST_STATE" \
    STRATPICK_NVIDIA_VERSION_FILE="$NVIDIA_FILE" STRATPICK_LOG=none \
    STRATPICK_SESSION_STRATUM=arch \
    STRATPICK_DIRS="wayland|$FIXTURES/wayland-sessions" \
    "$PICKER" --doctor 2>&1 || true)
assert_contains "$out" "warn  config" "doctor reports config warnings"
assert_contains "$out" "unknown key STRATPICK_FOO" "doctor shows the unknown key"

echo ""
echo "Test 34: man page version matches VERSION"
manver=$(sed -n '1s/.*stratpick \([0-9][0-9.]*\)".*/\1/p' \
    "$PROJECT_ROOT/docs/stratpicker.1")
assert_eq "$manver" "$(cat "$PROJECT_ROOT/VERSION")" \
    "man page version matches VERSION"

# Summary
echo ""
echo "=== Summary ==="
printf '  Passed: %d\n' "$PASS"
printf '  Failed: %d\n' "$FAIL"
if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
