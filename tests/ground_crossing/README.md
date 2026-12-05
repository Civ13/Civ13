# Ground region crossings

Run the two native fixtures on the pinned DreamDaemon.

```sh
python3 -B tests/ecology_spawning/run_linux.py . tests/ground_crossing/recovery_probe.dm
python3 -B tests/ecology_spawning/run_linux.py . tests/ground_crossing/probe.dm
python3 -B tests/ecology_spawning/run_linux.py . tests/ground_crossing/car_family_probe.dm
```

The recovery fixture drives a keyed wheeled car and a road chassis with
attached tracks. It tests normal approach, the stop at an unlinked edge,
wake timeout, destination preflight refusal, escrow refusal and accepted
source departure. The original crew and cargo stay intact until acceptance. A loaded
trailer hitched to the crossing car is refused and left intact; an unhitched
trailer or one hitched to another car does not block that car from crossing.
Destination replies are in-process fixture responses. The fixture does not
start a destination world or drive a Dream Seeker client.

The placement fixture tests the bounded parked codec, wire validation,
anchorage and vehicle assembly on the receiving side in one native world.

The placement fixture also rebuilds the original key and vehicle, then
switches to a separate empty lock store. It verifies that ignition stays
locked without a committed record and succeeds again with the original
authority. It does not grant or transfer key authority to a destination.

The car family fixture tests loose cargo on any deck tile with nested
contents, refusals with a reason (crate, spare fuel tank, too many items,
unsupported item, an APC put into storage, a mounted gun on a parked car, supply crate), premades with the base
driver seat, and the engine starting again on arrival.
