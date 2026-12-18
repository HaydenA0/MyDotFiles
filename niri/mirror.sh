#!/bin/sh
# Shows the focused screen on every other one (a projector), or stops if
# that's already on.
pkill -x wl-mirror && exit 0
focused=$(niri msg -j focused-output | jq -r '.name')
niri msg -j outputs | jq -r --arg focused "$focused" \
  'to_entries[] | select(.value.logical != null and .key != $focused) | .key' |
  while read -r output; do
    wl-mirror --fullscreen-output "$output" "$focused" &
  done
