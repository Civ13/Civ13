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
| `study.py` | chapters at the research bench |

## The score

Five sides of 0 to 100 each. The score is their geometric mean, so a strong side
does not make up for a weak one, and each side is a weighted geometric mean of
what it counts.

| Side | What it counts |
| --- | --- |
| Living | food, varied diet, stored food, drink, clean water, health, mood; averaged over the last 90 minutes of play, one season |
| Home | how much of the best building Ada could have stands, its comforts, a fire |
| Craft | a research bench near home, cooking, each kind of work done once (joinery, weaving, clay), Crafting skill up to the 110 a log wall takes |
| Equipment | one good thing for each use: cut, dig, carry, haul, hold water, hunt, wear, travel |
| Achievements | chapters learned out of those that can be learned here, a home, and up to four seasons lived |

- Each kind of thing counts once, so making more of one adds nothing.
- A thing counts for less as it wears and is replaced at half worn.
- A thing one step behind the best Ada has learned to make counts for 0.7 of it.
- Only what Ada could get counts. What was tried in vain leaves the sum until a new
  chapter opens another way to it, or a game year (6 hours of play) has passed.
- The comforts are those the game itself judges a room by, in `here.home`.

## The next job

The weakest side comes first, and in it the job that takes the least work. A
chapter counts for the sides it opens something for. Ada sees one job through
before the next, with two exceptions: a meal goes first once hunger is below 50,
and a job that comes to nothing six turns running is let go.

Before any other chapter Ada learns Pottery & Cookware, unless there is clean water
near home: most rivers and pools carry cholera, and a mug is what water is boiled in.

Things that stand in the yard are made within 12 tiles of home, and never against
a door. Upkeep (food, the bench, a look at the house, putting the book back and
opening it) comes back after half an hour when it fails.

## A new era

Finishing the capstone of a later era moves the whole land on, for everyone. Ada
begins one only when all of this holds:

1. **Life is sound.** The score is at least 75, Living and Home at least 60, and no
   other side below 50. Ada is fed, well, and has a bench near home.
2. **Nothing worthwhile is left here.** Every chapter open to one person is learned,
   and everything those chapters allow is made, or was tried in vain.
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
inspected. Only things made from one gathered material are used: wood, planks,
leaves, stone, clay. A subject without any is not tried, and one still
unfinished after seven such things is set aside until the next chapter.

A capstone wants a finished piece laid on the bench first. For Bronze Working that is an
unfired axehead mold, which Stone Arms teaches; its clay is dirt dug with a spade
and wetted from a bucket. The [research rules](land-eras.md) refuse work in the
dark, so Ada lights a fire beside the bench, or does something else until it is light.

An agent's own character counts as the living scholar an era needs for as long as
it is played: every order it takes notes the time, as a login does for a player.

## Strong animals

A bear, alligator, big cat, gorilla or buffalo gives up a chase only at 10 tiles. When
one comes within 4 tiles Ada stops any work and runs 12, runs as well after the first
bite of one that came unseen, and leaves alone what lies within 5 tiles of one.

## Memory and tests

Progress is kept in the character's memory file under `work`, `study` and
`prosperity`. Tests: `tests/agent_control/test_prosperity.py` for the score and
`test_progress.py` for the work.
