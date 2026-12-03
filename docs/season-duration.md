# Shared season duration

Standard Persistence seasons default to **90 real minutes**, or **six real
hours** for the four-season cycle. Leave `SEASON_DURATION_MINUTES` commented
out or absent in `config/config.txt` to inherit the standard calendar. An
explicit host setting from 1 to 1440 minutes remains in effect. The local timer
accepts fractional minutes, and the shared UTC calendar uses whole minutes.
Invalid file values leave the current setting in place.

For maps on the shared UTC calendar, the host setting determines the season
boundaries. Outside that calendar, a map may set `map.season_duration_minutes`
to override the host setting for its shared timer. Mountain and Ice Age still
inherit their explicit 30-minute initial timers followed by their independent
cycles. Colonia, Pepelsibirsk and other independent calendars and literal
startup timers retain their own timing.

A timer already armed keeps its deadline, including a saved callback restored
with a pending remainder. The next arm uses the effective local delay or the
next UTC boundary. The normal calendar tick can advance the season when the
UTC phase changes. A restored callback that fires after the world reaches the
same phase schedules the next wake without recording another transition.

## Coordinating a switch from 60 to 90 minutes

Check each region's effective config before rollout. Region copies with an
active `SEASON_DURATION_MINUTES 60` continue using 60 until the setting is
removed or commented out. Use the same effective setting across the group.
Regions using 60 and 90 minutes at the same UTC time can disagree on the season.

The UTC epoch stays in place. At 01:15 UTC, for example, the 60-minute calendar
is in northern summer and the 90-minute calendar is in northern spring.
When a save and the calendar disagree, the usual catch-up advances through
the intervening seasons and counts those transitions for seasonal decay.

The 60- and 90-minute schedules both start northern spring and southern fall
at **00:00 and 12:00 UTC**. Coordinate the switch near one of these common
boundaries. Regions should agree on the saved phase before resuming together.
A save already at the matching phase needs no catch-up. A save from the
immediately preceding common phase advances once when it catches up.

Saved lineage years use their existing four-hour UTC cadence when inheriting
the default. An explicit duration retains the historical conversion of four
seasons per lineage year. For a region adopting the standard rollout, remove
the old 60-minute override instead of writing an explicit 90 so the saved
lineage dates stay on their existing scale.
