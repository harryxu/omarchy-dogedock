#!/usr/bin/env python3
"""Read physical keyboards and manage per-device Hyprland keymaps."""

from collections import Counter
from contextlib import suppress
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


KEYS = {
    "caps": ("CAPS",),
    "control": ("LCTL", "RCTL"),
    "alt": ("LALT", "RALT"),
    "super": ("LWIN", "RWIN"),
}
FUNCTIONS = {
    "caps": ("Caps_Lock", "Lock", "LockMods"),
    "control": ("Control", "Control", "SetMods"),
    "alt": ("Alt", "Mod1", "SetMods"),
    "super": ("Super", "Mod4", "SetMods"),
}
KEY = re.compile(r"^\tkey <([^>]+)>[ \t]+\{(.*?)\};", re.MULTILINE | re.DOTALL)
MODMAP = re.compile(r"^\tmodifier_map (\w+) \{ ([^}]+) \};", re.MULTILINE)
STATE_HEADER = b"-- harryxu.modifier-keys "
INCLUDE_MARKER = b" -- harryxu.modifier-keys"


def command(*args, stdin=None):
    result = subprocess.run(args, input=stdin, capture_output=True, text=True, timeout=5)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip() or f"{args[0]} failed")
    return result.stdout


def hypr(*args):
    return command("hyprctl", *args).strip()


def compositor_devices():
    return json.loads(hypr("-j", "devices"))


def internal_name(name):
    return name.translate(str.maketrans(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZ ,\n", "abcdefghijklmnopqrstuvwxyz---"
    ))


def is_apple_keyboard(device):
    with suppress(OSError):
        vendor = (device / "id/vendor").read_text().strip()
        # Apple uses 05ac on USB and either 05ac or 004c on Bluetooth (0005).
        return vendor == "05ac" or (
            vendor == "004c" and (device / "id/bustype").read_text().strip() == "0005"
        )
    return False


def physical_devices(input_path=Path("/sys/class/input")):
    devices = {}
    for event in input_path.glob("event*"):
        if "/devices/virtual/input/" in str(event.resolve()):
            continue
        device = event / "device"
        try:
            bits = (device / "capabilities/key").read_text().split()
            # KEY_ENTER (28), KEY_A (30), and at least one left modifier.
            low = int(bits[-1], 16)
            typing_keys = (1 << 28) | (1 << 30)
            if low & typing_keys != typing_keys:
                continue
            if not low & ((1 << 29) | (1 << 56) | (1 << 58)):
                continue
            label = (device / "name").read_text().rstrip("\n")
        except (OSError, ValueError, IndexError):
            continue
        if label:
            devices[internal_name(label)] = {"label": label, "apple": is_apple_keyboard(device)}
    return devices


def physical_keyboards(devices, physical):
    keyboards = {}
    for keyboard in devices["keyboards"]:
        name = keyboard["name"]
        base = name if name in physical else re.sub(r"-[1-9][0-9]*$", "", name)
        if base in physical:
            keyboards[name] = keyboard | physical[base]
    counts = Counter(keyboard["label"] for keyboard in keyboards.values())
    for name, keyboard in keyboards.items():
        if counts[keyboard["label"]] > 1:
            keyboard["label"] = f'{keyboard["label"]} ({name})'
    return dict(sorted(keyboards.items(), key=lambda item: item[1]["label"].casefold()))


def compile_keymap(keyboard, base_file):
    args = ["xkbcli", "compile-keymap", "--output-format", "2"]
    if base_file:
        return command(*args, "--from-xkb", str(base_file))
    return command(*args, *(f"--{name}={keyboard[name]}" for name in
                            ("rules", "model", "layout", "variant", "options")))


def key_definitions(keymap):
    return {match[1]: match[2] for match in KEY.finditer(keymap)}


def base_mapping(keymap):
    definitions = key_definitions(keymap)
    symbols = {symbol: role for role, (name, _, _) in FUNCTIONS.items()
               for symbol in (name, name + "_L", name + "_R")}
    result = {}
    for role, (left, *_) in KEYS.items():
        # Serialized symbols list the unshifted symbol of the first group first.
        first = re.search(r"\[\s*(\w+)", re.sub(r"(?:symbols|actions|type)\[\d+\]", "",
                                                  definitions.get(left, "")))
        result[role] = symbols.get(first[1], "") if first else ""
    return result


def remap(keymap, overrides):
    updates = {key: (target, "_R" if key.startswith("R") else "_L")
               for source, target in overrides.items() for key in KEYS[source]}
    updates = {key: value for key, value in updates.items() if key in key_definitions(keymap)}
    if not updates:
        raise ValueError("The keymap has none of the selected physical keys")

    def replace_key(match):
        key = match[1]
        if key not in updates:
            return match[0]
        role, side = updates[key]
        symbol, modifier, action = FUNCTIONS[role]
        symbol += "" if role == "caps" else side
        return (f'\tkey <{key}> {{ type="ONE_LEVEL", repeat=No, '
                f'symbols[1]=[ {symbol} ], actions[1]=[ {action}(modifiers={modifier}) ] }};')

    def replace_modmap(match):
        keys = [key for key in match[2].split(", ") if key[1:-1] not in updates]
        keys.extend(f"<{key}>" for key, (role, _) in updates.items() if FUNCTIONS[role][1] == match[1])
        return f"\tmodifier_map {match[1]} {{ {', '.join(keys)} }};" if keys else ""

    keymap = KEY.sub(replace_key, keymap)
    # Put reassigned keys in the real modifier map as well as giving them an action.
    present = {match[1] for match in MODMAP.finditer(keymap)}
    keymap = MODMAP.sub(replace_modmap, keymap)
    missing = {}
    for key, (role, _) in updates.items():
        modifier = FUNCTIONS[role][1]
        if modifier not in present:
            missing.setdefault(modifier, []).append(f"<{key}>")
    if missing:
        end = keymap.rindex("};", 0, keymap.rindex("};"))
        entries = "".join(f"\tmodifier_map {mod} {{ {', '.join(keys)} }};\n"
                          for mod, keys in missing.items())
        keymap = keymap[:end] + entries + keymap[end:]
    return command("xkbcli", "compile-keymap", "--from-xkb", "-", "--output-format", "2", stdin=keymap)


def lua_string(value):
    return '"' + "".join(
        "\\" + char if char in '\\"' else f"\\{ord(char):03d}" if ord(char) < 32 else char
        for char in value
    ) + '"'


def atomic_write(path, content):
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix="." + path.name + ".", delete=False) as stream:
        temporary = Path(stream.name)
        try:
            stream.write(content)
            if path.exists():
                os.fchmod(stream.fileno(), path.stat().st_mode & 0o777)
            stream.flush()
            os.fsync(stream.fileno())
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


class Settings:
    def __init__(self, config_home):
        self.directory = config_home / "hypr"
        self.main = self.directory / "hyprland.lua"
        self.module = self.directory / "modifier-keys.lua"
        self.keymaps = self.directory / "modifier-keys"

    def read(self):
        if not self.module.exists():
            return {}, None
        content = self.module.read_bytes()
        first = content.split(b"\n", 1)[0]
        if not first.startswith(STATE_HEADER):
            raise ValueError("The Hyprland modifier-keys.lua file belongs to another configuration")
        state = json.loads(first.removeprefix(STATE_HEADER))
        for entry in state.values():
            if not re.fullmatch(r"[0-9a-f]{64}\.xkb", entry["keymap"]):
                raise ValueError("Invalid generated keymap name")
            validate_mapping(entry["overrides"])
        return state, content

    def snapshot(self):
        state, _ = self.read()
        base_file = self.base_file()
        keyboards = physical_keyboards(compositor_devices(), physical_devices())
        cache = {}
        rows = []
        for name, keyboard in keyboards.items():
            signature = tuple(keyboard[key] for key in ("rules", "model", "layout", "variant", "options"))
            if signature not in cache:
                cache[signature] = base_mapping(compile_keymap(keyboard, base_file))
            rows.append({
                "name": name,
                "label": keyboard["label"],
                "apple": keyboard["apple"],
                "defaults": cache[signature],
                "overrides": state.get(name, {}).get("overrides", {}),
            })
        return {"keyboards": rows}

    def base_file(self):
        path = json.loads(hypr("-j", "getoption", "input:kb_file"))["str"]
        return self.directory / Path(path).expanduser() if path and path != "[[EMPTY]]" else None

    def render(self, state):
        lines = [STATE_HEADER.decode() + json.dumps(state, ensure_ascii=True, sort_keys=True)]
        for name, entry in sorted(state.items()):
            path = str(self.keymaps / entry["keymap"])
            lines.append(f"hl.device({{ name = {lua_string(name)}, kb_file = {lua_string(path)} }})")
        return ("\n".join(lines) + "\n").encode()

    def reload(self, baseline):
        if hypr("reload") != "ok":
            raise RuntimeError("Hyprland declined the configuration reload")
        errors = hypr("configerrors")
        if errors and errors != baseline:
            raise RuntimeError(errors)

    def append_include(self, old_main, include):
        addition = b"\n" + include + b"\n"
        expected = old_main + addition
        syntax = subprocess.run(["luac", "-p", "-"], input=expected, capture_output=True, timeout=5)
        if syntax.returncode:
            raise RuntimeError(syntax.stderr.decode(errors="replace").strip() or "Invalid Hyprland Lua configuration")

        with tempfile.NamedTemporaryFile(dir=self.keymaps, prefix="hyprland.lua.backup-", delete=False) as backup:
            backup.write(old_main)
            backup.flush()
            os.fsync(backup.fileno())

        # An editor may ignore our lock. Append to the open inode without
        # replacing the user's file, even if it changes after the snapshot check.
        with os.fdopen(os.open(self.main, os.O_RDWR | os.O_APPEND), "r+b", buffering=0) as main:
            fd = main.fileno()
            if main.read() != old_main or not os.path.samestat(os.fstat(fd), self.main.stat()):
                raise RuntimeError("Hyprland configuration changed while saving")
            if os.write(fd, addition) != len(addition):
                raise OSError("Could not append the full Modifier Keys include to Hyprland configuration")
            os.fsync(fd)
            if self.main.read_bytes() != expected:
                raise RuntimeError("Hyprland configuration changed while saving")

    def save(self, changes):
        self.keymaps.mkdir(exist_ok=True)
        with (self.keymaps / ".lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.save_locked(changes)

    def save_locked(self, changes):
        previous, old_module = self.read()
        devices = compositor_devices()
        keyboards = physical_keyboards(devices, physical_devices())
        for name, overrides in changes.items():
            if name not in keyboards:
                raise ValueError(f"Keyboard is no longer connected: {name}")
            validate_mapping(overrides)

        old_main = self.main.read_bytes()
        state = previous.copy()
        base_file = self.base_file()
        for name, overrides in changes.items():
            if not overrides:
                state.pop(name, None)
                continue
            keymap = remap(compile_keymap(keyboards[name], base_file), overrides).encode()
            filename = hashlib.sha256(keymap).hexdigest() + ".xkb"
            if not (self.keymaps / filename).exists():
                atomic_write(self.keymaps / filename, keymap)
            state[name] = {"overrides": overrides, "keymap": filename}

        new_module = self.render(state)
        include = f"dofile({lua_string(str(self.module))})".encode() + INCLUDE_MARKER
        needs_include = bool(state) and include not in old_main.splitlines()
        if (old_module == new_module and not needs_include) or (not state and old_module is None):
            return

        baseline = hypr("configerrors")
        rollback_module = old_module if old_module is not None else self.render({})
        if needs_include:
            # A newly appended include can safely remain after a failed save.
            if old_module is None:
                atomic_write(self.module, rollback_module)
            self.append_include(old_main, include)
        try:
            atomic_write(self.module, new_module)
            self.reload(baseline)
            if state and include not in self.main.read_bytes().splitlines():
                raise RuntimeError("Hyprland configuration changed while saving")
        except (OSError, RuntimeError, subprocess.SubprocessError):
            atomic_write(self.module, rollback_module)
            self.reload(baseline)
            raise

        # Reload can reset the layout group on remapped devices. Keep the pre-save group.
        for name in changes:
            active = keyboards[name].get("active_layout_index", 0)
            if isinstance(active, int) and active > 0:
                with suppress(RuntimeError, subprocess.SubprocessError):
                    hypr("switchxkblayout", name, str(active))
        retained = {entry["keymap"] for entry in state.values()}
        for entry in previous.values():
            if entry["keymap"] not in retained:
                with suppress(OSError):
                    (self.keymaps / entry["keymap"]).unlink(missing_ok=True)


def validate_mapping(mapping):
    if not isinstance(mapping, dict) or any(key not in KEYS or value not in FUNCTIONS
                                             for key, value in mapping.items()):
        raise ValueError("Invalid modifier mapping")


def main():
    config = Path(os.environ.get("XDG_CONFIG_HOME") or "")
    settings = Settings(config if config.is_absolute() else Path.home() / ".config")
    try:
        if sys.argv[1:] == ["list"]:
            print(json.dumps(settings.snapshot()))
        elif len(sys.argv) == 3 and sys.argv[1] == "save":
            settings.save(json.loads(sys.argv[2]))
        else:
            raise ValueError("Expected list or save")
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError, TypeError, KeyError, AttributeError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
