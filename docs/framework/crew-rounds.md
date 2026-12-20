# Crew rounds: departments, heads and posts

`code/modules/crew_round/` runs rounds where players join a department and
its head gives them a post (Station Crew, and later Deep Crew). Game-neutral:
a mode declares its departments and starts the roster.

| Piece | What it does |
| --- | --- |
| `/datum/department` | `id`, `name`, `head_title`, `posts` (best first), `colour`, `fallback_ids`, `personnel_authority`, `top_authority`, task board |
| `crew_roster_start(types)`, `crew_roster()` | Starts and returns the round's roster |
| `join(mind, id, head, preferences)`, `leave(mind)` | Puts a mind in a department (heads get the head's post) |
| `authority_chain(D)`, `deciding_member(D)`, `can_assign(actor, member)` | Who hands out D's posts: its head, else the first present head up the chain (fallbacks, then the personnel department, then the top) |
| `assign`, `unassign`, `transfer` | Give or take away a post, move departments; `mind.assigned_role` follows |
| Duty roster | After 3 minutes whoever decides is told someone is waiting; after 6 minutes they take their first choice or the first post |
| `add_task`, `finish_task`, `clear_done_tasks` | The department task board (twelve tasks) |
| `manifest_html()` | The crew manifest |
| `/obj/structure/department_console` | The in-game console for all of the above |
| `/datum/job/civilian/crew_round` | Lobby jobs, one per head and one per department crew; `join_roster(H)` from `equip()` |

Station Crew's seven departments are in `code/modules/station_crew/departments.dm`
(`station_crew_departments()`): Command (Captain, top), Service (Head of
Personnel, personnel authority), Security, Engineering, Medical, Science and
Supply (Quartermaster).

Tests: `tests/crew_round/run.py` (native probe with two negative controls).
