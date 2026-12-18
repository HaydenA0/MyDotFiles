#!/bin/sh
# Shows the focused screen on every other one (a projector), or stops if
# that's already on.
pkill -x wl-mirror && exit 0
focused=$(swaymsg -t get_outputs | jq -r '.[] | select(.focused) | .name')
swaymsg -t get_outputs | jq -r --arg focused "$focused" \
  '.[] | select(.active and .name != $focused) | .name' |
  while read -r output; do
    wl-mirror --fullscreen-output "$output" "$focused" &
  done
