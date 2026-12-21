# Settlement notice boards

A faction's work board (`faction_work_orders.dm`) is the town's front door. Code: `code/game/objects/structures/notice_board_sections.dm` (rules) and `notice_board_sections_view.dm` (layout). Probe: `tests/notice_boards` runs Val's newcomer visit.

## Sections

- **Start Here** (faction work boards only): the leader and office holders, where the nearest designated recruitment station stands and its policy, then the notes officers pinned here.
- **Notices**: every other pinned post. Officers can mark a notice members only. Outsiders see "Sealed notice for members of ..." and cannot read or take it down.
- **Work orders**: anyone standing at the board can read the open orders. Only members deliver and are paid. Unpaid hauling orders also appear here.
- **Stockpiles**: faction members can see marked stockpiles at the board; officers can post hauling orders.
- **Offline work**: members can see whether the faction paused offline work orders and whether each house rests while away. Officers and each house's own member can change the house's setting.

Officers are members with the faction's works, treasury or registry power (the leader has all of them). Only they pin to Start Here, mark notices, or take down a Start Here note. The glass cover and lock still apply to everyone.

## New since your last visit

Each board keeps its own counter (`board_tick`). Pins, posted orders and visits advance it. A board stores the counter of each house's last visit (`board_visits`, at most 300 houses, oldest dropped). Opening the window counts as a visit; refreshes do not. Posts and orders with a later counter show as "New - ". The counter is used instead of `world.realtime` because realtime is too large for BYOND's 32-bit numbers to tell apart moments about a minute apart.

## Saving

The marks are plain vars on the pinned items (`board_pinned_tick`, `board_start_here`, `board_members_only`) and on the board (`board_tick`, `board_visits`). They save with the world. Nothing here moves coin or goods.

## Newcomer visit (acceptance test)

`tests/notice_boards/probe.dm`: the leader authors a town hall, funds a flint order, pins a welcome under Start Here, seals a watch rota, opens automatic recruitment and leaves. A newcomer walks in, gets the hall's text in chat, reads Start Here and the flint order, is refused delivering as an outsider, joins at the station with no officer online, delivers flint for one copper coin, and pins a note. The leader comes back and sees the note as new. A second DreamDaemon loads the board and checks the marks and visits.
