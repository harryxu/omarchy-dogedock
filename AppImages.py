"""Find bundles for running windows without installed desktop entries."""

import json
from pathlib import Path
import sys


def app_image(pid):
    try:
        executable = (Path("/proc") / pid / "exe").readlink()
        for directory in executable.parents:
            if directory.name.startswith(".mount_") and (directory / "AppRun").is_file():
                icon = directory / ".DirIcon"
                return {"icon": icon.as_uri() if icon.is_file() else ""}
    except (OSError, ValueError):
        # The process may have exited or belong to another user.
        pass
    return None


if __name__ == "__main__":
    print(json.dumps({pid: app_image(pid) for pid in sys.argv[1:] if pid.isascii() and pid.isdecimal()}))
