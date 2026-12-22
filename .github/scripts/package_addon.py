#!/usr/bin/env python3
"""Собирает релизный zip из ядра и всех пяти модулей.

В архив попадают только папки аддонов и только рантайм-файлы:
.lua, .toc и ресурсы (.tga/.ttf/.ogg). Тесты, руководства, SVG-исходники
и превью в поставку не входят.
"""
from __future__ import annotations

import argparse
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ADDONS = (
    "EPBossAuction",
    "EPBossAuction_Attendance",
    "EPBossAuction_BiS",
    "EPBossAuction_Games",
    "EPBossAuction_Reserve",
    "EPBossAuction_Stats",
)
RUNTIME_EXTENSIONS = {".lua", ".toc", ".tga", ".ttf", ".ogg"}


def build_archive(destination: Path) -> int:
    destination.parent.mkdir(parents=True, exist_ok=True)
    entries = []
    for folder in ADDONS:
        addon_dir = ROOT / folder
        if not addon_dir.is_dir():
            raise SystemExit(f"missing addon directory: {folder}")
        for path in sorted(addon_dir.rglob("*")):
            if path.is_file() and path.suffix.lower() in RUNTIME_EXTENSIONS:
                entries.append(path)
    expected_tocs = {f"{folder}/{folder}.toc" for folder in ADDONS}
    actual_tocs = {p.relative_to(ROOT).as_posix() for p in entries if p.suffix.lower() == ".toc"}
    if expected_tocs != actual_tocs:
        raise SystemExit(f"TOC set mismatch: missing={expected_tocs - actual_tocs}, unexpected={actual_tocs - expected_tocs}")
    with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for path in entries:
            archive.write(path, path.relative_to(ROOT).as_posix())
    with zipfile.ZipFile(destination) as archive:
        bad = archive.testzip()
        if bad:
            raise SystemExit(f"corrupt archive member: {bad}")
        names = archive.namelist()
        if not expected_tocs.issubset(names):
            raise SystemExit("archive is missing a module TOC")
        for name in names:
            if not name.startswith(tuple(folder + "/" for folder in ADDONS)):
                raise SystemExit(f"unexpected archive member: {name}")
            if Path(name).suffix.lower() not in RUNTIME_EXTENSIONS:
                raise SystemExit(f"non-runtime file entered archive: {name}")
    return len(entries)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path, help="путь к будущему zip")
    args = parser.parse_args()
    count = build_archive(args.output)
    print(f"{args.output}: {count} files, {args.output.stat().st_size} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
