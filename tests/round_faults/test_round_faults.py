"""Faults found while filming rounds, checked in source.

A gun's ammo_type is the cartridge it is loaded with: an ammo box there leaves
the gun unable to fire. Equipping a job must not need a player's client, since
NPCs wear job outfits too. native_probe.py runs both, zone closing and football
in the game.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
TYPE = re.compile(r'^(/[\w/]+)\s*(?://.*)?$')
AMMO = re.compile(r'^\tammo_type\s*=\s*(.+?)\s*(?://.*)?$')


def gun_rounds():
    """Yields (gun type, ammo_type value) for every gun that sets one."""
    for path in sorted((ROOT / 'code').rglob('*.dm')):
        text = path.read_text(encoding='utf-8', errors='replace')
        if '/obj/item/weapon/gun/projectile' not in text:
            continue
        current = None
        for line in text.splitlines():
            if line[:1] == '/' and line[:2] not in ('//', '/*'):
                match = TYPE.match(line)
                current = match and match[1]
            elif current and current.startswith('/obj/item/weapon/gun/projectile'):
                match = AMMO.match(line)
                if match:
                    yield current, match[1]


class RoundFaultsTest(unittest.TestCase):
    def test_guns_are_loaded_with_cartridges(self):
        rows = list(gun_rounds())
        self.assertGreater(len(rows), 150)
        wrong = [row for row in rows if row[1] != 'null' and
                 any(not part.startswith('/obj/item/ammo_casing') for part in re.findall(r'/[\w/]+', row[1]) or [''])]
        self.assertEqual(wrong, [])

    def test_dance_masks_are_made_once(self):
        # A hundred dancers made 4,000 masks a second, and after half a minute the
        # engine refused to make any icon at all ("failed to add new icon cache entry").
        source = (ROOT / 'core/core/modules/limbs/limb_rig.dm').read_text(encoding='utf-8')
        kept = source.split('/obj/effect/limb_rig/proc/cuts_for(')[1].split('\n/')[0]
        self.assertRegex(kept, r'if \(limb_cuts_kept\[key\]\)\s+return limb_cuts_kept\[key\]')
        self.assertIn('limb_cuts_kept[key] = cuts', kept)
        cut = source.split('/obj/effect/limb_rig/proc/cut()')[1].split('\n/')[0]
        self.assertIn('cuts_for(', cut)
        self.assertNotRegex(cut, r"\bicon\(")

    def test_vehicle_parts_are_known(self):
        # Roofs and turrets are looked up in these lists, so a part that is not in them is never drawn.
        for path, kind, known in (('machinery/modular_vehicles/frame.dm', '/obj/structure/vehicleparts/frame', 'vehicle_frames'),
                                  ('siege/turret.dm', '/obj/structure/turret', 'vehicle_turrets')):
            source = (ROOT / 'code/modules/1713' / path).read_text(encoding='utf-8')
            self.assertIn(f'LAZYSET({known}, src, TRUE)', re.split(rf'\n(?:{kind}/|\t)New\(\)', source)[1].split('\n\n')[0])
            self.assertIn(f'LAZYREMOVE({known}, src)', source.split(f'\n{kind}/Destroy()')[1].split('\n/')[0])
        mosaics = (ROOT / 'code/modules/1713/mosaics.dm').read_text(encoding='utf-8')
        self.assertIn('mosaics_laid = TRUE', mosaics.split('\n/obj/structure/mosaic_floor/New()')[1].split('\n/')[0])

    def test_dancers_out_of_sight_are_brought_up_to_date(self):
        presenter = (ROOT / 'code/modules/visibility/los_presenter.dm').read_text(encoding='utf-8')
        for proc in ('refresh', 'refresh_targets'):
            self.assertIn('limbs_revealed()', presenter.split(f'/proc/{proc}(')[1].split('\n/')[0])

    def test_tilted_views_hear_of_a_door_that_opens_or_shuts_out_of_sight(self):
        door = (ROOT / 'code/game/objects/structures/door.dm').read_text(encoding='utf-8')
        for proc, density in (('Open', 'FALSE'), ('Close', 'TRUE')):
            body = door.split(f'/obj/structure/simple_door/proc/{proc}(')[1].split('\n/')[0]
            self.assertLess(body.index(f'density = {density}'), body.rindex('free_views_door_moved(src)'))

    def test_job_outfits_need_no_client(self):
        wrong = []
        for path in sorted((ROOT / 'code/modules/1713/jobs').rglob('*.dm')):
            body = None
            for number, line in enumerate(path.read_text(encoding='utf-8', errors='replace').splitlines(), 1):
                if line[:1] == '/' and line[:2] != '//':
                    body = '/equip(' in line or '/give_nationality(' in line
                elif body and re.search(r'\bclient\.ckey\b', line):
                    wrong.append(f'{path.name}:{number}')
        self.assertEqual(wrong, [])


if __name__ == '__main__':
    unittest.main()
