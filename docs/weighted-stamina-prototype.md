# Weighted stamina prototype

Open **IC → Stamina**, beside **Body Status**. Each row remembers its own choice. A character can Push on all four. The normal HUD bar shows the one shared stamina budget.

## Actions and tuning

These are draft playtest values. For actions that already cost stamina, Conserve pays 65% of the usual cost and Push pays 200%. Balanced keeps the original cost and outcome. Changing a row or opening either status window spends nothing.

| Activity | What changes when the character acts |
| --- | --- |
| Work | Running while carrying someone over the shoulder usually adds 0.25 deciseconds of grab delay. Conserve takes the ordinary dragging delay of 1 decisecond. Push removes that extra delay. A completed hand-pump stroke can also use 4 stamina on Push for 42 seconds of drainage instead of 30. Its ordinary stroke remains free. |
| Movement | Running and sprinting use their existing distance and trait costs. The running component of the delay is divided by 0.8 on Conserve or 1.4 on Push. Terrain and unrelated delays keep their own rules. If extra effort is unaffordable, running falls back to the ordinary pace. An exhausted runner drops to a walk when the bar is empty. |
| Power | Chopping and pickaxe mining apply effort to the final timer, after tool and character modifiers. Balanced costs 4 stamina for chopping or quarry clusters and 6 for rock faces, rocky floors and ore seams. Push shortens the timer by about 29%; Conserve adds one quarter. If Push cannot be funded, ordinary pace is used when affordable. If even the chosen slow or ordinary action cannot be funded, the player works at slow pace without spending stamina. The cost is paid on starting, even if the action is interrupted. A deliberate item swing pays on the attempt, including a miss. The shared melee hit path applies 80% or 140% of its ordinary force. A paid Push swing also has a 20% shorter attack cooldown. Automatic stance attacks keep their ordinary cost and force. Special effects outside this hit path keep their existing behavior. |
| Footwork | Getting up from a knockdown normally costs 15 stamina. Conserve costs 9.75 and takes 25% longer. Push costs 30, divides the wait by 1.4 and cuts the retry cooldown from 15 to 10 seconds. In dodge stance, Push can spend 8 points on an incoming attack for 20 additional percentage points of dodge chance, capped at 95%. Ordinary dodges remain free. |

All four activities share one stamina bar. No action can borrow stamina. A swing or rise that cannot fund Push uses the ordinary cost, timing and effect if it can pay that cost. If neither can be funded, it stops. Running, carrying, pumping and dodging retain their ordinary fallback without a Push bonus.

A paid Conserve action reduces positive recovery to 75% for the next three human Life ticks. The interval advances during training too. Standing still with a row on Conserve never starts the interval. A body save carries its row choices and remaining recovery ticks. Older saves with no settings start Balanced. Legacy reserve balances are ignored.

## Prototype coverage

Region travel carries ordinary stamina, all four effort choices and remaining Conserve recovery ticks. Travellers with nondefault effort state can leave once the destination confirms it can restore the record. Older characters arriving without an effort record start with Balanced choices and zero recovery ticks. The retired reserve field is sent as zero to preserve mixed-version travel.

Swimming, walking, firearms, most crafting stations, nonhuman actions and mounted travel use their existing mechanics.

Interactive Dream Seeker playtesting and balance tuning remain for review.

The isolated native check runs with `python3 tests/ecology_spawning/run_linux.py . tests/weighted_stamina/probe.dm 150` using the repository's pinned BYOND.

The region gate regression runs with `python3 tests/ecology_spawning/run_linux.py . tests/weighted_stamina/travel_probe.dm 220`. It sends a character through gate departure and destination import, including a refused escrow followed by a retry. The fixture supplies the peer and transfer agent replies.
