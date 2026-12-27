"""Offline regression checks for Track 4 Phase 1 (unified tools, guns, calibers, handloading)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class Phase1ToolsAndGunsTests(unittest.TestCase):
    def test_tool_scalar_fields_and_work_wear_engine(self):
        mat = read('code/game/objects/items/weapons/material/material_weapons.dm')
        for field in (
            'tool_head_mat', 'tool_head_q', 'tool_head_hp', 'tool_head_edge_max',
            'tool_stock_grade', 'tool_quenched', 'tool_handle_mat', 'tool_handle_q',
            'tool_handle_hp', 'tool_handle_max', 'tool_fasten_kind', 'tool_fasten_mat',
            'tool_fasten_hp', 'tool_fasten_max', 'tool_fit_q', 'craft_xp_claimed',
        ):
            self.assertIn(f'var/{field}', mat)
        self.assertNotIn('min(3,', mat)

        wear = read('code/game/objects/items/weapons/material/tool_part_wear.dm')
        for macro in (
            'TOOL_EDGE_DULL_RATIO 0.40',
            'TOOL_EDGE_BLUNT_RATIO 0.15',
            'TOOL_KNAP_CAP 0.85',
            'TOOL_KNAP_STRAIN 0.03',
            'TOOL_GRIND_STRAIN 0.02',
            'TOOL_GRIND_FLOOR 0.30',
        ):
            self.assertIn(macro, wear)
        for proc in ('tool_apply_work_wear(', 'tool_effective_speed(', 'tool_field_knap(', 'sync_unified_tool_scalars('):
            self.assertIn(proc, wear)

        for rel in (
            'code/game/turfs/floor_attackby.dm',
            'code/modules/multiz/storey_rock.dm',
            'code/modules/materials/farm_tools.dm',
            'code/modules/materials/material_sheets.dm',
            'code/modules/1713/animal_harvest.dm',
        ):
            self.assertIn('tool_apply_work_wear(', read(rel), rel)

    def test_garnet_paper_and_weldingtool_enabled(self):
        gem = read('code/modules/1713/gem_science.dm')
        self.assertIn('tool_handle_mat', gem)
        tools = read('code/game/objects/items/weapons/tools.dm')
        self.assertIn('/obj/item/weapon/weldingtool/proc/eyecheck(', tools)
        self.assertIn('setWelding(', tools)
        self.assertNotIn("Shinobi's unfinished welder stuff - siro*/", tools)

    def test_single_entry_gun_base_hooks_no_cross_file_duplicates(self):
        pat = re.compile(r'^/obj/item/weapon/gun/(\w+)\s*\(', re.MULTILINE)
        seen = {}
        for dm in (ROOT / 'code').rglob('*.dm'):
            text = dm.read_text(encoding='utf-8-sig', errors='ignore')
            for m in pat.finditer(text):
                name = m.group(1)
                seen.setdefault(name, []).append(str(dm.relative_to(ROOT)))
        dups = {k: v for k, v in seen.items() if len(v) > 1}
        self.assertEqual(dups, {}, f'Cross-file /obj/item/weapon/gun overrides remain: {dups}')

        field = read('code/modules/1713/cmss13_field.dm')
        self.assertIn('/obj/item/weapon/gun/proc/bipod_recoil_mult(', field)

    def test_canonical_firemodes_and_damage_formula(self):
        gun = read('code/modules/projectiles/gun.dm')
        for field in ('recoil_mult = 1', 'accuracy_add = 0', 'dispersion_add = 0'):
            self.assertIn(field, gun)
        self.assertIn('(P.damage + damage_modifier) * effective_firearm_damage_mult()', gun)
        self.assertIn('clamp(', gun)
        self.assertIn('0.70, 1.15', gun)
        self.assertIn('gun_fouling_stoppage(', gun)
        self.assertIn('gun_fouling = min(100, gun_fouling +', gun)
        self.assertNotIn('health -= 0.2', gun)

        unattended = read('code/modules/projectiles/unattended_fire.dm')
        self.assertIn('(P.damage + damage_modifier) * effective_firearm_damage_mult()', unattended)
        self.assertNotIn('health -= 0.2', unattended)

        # Ensure dropped firemode keys are gone from firemodes definitions.
        bad_key = re.compile(r'\blist\([^)]*(?:\brecoil\s*=|\baccuracy\s*=\s*list\(|\bdispersion\s*=\s*list\()', re.DOTALL)
        block_re = re.compile(r'firemodes\s*=\s*list\((.*?)\n\s*\)', re.DOTALL)
        for rel in (
            'code/modules/1713/gunsmithing/gunsmith.dm',
            'code/modules/1713/weapons/guns/laser_guns.dm',
            'code/modules/1713/weapons/guns/mg/_stationary.dm',
            'code/modules/1713/weapons/guns/mg/aks.dm',
            'code/modules/1713/weapons/guns/mg/lmg.dm',
            'code/modules/1713/weapons/guns/mg/stationary/aa_gun.dm',
            'code/modules/1713/weapons/guns/mg/stationary/gatling.dm',
            'code/modules/1713/weapons/guns/mg/stationary/mg.dm',
        ):
            for blk in block_re.findall(read(rel)):
                self.assertIsNone(bad_key.search(blk), f'{rel}: {blk[:120]}')

    def test_rechamber_retired_and_stoppage_helper_used(self):
        gs = read('code/modules/1713/gunsmithing/gunsmith.dm')
        self.assertIn('Rechambering is retired.', gs)
        self.assertIn('gun_fouling_stoppage(', gs)
        for rel in (
            'code/modules/1713/weapons/guns/bolt-action.dm',
            'code/modules/1713/weapons/guns/mg/lmg.dm',
            'code/modules/1713/weapons/guns/mg/smg.dm',
            'code/modules/1713/weapons/guns/semiauto.dm',
        ):
            self.assertIn('gun_fouling_stoppage(', read(rel), rel)
            self.assertNotIn('reverse_health_percentage', read(rel), rel)

    def test_caliber_groups_universal_feeds_a50ae_and_no_weak_calibers(self):
        defs = read('code/__defines/caliber_groups.dm')
        self.assertEqual(len(re.findall(r'^#define FEED_\w+', defs, re.MULTILINE)), 10)
        self.assertEqual(len(re.findall(r'^#define CAL_GROUP_\w+', defs, re.MULTILINE)), 12)

        cg = read('code/modules/projectiles/caliber_groups.dm')
        for proc in ('caliber_to_group(', 'normalize_weak_caliber(', 'ammo_caliber_matches(',
                     'derive_feed_class_for_mag(', 'derive_feed_class_for_gun(', 'wrap_paper_ammo_packet('):
            self.assertIn(proc, cg)

        self.assertIn('/obj/item/ammo_casing/a50ae', read('code/modules/projectiles/_ammo_casing.dm'))
        self.assertIn('a50ae', read('code/modules/1713/weapons/guns/pistols.dm'))
        self.assertIn('a50ae', read('code/modules/1713/_mags1939.dm'))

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
            self.assertIsNone(weak_lit.search(read(rel)), rel)

    def test_handloading_paper_packets_and_smokeless_parity(self):
        hl = read('code/modules/projectiles/handloading.dm')
        for token in ('HANDLOAD_SHOTGUN', 'HANDLOAD_HEAVY', 'handload_direct_load(', 'wrap_paper_ammo_packet('):
            self.assertIn(token, hl)
        ammo = read('code/modules/projectiles/ammunition.dm')
        self.assertIn('/obj/item/ammo_magazine/ammo_box/paper', ammo)
        self.assertIn('disposable = TRUE', ammo)
        ac = read('code/modules/projectiles/ammo_crafting.dm')
        self.assertIn('smokeless_powder', ac)
        self.assertIn('use_smokeless', ac)
        fr = read('config/crafting/factory_recipes.txt')
        self.assertIn('(smokeless)', fr)

    def test_verifier_phase1_fixes(self):
        ammo = read('code/modules/projectiles/ammunition.dm')
        self.assertIn('var/packet_filled = FALSE', ammo)
        self.assertIn('disposable && packet_filled &&', ammo)
        self.assertIn('if (disposable)\n\t\tto_chat(user, SPAN_WARNING(', ammo)
        self.assertEqual(ammo.count('ammo_caliber_matches(caliber,'), 2)

        cg = read('code/modules/projectiles/caliber_groups.dm')
        self.assertIn('PP.packet_filled = TRUE', cg)

        hl = read('code/modules/projectiles/handloading.dm')
        self.assertIn('casing_accepts_class(', hl)
        self.assertIn('HANDLOAD_SHOTGUN', hl)
        self.assertIn('HANDLOAD_HEAVY', hl)

        tools = read('code/game/objects/items/weapons/tools.dm')
        self.assertIn('if (!L && ishuman(loc))\n\t\tL = loc', tools)
        self.assertIn('processing_objects -= src', tools)

        gun = read('code/modules/projectiles/gun.dm')
        self.assertIn('if (ishuman(user))\n\t\tvar/mob/living/human/shooter = user\n\t\tif (loc == user)\n\t\t\tshooter.body_motion_fire(target, src)\n\t\tshooter.ghillie_reveal()', gun)
        self.assertIn('accuracy - FM.accuracy_add', gun)


if __name__ == '__main__':
    unittest.main()
