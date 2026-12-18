#!/usr/bin/env python3
"""Generate a complete APT repository (Cydia / Sileo / Zebra) from built .deb files."""

import argparse
import bz2
import email.utils
import gzip
import hashlib
import lzma
import shutil
import subprocess
from pathlib import Path


def hash_file(path: Path):
    data = path.read_bytes()
    return {
        "size": len(data),
        "md5": hashlib.md5(data).hexdigest(),
        "sha1": hashlib.sha1(data).hexdigest(),
        "sha256": hashlib.sha256(data).hexdigest(),
        "sha512": hashlib.sha512(data).hexdigest(),
    }


def extract_control(deb_path: Path) -> str:
    res = subprocess.run(
        ["dpkg-deb", "-f", str(deb_path)],
        check=True,
        capture_output=True,
        text=True,
    )
    return res.stdout.strip()


def build_repo(deb_paths, static_dir: Path, out_dir: Path):
    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    # Copy static site assets (index.html, CydiaIcon.png, depictions/)
    for item in static_dir.iterdir():
        if item.name in ("build_repo.py", "__pycache__") or item.name.startswith("."):
            continue
        dest = out_dir / item.name
        if item.is_dir():
            shutil.copytree(item, dest)
        else:
            shutil.copy2(item, dest)

    # Disable Jekyll on GitHub Pages so raw APT files are served untouched
    (out_dir / ".nojekyll").write_text("", encoding="utf-8")

    debs_dir = out_dir / "debs"
    debs_dir.mkdir(parents=True, exist_ok=True)

    stanzas = []
    for deb in sorted(deb_paths):
        deb = Path(deb)
        dest_deb = debs_dir / deb.name
        shutil.copy2(deb, dest_deb)

        control_text = extract_control(dest_deb)
        hashes = hash_file(dest_deb)
        stanza = "\n".join([
            control_text,
            f"Filename: debs/{dest_deb.name}",
            f"Size: {hashes['size']}",
            f"MD5sum: {hashes['md5']}",
            f"SHA1: {hashes['sha1']}",
            f"SHA256: {hashes['sha256']}",
            f"SHA512: {hashes['sha512']}",
        ])
        stanzas.append(stanza)

    packages_content = ("\n\n".join(stanzas) + "\n\n").encode("utf-8")
    (out_dir / "Packages").write_bytes(packages_content)

    # Compress Packages in gz, bz2, and xz for full Cydia / Zebra / Sileo support
    (out_dir / "Packages.gz").write_bytes(gzip.compress(packages_content, compresslevel=9))
    (out_dir / "Packages.bz2").write_bytes(bz2.compress(packages_content, compresslevel=9))
    (out_dir / "Packages.xz").write_bytes(lzma.compress(packages_content, preset=9))

    index_files = ["Packages", "Packages.gz", "Packages.bz2", "Packages.xz"]
    md5_lines = []
    sha256_lines = []
    for fname in index_files:
        h = hash_file(out_dir / fname)
        md5_lines.append(f" {h['md5']} {h['size']:>10} {fname}")
        sha256_lines.append(f" {h['sha256']} {h['size']:>10} {fname}")

    now_rfc2822 = email.utils.formatdate(usegmt=True).replace("GMT", "+0000")
    release_lines = [
        "Origin: PadFullDate Repo",
        "Label: PadFullDate",
        "Suite: stable",
        "Version: 1.0",
        "Codename: ios",
        f"Date: {now_rfc2822}",
        "Architectures: iphoneos-arm",
        "Components: main",
        "Description: Official APT repository for PadFullDate (modern iPad full-date status bar for iOS 7-12).",
        "MD5Sum:",
        *md5_lines,
        "SHA256:",
        *sha256_lines,
        "",
    ]
    (out_dir / "Release").write_text("\n".join(release_lines), encoding="utf-8")
    print(f"Generated APT repository in {out_dir} with {len(stanzas)} package(s).")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--deb", nargs="+", required=True, help="Path(s) to .deb packages")
    parser.add_argument("--static", default="repo", help="Static repo assets directory")
    parser.add_argument("--out", default="repo_site", help="Output APT repository directory")
    args = parser.parse_args()
    build_repo(args.deb, Path(args.static), Path(args.out))


if __name__ == "__main__":
    main()
