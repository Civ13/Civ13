"""Guard the shared sticker clear marker and its load precedence without BYOND."""
from pathlib import Path
import unittest


STICKERS = Path(__file__).resolve().parents[2] / 'code/modules/collectibles/structures.dm'


class StickerSourceTests(unittest.TestCase):
    def test_shared_row_takes_precedence_over_regional_fallback(self):
        source = STICKERS.read_text(encoding='utf-8')
        load = source.split('/proc/load_sticker_collection(ckey)\n', 1)[1].split('\n/proc/', 1)[0]
        shared = (
            '\t\tif(fexists(shared))\n'
            '\t\t\treturn sticker_ids_in(file2list(shared), ckey) || list()'
        )
        fallback = '\t\tfor(var/source in account_region_copies("SQL/collectibles.txt"))'
        self.assertIn(shared, load)
        self.assertIn(fallback, load)
        self.assertLess(load.index(shared), load.index(fallback))
