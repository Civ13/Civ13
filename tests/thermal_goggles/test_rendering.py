"""Project the eye overlay renderer and check the actual item and worn sprite sheets."""
import importlib.util
from pathlib import Path
import re
from types import SimpleNamespace
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "eyes_adapter", ROOT / "tests/save_movement/source_adapter.py")
adapter = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(adapter)

OPTICS = adapter.read("code/modules/1713/nvg.dm")
THERMAL = "/obj/item/clothing/glasses/thermal"
EYE_SHEET = "icons/mob/eyes.dmi"
ITEM_SHEET = "icons/obj/clothing/glasses.dmi"


def dmi_states(sheet):
    with Image.open(ROOT / sheet) as image:
        return set(re.findall(r'^state = "([^"]*)"', image.info["Description"], re.M))


def declared_state(gear, field):
    block = re.search(rf"^{re.escape(gear)}\n(.*?)(?=^/obj/|\Z)", OPTICS, re.M | re.S)[1]
    return re.search(rf'^\t{field} = "([^"]*)"', block, re.M)[1]


def redraw(gear, state, override=None, eyes_icon=EYE_SHEET):
    declaration = "/mob/living/human/update_inv_eyes"
    source = adapter.read("code/game/mob/living/carbon/human/update_icons.dm")
    body = adapter.extract(source, declaration).replace(THERMAL, repr(THERMAL))
    body = body.replace("update_icons()", "redraw_now()")
    update = adapter.project(f"{declaration}()\n{body}\n", declaration,
                             "eyes, body_build, overlays_standing, update_icons", {
        "EYES_LAYER": 1, "slot_eyes": 2, "layer": 4.0,
        "find_inv_position": lambda _: "eyes",
        "queue_overlay_redraw": lambda: None,
        "redraw_now": lambda: None,
        "istype": lambda item, parent: item.type in (parent, parent + "/modern"),
        "image": lambda **appearance: appearance,
    })
    eyes = SimpleNamespace(type=gear, icon_state=state, icon_override=override)
    overlays = {}
    update(eyes, SimpleNamespace(eyes_icon=eyes_icon), overlays, True)
    return overlays[1]


def drag_worn_goggles(gear, user):
    inventory = adapter.read("code/game/mob/living/carbon/human/inventory.dm")
    unequip = adapter.extract(inventory, "/mob/living/human/u_equip")
    eyes_branch = re.search(
        r"^\telse (if \(W == eyes\))\n((?:\t\t[^\n]*\n)+)", unequip, re.M)
    eye_body = "\t" + eyes_branch[1] + "\n" + eyes_branch[2]
    eye_body = re.sub(r"\b(eyes|update_inv_eyes|unequip_eyes)\b", r"src.\1", eye_body)
    unequip_worn = adapter.project(
        f"/proc/unequip_worn()\n{eye_body}", "/proc/unequip_worn", "src, W", {})

    def unequip_eyes():
        source = adapter.read("code/game/mob/inventory.dm")
        declaration = "/mob/proc/unequip_eyes"
        body = adapter.extract(source, declaration)
        body = re.sub(r"(?<![.\w])\b(eyes|update_inv_eyes)\b", r"src.\1", body)
        body = body.replace("istype(G)", "istype(G, 'glasses')")
        teardown = adapter.project(
            f"{declaration}()\n{body}", declaration, "src, redraw=True", {
                "ishuman": lambda mob: mob is user,
                "istype": lambda item, kind: kind == "glasses" and item is gear,
                "FLASH_PROTECTION_NONE": 0, "TINT_NONE": 0,
            })
        teardown(user)

    user.u_equip = lambda item: unequip_worn(user, item)
    user.unequip_eyes = unequip_eyes
    user.get_equipped_item = lambda slot: getattr(user, slot)
    user.get_inventory_slot = lambda item: "eyes" if item is user.eyes else None
    user.canUnEquip = lambda _: True

    def put_in_hand(slot, mob):
        setattr(mob, slot, gear)
        return True

    drag = adapter.project(
        adapter.read("code/_onclick/inventory_drag.dm"),
        "/obj/item/proc/inventory_drag_to_hand", "src, slot, user, loc", {
            "inventory_drag_hand_usable": lambda *_: True,
            "inventory_drag_pickup_delay": lambda *_, **__: True,
            "inventory_drag_in_reach": lambda *_: True,
            "inventory_drag_put_in_hand": put_in_hand,
            "QDELETED": lambda _: False,
        })
    return drag(gear, "r_hand", user, user)


class ThermalGogglesRenderingTest(unittest.TestCase):
    def test_inactive_goggles_have_worn_art_on_equip_and_after_toggle(self):
        for gear in (THERMAL, THERMAL + "/modern"):
            for field in ("icon_state", "off_state"):
                with self.subTest(gear=gear, state=field):
                    state = declared_state(gear, field)
                    view = redraw(gear, state)
                    self.assertIn(state, dmi_states(ITEM_SHEET))
                    self.assertEqual(view["icon_state"], "thermal_offX")
                    self.assertIn(view["icon_state"], dmi_states(view["icon"]))

    def test_active_thermal_and_night_vision_keep_their_states(self):
        for gear, field in ((THERMAL, "on_state"), (THERMAL + "/modern", "on_state"),
                            ("/obj/item/clothing/glasses/nvg", "on_state"),
                            ("/obj/item/clothing/glasses/nvg", "off_state")):
            with self.subTest(gear=gear, state=field):
                state = declared_state(gear, field)
                view = redraw(gear, state)
                self.assertEqual(view["icon_state"], state)
                self.assertIn(state, dmi_states(view["icon"]))

    def test_dragging_active_goggles_to_empty_hand_turns_off_optics(self):
        for mode in ("nvg", "thermal"):
            with self.subTest(mode=mode):
                gear = SimpleNamespace(
                    active=True, toggleable=True, overtype=mode, icon_state=mode,
                    off_state=mode + "_off", tint=1, flash_protection=1,
                    restricts_view=1, blocks_scope=True)
                wearer = SimpleNamespace(
                    eyes=gear, r_hand=None, lying=False, nvg=True, thermal=True,
                    restrained=lambda: False, incapacitated=lambda: False,
                    update_inv_eyes=lambda *_: None)
                vision_refreshes = []
                wearer.handle_vision = lambda: vision_refreshes.append(wearer.eyes)

                self.assertTrue(drag_worn_goggles(gear, wearer))
                self.assertIs(wearer.r_hand, gear)
                self.assertIsNone(wearer.eyes)
                self.assertFalse(getattr(wearer, mode))
                other_mode = "thermal" if mode == "nvg" else "nvg"
                self.assertTrue(getattr(wearer, other_mode))
                self.assertFalse(gear.active)
                self.assertEqual(gear.icon_state, gear.off_state)
                self.assertEqual((gear.tint, gear.flash_protection, gear.restricts_view, gear.blocks_scope),
                                 (0, 0, 0, False))
                self.assertEqual(vision_refreshes, [None])

    def test_other_icon_sheets_keep_their_own_state_name(self):
        state = declared_state(THERMAL, "off_state")
        for icon_choice in ("override", "eyes_icon"):
            with self.subTest(icon_choice=icon_choice):
                view = redraw(THERMAL, state, **{icon_choice: ITEM_SHEET})
                self.assertEqual((view["icon"], view["icon_state"]), (ITEM_SHEET, state))


if __name__ == "__main__":
    unittest.main()
