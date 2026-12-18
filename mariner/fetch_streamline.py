"""Download the pinned NVIDIA Streamline SDK and copy the DLSS runtime DLLs next to the Godot executables.

Usage: python fetch_streamline.py <cache_dir> <bin_dir>

Used by build_windows.bat (patches E2 - DLSS via Streamline, E3 - DLSS Frame Generation + Reflex). The SDK zip
(~200 MB) is downloaded once into <cache_dir> and checked against a pinned SHA-256. Only the production DLLs needed
for DLSS Super Resolution / DLAA, DLSS Frame Generation, Reflex and PCL are copied (not the "development" ones,
which show a watermark and print logs).
"""

import hashlib
import os
import shutil
import sys
import urllib.request
import zipfile

SL_VERSION = "2.10.0"
SL_ZIP = "streamline-sdk-v%s.zip" % SL_VERSION
SL_URL = "https://github.com/NVIDIA-RTX/Streamline/releases/download/v%s/%s" % (SL_VERSION, SL_ZIP)
SL_SHA256 = "b0cc810c86b0335d4fd76a02d35fff53e528d2fb66c29860565130f76c9383b0"

# Zip member -> file name in bin_dir. Production binaries only (bin/x64, not bin/x64/development).
FILES = {
    "bin/x64/sl.interposer.dll": "sl.interposer.dll",
    "bin/x64/sl.common.dll": "sl.common.dll",
    "bin/x64/sl.dlss.dll": "sl.dlss.dll",
    "bin/x64/nvngx_dlss.dll": "nvngx_dlss.dll",
    "bin/x64/nvngx_dlss.license.txt": "nvngx_dlss.license.txt",
    # E3: DLSS Frame Generation, Reflex (NvLowLatencyVk.dll - Reflex on Vulkan) and PC Latency markers.
    "bin/x64/sl.dlss_g.dll": "sl.dlss_g.dll",
    "bin/x64/nvngx_dlssg.dll": "nvngx_dlssg.dll",
    "bin/x64/sl.reflex.dll": "sl.reflex.dll",
    "bin/x64/sl.pcl.dll": "sl.pcl.dll",
    "bin/x64/NvLowLatencyVk.dll": "NvLowLatencyVk.dll",
    "bin/x64/reflex.license.txt": "reflex.license.txt",
    "license.txt": "streamline.license.txt",
}


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def download(url, dest):
    part = dest + ".part"
    print("  downloading %s" % url)
    with urllib.request.urlopen(url, timeout=120) as response, open(part, "wb") as out:
        total = int(response.headers.get("Content-Length") or 0)
        done = 0
        next_report = 0
        while True:
            chunk = response.read(1 << 20)
            if not chunk:
                break
            out.write(chunk)
            done += len(chunk)
            if total and done >= next_report:
                print("  %d / %d MB" % (done >> 20, total >> 20))
                next_report += 20 << 20
    os.replace(part, dest)


def main():
    if len(sys.argv) != 3:
        print("usage: python fetch_streamline.py <cache_dir> <bin_dir>")
        return 2
    cache_dir, bin_dir = sys.argv[1], sys.argv[2]
    os.makedirs(cache_dir, exist_ok=True)
    os.makedirs(bin_dir, exist_ok=True)

    zip_path = os.path.join(cache_dir, SL_ZIP)
    if os.path.isfile(zip_path) and sha256_of(zip_path) != SL_SHA256:
        print("  cached %s has a wrong checksum, downloading again" % SL_ZIP)
        os.remove(zip_path)
    if not os.path.isfile(zip_path):
        download(SL_URL, zip_path)
        digest = sha256_of(zip_path)
        if digest != SL_SHA256:
            os.remove(zip_path)
            print("ERROR: checksum mismatch for %s (got %s)" % (SL_ZIP, digest))
            return 1

    with zipfile.ZipFile(zip_path) as z:
        for member, name in FILES.items():
            target = os.path.join(bin_dir, name)
            if os.path.isfile(target) and os.path.getsize(target) == z.getinfo(member).file_size:
                with z.open(member) as src, open(target, "rb") as cur:
                    if hashlib.sha256(src.read()).digest() == hashlib.sha256(cur.read()).digest():
                        print("  %s (up to date)" % name)
                        continue
            try:
                with z.open(member) as src, open(target, "wb") as dst:
                    shutil.copyfileobj(src, dst)
            except PermissionError:
                print("ERROR: cannot write %s - close Godot and run the build again" % target)
                return 1
            print("  %s" % name)
    print("  Streamline %s runtime copied to %s" % (SL_VERSION, bin_dir))
    return 0


if __name__ == "__main__":
    sys.exit(main())
