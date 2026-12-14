# Same PATH additions as .zshrc, so sway and what it launches can find them
export PATH="$HOME/.local/xonsh-env/xbin:$HOME/.cargo/bin:$HOME/.opencode/bin:$HOME/.local/bin:$PATH:$HOME/.spicetify"

# Start sway after logging in on tty1
if [[ -z $WAYLAND_DISPLAY && $XDG_VTNR -eq 1 ]]; then
  exec "$HOME/.local/bin/sway" --unsupported-gpu
fi
