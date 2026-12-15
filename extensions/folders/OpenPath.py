"""Open a Folders menu entry with the user's default application."""

import subprocess
import sys
from pathlib import Path


def open_path(path, directory):
    uri = path.as_uri()
    # Launched apps must not inherit the Dock helper's pipes.
    streams = dict(stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if directory:
        if not path.is_dir():
            return 66

        from gi.repository import Gio

        manager = Gio.AppInfo.get_default_for_type("inode/directory", False)
        if manager and manager.get_id() == "org.kde.dolphin.desktop":
            executable = manager.get_executable()
            if executable and Path(executable).name == "dolphin":
                # Reusing an existing tab may leave its window behind other windows on Wayland.
                subprocess.Popen([executable, "--new-window", uri], start_new_session=True, **streams)
                return 0

    return subprocess.run(["gio", "open", uri], **streams).returncode


if __name__ == "__main__":
    try:
        sys.exit(open_path(Path(sys.argv[1]), sys.argv[2] == "directory"))
    except (OSError, ValueError) as error:
        sys.exit(str(error))
