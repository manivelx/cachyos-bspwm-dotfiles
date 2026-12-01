#!/usr/bin/env python

from urllib.parse import quote
from datetime import datetime
from pathlib import Path
import subprocess
import requests
import sys
import pytz

api = "https://lyricsapi-seven.vercel.app/api/lyrics?"

# change source to %any ig
source = "spotify"
title = str(subprocess.run(["playerctl", "metadata", "title", "-p", source], capture_output=True).stdout)[2:-3]
artist = str(subprocess.run(["playerctl", "metadata", "artist", "-p", source], capture_output=True).stdout)[2:-3]
lrc_path = Path.home() / ".lyrics" / f"{artist} - {title}.lrc"
lrc_path.parent.mkdir(parents=True, exist_ok=True)

if lrc_path.exists():
    exit()

file = lrc_path.open("w")


resp = requests.get(f"{api}q={quote(title + ' ' + artist)}").json()
if not resp:
    print("Not found.")
    file.close()
    lrc_path.unlink(missing_ok=True)
    exit()

lrc = f"[ti:{title}]\n[ar:{artist}]\n"
for line in resp:
    milli = int(line['time'])
    words = line['words']
    time = datetime.fromtimestamp(milli/1000.0)

    lrc += f"[{time.strftime('%M:%S:%f')[:8]}] {words}\n"






lrc = lrc[:-1]
file.write(lrc)
file.close()
