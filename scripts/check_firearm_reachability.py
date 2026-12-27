#!/usr/bin/env python3
"""CI Invariant #8: Firearm, attachment, ammo, firemode, salvage and save-safety checks."""
from pathlib import Path
import json
import re
import sys

ROOT = Path(__file__).resolve().parents[1]


def _read(root, rel):
    return (root / rel).read_text(encoding='utf-8-sig', errors='ignore')


def check_invariant_8(root=ROOT):
    """Run all 7 firearm/tool reachability invariants and return list of error strings."""
    errors = []
    root = Path(root)

    # 1. Reachable ammo (handloading rows + factory ammo + coverage manifest).
    hl = _read(root, 'code/modules/projectiles/handloading.dm')
    fr = _read(root, 'config/crafting/factory_recipes.txt')
    cov_path = root / 'docs/firearm-coverage.json'
    if cov_path.is_file():
        cov = json.loads(cov_path.read_text(encoding='utf-8'))
        for cal in cov.get('modern_calibers', []):
            if cal.endswith('_weak'):
                errors.append(f'[4] legacy _weak caliber remains in coverage manifest: {cal}')
    for token in ('HANDLOAD_PISTOL', 'HANDLOAD_RIFLE', 'HANDLOAD_SHOTGUN', 'HANDLOAD_HEAVY'):
        if token not in hl:
            errors.append(f'[1] missing handloading class {token}')
    if '(smokeless)' not in fr:
        errors.append('[1] factory_recipes.txt missing smokeless ammo rows')

    # 2. Universal feeds & takes_magazine()/load_ammo() support.
    defs = _read(root, 'code/__defines/caliber_groups.dm')
    feeds = re.findall(r'^#define (FEED_\w+)', defs, re.MULTILINE)
    groups = re.findall(r'^#define (CAL_GROUP_\w+)', defs, re.MULTILINE)
    if len(feeds) != 10:
        errors.append(f'[2] expected 10 FEED_* constants, found {len(feeds)}')
    if len(groups) != 12:
        errors.append(f'[2] expected 12 CAL_GROUP_* constants, found {len(groups)}')
    proj_gun = _read(root, 'code/modules/projectiles/guns/projectile.dm')
    if 'ammo_caliber_matches(' not in proj_gun:
        errors.append('[2] projectile.dm does not use ammo_caliber_matches()')

    # 3. 3-tier mounts + craftable attachments in factory_recipes.txt.
    att_defs = _read(root, 'code/__defines/attachment.dm')
    for macro in (
        'MOUNT_OPTIC_HISTORIC', 'MOUNT_OPTIC_DOVETAIL', 'MOUNT_OPTIC_PICATINNY',
        'MOUNT_UNDER_CLAMP', 'MOUNT_UNDER_PICATINNY', 'MOUNT_UNDER_UGL',
    ):
        if macro not in att_defs:
            errors.append(f'[3] missing mount constant {macro}')
    for path in (
        '/obj/item/weapon/attachment/bayonet',
        '/obj/item/weapon/attachment/under/bipod',
        '/obj/item/weapon/attachment/scope/adjustable/sniper_scope/pu',
        '/obj/item/weapon/attachment/silencer/oil_filter',
        '/obj/item/weapon/attachment/scope/adjustable/sniper_scope',
        '/obj/item/weapon/gun_mount',
        '/obj/item/weapon/attachment/scope/adjustable/advanced/reddot',
        '/obj/item/weapon/attachment/under/foregrip',
        '/obj/item/weapon/attachment/under/weapon_light',
        '/obj/item/weapon/attachment/scope/adjustable/advanced/nvs',
    ):
        if path not in fr:
            errors.append(f'[3] attachment missing craftable factory recipe: {path}')

    # 4. Zero _weak caliber literals in active firearm/mag/casing files.
    weak_lit = re.compile(r'"a[0-9a-z]+_weak"')
    for rel in (
        'code/modules/1713/_mags1904.dm',
        'code/modules/1713/_mags1939.dm',
        'code/modules/1713/_magsmodern.dm',
        'code/modules/1713/gunsmithing/firearm_components.dm',
        'code/modules/1713/weapons/guns/mg/lmg.dm',
        'code/modules/1713/weapons/guns/mg/stationary/mg.dm',
        'code/modules/projectiles/_ammo_casing.dm',
    ):
        text = _read(root, rel)
        match = weak_lit.search(text)
        if match:
            errors.append(f'[4] {rel} still contains weak caliber literal {match.group(0)}')

    # 5. Canonical /datum/firemode keys & zero cross-file /obj/item/weapon/gun/* overrides.
    gun_dm = _read(root, 'code/modules/projectiles/gun.dm')
    for field in ('recoil_mult = 1', 'accuracy_add = 0', 'dispersion_add = 0'):
        if field not in gun_dm:
            errors.append(f'[5] /datum/firemode missing canonical field {field}')
    pat = re.compile(r'^/obj/item/weapon/gun/(\w+)\s*\(', re.MULTILINE)
    seen = {}
    for dm in (root / 'code').rglob('*.dm'):
        text = dm.read_text(encoding='utf-8-sig', errors='ignore')
        for m in pat.finditer(text):
            seen.setdefault(m.group(1), []).append(str(dm.relative_to(root)))
    for proc_name, files in sorted(seen.items()):
        if len(files) > 1:
            errors.append(f'[5] duplicate /obj/item/weapon/gun/{proc_name}: {files}')

    # 6. <= 0.5x floored salvage conservation.
    fc = _read(root, 'code/modules/1713/gunsmithing/firearm_components.dm')
    if 'FIREARM_SALVAGE_RETURN 0.5' not in fc or '/obj/item/stack/metal_scrap' not in fc:
        errors.append('[6] firearm_components.dm missing floored <= 0.5x salvage / scrap nugget fallback')

    # 7. Lossless persistence & region-travel round-trips.
    gdc = _read(root, 'code/modules/1713/gunsmithing/gun_design_code.dm')
    if 'C13GUN/2/' not in gdc or '"%20"' not in gdc:
        errors.append('[7] gun_design_code.dm missing C13GUN/2/ %20 escaping')
    cg = _read(root, 'code/modules/projectiles/caliber_groups.dm')
    for shim in ('normalize_weak_caliber(', 'derive_feed_class_for_mag(', 'derive_feed_class_for_gun('):
        if shim not in cg:
            errors.append(f'[7] caliber_groups.dm missing after_load shim helper {shim}')
    if 'var/tmp/looking = FALSE' not in _read(root, 'code/game/mob/living/carbon/human/human.dm'):
        errors.append('[7] human.dm looking must remain var/tmp')

    return errors


def main():
    errors = check_invariant_8(ROOT)
    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        return 1
    print('Invariant #8 PASS: 7/7 firearm and tool reachability checks clean.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
