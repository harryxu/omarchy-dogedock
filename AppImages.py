"""Find running AppImages and create user launchers for them."""

from functools import cache
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import unicodedata


PNG_HEADER = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
ICON_BYTES = 2 * 1024 * 1024
ICON_EDGE = 1024
THUMBNAIL_BYTES = 512 * 1024
THUMBNAIL_EDGE = 256


def read_icon(path, limit, bundle=None):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as file:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_size > limit:
            return b""
        # Check the opened file too, in case a parent directory changed after resolve().
        if bundle is not None and not Path(os.readlink(f"/proc/self/fd/{fd}")).is_relative_to(bundle):
            return b""
        return file.read(limit + 1)


def bounded_png(content, max_bytes, max_edge):
    if not 33 <= len(content) <= max_bytes or not content.startswith(PNG_HEADER):
        return False
    width = int.from_bytes(content[16:20], "big")
    height = int.from_bytes(content[20:24], "big")
    return 0 < width <= max_edge and 0 < height <= max_edge


@cache
def app_image_icon(bundle, directory):
    """Publish a bounded thumbnail once per bundle in this helper invocation."""
    try:
        bundle = bundle.resolve(strict=True)
        icon = (bundle / ".DirIcon").resolve(strict=True)
        if not icon.is_relative_to(bundle):
            return None
        content = read_icon(icon, ICON_BYTES, bundle)
        if not bounded_png(content, ICON_BYTES, ICON_EDGE):
            return None

        # Keep decoding in a bounded child and give Qt only the re-encoded PNG.
        # A regular output file lets prlimit enforce the output cap as well.
        with tempfile.TemporaryFile() as thumbnail:
            subprocess.run([
                "/usr/bin/prlimit", "--as=268435456", "--cpu=2", f"--fsize={THUMBNAIL_BYTES}", "--",
                "/usr/bin/magick", "-limit", "thread", "1", "-limit", "map", "0", "-limit", "disk", "0",
                "-regard-warnings", "png:-[0]", "-resize", f"{THUMBNAIL_EDGE}x{THUMBNAIL_EDGE}>",
                "-strip", "-define", "png:exclude-chunk=all", "PNG32:-",
            ], input=content, stdout=thumbnail, stderr=subprocess.DEVNULL, timeout=2, check=True)
            thumbnail.seek(0)
            content = thumbnail.read(THUMBNAIL_BYTES + 1)
        if not bounded_png(content, THUMBNAIL_BYTES, THUMBNAIL_EDGE):
            return None

        digest = hashlib.sha256(content).hexdigest()
        path = directory / (digest + ".png")
        try:
            publish(path, content)
        except FileExistsError:
            if read_icon(path, THUMBNAIL_BYTES) != content:
                return None
        return path
    except (OSError, RuntimeError, subprocess.SubprocessError):
        return None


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


def proc_root():
    configured = os.environ.get("DOGEDOCK_PROC_ROOT", "")
    path = Path(configured)
    return path if configured and path.is_absolute() else Path("/proc")


def app_image(pid):
    process = proc_root() / pid
    try:
        bundle = app_image_bundle(process)
        if bundle is not None:
            source = app_image_source(process, bundle)
            runtime = Path(os.environ.get("XDG_RUNTIME_DIR", ""))
            icon = app_image_icon(bundle, runtime / "dogedock-appimages") if runtime.is_absolute() else None
            return {"icon": icon.as_uri() if icon else "",
                    "source": str(source) if source else "", "pid": int(pid)}
    except (OSError, ValueError):
        # The process may have exited or belong to another user.
        pass
    return None


def launcher_prefix(name):
    name = unicodedata.normalize("NFC", name.lower())
    prefix = re.sub(r"[\W_]+", "-", name).strip("-")
    # Leave room for the hash and extension in the filename.
    return prefix.encode("utf-8")[:200].decode("utf-8", errors="ignore").rstrip("-")


def preview(pid, app_id):
    from gi.repository import GLib

    process = proc_root() / pid
    bundle = app_image_bundle(process)
    source = app_image_source(process, bundle) if bundle else None
    if not source:
        raise ValueError("AppImage file unavailable")
    base_name = name = source.stem
    for desktop in sorted(bundle.glob("*.desktop")):
        try:
            if not desktop.is_file() or desktop.stat().st_size > 64 * 1024:
                continue
            entry = GLib.KeyFile()
            entry.load_from_file(str(desktop), GLib.KeyFileFlags.NONE)
            name = entry.get_locale_string("Desktop Entry", "Name", None).strip() or name
            if "Name" in entry.get_keys("Desktop Entry")[0]:
                base_name = entry.get_string("Desktop Entry", "Name")
            break
        except (GLib.Error, OSError):
            continue

    # Use the original path to distinguish same-name bundles and the base name
    # to keep the desktop ID independent of the current language.
    digest = hashlib.sha256(os.fsencode(source)).hexdigest()[:24]
    directory = Path(GLib.get_user_data_dir()) / "applications"
    legacy = directory / f"dogedock-appimage-{digest}.desktop"
    if os.path.lexists(legacy):
        raise FileExistsError(legacy)
    prefix = launcher_prefix(base_name) or launcher_prefix(source.stem) or "appimage"
    destination = directory / f"{prefix}-{digest}.desktop"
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

    icon = app_image_icon(bundle, destination.parent.parent / "icons/dogedock-appimages")
    if icon:
        entry.set_string(group, "Icon", str(icon))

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
