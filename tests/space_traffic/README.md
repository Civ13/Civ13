# Space traffic control

`python3 tests/space_traffic/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a
192 x 192 orbit world with two stations, a ship of two modules and a docking
port. It checks `code/modules/space_traffic/` (`docs/space-traffic.md`):

- a craft without a transponder, or with it switched off, is a bare blip on the
  scope; with it on she shows her name, type, range and closing speed;
- a docking beacon lights the nearest port only while it has power; the needles
  read the offset from the centre line, the range, the closing speed and its
  limit, and the docking view carries them and the warning;
- the console gives a port to one craft, clears her to dock, and hears wilco,
  unable and say again; her TRAFFIC page shows the call, the answer and the
  port;
- the autopilot finds its way to the corridor, joins the centre line, slows to
  half a metre a second, hard docks, undocks and flies out;
- it breaks off for too much speed, for something in the corridor and for a
  dark beacon, holds and goes on when told, obeys a wave-off, and ends at once
  when the pilot gives an order;
- a freighter comes into sight out in space, shows on radar, answers traffic
  control, docks, puts her crate in through the hatch and leaves the way she
  came; kept out, she drops the cargo off and turns back.

The autopilot's turns are taken one after another instead of on their timers.

Beside its result it writes `reading_docking_view.json`, `reading_traffic.json`
and `traffic_console.html`: what the game sends the docking view, the TRAFFIC
page and the console, to open in a browser and picture them.

Negative controls: `always-named`, `no-speed-check`, `blind-corridor`,
`keeps-control` and `deaf-to-wave-off` must each fail their own check.
