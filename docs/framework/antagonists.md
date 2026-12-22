# Antagonists, teams and objectives

`code/modules/antagonists/` is the framework layer for round antagonists.
Modelled on /tg/station's antag datums by way of Pocket Stronghold 13, but
Civ13's own: roles and teams live in repositories (`core/core/datums/repository.dm`),
not global lists, and a round mode decides which roles it hands out.

| Piece | What it does |
| --- | --- |
| `/datum/antagonist` | A role on a mind: objectives, optional team, greeting, body effects, round-end lines |
| `mind.add_antag_datum(type or instance, team)` | Gives a role; refused when held already or incompatible |
| `mind.remove_antag_datum(type)`, `remove_all_antag_datums()`, `has_antag_datum(type)` | Takes away and finds roles |
| `/datum/team` | Members sharing objectives; `add_member`, `add_objective`, `roundend_report` |
| `/datum/objective` | `check_completion()`; kinds `assassinate`, `protect`, `survive`, `steal`, `custom` |
| `antagonist_repository()`, `antagonist_roles()` | Every role this round, by `antag_id`, oldest first |
| `antagonist_team_repository()` | Every team this round, by `team_id` |
| `antagonist_roundend_report()` | The report the round end hook shows everyone |

A new kind is a subtype of `/datum/antagonist`: set `name` and
`roundend_category`, add objectives in `on_gain()` after `..()`, write
`greet()`, and give body-bound abilities in `apply_innate_effects()` and
`remove_innate_effects()` (they move with the mind on `transfer_to()`). Set
`incompatible` to role types it cannot be held with, and `admin_addable`
to FALSE for internal kinds.

Admins use the **Antagonists** verb (Special): every role with its
objectives, links to add or remove roles, add, edit, delete or mark
objectives, tell a player their objectives, and an overlay that labels
antagonists over their bodies for that admin only. The role's objectives are
also written into the player's character notes.

Tests: `tests/antagonists/run.py` (native probe with two negative controls).
