# Same PATH additions as .zshrc, so niri and what it launches can find them
export PATH="$HOME/.local/xonsh-env/xbin:$HOME/.cargo/bin:$HOME/.opencode/bin:$HOME/.local/bin:$PATH:$HOME/.spicetify"

# Start niri after logging in on tty1, if it's installed: without it, exec
# would fail and end the login shell, back to the login prompt in a loop
#if [[ -z $WAYLAND_DISPLAY && $XDG_VTNR -eq 1 ]] && command -v niri-session >/dev/null; then
#  exec "$HOME/.config/niri/start"
#fi
