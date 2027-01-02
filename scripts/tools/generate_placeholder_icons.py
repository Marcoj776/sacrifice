#!/usr/bin/env python3
"""Generate crisp 64x64 placeholder unit icons for all 53 Sacrifice units.

Reads docs/reference/sacrifice_units.json and writes assets/icons/units/<unit_id>.png
using 2x supersampling (128x128 -> 64x64 LANCZOS) with per-god color palettes,
distinct role glyphs, unique 2-character monograms per god, and level pips (1-5).
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
UNITS_JSON = ROOT / "docs" / "reference" / "sacrifice_units.json"
OUT_DIR = ROOT / "assets" / "icons" / "units"

SUPER = 128
FINAL = 64

# Matched to GameConstants.god_color / god_accent_color
GOD_PALETTES: dict[str, tuple[tuple[int, int, int], tuple[int, int, int], tuple[int, int, int]]] = {
    "Persephone": ((18, 62, 38), (56, 204, 112), (176, 250, 178)),
    "James": ((66, 48, 28), (194, 138, 66), (246, 204, 124)),
    "Stratos": ((20, 56, 86), (76, 189, 255), (192, 240, 255)),
    "Pyro": ((84, 28, 16), (255, 102, 36), (255, 206, 86)),
    "Charnel": ((60, 18, 36), (199, 46, 107), (252, 118, 162)),
    "All": ((18, 60, 68), (71, 245, 224), (196, 255, 248)),
}

UNIT_SPECIAL_PALETTES: dict[str, tuple[tuple[int, int, int], tuple[int, int, int], tuple[int, int, int]]] = {
    "manahoar": ((16, 66, 72), (62, 238, 224), (206, 255, 250)),
    "sac_doctor": ((36, 38, 86), (120, 138, 255), (214, 226, 255)),
}

CUSTOM_MONOGRAMS: dict[str, str] = {
    "dragon_hatchling": "DH",
    "sac_doctor": "SD",
    "manahoar": "MH",
    "flame_minion": "FM",
    "storm_giant": "SG",
    "earthfling": "EF",
    "boulderdash": "BD",
    "jabberrocky": "JR",
    "netherfiend": "NF",
    "hellmouth": "HM",
    "abomination": "AB",
    "tickferno": "TF",
    "pyrodactyl": "PD",
    "pyromaniac": "PM",
    "silverback": "SB",
    "warmonger": "WM",
    "frostwolf": "FW",
    "gargoyle": "GG",
    "firefist": "FF",
    "spitfire": "SF",
    "deadeye": "DE",
    "flummox": "FX",
    "flurry": "FL",
}


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    ]
    for path in candidates:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def assign_monograms(entries: list[dict]) -> dict[str, str]:
    used_per_god: dict[str, set[str]] = {}
    result: dict[str, str] = {}

    for entry in entries:
        uid = entry["id"]
        god = entry.get("god", "All")
        used = used_per_god.setdefault(god, set())
        name_words = [w for w in entry["name"].replace("-", " ").split() if w]

        if uid in CUSTOM_MONOGRAMS and CUSTOM_MONOGRAMS[uid] not in used:
            mono = CUSTOM_MONOGRAMS[uid]
        else:
            candidates: list[str] = []
            if len(name_words) >= 2:
                candidates.append((name_words[0][0] + name_words[1][0]).upper())
            alpha = "".join(ch for ch in entry["name"].upper() if ch.isalpha())
            if len(alpha) >= 2:
                candidates.append(alpha[:2])
                for i in range(1, len(alpha)):
                    candidates.append(alpha[0] + alpha[i])
                for i in range(len(alpha) - 1):
                    candidates.append(alpha[i] + alpha[i + 1])
            mono = next((c for c in candidates if c not in used), alpha[:2].ljust(2, "X"))

        used.add(mono)
        result[uid] = mono
    return result


def mix(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return (
        int(round(c1[0] + (c2[0] - c1[0]) * t)),
        int(round(c1[1] + (c2[1] - c1[1]) * t)),
        int(round(c1[2] + (c2[2] - c1[2]) * t)),
    )


def draw_background(img: Image.Image, dark: tuple[int, int, int], primary: tuple[int, int, int], accent: tuple[int, int, int]) -> None:
    px = img.load()
    cx, cy = SUPER * 0.5, SUPER * 0.44
    max_r = SUPER * 0.72
    for y in range(SUPER):
        for x in range(SUPER):
            dx = (x - cx) / max_r
            dy = (y - cy) / max_r
            d = min(math.sqrt(dx * dx + dy * dy), 1.0)
            if d < 0.48:
                t = d / 0.48
                col = mix(mix(primary, accent, 0.25), primary, t)
            else:
                t = (d - 0.48) / 0.52
                col = mix(primary, dark, t)
            px[x, y] = (*col, 255)

    # Mask to crisp rounded square medallion
    mask = Image.new("L", (SUPER, SUPER), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([4, 4, SUPER - 5, SUPER - 5], radius=22, fill=255)
    img.putalpha(mask)


def draw_role_glyph(draw: ImageDraw.ImageDraw, entry: dict, accent: tuple[int, int, int], primary: tuple[int, int, int]) -> None:
    uid = entry["id"]
    utype = entry.get("type", "")
    mv_cls = entry.get("movement_class", "Ground")
    atk_cls = entry.get("attack_class", "Melee")

    glow = (*accent, 75)
    line = (*accent, 215)
    soft_fill = (*primary, 135)
    cx, cy = 64, 46

    if uid == "manahoar":
        # Glowing mana crystal inside orbiting ring
        draw.ellipse([cx - 32, cy - 32, cx + 32, cy + 32], outline=line, width=5)
        draw.ellipse([cx - 21, cy - 21, cx + 21, cy + 21], fill=glow, outline=line, width=3)
        diamond = [(cx, cy - 22), (cx + 14, cy), (cx, cy + 22), (cx - 14, cy)]
        draw.polygon(diamond, fill=(*accent, 225), outline=(255, 255, 255, 230))
        return

    if uid == "sac_doctor":
        # Arcane ritual cross + syringe point
        draw.ellipse([cx - 28, cy - 28, cx + 28, cy + 28], fill=glow, outline=line, width=4)
        draw.rectangle([cx - 7, cy - 22, cx + 7, cy + 22], fill=(*accent, 225))
        draw.rectangle([cx - 22, cy - 7, cx + 22, cy + 7], fill=(*accent, 225))
        draw.line([(cx, cy - 31), (cx, cy - 22)], fill=(255, 255, 255, 235), width=4)
        return

    if uid == "dragon_hatchling":
        # Winged flame egg
        draw.polygon([(cx - 10, cy), (cx - 38, cy - 18), (cx - 28, cy + 8)], fill=soft_fill, outline=line)
        draw.polygon([(cx + 10, cy), (cx + 38, cy - 18), (cx + 28, cy + 8)], fill=soft_fill, outline=line)
        draw.ellipse([cx - 16, cy - 22, cx + 16, cy + 22], fill=(*accent, 210), outline=(255, 255, 255, 210), width=3)
        return

    if utype == "Titan":
        # Crowned horned titan emblem
        draw.polygon([(cx - 34, cy - 2), (cx - 24, cy - 28), (cx - 10, cy - 10), (cx, cy - 32), (cx + 10, cy - 10), (cx + 24, cy - 28), (cx + 34, cy - 2), (cx + 22, cy + 20), (cx - 22, cy + 20)], fill=soft_fill, outline=line)
        draw.polygon([(cx, cy - 22), (cx + 16, cy + 2), (cx, cy + 22), (cx - 16, cy + 2)], fill=(*accent, 195))
    elif mv_cls == "Air":
        # Swept wings emblem
        draw.polygon([(cx, cy - 6), (cx - 42, cy - 24), (cx - 28, cy + 8), (cx - 10, cy + 2)], fill=soft_fill, outline=line)
        draw.polygon([(cx, cy - 6), (cx + 42, cy - 24), (cx + 28, cy + 8), (cx + 10, cy + 2)], fill=soft_fill, outline=line)
        draw.polygon([(cx, cy - 20), (cx + 10, cy + 16), (cx, cy + 8), (cx - 10, cy + 16)], fill=(*accent, 220))
    elif utype in ("Artillery", "Sniper"):
        # Crosshair / burst reticle
        draw.ellipse([cx - 24, cy - 24, cx + 24, cy + 24], fill=glow, outline=line, width=4)
        draw.line([(cx - 34, cy), (cx - 10, cy)], fill=line, width=4)
        draw.line([(cx + 10, cy), (cx + 34, cy)], fill=line, width=4)
        draw.line([(cx, cy - 34), (cx, cy - 10)], fill=line, width=4)
        draw.line([(cx, cy + 10), (cx, cy + 34)], fill=line, width=4)
        draw.ellipse([cx - 6, cy - 6, cx + 6, cy + 6], fill=(*accent, 235))
    elif utype == "Tank":
        # Heavy shield crest
        shield = [(cx, cy - 26), (cx + 26, cy - 16), (cx + 22, cy + 10), (cx, cy + 28), (cx - 22, cy + 10), (cx - 26, cy - 16)]
        draw.polygon(shield, fill=soft_fill, outline=line)
        draw.line([(cx, cy - 22), (cx, cy + 22)], fill=(*accent, 200), width=4)
        draw.line([(cx - 20, cy - 4), (cx + 20, cy - 4)], fill=(*accent, 200), width=4)
    elif utype == "Bug" or atk_cls == "Pacifist":
        # Radiant scarab / sun crest
        for i in range(8):
            ang = i * (math.pi / 4.0)
            x2 = cx + math.cos(ang) * 28
            y2 = cy + math.sin(ang) * 28
            draw.line([(cx, cy), (x2, y2)], fill=line, width=3)
        draw.ellipse([cx - 15, cy - 19, cx + 15, cy + 19], fill=soft_fill, outline=(*accent, 235), width=4)
    elif atk_cls == "Ranged":
        # Pointed magic bolt / arrowhead
        draw.polygon([(cx, cy - 28), (cx + 22, cy + 16), (cx, cy + 4), (cx - 22, cy + 16)], fill=soft_fill, outline=line)
        draw.line([(cx, cy - 24), (cx, cy + 26)], fill=(*accent, 230), width=4)
    else:
        # Crossed melee blades
        draw.line([(cx - 24, cy + 20), (cx + 24, cy - 22)], fill=line, width=6)
        draw.line([(cx + 24, cy + 20), (cx - 24, cy - 22)], fill=line, width=6)
        draw.line([(cx - 20, cy + 6), (cx - 6, cy + 20)], fill=(*accent, 210), width=5)
        draw.line([(cx + 20, cy + 6), (cx + 6, cy + 20)], fill=(*accent, 210), width=5)


def render_icon(entry: dict, mono: str, font: ImageFont.FreeTypeFont | ImageFont.ImageFont) -> Image.Image:
    uid = entry["id"]
    god = entry.get("god", "All")
    dark, primary, accent = UNIT_SPECIAL_PALETTES.get(uid, GOD_PALETTES.get(god, GOD_PALETTES["All"]))
    level = entry.get("level")
    if level is None:
        level = 5 if uid == "dragon_hatchling" else 1
    level = max(1, min(int(level), 5))

    img = Image.new("RGBA", (SUPER, SUPER), (0, 0, 0, 0))
    draw_background(img, dark, primary, accent)
    draw = ImageDraw.Draw(img)

    # Outer & inner metallic medallion border
    draw.rounded_rectangle([4, 4, SUPER - 5, SUPER - 5], radius=22, outline=(*accent, 235), width=5)
    draw.rounded_rectangle([10, 10, SUPER - 11, SUPER - 11], radius=16, outline=(12, 16, 22, 140), width=3)

    # Subtle bottom plate for crisp monogram & level pips
    draw.rounded_rectangle([14, 62, SUPER - 15, SUPER - 14], radius=12, fill=(10, 14, 22, 175))

    # Role silhouette glyph in upper area
    draw_role_glyph(draw, entry, accent, primary)

    # High-contrast 2-character creature monogram
    bbox = draw.textbbox((0, 0), mono, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    tx = (SUPER - tw) * 0.5 - bbox[0]
    ty = 65 - bbox[1] + (30 - th) * 0.5
    draw.text((tx + 2, ty + 2), mono, font=font, fill=(0, 0, 0, 220))
    draw.text((tx, ty), mono, font=font, fill=(255, 255, 255, 255))

    # Level pips (1-5) along bottom edge
    pip_r = 4
    spacing = 14
    start_x = SUPER * 0.5 - (level - 1) * spacing * 0.5
    py = 105
    for i in range(level):
        px = start_x + i * spacing
        draw.ellipse([px - pip_r - 1, py - pip_r - 1, px + pip_r + 1, py + pip_r + 1], fill=(0, 0, 0, 190))
        draw.ellipse([px - pip_r, py - pip_r, px + pip_r, py + pip_r], fill=(*accent, 255))

    return img.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def main() -> int:
    data = json.loads(UNITS_JSON.read_text(encoding="utf-8"))
    entries: list[dict] = list(data["creatures"])
    for other in data["other_units"]:
        if other["id"] in ("dragon_hatchling", "sac_doctor"):
            entries.append(other)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    monograms = assign_monograms(entries)
    font = load_font(34)

    for entry in entries:
        uid = entry["id"]
        icon = render_icon(entry, monograms[uid], font)
        icon.save(OUT_DIR / f"{uid}.png", format="PNG")

    print(f"Generated {len(entries)} placeholder unit icons in {OUT_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
