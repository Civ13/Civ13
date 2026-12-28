# Agent boats fixture

```bash
source <BYOND>/bin/byondsetup
python3 tests/agent_boats/run.py --byond-bin <BYOND>/bin
```

The runner compiles the production sources with maps and ordinary start-up
removed, then runs `probe.dm` on a 40 x 40 outdoor level with a river (one
shallow column, four deep ones) using the pinned BYOND build. It needs every
assertion to pass and no runtime errors.

The loaded motorboat case uses the rudder to start, downshift, and stop after
the diesel engine stalls. It also leaves the stalled boat in gear and checks
that the hull, pilot, and crate stay at the last powered tile.

## Route, boarding, and agent controls

Covered: deep and shallow water classes; `character_route` needing a boat with
the launch, landing and walk/boat/walk legs, the raft recipe, and walking a
bridge instead when one exists; a goal off the map clamped to its edge; a
route that keeps away from a creature in `shun`, and says so when it cannot; an
agent character boarding a raft, steering it five tiles across, being refused
onto land, disembarking, stepping ashore and the moored raft being offered for
the way back; nearby boats in `character_observe`; boarding twice refused; a
motor boat's stall reasons (no fuel, engine off) and its fuel and cargo row;
dragging a crate onto a boat's deck, and refusing a drag out of reach.

The sailing outrigger cases use the pilot's rudder to retract the sails while a
step is pending, hoist again after the cooldown, and turn a loaded boat toward
shore before its next step. They check the hull, pilot and crate positions.

Not covered: engine-in-gear movement loops, variable wind, and boats crossing
map areas that block rafts (the Caribbean sea).

The assisted sailing fixture commissions a hull with an assigned berth and an
authored sea edge. It uses the ordinary movement and helm hooks with a
synthetic player session and read-only custody reply. It checks launch, a
manual helm takeover, destination refusal, obstruction, and a full stop at
the selected crossing. The game sockets stay closed.

The sleeping-passenger case runs two closed worlds and separate transfer
stores. The fixture supplies the two player-session checks and the peer
capability response. It exercises the ordinary helm action, party escrow and
receiving game code, including wake during the last peer check, an older
receiver, a changed berth, an expired grant, and replay of the passenger's
arrival. It uses synthetic accounts and no connected game clients.

The AI character-control case exercises an owner-authorized crossing after
saved-bed sleep. It checks that the game queues only the named crossing,
refuses a different or unsupported destination, rechecks control before
escrow and restores the same berth and character on arrival or source
recovery. It uses synthetic sessions and real isolated region stores to run
the worker action without a model or an authenticated Dream Seeker client.
