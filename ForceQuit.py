"""Inspect and signal the local processes identified by the Dock."""

import json
import os
from pathlib import Path
import signal
import sys


def start_time(pid, proc_root=Path("/proc")):
    proc = proc_root / str(pid)
    if proc.stat().st_uid != os.getuid():
        return None
    # Fields after the command's closing parenthesis start at field 3.
    fields = (proc / "stat").read_text(errors="replace").rsplit(")", 1)[1].split()
    return fields[19] if fields[0] not in {"Z", "X"} else None


def main(mode, targets):
    if mode not in {"inspect", "kill"}:
        return 2
    protected = {0, 1, os.getpid(), os.getppid()}
    live = []
    failed = False
    for value, expected in targets.items():
        pid = int(value)
        if pid < 2 or pid in protected:
            continue
        try:
            if mode == "inspect":
                start = start_time(pid)
                if start is not None and (expected is None or start == expected):
                    live.append((pid, start))
            elif isinstance(expected, str):
                fd = os.pidfd_open(pid)
                try:
                    if start_time(pid) == expected:
                        signal.pidfd_send_signal(fd, signal.SIGKILL)
                finally:
                    os.close(fd)
        except (FileNotFoundError, ProcessLookupError):
            # The app may have exited while its menu or dialog was open.
            continue
        except OSError:
            failed = True
    if mode == "inspect":
        print(json.dumps(live))
        return 0
    return int(failed)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], json.loads(sys.argv[2])))
