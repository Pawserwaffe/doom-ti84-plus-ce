"""Download shareware Doom 1.9 and the extra pictures, and make the 20 level files in the folder "levels".

Usage: python get_levels.py
"""
import hashlib
import io
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[2]
# The unmodified doom1.wad, as packaged by Debian. convert.py checks the WAD itself.
WAD_URL = "https://deb.debian.org/debian/pool/non-free/d/doom-wad-shareware/doom-wad-shareware_1.9.fixed.orig.tar.gz"
WAD_NAME = "doom-wad-shareware-1.9.fixed/doom1.wad"
PICTURES_URL = "https://github.com/FrenkelS/jWadUtil/archive/61bd510a6db9fff1c8ccfbba701c8b0b2d83e210.zip"
PICTURES_SHA256 = "75076b03abbd298ff6c421adba30410893f6a02368cf2113cfe9e660c6f652e7"  # of all the pictures together, in order of name


def download(url):
    print("Downloading", url)
    with urllib.request.urlopen(url, timeout=60) as reply:
        return io.BytesIO(reply.read())


with tempfile.TemporaryDirectory() as temp:
    wad = Path(temp, "doom1.wad")
    with tarfile.open(fileobj=download(WAD_URL)) as tar:
        wad.write_bytes(tar.extractfile(WAD_NAME).read())

    digest = hashlib.sha256()
    with zipfile.ZipFile(download(PICTURES_URL)) as pictures:
        for name in sorted(pictures.namelist()):
            path = PurePosixPath(name)
            if path.suffix == ".LMP" and path.parent.name == "resources":
                data = pictures.read(name)
                digest.update(data)
                Path(temp, path.name).write_bytes(data)
    if digest.hexdigest() != PICTURES_SHA256:
        sys.exit("The downloaded pictures are not the expected ones: " + digest.hexdigest())

    done = subprocess.run([sys.executable, str(ROOT / "doom" / "tools" / "convert.py"), str(wad), temp, str(ROOT / "levels")])
    if done.returncode:
        sys.exit(done.returncode)
print("The level files are in", ROOT / "levels")
