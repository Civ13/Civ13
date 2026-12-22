import os
import shutil
import time
import subprocess
import sys

t1 = time.time()

print("Updating git...")
currdir = os.path.dirname(os.path.abspath(__file__))
lines = open(os.path.join(currdir,"paths.txt"))
all_lines = lines.readlines()
mdir = all_lines[1]
mdir = mdir.replace("\n", "")
mdir = mdir.replace("mdir:", "")
cdir = all_lines[2]
cdir = cdir.replace("\n", "")
cdir = cdir.replace("cdir:", "")
os.chdir(os.path.join(mdir,"civ13-git"))
os.system("sudo git pull")
os.system("sudo git reset --hard origin/master")
if os.path.isfile(".gitmodules") and os.system("sudo timeout 600 git submodule update --init --recursive --force") != 0:
    print("git submodule update failed; not building. The installed build is left alone.")
    sys.exit(1)

print("Rebuilding binaries...")

subprocess.run([sys.executable, "scripts/build-crafting-atlas.py", "--catalog-only", "--game-catalog", "UI/crafting-atlas.json"], check=True)
os.system("sudo DreamMaker civ13.dme")

os.system("cd")

print("Copying configuration settings...")

os.system("sudo python3 {}{}scripts/copyconfigfiles.py".format(mdir,cdir))

print("Copying binaries...")

dmb = os.path.join(mdir,'civ13-git/civ13.dmb')
rsc = os.path.join(mdir,'civ13-git/civ13.rsc')

shutil.copyfile(dmb, os.path.join(mdir,cdir,'civ13.dmb'))


shutil.copyfile(rsc, os.path.join(mdir,cdir,'civ13.rsc'))

t2 = time.time() - t1

print("Finished updating all directories in {} seconds".format(t2))
