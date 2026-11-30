from contextlib import contextmanager
import ctypes
from itertools import product
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import ModifierKeys as modifier


def keyboard(name, options=""):
    return {
        "name": name, "rules": "", "model": "", "layout": "us,de",
        "variant": "", "options": options, "active_layout_index": 0,
    }


class ModifierKeysTest(unittest.TestCase):
    def test_apple_keyboard_hardware_ids(self):
        with tempfile.TemporaryDirectory() as directory:
            device = Path(directory)
            ids = device / "id"
            ids.mkdir()
            for vendor, bus, apple in [
                ("05ac", "0003", True),
                ("05ac", "0005", True),
                ("004c", "0005", True),
                ("004c", "0003", False),
                ("245a", "0005", False),
            ]:
                with self.subTest(vendor=vendor, bus=bus):
                    (ids / "vendor").write_text(vendor + "\n")
                    (ids / "bustype").write_text(bus + "\n")
                    self.assertEqual(modifier.is_apple_keyboard(device), apple)
            (ids / "vendor").unlink()
            self.assertFalse(modifier.is_apple_keyboard(device))

    def test_xkb_actions_and_layout_groups(self):
        lib = ctypes.CDLL("libxkbcommon.so.0")
        pointer, uint, string = ctypes.c_void_p, ctypes.c_uint, ctypes.c_char_p
        for name, result, arguments in [
            ("xkb_context_new", pointer, [uint]),
            ("xkb_context_unref", None, [pointer]),
            ("xkb_keymap_new_from_string", pointer, [pointer, string, uint, uint]),
            ("xkb_keymap_key_by_name", uint, [pointer, string]),
            ("xkb_keymap_unref", None, [pointer]),
            ("xkb_state_new", pointer, [pointer]),
            ("xkb_state_update_key", uint, [pointer, uint, uint]),
            ("xkb_state_serialize_mods", uint, [pointer, uint]),
            ("xkb_state_key_get_one_sym", uint, [pointer, uint]),
            ("xkb_state_update_mask", uint, [pointer, uint, uint, uint, uint, uint, uint]),
            ("xkb_state_unref", None, [pointer]),
        ]:
            function = getattr(lib, name)
            function.restype = result
            function.argtypes = arguments

        context = lib.xkb_context_new(0)
        self.addCleanup(lib.xkb_context_unref, context)
        base = modifier.compile_keymap(keyboard("example", "altwin:swap_alt_win"), None)
        self.assertEqual(modifier.base_mapping(base), {
            "caps": "caps", "control": "control", "alt": "super", "super": "alt",
        })
        masks = {"caps": 2, "control": 4, "alt": 8, "super": 64}
        for source, target in product(modifier.KEYS, modifier.FUNCTIONS):
            with self.subTest(source=source, target=target):
                text = modifier.remap(base, {source: target})
                with self.keymap(lib, context, text) as keymap:
                    for physical in modifier.KEYS[source]:
                        state = lib.xkb_state_new(keymap)
                        try:
                            code = lib.xkb_keymap_key_by_name(keymap, physical.encode())
                            lib.xkb_state_update_key(state, code, 1)
                            self.assertEqual(lib.xkb_state_serialize_mods(state, 1) & 255, masks[target])
                            lib.xkb_state_update_key(state, code, 0)
                            self.assertEqual(lib.xkb_state_serialize_mods(state, 4) & 255,
                                             2 if target == "caps" else 0)
                            if target == "caps":
                                lib.xkb_state_update_key(state, code, 1)
                                lib.xkb_state_update_key(state, code, 0)
                                self.assertEqual(lib.xkb_state_serialize_mods(state, 4) & 255, 0)
                            lib.xkb_state_update_mask(state, 0, 0, 0, 0, 0, 1)
                            letter = lib.xkb_keymap_key_by_name(keymap, b"AD06")
                            self.assertEqual(lib.xkb_state_key_get_one_sym(state, letter), ord("z"))
                        finally:
                            lib.xkb_state_unref(state)

    @staticmethod
    @contextmanager
    def keymap(lib, context, text):
        compiled = lib.xkb_keymap_new_from_string(context, text.encode(), 2, 0)
        if not compiled:
            raise AssertionError("libxkbcommon could not load the generated map")
        try:
            yield compiled
        finally:
            lib.xkb_keymap_unref(compiled)

    def test_persist_two_keyboards_and_roll_back_a_failed_reset(self):
        with tempfile.TemporaryDirectory(prefix="modifier keys ") as directory:
            settings = modifier.Settings(Path(directory))
            settings.directory.mkdir()
            original = b'hl.device({ name = "one", kb_layout = "us,de" })\n'
            settings.main.write_bytes(original)

            def hypr(*args):
                if args == ("-j", "getoption", "input:kb_file"):
                    return '{"str":"[[EMPTY]]"}'
                if args == ("configerrors",):
                    return ""
                raise AssertionError(args)

            def verify(_baseline):
                modifier.command("Hyprland", "--verify-config", "--config", str(settings.main))

            devices = {"keyboards": [keyboard("one"), keyboard("two"), keyboard("power-button")]}
            physical = {"one": {"label": "Board 1", "apple": True},
                        "two": {"label": "Board 2", "apple": False}}
            with (patch.object(modifier, "compositor_devices", return_value=devices),
                  patch.object(modifier, "physical_devices", return_value=physical),
                  patch.object(modifier, "hypr", side_effect=hypr),
                  patch.object(settings, "reload", side_effect=verify) as reload_config):
                first = {"one": {"caps": "control"}, "two": {"alt": "super"}}
                settings.save(first)
                self.assertTrue(settings.main.read_bytes().startswith(original))
                self.assertEqual(settings.main.read_bytes().count(modifier.INCLUDE_MARKER), 1)
                backups = list(settings.keymaps.glob("hyprland.lua.backup-*"))
                self.assertEqual([path.read_bytes() for path in backups], [original])
                self.assertEqual({row["name"]: row["overrides"] for row in settings.snapshot()["keyboards"]},
                                 first)
                reload_config.side_effect = [RuntimeError("reload failed"), None]
                with self.assertRaisesRegex(RuntimeError, "reload failed"):
                    settings.save({"one": {}})
                self.assertEqual({name: entry["overrides"] for name, entry in settings.read()[0].items()},
                                 first)
                reload_config.side_effect = verify
                settings.save({"one": {}})
                self.assertEqual(set(settings.read()[0]), {"two"})
                self.assertEqual(len(list(settings.keymaps.glob("*.xkb"))), 1)


if __name__ == "__main__":
    unittest.main()
