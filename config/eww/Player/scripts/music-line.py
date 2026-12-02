#!/usr/bin/env python3
"""Update the cached lyric line for the currently playing Spotify track."""

from pathlib import Path
import re
import subprocess

SOURCE = "spotify"
LYRIC_LINE = re.compile(r"^\[(\d{2}):(\d{2})(?:[.:]\d+)?\]\s*(.*)$")


def metadata(field: str) -> str:
    result = subprocess.run(
        ["playerctl", "metadata", field, "-p", SOURCE],
        capture_output=True,
        text=True,
        check=False,
        timeout=3,
    )
    return result.stdout.strip() if result.returncode == 0 else ""


title = metadata("title")
artist = metadata("artist")
position_text = subprocess.run(
    ["playerctl", "position", "-p", SOURCE],
    capture_output=True,
    text=True,
    check=False,
    timeout=3,
).stdout.strip()

if not title or not artist or not position_text:
    raise SystemExit(0)

try:
    current_second = int(float(position_text))
except ValueError:
    raise SystemExit(0)

lyrics_path = Path.home() / ".lyrics" / f"{artist} - {title}.lrc"
if not lyrics_path.is_file():
    raise SystemExit(0)

cache_path = Path.home() / ".cache" / "line.txt"
cache_path.parent.mkdir(parents=True, exist_ok=True)
cache_path.touch(exist_ok=True)
current_line = cache_path.read_text(encoding="utf-8", errors="replace")

for line in lyrics_path.read_text(encoding="utf-8", errors="replace").splitlines():
    match = LYRIC_LINE.match(line)
    if not match:
        continue
    minutes, seconds, words = match.groups()
    if int(minutes) * 60 + int(seconds) == current_second:
        words = words.strip() or "No lyrics found!"
        if current_line != words:
            cache_path.write_text(words, encoding="utf-8")
        break
