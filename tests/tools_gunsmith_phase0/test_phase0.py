"""Offline regression tests for Track 4 Phase 0 tool, workbench, and gunsmith hotfixes."""
from pathlib import Path
import importlib.util
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(rel):
    return (ROOT / rel).read_text(encoding='utf-8')


def proc_body(source, header):
    m = re.search(r'(?m)^' + re.escape(header) + r'\([^\n]*\)\n((?:\t.*\n|[ \t]*\n|//.*\n)*)', source)
    assert m, f'Missing proc {header}'
    return m.group(1)


def type_block(source, type_path):
    m = re.search(r'(?m)^' + re.escape(type_path) + r'\n((?:\t.*\n|[ \t]*\n|//.*\n)*)', source)
    return m.group(1) if m else ''


class ToolsGunsmithPhase0Tests(unittest.TestCase):
    def test_modular_receivers_restore_magazine_type_and_clear_removed_feed(self):
        proj = read('code/modules/projectiles/guns/projectile.dm')
        attackby = proc_body(proj, '/obj/item/weapon/gun/projectile/attackby')
        self.assertIn('!magazine_type && !(good_mags && good_mags.len)', attackby)
        self.assertIn('AM.is_box && (load_method & SINGLE_CASING)', attackby)

        fc = read('code/modules/1713/gunsmithing/firearm_components.dm')
        apply_parts = proc_body(fc, '/obj/item/weapon/gun/proc/firearm_apply_parts')
        self.assertIn('G.magazine_type = (initial(G.magazine_type) in feed.good_mags) ? initial(G.magazine_type) : feed.good_mags[1]', apply_parts)
        self.assertIn('G.caliber = null', apply_parts)
        for cleared in ('G.ammo_magazine = null', 'G.chambered = null', 'G.loaded.Cut()',
                        'G.good_mags = list()', 'G.magazine_type = null', 'G.ammo_type = null',
                        'G.max_shells = 0', 'G.load_method = 0', 'G.cliploader = FALSE'):
            self.assertIn(cleared, apply_parts)

    def test_anvil_stack_categories_and_blackpowder_honor_upper_age_waiver(self):
        smith = read('code/game/objects/structures/blacksmithing/blacksmithing.dm')
        cats = proc_body(smith, '/obj/structure/anvil/proc/stack_categories')
        self.assertNotIn('era_pick(', cats)
        self.assertIn('anvil_recipe_offered(row, cat, row[cost_index], material_name)', cats)
        self.assertIn('var/static/list/mold_only_categories', cats)
        self.assertIn('blackpowder_part_options(P, H).len > 1', cats)

        bp = read('code/modules/1713/gunsmithing/blackpowder_assembly.dm')
        opts = proc_body(bp, '/obj/structure/anvil/proc/blackpowder_part_options')
        self.assertIn('recipe_age_allowed(R[4])', opts)
        self.assertNotIn('map.ordinal_age <= R[4]', opts)

    def test_set_material_preserves_power_tool_hp_and_obsidian_is_brittle(self):
        mw = read('code/game/objects/items/weapons/material/material_weapons.dm')
        set_mat = proc_body(mw, '/obj/item/weapon/material/proc/set_material')
        self.assertIn('initial(maxhealth)', set_mat)
        self.assertIn('material.name == default_material', set_mat)

        mats = read('code/modules/materials/materials.dm')
        obs = type_block(mats, '/material/obsidian')
        self.assertIn('flags = MATERIAL_BRITTLE', obs)

    def test_tool_part_wear_preserves_fresh_handle_and_handle_life_on_sharpen(self):
        tpw = read('code/game/objects/items/weapons/material/tool_part_wear.dm')
        init_body = proc_body(tpw, '/obj/item/weapon/material/proc/init_tool_parts')
        self.assertIn('if (!isnum(tool_head_condition))', init_body)
        self.assertIn('if (!isnum(tool_handle_condition))', init_body)

        repair_body = proc_body(tpw, '/obj/item/weapon/material/repair_wear')
        self.assertNotIn('maxhealth -=', repair_body)
        self.assertIn('tool_head_max = head_life', repair_body)

        split_body = proc_body(tpw, '/obj/item/weapon/material/wear_split')
        self.assertIn('tool_head_life()', split_body)

        too_worn = proc_body(tpw, '/obj/item/weapon/material/too_worn_to_repair')
        self.assertIn('tool_head_life()', too_worn)

        heads = read('code/game/objects/structures/blacksmithing/tool_heads.dm')
        recover = proc_body(heads, '/obj/item/weapon/material/proc/recover_tool_head')
        self.assertIn('condition = tool_head_condition', recover)
        self.assertIn('H.hatchet_head_hp / max(1, H.hatchet_head_max)', recover)

    def test_pitchfork_foldable_shovel_armor_repair_and_weapon_new(self):
        misc = read('code/game/objects/items/weapons/material/misc.dm')
        self.assertNotIn('C.cooldownw * C.force', misc)
        self.assertEqual(misc.count('clamp(round(600 / max(1, C.force)), 15, 60)'), 2)

        tools = read('code/modules/1713/tools.dm')
        store_fn = proc_body(tools, '/obj/item/weapon/foldable_shovel/proc/store_unfolded_state')
        restore_fn = proc_body(tools, '/obj/item/weapon/foldable_shovel/proc/restore_unfolded_state')
        for field in ('S.sync_tool_parts()', 'saved_head_material = S.tool_head_material',
                      'saved_head_quality = S.tool_head_quality', 'saved_usespeed = S.usespeed'):
            self.assertIn(field, store_fn)
        for field in ('S.tool_head_material = saved_head_material',
                      'S.tool_head_quality = saved_head_quality', 'S.usespeed = saved_usespeed'):
            self.assertIn(field, restore_fn)
        spade_fold = proc_body(tools, '/obj/item/weapon/material/shovel/spade/foldable/secondary_attack_self')
        trench_fold = proc_body(tools, '/obj/item/weapon/material/shovel/trench/foldable/secondary_attack_self')
        unfold = proc_body(tools, '/obj/item/weapon/foldable_shovel/secondary_attack_self')
        self.assertIn('F.store_unfolded_state(src)', spade_fold)
        self.assertIn('F.store_unfolded_state(src)', trench_fold)
        self.assertIn('restore_unfolded_state(S)', unfold)
        self.assertNotIn('usr.', spade_fold + trench_fold + unfold)

        rep = read('code/game/objects/structures/repairing.dm')
        wb = type_block(rep, '/obj/structure/repair/workbench')
        self.assertIn('/obj/item/clothing/accessory/armor', wb)
        rep_load = proc_body(rep, '/obj/structure/repair/after_load')
        self.assertIn('icon_state = idlesprite', rep_load)

        weapons = read('code/game/objects/weapons.dm')
        self.assertEqual(len(re.findall(r'(?m)^\s*(?:/obj/item/weapon/)?New\(', weapons)), 1)

    def test_harm_dismantle_drops_parts_and_anvil_in_use_not_persisted(self):
        clf = read('code/modules/1713/clay_lime_fire.dm')
        tool = proc_body(clf, '/obj/structure/workshop_machine/proc/handle_machine_tool')
        self.assertIn('machine_drop_fitted_parts(src)', tool)
        self.assertLess(tool.index('machine_drop_fitted_parts(src)'), tool.index('qdel(src)'))

        smith = read('code/game/objects/structures/blacksmithing/blacksmithing.dm')
        rt = proc_body(smith, '/obj/structure/anvil/persistence_runtime_var')
        al = proc_body(smith, '/obj/structure/anvil/after_load')
        self.assertIn('"in_use"', rt)
        self.assertIn('in_use = FALSE', al)
        self.assertIn('update_icon()', al)

    def test_core_gun_crashes_save_bricks_and_folding_stock(self):
        gun = read('code/modules/projectiles/gun.dm')
        self.assertIn('var/recoil_div = max(1, round(sqrt(abs(next_shot_recoil)) / 3))', gun)
        self.assertIn('/obj/item/weapon/gun/var/tmp/mouthshoot = FALSE', gun)
        eject = proc_body(gun, '/mob/living/human/verb/eject_magazine')
        self.assertIn('!(G.load_method & MAGAZINE)', eject)
        self.assertIn('if (!G.ammo_magazine)', eject)
        hchk = proc_body(gun, '/obj/item/weapon/gun/proc/health_check')
        self.assertIn('if (H.l_hand == src)', hchk)
        self.assertNotIn('src.loc == H.l_hand', hchk)

        proj = read('code/modules/projectiles/guns/projectile.dm')
        self.assertIn('\tvar/tmp/executing = FALSE', proj)
        fold = proc_body(proj, '/obj/item/weapon/gun/projectile/proc/toggle_folding_stock')
        self.assertIn('recompute_folding_stock_stats()', fold)
        recomp = proc_body(proj, '/obj/item/weapon/gun/projectile/proc/recompute_folding_stock_stats')
        self.assertIn('stock_base_recoil * 1.40', recomp)
        self.assertIn('stock_base_recoil * 0.95', recomp)

        gs = read('code/modules/1713/gunsmithing/gunsmith.dm')
        custom = type_block(gs, '/obj/item/weapon/gun/projectile/custom')
        for field in ('var/tmp/image/stock_img', 'var/tmp/image/receiver_img',
                      'var/tmp/image/feeding_img', 'var/tmp/image/barrel_img',
                      'var/tmp/check_bolt = FALSE'):
            self.assertIn(field, custom)
        c_atk = proc_body(gs, '/obj/item/weapon/gun/projectile/custom/attackby')
        self.assertIn('return ..()', c_atk)
        c_fold = proc_body(gs, '/obj/item/weapon/gun/projectile/custom/verb/fold')
        self.assertNotIn('base_icon = "akms_folded"', c_fold)
        self.assertIn('if (!usr || usr.stat || usr.incapacitated())', c_fold)

        ba = read('code/modules/1713/weapons/guns/bolt-action.dm')
        self.assertIn('\tvar/tmp/check_bolt = FALSE', ba)
        fl = read('code/modules/1713/weapons/guns/flintlock.dm')
        self.assertIn('\tvar/tmp/check_cocked = FALSE', fl)

    def test_ammunition_salvage_ballistics_shotguns_and_crafting(self):
        ammo = read('code/modules/projectiles/ammunition.dm')
        self.assertIn('\tvar/generic_caliber = FALSE', ammo)
        p90 = type_block(ammo, '/obj/item/ammo_magazine/emptymagazine/p90')
        self.assertIn('max_ammo = 50', p90)
        upd = proc_body(ammo, '/obj/item/ammo_magazine/update_icon')
        self.assertIn('if (generic_caliber)', upd)
        self.assertIn('if (generic_caliber && stored_ammo.len == FALSE)', upd)
        self.assertIn('else if (mag_type == SPEEDLOADER)', upd)
        self.assertIn('name = "speedloader ([max_ammo])"', upd)
        atk = proc_body(ammo, '/obj/item/ammo_magazine/attackby')
        self.assertNotIn('name = "bullet pouch ([C])"', atk)
        self.assertEqual(atk.count('name = "[C] speedloader"'), 2)
        self_act = proc_body(ammo, '/obj/item/ammo_magazine/attack_self')
        self.assertNotIn('stored_ammo.len < 20', self_act)
        self.assertIn('if (generic_caliber)', self_act)

        fc = read('code/modules/1713/gunsmithing/firearm_components.dm')
        sal = proc_body(fc, '/proc/firearm_salvage_yield')
        self.assertIn('var/amount = round(raw)', sal)
        self.assertNotIn('FIREARM_SALVAGE_RETURN, 1)', sal)
        self.assertIn('/obj/item/stack/metal_scrap', sal)

        projs = read('code/modules/projectiles/__projectiles.dm')
        buck = type_block(projs, '/obj/item/projectile/bullet/pellet/buckshot')
        self.assertIn('pellets = 7', buck)
        self.assertIn('damage = 22', buck)
        self.assertIn('agony = 6', buck)
        self.assertIn('kill_count = 8', buck)
        slug = type_block(projs, '/obj/item/projectile/bullet/shotgun/slug')
        self.assertIn('damage = 112', slug)
        self.assertIn('armor_penetration = 65', slug)
        self.assertIn('kill_count = 22', slug)

        sg = read('code/modules/1713/weapons/guns/shotguns.dm')
        for sub in ('coachgun', 'mts225'):
            post = proc_body(sg, f'/obj/item/weapon/gun/projectile/shotgun/{sub}/handle_post_fire')
            self.assertIn('eject_chambered_casing()', post)
            self.assertLess(post.index('eject_chambered_casing()'), post.index('feed_first_loaded_casing()'))
            act = proc_body(sg, f'/obj/item/weapon/gun/projectile/shotgun/{sub}/attack_self')
            self.assertIn('eject_chambered_casing()', act)

        casings = read('code/modules/projectiles/_ammo_casing.dm')
        for arrow_type in ('arrow', 'bolt'):
            body = proc_body(casings, f'/obj/item/ammo_casing/{arrow_type}/attackby')
            self.assertIn('if (!istype(W, /obj/item/weapon/reagent_containers)', body)
            self.assertIn('reagents.total_volume < volume', body)
            self.assertNotIn('volume < src.reagents', body)
        self.assertEqual(len(re.findall(r'(?m)^/obj/item/ammo_casing/a765x25$', casings)), 1)
        a765 = type_block(casings, '/obj/item/ammo_casing/a765x25')
        self.assertIn('projectile_type = /obj/item/projectile/bullet/rifle/a765x25', a765)
        stoneball = type_block(casings, '/obj/item/stack/ammopart/stoneball')
        self.assertIn('resultpath = /obj/item/ammo_casing/stoneball', stoneball)

        ac = read('code/modules/projectiles/ammo_crafting.dm')
        art = proc_body(ac, '/obj/item/stack/ammopart/casing/artillery/attackby')
        wire_section = art[art.index('/obj/item/stack/cable_coil/'):]
        self.assertIn('ammo_part_stack_use(W, 5)', wire_section)
        self.assertNotIn('qdel(W)', wire_section)
        self.assertNotIn('qdel(src)', wire_section)
        for proc in ('/obj/item/stack/ammopart/casing/artillery/wired/attackby',
                     '/obj/item/stack/ammopart/casing/artillery/wired/advanced/attackby'):
            body = proc_body(ac, proc)
            self.assertIn('ammo_part_stack_use(W,', body)
            self.assertNotIn('qdel(W)', body)
            self.assertNotIn('qdel(src)', body)
        ap_self = proc_body(ac, '/obj/item/stack/ammopart/attack_self')
        self.assertIn('if (!ispath(resultpath))', ap_self)

    def test_contradictory_tool_recipes_fixed(self):
        mrg = read('config/crafting/material_recipes_global.txt')
        self.assertNotIn('RECIPE: /material/wood/,hammer,/obj/item/weapon/hammer,', mrg)
        self.assertIn('RECIPE: /material/wood/,wooden mallet,/obj/item/weapon/hammer/tribalhammer,5,75,0,1,tools,0,0,0,8,null', mrg)
        self.assertIn('RECIPE: /material/iron/,hammer,/obj/item/weapon/hammer,3,75,0,1,tools,0,0,0,8,null', mrg)
        self.assertIn('RECIPE: /material/bronze/,bronze shears,/obj/item/weapon/shears,2,40,0,1,tools,0,0,0,8,bronze', mrg)
        self.assertIn('RECIPE: /material/iron/,clawhammer,/obj/item/weapon/hammer/modern,3,40,0,1,tools,110,0,0,8,iron', mrg)
        self.assertIn('RECIPE: /material/plastic/,plastic handle,/obj/item/weapon/material/handle/molded,2,70,0,1,tools,120,0,0,8,plastic', mrg)

        nodes = read('code/modules/research_tree/research_node.dm')
        self.assertIn('"/obj/item/weapon/material/handle/molded" = "industrial_plastics",', nodes)

        fac = read('config/crafting/factory_recipes.txt')
        self.assertIn('FACTORY: printed screwdriver|/obj/item/weapon/screwdriver|1|/obj/item/stack/material/steel=1;/obj/item/stack/material/plastic=1|30|4|additive_manufacturing', fac)
        self.assertIn('FACTORY: reclaimed steel|/obj/item/stack/material/steel|1|/obj/item/stack/metal_scrap=4|60|1|assembly_line', fac)
        contract = read('docs/firearm-component-contract.md')
        self.assertIn('floored so salvage never returns more than half', contract)


if __name__ == '__main__':
    unittest.main()
