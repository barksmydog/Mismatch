"""Usage: python install.py PATH_TO_GAME_FILE [--remove]"""
import os, shutil, sys, zipfile

LINE = b"\npcall(function() require('mismatch') end)\n"

if len(sys.argv) < 2:
    sys.exit(__doc__)
game = sys.argv[1]
backup = game + ".before-mismatch"

if "--remove" in sys.argv:
    if not os.path.exists(backup):
        sys.exit("No backup found.")
    shutil.copyfile(backup, game)
    sys.exit("Restored the original.")

if not zipfile.is_zipfile(game):
    sys.exit("That file is not a Balatro game archive.")
with zipfile.ZipFile(game) as z:
    names = z.namelist()
if "main.lua" not in names:
    sys.exit("main.lua not found. Nothing changed.")

# Start from the clean backup if this is an update.
if "mismatch.lua" not in names:
    shutil.copyfile(game, backup)
elif not os.path.exists(backup):
    sys.exit("Already installed and no backup found. Nothing changed.")

here = os.path.dirname(os.path.abspath(__file__))
tmp = game + ".tmp"
with zipfile.ZipFile(backup) as src, zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as out:
    for item in src.infolist():
        data = src.read(item)
        if item.filename == "main.lua":
            data += LINE
        out.writestr(item, data)
    out.write(os.path.join(here, "mismatch.lua"), "mismatch.lua")
os.replace(tmp, game)
print("Installed. Backup:", backup)
