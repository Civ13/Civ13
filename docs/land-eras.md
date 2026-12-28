# Each land's era follows its books and scholars

Val, 2026-11-23: "the epoch of the world should be tied to the books that exist
on their lands". Code: `code/modules/research_tree/era_loss.dm`; timings in
`code/__defines/research.dm`; tests in `tests/recipe_knowledge/game.dm`
(`check_era_loss`).

Applies only to persistent worlds with book research. Each land (one region
world, or a world on its own) keeps its era only when a capstone for that era
or a later era is written down in that land **and** a living character there
personally knows that same capstone. A written copy can be a book chapter, torn
chapter, recipe manual or compendium, carried, stored, on a bench, or on an
offline character.
A capstone written in one land does nothing for another until a copy is taken
there. With book research regions no longer follow the mainland's epoch
(`follow_mainland_epoch` returns early).

| What happens | Timing |
| --- | --- |
| Records checked | every 5 minutes |
| The land loses the last matching written capstone or living local scholar that supports its current era | the land keeps its era for **2 hours**; restoring a matching pair resets the clock |
| Still missing after 2 hours | the land falls back one era, then one more **each hour** while no matching pair supports the era (never below the Stone Age) |
| A later capstone is carried into the land | nothing for **2 hours**; if it leaves first the wait starts again |
| It stays 2 hours and a living character in the land knows that capstone | the land rises one era, then up to one more **each hour** while a written capstone supports the advance and a local character knows it |
| A new capstone is written while someone in the land already knows it | the land moves into that era at once. Simply completing or copying a chapter does not teach it. |

A book alone cannot keep or advance an era. A living character physically in
the region counts even if sleeping there and disconnected. On Gaia it stops
counting once nobody has played it for 7 days. An
[agent's own lasting character](agent-control.md#autonomous-characters) counts
the same way: every order it carries out notes the time, as a login does. A later
book can settle before someone learns it, but advancement requires both at the
check.

The clocks are real time (`world.realtime`) kept in the map field
`era_records_state` (durable map field version 7, as text so JSON keeps the
digits), so restarts, handovers and a sleeping land do not reset them. Knowledge
spread bands (`knowledge_spread.dm`) read each land's own era.

On first deployment, a region without a matching copy and local scholar for
its era starts the normal grace period at its first eligible check, unless
it already has a saved missing-record clock.
