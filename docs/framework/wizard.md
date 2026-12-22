# The Wizard (`code/modules/station_wizard/`)

A Station Crew antagonist: one wizard, alone, against the station. Built on the
antagonist framework (`docs/framework/antagonists.md`) with /tg/station's wizard
as the mechanical reference; its code, words and art are Civ13's own, and it
uses nothing from the magic of other modes or worlds. It runs only where
`map.station_wizard_allowed()` is TRUE: the Station Crew map, never the
Extended station.

| File | What it holds |
| --- | --- |
| `wizard.dm` | The threat, `wizard_equip(H)`, the role `/datum/antagonist/wizard`, `wizard_role(mob)` |
| `wizard_den.dm` | The den: `station_wizard_den_build()` and `/datum/station_wizard_den` |
| `wizard_places.dm` | Cells of a storey (`station_cell_safe`, `station_cells_reached`, `station_put`), named places and `station_wizard_landing(place, mover)` |
| `wizard_casting.dm` | `/datum/wizard_spell` (what a spell needs, its rest, `cast()`) and its action button |
| `wizard_spells.dm` | The twelve spells, `wizard_travel()`, `station_tech_disable()` |
| `wizard_effects.dm` | Fireball, stars, wall of force, the jaunt's holder, flashes |
| `wizard_items.dm` | Robe, warded robe, hat, scroll of passage, mending draught |
| `wizard_spellbook.dm` | Points, learning and refunds, goods, the book and its pages |

## How a round gets one

`/datum/station_threat/wizard` (weight 1, `min_crew` 7) is drawn like the other
threats. `begin()` asks for one volunteer; with none, or with no room for a
den, it returns FALSE and nothing has been built. Seven, because the wizard may
be drawn from the crew, and that leaves the six a lone traitor is meant for.
When the wizard dies the shift goes on, and the round-end report lists their
objectives, spells and goods. The Antagonists panel can add the role to
anyone: they get the clothes, the book and a den too.

Objectives: two from `station_pool_objective()`
(`code/modules/station_crew/station_objectives.dm`), the pool the traitors also
draw from (kill, steal, or stop the reactor while it runs), and one to stay alive.

## The den

An 11x9 room of storey pieces on storey `STATION_WIZARD_DEN_STOREY` (9) over
open space in a corner of the station's level. The decks end at storey 4, so
nobody aboard can see it or walk to it. It is a sealed compartment with air;
explosions, debris and radiation storms leave it alone. The circle on its floor
takes the wizard to a department without a word. A timer looks every ten
seconds: it takes the den down once nobody is in it, warns at eight minutes and
puts whoever is left in a random room aboard at ten.

## Spells

Points: ten. Learning a spell again costs the same and takes a quarter off its
first rest, up to three levels. Refunds only in the den, before leaving.

| Spell | Points | Rest | Robe | What it does |
| --- | --- | --- | --- | --- |
| Fireball | 2 | 8 s | yes | A thrown ball: 25 burn where it bursts, 12 beside it, sets alight |
| Magic Missile | 2 | 20 s | yes | A seeking star for up to six people in sight: 8 burn, knocked down |
| Repulse | 2 | 40 s | yes | Throws back and knocks down everyone within four steps |
| Blink | 2 | 3 s | yes | Three to six steps at random |
| Teleport | 2 | 60 s | yes | A random room of a named department |
| Ethereal Jaunt | 2 | 30 s | yes | Five seconds without a body, through walls and doors |
| Giant's Strength | 2 | 60 s | yes | Twenty seconds of doubled fists, no stuns or knockdowns |
| Knock | 1 | 10 s | no | Opens doors and lockers within three steps |
| Disable Technology | 1 | 40 s | yes | 45 s without lights, machines, radios and batons within five steps |
| Smoke | 1 | 15 s | no | A cloud to hide in |
| Forcewall | 1 | 10 s | yes | A three-tile wall for 20 s |
| Recall | 1 | 10 s | no | Brings a marked thing back to the hand |

Goods: scroll of passage 1, mending draught 1, spare robe and hat 1, warded
robe 2.

Every spell works on the caster's own storey only and through cells air could
reach, so nothing passes a deck, a wall or a shut door by accident. None holes
the hull. Travel lands only on a free floor with breathable air. Knock leaves a
door shut when it holds back a vacuum, cycles airlocks as their panel would and
never touches the shuttle's hatches. A wall of force stands only on free indoor
floor and is gone in twenty seconds, so it cannot shut the shuttle out.

A new spell is a subtype of `/datum/wizard_spell` with an `id`; the book lists
it under its `chapter`. Set `cost`, `rest`, `words`, `needs_robe` and
`icon_state` (`icons/mob/wizard_spells.dmi`), find the target in `prepare()` and
do the work in `effect()`.

## Balance: how a crew beats a wizard

- **Handcuffs end it.** No spell can be cast with bound hands, and Recall,
  Knock and Smoke are no exception. Being stunned, knocked down, held by the
  throat or shut in a locker stops casting too, so one landed baton hit is
  usually the fight.
- **The robe and hat are the wizard's kit.** Nine of the twelve spells need
  both. Take the hat and what is left is Knock, Smoke and Recall. A wizard who
  passes for crew in plain clothes has given those nine up while they do.
- **A muzzle or tape over the mouth** stops every spell, cuffs or not.
- **Points buy about five spells.** Fireball, Magic Missile, Blink, Jaunt and
  Teleport take all ten and leave no Knock and no draught.
- **Words are heard.** Everyone near hears a spell, and Teleport and the scroll
  say which department. The circle in the den is silent, once.
- **Walls and shut doors stop** fire, stars and Repulse. A fireball takes about
  a second to cross a room and bursts on the first person in its way, so two
  officers from two sides leave a wizard only Repulse or a way out.
- **Guns work.** Disable Technology takes batons and radios, never firearms, and
  the plain robe has no armour.
- **Giant's Strength** is the exception to batons: for twenty seconds only
  handcuffs, distance or bullets help. It then rests forty more.
- **Nothing of the wizard's gives the crew magic.** The spellbook and the scroll
  are blank to anyone else, and the robe and hat are only clothes. The draught
  heals whoever drinks it.

## Left out

tg's wizard can also bind their soul to an object for a second life, and summon
guns or magic for the whole crew. Neither is here: with a second life a win for
security would not be one, and the second would put magic in the crew's hands.

## Tests

`tests/station_wizard/run.py` (five negative controls) and the `wizard` check of
`tests/station_crew/native_probe.py`. Art: `tests/sprites/create_station_wizard.py`.
