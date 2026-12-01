#music-line.py

from pathlib import Path
import subprocess
import datetime

def lrcdl():
    try:
        subprocess.run(["python", str(Path.home() / ".config/eww/Player/scripts/lyrics.py")])
    except:
        pass


source = "spotify"
title = str(subprocess.run(["playerctl", "metadata", "title", "-p", source], capture_output=True).stdout)[2:-3]
artist = str(subprocess.run(["playerctl", "metadata", "artist", "-p", source], capture_output=True).stdout)[2:-3]
position = str(subprocess.run(["playerctl", "position", "-p", source], capture_output=True).stdout)[2:-3]
lrc_path = Path.home() / ".lyrics" / f"{artist} - {title}.lrc"

if not lrc_path.exists():
    exit()

cur_base = str(datetime.timedelta(seconds=(float(position.split('.')[0])))).split(':')
cur_seconds = cur_base[2]
cur_minutes = cur_base[1]

file = lrc_path.open("r")
lines = file.readlines()
file.close()

file = (Path.home() / ".cache/line.txt").open("r")
now = file.readlines()[0]
file.close()

for line in lines:
    words = line[8:]
    lrc_seconds = line[4:6]
    lrc_minutes = line[1:3]
    if lrc_minutes == cur_minutes and lrc_seconds == cur_seconds and now != words:
        file = (Path.home() / ".cache/line.txt").open("w")
        if not len(words) > 0: words = "No lyrics found!"
        file.write(words)
        file.close()
        exit()
