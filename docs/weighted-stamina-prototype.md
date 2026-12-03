# Weighted stamina prototype

Open **IC → Stamina**, beside **Body Status**. Each row remembers its own choice. A character can Push on all four. The normal HUD bar still shows ordinary stamina. When the character borrows, a small notch just below it shows how much reserve remains.

![Stamina menu rendered from an isolated character's saved window data](images/weighted-stamina.png)

## Actions and tuning

These are draft playtest values. For actions that already cost stamina, Conserve pays 65% of the usual cost and Push pays 150%. Balanced keeps the original cost and outcome. Changing a row or opening either status window spends nothing.

| Activity | What changes when the character acts |
| --- | --- |
| Work | Running while carrying someone over the shoulder usually adds 0.25 deciseconds of grab delay. Conserve takes the ordinary dragging delay of 1 decisecond. Push removes that extra delay. A completed hand-pump stroke can also use 3 stamina on Push for 36 seconds of drainage instead of 30. Its ordinary stroke remains free. |
| Movement | Running and sprinting use their existing distance and trait costs. The running component of the delay is divided by 0.8 on Conserve or 1.2 on Push. Terrain and unrelated delays keep their own rules. If extra effort is unaffordable, running falls back to the ordinary pace. An exhausted runner drops to a walk once the reserve cannot fund another running step. |
| Power | Chopping and pickaxe mining apply effort to the final timer, after tool and character modifiers. Balanced costs 4 stamina for chopping or quarry clusters and 6 for rock faces, rocky floors and ore seams. Push shortens the timer by one sixth; Conserve adds one quarter. If Push cannot be funded, ordinary pace is used when affordable. If even the chosen slow or ordinary action cannot be funded, the player works at slow pace without spending stamina. The cost is paid on starting, even if the action is interrupted. A deliberate item swing pays on the attempt, including a miss. The shared melee hit path applies 80% or 120% of its ordinary force. Automatic stance attacks keep their ordinary cost and force. Special effects outside this hit path keep their existing behavior. |
| Footwork | Getting up from a knockdown normally costs 15 stamina. Conserve costs 9.75 and takes 25% longer. Push costs 22.5 and divides the wait by 1.2. In dodge stance, Push can spend 6 points on an incoming attack for 10 additional percentage points of dodge chance, capped at 95%. Ordinary dodges remain free. |

All four activities share the character's normal stamina stat and one 12-point reserve. Push spends normal stamina first and borrows exactly the shortfall. A swing or rise that cannot be funded stops. Running, carrying, pumping and dodging retain their ordinary fallback without a Push bonus. Reserve repayment starts on a recovery tick that begins with normal stamina full, using the diet-adjusted base recovery rate.

A paid Conserve action reduces positive recovery to 75% for the next three human Life ticks. The interval advances during training too. Standing still with a row on Conserve never starts the interval. A body save carries its row choices, reserve debt and remaining recovery ticks. An older body starts Balanced in all four rows with its reserve available.

## Prototype coverage

Region travel carries ordinary stamina, all four effort choices, shared reserve debt and remaining Conserve recovery ticks. Travellers with nondefault effort state can leave once the destination confirms it can restore the record. Older characters arriving without an effort record start with Balanced choices, a full reserve and zero recovery ticks.

Swimming, walking, firearms, most crafting stations, nonhuman actions and mounted travel use their existing mechanics. The shared needs HUD carries the reserve notch. Other HUD styles can read the reserve in the Stamina menu.

The screenshot uses the production TGUI bundle and a snapshot from the native Stamina verb. It was captured in Chromium. Interactive Dream Seeker playtesting and balance tuning remain for review.

The isolated native check runs with `python3 tests/ecology_spawning/run_linux.py . tests/weighted_stamina/probe.dm 150` using the repository's pinned BYOND.

The region gate regression runs with `python3 tests/ecology_spawning/run_linux.py . tests/weighted_stamina/travel_probe.dm 220`. It sends a character through gate departure and destination import, including a refused escrow followed by a retry. The fixture supplies the peer and transfer agent replies.
