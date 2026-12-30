"""Reproducible architecture-independent Debian package, including on macOS."""
import gzip
import io
import tarfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
VERSION = "0.3.2"
CONTROL = f"""Package: deskpet
Version: {VERSION}
Architecture: all
Section: games
Priority: optional
Maintainer: DeskPet <bogdanyzz17@users.noreply.github.com>
Depends: python3 (>= 3.9), python3-pyqt6 (>= 6.2), libx11-6, libxi6
Recommends: x11-utils, qt6-wayland
Description: Pixel-art desktop pets for Linux
 Six animated companions, local system reactions and optional Codex status.
"""


def tar(files):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode="w", format=tarfile.GNU_FORMAT) as archive:
        for path, (data, mode) in sorted(files.items()):
            info = tarfile.TarInfo("./"+path)
            info.size = len(data)
            info.mode = mode
            info.uname = info.gname = "root"
            archive.addfile(info, io.BytesIO(data))
    return gzip.compress(stream.getvalue(), mtime=0)


def package():
    files = {
        "usr/bin/deskpet": (b'#!/bin/sh\nexec /usr/bin/python3 -EsB /usr/share/deskpet/deskpet.py "$@"\n', 0o755),
        "usr/share/applications/deskpet.desktop": ((HERE/"deskpet.desktop").read_bytes(), 0o644),
        "usr/share/pixmaps/deskpet.png": ((HERE/"assets/deskpet.png").read_bytes(), 0o644),
    }
    for path in ["activity.py", "deskpet.py", "roaming.py", "assets/index.json", *[f"assets/{i}.png" for i in range(6)], "assets/deskpet.png"]:
        files["usr/share/deskpet/"+path] = ((HERE/path).read_bytes(), 0o644)
    dest = HERE.parent/"build"/f"deskpet_{VERSION}_all.deb"
    dest.parent.mkdir(exist_ok=True)
    control = tar({"control": (CONTROL.encode(), 0o644)})
    with dest.open("wb") as target:
        target.write(b"!<arch>\n")
        for name, payload in [("debian-binary", b"2.0\n"), ("control.tar.gz", control), ("data.tar.gz", tar(files))]:
            header = f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(payload):<10}`\n".encode()
            assert len(header) == 60
            target.write(header+payload+(b"\n" if len(payload) % 2 else b""))
    print(dest)


if __name__ == "__main__":
    package()
