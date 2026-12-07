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
