"""Put the NVIDIA Nsight Aftermath SDK where the Mariner build expects it (patch E2b).

Usage:
  python fetch_aftermath.py headers <deps_dir> <godot_src_dir>
  python fetch_aftermath.py dll <deps_dir> <bin_dir>

The SDK cannot be downloaded anonymously: get "NVIDIA Nsight Aftermath SDK" for Windows x64 from
https://developer.nvidia.com/nsight-aftermath (free NVIDIA developer account) and put the zip
(NVIDIA_Nsight_Aftermath_SDK_*.zip) into <deps_dir>, or unpack it into <deps_dir>/aftermath.

"headers" copies GFSDK_Aftermath*.h into <godot_src_dir>/thirdparty/aftermath/include (git-ignored).
"dll" copies GFSDK_Aftermath_Lib.x64.dll into <bin_dir> (next to the Godot executables).
Exit code 0 = done, 3 = SDK not found (the build then continues without Aftermath).
"""

import glob
import os
import shutil
import sys
import zipfile

DLL_NAME = "GFSDK_Aftermath_Lib.x64.dll"


def find_sdk(deps_dir):
    zips = sorted(glob.glob(os.path.join(deps_dir, "NVIDIA_Nsight_Aftermath_SDK_*.zip")))
    if zips:
        return ("zip", zips[-1])
    folder = os.path.join(deps_dir, "aftermath")
    if os.path.isdir(folder):
        return ("dir", folder)
    return (None, None)


def iter_files(kind, path):
    """Yields (relative_path, opener) for every file of the SDK."""
    if kind == "zip":
        z = zipfile.ZipFile(path)
        for name in z.namelist():
            if not name.endswith("/"):
                yield name.replace("\\", "/"), (lambda n=name: z.open(n))
    else:
        for root, _dirs, files in os.walk(path):
            for f in files:
                full = os.path.join(root, f)
                rel = os.path.relpath(full, path).replace("\\", "/")
                yield rel, (lambda p=full: open(p, "rb"))


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in ("headers", "dll"):
        print(__doc__)
        return 2
    mode, deps_dir, dest_root = sys.argv[1], sys.argv[2], sys.argv[3]
    kind, path = find_sdk(deps_dir)
    if kind is None:
        print("  Aftermath SDK not found in %s (optional, see fetch_aftermath.py)" % deps_dir)
        return 3

    copied = 0
    if mode == "headers":
        dest = os.path.join(dest_root, "thirdparty", "aftermath", "include")
        os.makedirs(dest, exist_ok=True)
        for rel, opener in iter_files(kind, path):
            base = rel.rsplit("/", 1)[-1]
            if "/include/" in "/" + rel and base.startswith("GFSDK_Aftermath") and base.endswith(".h"):
                with opener() as src, open(os.path.join(dest, base), "wb") as dst:
                    shutil.copyfileobj(src, dst)
                copied += 1
        if not os.path.isfile(os.path.join(dest, "GFSDK_Aftermath.h")):
            print("  ERROR: no include/GFSDK_Aftermath.h in %s" % path)
            return 1
        print("  %d Aftermath headers -> %s" % (copied, dest))
    else:
        os.makedirs(dest_root, exist_ok=True)
        for rel, opener in iter_files(kind, path):
            if rel.rsplit("/", 1)[-1] == DLL_NAME and "x64" in rel:
                with opener() as src, open(os.path.join(dest_root, DLL_NAME), "wb") as dst:
                    shutil.copyfileobj(src, dst)
                copied += 1
                break
        if not copied:
            print("  ERROR: %s not found in %s" % (DLL_NAME, path))
            return 1
        print("  %s -> %s" % (DLL_NAME, dest_root))
    return 0


if __name__ == "__main__":
    sys.exit(main())
