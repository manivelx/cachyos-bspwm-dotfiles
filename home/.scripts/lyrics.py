
#First host a vercel instance of: https://github.com/raitonoberu/lyricsapi
#The above program will run the backened stuff, I just made a wrapper
from urllib.parse import quote
from datetime import datetime
from pathlib import Path
import subprocess
import requests
import sys
import pytz

#add the suffix /api/lyrics? the end of your vercel app url
api = "https://api.textyl.co/api/lyrics?"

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
    secs = int(line['seconds'])
    words = line['lyrics']
    time = datetime.fromtimestamp(secs, pytz.timezone("UTC"))
    lrc += f"[{time.strftime('%M:%S')}] {words}\n"

lrc = lrc[:-1]
file.write(lrc)
file.close()
print(lrc)
