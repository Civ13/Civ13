# Player tutorial

New players are walked through short steps on their real character the first
time they join (`code/modules/client/player_tutorial.dm`). Each step appears in
chat with a **Got it** or **Skip** link and as one line at the top of the
screen (click it to repeat the step). Steps that ask the player to do something
finish by themselves when the character does it; reading steps finish after 25
seconds. A step that is not done is shown again after 3 and 6 minutes.

| Step | Finishes when |
| --- | --- |
| move | the character is 3 tiles from where the step began, or changed level |
| hud | read (ConsoleStyle names the food, water and stamina bars) |
| pick_up | a hand holds an item it did not hold when the step began |
| swap | the active hand changed |
| stow | more items are worn or in worn storage than when the step began |
| intent | the intent changed |
| atlas | the Crafting Atlas verb was used |
| eat | food or water rose between two 2-second checks |
| branch | a branch was broken off a tree; survival steps only on maps where people settle (`civilizations` or `nomads`) |
| twine | the character carries crude twine or sinew |
| whittle | a stick was sharpened |
| fire | the character stands within one tile of a lit open fire |
| water | water rose between two 2-second checks |
| chat | read |
| research | a book was placed on a research bench or a chapter was studied; only on maps with `book_research_enabled()` |
| help | read, or Ask for help was used |

## Lessons of a map

A map can add steps of its own, shown before **help**: `tutorial_lessons()` gives their ids, `tutorial_lesson_text()`
their words and `tutorial_lesson_begun()` whatever has to happen when one begins. Code that sees one done calls
`tutorial_event()` with its id. A map with lessons leaves out the survival and research steps.
[Outbreak](outbreak.md#the-first-lessons) has three.

Players who finished the tutorial elsewhere get one line about a map's lessons the first time they spawn on it, and can
start them there or later from **Tutorial**, **Lessons for this map**.

## Progress and reset

Progress lives in the player's preferences (`tutorial_state`, `tutorial_done`),
so it carries over between rounds and characters. A lone server keeps them in
`SQL/charprefs.txt`; every region of a shard group shares one file per account
(`<group root>/shared-prefs/<k>/<ckey>.txt`, [shard group README](../scripts/shard-group/README.md#player-preferences)),
so finishing or skipping the tutorial in one region holds in all of them. States: 0 unset, 1 active, 2 finished or stopped,
3 offered.

- A player whose preferences are created for the first time starts at 1.
- Players with preferences from before the tutorial (state 0) get a one-line
  notice on their next spawn instead, and move to 3.
- **Game Menu** (Esc), **Tutorial** (also the OOC verb **Tutorial**): show the
  current step, stop, start again, or **Reset tutorial progress**.
- Character Setup, **Settings** tab: the tutorial status and **Reset progress**.

The practice body from the lobby Practice Room ([practice-rooms.md](practice-rooms.md))
never runs the tutorial. The tutorial only watches the character; it never
changes it.

Tests: [tests/player_tutorial](../tests/player_tutorial/README.md).

## First-join choices

`code/modules/client/first_choices.dm`: the first time an account plays a
character (`prefs.first_choices_done`), three cancellable questions come
before the tutorial: movement feel (Tap To Step), where the hover name is
shown (pointer, bottom line or hidden) and HUD style. Existing accounts see
it once with their current choices preselected. The bottom hover line is
`code/_onclick/hud/hover_name_bottom.dm` (`prefs.hover_text_bottom`, also
OOC > Hover Text Position and Settings > Controls and HUD). Tests:
`tests/first_choices/`.
