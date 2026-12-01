# Bedrock tty session picker.
# Runs only for a real console login on tty1, before any graphical session
# exists. The picker itself lets you choose a DE/WM or press q for a shell.
if status is-login; and test -z "$WAYLAND_DISPLAY"; and test -z "$DISPLAY"
    if test "$XDG_VTNR" = 1
        /usr/local/bin/stratpick
    end
end
