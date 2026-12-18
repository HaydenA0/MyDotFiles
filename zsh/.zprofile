# Same PATH additions as .zshrc, so sway and what it launches can find them
export PATH="$HOME/.local/xonsh-env/xbin:$HOME/.cargo/bin:$HOME/.opencode/bin:$HOME/.local/bin:$PATH:$HOME/.spicetify"

# Start sway after logging in on tty1, if it's installed: without it, exec
# would fail and end the login shell, back to the login prompt in a loop
# if [[ -z $WAYLAND_DISPLAY && $XDG_VTNR -eq 1 && -x $HOME/.local/bin/sway ]]; then
#   exec "$HOME/.local/bin/sway" --unsupported-gpu
# fi
# -------------------------------------------------------------------------------
if [[ -z $WAYLAND_DISPLAY && $XDG_VTNR -eq 1 && -x $HOME/.local/bin/sway ]]; then
  exec /home/anasr/.local/bin/sway
fi
