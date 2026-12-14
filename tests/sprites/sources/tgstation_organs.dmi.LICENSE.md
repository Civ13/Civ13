# tgstation organ sprites attribution

`tgstation_organs.dmi` is distributed under **Creative Commons Attribution-ShareAlike 3.0
Unported (CC BY-SA 3.0)**: https://creativecommons.org/licenses/by-sa/3.0/

Credit: **the /tg/station 13 contributors**.

Source: [tgstation/tgstation, `icons/obj/medical/organs/organs.dmi`](https://github.com/tgstation/tgstation/blob/master/icons/obj/medical/organs/organs.dmi),
`master` branch as fetched on 2026-12-14 (the commit was not recorded; the file is identified by
its SHA-256 below). The
[/tg/station asset licence notice](https://github.com/tgstation/tgstation/blob/master/README.md#license)
licenses icons and sounds under CC BY-SA 3.0 unless otherwise indicated.

Changes for Civ13: none. The file is byte-identical to the source
(SHA-256 `966c5caf0fb46d573628915f5f0322f7d7c2ac6ee466e202f9056ce8e4b56c8c`), with all its
states. It is not loaded by the game: `tests/sprites/create_artificial_organs.py` reads the
states `heart-c-on`, `heart-c-off` and `kidneys-c` from it to build
`icons/obj/artificial_organs.dmi`, and the changes made there are listed in
`icons/obj/ATTRIBUTION.md`. Keep this attribution and licence with copies of the file;
adaptations remain subject to ShareAlike. This credit does not imply endorsement.
