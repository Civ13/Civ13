"""Project the shemagh's toggle and icon update with a fake worn-mask redraw."""
import importlib.util
from pathlib import Path
import re
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "shemagh_adapter", ROOT / "tests/save_movement/source_adapter.py")
adapter = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(adapter)

SOURCE = adapter.read("code/modules/1713/apparel_ancient.dm")
SHEMAGH = "/obj/item/clothing/mask/shemagh"
HEAD, FACE, EYES, HIDEFACE = 1, 2, 4, 8


def project(suffix):
    declaration = SHEMAGH + suffix
    lines = adapter.extract(SOURCE, declaration).splitlines()
    body = "\n".join(line for line in lines if line.strip() not in {"set src in usr", "..()"})
    body = re.sub(
        r'\b(toggled|icon_state|item_state|body_parts_covered|flags_inv|heat_protection|'
        r'partscovered|usedstate|unusedstate|update_icon)\b', r'mask.\1', body)
    return adapter.project(f"{declaration}()\n{body}\n", declaration, "mask, usr", {
        "HEAD": HEAD, "FACE": FACE, "EYES": EYES, "HIDEFACE": HIDEFACE,
        "to_chat": lambda *_: None,
    })


class ShemaghToggleTest(unittest.TestCase):
    def test_each_toggle_redraws_the_new_position_and_coverage(self):
        update_icon = project("/update_icon")
        toggle = project("/verb/toggle_hood")
        for raised in (True, False):
            with self.subTest(raised=raised):
                mask = SimpleNamespace(toggled=not raised, usedstate="redkerchief1",
                                       unusedstate="redkerchief0", partscovered=FACE)
                mask.update_icon = lambda: update_icon(mask, None)
                mask.update_icon()
                redraws = []
                wearer = SimpleNamespace(update_inv_wear_mask=lambda _: redraws.append(
                    (mask.icon_state, mask.item_state, mask.body_parts_covered,
                     mask.flags_inv, mask.heat_protection)))

                toggle(mask, wearer)

                state = mask.usedstate if raised else mask.unusedstate
                self.assertEqual(mask.toggled, raised)
                self.assertEqual(redraws, [(state, state, FACE if raised else 0,
                                           HIDEFACE if raised else 0,
                                           HEAD | FACE | EYES if raised else 0)])


if __name__ == "__main__":
    unittest.main()
