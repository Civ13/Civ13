# How Ada gets on: the prosperity score

Ada, the character an agent plays as its own lasting body
([agent control](agent-control.md#autonomous-characters)), decides alone what to
work on. The maintainer's rule (2026-12-27): Ada climbs the tech tree, but
"shouldn't try to advance until it's the only way to make meaningful progress". A
score of how well Ada lives settles both what to do next and when a new era is due.

It runs once Ada has an axe and a fire and no other order, on worlds where
knowledge is written in books. The director can order it as
`"routine": {"script": "progress"}`. Everything is done with a player's own
actions and under a player's rules.

| File in `tools/agent-control/` | What it holds |
| --- | --- |
| `prosperity.py` | the score, the list of jobs, and whether a new era may begin |
| `progress.py` | the job in hand, a step each turn: house, furniture, food, practice |
| `goods.py` | what to make, and how one person gathers for it |
| `ways.py`, `lands.py` | every way to come by a thing, with its cost in logs, and where a land has rock and springs |
| `maker.py`, `workshop.py` | makes anything `ways.py` knows a way to: tools and stations first, then the parts; the jobs at the rock, the fire, the anvil and the field |
| `deep_mine.py` | the mine under her shop: steps, galleries, what the rock faces hold |
| `gear.py` | clothes, armor, bags, belts and harnesses: what to wear, make, mend and wash |
| `care.py` | first aid for her own wounds, rest while she is weak, bandages to carry, shards out of her way |
| `sickbed.py` | water and a bed while she is gravely ill |
| `settling.py` | the walk to a mild and open place before she builds anything |
| `homestead.py` | a shut, barred and locked door, a chest, a well kept clean, repairs |
| `shut_in.py`, `beasts.py` | the way out of a closed place; where strong animals were seen |
| `study.py`, `engines.py` | chapters at the research bench, and the machines some of them have to be shown with |
| `lorry.py` | the lorry of the 1943 capstone: building it, loading it and the drive |

## The score

Five sides of 0 to 100 each. The score is their geometric mean, so a strong side
does not make up for a weak one, and each side is a weighted geometric mean of
what it counts.

| Side | What it counts |
| --- | --- |
| Living | food, varied diet, stored food, drink, clean water, health, bandages at hand, cleanliness, clothes that suit the weather, mood; averaged over the last 90 minutes of play, one season |
| Home | how much of the best building Ada could have stands, its comforts, a door that keeps people out, walls without gaps, a fire |
| Craft | a research bench near home, cooking, each kind of work done once (joinery, weaving, clay), Crafting skill up to the 110 a log wall takes |
| Equipment | one good thing for each use: cut, dig, haul, hold water, hunt, travel; and clothes (which count double), armor and room to carry, each against the best to be had here |
| Achievements | chapters learned out of those that can be learned here, a home, and up to four seasons lived |

- Each kind of thing counts once, so making more of one adds nothing.
- A thing counts for less as it wears and is replaced at half worn.
- A thing one step behind the best Ada has learned to make counts for 0.7 of it.
- Only what Ada could get counts. What was tried in vain leaves the sum until a new
  chapter opens another way to it, or a game year (6 hours of play) has passed.
- The comforts are those the game itself judges a room by, in `here.home`.

## The next job

Each turn her needs and her work stand in one list, `routines.py`: critical needs first,
then by how far each has run down, with work counted as a need that is a quarter gone.
She does the first of them that she can do something about.

Of the work the weakest side comes first, and in it the job that takes the least. A
chapter counts for the sides it opens something for. Ada sees one job through
before the next, with these exceptions: a meal goes first once hunger is below 50,
a change into better clothes goes in between, and a job is let go when it comes to
nothing six turns running, or when it brings her back to the very same place with the
very same things a fifth time within forty turns. What leaves her standing in the same
place with the same things eight times running rests, needs too, longer each time.

What keeps one person alive goes before all that, whatever side is weakest:

1. A good place to live, while she has neither a bench nor a camp
   ([where she settles](#where-she-settles)).
2. A clean well where she lives. Most rivers and pools carry cholera, and a puddle is
   worse. A well takes a wooden spade (Basic Toolmaking), a lining of four logs
   (Primitive Construction) and a minute and a half of digging. Home is the front of her
   house, or her research bench until she has one. Only where no well can be had does
   Pottery & Cookware come first, for a mug to boil water in.
3. A bag, and then the other pieces of a first outfit and the bandages that take
   little work.
4. The chapters for clothes, tools and bandages (Weaving, Basic Toolmaking,
   Herbalism), which are short and need nothing before them.
5. The rest of that first outfit and of the bandages, and while cotton grows for it
   the chapter for armor (Primitive Armor). Then the house, which takes some sixty logs.

Things that stand in the yard are made within 12 tiles of home, and never against
a door. Upkeep (food, the bench, a look at the house, putting the book back and
opening it) comes back after half an hour when it fails.

## Where she settles

Somebody new wakes up anywhere. In a jungle by a river, alligators, big cats and snakes
come by every few minutes: the trial lives that began there ended within the hour. So
before she makes or builds anything she looks at the map of the land, as a player does on the
website, and walks to a better place. `settling.py` counts what a place costs in tiles
she would walk to have it otherwise:

- its climate, by the area it lies in: nothing for temperate country, 60 for taiga, 120
  for savanna, 200 for desert and lasting snow, 400 for jungle and swamp, and more the
  more of the country round it is jungle;
- up to 150 for trees, rock and water that leave no open ground to build on;
- 40 without fresh water between 4 and 25 tiles off, and 20 without rock within 30.

The way there is counted by what it costs to walk: a tile of a jungle river counts as
twelve. She goes where the sum is least, no further than 400, and stays where she is when
it would gain her less than 20. She walks from mark to mark, 20 tiles each. After three
marks in a row that she can't get to she stays. A land without a map file, and somebody
who has a bench, a house or a camp already, asks for none of this.

## Clothes, armor and bags

`gear.py` weighs whole outfits, not single things, with what the game tells about
each kind of garment, armor, bag and holder ([`gear_sheet`](agent-control.md#clothes-armor-and-bags)):

- **Clothes** count for how well they dress her (a loincloth hardly does), sound
  shoes, warmth in the coldest air of the last game day and never less than frost,
  and the rain, wind and sun they keep off. Warmth goes by the game's own rule: each
  part of the body has its share, and a second layer on the same part adds little.
- **Armor** counts for the blows, arrows and shots it holds off, part by part. From
  the Imperial Age on, shots count for more. What slows her counts against it.
- **Carrying** counts for the room on her back, tools hung at hand in a harness, a
  sheath or a loop, small things in pouches, and places left to hang more.

From this come four jobs. `dress` puts on the best of what she has, one piece at a
time: a suit comes off before the uniform under it, and what hung from the old
garment or lay in the old bag goes over to the new one. `wear:<kind>` makes the
piece that helps most for its cost. A first outfit goes before better pieces and
before a house: a bag, something more to wear than a loincloth, armor, a helmet and
shoes, each place filled by what is easiest to make. `mend` patches what is torn
with rags or cloth, and tears an old garment into rags when there is neither.
Washing is a need, not a job: beside fresh water she undresses, washes each garment
and herself, and dresses again.

A chapter that teaches better gear counts as opening something for Equipment. Cloth
comes from cotton she sows, which grows only in spring and summer in most lands, so
a life that starts in autumn waits for it while other work goes on.

## Wounds

A wound bleeds a second for each point of its damage, but one of more than 30 points
bleeds until it is bandaged, and a big animal's bite so kills within minutes. One of
more than 15 points never closes without a bandage. `care.py` sees to Ada's own wounds
as a need, before any work:

- What she carries is used at once: a bandage or a sprig of yarrow on each wound that
  wants one, then herbs or an ointment, and a splint on a broken limb once nothing
  bleeds.
- Without any she first holds an empty hand on a wound she could bleed to death from and
  works with the other one. Then she takes what is quickest: yarrow in reach, a bandage
  from cloth, leather or rags, rags torn from an old garment, or from the one she wears.
  With nothing at hand she plaits a covering of two leaves (Weaving) and tears it up: three
  rags, and two make a bandage.
  A cord tied above a wound on an arm or a leg gives her the time to learn Herbalism.
- She keeps two bandages on her once she knows how to make them (the job `bandages`).

A broken arm holds nothing until it is splinted, so she works with the other one: a flint
laid on the ground is knapped with one hand, and a splint takes two logs.

A knapping that goes wrong leaves a sharp shard, and one step onto it costs bare feet five
health and a fall. Shards in reach she picks up before any work, and by day she throws
them past the back of her shop. Walks lead bare feet round the others.

Below 50 health she stops working until she is back at 80, or for eight minutes at most:
indoors when she has a house, else where she is. She runs from a strong animal in sight
meanwhile.

## Water, food and illness

- Dung within four tiles fouls a well as soon as somebody draws from it, and it stays foul
  when the dung is gone. So she carries dung off before she digs or draws, seven tiles
  away. A well near home that is foul she cleans out (`Clean Out Well`, with an empty
  bucket and a spade) before she digs another.
- Digging a well costs her some fifty units of water. With less than 90 left she boils a
  mug first when she has what it takes, unless the earth in the hole is wet already.
- What the boiling of water lacks (a stone, a stick, fuel) she brings before she walks
  back to her fire. A mug with a trace of anything the game won't boil, such as tannin, is
  tipped out first. Raw water she drinks only when thirst is about to harm her, and while
  she is gravely ill: then she catches nothing more from it.
- Meat brings no vitamins, and without any she gets scurvy after about an hour. When they
  run low she looks for plants and mushrooms before she hunts.
- She neither hunts, butchers nor eats a poisonous frog, and leaves death caps and green
  potatoes alone.
- Cholera, typhus, plague and malaria run their course in some 33 minutes, in half of
  them for somebody lying in a bed, and from the fifteenth on they keep the patient on the
  ground. So she drinks her fill, lies down in the nearest bed, or makes one when there is
  time left for it, and gets up only to drink or when something attacks her
  (`sickbed.py`). Healing herbs come first where she has some.

## A new era

Finishing the capstone of a later era moves the whole land on, for everyone. Ada
begins one only when all of this holds:

1. **Life is sound.** Living and Home are at least 60. Ada is fed, well, and has a bench
   near home.
2. **Nothing here would still make her life much better.** Every chapter that opens her
   something is learned. What those chapters allow is made or was tried in vain, or she is
   so well off that only small things are left: a score of 75, and no side below 50.
   Chapters that open her nothing come last of all and hold nothing back.
3. **The era can be kept.** The book stays on a bench near home, and is opened
   again every seven days, since a land forgets a book nobody uses in fourteen.

When nothing is left that could raise a weak side, that side no longer holds the
era back, but Living and Home still have to be at 60. Ada tells whoever is near
before starting. If Living or Home falls below 50 meanwhile, the capstone waits.
`hold_back()` applies the same rule to a capstone the director picks at the bench.

The director reads the score in its prompt, for example `PROSPERITY 63 of 100
(living 71, home 44, ...). Weakest: home. Job: make a stool. A new era: not yet,
there is still 1 chapter to learn here.` Quick replies get the same without the
numbers. The thresholds are starting values at the top of `prosperity.py`.

## Learning

At the bench Ada runs experiments until they teach no more, then takes the draft
along and makes the subject's own things, lays them beside the bench and has them
inspected. A subject with nothing she can afford to make is not tried, and one still
unfinished after seven such things is set aside until the next chapter. When the
last points come cheaper from the easiest of them made once more, she makes that
and not a new kind. While a beast stands by the bench she does something else.
She leaves a stylus or a writing slate resting on the bench: a chapter then goes on by
itself while she works within three tiles, as her shop does.

A capstone wants a finished piece laid on the bench first. For Bronze Working that is an
unfired axehead mold, which Stone Arms teaches; its clay is dirt dug with a spade
and wetted from a bucket. The [research rules](land-eras.md) refuse work in the
dark, so Ada lights a fire beside the bench, or does something else until it is light.

Later capstones want a bill of material on the bench, and a machine shown at work: a
steam engine, an electric lamp, and for 1943 a lorry that carries a load for 100
tiles. Ada looks for a level lane near her shop, clears it of trees, lays the parts
out on it and joins them, fills the tank with petroleum from a spring, puts a stone
in the crate and drives up and down until the log is written.

An agent's own character counts as the living scholar an era needs for as long as
it is played: every order it takes notes the time, as a login does for a player.

## The mine

On a lasting land there is [rock under any ground](rock-storeys.md), so she mines beneath her
shop (`deep_mine.py`). Two flights of steps go down through the earth with a shovel; from the
third storey on a pickaxe cuts them into the rock, winding down in a square of two tiles. A
rock face shows what it holds: she breaks those with what she came for, else goes on where the
most new faces lie. Beforehand she works out how deep to go, since most ore is twice as
frequent from the seventeenth storey on but the way there takes time, and whether a better
pickaxe would save more than it costs. Forty lead are quickest in the ninth storey, gold in
the seventeenth, and uranium needs steel. What breaks out beside what she wants she takes
along up to a limit for each kind.

She works without a light, stays down fifteen minutes or forty faces at a time, and comes up when
her bag is full, she needs something, or she is hurt. Faces with water or gas behind them,
caverns and wide galleries in soft stone she leaves alone. Bad air clears by itself, so she
waits for a quarter of an hour. Where water has come in the way further down is lost, and she
begins another mine some way off, as she does where she can't dig, up to five in all.

## Looking for things

What she has not seen, such as large animals for hides or wild plants for seed, she
looks for from places 12 tiles apart round her shop. After every four places seen in
vain such a thing counts as eight logs more work for half an hour, so she turns to
another way or another job once it is no longer worth the walk: a first bandage is
worth about fifteen places, a spare one none. A place she cannot get to is left out
after three tries, and so is all ground within 10 tiles of a [strong animal](#strong-animals)
she keeps in mind.

Room for a building, five tiles by four for a cabin, she looks for in the same way round her
home. Trees are felled, but water, rock, a steep edge or anything that stays is in the way,
and in a jungle or among rocks there may be no such room within forty tiles.

## Closed in

The next piece of a house is never one that would close Ada in: a corner between two
walls and a rock face comes before its neighbours, and a piece she could only place by
shutting herself in is left out. Should she stand with walls on every side all the same
(`shut_in.py`), she takes a hammer to a wall that carries no roof, or hits it with the
hardest thing at hand. A flint hatchet breaks a wall of logs in a minute and a half, a
digging stick, which two logs make, in five.

## Strong animals

A wolf or a boar she fights with her best weapon, a fox only if it bit her. From a bear, alligator, big
cat, gorilla or buffalo she runs: as soon as it is within 4 tiles, comes nearer or has
bitten her. She runs 18 tiles at a stretch, up to four times, also past a bite, until it is out
of sight. If her house is near she goes in and shuts the door, for a minute the first
time and twice as long each time the animal is still there when she comes out. She
fights it only when there is no way to run.

`beasts.py` keeps in mind where each one was: for five minutes, for ten if it bit her,
or until she sees that it has gone. Until then she drinks, works and picks things up
elsewhere, and waits if there is nothing else to do. Explorations and searches keep
away from it too.

## Memory and tests

Progress is kept in the character's memory file under `work`, `study` and
`prosperity`. Tests, all in `tests/agent_control/`: `test_prosperity.py` for the
score, `test_progress.py` for the work, `test_maker.py`, `test_gear.py`, `test_care.py`,
`test_sickbed.py`, `test_homestead.py`, `test_lorry.py`, `test_deep_mine.py`, `test_shut_in.py`
and `test_beasts.py` for the modules of these names. `test_needs_routines.py` holds the order of
needs and work.
