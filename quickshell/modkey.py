#!/usr/bin/env python3
"""Tells the bar when Super goes down or up ("down", "up"), and when another
key is pressed while it's held ("key"), for its overview: niri doesn't say.
Reads every keyboard's events (the user is in the input group), kanata's
virtual one included, and never prints which key it was."""

import os
import re
import select
import struct
import sys
import time

EVENT = struct.Struct("llHHi")
EV_KEY = 1
SUPER = {125, 126}  # KEY_LEFTMETA, KEY_RIGHTMETA
# Codes past this are buttons (mouse, ...), not keys.
LAST_KEY = 0xFF


def keyboards():
    """The event devices of everything that has keys."""
    with open("/proc/bus/input/devices") as devices:
        blocks = devices.read().split("\n\n")
    found = set()
    for block in blocks:
        handlers = re.search(r"^H: Handlers=(.*)$", block, re.M)
        if handlers and "kbd" in handlers.group(1).split():
            found.update("/dev/input/" + h for h in handlers.group(1).split() if h.startswith("event"))
    return found


def say(word):
    print(word, flush=True)


def main():
    open_devices = {}  # fd -> path
    held = set()  # fds with Super down
    last_scan = 0.0
    while True:
        # Keyboards come and go (kanata restarting, one plugged in).
        if time.monotonic() - last_scan > 2:
            last_scan = time.monotonic()
            wanted = keyboards()
            for path in wanted - set(open_devices.values()):
                try:
                    open_devices[os.open(path, os.O_RDONLY | os.O_NONBLOCK)] = path
                except OSError:
                    pass
        ready, _, _ = select.select(list(open_devices), [], [], 2)
        for fd in ready:
            try:
                data = os.read(fd, EVENT.size * 64)
            except OSError:
                del open_devices[fd]
                if fd in held:
                    held.discard(fd)
                    if not held:
                        say("up")
                os.close(fd)
                continue
            for i in range(0, len(data) - EVENT.size + 1, EVENT.size):
                _, _, kind, code, value = EVENT.unpack_from(data, i)
                if kind != EV_KEY or code > LAST_KEY or value == 2:
                    continue
                if code in SUPER:
                    was = bool(held)
                    (held.add if value else held.discard)(fd)
                    if bool(held) != was:
                        say("down" if held else "up")
                elif value == 1 and held:
                    say("key")


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
