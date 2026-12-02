#!/usr/bin/env python3
"""Download timestamped lyrics for the currently playing Spotify track."""

from pathlib import Path
from urllib.parse import quote
import subprocess

import requests

API = "https://lyricsapi-seven.vercel.app/api/lyrics?"


def metadata(field: str) -> str:
    result = subprocess.run(
        ["playerctl", "metadata", field, "-p", "spotify"],
        capture_output=True,
        text=True,
        check=False,
        timeout=3,
    )
    return result.stdout.strip() if result.returncode == 0 else ""


title = metadata("title")
artist = metadata("artist")
if not title or not artist:
    raise SystemExit(0)

lyrics_dir = Path.home() / ".lyrics"
lyrics_path = lyrics_dir / f"{artist} - {title}.lrc"
if lyrics_path.is_file() and lyrics_path.stat().st_size > 0:
    raise SystemExit(0)

try:
    response = requests.get(
        f"{API}q={quote(title + ' ' + artist)}",
        timeout=(3, 8),
    )
    response.raise_for_status()
    payload = response.json()
except (requests.RequestException, ValueError) as error:
    print(f"Could not fetch lyrics: {error}", file=__import__("sys").stderr)
    raise SystemExit(0)

if not isinstance(payload, list) or not payload:
    raise SystemExit(0)

entries = []
for item in payload:
    if not isinstance(item, dict):
        continue
    try:
        milliseconds = max(0, int(item["time"]))
    except (KeyError, TypeError, ValueError):
        continue

    minutes, remainder = divmod(milliseconds, 60_000)
    seconds, remainder_ms = divmod(remainder, 1_000)
    centiseconds = remainder_ms // 10
    words = str(item.get("words", "")).strip()
    entries.append(f"[{minutes:02d}:{seconds:02d}.{centiseconds:02d}] {words}")

if not entries:
    raise SystemExit(0)

lyrics_dir.mkdir(parents=True, exist_ok=True)
content = f"[ti:{title}]\n[ar:{artist}]\n" + "\n".join(entries)
temporary_path = lyrics_path.with_name(lyrics_path.name + ".tmp")
try:
    temporary_path.write_text(content, encoding="utf-8")
    temporary_path.replace(lyrics_path)
finally:
    temporary_path.unlink(missing_ok=True)
