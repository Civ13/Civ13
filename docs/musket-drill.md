# Volley fire and field music

Code: `code/modules/1713/leader_orders.dm` (the Volley order, heard orders) and
`code/modules/1713/military_music.dm` (drum, fife, bugle). Tests:
`python3 tests/leader_orders/test_field_music.py`; native
`python3 tests/leader_orders/run.py --byond-bin <pinned bin>`. Sprites
`icons/obj/military_music.dmi` from `tests/sprites/create_military_music.py` (Fable).

From the 1713-1899 gap audit: leader orders were Move, Hold and Focus only, and nothing but a
whistle carried them.

- **Volley** (Issue Order): a short, stronger Focus. Allies who hear it aim one strength steadier
  than a Focus order would make them (up to 40% tighter), for 8 seconds, so a line fires together.
- **Field drum** (4 wood), **fife** (1 wood) and **bugle** (3 brass), Gunsmithing (1713). A leader
  carrying one gives orders half a strength stronger that carry 5, 3 or 6 tiles further, like a
  whistle (the two stack under the usual cap).
- Every human remembers the last order they heard (not saved). Anyone carrying a field instrument
  can use it in hand to sound that order again while it lasts: allies within its reach plus a voice
  (7 tiles) get the same order at the same strength for what is left of it. A musician needs 20
  seconds between calls. This is how a drummer or bugler carried an officer's word down a line.
