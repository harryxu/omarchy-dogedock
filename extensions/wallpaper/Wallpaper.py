"""Persist the wallpaper settings and apply an image through Omarchy."""

import ctypes
import json
import os
from pathlib import Path
import random
import shutil
import signal
import subprocess
import sys
import tempfile

from gi.repository import Gio, GLib


IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".gif", ".bmp", ".webp"}
IMAGE_TYPES = {"image/jpeg", "image/png", "image/gif", "image/bmp", "image/webp"}


def is_image(path):
    if path.suffix.lower() not in IMAGE_SUFFIXES or not path.is_file():
        return False
    try:
        with path.open("rb") as image:
            kind, uncertain = Gio.content_type_guess(None, image.read(4096))
            return not uncertain and kind in IMAGE_TYPES
    except OSError:
        return False


def save_settings(path, settings):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            json.dump(settings, output)
            output.write("\n")
            output.close()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def current_background():
    link = Path.home() / ".local/state/omarchy/current/background"
    try:
        current = link.resolve(strict=True)
        return current if current.is_file() else None
    except (OSError, RuntimeError):
        return None


def current_preview():
    current = current_background()
    if current is None or not is_image(current):
        return {"path": "", "signature": ""}
    try:
        stat = current.stat()
    except OSError:
        return {"path": "", "signature": ""}
    return {"path": str(current), "signature": f"{stat.st_mtime_ns}:{stat.st_size}"}


def watch_background():
    try:
        ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)
    except OSError:
        pass
    if os.getppid() == 1:
        return

    home = Path.home()
    target_dir = home / ".local/state/omarchy/current"
    loop = GLib.MainLoop()
    signal_source = GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, lambda: loop.quit() or False)
    state = {
        "last_state": None,
        "monitor": None,
        "watched_dir": None,
        "timeout_id": 0,
    }

    def deepest_existing_dir():
        candidate = target_dir
        while candidate != home and candidate != candidate.parent:
            if candidate.is_dir():
                return candidate
            candidate = candidate.parent
        return home

    def emit():
        state["timeout_id"] = 0
        if state["watched_dir"] != target_dir or not target_dir.is_dir():
            attach_monitor()
        preview = current_preview()
        if preview != state["last_state"]:
            state["last_state"] = preview
            try:
                print(json.dumps(preview), flush=True)
            except BrokenPipeError:
                loop.quit()
        return False

    def schedule_emit():
        if state["timeout_id"]:
            GLib.source_remove(state["timeout_id"])
        state["timeout_id"] = GLib.timeout_add(100, emit)

    def on_changed(_monitor, file, other_file, event_type):
        if state["watched_dir"] == target_dir:
            name = file.get_basename() if file else ""
            other_name = other_file.get_basename() if other_file else ""
            if name == "background" or other_name == "background":
                schedule_emit()
                return
            if event_type in (
                Gio.FileMonitorEvent.DELETED,
                Gio.FileMonitorEvent.UNMOUNTED,
                Gio.FileMonitorEvent.MOVED_OUT,
            ) and not target_dir.is_dir():
                attach_monitor()
                schedule_emit()
            return

        attach_monitor()
        if state["watched_dir"] == target_dir or not state["watched_dir"].is_dir():
            schedule_emit()

    def attach_monitor():
        desired = deepest_existing_dir()
        if desired == state["watched_dir"] and state["monitor"] is not None:
            return
        if state["monitor"] is not None:
            state["monitor"].cancel()
            state["monitor"] = None
        state["watched_dir"] = desired
        try:
            gfile = Gio.File.new_for_path(str(desired))
            monitor = gfile.monitor_directory(Gio.FileMonitorFlags.WATCH_MOVES, None)
            monitor.connect("changed", on_changed)
            state["monitor"] = monitor
        except GLib.Error:
            state["monitor"] = None

    initial = current_preview()
    state["last_state"] = initial
    try:
        print(json.dumps(initial), flush=True)
    except BrokenPipeError:
        return

    attach_monitor()
    try:
        loop.run()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
    finally:
        if signal_source:
            GLib.source_remove(signal_source)
        if state["timeout_id"]:
            GLib.source_remove(state["timeout_id"])
        if state["monitor"] is not None:
            state["monitor"].cancel()


def export_background(source, destination):
    if not source.is_file():
        raise OSError("Source is not a regular file")
    if destination.exists():
        if source.samefile(destination):
            return
        if not destination.is_file():
            raise OSError("Destination is not a regular file")
    with source.open("rb") as original:
        with tempfile.NamedTemporaryFile(dir=destination.parent, delete=False) as output:
            temporary = Path(output.name)
            try:
                shutil.copyfileobj(original, output)
                output.close()
                temporary.replace(destination)
            finally:
                temporary.unlink(missing_ok=True)


def rotation_image(directory, operation, last_path, order):
    with os.scandir(directory) as entries:
        paths = sorted((Path(entry.path) for entry in entries), key=lambda path: (path.name.casefold(), path.name))

    images = {}
    for path in paths:
        if is_image(path):
            try:
                images.setdefault(path.resolve(strict=True), path)
            except (OSError, RuntimeError):
                continue
    if not images:
        return None, False

    current = current_background()

    candidates = list(images.items())
    if operation in ("previous", "next"):
        # Manual navigation follows filenames, including in random rotation mode.
        current_index = next((i for i, path in enumerate(images) if path == current), -1)
        if current_index < 0:
            current_index = next((i for i, path in enumerate(images.values()) if str(path) == last_path), -1)
        step = -1 if operation == "previous" else 1
        if current_index < 0 and step < 0:
            current_index = 0
        index = (current_index + step) % len(candidates)
        resolved, target = candidates[index]
        return target, resolved == current

    if order == "random":
        alternatives = [(resolved, path) for resolved, path in candidates if resolved != current]
        resolved, target = random.choice(alternatives or candidates)
        return target, resolved == current

    index = 0
    if operation != "save":
        # Keep the sequence going after a manual or theme-driven change.
        # A new Shell instance can resume from Omarchy's current background.
        if last_path:
            previous = next((i for i, path in enumerate(images.values()) if str(path) == last_path), -1)
        else:
            previous = next((i for i, path in enumerate(images) if path == current), -1)
        index = (previous + 1) % len(candidates)
        if candidates[index][0] == current and len(candidates) > 1:
            index = (index + 1) % len(candidates)
    resolved, target = candidates[index]
    return target, resolved == current


def apply(settings_path, settings, operation, last_path):
    single = settings["mode"] == "single"
    selected = Path(settings["image"] if single else settings["directory"])
    result = {"saved": False, "error": "", "path": ""}
    if single and not is_image(selected):
        return {**result, "error": "image"}

    if operation in ("save", "save-only"):
        try:
            save_settings(settings_path, settings)
            result["saved"] = True
        except OSError:
            return {**result, "error": "save"}

    if operation == "save-only":
        return result

    if single:
        target = selected
    else:
        try:
            target, already_applied = rotation_image(selected, operation, last_path, settings.get("order"))
        except OSError:
            return {**result, "error": "directory"}
        if target is None:
            return {**result, "error": "empty"}
        if already_applied:
            return {**result, "path": str(target)}

    try:
        subprocess.run(["omarchy", "theme", "bg", "set", str(target)],
                       check=True, timeout=15, stdout=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        return {**result, "error": "apply"}
    return {**result, "path": str(target)}


def dropped_image(uri):
    try:
        filename, hostname = GLib.filename_from_uri(uri)
        path = Path(filename)
        if (not hostname or hostname.lower() == "localhost") and path.is_absolute() and is_image(path):
            return path
    except (GLib.Error, ValueError):
        pass
    return None


def drop_images(settings_path, settings, uris):
    if settings["mode"] == "single":
        for uri in uris:
            path = dropped_image(uri)
            if path is not None:
                image = str(path)
                return {**apply(settings_path, {**settings, "image": image}, "save", ""), "image": image}
        return {"error": "image"}

    directory = Path(settings["directory"])
    failed = False
    for uri in uris:
        path = dropped_image(uri)
        if path is None:
            failed = True
            continue
        try:
            if path.parent.samefile(directory):
                continue
            source = Gio.File.new_for_path(str(path))
            destination = Gio.File.new_for_path(str(directory / path.name))
            source.copy(destination, Gio.FileCopyFlags.NONE)
        except (GLib.Error, OSError):
            failed = True
    return {"error": "copy" if failed else ""}


if __name__ == "__main__":
    if sys.argv[1:] == ["current"]:
        current = current_background()
        print(json.dumps(str(current) if current else ""))
    elif sys.argv[1:] == ["watch"]:
        watch_background()
    elif len(sys.argv) == 4 and sys.argv[1] == "export":
        try:
            export_background(Path(sys.argv[2]), Path(sys.argv[3]))
        except OSError as error:
            sys.exit(str(error))
    else:
        settings_path, config, operation, last_path = sys.argv[1:]
        settings_path, settings = Path(settings_path), json.loads(config)
        result = (drop_images(settings_path, settings, json.load(sys.stdin)) if operation == "drop"
                  else apply(settings_path, settings, operation, last_path))
        print(json.dumps(result))
