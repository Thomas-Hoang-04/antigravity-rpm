#!/usr/bin/env python3
"""Builds a fake Antigravity release, laid out as the script downloads it.

    fixtures.py NET_DIR VERSION [--elf ARCH] [--asar-version V] [--no-deb]

NET_DIR is the fake network root: the file for https://host/path is NET_DIR/host/path.
It writes, for both platforms:
  - Google's bucket: .../antigravity-hub/<VERSION>-424242/linux-{x64,arm}/Antigravity.{deb,tar.gz}
  - the update feed:  <updater>/manifest/latest-x64-linux.yml (x86_64 .deb + its SHA-512)
  - the release list: <updater>/releases (newest entry is VERSION, listed out of order)
The app inside is tiny but shaped like the real one: ELF headers for the right CPU,
an app.asar with package.json + icon.png, the AppImage/deb resource files.

--elf ARCH         put binaries for ARCH (x86_64|aarch64) in every build (default: matching)
--asar-version V   package.json says V instead of VERSION
--no-deb           publish only the tarballs
"""
import argparse
import base64
import hashlib
import io
import json
import os
import struct
import tarfile
import zlib

UPDATER = "antigravity-hub-auto-updater-974169037036.us-central1.run.app"
BUCKET = "storage.googleapis.com/antigravity-public/antigravity-hub"
EXEC_ID = "424242"
ELF_MACHINE = {"x86_64": 62, "aarch64": 183}
GOOGLE_ARCH = {"x86_64": "x64", "aarch64": "arm"}


def png(size=64):
    raw = b"".join(b"\x00" + bytes([40, 110, 220, 255]) * size for _ in range(size))
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def elf(arch):
    head = b"\x7fELF" + bytes([2, 1, 1]) + bytes(9)          # 64-bit, little-endian
    head += struct.pack("<HH", 3, ELF_MACHINE[arch])         # e_type, e_machine
    return head + bytes(64 - len(head))


def asar(files):
    """Electron asar: pickled JSON header, then the file contents back to back."""
    index, blob = {}, b""
    for name, data in files.items():
        index[name] = {"size": len(data), "offset": str(len(blob))}
        blob += data
    header = json.dumps({"files": index}).encode()
    padded = header + bytes(-len(header) % 4)
    return struct.pack("<IIII", 4, 8 + len(padded), 4 + len(padded), len(header)) + padded + blob


def app_tree(version, elf_arch, asar_version):
    """{relative path: (bytes, mode)} for the app directory."""
    icon = png()
    return {
        "antigravity": (elf(elf_arch), 0o755),
        "chrome_crashpad_handler": (elf(elf_arch), 0o755),
        "chrome-sandbox": (elf(elf_arch), 0o4755),
        "version": (b"44.9.1", 0o644),
        "locales/en-US.pak": (b"pak", 0o644),
        "resources/app.asar": (asar({
            "package.json": json.dumps({"name": "antigravity", "version": asar_version}).encode(),
            "icon.png": icon,
        }), 0o644),
        "resources/bin/language_server": (elf(elf_arch), 0o755),
        "resources/package-type": (b"deb", 0o644),
        "resources/apparmor-profile": (b"profile", 0o644),
        "resources/app-update.yml": (b"provider: generic\n", 0o644),
    }, icon


def tar_bytes(entries, mode):
    out = io.BytesIO()
    with tarfile.open(fileobj=out, mode=mode) as t:
        dirs = set()
        for path, (data, perm) in sorted(entries.items()):
            parts = path.split("/")
            for i in range(1, len(parts)):
                d = "/".join(parts[:i])
                if d not in dirs:
                    dirs.add(d)
                    info = tarfile.TarInfo(d); info.type = tarfile.DIRTYPE; info.mode = 0o755
                    t.addfile(info)
            info = tarfile.TarInfo(path); info.size = len(data); info.mode = perm
            t.addfile(info, io.BytesIO(data))
    return out.getvalue()


def ar(members):
    out = b"!<arch>\n"
    for name, data in members:
        out += f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}`\n".encode() + data
        out += b"\n" if len(data) % 2 else b""
    return out


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("net"); ap.add_argument("version")
    ap.add_argument("--elf"); ap.add_argument("--asar-version"); ap.add_argument("--no-deb", action="store_true")
    a = ap.parse_args()

    deb_sha = {}
    for arch, garch in GOOGLE_ARCH.items():
        tree, icon = app_tree(a.version, a.elf or arch, a.asar_version or a.version)
        base = f"{a.net}/{BUCKET}/{a.version}-{EXEC_ID}/linux-{garch}"
        # Tarball: one top folder, as the download page's .tar.gz has.
        write(f"{base}/Antigravity.tar.gz",
              tar_bytes({f"Antigravity-{garch}/{p}": v for p, v in tree.items()}, "w:gz"))
        if a.no_deb:
            continue
        data = {f"./opt/Antigravity/{p}": v for p, v in tree.items()}
        data["./usr/share/icons/hicolor/512x512/apps/antigravity.png"] = (icon, 0o644)
        data["./usr/share/applications/antigravity.desktop"] = (b"[Desktop Entry]\nName=Antigravity\n", 0o644)
        control = {"./control": (f"Package: antigravity\nVersion: {a.version}\n".encode(), 0o644)}
        deb = ar([("debian-binary", b"2.0\n"), ("control.tar.xz", tar_bytes(control, "w:xz")),
                  ("data.tar.xz", tar_bytes(data, "w:xz"))])
        write(f"{base}/Antigravity.deb", deb)
        deb_sha[arch] = base64.b64encode(hashlib.sha512(deb).digest()).decode()

    url = f"https://{BUCKET}/{a.version}-{EXEC_ID}/linux-x64"
    appimage_sha = base64.b64encode(hashlib.sha512(b"appimage").digest()).decode()
    manifest = f"version: {a.version}\nfiles:\n"
    manifest += f"  - url: {url}/Antigravity.AppImage\n    sha512: {appimage_sha}\n    size: 8\n"
    if "x86_64" in deb_sha:
        manifest += f"  - url: {url}/Antigravity.deb\n    sha512: {deb_sha['x86_64']}\n    size: 1\n"
    manifest += f"path: Antigravity.AppImage\nsha512: {appimage_sha}\n"
    write(f"{a.net}/{UPDATER}/manifest/latest-x64-linux.yml", manifest.encode())

    releases = [{"version": "0.9.0", "execution_id": "1"},
                {"version": a.version, "execution_id": EXEC_ID},
                {"version": "0.10.2", "execution_id": "2"}]
    write(f"{a.net}/{UPDATER}/releases", json.dumps(releases).encode())


if __name__ == "__main__":
    main()
