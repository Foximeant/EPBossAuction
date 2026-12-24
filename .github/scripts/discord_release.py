#!/usr/bin/env python3
"""Создаёт карточку релиза EPBossAuction и отправляет её в Discord.

Карточка — PNG 1200×630 с градиентным фоном: крупно версия релиза и
карточки всех вкладок/модулей, входящих в поставку, с их версиями из TOC.
При --dry-run вебхук не требуется: скрипт только рисует PNG для проверки.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONT_PATH = ROOT / "EPBossAuction" / "fonts" / "DejaVuSans.ttf"
W, H = 1200, 630
CARD_NAME = "release-card.png"

# (папка, подпись на карточке, акцентный цвет)
ADDONS = (
    ("EPBossAuction", "EPBossAuction", (255, 207, 111)),
    ("EPBossAuction_Attendance", "Посещаемость", (111, 187, 255)),
    ("EPBossAuction_BiS", "BiS-листы", (197, 151, 255)),
    ("EPBossAuction_Games", "Мини-игры", (112, 222, 168)),
    ("EPBossAuction_Reserve", "Резерв", (255, 161, 108)),
    ("EPBossAuction_Stats", "Статистика", (99, 211, 226)),
)


def read_versions() -> list[tuple[str, str, tuple[int, int, int], str]]:
    result = []
    for folder, label, accent in ADDONS:
        toc = ROOT / folder / f"{folder}.toc"
        text = toc.read_text(encoding="utf-8-sig")
        m = re.search(r"^##\s*Version:\s*(\S+)\s*$", text, re.MULTILINE)
        if not m:
            raise SystemExit(f"no ## Version in {toc}")
        result.append((folder, label, accent, m.group(1)))
    return result


def mix(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[float, float, float]:
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def make_background() -> Image.Image:
    # Рисуем градиент в низком разрешении и растягиваем bicubic-ом: плавно и быстро.
    gw, gh = 240, 126
    low = Image.new("RGB", (gw, gh))
    px = low.load()
    c0 = (10, 14, 31)
    c1 = (39, 24, 86)
    c2 = (104, 48, 151)
    for y in range(gh):
        v = y / (gh - 1)
        for x in range(gw):
            u = x / (gw - 1)
            t = max(0.0, min(1.0, 0.16 + 0.66 * (0.52 * u + 0.48 * v)))
            if t < 0.55:
                base = mix(c0, c1, t / 0.55)
            else:
                base = mix(c1, c2, (t - 0.55) / 0.45)
            # Мягкое фиолетовое свечение справа сверху.
            g1 = math.exp(-(((u - 0.84) / 0.34) ** 2 + ((v - 0.10) / 0.48) ** 2))
            base = (base[0] + 62 * g1, base[1] + 25 * g1, base[2] + 89 * g1)
            # Тёплый отблеск слева снизу.
            g2 = math.exp(-(((u - 0.05) / 0.30) ** 2 + ((v - 0.93) / 0.40) ** 2))
            base = (base[0] + 70 * g2, base[1] + 37 * g2, base[2] + 15 * g2)
            # Едва заметный холодный блик слева сверху.
            g3 = math.exp(-(((u - 0.20) / 0.35) ** 2 + ((v - 0.04) / 0.30) ** 2))
            base = (base[0] + 10 * g3, base[1] + 24 * g3, base[2] + 38 * g3)
            px[x, y] = tuple(max(0, min(255, int(round(c)))) for c in base)
    return low.resize((W, H), Image.Resampling.LANCZOS).convert("RGBA")


def font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT_PATH), size)


def rounded(draw: ImageDraw.ImageDraw, box, radius, fill=None, outline=None, width=1):
    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=width)


def render_card(tag: str, out_path: Path) -> tuple[list[tuple[str, str, tuple[int, int, int], str]], str]:
    modules = read_versions()
    versions = {m[3] for m in modules}
    version = next(iter(versions)) if len(versions) == 1 else tag.lstrip("v")
    img = make_background()

    # Декоративные полупрозрачные элементы фона.
    deco = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dd = ImageDraw.Draw(deco)
    dd.ellipse((860, -250, 1460, 350), outline=(170, 130, 255, 30), width=2)
    dd.ellipse((730, -380, 1590, 480), outline=(170, 130, 255, 20), width=2)
    dd.ellipse((-260, 410, 420, 900), outline=(255, 184, 112, 22), width=2)
    for i in range(5):
        off = i * 26
        dd.line([(0, 430 + off), (W, 145 + off)], fill=(255, 255, 255, 7), width=1)
    img = Image.alpha_composite(img, deco)

    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    draw_main = ImageDraw.Draw(img)

    # Плашка «новый релиз».
    tag_text = "НОВЫЙ РЕЛИЗ"
    f_tag = font(25)
    tw = draw_main.textlength(tag_text, font=f_tag)
    pill = (64, 46, 64 + int(tw) + 44, 96)
    rounded(draw, pill, 16, fill=(255, 255, 255, 18), outline=(255, 216, 142, 150), width=2)
    draw_main.text((pill[0] + 22, 60), tag_text, font=f_tag, fill=(255, 222, 154, 255), stroke_width=1, stroke_fill=(255, 222, 154, 255))

    # Герой: название аддона и крупная версия справа.
    title = "EPBossAuction"
    f_title = font(80)
    draw_main.text((64, 113), title, font=f_title, fill=(248, 244, 255, 255), stroke_width=1, stroke_fill=(248, 244, 255, 255))
    draw_main.text((66, 208), "обновление аддона и модулей", font=font(31), fill=(201, 188, 232, 255))

    f_version = font(150)
    version_text = version
    vw = draw_main.textlength(version_text, font=f_version)
    vx = W - 64 - vw
    draw_main.text((vx, 82), version_text, font=f_version, fill=(255, 218, 147, 255), stroke_width=1, stroke_fill=(255, 218, 147, 255))

    # Разделитель и заголовок списка.
    draw.line((64, 282, W - 64, 282), fill=(255, 255, 255, 42), width=2)
    draw_main.text((66, 302), "СОСТАВ РЕЛИЗА", font=font(23), fill=(188, 176, 224, 255))

    # Сетка 2×3: каждый модуль + его версия из TOC.
    col_w, row_h, gap_x, gap_y = 528, 64, 16, 12
    x0, y0 = 64, 342
    f_name, f_ver = font(30), font(25)
    for i, (folder, label, accent, ver) in enumerate(modules):
        col, row = i % 2, i // 2
        x = x0 + col * (col_w + gap_x)
        y = y0 + row * (row_h + gap_y)
        rounded(draw, (x, y, x + col_w, y + row_h), 18,
                fill=(255, 255, 255, 15), outline=(255, 255, 255, 34), width=2)
        # цветная метка слева
        rounded(draw, (x + 18, y + 18, x + 24, y + row_h - 18), 3, fill=(*accent, 240))
        draw_main.text((x + 42, y + 13), label, font=f_name, fill=(247, 243, 255, 255))
        # версия-пилюля справа
        tw = draw_main.textlength(ver, font=f_ver)
        pw = int(tw) + 30
        px1 = x + col_w - 16
        px0 = px1 - pw
        rounded(draw, (px0, y + 14, px1, y + row_h - 14), 14,
                fill=(*accent, 32), outline=(*accent, 150), width=2)
        draw_main.text((px0 + 15, y + 18), ver, font=f_ver, fill=(*accent, 255))

    draw_main.text((66, 586), "GitHub Release", font=font(20), fill=(164, 151, 202, 255))
    rtext = "EPBossAuction"
    rw = draw_main.textlength(rtext, font=font(20))
    draw_main.text((W - 64 - rw, 586), rtext, font=font(20), fill=(164, 151, 202, 255))

    img = Image.alpha_composite(img, overlay).convert("RGB")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_path, "PNG", optimize=True)
    return modules, version


def discord_payload(release: dict, modules, version: str, role_id: str | None = None) -> dict:
    module_lines = "\n".join(f"• **{label}** — `{ver}`" for _, label, _, ver in modules)
    description = (release.get("body") or "").strip()
    if not description:
        description = "Опубликован новый релиз EPBossAuction."
    if len(description) > 3000:
        description = description[:2997].rstrip() + "…"
    embed = {
        "title": f"Новый релиз EPBossAuction {version}",
        "url": release.get("url") or None,
        "description": description,
        "color": 0x7C5CFF,
        "fields": [{"name": "Обновлённые модули и версии", "value": module_lines, "inline": False}],
        "image": {"url": f"attachment://{CARD_NAME}"},
        "footer": {"text": "EPBossAuction • GitHub Release"},
    }
    if release.get("published_at"):
        embed["timestamp"] = release["published_at"]
    if not embed["url"]:
        embed.pop("url")
    content = f"🚀 Новый релиз EPBossAuction {version}"
    allowed_mentions = {"parse": []}
    role_id = (role_id or "").strip()
    if role_id:
        if not re.fullmatch(r"\d{5,25}", role_id):
            raise SystemExit("DISCORD_RELEASE_ROLE_ID должен быть числовым ID роли Discord")
        content = f"<@&{role_id}> {content}"
        allowed_mentions["roles"] = [role_id]
    payload = {
        "username": "EPBossAuction",
        "content": content,
        "embeds": [embed],
        "allowed_mentions": allowed_mentions,
    }
    return payload


def send_discord(webhook: str, payload: dict, card_path: Path) -> None:
    boundary = "----EPBARelease" + uuid.uuid4().hex
    payload_bytes = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    chunks = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"payload_json\"\r\n\r\n".encode("utf-8"),
        payload_bytes,
        b"\r\n",
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"files[0]\"; filename=\"{CARD_NAME}\"\r\nContent-Type: image/png\r\n\r\n".encode("utf-8"),
        card_path.read_bytes(),
        b"\r\n",
        f"--{boundary}--\r\n".encode("utf-8"),
    ]
    body = b"".join(chunks)
    url = webhook + ("&" if "?" in webhook else "?") + "wait=true"
    req = urllib.request.Request(url, data=body, method="POST", headers={
        "Content-Type": f"multipart/form-data; boundary={boundary}",
        "User-Agent": "EPBossAuction-release-notifier",
    })
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            print("Discord response:", response.status)
            if response.status >= 300:
                raise SystemExit(f"Discord HTTP {response.status}")
    except urllib.error.HTTPError as e:
        detail = e.read().decode("utf-8", "replace")[:2000]
        raise SystemExit(f"Discord HTTP {e.code}: {detail}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", default=os.environ.get("RELEASE_TAG", "v4.3.0"))
    parser.add_argument("--card", type=Path, default=Path("release-card.png"))
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    modules, version = render_card(args.tag, args.card)
    print(f"card: {args.card} ({args.card.stat().st_size} bytes), version: {version}")
    if args.dry_run:
        return 0
    webhook = os.environ.get("DISCORD_WEBHOOK", "").strip()
    if not webhook:
        print("DISCORD_WEBHOOK is empty — release notification skipped.")
        return 0
    body = os.environ.get("RELEASE_BODY", "")
    if not body.strip():
        notes_path = ROOT / ".github" / "release-notes" / f"{args.tag}.md"
        if notes_path.is_file():
            body = notes_path.read_text(encoding="utf-8")
    release = {
        "url": os.environ.get("RELEASE_URL", ""),
        "body": body,
        "published_at": os.environ.get("RELEASE_PUBLISHED_AT", ""),
    }
    role_id = os.environ.get("DISCORD_RELEASE_ROLE_ID", "").strip()
    payload = discord_payload(release, modules, version, role_id)
    payload_path = args.card.with_suffix(".json")
    payload_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    send_discord(webhook, payload, args.card)
    print("Discord release notification sent.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
