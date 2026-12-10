"""Open the system Trash in the configured file manager."""

from pathlib import Path
import subprocess
import sys

from gi.repository import Gio, GioUnix, GLib


def open_trash():
    manager = Gio.AppInfo.get_default_for_uri_scheme("trash")
    if manager is None:
        manager = Gio.AppInfo.get_default_for_type("inode/directory", False)
    if isinstance(manager, GioUnix.DesktopAppInfo) and manager.get_id() == "folio.desktop":
        # Folio recognizes the home Trash directory as its native Trash view.
        # https://github.com/omacom/folio/blob/v0.8.4/src/backend.cpp
        trash = Path(GLib.get_user_data_dir()) / "Trash"
        trash.mkdir(mode=0o700, parents=True, exist_ok=True)
        files = trash / "files"
        files.mkdir(mode=0o700, exist_ok=True)
        flags = (GLib.SpawnFlags.SEARCH_PATH | GLib.SpawnFlags.STDIN_FROM_DEV_NULL
                 | GLib.SpawnFlags.STDOUT_TO_DEV_NULL | GLib.SpawnFlags.STDERR_TO_DEV_NULL)
        return 0 if manager.launch_uris_as_manager([files.as_uri()], None, flags) else 1

    # GIO may leave the file manager running with these streams open.
    return subprocess.run(["gio", "open", "trash:///"], stdin=subprocess.DEVNULL,
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode


if __name__ == "__main__":
    try:
        sys.exit(open_trash())
    except (GLib.Error, OSError) as error:
        sys.exit(str(error))
