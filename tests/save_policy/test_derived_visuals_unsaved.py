"""Offline checks for derived visual exclusions and player-authored art preservation."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class DerivedVisualsUnsaved(unittest.TestCase):
    def _read(self, rel):
        return (ROOT / rel).read_text(encoding='utf-8')

    def test_vehicle_frame_derived_visuals_excluded(self):
        text = self._read('code/modules/1713/machinery/modular_vehicles/frame.dm')
        self.assertIn(
            '/obj/structure/vehicleparts/frame/persistence_runtime_var(key)\n'
            '\treturn key == "overlays" || key == "roof" || key == "roof_turret" || key == "movemento" || ..()',
            text,
        )
        self.assertIn('update_icon()', text[text.index('after_load()'):])

    def test_human_derived_visuals_excluded_and_rebuilt(self):
        helpers = self._read('code/game/mob/living/carbon/human/human_helpers.dm')
        self.assertIn('key == "overlays" || key == "overlays_standing" || key == "hud_list"', helpers)
        workload = self._read('code/game/mob/living/carbon/human/survival_workload.dm')
        self.assertIn('regenerate_icons(FALSE)', workload[workload.index('after_load()'):])

    def test_covers_derived_visuals_excluded_and_rebuilt(self):
        text = self._read('code/game/objects/covers.dm')
        self.assertIn(
            '/obj/covers/persistence_runtime_var(key)\n'
            '\treturn key == "overlays" || key == "bullethole_overlays" || ..()',
            text,
        )
        after = text[text.index('/obj/covers/after_load()'):]
        self.assertIn('bullethole_overlays = list()', after)
        self.assertIn('bullethole_count', after)
        self.assertIn('update_icon()', after)

    def test_ghost_derived_visuals_excluded_and_rebuilt(self):
        text = self._read('code/game/mob/observer/ghost/ghost.dm')
        self.assertIn(
            'return key == "overlays" || key == "original_overlays" || key == "original_icon" || key == "ghost_image" || key == "icon" || ..()',
            text,
        )
        after = text[text.index('/mob/observer/ghost/after_load()'):]
        self.assertIn('icon = initial(icon)', after)
        self.assertIn('ghost_image.appearance = src', after)

    def test_item_and_structure_derived_visuals_excluded(self):
        self.assertIn('key == "overlays"', self._read('code/modules/projectiles/ammo_handful.dm'))
        self.assertIn('key == "overlays"', self._read('code/modules/reagents/reagent_containers/glass.dm'))
        self.assertIn('key == "overlays" || key == "fluid_image"', self._read('code/modules/reagents/reagent_containers/food/drinks/drinkingglass.dm'))
        self.assertIn('key == "overlays"', self._read('code/modules/1713/train_platforms.dm'))
        self.assertIn('key == "underlays"', self._read('code/game/objects/items/paper/bundle.dm'))
        self.assertIn('key == "inv_overlay" || key == "mob_overlay"', self._read('code/game/objects/items/clothing/under/accessories/accessory.dm'))
        self.assertIn('key == "blood_overlay"', self._read('code/game/objects/items.dm'))
        self.assertIn('key == "product_image"', self._read('code/game/objects/structures/vending/vending_product.dm'))
        self.assertIn('key == "overlays" || key == "cover_overlay" || key == "cover_overlay_base" || key == "cover_overlay_c"', self._read('code/game/objects/structures/transports.dm'))
        vending = self._read('code/game/objects/structures/vending/vending_sales.dm')
        self.assertIn('/obj/structure/vending/sales/market_stall/persistence_runtime_var(key)', vending)
        self.assertIn('/obj/structure/vending/sales/vending/persistence_runtime_var(key)', vending)

    def test_custom_player_art_is_preserved(self):
        # Dyed clothing overlays, custom flags, and custom gun override icons must stay saved.
        self.assertNotIn('/obj/item/clothing/persistence_runtime_var', self._read('code/game/objects/items/clothing/clothing.dm'))
        items_text = self._read('code/game/objects/items.dm')
        self.assertNotIn('key == "overlays"', items_text)
        self.assertNotIn('key == "underlays"', items_text)
        self.assertNotIn('key == "override_icon"', self._read('code/modules/1713/gunsmithing/gunsmith.dm'))


if __name__ == '__main__':
    unittest.main()
