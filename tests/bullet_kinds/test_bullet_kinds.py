"""Every bullet that checks "gun" armour has a bullet kind (bullet_kinds.dm)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
TYPE_LINE = re.compile(r'^(/obj/item/projectile[^\s(]*)\s*$')
VAR_LINE = re.compile(r'^\t(bullet_kind|check_armor)\s*=\s*(\S+)')
KINDS = {'BULLET_BALL', 'BULLET_SHOT', 'BULLET_PISTOL', 'BULLET_INTERMEDIATE', 'BULLET_RIFLE',
         'BULLET_HEAVY', 'BULLET_FRAGMENT'}


def scan(texts):
    """Map each declared projectile type to the bullet_kind/check_armor it sets itself."""
    declared = {}
    for text in texts:
        current = None
        for line in text.splitlines():
            match = TYPE_LINE.match(line)
            if match:
                current = declared.setdefault(match.group(1), {})
                continue
            if current is None:
                continue
            if line and not line.startswith(('\t', ' ', '/')):
                current = None
                continue
            var = VAR_LINE.match(line)
            if var:
                current[var.group(1)] = var.group(2).split('//')[0].strip()
    return declared


def effective(declared, path, name):
    while path:
        value = declared.get(path, {}).get(name)
        if value is not None:
            return value
        path = path.rsplit('/', 1)[0]
    return None


def unkinded(declared):
    missing = []
    for path in declared:
        if not path.startswith('/obj/item/projectile/bullet'):
            continue
        if effective(declared, path, 'check_armor') != '"gun"':
            continue
        if effective(declared, path, 'bullet_kind') in (None, 'null'):
            missing.append(path)
    return sorted(missing)


def game_texts():
    for path in (ROOT / 'code').rglob('*.dm'):
        yield path.read_text(encoding='utf-8', errors='ignore')


class BulletKindTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.declared = scan(game_texts())

    def kind(self, path):
        return effective(self.declared, path, 'bullet_kind')

    def test_every_gun_bullet_has_a_kind(self):
        self.assertEqual(unkinded(self.declared), [])

    def test_kinds_are_known(self):
        for path, values in self.declared.items():
            if 'bullet_kind' in values:
                self.assertIn(values['bullet_kind'], KINDS | {'null'}, path)

    def test_calibre_examples(self):
        expected = {
            '/obj/item/projectile/bullet/rifle/musketball': 'BULLET_BALL',
            '/obj/item/projectile/bullet/rifle/blunderbuss': 'BULLET_SHOT',
            '/obj/item/projectile/bullet/pellet/buckshot': 'BULLET_SHOT',
            '/obj/item/projectile/bullet/pellet/fragment/strong': 'BULLET_FRAGMENT',
            '/obj/item/projectile/bullet/pistol/a9x19': 'BULLET_PISTOL',
            '/obj/item/projectile/bullet/rifle/a44magnum': 'BULLET_PISTOL',
            '/obj/item/projectile/bullet/rifle/a762x39': 'BULLET_INTERMEDIATE',
            '/obj/item/projectile/bullet/pistol/a792x33': 'BULLET_INTERMEDIATE',
            '/obj/item/projectile/bullet/rifle/a762x54': 'BULLET_RIFLE',
            '/obj/item/projectile/bullet/rifle/a50cal_ap': 'BULLET_HEAVY',
            '/obj/item/projectile/bullet/shotgun/slug': 'BULLET_BALL',
        }
        for path, kind in expected.items():
            self.assertIn(path, self.declared)
            self.assertEqual(self.kind(path), kind, path)

    def test_missing_kind_is_reported(self):
        # Negative control: a gun bullet without a kind anywhere up its tree fails.
        declared = scan(['/obj/item/projectile/bullet\n\tcheck_armor = "gun"\n',
                         '/obj/item/projectile/bullet/rifle/new_round\n\tdamage = 10\n'])
        self.assertEqual(unkinded(declared), ['/obj/item/projectile/bullet', '/obj/item/projectile/bullet/rifle/new_round'])

    def test_melee_rubber_rounds_need_no_kind(self):
        declared = scan(['/obj/item/projectile/bullet\n\tcheck_armor = "gun"\n\tbullet_kind = BULLET_RIFLE\n',
                         '/obj/item/projectile/bullet/beanbag\n\tcheck_armor = "melee"\n\tbullet_kind = null\n'])
        self.assertEqual(unkinded(declared), [])


if __name__ == '__main__':
    unittest.main()
