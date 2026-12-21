"""Checks Miscord's Windows folder has every DLL it loads, or Windows does.

Starting from what Miscord itself loads (miscord.exe, miscord-ctl.exe, and
the libraries Dart and Flutter open by name), every DLL imported is either
in the folder or part of Windows. Microsoft's C++ runtime counts as neither:
the build machine has it, a clean Windows doesn't, so it must be in the
folder. 0.45.1 and before left it out, and winget's validation couldn't
start Miscord.

    python windows-dll-check.py <folder> [<Windows' System32>]
"""

import pathlib
import re
import sys

import pefile

ROOTS = [
    "miscord.exe",
    "miscord-ctl.exe",
    # Opened by name: the Rust core and libmpv from Dart, ANGLE by Flutter.
    "miscord_bridge.dll",
    "libmpv-2.dll",
    "libEGL.dll",
    "libGLESv2.dll",
]
# The C++ runtime, and its debug build, which only Visual Studio brings.
RUNTIME = re.compile(r"^(msvcp\d+.*|vcruntime\d+.*|concrt\d+|vccorlib\d+|ucrtbased|.*\d+d)\.dll$", re.I)


def imports(path):
    pe = pefile.PE(str(path), fast_load=True)
    pe.parse_data_directories(directories=[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_IMPORT"]])
    return [e.dll.decode().lower() for e in getattr(pe, "DIRECTORY_ENTRY_IMPORT", [])]


def main():
    folder = pathlib.Path(sys.argv[1])
    system = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else r"C:\Windows\System32")
    have = {p.name.lower(): p for p in folder.iterdir() if p.is_file()}
    in_system = {p.name.lower() for p in system.iterdir()} if system.is_dir() else set()

    bad = 0
    seen = set()
    todo = [r.lower() for r in ROOTS if r.lower() in have]
    missing_roots = [r for r in ROOTS if r.lower() not in have]
    for r in missing_roots:
        print(f"::error::{r} isn't in {folder}")
        bad = 1
    while todo:
        name = todo.pop()
        if name in seen:
            continue
        seen.add(name)
        for dll in imports(have[name]):
            if dll in have:
                # Microsoft's own, which needs only Windows.
                if not RUNTIME.match(dll):
                    todo.append(dll)
            elif RUNTIME.match(dll):
                print(f"::error::{name} needs {dll}, Microsoft's C++ runtime, which isn't in the folder")
                bad = 1
            elif dll.startswith(("api-ms-win-", "ext-ms-")) or dll in in_system:
                pass
            else:
                print(f"::error::{name} needs {dll}, which is neither in the folder nor Windows")
                bad = 1
    print(f"{len(seen)} files checked")
    sys.exit(bad)


if __name__ == "__main__":
    main()
