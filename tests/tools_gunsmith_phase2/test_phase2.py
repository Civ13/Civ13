"""Offline regression checks for Track 4 Phase 2 (benches, archetypes, mounts, NVS, ballistics, TGUI)."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8-sig')


class Phase2ToolsAndGunsTests(unittest.TestCase):
    def test_canonical_mounts_and_bounded_ergonomics(self):
        defs = read('code/__defines/attachment.dm')
        for macro in (
            'MOUNT_OPTIC_HISTORIC', 'MOUNT_OPTIC_DOVETAIL', 'MOUNT_OPTIC_PICATINNY',
            'MOUNT_UNDER_CLAMP', 'MOUNT_UNDER_PICATINNY', 'MOUNT_UNDER_UGL', 'GUN_CODE_VERSION 2',
        ):
            self.assertIn(macro, defs)
        cfg = read('code/modules/1713/gunsmithing/gun_configuration.dm')
        self.assertIn('clamp(1 + ergo_delta, 0.55, 1.45)', cfg)
        self.assertIn('max(1.5, configuration_base_weight)', cfg)
        att = read('code/modules/1713/weapons/attachment.dm')
        silencers = att[att.index('SILENCERS'):]
        self.assertNotIn('ergonomics = 2', silencers)

    def test_folding_stock_and_design_code_v2(self):
        proj = read('code/modules/projectiles/guns/projectile.dm')
        self.assertIn('recompute_folding_stock_stats()', proj)
        self.assertIn('stock_base_recoil * 1.40', proj)
        self.assertIn('stock_base_recoil * 0.95', proj)
        gdc = read('code/modules/1713/gunsmithing/gun_design_code.dm')
        self.assertIn('"%20"', gdc)
        self.assertIn('C13GUN/2/', gdc)
        self.assertIn('firearm_pattern_allowed(', gdc)
        fc = read('code/modules/1713/gunsmithing/firearm_components.dm')
        self.assertNotIn('RIfle Wooden Stock', fc)
        self.assertIn('Rifle Wooden Stock', fc)
        cg = read('code/modules/projectiles/caliber_groups.dm')
        self.assertIn('/proc/firearm_archetypes()', cg)

    def test_nvs_zoom_suppressors_bayonet_and_ballistics(self):
        human = read('code/game/mob/living/carbon/human/human.dm')
        self.assertIn('var/tmp/looking = FALSE', human)
        self.assertIn('/mob/living/human/proc/active_nvs_scope()', human)
        self.assertIn('istype(G.scope, /obj/item/weapon/attachment/scope)', human)
        zoom = read('code/modules/1713/weapons/zoom.dm')
        self.assertGreaterEqual(zoom.count('H.look_into_distance(H, FALSE)'), 3)
        gun = read('code/modules/projectiles/gun.dm')
        self.assertIn('CAL_GROUP_ANTI_MATERIEL', gun)
        self.assertIn('martial_bayonet_damage(user, src, L, a.mounted_dmg)', gun)
        self.assertIn('bayonet_guard(L, zone)', gun)
        projs = read('code/modules/projectiles/__projectiles.dm')
        self.assertIn('damage = 95', projs)
        self.assertIn('damage = 78', projs)
        self.assertIn('damage = 68', projs)

    def test_tool_benches_handles_and_craftable_attachments(self):
        misc = read('code/game/objects/items/weapons/material/misc.dm')
        self.assertIn('/obj/item/weapon/material/handle/crude', misc)
        parts = read('code/game/objects/structures/blacksmithing/parts.dm')
        self.assertIn('do_after(H, 25, src)', parts)
        self.assertIn('M.tool_fit_q = 1.0', parts)
        cw = read('code/game/objects/structures/blacksmithing/component_workbench.dm')
        self.assertIn('bench_domain = "toolmaker"', cw)
        self.assertIn('bench_tray_retrieve(', cw)
        mrg = read('config/crafting/material_recipes_global.txt')
        self.assertIn('crude wooden handle', mrg)
        self.assertIn('seasoned hardwood', mrg)
        fr = read('config/crafting/factory_recipes.txt')
        for item in ('bayonet', 'bipod', '4x rifle scope', 'oil filter suppressor',
                     'dovetail-to-Picatinny rail adapter', 'red dot sight', 'foregrip',
                     'weapon light', 'night vision scope'):
            self.assertIn(item, fr, item)

    def test_tgui_workbenches_registered(self):
        idx = read('tgui/src/interfaces/index.tsx')
        self.assertIn("'tool_workbench.tmpl': ToolWorkbench", idx)
        self.assertIn("'gunsmith_bench.tmpl': GunsmithBench", idx)
        self.assertTrue((ROOT / 'tgui/src/interfaces/ToolWorkbench.tsx').is_file())
        self.assertTrue((ROOT / 'tgui/src/interfaces/GunsmithBench.tsx').is_file())

    def test_verifier_phase2_fixes(self):
        proj = read('code/modules/projectiles/guns/projectile.dm')
        self.assertIn('/obj/item/weapon/gun/projectile\n\tvar/tmp/stock_base_recoil = null', proj)
        misc = read('code/game/objects/items/weapons/material/misc.dm')
        self.assertIn('/obj/item/stack/material/hardwood', misc)
        hh = read('code/game/mob/living/carbon/human/human_helpers.dm')
        self.assertIn('if (active_nvs_scope())', hh)
        human = read('code/game/mob/living/carbon/human/human.dm')
        self.assertIn('update_equipment_vision()\n\thandle_vision()', human)
        parts = read('code/game/objects/structures/blacksmithing/parts.dm')
        self.assertLess(parts.index('if (!do_after(H, 25, src))'), parts.index('new tool_type('))
        self.assertIn('M.loft_item_put_up(floor)', parts)
        cw = read('code/game/objects/structures/blacksmithing/component_workbench.dm')
        self.assertIn('"tool_workbench.tmpl"', cw)
        self.assertIn('bench_tray_retrieve(I, H)', cw)
        gs = read('code/modules/1713/gunsmithing/gunsmith.dm')
        self.assertIn('"gunsmith_bench.tmpl"', gs)
        self.assertIn('if (bench_busy)', gs)
        self.assertIn('firearm_pattern_allowed(', gs)
        self.assertIn('firearm_archetypes()', gs)

    def test_crude_handle_name_and_flint_axe_assembly(self):
        misc = read('code/game/objects/items/weapons/material/misc.dm')
        light = read('code/modules/1713/light_fuel.dm')
        heads = read('code/game/objects/structures/blacksmithing/tool_heads.dm')
        self.assertIn('/obj/item/weapon/material/handle/crude/set_material(', misc)
        self.assertIn('material.name == "wood" ? "crude wooden handle"', misc)
        self.assertIn('if (istype(W, /obj/item/weapon/flint))', light)
        self.assertIn('assemble_flint_axe(user, F)', light)
        self.assertIn('/obj/item/weapon/material/handle/proc/assemble_flint_axe(', heads)
        self.assertIn('find_tool_binding(user)', heads)


if __name__ == '__main__':
    unittest.main()
