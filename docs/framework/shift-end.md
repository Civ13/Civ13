# Shift end (`code/modules/station_shift/station_shift.dm`)

- `station_shift_start()` makes the `/datum/station_shift` (`station_shift()`)
  and sets two timers: the crew vote at 60 minutes (`hold_vote()` ->
  `vote.initiate_vote("call shuttle", ...)` with completion
  `list(shift, "vote_result")`; the "call shuttle" case lives in
  `code/datums/vote.dm`) and Central Command's call at 90 minutes, which cannot
  be recalled.
- Alerts: `station_alert_levels()` green/blue/red; `set_alert(level, by)`.
- Shuttle: `call_shuttle(by, central)` (10 minutes, 5 on red), `recall_shuttle(by)`
  (refused past half way or for Central Command), `shuttle_arrives()` (opens
  doors with `escape_dock = TRUE`, 3 minutes docked), `shuttle_departs()`
  (living humans inside any `/obj/structure/escape_dock` box escape). Every
  step is one timer.
- Ending: `finish(heading, text)` sets `over`, makes and sends the report and sets
  `ticker.finished`. `shuttle_departs()` calls it, unless a scuttling charge
  still counts down (`operatives.md`); the charge calls it when it goes off, with
  `ending` as the report's first line. Round modes check `over`, not where the
  shuttle is.
- Doors: `escape_dock` var on `/obj/structure/simple_door`; `canOpen` calls
  `escape_dock_refuses()`, New/Destroy call `escape_dock_register/forget()`.
- Report: `station_roundend_report(shift)` lists each crew member's fate
  (`station_crew_fate`: escaped, left behind, dead or gone), each antagonist's
  `roundend_report()` by category, then each antagonist team's.
- `/datum/objective/escape`; traitors get it instead of survive while a shift
  runs.
- `/obj/structure/comms_console`: heads (access "bridge") call, recall and set
  green/blue; the Captain ("command_head") also sets red and announces
  (`station_announce`).
