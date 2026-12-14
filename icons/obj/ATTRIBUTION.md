# Attribution for icons/obj

## cmss13_ports.dmi

| States | Source | Licence |
| --- | --- | --- |
| `megaphone` | CM-SS13 `icons/obj/items/tools.dmi` state `megaphone` | CC BY-SA 3.0 |
| `display_case`, `display_case_broken` | CM-SS13 `icons/obj/structures/props/furniture/display_case.dmi` states `glassbox0`, `glassboxb0` | CC BY-SA 3.0 |
| `bipod` | CM-SS13 `icons/obj/items/weapons/guns/attachments/under.dmi` state `bipod` | CC BY-SA 3.0 |
| `lockbox`, `lockbox_locked`, `lockbox_broken` | CM-SS13 `icons/obj/items/storage/briefcases.dmi` states `lockbox`, `lockbox+l`, `lockbox+b` | CC BY-SA 3.0 |
| `rangefinder` | CM-SS13 `icons/obj/items/binoculars.dmi` state `rangefinder` | CC BY-SA 3.0 |
| `motion_detector`, `motion_blip` | CM-SS13 `icons/obj/items/marine-items.dmi` states `detector`, `detector_blip` | CC BY-SA 3.0 |
| `dogtag_taken` | CM-SS13 `icons/obj/items/card.dmi` state `dogtag_taken` | CC BY-SA 3.0 |
| `weapon_light` | CM-SS13 `icons/obj/items/weapons/guns/attachments/rail.dmi` state `flashlight` | CC BY-SA 3.0 |
| `glowstick_*`, `tripwire`, `tripwire_kit`, `gun_sling` | Drawn for Civ13 (2026-11-08) | Same as the rest of Civ13's art |
| `spot_marker`, `rally_marker`, `searchlight`, `searchlight_on` | Drawn for Civ13 (2026-11-08) | Same as the rest of Civ13's art |
| `helmet_camera` | Drawn for Civ13 (2026-11-09) | Same as the rest of Civ13's art |

CM-SS13 art is by the CM-SS13 development team, from
[cmss13-devs/cmss13](https://github.com/cmss13-devs/cmss13) at commit
`f712f7bda41f46c3a34fe11ff002a4c093827d6d`, licensed under
[CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). The states
were copied pixel for pixel, renamed and repacked into one DMI; any reuse of
these states must keep this attribution and the same licence.

## artificial_organs.dmi

| States | Source | Licence | Changes |
| --- | --- | --- | --- |
| `artificial_heart` | /tg/station 13 `icons/obj/medical/organs/organs.dmi` state `heart-c-on` | CC BY-SA 3.0 | All 4 frames and their delays (4,2,4,2) kept; a 5px dark grey driveline cable added below the ports, in two greys already in the sprite |
| `artificial_heart_off` | /tg/station 13 `icons/obj/medical/organs/organs.dmi` state `heart-c-off` | CC BY-SA 3.0 | The same driveline added; the 3x3 status window recoloured to the sprite's two darkest greys |
| `artificial_kidneys` | /tg/station 13 `icons/obj/medical/organs/organs.dmi` state `kidneys-c` | CC BY-SA 3.0 | None, copied pixel for pixel |
| `glass_eyes`, `pacemaker`, `cochlear_implant`, `retinal_implant` | Drawn for Civ13 (2026-12-14) | Same as the rest of Civ13's art | - |

/tg/station 13 art is by the /tg/station 13 contributors, from
[tgstation/tgstation](https://github.com/tgstation/tgstation)
`icons/obj/medical/organs/organs.dmi` on the `master` branch as fetched on
2026-12-14 (the commit was not recorded; the file's SHA-256 is
`966c5caf0fb46d573628915f5f0322f7d7c2ac6ee466e202f9056ce8e4b56c8c`), licensed
under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). An
unchanged copy of that file is kept at
`tests/sprites/sources/tgstation_organs.dmi`, and
`tests/sprites/create_artificial_organs.py` copies the three states from it,
renames them and makes the changes listed above. The adapted states remain
under CC BY-SA 3.0 (ShareAlike); any reuse of them must keep this attribution
and the same licence. This credit does not imply endorsement. The other four
states are drawn pixel by pixel from a fixed palette by the same script, with
no borrowed or generated artwork.

## guns/parts.dmi

The `bipod` and `weapon_light` states (drawn under a rifle) were drawn for Civ13
(2026-11-08) and are under the same terms as the rest of Civ13's art.

## clothing/diving.dmi and icons/mob/diving.dmi

All states (`diving_dress`, `diving_helmet`, `hard_dive_suit`, `hard_dive_helmet`,
`diving_bottles`; item icons and the four-direction worn sprites) were drawn for
Civ13 (2026-11-12), pixel by pixel from a fixed palette by
`tests/sprites/create_diving_gear.py`. No borrowed or generated artwork. They are
under the same terms as the rest of Civ13's art. The gas mix cylinders
(`scuba_set_nitrox`, `scuba_set_helitrox`, `diving_bottles_nitrox`,
`diving_bottles_helitrox`) and the atmospheric diving suit and helmet
(`atmospheric_dive_suit`, `atmospheric_dive_helmet`, item and worn), the heliox
cylinders and the `dive_computer` item, 2026-12-14,
were added by the same script.

## Rain gear

`clothing/rain_gear.dmi`, `rain_shelter.dmi`, `icons/mob/rain_gear.dmi` and
`icons/mob/items/lefthand_rain_gear.dmi` / `righthand_rain_gear.dmi` (straw rain
cape, oilskin coat, sou'wester, oiled paper, black cloth and folding nylon
umbrellas, lean-to) were drawn for Civ13 (2026-11-12), pixel by pixel from a fixed
palette by `tests/sprites/create_rain_gear.py`. No borrowed or generated artwork.
They are under the same terms as the rest of Civ13's art.

The `proof_cuirass` and `proof_do` states in `clothing/suits.dmi`, `resin_shield`
in `clothing/ties.dmi` and their worn states in `icons/mob/suit.dmi` and
`icons/mob/ties.dmi` were drawn for Civ13 by Fable (2026-11-21), pixel by pixel from
fixed palettes by `tests/sprites/create_gun_armor.py`. No borrowed or generated
artwork. They are under the same terms as the rest of Civ13's art. The
`modern_dayfield_heavy` state in `clothing/ties.dmi` and its worn states in
`icons/mob/suit.dmi` and `icons/mob/ties.dmi` were added the same way by the same
script (2026-11-21).

## icons/mob/sea_life.dmi

All states (`kelp_turtle`, `kelp_turtle_dead`, `reef_eel`, `reef_eel_hidden`,
`reef_eel_dead`, `drift_jelly`, `drift_jelly_dead`, `shoal_dead`) were drawn for
Civ13 (2026-11-12), pixel by pixel from fixed palettes by
`tests/sprites/create_sea_life.py`. No borrowed or generated artwork. They are
under the same terms as the rest of Civ13's art. The living shoals use the
existing `fish1` and `fish2` states of `icons/mob/fish.dmi`.

## firefighting.dmi

All states (`fire_beater`, `fire_flapper`, `fire_hook`, `fire_pump`, `fire_nozzle`, `fire_hose_reel`, `fire_hose_reel_out`,
the `_wet` variants and the four-direction `_l` and `_r` in-hand sprites) were
drawn for Civ13 (2026-11-12 and 2026-11-13),
pixel by pixel from fixed palettes by `tests/sprites/create_firefighting.py`.
No borrowed or generated artwork. They are under the same terms as the rest of
Civ13's art.

## primitive_carrying.dmi and icons/mob/primitive_carrying.dmi

All states (`carry_net`, `sling_bag`, `pack_basket`, `pack_frame`, `travois`,
`travois_open`; item icons and the four-direction worn sprites) were drawn for
Civ13 (2026-11-12), pixel by pixel from a fixed palette by
`tests/sprites/create_primitive_carrying.py`. No borrowed or generated artwork.
They are under the same terms as the rest of Civ13's art.

## weather_footwear.dmi and icons/mob/weather_footwear.dmi

All states (`snowshoes`, `mukluks`, `hobnail_boots`, `pattens`, `rubber_boots`,
`climbing_boots`; item icons and the four-direction worn sprites) were drawn for
Civ13 (2026-11-12), pixel by pixel from a fixed palette by
`tests/sprites/create_weather_footwear.py`. No borrowed or generated artwork.
They are under the same terms as the rest of Civ13's art.

## weather_instruments.dmi

All states (`weather_vane_north`, `weather_vane_east`, `weather_vane_south`,
`weather_vane_west`, `barometer`) were drawn for Civ13 (2026-11-12), pixel by
pixel from a fixed palette by `tests/sprites/create_weather_instruments.py`.
No borrowed or generated artwork. They are under the same terms as the rest of
Civ13's art.

## icons/effects/weather_fog.dmi

Both states (`fog_view`, `mist_view`) were drawn for Civ13 (2026-11-21) by
`tests/sprites/create_weather_fog.py`, a seeded Pillow script that paints a
soft grey haze with a clear centre. No borrowed or generated artwork. They are
under the same terms as the rest of Civ13's art.

## icons/obj/frost_covers.dmi

All three states (`mulch`, `row_cover`, `cloche`) were drawn for Civ13
(2026-11-21) by `tests/sprites/create_frost_covers.py`, a seeded Pillow script
that paints a straw mulch bed, a draped fleece row cover and a glass bell jar
to sit under or over a crop. No borrowed or generated artwork. They are under
the same terms as the rest of Civ13's art.
