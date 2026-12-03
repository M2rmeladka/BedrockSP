# Bedrock tty session picker.
# Runs only for a real console login on tty1, before any graphical session
# exists. The picker itself lets you choose a DE/WM or press q for a shell.
# STRATPICK_ACTIVE prevents a second picker when a session helper such as
# niri-session re-execs a login shell to import the user environment.
if status is-login; and test -z "$WAYLAND_DISPLAY"; and test -z "$DISPLAY"; and test -z "$STRATPICK_ACTIVE"
    if test "$XDG_VTNR" = 1
        /usr/local/bin/stratpicker
    end
end
