# Bullet kinds

Every round that checks `gun` armour has a `bullet_kind`
(`code/modules/projectiles/bullet_kinds.dm`, defines in
`code/__defines/damage.dm`). Calibre still sets damage and penetration, and
AP/HP loads still apply. The kind only says what sort of round it is, for the
ballistic armour families (armour matchups plan, Val 2026-12-06).

| Kind | Rounds |
| --- | --- |
| ball | musket ball, pistol ball, stone ball, shotgun slug |
| shot | blunderbuss, buckshot and other pellets, shotgun shells |
| pistol | pistol and SMG cartridges, pistol cartridges in carbines (.357, .44, 7.65x25) |
| intermediate | 7.62x39, 5.45x39, 5.56x45, 5.8x42, 7.62x33, 9x39, 7.92x33 |
| rifle | full-power rifle and MG cartridges (default for `/bullet`) |
| heavy | 12.7, 14.5, 15x115, .50 BMG, 7.92x94 anti-tank |
| fragment | grenade and shell fragments |

`tests/bullet_kinds` fails when a gun-armour bullet type has no kind, so a new
calibre must pick one.

## Ballistic families

`code/game/objects/ballistic_families.dm` multiplies a piece's `gun` rating by
its family's factor for the bullet's kind (a bullet checks `gun:<kind>`):

| Family | ball | shot | pistol | intermediate | rifle | heavy | fragment |
| --- | --- | --- | --- | --- | --- | --- | --- |
| soft (kevlar, flak, resin cloth) | 1.2 | 1.4 | 1.2 | 0.6 | 0.4 | 0.2 | 1.5 |
| hard (steel, all plate-family armour) | 1.2 | 1.4 | 1.1 | 0.9 | 0.8 | 0.4 | 1.2 |
| ceramic (plate carriers, loose plates) | 1.0 | 1.0 | 1.0 | 1.15 | 1.15 | 0.6 | 0.8 |

- Pre-modern family armour without a ballistic family turns shot at 0.4 x
  its tier and fragments at 0.5 x its tier, never less than its own rating.
- Ceramic that takes a rifle or heavy round wears 4 times as fast.
- A round soft, hard or ceramic armour stops still bruises: 15%, 8% or 4%
  of its damage.
- Fantasy and science-fiction gear has no family and keeps its one rating.
- Examine names the family in words. Probe: `tests/ballistic_families`.
