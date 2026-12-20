# Station traitors

`python3 tests/station_traitor/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on an 8x8
world with the Station Crew departments. It checks `code/modules/station_traitor/`:

- one traitor per six crew, none below four; the Captain and security are
  never picked, and nobody is a traitor twice;
- a traitor gets two kill or steal objectives and one to stay alive, three
  code phrases with three different answers, and notes holding the uplink code;
- an ordinary Messenger message opens nothing; the uplink code opens the uplink
  on that computer without being delivered, and it shows as a program listing
  every item;
- buying spends crystals and hands the item over, dear items are refused, the
  round-end report lists purchases, and locking hides the uplink;
- an agent badge copies another badge's access, and only the Captain's badge
  completes the Captain's badge theft.

Negative controls: `free-buys` (buying costs nothing), `no-unlock` (the code
does not open the uplink) and `any-badge` (any badge counts) must each fail
their own check.
