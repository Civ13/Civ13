"""Native production parry wear and break boundaries, with pre-fix controls."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
# Compile checks follow the canonical compiler pin.
PINNED_BYOND = __import__('json').loads((__import__('pathlib').Path(__file__).resolve().parents[2] / 'tools/byond/version.json').read_text(encoding='utf-8'))['version']

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--byond-bin', type=Path, required=True)
parser.add_argument('--negative-control', choices=['sword', 'twohanded'])
args = parser.parse_args()
repo = Path(__file__).resolve().parents[2]
source = 'var/list/alldirs = list(1,2,4,8)\n'
# Tool qualities (production defines and is_tool()); the probe's hatchet declares TOOL_HATCHET like misc.dm.
source += (repo / 'code/__defines/tools.dm').read_text()
source += '#define isitem(A) istype(A, /obj/item)\n/obj/item/var/tool_flags = 0\n/obj/item/weapon/material/hatchet/tool_flags = TOOL_HATCHET\n'
source += re.search(r'^/proc/is_tool[^\n]*\n(?:\t[^\n]*\n)*', (repo / 'code/_helpers/tools.dm').read_text(), re.M).group()
# Shared wear helper first (its WEAR_* defines): apply_wear() and the base check_health() are production.
source += (repo / 'code/_helpers/item_wear.dm').read_text()
for kind, filename in [('sword', 'swords'), ('twohanded', 'twohanded')]:
    text = (repo / f'code/game/objects/items/weapons/material/{filename}.dm').read_text()
    body = re.search(r'^/obj/item/weapon/material/' + kind + r'/handle_shield\([^\n]*\n(?:[^/\n][^\n]*\n|\n)*', text, re.M).group()
    if args.negative_control == kind:
        # Control: the wear still lands but the break check is skipped.
        assert 'apply_wear(' in body
        body = body.replace('apply_wear(', 'wear_unchecked(')
    # Audio is an external-effect adapter; all decisions/wear bodies remain production.
    body = re.sub(r"'sound/[^']+'", 'null', body)
    source += body
text = (repo / 'code/game/objects/items/weapons/material/material_weapons.dm').read_text()
source += re.search(r'^/obj/item/weapon/material/check_health[^\n]*\n(?:\t[^\n]*\n)*', text, re.M).group()
# Upkeep skill of an Outbreak survivor; nobody in the probe is one.
source += '/obj/item/proc/outbreak_wear(amount)\n\treturn amount\n'
source += '/obj/item/proc/wear_unchecked(amount, cause)\n\tif (cause == WEAR_BLOW)\n\t\tamount = plating_wear(amount)\n\thealth -= amount\n'
# Plating wear scales parry damage; an unplated item loses the full amount.
plating = (repo / 'code/modules/1713/electroplating.dm').read_text()
source += 'var/global/list/plating_metals = list()\n/obj/item/var/plating = null\n'
source += re.search(r'^/obj/item/proc/plating_wear[^\n]*\n(?:\t[^\n]*\n)*', plating, re.M).group()
# A lacquer coat and the maker's skill soften wear; the probe's items are plain (their production defaults).
for path, names, proc in [('code/modules/1713/lacquer.dm', ('finish', 'finish_left'), 'finish_wear'),
                          ('code/game/objects/crafting_quality.dm', ('maker_quality',), 'crafted_wear')]:
    text = (repo / path).read_text()
    source += re.search(r'^#define (?:FINISH_WEAR_MULTIPLIER|CRAFT_WEAR_WEIGHT) [^\n]*\n', text, re.M).group()
    source += ''.join(re.search(r'^/obj/item/var/' + name + r' = [^\n]*\n', text, re.M).group() for name in names)
    source += re.search(r'^/obj/item/proc/' + proc + r'\([^\n]*\n(?:\t[^\n]*\n)*', text, re.M).group()
flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
with tempfile.TemporaryDirectory(prefix='civ13-parry-') as temp:
    root = Path(temp)
    (root / 'production.dm').write_text(source)
    (root / 'probe.dm').write_text(Path(__file__).with_name('probe.dm').read_text())
    (root / 'probe.dme').write_text('#include "probe.dm"\n#include "production.dm"\n')
    compiler = args.byond_bin / ('dm.exe' if os.name == 'nt' else 'DreamMaker')
    daemon = args.byond_bin / ('dd.exe' if os.name == 'nt' else 'DreamDaemon')
    build = subprocess.run([str(compiler), '-max_errors', '0', 'probe.dme'], cwd=root, capture_output=True, text=True, timeout=60, creationflags=flags)
    log = build.stdout + build.stderr
    if build.returncode or PINNED_BYOND not in log or '0 errors, 0 warnings' not in log:
        raise SystemExit(log)
    run = subprocess.run([str(daemon), 'probe.dmb', '-invisible', '-close', '-trusted', '-log', 'runtime.log'], cwd=root, capture_output=True, timeout=60, creationflags=flags)
    log = (root / 'runtime.log').read_text(errors='replace') + (run.stdout + run.stderr).decode(errors='replace')
    if run.returncode or re.search(r'runtime error|Bad ref|Bad loc|Cannot read null', log, re.I):
        raise SystemExit(log)
    result = json.loads((root / 'result.json').read_text())
    assert result['scenarios'] == 32, result
    assert result['failures'] == (8 if args.negative_control else 0), result
    print(json.dumps(dict(result, negative_control=args.negative_control, byond=PINNED_BYOND)))
