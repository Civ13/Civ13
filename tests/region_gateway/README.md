# Gateway region

A `GATEWAY` region (`code/modules/persistence/region_gateway.dm`,
[scripts/shard-group/README.md](../../scripts/shard-group/README.md#gateway-world))
stays on the front door's port and sends ordinary connections on to their land.
The Persistence front door also accepts an explicit `character_lobby=1`
connection hint from the bed picker. The roster is private, derives the active
character from the signed-in client and cannot claim, create, embody or switch
a character on the gateway. Choosing another slot takes the client to the
active character's land first for the usual switching checks.

```sh
python3 tests/region_gateway/run.py --byond-bin <pinned bin> --evidence-dir <fresh dir>
```

`run.py` compiles the full DME without maps through the existing
`isolated_startup` adapter and runs `probe.dm` with a hand-made group and a stub
transfer agent: the group config accepts the kind; an account's home, the start
region for a new one and a guest are each sent on; pending, travelling, silent,
unknown-home and home-in-the-gateway answers wait with a reason; a laid-up land is
summoned; Join is refused; the hub text sums active regions, names the battle map for a TDM group, distinguishes confirmed
zero from partial counts, omits the line when no region reported, and ignores stale or invalid samples; seen
from a land, the gateway has no Join link, no trail and refuses admin sends. No
client joins: the login forward, the relay route and the link are not driven.
The optional chooser exercises an exact extra-slot owner lookup with no claim,
confirmed new-slot destination, stale and travelling refusals, and a parked
verdict that returns no direct route or wake from the lookup itself.

The same probe runs production agent startup with a real late-join turf.
Missing or unreadable settings, standalone and grouped fresh worlds, and a
direct spawn request for the configured persistent agent all leave the map
empty. The fixture constructs a legacy body separately. Startup and the
character-list route leave its owner, name and item in place without granting
control or claiming a home. Death leaves the managed identity waiting for
normal character setup. Authenticated Join and actual save load are outside
this fixture. The dedicated worker checks use the production binding parser
and custody check with a staged restored body. They exercise an exact linked
account slot, the configured world group, a read-only regional result, stale
custody, travel, a conflicting body, and death. The probe constructs no
authenticated client and supplies only the fixture ledger's answers.

The travel case stages consent in the fixture, then calls the game's region
gate departure code with a refused and an accepted escrow response. Refusal
keeps the body, belongings and queue in place. An accepted response removes
the body and ends the grant and queued work immediately. The same closed
world switches to the destination role and replays the journal entry with the
production transfer and arrival code. Replaying it twice leaves one body
waiting for the exact slot with its name, skill, learned research and carried
item intact and no worker grant. Actual network handoff and authenticated
destination claim still require Dream Seeker.

The managed-session cases use the existing authenticated action handler with
fixture worker credentials. They check the read-only route, group and slot
scoping, restoration registration, ordinary character action and recipe
admission, stale custody and fenced handles. The closed world stages the saved
body and coordinator snapshots for these continuation cases.

Pass `--first-join` with a fresh evidence directory to use the separate closed
Gaia fixture. The real action handler validates setup at Gateway, sends the
ordinary claim for the enrolled slot from Gaia, and waits for the fixture
coordinator's custody reply. It runs the normal body, role and outdoor start
code and the production disk saver and loader. The runner also opens the saved
files in a second DreamDaemon with a fresh session registry. It verifies that
the existing body waits for custody and that first Join cannot replace it.
Separate cold processes exercise the source death record before and after a
save and after ordinary resuscitation, using the fixture's completed
generations. The source-region identity is fixture input for those save tests.
The runner submits the exact native cold-load request to a real loopback
Transfer Storage agent and checks the passive record on `/accounts`.
It also revives the restored source body during the directory lookup and
verifies that this load carries no death observation for the revived life.
The source store reserves the exact native death in a separate case and
supplies its real revival refusal to a cold DreamDaemon. The restored corpse
stays dead through ordinary revival, rejuvenation and direct status change.
Actual regional arrival and bedless home release run in the travel fixture.

Pass `--managed-travel` with a fresh evidence directory for a native round
trip. Two separate closed DreamDaemon processes start on small land fixtures
using the authored North and South America land edges. A file relay carries
the game's bridge requests to isolated loopback Transfer Storage agents.
Their SQLite journals and coordinator decide escrow, import and each
region's home snapshot.
Peer readiness is fixture input. The authenticated worker walks outward in
each direction, and the same slot resumes only after the local store reports
clear custody. The fixture checks that arrivals preserve carried belongings,
learned research and skills, that replay leaves one body, and that source
handles cannot drive the returned character.

Pass `--managed-away-reentry` to isolate re-entry after a death in the other
land. It runs as a companion to `--managed-travel` in CI. The watcher follows
the real loopback directory, stops at death, and resumes the new life only
after explicit Join. The fixture supplies an existing assigned bed and tests
the ordinary cooldown, one new life at the bed, old-grant rejection, and
refusal when the bed or body cannot be confirmed. A second verified death
without an assigned bed exercises the ordinary route back to the start land.
The fixture confirms that Join still refuses a worker death assertion, a
spent receipt, and a valid receipt belonging to a sibling slot. It also
checks refusal after the source remains are removed. The bedless death is
the fixture's only release of home custody. The typed release links the
same death record that the ordinary source save keeps on the corpse. Old grants cannot act or
observe, and the bed re-entry control starts the new life with fresh memory.
The empty start land saves and starts a new DreamDaemon against the same
authoritative Transfer Storage. Both the old receipt and plain Join still
refuse to create a replacement after that restart.

Separate closed processes then restore the committed source corpse and
exercise the ordinary destination Join. The first destination exits before
saving. The second retries the same life and commits its save while the fixture
interrupts the transfer agent's receipt report. A final load confirms the
actual saved body, resumes the same successor and refuses replay. The cold
source also refuses revival of the old life.

The same command runs a second pair of native worlds through the ordinary
travel, death, and Join entry points with both processes still running.
The exact unsaved death cannot authorize Join, and ordinary resuscitation
wins before commitment. The fixture interrupts the second death's first
publication after the ordinary save acknowledgment. The next ordinary save
publishes the eligible corpse. It repeats the proof request, verifies one
successor through ordinary destination Join and save, and checks that the
running source refuses revival after the reservation.

Pass `--managed-sea` for the Gaia to Atlantic round trip. It uses ordinary helm
clicks and the existing transfer agents, journals and coordinator in two
closed game processes. A fixture denial at the normal escrow boundary verifies
that the same character can still use the helm. The production watcher then
follows the authoritative home through a fixture transport and launches a
deterministic worker substitute on the configured game port in each land.
The fixture verifies the landfall rest and advances its elapsed time before
the return trip. The hold, hull rebuild, slot resume and inventory all run
through game code. The normal memory loader keeps local observations separate
and restores Gaia's memory on return. The first-Join and death fixtures use
the same loader to check a cold restart, isolated worker, realm and slot
identities, and a fresh store for a new life.

The gateway's lobby is the cartographer's room (`region_gateway_room.dm`).
When the active character has a saved portrait, the wall frame and its
close-up show that portrait to its owner only, using the same frame in both
lobby sizes. Otherwise they show Gaia's volcano. The World Overview highlights
the active character's last saved continent; it uses Gaia for new characters
without a sheet, guests, public view-only sessions, and locations not on the
continent map. Neither feature queries the travel directory or wakes a world.

The probe checks real icon pixels, the empty-art fallback, and the map's
saved-id, legacy-name, and Gaia fallback rules. It does not join the room with
a client. To check the visual integration in Dream Seeker, log in to the
Gateway as a guest and then as an account with a saved bed portrait. Resize
between 15x15 and 21x15; the picture and its click target should stay in the
same frame. Open the painting and World Overview in both sessions, and
confirm the two viewers don't see each other's portrait or continent.

Run the offline route and owner-source contracts separately with
`python3 -B -m unittest discover -s tests/region_gateway -p 'test_*.py'`.
Host-side behaviour (never sleeps, restarts instead of a standby handover,
`add-gateway`, `set-gate` waiting for it) is in `tests/gaia_host/test_gateway.py`.
