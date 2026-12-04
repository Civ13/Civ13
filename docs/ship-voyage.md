# Voyages on the world chart

A built hull ([craft core](craft-core.md)) lying off the edge of a mainland
region can set out across the world chart ([world chart](world-chart.md)) for
a land across the sea, or to scout unknown water. Code:
`code/modules/naval/ship_voyage.dm`.

## Setting out

A ship's tiller also has a **Chart station**. Use a physical blank map or a
transcribed sea chart on the tiller to install it. An authorized navigator
can then use **Chart station** to plot one known destination, or a cardinal
scouting bearing. The helm shows the selected course and bearing. Sail out
through that edge to depart without a confirmation or destination picker.
A different edge does not start the plotted expedition. Removing the map
or clearing the course before departure disarms it. A departure uses its
plotted destination, even if the chart is taken out later.

- **Scouting** is always available from a charted origin: fit a blank map,
  plot one of the four compass bearings, and sail out. Existing scouting
  runs four chart tiles out and back and marks sightings on the captain's
  personal or faction chart. It does not open a land.
- **Transcription:** hold a map and a pen and choose **Transcribe Sea Route**
  to copy one known route. **Study Sea Route** remembers one route from
  another chart. Physical charts can be hand-copied or printed using the
  ordinary map-copying system. A person who borrows the chart learns that
  route, not the entire discovery owner's chart.
- **Landfall:** the chart identifies the current island template. An old
  chart does not point to an island that was lost or rerolled. Taking the
  course still requires the usual clearance, provisions, and party
  expedition limits. You can explicitly allow short rations when plotting;
  a ship short of food otherwise stops at the edge.
- **Scope:** the plotting navigator still needs to be awake and aboard
  at departure. The existing landfall transfer still carries the ship
  with a character; uncrewed landfall requires its own custody record.
  Fixed ocean crossings and legacy continent routes do not require an
  expedition chart.

A voyage takes about a minute a chart tile under sail (the larger of the two
distances), or 40 seconds when her engines drive her at full ahead.
She drops anchor and lies off the coast under way: the tiller tells how
long is left and offers **Turn back** and any pending storm choices. Her crew still see her sail: every
tile of open water within 24 tiles of her is drawn for them streaming past
from bow to stern, a tile every 1.2 seconds, until the voyage ends
(`code/modules/naval/voyage_sea.dm`, appearance only: override images of the
water, refreshed for whoever is aboard at every voyage tick). Whoever is aboard at landfall sails
with her; anyone who steps off is left behind.

## No admin decides: the limits instead

Any crew may sail for any land its chart shows, at any time. What keeps lands
from piling up and worlds from staying awake is in the rules themselves:

| Rule | Value | Where |
| --- | --- | --- |
| Undecided lands a chart owner (or the account at the tiller) may have open | 1 | `WorldChart.open_refusal` |
| Wait between opening new lands, for the owner and the account | 3 hours (`OPEN_COOLDOWN_SECONDS`) | `world_chart.py` |
| An undecided land with nobody on it is abandoned | after 7 days, parked or not | `WorldChart.expire` |
| With every slot taken, the land empty longest gives its slot up | after 1 hour with nobody there and no ship on her way (`PARK_IDLE_SECONDS`): it is parked, save and all, and loses nothing | `WorldChart.make_room`, [slots](expedition-slots.md#parked-lands) |
| A ship lies at anchor after a landfall before another voyage or crossing | 15 minutes (`VOYAGE_LANDFALL_REST`); scouting is free | `ship_voyage.dm` |
| An empty, saved land's world | shut down to disk after the idle wait (`freeze_cold`), not kept frozen in memory | [slots](expedition-slots.md#an-empty-land-sleeps-on-disk) |

Lands already open (her own undecided land, any settled or claimed land) can
always be sailed for, parked or not; only opening a new one waits. Slots are
the lands awake at once, not the lands there are: a settled or claimed land is
never lost for want of a slot. A land the host could
not build costs its crew no wait.

The landfall rest equals the host's idle wait before an empty world goes to
sleep (`freeze_idle_minutes`, 15). The world a crew left empties, saves at
once and is asleep by the time the same crew can leave the next one, so a crew
hopping from land to land keeps two worlds awake at most.

## The continents' layout

Code: `code/modules/naval/sea_lanes.dm`. Each continent of the region group has a
place on one shared layout, `continent_layout` (region id = x east, y north, in
chart tiles, and the map edges with open deep water along them, best first),
written from the world links table (docs/world-links.md). Ships no longer sail
fixed lanes between the continents: they sail off a linked map edge
(docs/ocean-regions.md). The layout still says which coast a ship from a land
across the sea makes landfall off: the arriving continent's coasts facing where
she came from, then its other coasts, then any side with room
(`sea_lane_sides()`, `sea_crossing_sides()`). **Set out on a voyage** goes to the
chart station.

## Rations and happenings

Code: `code/modules/naval/voyage_provisions.dm`.

- **Rations:** each crew member eats one ration a chart tile, and any food
  aboard counts (in the hold, in crates, carried). The tiller says when she
  carries too little and asks before she sails hungry. What the voyage needed
  is eaten as she arrives (or comes home from scouting); every ration she was
  short costs the crew 60 nutrition between them, never taking anyone below
  150. Nobody starves at sea.
- **Happenings,** at most one of each a voyage: a **storm** (8% a chart tile)
  gives the crew 30 seconds to stow cargo and choose at the tiller. **Detour**
  costs one chart tile's sailing time, but no extra rations or lost cargo, and
  is the default if nobody acts. **Press on** risks washing one loose item
  overboard from an exposed deck (50% chance if there is any), but avoids the
  detour. The hold, roofed decks, and cargo in pockets or containers are safe
  from this event. These are voyage encounters, not forecasts drawn from the
  weather at the hull's parked location. A **sighting** (10% a tile) charts
  water a tile or two off her course for her owner; sailing short, the crew
  are warned past halfway that rations are low, so they can turn back.

## The waters off each edge

Code: `code/modules/naval/voyage_waters.dm`. A chart-station voyage sails the
waters that lie out over the edge she leaves by, so the same crew sailing north
and south from one land have different voyages. The chart station reads the
waters out when the course is plotted, before she sails.

- **The sea** is what `world_sea_links` puts beyond that stretch of that edge:
  an ocean, the Mediterranean, or coastal waters where the edge meets another
  land. An island land inside an ocean (`world_insets`, Gaia and Greenland) is
  in that ocean on every side. A land across the sea has no links and goes by
  the chart alone.
- **The climate** comes from the world chart's row half way along the course:
  warmth below 0.3 is icy, 0.7 and above tropical, temperate between (the same
  warmth that sets land biomes in `world_chart.py`). The Arctic and the
  Southern Ocean are always icy.

| | Hazards | Effects |
| --- | --- | --- |
| Icy | ice, fog banks, squalls | crew eat 1.5 rations a tile; sail 1.2x slower |
| Temperate | squalls, fog banks | none |
| Tropical | squalls, a cyclone, calms | none |
| Southern Ocean | ice, squalls | hazards 2x as likely; sail 0.8x (westerlies) |
| Arctic Ocean | (icy) | hazards 0.75x; sightings 0.5x |
| Atlantic | (by climate) | hazards 1.25x; a cyclone is a hurricane |
| Pacific | (by climate) | sightings 1.5x; a cyclone is a typhoon |
| Indian Ocean | (by climate) | sail 0.85x (monsoon) |
| Mediterranean | no cyclones or ice | hazards 0.5x; sightings 1.5x |
| Coastal waters | (by climate) | hazards 0.75x; sightings 2x |

The sea's multipliers apply to the 8% hazard roll and the 10% sighting roll.
Speed multipliers apply only under sail; engines keep their pace. Still at most
one hazard a voyage:

- **Squall:** as above (detour one tile, or press on and risk one loose item).
- **Cyclone:** detour two tiles, or press on at 75% to lose each of up to two loose items.
- **Ice:** detour one tile, or force a way through: 40% she is beset for two
  tiles. Ice never takes cargo.
- **Fog bank:** half a tile slower and the lookout sights nothing more.
- **Calm:** a ship under sail lies becalmed one tile; engines at full ahead carry her through.

Now and then the per-minute report is a line about her waters instead.
Scouting runs sail their waters too.

## Landfall

A course is sent to the world directory as she sets out
(`/chart/request`, op `course`), so the coordinator can open the land in a free
expedition slot while she sails ([slots](expedition-slots.md#lands-opened-for-ships)).
When her time is up she looks at the course on the chart:

- `READY` and the land's world up or able to wake: she crosses to it exactly
  as **Leave these waters** does, on the same voyage id.
- Not answered, still `ASSIGNED`, or the world not answering: "The coast is not
  yet in sight." She waits, for up to 30 minutes past her time, then turns back.
- `REFUSED` (no free slot yet while a land is parked to make room, a new land
  opened too lately or another still undecided, the land could not be made,
  the chart does not show it): she turns
  back with the reason. She asks after her course about once a minute under
  way, so a refusal reaches her within a minute or two of setting out, with no
  rations eaten.

A voyage is not saved: a world restarted mid-voyage finds her lying off the
coast where she set out.

### Holding her course once word is sent ahead (#6258)

Waking a land, or plotting a course that may open one, is a commitment
(`crossing_hold` on the tiller, `code/modules/naval/ship_crossing.dm`). Before
the request can yield she is held: `plotting` while the world chart is asked
for a course, `asking` while the host doorman is asked to wake the land
(`shard_group.ask_wake()`), `committed` once the doorman took the wake or gave
no reply (it may be waking), and `departing` while her crew leave. While held:

- Nothing else sends her anywhere: another **Leave these waters**, another
  voyage, a stale prompt from before and **Turn back** are refused in server
  code, and the tiller shows where she is bound and how long the hold lasts.
- A retry to the same land sends no second word: it waits on the first wake.
- A definite refusal before the doorman took the wake lets her go at once. The
  wake's own deadline (its eta plus a minute) ends a committed hold; a single
  failed poll does not. A voyage still holds its land after that and asks
  again on its next look; a land that answers late is crossed to then.
- Every step after a yield checks that the hold and voyage are still hers; a
  stale continuation neither moves her nor clears a newer hold. An admin's
  send overrides the hold.
- A course the chart never answered is sailed unconfirmed and asked again
  under way with the same voyage id, which the directory answers with the same
  course; she never plots a second.

Crew who set out on the voyage and logged out at sea still make the crossing
with her; anyone else aboard without a player is named, so her crew can put
them ashore (live report 2026-11-19).

Tests: `tests/naval_carrier/voyage_hold_probe.dm` (stubbed doorman, polls,
transfer agent and departures; nothing is woken).

## Settle, claim or abandon

A land opened for a ship is undecided until its crew choose
(`code/modules/naval/land_choices.dm`; the world directory keeps the choice in
`world_chart.py` and the land stage, [land stages](land-stages.md)):

| Choice | Who and what it takes | Then |
| --- | --- | --- |
| **Settle this land** (tiller) | any crew member: a mooring post that takes ships and 3 beds slept in by different people within 40 tiles of it | tile `SETTLED`, land stage `FRONTIER`: kept for good, on everyone's chart |
| **Claim** | a faction leader plants the colony charter (`colony_charter.dm`); one claim per faction, one faction per land | tile `CLAIMED`, stage `COLONY`; the world directory keeps `chart_claim` |
| **Claim this land** (tiller) | any player, for themself: a mooring post that takes ships and their own bed within 40 tiles of it; one land each, besides any land their faction claims; one claimant a land | tile `CLAIMED`, stage `FRONTIER`; claimant `crew:<ckey>` in `chart_claim`. **Give up your claim** at a tiller there puts it back to `SETTLED` |
| **Abandon** | the captain, explicitly from the chart station before a voyage or through Leave these waters | tile `LOST` for good; homes there go to the mainland; the host saves, stops and archives the slot (`<root>/expeditions/abandon/<slot>.json`) and frees it |
| **Give up the claim** | the colony's leader, at its charter | charter down, tile `SETTLED`, stage `FRONTIER`; the faction may claim another land |
| nobody chooses | the land waits, and its crew can open no other new land | abandoned after 7 days with no players there (the coordinator's land samples) |

A settled land can still be claimed. The colony's leader can give the claim
up at its charter (op `unclaim`): the charter comes down, the tile goes back to
`SETTLED` and the land stage to `FRONTIER`, and the faction may claim another
land. Until a land is settled or claimed, a
death there always sends the character home to the mainland: a bed there
does not keep the home. A land world reads its chart about once a minute to
know.

### Claimed lands

A faction's claim on a land across the sea can never be taken by another
faction while the faction lives there (`code/modules/naval/island_claim.dm`):

- The claim on the world chart is the colony's title. If the charter is
  destroyed the colony still stands: arrivals still join it, it still counts
  in the land samples, and its own leader (or a leader who travelled from the
  faction's land) can plant the charter again. Nobody else can claim the land
  meanwhile.
- A claim lapses when the land has had fewer than 3 residents for 14 days in
  a row: members on the colony's roster with a fastened bed of their own
  there. Members are told when the count drops, and when it recovers. On a
  lapse the charter comes down and the land goes back to `SETTLED`, open to
  any faction's claim (op `unclaim`).
- These lands have no provinces, so the colony's recruitment stations always
  work ([provinces](provinces.md)). Examining the charter shows the claim's
  standing.

The check runs with the land's chart refresh (`land_stages_refresh_due`).
State: `map.faction_recruitment["island_claim"] = list(parent, short since)`.

### Island borders

A faction decides who may land on its claimed island
(`code/modules/naval/island_access.dm`). Its leader, and officers holding the
papers power, set the border from any land with **Faction > Faction Island**:

| Border | Who may land |
| --- | --- |
| Open to visitors | anyone |
| Members and guests (the default) | members, the guests the faction names (each named while standing beside the officer, up to 50) and holders of a visitor pass |
| Members only | members alone, whatever passes say: the border is closed |

A member is anyone who travels as the faction (`colony_faction_id`): its own
members and its colonies' members. **Grant Island Visitor Pass** (a verb on the
faction's recruitment station) gives someone beside the station a pass for 1
hour to 7 days, or takes it back. The world directory keeps the border and the
passes (`chart_access` in `world_chart.py`; chart ops `access` and `pass`, sent
from any land for the tile the faction claims) and sends them with the chart
(`access`), so every land knows them.

- The voyage menu lists the island only to a captain it admits, and the tiller
  refuses a voyage, or a landfall, while anyone aboard may not land.
- Every trail, crossing and flight out of any land refuses them too
  (`region_gate/depart_party`). An admin's send is never stopped.
- On the island, whoever is ashore without leave (the border closed, a pass ran
  out, a member was expelled) is told to go and after 10 minutes is put ashore
  in the start land. Restrained captives stay where they are held.
- The faction's own members are protected while they sleep offline in a bed
  there ([offline sleep protection](../code/modules/persistence/offline_sleep_protection.dm)).
- Giving the claim up, or its lapse, drops the border with it: the land is
  open to every ship again.

Tests: `python3 -B tests/transfer_storage/test_world_chart.py` (borders, passes,
requests from another land).

Tests: `tests/naval_carrier/voyage_probe.dm` (see `tests/naval_carrier/README.md`),
`python3 -B tests/transfer_storage/test_world_chart.py` (courses, land choices),
`python3 -B tests/gaia_host/test_expedition_slots.py` (opening lands).

## Assisted approach while sleeping

On a server with AI control enabled, a Discord-linked sailor can choose
**Prepare assisted sailing** at a commissioned ship's helm while standing in
their assigned bed beside it. The anchor must already be raised and the helm
stopped. The order covers one authored sea crossing up to eight tiles ahead
on the ship's current bearing. Ordinary **Sleep** in that berth starts slow
ahead if the hull, sailor and custody still qualify.

The helm stops at the crossing. Wake up and use **Sail over the horizon** with
the ordinary crew requirements to enter the next region. The approach does
not wake a region, start a charted expedition, or adjust the anchor. Only the
authorised sleeper can be aboard as living crew during the assisted approach.
Use **Cancel assisted sailing** or start waking to stop. Manual helm input,
an obstruction or invalid custody also ends the order.

## Sleeping passage with an awake pilot

At the authored crossing, an eligible sailor can choose **Authorize
sleeping passage** at the helm while standing in their assigned berth aboard
that hull. The order names the next region and expires after three minutes.
Use ordinary **Sleep** in that berth, then have a separate awake sailor with
helm access choose **Sail over the horizon**. Both regions must be awake and
the destination must support sleeping passage.

The same character arrives asleep in the assigned berth if the receiving land
can rebuild the hull and berth. Ordinary border rules, ship custody and
reconnect still apply. The crossing grants no offline sleep protection.
Cancel the order or begin waking before escrow is recorded to stay in the
source region. This voyage still requires an awake pilot at departure.

## Assigned crossing through AI character control

On an opted-in server, enable **Toggle AI Control** with your Discord-linked
account, then use **Assign AI Sea Crossing** from your assigned berth beside
the helm. The ship must be stopped within eight tiles of the named crossing
on its current heading, and the destination must already be awake. The
order requires ordinary helm access and covers only your living character.
For an approach, raise the anchor and provide working propulsion.

Confirm the named coast while already asleep, or confirm while standing at
the berth and wait for ordinary bed settling to finish. The server AI then
uses your own character at slow ahead and under ordinary
helm rules. The character wakes to use the helm, and the crossing is
committed through the source region's normal save and ship escrow. An
already settled order can continue if you disconnect. Movement, gameplay
input, reconnecting, **Cancel AI crossing**, or **Toggle AI Control**
reclaims control before escrow.
The granted route expires after three minutes, and authority ends at departure.

On arrival or a recorded return, the same character sleeps in the same
assigned berth without gaining offline sleep protection. The order cannot
wake a stopped destination or carry another living crew member.
