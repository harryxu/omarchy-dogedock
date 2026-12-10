#!/usr/bin/env python3
"""Replace commands that would touch the desktop or system Trash."""

import json
import os
from pathlib import Path
import sys
import time
from urllib.parse import unquote, urlsplit


root = Path(os.environ["DOGEDOCK_TEST_ROOT"])
command = Path(sys.argv[0]).name
args = sys.argv[1:]
count = root / "trash-count"

if command == "omarchy-shell":
    sys.exit(0)

if command == "hyprctl":
    if args == ["-j", "clients"]:
        print((root / "hyprland-clients.json").read_text())
    elif args == ["-j", "devices"]:
        print((root / "hyprland-keyboards.json").read_text())
    elif args == ["-j", "getoption", "input:kb_file"]:
        print('{"str":"[[EMPTY]]"}')
    elif args == ["reload"]:
        print("ok")
    elif args == ["configerrors"]:
        pass
    elif args == ["-j", "layers"]:
        print("{}")
    elif len(args) == 2 and args[0] == "eval":
        script = args[1]
        if "hl.window_rule" in script:
            name = "hyprland-settings.lua"
        elif "layer.opened" in script:
            name = "hyprland-dock-blur.lua"
        else:
            name = "hyprland-activation.lua"
        (root / name).write_text(script)
    else:
        sys.exit(f"Unexpected hyprctl command: {args}")
    sys.exit(0)

if command == "omarchy":
    if args == ["plugin", "list", "--json"]:
        print((root / "installed-plugins.json").read_text(), end="")
        sys.exit(0)
    if len(args) != 4 or args[:3] != ["theme", "bg", "set"] or not Path(args[3]).is_relative_to(root):
        sys.exit(f"Unexpected omarchy command: {args}")
    link = Path.home() / ".local/state/omarchy/current/background"
    link.parent.mkdir(parents=True, exist_ok=True)
    link.unlink(missing_ok=True)
    link.symlink_to(args[3])

if command == "gio":
    if args == ["info", "-a", "trash::item-count", "trash:///"]:
        print(f"  trash::item-count: {count.read_text()}")
        sys.exit(0)
    if args == ["monitor", "--dir=trash:///"]:
        while True:
            time.sleep(1)
    fixture_file = len(args) == 2 and args[0] == "open" and args[1].startswith("file:///") and (
        Path(unquote(urlsplit(args[1]).path)).is_relative_to(root)
    )
    if args == ["open", "trash:///"]:
        assert all(os.path.samefile(f"/proc/self/fd/{fd}", "/dev/null") for fd in (0, 1, 2)), (
            "The Trash opener must discard the file manager's output"
        )
    if fixture_file and Path(unquote(urlsplit(args[1]).path)).is_relative_to(root / "First # folder % ready"):
        assert all(os.path.samefile(f"/proc/self/fd/{fd}", "/dev/null") for fd in (0, 1, 2)), (
            "The file manager must not inherit the Dock opener's pipes"
        )
    if not fixture_file and args not in (["open", "trash:///"], ["trash", "--empty"]) and args[:2] != ["trash", "--"]:
        sys.exit(f"Unexpected gio command: {args}")

if command == "folio":
    assert all(os.path.samefile(f"/proc/self/fd/{fd}", "/dev/null") for fd in (0, 1, 2)), (
        "Folio must not inherit the Trash opener's pipes"
    )

with (root / "calls.jsonl").open("a", encoding="utf-8") as calls:
    calls.write(json.dumps([command, *args]) + "\n")

if command == "gdbus":
    sys.exit(1)

if command == "gio" and args == ["open", "trash:///"]:
    sys.exit("Could not open trash:/// in the test file manager")

if command == "gio" and args == ["trash", "--empty"]:
    count.write_text("0")
elif command == "gio" and args[:2] == ["trash", "--"]:
    count.write_text("1")
    if "file:///example/failed" in args:
        sys.exit("Permission denied: <failed>")
