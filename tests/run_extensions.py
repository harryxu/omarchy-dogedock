"""Run DogeDock integration tests against an isolated Quickshell instance."""

import base64
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

from gi.repository import Gio


REPO = Path(__file__).resolve().parents[1]
TESTS = REPO / "tests"


def external_entry(root, **settings):
    return {"path": str(root / "Multi"), "enabled": False, "settings": {
        "names": ["First", "Second"], "show": "wrong", "future": "preserve this", **settings,
    }}


def write_json(path, value):
    path.write_text(json.dumps(value) + "\n", encoding="utf-8")


def prepare_fixture(root):
    # Substitute compositor surfaces in the fixture only. The Dock window and
    # service, launcher, settings, and extensions run as QML.
    plugin = root / "DogeDock"
    plugin.mkdir()
    for filename in (
        "Dock.qml", "DockBlur.js", "DockModel.js", "DockSettings.qml", "DockExtensions.qml", "ExtensionSettingsModel.js", "IconGeometry.js",
        "DockFileDrop.qml", "DockToolTip.qml", "DockAppIcon.qml", "DockExtensionIcon.qml", "FileDrop.py",
        "PanelBlur.js", "ForceQuit.py", "DockForceQuit.qml", "AppImages.py", "DockAppImageLauncher.qml", "DesktopLauncher.py",
    ):
        shutil.copy2(REPO / filename, plugin / filename)
    dock_file = plugin / "Dock.qml"
    dock = dock_file.read_text(encoding="utf-8")
    assert dock.count("Hyprland.toplevels.values") == 1, "Update the Dock window list fixture"
    dock = dock.replace("  property var manifest: null",
                        "  property var manifest: null\n  property var testToplevels: []\n  signal testHyprlandEvent(var event)")
    dock = dock.replace("target: Hyprland\n    function onRawEvent", "target: root\n    function onTestHyprlandEvent")
    dock_file.write_text(dock.replace("Hyprland.toplevels.values", "root.testToplevels"), encoding="utf-8")
    app_images = plugin / "AppImages.py"
    app_images.write_text(app_images.read_text(encoding="utf-8").replace(
        'Path("/proc")', f"Path({str(root / 'proc')!r})",
    ), encoding="utf-8")
    bundle = root / ".mount_portable editor"
    bundle.mkdir()
    no_icon_bundle = root / ".mount_no_icon"
    no_icon_bundle.mkdir()
    (no_icon_bundle / "AppRun").touch()
    for pid, executable in ((101, bundle / "portable-editor"), (102, root / "background-helper"),
                            (103, no_icon_bundle / "portable-no-icon")):
        process = root / "proc" / str(pid)
        process.mkdir(parents=True)
        (process / "exe").symlink_to(executable)
    (bundle / "AppRun").touch()
    (bundle / "portable-editor.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Portable Editor\nExec=AppRun\n", encoding="utf-8",
    )
    image = root / "Portable # Editor 100%.AppImage"
    image.write_bytes(b"\x7fELF\0\0\0\0AI\x02")
    image.chmod(0o755)
    (root / "proc/103/environ").write_bytes(os.fsencode(f"APPDIR={no_icon_bundle}\0APPIMAGE={image}\0"))
    process = root / "proc/101"
    (process / "environ").write_bytes(b"")
    (process / "cwd").symlink_to(root, target_is_directory=True)
    mount = str(bundle).replace(" ", r"\040")
    source = image.name.replace(" ", r"\040")
    (process / "mountinfo").write_text(
        f"286 201 0:91 / {mount} ro - fuse.AppImage {source} ro\n", encoding="utf-8",
    )
    surfaces = plugin / "test_surfaces"
    surfaces.mkdir()
    shutil.copy2(TESTS / "DockSurface.qml", surfaces / "DockSurface.qml")
    dock_window = (REPO / "DockWindow.qml").read_text(encoding="utf-8")
    dock_window = 'import "test_surfaces" as TestSurfaces\n' + dock_window.replace("PanelWindow {", "TestSurfaces.DockSurface {")
    dock_window = dock_window.replace("    id: backdropLoader\n", '    id: backdropLoader\n    objectName: "dockBackdrop"\n')
    dock_window = re.sub(
        r'(?m)^ {2,4}(?:WlrLayershell\.\w+:|BackgroundEffect\.blurRegion:|HyprlandWindow\.opacity:|'
        r'visible: window\.surfacesReady|onBackingWindowVisibleChanged:|color: "transparent"|exclusionMode:|'
        r'anchors \{ top: true;|mask: Region \{\}).*$',
        "", dock_window,
    )
    dock_window = re.sub(
        r"(?ms)^  (?:anchors|mask: Region|HyprlandFocusGrab) \{.*?^  \}|^    margins \{.*?^    \}",
        "", dock_window,
    )
    dock_window, shown_count = re.subn(
        r"(?m)^  readonly property bool shown: .+$", "  readonly property bool shown: present", dock_window,
    )
    assert shown_count == 1, "Update the Dock visibility fixture"
    (plugin / "DockWindow.qml").write_text(dock_window, encoding="utf-8")
    app_grid = (REPO / "AppGrid.qml").read_text(encoding="utf-8")
    app_grid = app_grid.replace("PanelWindow {", "FloatingWindow {")
    app_grid = re.sub(
        r"(?m)^    (?:anchors \{ left: true; top: true \}|(?:margins\.\w+|WlrLayershell\.\w+|exclusionMode):.*)\n",
        "", app_grid,
    )
    app_grid = re.sub(r"(?ms)^    HyprlandFocusGrab \{.*?^    \}\n", "", app_grid)
    (plugin / "AppGrid.qml").write_text(app_grid, encoding="utf-8")
    for directory in ("settings", "extensions"):
        shutil.copytree(REPO / directory, plugin / directory)
    modifier_extension = plugin / "extensions/modifier-keys/ModifierKeys.py"
    modifier_extension.write_text(modifier_extension.read_text(encoding="utf-8").replace(
        'Path("/sys/class/input")', 'Path(os.environ["DOGEDOCK_TEST_ROOT"]) / "keyboards"',
    ), encoding="utf-8")
    keyboards = []
    for index, (label, vendor) in enumerate((("First Keyboard", "05ac"), ("Second Keyboard", "245a"))):
        device = root / "keyboards" / f"event{index}" / "device"
        (device / "capabilities").mkdir(parents=True)
        (device / "id").mkdir()
        (device / "id/vendor").write_text(vendor + "\n", encoding="utf-8")
        (device / "name").write_text(label + "\n", encoding="utf-8")
        (device / "capabilities/key").write_text("74000000\n", encoding="utf-8")
        keyboards.append({"name": label.lower().replace(" ", "-"), "rules": "", "model": "",
                          "layout": "us", "variant": "", "options": ""})
    write_json(root / "hyprland-keyboards.json", {"keyboards": keyboards})
    for name in ("DockForceQuit.qml", "DockAppImageLauncher.qml", "extensions/trash/TrashConfirmation.qml"):
        path = plugin / name
        dialog = path.read_text(encoding="utf-8").replace("PanelWindow {", "FloatingWindow {")
        dialog = re.sub(r"(?m)^ +(?:WlrLayershell\.\w+|exclusionMode):.*\n", "", dialog)
        dialog = re.sub(r"(?ms)^( +)HyprlandFocusGrab \{.*?^\1\}\n", "", dialog)
        path.write_text(dialog, encoding="utf-8")
    copy_helper = plugin / "extensions/folders/FolderCopy.py"
    copy_helper.write_text(
        copy_helper.read_text(encoding="utf-8").replace(
            'if __name__ == "__main__":',
            'if __name__ == "__main__":\n    assert len(sys.argv) == 1, "Copy paths must stay out of argv"',
        ),
        encoding="utf-8",
    )

    shutil.copytree(REPO / "examples/helloext", root / "Hello # extension %")

    shutil.copytree(REPO / "examples/helloext", root / "Duplicate hello")

    custom_settings = root / "Custom settings"
    custom_settings.mkdir()
    write_json(custom_settings / "manifest.json", {
        "id": "example.custom-settings", "name": "Custom example", "entryPoint": "Custom.qml",
        "settingsPanel": True,
        "settings": [{"key": "flag", "label": "Inline flag", "type": "boolean", "default": True}],
    })
    (custom_settings / "Custom.qml").write_text(
        """pragma ComponentBehavior: Bound
import QtQuick
QtObject {
  id: extension
  required property var settings
  readonly property var icons: []
  readonly property Component settingsPanel: Component {
    Text { text: extension.settings.flag ? "Flag is enabled" : "Flag is disabled" }
  }
}
""",
        encoding="utf-8",
    )

    for name, manifest, entry_point in (
        ("First # extension", {"id": "example.first", "apiVersion": 1}, "Example.qml"),
        ("Duplicate", {"id": "example.first"}, "Example.qml"),
        ("Second", {"id": "example.second"}, "NoSettings.qml"),
        ("Reserved", {"id": "trash"}, "Example.qml"),
    ):
        directory = root / name
        directory.mkdir()
        write_json(directory / "manifest.json", {**manifest, "entryPoint": entry_point})
        shutil.copy2(TESTS / entry_point, directory / entry_point)

    for name, contents in (
        ("Bad JSON", "{"),
        ("Missing entry", json.dumps({"id": "missing-entry", "entryPoint": "Missing.qml"})),
        ("Traversal", json.dumps({"id": "traversal", "entryPoint": "../Example.qml"})),
    ):
        directory = root / name
        directory.mkdir()
        (directory / "manifest.json").write_text(contents, encoding="utf-8")

    invalid_icons = root / "Invalid icons"
    invalid_icons.mkdir()
    write_json(invalid_icons / "manifest.json", {"id": "example.invalid-icons", "entryPoint": "InvalidIcons.qml"})
    (invalid_icons / "InvalidIcons.qml").write_text(
        'import QtQml\nQtObject { property var icons; property string iconName: "folder" }\n',
        encoding="utf-8",
    )

    empty_settings = root / "Empty settings"
    empty_settings.mkdir()
    write_json(empty_settings / "manifest.json", {
        "id": "example.empty-settings", "entryPoint": "EmptySettings.qml", "settings": [],
    })
    (empty_settings / "EmptySettings.qml").write_text(
        """import QtQml
QtObject {
  required property var settings
  readonly property var icons: Object.keys(settings).length === 0 ? [{ id: "ready", iconName: "folder" }] : []
}
""",
        encoding="utf-8",
    )

    multi = root / "Multi"
    multi.mkdir()
    write_json(multi / "manifest.json", {
        "id": "example.multi", "name": "Multi Example", "entryPoint": "MultiIcon.qml",
        "settings": [
            {"key": "names", "label": "Icon names", "type": "string", "multiple": True, "default": []},
            {"key": "show", "label": "Show icons", "type": "boolean", "default": True},
            {"key": "limit", "label": "Icon limit", "type": "number", "default": 5},
            {"key": "palette", "label": "Palette", "type": "choice", "default": "warm",
             "options": [{"value": "warm", "label": "Warm"}, {"value": "cool", "label": "Cool"}]},
        ],
    })
    shutil.copy2(TESTS / "MultiIcon.qml", multi / "MultiIcon.qml")
    invalid = root / "Invalid settings"
    invalid.mkdir()
    write_json(invalid / "manifest.json", {
        "id": "example.invalid", "entryPoint": "MultiIcon.qml",
        "settings": [{"key": "invalid", "label": "Broken", "type": "number", "default": "oops"}],
    })
    shutil.copy2(TESTS / "MultiIcon.qml", invalid / "MultiIcon.qml")
    shutil.copytree(invalid, root / "Bad settings import")
    for name in ("First # folder % ready", "Second folder"):
        (root / name).mkdir()
    nested = root / "First # folder % ready" / "Nested # folder"
    nested.mkdir()
    (nested / "notes %20.txt").touch()
    (nested.parent / "top-level.txt").touch()
    (root / "Folder alias").symlink_to(nested.parent, target_is_directory=True)
    (root / "top-level.txt").write_text("same name, different file", encoding="utf-8")
    (root / "copy # 100%.txt").write_text("dropped file", encoding="utf-8")
    for index in range(60):
        (root / "Second folder" / f"Entry {index:02}.txt").touch()

    home = root / "home"
    config = home / ".config/omarchy/shell.json"
    config.parent.mkdir(parents=True)
    write_json(config, {
        "version": 1, "bar": {"layout": {section: [] for section in (
            "left", "centerBegin", "center", "centerEnd", "right",
        )}}, "plugins": [], "idle": {"lock": 300},
        "dock": {
            "position": "left", "pinned": ["example.desktop"],
            "sizeLevel": 5, "extensions": ["folders"],
        },
    })

    bin_dir = root / "bin"
    bin_dir.mkdir()
    for command in ("folio", "gdbus", "gio", "hyprctl", "notify-send", "omarchy", "omarchy-shell"):
        (bin_dir / command).symlink_to(TESTS / "fake_command.py")
    write_json(root / "hyprland-clients.json", [
        {"address": "0xb1", "focusHistoryID": 2},
        {"address": "0xb2", "focusHistoryID": 1},
        {"address": "0xa", "focusHistoryID": 0},
    ])
    wallpapers = root / "Pictures # 100%"
    wallpapers.mkdir()
    png = base64.b64decode(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGP4DwQACfsD/fteaysAAAAASUVORK5CYII="
    )
    subprocess.run([
        "/usr/bin/magick", "-size", "512x256", "xc:none", "-fill", "#b04020",
        "-draw", "rectangle 64,64 448,192", f"PNG32:{bundle / 'portable.png'}",
    ], check=True, timeout=5)
    (bundle / ".DirIcon").symlink_to("portable.png")
    for name in ("A # first.png", "B % second.PNG", "C third.png"):
        (wallpapers / name).write_bytes(png)
    (root / "Menu # image.png").write_bytes(png)
    (root / "Drop # image.png").write_bytes(png)
    (root / "Duplicate").mkdir(exist_ok=True)
    (root / "Duplicate" / "Current.PNG").write_bytes(png + b"duplicate")
    (root / "Menu # directory").mkdir()
    (root / "Menu # directory" / "Current.PNG").write_bytes(png)
    (wallpapers / "0 fake.png").write_text("Not an image", encoding="utf-8")
    (wallpapers / "Nested").mkdir()
    (wallpapers / "Nested" / "0 nested.png").write_bytes(png)
    (root / "trash-count").write_text("0", encoding="utf-8")
    (root / "résumé # notes.txt").write_text("Example text\n", encoding="utf-8")
    applications = root / "data/applications"
    applications.mkdir(parents=True)
    (applications / "dogedock-test-text.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Test Editor\nExec=true %F\nMimeType=text/plain;\n"
        "StartupWMClass=DogedockFixtureEditor\n",
        encoding="utf-8",
    )
    (applications / "example.FileManager.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Test File Manager\nExec=true %U\nMimeType=inode/directory;\n",
        encoding="utf-8",
    )
    (applications / "folio.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Test Folio\nExec=folio %U\nMimeType=inode/directory;\n",
        encoding="utf-8",
    )
    system_applications = root / "system-data/applications"
    system_applications.mkdir(parents=True)
    (system_applications / "dogedock-test-system.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=System App\nExec=true\n", encoding="utf-8",
    )
    (root / "runtime").mkdir(mode=0o700)
    shutil.copy2(TESTS / "Extensions.qml", root / "shell.qml")
    return config, bin_dir


def check_folio_launcher_reveal(root, lookup, launcher):
    folio_root = root / "folio-reveal"
    config_home = folio_root / "config"
    data_home = folio_root / "data"
    bin_dir = folio_root / "bin"
    applications = data_home / "applications"
    for directory in (config_home, applications, bin_dir):
        directory.mkdir(parents=True)
    (config_home / "mimeapps.list").write_text(
        "[Default Applications]\ninode/directory=folio.desktop;\n", encoding="utf-8",
    )
    (applications / "folio.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Files\nExec=folio %U\nMimeType=inode/directory;\n",
        encoding="utf-8",
    )
    recorded = folio_root / "folio-args.json"
    (bin_dir / "folio").write_text(
        f"#!/usr/bin/python\nimport json, sys\nfrom pathlib import Path\n"
        f"Path({str(recorded)!r}).write_text(json.dumps(sys.argv[1:]), encoding='utf-8')\n",
        encoding="utf-8",
    )
    (bin_dir / "folio").chmod(0o755)
    env = os.environ | {
        "XDG_CONFIG_HOME": str(config_home),
        "XDG_DATA_HOME": str(data_home),
        "XDG_DATA_DIRS": str(folio_root / "empty-system-data"),
        "PATH": f"{bin_dir}:{os.environ['PATH']}",
    }
    subprocess.run([*lookup, "--show", launcher.as_uri()], env=env, check=True, timeout=5)
    assert json.loads(recorded.read_text(encoding="utf-8")) == [launcher.as_uri()]


def check_rejected_app_image_icons(root, environment, helper):
    bundle = root / ".mount_portable editor"
    icon = bundle / ".DirIcon"
    original = icon.read_bytes()
    oversized = bundle / "oversized.png"
    oversized.write_bytes(original)
    with oversized.open("r+b") as file:
        file.truncate(2 * 1024 * 1024 + 1)
    subprocess.run([
        "/usr/bin/magick", "-size", "1025x1", "xc:red", f"PNG32:{bundle / 'wide.png'}",
    ], check=True, timeout=5)
    (bundle / "truncated.png").write_bytes(original[:33])
    (bundle / "vector.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"/>')
    os.mkfifo(bundle / "fifo")
    (root / "outside.png").write_bytes(original)

    for target in ("oversized.png", "wide.png", "truncated.png", "vector.svg", "fifo", "../outside.png", "missing.png"):
        icon.unlink()
        icon.symlink_to(target)
        data = root / "rejected-icon-data" / Path(target).name
        env = environment | {"XDG_DATA_HOME": str(data)}
        result = json.loads(subprocess.check_output([*helper, "probe", "101"], env=env, timeout=5))["101"]
        assert result == {"pid": 101, "source": str(root / "Portable # Editor 100%.AppImage"), "icon": ""}, target
        request = subprocess.check_output([*helper, "preview", "101", "portable-editor"], env=env, text=True, timeout=5)
        subprocess.run([*helper, "create", "101", "portable-editor", request], env=env, timeout=5, check=True)
        launcher = Gio.DesktopAppInfo.new_from_filename(json.loads(request)["destination"])
        assert launcher.get_startup_wm_class() == "portable-editor" and not launcher.has_key("Icon"), target
        assert not (data / "icons").exists(), target


def run(root):
    config, bin_dir = prepare_fixture(root)
    omarchy = Path(os.environ.get("OMARCHY_PATH") or "/usr/share/omarchy")
    for module in ("Commons", "Ui"):
        target = omarchy / "shell" / module
        if not (target / "qmldir").is_file():
            raise RuntimeError(f"Omarchy QML module is missing: {target}")
        (root / module).symlink_to(target, target_is_directory=True)
    (root / "qs").symlink_to(omarchy / "shell", target_is_directory=True)

    config_home = root / "config # home"
    private_config = config_home / "harryxu.dogedock/settings.json"
    switcher_config = config_home / "omarchy"
    switcher_config.mkdir(parents=True)
    (config_home / "hypr").mkdir()
    (config_home / "hypr/hyprland.lua").write_text("-- Test Hyprland settings\n", encoding="utf-8")
    (config_home / "mimeapps.list").write_text(
        "[Default Applications]\ninode/directory=example.FileManager.desktop;\n", encoding="utf-8",
    )
    (switcher_config / "super-switcher-modifiers").write_text("Option   SUPER\n", encoding="utf-8")
    write_json(root / "installed-plugins.json", [{"id": "example.other", "enabled": True}])
    environment = os.environ | {
        "DOGEDOCK_TEST_ROOT": str(root),
        "HYPRLAND_INSTANCE_SIGNATURE": "dogedock-test",
        "HOME": str(root / "home"),
        "OMARCHY_PATH": str(omarchy),
        "PATH": f"{bin_dir}:{os.environ['PATH']}",
        "QML_IMPORT_PATH": str(root),
        "QT_QPA_PLATFORM": "offscreen",
        "QT_QPA_PLATFORMTHEME": "",
        "QT_QUICK_BACKEND": "software",
        "XDG_CACHE_HOME": str(root / "cache"),
        "XDG_DATA_HOME": str(root / "data"),
        "DOGEDOCK_TEST_EXTENSIONS": json.dumps(["trash", external_entry(root), str(root / "Invalid settings")]),
        "XDG_CONFIG_HOME": str(config_home),
        "XDG_RUNTIME_DIR": str(root / "runtime"),
        "XDG_STATE_HOME": str(root / "home/.local/state"),
    }
    for name in ("WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS"):
        environment.pop(name, None)
    with subprocess.Popen(["sleep", "35"]) as app, subprocess.Popen(["sleep", "35"]) as title_matched_app:
        try:
            environment["DOGEDOCK_TEST_APP_PID"] = str(app.pid)
            environment["DOGEDOCK_TEST_TITLE_MATCHED_PID"] = str(title_matched_app.pid)
            # An outdated identity must never kill a different process using that PID.
            subprocess.run([sys.executable, str(REPO / "ForceQuit.py"), "kill",
                            json.dumps({app.pid: "0"})], check=True, timeout=5)
            assert app.poll() is None, "Force quit signaled a process with a stale identity"
            result = subprocess.run(
                ["quickshell", "--no-color", "-p", str(root / "shell.qml")],
                env=environment, timeout=25, check=True, text=True, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            print(result.stdout, end="")
            if "PASS: DogeDock extension integration" not in result.stdout:
                raise RuntimeError("Quickshell exited before the integration assertions finished")
            assert app.wait(timeout=2) == -signal.SIGKILL, "The confirmed action must force quit the fixture app"
            assert title_matched_app.poll() is None, "Force Quit must leave the title-matched process running"
        finally:
            if app.poll() is None:
                app.terminate()
            if title_matched_app.poll() is None:
                title_matched_app.terminate()
    subprocess.run(["lua", str(TESTS / "dock_blur.lua"), str(root / "hyprland-dock-blur.lua")], timeout=5, check=True)

    launcher, = (root / "data/applications").glob("portable-editor-*.desktop")
    assert re.fullmatch(r"portable-editor-[0-9a-f]{24}\.desktop", launcher.name), launcher
    entry = Gio.DesktopAppInfo.new_from_filename(str(launcher))
    assert entry.get_name() == "Portable Editor"
    assert entry.get_startup_wm_class() == "portable-editor"
    icon = Path(entry.get_string("Icon"))
    assert icon.is_relative_to(root / "data/icons")
    thumbnail = icon.read_bytes()
    assert thumbnail == (root / "runtime/dogedock-appimages" / icon.name).read_bytes()
    assert thumbnail[16:26] == bytes.fromhex("00000100 00000080 0806"), "Expected a 256×128 RGBA PNG"

    lookup = [sys.executable, str(root / "DogeDock/DesktopLauncher.py")]
    assert not subprocess.check_output(
        [*lookup, "dogedock-test-system"], env=environment | {"XDG_DATA_DIRS": str(root / "system-data")},
        text=True, timeout=5,
    ).strip()
    check_folio_launcher_reveal(root, lookup, launcher)

    helper = [sys.executable, str(root / "DogeDock/AppImages.py")]
    request = subprocess.check_output(
        [*helper, "preview", "101", "portable-editor"], env=environment, text=True, timeout=5,
    )
    original = launcher.read_bytes()
    duplicate = subprocess.run(
        [*helper, "create", "101", "portable-editor", request], env=environment, timeout=5,
    )
    assert duplicate.returncode != 0 and launcher.read_bytes() == original

    legacy = launcher.with_name(launcher.name.replace("portable-editor-", "dogedock-appimage-", 1))
    launcher.rename(legacy)
    duplicate = subprocess.run(
        [*helper, "create", "101", "portable-editor", request], env=environment, timeout=5,
    )
    assert duplicate.returncode != 0 and not launcher.exists() and legacy.read_bytes() == original
    legacy.rename(launcher)
    check_rejected_app_image_icons(root, environment, helper)

    # Substitute the disposable AppImage with an executable marker to verify
    # that Gio resolves the saved Exec path, including its literal percent sign.
    marker = root / "appimage-launched"
    (root / "Portable # Editor 100%.AppImage").write_text(
        f"#!/usr/bin/python\nfrom pathlib import Path\nPath({str(marker)!r}).touch()\n", encoding="utf-8",
    )
    assert entry.launch([], None)
    deadline = time.monotonic() + 3
    while not marker.exists() and time.monotonic() < deadline:
        time.sleep(0.02)
    assert marker.exists(), "The AppImage launcher should run the original path"

    shell = json.loads(config.read_text(encoding="utf-8"))
    assert shell["idle"] == {"lock": 300}, shell
    supports_visibility = subprocess.run(
        ["omarchy-dock", "visibility"], env=environment, timeout=5, capture_output=True,
    ).returncode == 0
    visibility_setting = {"visibility": "hidden"} if supports_visibility else {"autohide": True}
    assert shell["dock"] == {
        "position": "right", **visibility_setting, "pinned": ["__proto__", "example"],
        "sizeLevel": 5, "extensions": ["folders"],
    }, shell
    settings = json.loads(private_config.read_text(encoding="utf-8"))
    assert settings == {
        "sizeLevel": 6, "cornerStyle": "rounded", "backgroundTransparency": 65, "future": "preserve this",
        "backgroundStyle": "system", "borderWidth": 5,
        "extensions": [
            {"id": "trash", "enabled": True},
            external_entry(root, show=False, limit=15, palette="cool"),
            str(root / "Invalid settings"),
            {"id": "folders", "enabled": True, "settings": {"directories": [
                str(root / "Second folder"), str(root / "First # folder % ready"),
            ]}},
            {"id": "wallpaper", "enabled": False},
            {"id": "super-switcher", "enabled": False},
            {"id": "modifier-keys", "enabled": False},
        ],
    }, settings
    trash = json.loads((private_config.parent / "trash.json").read_text(encoding="utf-8"))
    assert trash == {"confirmEmpty": True}, trash
    assert (switcher_config / "super-switcher-background-mode").read_text() == "translucent\n"
    assert (switcher_config / "super-switcher-preview-mode").read_text() == "live\n"
    assert (switcher_config / "super-switcher-modifiers").read_text() == "super alt\n"
    assert not (switcher_config / "super-switcher-border-width").exists()
    assert (config_home / "hypr/modifier-keys.lua").read_text() == "-- harryxu.modifier-keys {}\n"
    original, load_line = (config_home / "hypr/hyprland.lua").read_text().splitlines()
    assert original == "-- Test Hyprland settings" and load_line.endswith(" -- harryxu.modifier-keys")
    assert (root / "Hello # extension %" / "HelloExt.qml").is_file(), "Removal must preserve source files"
    calls = [json.loads(line) for line in (root / "calls.jsonl").read_text().splitlines()]
    wallpaper_calls = [args for args in calls if args[0] == "omarchy"]
    assert len(wallpaper_calls) == 11, wallpaper_calls
    assert all(args[:4] == ["omarchy", "theme", "bg", "set"] and len(args) == 5 for args in wallpaper_calls), wallpaper_calls
    wallpaper_paths = [Path(args[4]) for args in wallpaper_calls]
    directory = root / "Pictures # 100%"
    assert wallpaper_paths[:7] == [
        directory / "B % second.PNG", root / "Menu # image.png", root / "Drop # image.png", directory / "A # first.png",
        directory / "C third.png", directory / "A # first.png", directory / "B % second.PNG",
    ], wallpaper_paths
    assert wallpaper_paths[7] in (directory / "A # first.png", directory / "C third.png"), wallpaper_paths
    # The Dock menu's Next and Previous follow filenames and wrap around the directory.
    expected_next = directory / ("B % second.PNG" if wallpaper_paths[7].name == "A # first.png" else "A # first.png")
    assert wallpaper_paths[8:10] == [expected_next, wallpaper_paths[7]], wallpaper_paths
    menu_current = wallpaper_paths[10]
    assert menu_current == root / "Menu # directory" / "Current.PNG", wallpaper_paths
    assert (root / "Saved # wallpaper.PNG").read_bytes() == menu_current.read_bytes()
    assert menu_current.read_bytes() != (root / "Duplicate" / "Current.PNG").read_bytes()
    assert (menu_current.parent / "Drop # image.png").read_bytes() == (root / "Drop # image.png").read_bytes()
    assert not (menu_current.parent / "0 fake.png").exists()
    wallpaper = json.loads((private_config.parent / "wallpaper.json").read_text(encoding="utf-8"))
    assert wallpaper == {
        "mode": "directory", "image": str(root / "Drop # image.png"),
        "directory": str(root / "Menu # directory"), "minutes": 15, "order": "filename", "showDockIcon": False,
        "showWallpaperPreview": False,
    }, wallpaper
    reveals = [args for args in calls if args[0] == "gdbus"]
    assert len(reveals) == 1 and reveals[0][-3] == "org.freedesktop.FileManager1.ShowItems", reveals
    assert reveals[0][reveals[0].index("--dest") + 1] == "example.FileManager", reveals
    assert reveals[0][-2] == repr([launcher.as_uri()]), reveals
    folio_opens = [args for args in calls if args[0] == "folio"]
    trash_path = root / "data/Trash/files"
    assert len(folio_opens) == 1 and len(folio_opens[0]) == 2, folio_opens
    assert folio_opens[0][1] in (str(trash_path), trash_path.as_uri()), folio_opens
    assert trash_path.is_dir(), "Folio needs an existing Trash directory even before the first file is trashed"
    # Open and drop use independent processes, so their log order can vary.
    assert sorted(args for args in calls if args[0] == "gio") == [
        ["gio", "open", (root / "First # folder % ready").as_uri()],
        ["gio", "open", (root / "First # folder % ready" / "Nested # folder").as_uri()],
        ["gio", "open", (root / "First # folder % ready" / "Nested # folder" / "notes %20.txt").as_uri()],
        ["gio", "open", (root / "Pictures # 100%").as_uri()],
        ["gio", "open", (root / "data/applications").as_uri()],
        ["gio", "open", "trash:///"],
        ["gio", "trash", "--", "file:///example/direct-empty"],
        ["gio", "trash", "--", "file:///example/keep%20spaces", "file:///example/failed"],
        ["gio", "trash", "--", "file:///example/skip-confirmation"],
        ["gio", "trash", "--empty"],
        ["gio", "trash", "--empty"],
        ["gio", "trash", "--empty"],
    ], calls
    notices = {args[-2]: args[-1] for args in calls if args[0] == "notify-send"}
    assert len(notices) == 6 and "&lt;failed&gt;" in notices["Could not move some items to the Trash."], notices
    assert notices["Could not open the Trash."] == "", notices
    assert "Keep in Dock" in notices["AppImage launcher created"], notices
    assert "Some dropped files could not be added." in notices["Wallpaper"], notices
    assert notices["Folder is unavailable."].endswith("Unavailable &lt;folder&gt;"), notices
    copy_failure = notices["Could not copy some files."]
    assert copy_failure == "Check that the destination is writable and the files do not already exist there.", copy_failure
    source = root / "copy # 100%.txt"
    destination = root / "First # folder % ready"
    assert source.read_text() == (destination / source.name).read_text() == "dropped file"
    assert (destination / "top-level.txt").read_text() == ""
    assert not (root / "Second folder" / source.name).exists()
    print("PASS: saved settings, folder and Trash actions, and failure notifications")


if __name__ == "__main__":
    try:
        with tempfile.TemporaryDirectory(prefix="dogedock-test-") as temporary:
            run(Path(temporary))
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        sys.stderr.write(str(error) + "\n")
        if isinstance(error.stdout, bytes):
            sys.stderr.write(error.stdout.decode(errors="replace"))
        elif error.stdout:
            sys.stderr.write(error.stdout)
        sys.exit(1)
