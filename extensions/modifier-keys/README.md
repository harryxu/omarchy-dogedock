# Modifier Keys

Modifier Keys adds a settings page to DogeDock. Select a physical keyboard and assign Caps Lock, Control, Alt, or Super to any of the four source keys. Apple keyboards show Option and Command based on the selected keyboard's hardware ID. Other keyboards show Alt and Win. The mapping menus use Alt and Super for every keyboard.

## Add to DogeDock

Requires DogeDock, Hyprland with Lua configuration, Python 3, and `xkbcli` from `libxkbcommon`.

1. Open **DogeDock Settings → Extensions** and enable **Modifier Keys**.
2. Open **Modifier Keys** from the sidebar or use its **Settings** button under **Extensions**.
3. If the page shows **Copy load line**, add that line after your keyboard settings and before any final `return` in the indicated `hyprland.lua` file. Save it and refresh the keyboard list. Existing Modifier Keys load lines continue to work.

## Apply or restore mappings

- Choose a keyboard and edit its mappings. Switching keyboards keeps your changes until you click **Apply** or leave the page.
- Click **Restore Defaults**, then **Apply**, to remove the selected keyboard's overrides and return to its Hyprland mapping.
- Refresh the list after connecting or disconnecting a keyboard.

Mapping Control, Alt, or Super changes both physical sides. Mapping Alt also replaces Right Alt's AltGr behavior on layouts that use it. The generated keymap carries over other keys and layout groups from the keyboard's XKB settings when you apply a mapping. If you use a custom per-device `kb_file`, manage that keyboard in Hyprland, whose IPC only exposes the global `kb_file`. Hyprland identifies devices by name and can renumber identical keyboards after reconnecting them.

The extension writes device rules to `$XDG_CONFIG_HOME/hypr/modifier-keys.lua` and keymaps to `$XDG_CONFIG_HOME/hypr/modifier-keys/`. With `XDG_CONFIG_HOME` unset, these paths are under `~/.config`. Hyprland loads the generated rules at startup. If a reload fails, the extension restores the previous device rules.

Disabling the extension in DogeDock preserves applied mappings. To remove all of its mappings, remove the marked `dofile` line in `hyprland.lua`, run `hyprctl reload` and `hyprctl configerrors`, then remove `hypr/modifier-keys.lua` and any generated keymaps you no longer need.

From the checkout root, run `/usr/bin/python -B extensions/modifier-keys/test_modifier_keys.py` to check key actions and configuration writes.
