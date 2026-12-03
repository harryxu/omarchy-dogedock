"""Find running AppImages and create user launchers for them."""

import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile


def app_image_bundle(process):
    executable = (process / "exe").readlink()
    for directory in executable.parents:
        if directory.name.startswith(".mount_") and (directory / "AppRun").is_file():
            return directory
    return None


def launchable(path):
    if not path.is_absolute() or "=" in str(path) or re.search(r"[\x00-\x1f\x7f]", str(path)):
        return False
    try:
        if not (path.is_file() and os.access(path, os.X_OK)):
            return False
        with path.open("rb") as image:
            header = image.read(11)
        return header.startswith(b"\x7fELF") and header[8:] in (b"AI\x01", b"AI\x02")
    except OSError:
        return False


def mount_field(value):
    return re.sub(r"\\([0-7]{3})", lambda match: chr(int(match[1], 8)), value)


def app_image_source(process, bundle):
    try:
        fields = (process / "environ").read_bytes().split(b"\0")
        values = dict(field.split(b"=", 1) for field in fields if field.startswith((b"APPDIR=", b"APPIMAGE=")))
        path = Path(os.fsdecode(values.get(b"APPIMAGE", b"")))
        if Path(os.fsdecode(values.get(b"APPDIR", b""))) == bundle and launchable(path):
            return path
    except OSError:
        pass

    # Some AppRun wrappers strip the runtime environment. Type 2 runtimes can
    # expose just the basename in mountinfo, relative to the original CWD.
    try:
        for line in (process / "mountinfo").read_text(errors="surrogateescape").splitlines():
            mount, _, filesystem = line.partition(" - ")
            fields = filesystem.split()
            if len(fields) < 2 or not fields[0].startswith("fuse"):
                continue
            if mount_field(mount.split()[4]) != str(bundle):
                continue
            source = Path(mount_field(fields[1]))
            if not source.is_absolute() and len(source.parts) == 1:
                source = (process / "cwd").readlink() / source
            if launchable(source):
                return source
    except OSError:
        pass
    return None


def app_image(pid):
    process = Path("/proc") / pid
    try:
        bundle = app_image_bundle(process)
        if bundle is not None:
            icon = bundle / ".DirIcon"
            source = app_image_source(process, bundle)
            return {"icon": icon.as_uri() if icon.is_file() else "",
                    "source": str(source) if source else "", "pid": int(pid)}
    except (OSError, ValueError):
        # The process may have exited or belong to another user.
        pass
    return None


def preview(pid, app_id):
    from gi.repository import GLib

    process = Path("/proc") / pid
    bundle = app_image_bundle(process)
    source = app_image_source(process, bundle) if bundle else None
    if not source:
        raise ValueError("AppImage file unavailable")
    name = source.stem
    for desktop in sorted(bundle.glob("*.desktop")):
        try:
            if not desktop.is_file() or desktop.stat().st_size > 64 * 1024:
                continue
            entry = GLib.KeyFile()
            entry.load_from_file(str(desktop), GLib.KeyFileFlags.NONE)
            name = entry.get_locale_string("Desktop Entry", "Name", None).strip() or name
            break
        except (GLib.Error, OSError):
            continue

    # Use the original path for a stable ID even when the mount directory changes.
    digest = hashlib.sha256(os.fsencode(source)).hexdigest()[:24]
    destination = Path(GLib.get_user_data_dir()) / "applications" / f"dogedock-appimage-{digest}.desktop"
    return bundle, {
        "name": " ".join(name.split()),
        "source": str(source),
        "destination": str(destination),
        "appId": " ".join(app_id.split()),
    }


def publish(path, content):
    """Publish a complete file and refuse to replace any existing entry."""
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent) as staged:
        staged.write(content)
        staged.flush()
        os.link(staged.name, path)


def create(bundle, details):
    from gi.repository import GLib

    destination = Path(details["destination"])
    if os.path.lexists(destination):
        raise FileExistsError(destination)

    entry = GLib.KeyFile()
    group = "Desktop Entry"
    entry.set_string(group, "Type", "Application")
    entry.set_string(group, "Name", details["name"])
    entry.set_string(group, "StartupWMClass", details["appId"])
    # Desktop Entry string escaping is applied by KeyFile after Exec quoting.
    executable = re.sub(r'(["\\`$])', r'\\\1', details["source"]).replace("%", "%%")
    # Gio checks the first word before expanding %% in arguments.
    entry.set_string(group, "Exec", '/usr/bin/env -- "' + executable + '"')

    icon = bundle / ".DirIcon"
    if icon.is_file() and icon.stat().st_size <= 8 * 1024 * 1024:
        content = icon.read_bytes()
        suffix = icon.resolve().suffix.lower()
        suffix = suffix if suffix in (".png", ".svg", ".xpm") else ".png"
        digest = hashlib.sha256(content).hexdigest()
        icon_path = destination.parent.parent / "icons/dogedock-appimages" / (digest + suffix)
        try:
            publish(icon_path, content)
        except FileExistsError:
            if not stat.S_ISREG(icon_path.lstat().st_mode) or icon_path.read_bytes() != content:
                raise
        entry.set_string(group, "Icon", str(icon_path))

    data, _ = entry.to_data()
    publish(destination, data.encode("utf-8"))


if __name__ == "__main__":
    mode, *args = sys.argv[1:]
    if mode == "probe":
        print(json.dumps({pid: app_image(pid) for pid in args if pid.isascii() and pid.isdecimal()}))
    else:
        pid, app_id, *expected = args
        try:
            if not pid.isascii() or not pid.isdecimal():
                raise ValueError("Invalid process ID")
            bundle, details = preview(pid, app_id)
            if mode == "preview":
                print(json.dumps(details))
            elif mode == "create" and json.loads(expected[0]) == details:
                create(bundle, details)
            else:
                raise ValueError("Launcher details changed")
        except (OSError, ValueError, UnicodeError):
            sys.exit(1)
