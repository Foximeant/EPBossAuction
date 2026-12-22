#!/usr/bin/env python3
"""Проверяет TOC ядра и всех модулей без запуска WoW.

- все шесть TOC на месте;
- Interface = 50400;
- Version одинаковый у ядра и модулей (и совпадает с --tag vX.Y.Z, если задан);
- все файлы из списков TOC существуют (регистр имени допускается разный:
  Windows-клиент WoW его не различает, smoke_548.lua тоже).
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
EXPECTED = (
    "EPBossAuction",
    "EPBossAuction_Attendance",
    "EPBossAuction_BiS",
    "EPBossAuction_Games",
    "EPBossAuction_Reserve",
    "EPBossAuction_Stats",
)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", default=None, help="ожидаемый тег релиза, например v4.2.0")
    args = parser.parse_args()

    errors: list[str] = []
    versions: dict[str, str] = {}
    for folder in EXPECTED:
        toc = ROOT / folder / f"{folder}.toc"
        if not toc.is_file():
            errors.append(f"{toc.relative_to(ROOT)}: файл отсутствует")
            continue
        fields: dict[str, str] = {}
        listed: list[str] = []
        for raw in toc.read_text(encoding="utf-8-sig").splitlines():
            line = raw.strip()
            if not line:
                continue
            if line.startswith("##"):
                m = re.match(r"##\s*([^:]+):\s*(.*)$", line)
                if m:
                    fields[m.group(1).strip()] = m.group(2).strip()
            elif not line.startswith("#"):
                listed.append(line.replace("\\", "/"))
        if fields.get("Interface") != "50400":
            errors.append(f"{toc.relative_to(ROOT)}: Interface={fields.get('Interface')!r}, ожидалось '50400'")
        if not fields.get("Version"):
            errors.append(f"{toc.relative_to(ROOT)}: нет ## Version:")
        else:
            versions[folder] = fields["Version"]
        if not listed:
            errors.append(f"{toc.relative_to(ROOT)}: список файлов пуст")
            continue
        actual = {}
        for p in (ROOT / folder).rglob("*"):
            if p.is_file():
                actual[p.relative_to(ROOT / folder).as_posix().lower()] = p
        for rel in listed:
            if not (ROOT / folder / rel).is_file() and rel.lower() not in actual:
                errors.append(f"{toc.relative_to(ROOT)}: нет файла {rel}")
            elif not (ROOT / folder / rel).is_file():
                print(f"warning: {folder}/{rel}: регистр имени отличается от файла на диске")

    distinct = set(versions.values())
    if len(distinct) != 1:
        errors.append(f"версии TOC не совпадают: {versions}")
    else:
        version = next(iter(distinct))
        if args.tag:
            expected = args.tag[1:] if args.tag.startswith("v") else args.tag
            if version != expected:
                errors.append(f"тег {args.tag!r} не совпадает с версией TOC {version!r}")
        print(f"EPBossAuction {version}: {len(EXPECTED)} TOC проверены")

    for err in errors:
        print("ERROR:", err, file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
