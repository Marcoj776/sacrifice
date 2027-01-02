#!/usr/bin/env python3
"""Fetch official Sacrifice Wiki CR-icon-*.png unit icons into assets/icons/units/.

Run this locally from a network that can access static.wikia.nocookie.net without
a Cloudflare challenge. Zero external dependencies (Python 3 stdlib only).

Examples:
  python3 scripts/tools/fetch_wiki_icons.py --dry-run
  python3 scripts/tools/fetch_wiki_icons.py
  python3 scripts/tools/fetch_wiki_icons.py --only druid --only troll
  python3 scripts/tools/fetch_wiki_icons.py --keep-existing
"""

from __future__ import annotations

import argparse
import json
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UNITS_JSON = ROOT / "docs" / "reference" / "sacrifice_units.json"
DEFAULT_OUT_DIR = ROOT / "assets" / "icons" / "units"
API_URL = "https://sacrifice-shiny.fandom.com/api.php"
WIKI_REFERER = "https://sacrifice-shiny.fandom.com/"
BROWSER_UA = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
)
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"


def normalize_icon_key(filename: str) -> str:
    stem = filename
    if stem.startswith("CR-icon-"):
        stem = stem[len("CR-icon-") :]
    if "." in stem:
        stem = stem.rsplit(".", 1)[0]
    return stem.strip().lower().replace(" ", "_")


def load_unit_entries() -> list[dict]:
    data = json.loads(UNITS_JSON.read_text(encoding="utf-8"))
    entries: list[dict] = list(data.get("creatures", []))
    for other in data.get("other_units", []):
        if other.get("id") in ("dragon_hatchling", "sac_doctor"):
            entries.append(other)
    return entries


def query_wiki_icons() -> dict[str, dict]:
    icon_map: dict[str, dict] = {}
    cont: str | None = None
    while True:
        params = {
            "action": "query",
            "list": "allimages",
            "aiprefix": "CR-icon-",
            "ailimit": "500",
            "aiprop": "url|size|dimensions",
            "format": "json",
        }
        if cont:
            params["aicontinue"] = cont
        url = f"{API_URL}?{urllib.parse.urlencode(params)}"
        req = urllib.request.Request(url, headers={"User-Agent": BROWSER_UA})
        with urllib.request.urlopen(req, timeout=20) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
        for im in payload.get("query", {}).get("allimages", []):
            name = im.get("name", "")
            key = normalize_icon_key(name)
            icon_map[key] = im
        if "continue" in payload and "aicontinue" in payload["continue"]:
            cont = payload["continue"]["aicontinue"]
        else:
            break
    return icon_map


def download_png(url: str) -> bytes:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": BROWSER_UA,
            "Accept": "image/png,image/webp,image/*,*/*;q=0.8",
            "Referer": WIKI_REFERER,
        },
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        raw = resp.read()
    if not raw.startswith(PNG_MAGIC):
        raise ValueError(f"Downloaded data is not a valid PNG (got {raw[:8]!r})")
    return raw


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Download official Sacrifice Wiki CR-icon-*.png files for all 53 game units."
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=DEFAULT_OUT_DIR,
        help=f"Destination directory for <unit_id>.png files (default: {DEFAULT_OUT_DIR})",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Query the wiki API and print planned icon mappings without downloading files.",
    )
    parser.add_argument(
        "--only",
        action="append",
        default=[],
        metavar="UNIT_ID",
        help="Only fetch the specified unit_id (may be repeated).",
    )
    group = parser.add_mutually_exclusive_group()
    group.add_argument(
        "--force",
        action="store_true",
        default=True,
        help="Overwrite existing PNG files (default).",
    )
    group.add_argument(
        "--keep-existing",
        action="store_true",
        help="Skip units whose <unit_id>.png already exists.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    units = load_unit_entries()
    if args.only:
        only_set = {u.strip().lower() for u in args.only}
        units = [u for u in units if u["id"].lower() in only_set]
        if not units:
            print(f"No matching units found for --only {args.only}", file=sys.stderr)
            return 1

    print(f"Querying Sacrifice Wiki API for CR-icon-* files ({len(units)} target unit(s))...")
    try:
        icon_map = query_wiki_icons()
    except Exception as exc:
        print(f"ERROR: Failed to query wiki API: {exc}", file=sys.stderr)
        return 1

    args.out_dir.mkdir(parents=True, exist_ok=True)
    downloaded = 0
    skipped = 0
    missing = 0
    failed = 0

    for unit in units:
        uid = unit["id"]
        dest = args.out_dir / f"{uid}.png"
        info = icon_map.get(uid)
        if info is None:
            print(f"[MISSING] {uid}: no CR-icon-*.png found on wiki")
            missing += 1
            continue
        src_url = info.get("url", "")
        src_name = info.get("name", "")
        if args.dry_run:
            print(f"[DRY-RUN] {uid} <- {src_name} ({src_url}) -> {dest}")
            continue
        if args.keep_existing and dest.exists():
            print(f"[SKIP]    {uid}: {dest} already exists")
            skipped += 1
            continue
        try:
            png_bytes = download_png(src_url)
            dest.write_bytes(png_bytes)
            print(f"[OK]      {uid} <- {src_name} ({len(png_bytes)} bytes)")
            downloaded += 1
        except (urllib.error.HTTPError, urllib.error.URLError, ValueError) as exc:
            print(f"[FAIL]    {uid} <- {src_name}: {exc}", file=sys.stderr)
            failed += 1

    if args.dry_run:
        print(f"Dry run complete: {len(units) - missing} mapped, {missing} missing.")
    else:
        print(
            f"Done: {downloaded} downloaded, {skipped} skipped, "
            f"{missing} missing, {failed} failed."
        )
    return 1 if failed > 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
