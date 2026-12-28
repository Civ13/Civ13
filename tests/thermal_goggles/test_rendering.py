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


def prepare_eye_removal(user):
    inventory = adapter.read("code/game/mob/living/carbon/human/inventory.dm")
    unequip = adapter.extract(inventory, "/mob/living/human/u_equip")
    eyes_branch = re.search(
        r"^\telse (if \(W == eyes\))\n((?:\t\t[^\n]*\n)+)", unequip, re.M)
    eye_body = "\t" + eyes_branch[1] + "\n" + eyes_branch[2]
    eye_body = re.sub(r"\b(eyes|update_inv_eyes|unequip_eyes)\b", r"src.\1", eye_body)
    unequip_worn = adapter.project(
        f"/proc/unequip_worn()\n{eye_body}", "/proc/unequip_worn", "src, W", {})

    source = adapter.read("code/game/mob/inventory.dm")
    declaration = "/mob/proc/unequip_eyes"
    body = adapter.extract(source, declaration)
    body = re.sub(r"(?<![.\w])\b(eyes|update_inv_eyes)\b", r"src.\1", body)
    unequip_eyes = adapter.project(
        f"{declaration}()\n{body}", declaration, "src, redraw=True",
        {"ishuman": lambda mob: mob is user})

    declaration = "/mob/living/human/proc/deactivate_removed_goggles"
    body = adapter.extract(source, declaration)
    body = re.sub(r"(?<![.\w])(buckled|commander_optics_mode|l_hand|r_hand|clear_unworn_goggle_overlay|handle_vision)\b",
                  r"src.\1", body)
    deactivate = adapter.project(
        f"{declaration}()\n{body}", declaration, "src, G", {
            "istype": lambda item: getattr(item, "is_glasses", False)
            or getattr(item, "is_commander_seat", False),
            "isnull": lambda value: value is None,
            "FLASH_PROTECTION_NONE": 0, "TINT_NONE": 0,
        })
    declaration = "/mob/proc/clear_unworn_goggle_overlay"
    body = adapter.extract(source, declaration)
    body = re.sub(r"(?<![.\w\"])(eyes|nvg|thermal)\b(?!\")", r"src.\1", body)
    clear_overlay = adapter.project(
        f"{declaration}()\n{body}", declaration, "src, mode",
        {"istype": lambda item: getattr(item, "is_glasses", False)})
    user.u_equip = lambda item: unequip_worn(user, item)
    user.unequip_eyes = lambda: unequip_eyes(user)
    user.deactivate_removed_goggles = lambda gear: deactivate(user, gear)
    user.clear_unworn_goggle_overlay = lambda mode: clear_overlay(user, mode)


def drag_worn_goggles(gear, user):
    prepare_eye_removal(user)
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


def drop_active_hand_goggles(gear, user):
    prepare_eye_removal(user)
    declaration = "/mob/proc/drop_from_inventory"
    body = adapter.extract(adapter.read("code/game/mob/inventory.dm"), declaration)
    body = body.split("\t\tif (W.scoped_invisible)", 1)[1].split("\t\tif (!(W && W.loc))", 1)[0]
    body = "\t\tif (W.scoped_invisible)" + body
    body = re.sub(r"(?<![.\w])\b(eyes|remove_from_mob)\b", r"src.\1", body)
    body = body.replace("istype(W, /obj/item/clothing/glasses)", "istype(W)")
    drop = adapter.project(
        f"{declaration}()\n\tif (W)\n{body}", declaration, "src, W", {
            "ishuman": lambda mob: mob is user,
            "istype": lambda item: getattr(item, "is_glasses", False),
        })
    user.remove_from_mob = lambda item: setattr(user, "r_hand", None)
    drop(user, gear)


def screen_overlay(user, mode):
    declaration = f"/obj/screen/{mode}overlay/update_icon"
    body = adapter.extract(adapter.read("code/_onclick/hud/base_screen_objects.dm"), declaration)
    body = body.replace("underlays.Cut()", "underlays.clear()")
    body = re.sub(r"underlays \+= (.*)", r"underlays.append(\1)", body)
    update = adapter.project(
        f"{declaration}()\n{body}", declaration, "parentmob, underlays", {
            "global_hud": SimpleNamespace(nvg="nvg", thermal="thermal"),
            "hide_when_empty": lambda: drawn.append(list(underlays)),
        })
    underlays, drawn = ["previous"], []
    update(user, underlays)
    # The layer hides itself, or shows again, by what it ends up drawing.
    assert drawn == [underlays], drawn
    return underlays


def unbuckle_commander_optics(user, mode):
    prepare_eye_removal(user)
    declaration = "/obj/structure/bed/chair/commander/nvg/unbuckle_mob"
    path = "code/modules/1713/machinery/modular_vehicles/wheels.dm"
    body = adapter.extract(adapter.read(path), declaration).replace("..()", "parent_unbuckle(src)")

    def parent_unbuckle(seat):
        if seat.buckled_mob is not user or user.buckled is not seat:
            return None
        user.buckled = None
        seat.buckled_mob = None
        return user

    unbuckle = adapter.project(f"{declaration}()\n{body}", declaration, "src, overtype", {
        "parent_unbuckle": parent_unbuckle, "isnull": lambda value: value is None,
    })
    return unbuckle(user.buckled, mode)


def active_goggles(mode):
    return SimpleNamespace(
        identity=object(), is_glasses=True, active=True, toggleable=True, overtype=mode, icon_state=mode,
        off_state=mode + "_off", tint=1, flash_protection=1, scoped_invisible=False,
        restricts_view=1, blocks_scope=True)


def wearer_with_goggles(gear):
    return SimpleNamespace(
        eyes=gear, l_hand=None, r_hand=None, lying=False, nvg=True, thermal=True, buckled=None,
        commander_optics_mode=None, ditch_weed_thermal=False,
        restrained=lambda: False, incapacitated=lambda: False,
        update_inv_eyes=lambda *_: None, handle_vision=lambda: None)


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

    def test_using_a_spare_keeps_the_active_worn_pair_overlay(self):
        declaration = "/obj/item/clothing/glasses/attack_self"
        body = adapter.extract(adapter.read("code/game/objects/items/clothing/glasses/glasses.dm"), declaration)
        fields = "toggleable|active|icon_state|off_state|on_state|flash_protection|tint|overtype|restricts_view|blocks_scope"
        body = re.sub(rf"(?<![.\w])\b({fields})\b", r"src.\1", body)
        toggle = adapter.project(f"{declaration}()\n{body}", declaration, "src, user", {
            "to_chat": lambda *_: None, "usr": None, "FLASH_PROTECTION_NONE": 0, "TINT_NONE": 0,
        })
        for mode in ("nvg", "thermal"):
            with self.subTest(mode=mode):
                worn = active_goggles(mode)
                wearer = wearer_with_goggles(worn)
                wearer.update_action_buttons = lambda: None
                prepare_eye_removal(wearer)
                spare = active_goggles(mode)
                spare.active = False
                wearer.l_hand = spare
                toggle(spare, wearer)
                self.assertEqual(screen_overlay(wearer, mode), [mode])
                self.assertTrue(worn.active)
                self.assertFalse(spare.active)
                toggle(worn, wearer)
                self.assertEqual(screen_overlay(wearer, mode), [])

    def test_dragging_active_goggles_to_empty_hand_turns_off_optics(self):
        for mode in ("nvg", "thermal"):
            with self.subTest(mode=mode):
                gear = active_goggles(mode)
                wearer = wearer_with_goggles(gear)
                vision_refreshes = []
                wearer.handle_vision = lambda: vision_refreshes.append(wearer.eyes)

                self.assertTrue(drag_worn_goggles(gear, wearer))
                self.assertIs(wearer.r_hand, gear)
                self.assertIsNone(wearer.eyes)
                self.assertFalse(getattr(wearer, mode))
                self.assertEqual(screen_overlay(wearer, mode), [])
                other_mode = "thermal" if mode == "nvg" else "nvg"
                self.assertTrue(getattr(wearer, other_mode))
                self.assertFalse(gear.active)
                self.assertEqual(gear.icon_state, gear.off_state)
                self.assertEqual((gear.tint, gear.flash_protection, gear.restricts_view, gear.blocks_scope),
                                 (0, 0, 0, False))
                self.assertEqual(vision_refreshes, [None])

    def test_removing_goggles_preserves_same_mode_overlay_from_other_sources(self):
        for mode, source in (("nvg", "commander"), ("thermal", "commander"), ("thermal", "ditch weed")):
            with self.subTest(mode=mode, source=source):
                gear = active_goggles(mode)
                wearer = wearer_with_goggles(gear)
                if source == "commander":
                    wearer.commander_optics_mode = mode
                else:
                    wearer.ditch_weed_thermal = True

                self.assertTrue(drag_worn_goggles(gear, wearer))
                self.assertFalse(gear.active)
                self.assertEqual(screen_overlay(wearer, mode), [mode])
                wearer.commander_optics_mode = None
                wearer.ditch_weed_thermal = False
                self.assertEqual(screen_overlay(wearer, mode), [])

    def test_dropping_legacy_active_goggles_in_hand_recovers_only_their_effect(self):
        for has_active_replacement in (False, True):
            with self.subTest(has_active_replacement=has_active_replacement):
                gear = active_goggles("thermal")
                replacement = active_goggles("thermal") if has_active_replacement else None
                wearer = wearer_with_goggles(replacement)
                wearer.r_hand = gear

                drop_active_hand_goggles(gear, wearer)

                self.assertIsNone(wearer.r_hand)
                self.assertFalse(gear.active)
                self.assertEqual(gear.icon_state, gear.off_state)
                self.assertIs(wearer.eyes, replacement)
                self.assertEqual(screen_overlay(wearer, "thermal"),
                                 ["thermal"] if has_active_replacement else [])

    def test_legacy_commander_optics_end_on_unbuckle_with_or_without_goggles_removed(self):
        for remove_goggles in (False, True):
            with self.subTest(remove_goggles=remove_goggles):
                gear = active_goggles("nvg") if remove_goggles else None
                wearer = wearer_with_goggles(gear)
                wearer.l_hand = object()
                wearer.buckled = SimpleNamespace(is_commander_seat=True, overtype="nvg",
                                                 buckled_mob=wearer, periscope=wearer.l_hand)
                if remove_goggles:
                    self.assertTrue(drag_worn_goggles(gear, wearer))
                    self.assertEqual(screen_overlay(wearer, "nvg"), ["nvg"])
                unbuckle_commander_optics(wearer, "nvg")
                self.assertEqual(screen_overlay(wearer, "nvg"), [])

    def test_forced_seat_exit_preserves_only_wearable_optics(self):
        buckling = adapter.read("code/game/objects/buckling.dm")
        for entry_point in ("/obj/Destroy", "/obj/proc/user_buckle_mob"):
            self.assertIn("\tunbuckle_mob()", adapter.extract(buckling, entry_point).splitlines())
        wheels = adapter.read("code/modules/1713/machinery/modular_vehicles/wheels.dm")
        manual_exit = adapter.extract(wheels, "/obj/structure/bed/chair/commander/nvg/user_unbuckle_mob")
        self.assertIn("\tvar/mob/living/M = unbuckle_mob()", manual_exit.splitlines())

        for mode in ("nvg", "thermal"):
            for has_goggles in (False, True):
                with self.subTest(mode=mode, has_goggles=has_goggles):
                    gear = active_goggles(mode) if has_goggles else None
                    wearer = wearer_with_goggles(gear)
                    setattr(wearer, mode, has_goggles)
                    wearer.commander_optics_mode = mode
                    wearer.buckled = SimpleNamespace(buckled_mob=wearer)
                    self.assertEqual(screen_overlay(wearer, mode), [mode])

                    self.assertIs(unbuckle_commander_optics(wearer, mode), wearer)
                    self.assertIsNone(wearer.buckled)
                    self.assertIsNone(wearer.commander_optics_mode)
                    self.assertEqual(screen_overlay(wearer, mode), [mode] if has_goggles else [])
                    if has_goggles:
                        self.assertTrue(drag_worn_goggles(gear, wearer))
                        self.assertEqual(screen_overlay(wearer, mode), [])

    def test_ditch_weed_optics_are_runtime_only(self):
        fields = adapter.read("code/game/mob/mob_defines.dm")
        self.assertRegex(fields, r"(?m)^\tvar/tmp/ditch_weed_thermal = FALSE\b")

    def test_goggles_removal_does_not_activate_seat_that_failed_to_start(self):
        gear = active_goggles("nvg")
        wearer = wearer_with_goggles(gear)
        wearer.l_hand = object()
        wearer.buckled = SimpleNamespace(is_commander_seat=True, overtype="nvg",
                                         buckled_mob=wearer, periscope=wearer.l_hand)
        declaration = "/obj/structure/bed/chair/commander/nvg/post_buckle_mob"
        source = adapter.read("code/modules/1713/machinery/modular_vehicles/wheels.dm")
        body = adapter.extract(source, declaration).replace("/mob/living/human", "'human'")
        buckle = adapter.project(f"{declaration}()\n{body}", declaration,
                                 "buckled_mob, periscope, overtype, src", {
                                     "istype": lambda mob, kind: mob is wearer and kind == "human",
                                     "to_chat": lambda *_: None,
                                 })
        wearer.put_in_active_hand = lambda _: False
        buckle(wearer, wearer.l_hand, "nvg", wearer.buckled)

        self.assertTrue(drag_worn_goggles(gear, wearer))
        self.assertEqual(screen_overlay(wearer, "nvg"), [])

    def test_other_icon_sheets_keep_their_own_state_name(self):
        state = declared_state(THERMAL, "off_state")
        for icon_choice in ("override", "eyes_icon"):
            with self.subTest(icon_choice=icon_choice):
                view = redraw(THERMAL, state, **{icon_choice: ITEM_SHEET})
                self.assertEqual((view["icon"], view["icon_state"]), (ITEM_SHEET, state))


if __name__ == "__main__":
    unittest.main()
