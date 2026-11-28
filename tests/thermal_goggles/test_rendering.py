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

    def test_other_icon_sheets_keep_their_own_state_name(self):
        state = declared_state(THERMAL, "off_state")
        for icon_choice in ("override", "eyes_icon"):
            with self.subTest(icon_choice=icon_choice):
                view = redraw(THERMAL, state, **{icon_choice: ITEM_SHEET})
                self.assertEqual((view["icon"], view["icon_state"]), (ITEM_SHEET, state))


if __name__ == "__main__":
    unittest.main()
