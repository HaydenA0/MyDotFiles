#!/bin/sh
# Select a region (Esc cancels) and annotate in swappy.
# Swappy's Save button writes into a staging dir (see ~/.config/swappy/config);
# if a file shows up there, ask where to put it.
region=$(slurp) || exit 0

stage="$XDG_RUNTIME_DIR/swappy"
rm -rf "$stage"
mkdir -p "$stage"
trap 'rm -rf "$stage"' EXIT

grim -g "$region" - | swappy -f -

shot=$(ls -t "$stage"/*.png 2>/dev/null | head -n1)
[ -n "$shot" ] || exit 0

# Start in the last folder used, falling back to ~/Pictures/Screenshots
state="${XDG_STATE_HOME:-$HOME/.local/state}/screenshot-last-dir"
dir=$(cat "$state" 2>/dev/null)
[ -d "$dir" ] || { dir="$HOME/Pictures/Screenshots"; mkdir -p "$dir"; }
dest=$(zenity --file-selection --save \
    --title="Save screenshot" \
    --filename="$dir/$(basename "$shot")" \
    --file-filter="PNG | *.png") || exit 0

case "$dest" in *.png) ;; *) dest="$dest.png" ;; esac
mv "$shot" "$dest" || exit 1
mkdir -p "$(dirname "$state")"
dirname "$dest" > "$state"
