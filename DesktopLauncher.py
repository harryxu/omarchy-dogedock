"""Resolve a desktop ID to its user launcher."""

import os
from pathlib import Path
import subprocess
import sys

from gi.repository import Gio, GioUnix, GLib


def user_launcher_uri(app_id):
    try:
        entry = GioUnix.DesktopAppInfo.new(app_id + ".desktop")
    except TypeError:
        return ""
    filename = entry.get_filename()
    if not filename:
        return ""
    launcher = Path(os.path.normpath(filename))
    user_applications = Path(GLib.get_user_data_dir()) / "applications"
    if launcher.is_absolute() and (launcher.is_relative_to(Path.home())
                                   or launcher.is_relative_to(user_applications)):
        return launcher.as_uri()
    return ""


def show_launcher(uri):
    manager = Gio.AppInfo.get_default_for_type("inode/directory", False)
    if manager:
        executable = manager.get_executable()
        app_name = (manager.get_id() or "").removesuffix(".desktop")
        command = []
        if app_name == "folio" and Path(executable).name == "folio":
            try:
                os.execvp(executable, [executable, uri])
            except OSError:
                pass
        elif app_name == "org.kde.dolphin" and Path(executable).name == "dolphin":
            command = [executable, "--select", uri]
        elif Gio.dbus_is_name(app_name):
            # The shared FileManager1 name may belong to a different app.
            command = ["gdbus", "call", "--session", "--timeout", "5", "--dest", app_name,
                       "--object-path", "/org/freedesktop/FileManager1",
                       "--method", "org.freedesktop.FileManager1.ShowItems", repr([uri]), "''"]
        if command:
            try:
                if subprocess.run(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
                    return
            except OSError:
                pass
    directory = Gio.File.new_for_uri(uri).get_parent()
    if directory is not None:
        os.execvp("gio", ["gio", "open", directory.get_uri()])


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--show":
        show_launcher(sys.argv[2])
    else:
        print(user_launcher_uri(sys.argv[1]))
