# Agent control

Agent control lets LLMs, scripts and other agents observe and run a Civ13
server over world/Topic: read status and players, read and edit variables, call
procs and admin verbs, message players, and play characters. It is off unless
the host creates `config/agent-control.txt`.

Code: `code/modules/agent_control/`. Client, MCP server and Ollama autopilot:
`tools/agent-control/`. Tests: `tests/agent_control/`.

Observation authority, stale visual memory, replay format and navigation limits:
[observation contract](agent-observation-contract.md). The autopilot's
[guarded action contract](agent-action-contract.md) covers correlation, completion,
cancellation and operator pause.

## Security model

- **Off by default.** Without `config/agent-control.txt` (git-ignored) or with
  no `agent` line, every request gets `{"ok": false, "error": "disabled"}`.
  See `config/agent-control.example.txt`. The file is re-read when it changes,
  so adding or removing an agent needs no restart.
- **Authentication.** Each request names an agent and carries its token
  (32-128 URL-safe characters). Tokens are compared without early exit and never
  logged. The request is routed in `/world/Topic` before the generic Topic log,
  so its query string is not written to the diary either.
- **Network.** Only `127.0.0.1` is accepted unless the file adds
  `allow_address` lines. Topic traffic is plain text, so use an SSH tunnel
  rather than exposing the port. Five failed authentications from an address
  lock it out for ten minutes. Each agent is limited to 30 requests a second.
- **Scopes.** An agent gets only the scopes listed on its line:

  | Scope | Actions |
  | --- | --- |
  | `observe` | `discover`, `status`, `players`, `inspect`, `look`, `find`, `logs`, `job`, `save_record` ([save record](snapshot-custody.md)), `processes`, `panel_view` |
  | `vars_read` | `get_vars`, `extract`, `extract_read` ([memory extraction](memory-extraction.md)) |
  | `vars_write` | `set_var` |
  | `call_proc` | `call_proc` |
  | `admin_verbs` | `list_verbs`, `call_verb` (further limited by the agent's rights) |
  | `message` | `announce`, `admin_pm`, `narrate`, `asay` |
  | `moderation` | `kick` |
  | `server` | `start_round`, `restart` |
  | `spawn` | `spawn_atom`, `delete_atom` |
  | `characters` | `character_spawn`, `character_list`, `character_observe`, `character_act`, `character_queue`, `character_route`, `gear_sheet`, `character_release` |
  | `visits` | `visit_status`, `visit_order`, `visit_start` |
  | `ooc` | the `ooc` character action (with `characters`) |
  | `bug_report` | the `bug_report` character action (with `characters`) |
  | `discord_bridge` | `orders_list`, `orders_post`, `orders_cancel`, `mail_list`, `mail_send`, `plans_list`, `plans_answer`, `ai_slots`, `ai_request`, `ai_result`, `discord_view` (see Discord bridge) |
  | `discord_watch` | `discord_watch` (see Discord Activity) |
  | `discord_plan` | `discord_plan` (see Discord Activity) |
  | `discord_play` | `discord_play` (see Discord Activity) |
  | `hotel` | `hotel_read`, `hotel_do` (Hotel Delphine's page, [hotel.md](hotel.md)) |
  | `*` | everything |

- **Audit.** Every mutating action is written to the admin log as
  `AGENT <name>: ...` (with old and new values for `set_var`, and arguments for
  procs and verbs; `AGENT <name> (<actor>): ...` when the request names who it
  acts for, see Protocol) and shown to online admins, except announcements and
  individual character steps. Reads and character movement go to the game
  log. Agents can read the admin log back with `logs`; `logs` with `kind` `food`
  returns recent food toxin swallows (source item, amounts and recorded cause),
  and `kind` `radio` returns the last lines relayed to and from other regions
  through long-range radio relays (speaker key, region and relay).
- **Protected state.** Agent control's own objects (the controller, agent
  identities, proxies and their admin holders, jobs) cannot be read, edited or
  have procs called on them, and `get_vars`, `extract` and `set_var` never touch the globals
  `agent_control` and `agent_characters` or any `token`, `address`,
  `computer_id` or `lastKnownIP` variable, whatever scopes an agent holds.
- **Secrets.** Text and lists under a name that says they are a secret (a
  token, password, webhook, API key or service key, such as `webhook_key`)
  answer `{"protected": true}` in `get_vars` and `extract`, also as list
  entries, and `set_var` refuses them. `call_proc` is not limited this way.
- **Long variable lists.** `get_vars` without `names` can be too large for one
  answer, as it is for `global`. `offset` and `limit` (500 at most) read it in
  pages; each answers `total` and `next_offset`, which is null on the last one.
- **Process costs.** `processes` lists what each background process cost in the
  last full minute, dearest first. `tick_percent` is its share of every tick,
  `average` and `highest` are percent of a tick per run. Runs that slept are
  counted in `slept` and not in the cost. Admins see the same figures in See
  Processes.
- **Guards kept.** `set_var` refuses `VVlocked` variables plus `type`,
  `parent_type`, `vars`, `ckey`, `key`, `computer_id` and `lastKnownIP`.
  `kick` refuses admins. `delete_atom` refuses mobs with a connected player.
  `restart` needs `confirm: true` and is refused during saves and recovery;
  `world.Reboot` keeps its own persistence guards.

`call_proc`, `call_verb` and `set_var` are as powerful as the matching admin
tools (Advanced ProcCall and View Variables). Grant them only to agents you
would trust with host rights.

`players` lists each connected player's ckey, mob, stat, health and area. An
ill human also gets `illness`: `type`, `severe`, `stage` (`mild`, `early`,
`worsening` or `critical`), `progression`, `course` (treatment out of 180),
`treated` and `resistance` (0-100). Admins see the same list in game with
**Special > Check Illnesses**.

On maps with personal research knowledge (persistent worlds), each human also
gets `research`: `known` (research node ids the character has learned),
`studying` (node id to percent read, for chapters or manuals they stopped
part-way through) and `exempt` (agent characters craft without books, except an
agent's own lasting character, which learns as a player does). Admins
see this in game with **Special > Check Research Knowledge** (everyone, plus
who knows each node, including sleeping offline characters) and right-click
**Show Research Knowledge** on one character.

## Host operator agent

Every region of a shard group (scripts/shard-group) gets an `operator` agent
with every scope and Host rights, so the host's own tools and LLM sessions on
that machine can observe any region and run any admin verb there, such as
Debug > Reload Lists (`reload_admins`), without a player client. `setup`, `update` and
`config-apply` keep the line in each region's `config/agent-control.txt` and
leave every other agent line (Ada, overlays) as it was. The token is shared by
the group and lives only in `<root>/operator-token.txt`, never in an overlay
or the repository. Requests are still loopback only. A world re-reads the file
when it changes, so `config-apply` turns it on without a restart. Set
`"operator_agent": false` in the group file to leave it out.

The same commands also write a `panel` agent for the launcher's phone panel
operator page: its own token in `<root>/panel-token.txt`, the scopes `observe`,
`vars_read`, `vars_write` and `admin_verbs`, and Admin rights. It can read
players, objects and variables, set one variable and run admin verbs; it can
never call procs, spawn, delete, kick, message or restart. The launcher asks
the world on the phone's behalf, so the phone never sees the token, and it
limits verbs further to a list set on the desktop. Each request names the
phone in `actor`. Set `"panel_agent": false` in the group file to leave it out.

On the host, point the client at a region instead of naming an agent:

```
CIV13_GROUP=D:/Civ13Regions/earth.json CIV13_REGION=southamerica \
  python tools/agent-control/civ13_agent.py call call_verb '{"verb": "reload_admins"}'
```

### Moving a player between regions

`tools/agent-control/region_move.py` moves one player's character to another
region of the group for an admin, keeping what they have. It works through
both regions' operator agents:

```
py -3 tools/agent-control/region_move.py --group D:/Civ13Regions/earth.json \
    --from northamerica --to gaia --ckey somebody --at 87,290,2 --apply
```

Without `--apply` it only takes the snapshot and lists what the source would
hold back. With it, it runs these steps:

1. **Snapshot.** Before anything moves, it writes a JSON snapshot to
   `data/transfer-snapshots/` (runtime data, never committed). The snapshot
   holds every item with what is inside it, knowledge, skills, languages,
   faction, food and water.
2. **Hold back.** Anything the source refuses to send (`region_travel_items`)
   goes into a crate at the player's feet. Nothing is deleted.
3. **Depart.** A hidden temporary gate at their feet runs the normal departure
   and is then deleted. A failed departure leaves the player where they stood.
4. **Arrive.** It waits for them on the destination; the player logs in there.
   With `--at x,y,z` they are placed on that tile.
5. **Rebuild.** The held items are remade in a crate beside them, with
   materials, names, stack amounts, reagents, contents, attached accessories
   and a boot's knife. The rebuilt crate is read back and compared with the
   snapshot. The source crate is deleted only when nothing is missing or extra.
6. **Restore.** This only adds: missing languages, recipe knowledge, role
   verbs, and food and water as they were. A faction is reported, never
   forced; the destination rejoins a traveller only where the faction or its
   colony lives.

Notes:

- **Pockets and ID.** Taking off a refused uniform drops its pockets and ID;
  those are picked up into the crate too.
- **A long departure.** One still running after five minutes is left alone
  (the gate stays) rather than cut short.
- **Resuming.** A run that stops after the departure, for example because the
  player has not logged in yet, writes `<snapshot>.state.json`. Run the same
  command with `--resume <that file>` to continue.
- **What is rebuilt.** Items are rebuilt by type, name, material, stack amount,
  reagents and contents. Wear, quality, written text and tool parts are not
  carried, and a mismatch keeps the source crate for an admin.
- **Reported, not written.** Skills and partial language scores are keyed
  lists, which the agent cannot write. A knowledge list longer than the
  agent's list cap (64) is never written back.
- **One at a time.** Move one player at a time, never in a retry loop. A busy
  trail ("The trail is busy") clears in about fifteen seconds.

This tool is for regions on a build older than #5557. Once both regions run
master, the in-game **Admin > Send Player to Region** verb (#5566) sends
everything natively and checks the arrival one to one.

## Protocol

Send a Topic request to the world port:

```text
?agent_control=1&agent=<name>&token=<token>&action=<action>&args=<url-encoded JSON object>&request_id=<optional, up to 64 chars>&actor=<optional>
```

`actor` names the person or device a client acts for, such as a paired phone.
The world keeps letters, digits, spaces and `- _ . '`, cuts it to 40
characters and adds it to that request's admin and game log lines. It grants
nothing and is never read from `args`. `civ13_agent.AgentClient(..., actor=...)`
sends it.

The reply is JSON: `{"ok": true, "action": ..., "result": ...}` or
`{"ok": false, "error": "<code>", "detail": "..."}`. Error codes include
`disabled`, `address_not_allowed`, `locked_out`, `unauthorized`,
`rate_limited`, `unknown_action`, `forbidden`, `invalid_args`, `bad_target`,
`not_found`, `locked_var`, `cooldown`, `runtime_error` and
`response_too_large` (replies are capped at 60 000 bytes; narrow the request).

### Targets and values

A `target` is `world`, `global`, `global:<var>` (for example `global:ticker`
or `global:map`), a ref such as `[0x2000017]`, `ckey:<ckey>` (that player's
mob), `client:<ckey>` or `turf:x,y,z`.

Values sent as arguments or new variable values are JSON scalars or one of
`{"ref": "[0x...]"}`, `{"type": "/obj/item"}`, `{"ckey": "name"}`,
`{"turf": [x, y, z]}`, `{"text": "..."}` and `{"list": [...]}`. Returned objects
look like `{"ref", "type", "name", "x", "y", "z"}`; lists report `list_len`
and at most 64 entries, two levels deep.

### Procs and admin verbs

`call_proc` and `call_verb` run with `usr` set to a hidden proxy mob for the
agent. `check_rights` grants that mob exactly the rights on the agent's line,
so verbs behave as they would for an admin with those rights. A call that
finishes at once returns its result; one that sleeps returns `{"job": id,
"done": false}`, and `job` fetches the result later. Text a verb sends to
`usr` comes back in `output`.

Verbs that ask questions with `input()` or `alert()` get no answer and usually
stop; pass arguments where the verb declares them, or use `set_var` and
`call_proc`. Verbs that read `usr.client` fail with a `runtime_error` naming the
file and line. `list_verbs` lists what the agent's rights allow.

## Characters

Agents can play characters through ordinary mob actions, so normal range,
cooldown, combat and crafting rules apply.

- **Verbs and throwing.** `verb` runs what a player reaches through the
  right-click menu, verb panels or command bar: `name` is a verb from the
  observation's `self.verbs` (the character's own, such as Rest, Sleep, Give or
  Point To; emotes are left out of the list but still work), `self.item_verbs`
  (held and worn items, listed and accepted as `item: verb`) or a nearby
  row's `verbs` (things on a tile next to the character, with `target`).
  `onto` is the verb's argument when it takes someone or something, and `text`
  when it takes words. Out-of-character, admin and preference verbs, and verbs
  that end the character (Succumb, Ghost), are never offered. `throw` throws the
  held item at `target`. Both run only from `character_queue`. Wound rows
  (`self.wounds` and nearby people's `wounds`) name the limb by its
  zone-selector name (`l_arm`), so `click` with that `zone` aims at it.
  `pressed` names the hand (`left` or `right`) that the hurt person holds on
  the wound themselves: grab intent, an empty active hand and a click on
  oneself with the `zone` press on it, which slows the bleeding for as long as
  that hand stays empty. `salved` tells that herbs or ointment are on it, `open`
  that a wound on the limb is too deep to close until it is bandaged, and
  `bandaged` that every wound on it which has not closed is. A bandage goes on the
  deepest of a limb's wounds first, for players too.

- **Host characters without a ckey.** `character_spawn` creates a mob (default
  `/mob/living/human`) owned by that agent, up to `max_characters` (default 4).
  Humans still get their usual map identity; a `name` is applied after it.
  `origin` (an id or name of one of the land's peoples, see `docs/origins.md`)
  picks that identity; without it the character belongs to the people of its
  birthplace. The state lists `origin` and `languages` with scores.
  With `job` (a late-join title on the current map, such as `Nomad`), the
  character joins like a late joiner instead: that job's clothes, kit, name
  and spawn point through the normal `EquipRank` path; `stay: true` keeps the
  kit but starts the character at `target`. An unknown job is
  refused with the list of open ones. Spawned characters get a mind (key
  `agent_<name>`, never active) so job notes have somewhere to go.
- **Persistent character startup.** The legacy `autospawn <agent> <name> [goal]`
  setting now marks the identity as requiring ordinary player setup and
  explicit control. Startup leaves the world empty when the agent has no
  eligible character, including after death and on standalone worlds. It
  leaves legacy agent-only saves with their existing owner. The direct
  `character_spawn` action remains available to separately configured
  synthetic agents.
- **New life.** `character_spawn` with `start: true` (and no `target`) starts the
  agent's own lasting character the way a new Nomad starts: on ground the map
  picks, after the land's respawn delay, at an own home bed when there is one,
  and with the knowledge a player would keep after death. The body is saved under
  the agent's account, so it is still there after a restart. An agent has one such
  life at a time: when its character is alive in this land, the same call returns
  that one. It fails with `respawn_delay`, `not_ready` or `no_start` when a life
  cannot start now. See [Autonomous characters](#autonomous).
- **Player handover.** With `allow_handover` in the config, players get a
  **Toggle AI Control** verb (OOC). A player needs a current link recorded by
  **Verify Discord** and must confirm handover for that character. An agent
  with the `characters` scope can then drive it until the player acts,
  reconnects or toggles control, or the agent releases it. Gameplay input
  reclaims control before it is processed. A changed or unavailable link
  ends the grant, and reclaim stays available during an outage.
- **Dedicated worker for a signed-in player.** In a grouped Persistence world, a host can
  designate a worker for a single ordinary character slot with
  `player_binding <worker> <world-group> <BYOND ckey> <slot>`. The ckey is
  the durable linked BYOND account and the slot is 1–4. For example,
  `player_binding guideworker examplegroup exampleguide 2` is a sample
  binding. Configure the same binding on the group's playable regions. Use
  the usual Gateway and Join to create or continue that character, then use
  **Toggle AI Control** to consent to the named worker. The character must be
  alive, connected, the sole saved body for that slot on this land, and at
  its current directory home with clear custody. The worker can use
  `autopilot.py --watch` to pick up the consent. Take back control with the
  same verb. A disconnect, transfer, death, conflict, expired directory
  snapshot, or loss of the binding ends control. Continue the correct
  character normally and consent again when eligible.

  Confirmed departure cancels queued work from the departing session. The
  destination restores the character through the ordinary arrival and claim
  flow, with no worker grant carried in escrow. `autopilot.py --watch` discovers
  these grants after the signed-in player has continued the slot and consented.

  The binding authorizes no setup, empty-slot claim, or respawn. Only the
  configured worker can drive the dedicated handover, and a managed worker
  cannot drive general handovers or spawn synthetic bodies. Research and
  crafting use ordinary player prerequisites and costs on every player
  handover.

- **Dedicated managed session.** A grouped Persistence host can enroll a
  separate identity with `managed_session <worker> <world-group> <dedicated-id>
  <slot>`. Use a worker with only the `managed_character` scope and no admin
  rights. The dedicated ID is 1–24 lowercase letters and digits. Its reserved
  save owner is separate from BYOND accounts, Discord links, and legacy
  synthetic characters. Enrollment is scoped to one slot in one group.
  `character_session` checks the roster route on Gateway. On the authoritative
  home, `{"resume":true}` can continue a single settled, living saved body
  when custody and world recovery are current. Each grant has a short expiry
  and a fresh handle. `autopilot.py --watch --managed-session` renews it on
  the configured region before starting ordinary character actions. Releasing
  a session leaves the body and save in place.

  For a new slot, send `character_join` with a `setup` object containing a name
  and optional gender, age, blood type, and trait choices. Follow the ordinary
  Gateway route and submit the setup in the configured start land. Retry a
  `home_claim_pending` reply while the normal home claim is processed. Once
  Join returns `created`, use `character_session` to continue. Managed first
  Join uses the normal Nomad role and independent outdoor start. The normal
  appearance policy still supplies birthplace looks for an unlinked identity.

  A home that already exists requires Continue. If an interrupted first Join
  leaves a home with no saved body, the worker waits with that home intact.
  When the ordinary death of this slot is recorded on its saved body in its
  current home, `character_session` reports `ordinary_reentry_required` with a
  `reenter` receipt and the remaining delay in `wait_ds` if custody is clear.
  After the delay, send that receipt with new setup choices in
  `character_join` via the same Gateway route. Normal Join availability,
  the current home, and the exact dead life are checked again at admission.
  Continue afterwards to obtain a fresh grant for the same slot. The watcher
  stops driving at death and leaves re-entry to an explicit Join. Outside the
  start land this supports the ordinary home that stayed local because of an
  assigned bed. The bed must still qualify as a normal start bed at Join.
  Without a bed, the ordinary route returns to the start land. Managed Join
  holds there. The directory uses the same `release` request for an ordinary
  death and for a human character whose away-land save is missing. After
  processing it, the directory exposes the new home and custody status. The
  human Join cooldown is tracked by the game client and its local server.
  A release can persist across storage restart without any corresponding
  world save or replay effect. Re-entry also waits when the local save is
  absent or ambiguous.

  A managed character on foot can use ordinary outward movement at a mapped
  land edge when the destination is awake. The transfer store confirms the
  exact slot's source custody before escrow. Successful departure ends the
  source handle and queued work. Continue on the destination using its
  `character_session` action after its own directory confirms custody; the
  ordinary arrival supplies the body, research, skills and carried items.
  At an authorized helm, a managed character sailing alone can choose
  **Sail over the horizon** on a seaworthy hull. The ordinary authored sea
  edge supplies the destination, which must be awake. A refused crossing
  releases the ship and the character together so the helm can be used again.

  To follow automatically from the host, run
  `autopilot.py --watch --managed-session --managed-group /path/to/group.json`
  with the dedicated worker credentials and an initial configured game port
  on `127.0.0.1`. The watcher pins the enrolled slot and follows only a
  coordinator-confirmed region ID mapped to a game port in that host file.
  The destination must have the corresponding worker enrollment. The watcher
  rejects a different slot before attempting resume, and starts the next
  character process on the verified port.

  The ordinary driver loads and saves memory for this enrolled worker, world
  group, slot and life. Each region has its own file at the configured host
  endpoint. Travel preserves the life identity, and returning restores the
  earlier regional observations. A new life in the same slot starts with
  fresh memory.

#### Bedless return and source death evidence

On a bedless death away from the start land, an unambiguous dedicated
character with an established life identity records the slot, prior life,
death ID, source group and region, and ordinary cooldown on the corpse.
The record belongs to the corpse's completed world-save generation. A load
retains it only for the matching dead body in the same source group and land.
If the body is missing, there is no record to load. Ordinary revival clears
it on that same life and the next completed save supersedes the dead snapshot.

The running source can publish the serialized record through the existing
authenticated `/save` after the ordinary save is acknowledged. The transfer
agent accepts only the acknowledged generation and sequence. A completed
`/load` can supply the restored record if publication was interrupted.
Both paths recheck the exact corpse, owner and life after looking
up the directory. The source agent exposes the proof on its host-only
`/accounts` feed while the generation and directory view remain current and
the slot has clear custody in the start land. A typed release records the
exact dead life with the coordinator when the ordinary home move is decided.
Untyped releases use the ordinary directory routing.

Before reviving that managed source life, the world records its decision with
the same host's transfer agent. The source store serializes revival against
reservation of the exact committed death in one transaction. A revival veto
survives a lost reply or a crash that restores the former corpse. A
reservation requires the exact saved generation, ledger sequence, directory
epoch and revision, owner slot, life, death ID and elapsed cooldown. Repeating
the same reservation returns the same destination and successor life, even
after the source agent restarts. The game uses the host-only revival operation.

The worker can request ordinary Nomad Join with the currently offered death
receipt. The coordinator persists its intent before asking the source to
reserve and reuses that intent if the reply is lost. It publishes the
successor only to the authoritative start region's enrolled store. The
destination pins that life before construction. A world restart on the same
save can retry it. If a newer save is missing the body receipt, the slot
waits for reconciliation.

The ordinary serializer records the receipt only when it writes the claim,
owner and successor life on the same body. The committed save or its later
load acknowledges that receipt. The managed session can resume the body once
the destination confirms it. An already consumed receipt cannot start another
life. Assigned-bed re-entry uses the local path.

`character_observe` returns the character's state (health, hands, intent,
nutrition, water, worn and carried items, and `craftable` recipes when the
active hand holds a material stack), the nearest tile of each kind of terrain
(`terrain`, clickable as `turf:x,y,z`), the four neighbouring turfs, the visible
objects with `dx`/`dy` offsets and refs, nearest first,
and the messages the character saw or
heard (after normal language scrambling) since the `since` id.

One look names everything that lives, up to 96 things that stand or grow and up to 96
loose ones, so that no heap of stone or logs hides a machine or a wolf behind it. Of the
piles of one stuff on one tile the first three get a row, and the third counts the rest as
`more` (`piles` and `amount`). `here.unlisted` says how many loose things were left out, and
`here.unlisted_standing` how many standing ones: always the furthest. What lies within arm's reach
is named however much there is. A reply that would still be too long to send loses its furthest
rows, but no animal and no person, and counts them there too; `here.unlisted_near` says how many
of them lay within arm's reach. So a thing that is not named beside the character is not there,
unless that count says otherwise.
Trees and plants add `branches`, the branches harm intent can break off now, and
`climbable` when the Climb Tree verb goes up them; fallen branches add `branch` as
`leafy` or `cleared`; loose items that can be picked up add `item`, and `size`, the room
they take in a bag. A living animal adds `kept`: 1 when it may be somebody's (tamed, fed towards
taming, ridden, led or named, or a chicken, turkey or camel the land did not bring forth itself), 0
for a wild one. Ada's scripts hunt only wild ones. The verbs `Remember This` and `Pick up`, which
nearly everything has, are not listed.

`character_act` takes `do`: `move` and `face` (`dir`), `say` and `emote`
(`text`), `wake` (the Wake Up verb for a character in deep sleep, `asleep` in
its state; it wakes after 30 seconds), `click` (`target` ref the character can see, optional `modifier`;
with `"alive": true` it is skipped once that animal or person is dead, since a blow with a blade at a dead
animal butchers it, which takes seconds in the middle of a fight; with `modifier` `ctrl` the character
takes hold of a loose thing right beside it and drags it one tile behind, until the verb `Stop Pulling`;
what stands by its own weight, such as an anvil, comes loose with grab intent and an empty hand),
`use` (the held item), `craft` (`recipe` from the held stack, optional
`amount`, never more than the recipe makes at once, which is one for most),
`equip` (the held item, as the quick-equip key does; `no_slot`
when nothing can take it), `take` (`item`: the name or type path of a stowed or
worn item, or the `ref` of a worn one, into the empty active hand; a type path
gives the biggest of several piles), `examine`
(`target`), `drop`, `swap_hand`, `intent` (`help`, `disarm`, `grab`, `harm`)
and `resist`. Crafting goes through the stack's own recipe handler, so costs,
tools and research gates apply. Click, use and craft can start timed work; a
direct call returns at once and the work continues in the game, while a queued
step waits for it. Actions run with `usr` set to the character.
`ooc` (`text`, needs the `ooc` scope too) says one line in OOC chat as
"<character name> (AI)": every player with OOC on sees it, it goes to Discord
like a player's line, and in a region group to the other regions. It fails with
`ooc_closed` while OOC is muted. The autopilot never uses it; send it by hand, for
example `python tools/agent-control/civ13_agent.py call character_act
'{"character": "<ref>", "do": "ooc", "text": "OOC test from Ada"}'`.
`bug_report` (`title` up to 80 characters and `what` up to 2000, both
required; `steps` and `expected` optional; needs the `bug_report` scope too)
files an in-game bug report as "<character name> (AI)", with the character's
round details and location, exactly like a player's Help > Report bug. It waits
in Admin > Bug Reports for an admin to approve or reject; nothing reaches GitHub
without that. The same limits apply (3 waiting per agent, 5 minutes apart, 50 in
all) and a refused report fails with `bug_report_refused` and the reason. The
autopilot never uses it; send it by hand, for example
`python tools/agent-control/civ13_agent.py call character_act '{"character":
"<ref>", "do": "bug_report", "title": "Test report from Ada", "what": "Testing
the bug report queue."}'`.

A direct `character_act` that is still cooling down fails with `cooldown` and
the ticks to wait. Cooldowns are the character's movement delay, the mob's own
click cooldowns (`next_move`, `next_click`) and one second between `say`,
`emote`, `ooc` or `bug_report`. While timed work goes on (`self.busy`) every
action that would end it fails the same way. A direct `move` with `break_off`
ends it on purpose, as walking off does for a player. The autopilot does that
when something hurts the character during long work, such as sifting for stone.

`character_queue` takes a plan of up to 32 `actions` (64 pending per
character), each shaped like `character_act` arguments, plus
`{"do": "wait", "ticks": 1-600}`. Every step is validated before any is queued.
The server runs them in order, waiting out each cooldown, at most one step per
tick, so one request replaces many polled ones and the request rate limit is
not spent on retries. A failed step skips the rest unless `stop_on_failure` is
false. `clear: true` cancels pending steps. `character_observe` reports the
queue as `pending`, `running` and `results` with ids above `queue_since`.
A step may take `repeat` (1-30): it runs that many times, each when its
cooldown allows, and is recorded once as `done xN`. `until` stops the repeats
early when a new message contains `message`, the active hand holds an item whose
name contains `holding`, or the held stack reaches `amount`. A blocked move or a
failure ends the repeats. Any step with a `target` may carry `expect_name`: the
step fails with `target_changed` when that ref now names something else.
Queued steps are logged like direct ones; releasing a character, or removing
its agent from the config, stops its queue. Movement waits for the mob's
movement delay and is logged to the game log; other character actions reach
the admin log.
Controlled characters are not treated as SSD.

### Walk to

`walk_to` (queue only) walks the quickest route to `target`, or to `x`,`y` on
the character's level, up to 32 tiles away: the route a player gets with
Ctrl+click (`code/modules/1713/click_route.dm`). The planner weighs each step by
what Check Movement says it costs (pace, snow, mud, flood, wading and hills),
goes round walls, locked doors, deep water, lava, open air and fire (a burning
campfire included), never cuts a corner, and ends next to a goal that cannot be
stood on. The shallows of a jungle river count some three seconds more a tile, for
piranhas bite whoever wades there, so the way leads round them or over a bridge
where one is near. For bare feet a tile with a sharp shard on it counts four seconds
more, since it cuts and trips whoever treads on it. The queue takes one step per movement delay through the same rules as
`move`, and plans again (at most three times) when a step is blocked. The step's receipt is `arrived`, or
`stopped: <reason>` such as `stopped: you are hurt`, `stopped: the wolf is
close` (a hostile animal that came within 5 tiles) or `stopped: there is no way
to get there`; a stopped route fails the step, so `stop_on_failure` applies.
With `"flee": true` the walk goes on when the character is bitten or another
beast comes near, as it does for a player who holds the movement key; every
walk goes round hunting beasts in sight at more than 4 tiles where it can.
While it walks, `character_observe` `self.route` gives the `goal` and
`steps_left`; `self.route_last` keeps how the last route ended. For longer
trips, or across deep water, plan legs with `character_route` first.
With `"storey": n` it goes to that storey of the tile by stairs, ladders and dug steps
(0 is the ground, -1 the first storey under it); without it, to the ground.

### Off the ground

The storeys of a tile share it with the land. Whoever stands in a mine, a cellar or a loft
sees what a player there sees (`agent_storeys.dm`): `here.storey` says which one it is, and
`nearby` and `surroundings` list that storey alone, up to its walls or the earth. In the rock
a thing further off than two tiles is listed only where a light down there shows it.
`terrain`, `here.ground`, `forage` and `seeds` belong to the land and are left out.

- A flight of stairs or steps has `from_storey`, `to_storey` and the way it `faces`.
- A rock face has the name of what it holds, and `bedrock`, `rubble`, `soft`, `weeps` (water
  behind it), `hot` or `hisses` (gas) where the game shows that.
- A click reaches what is on the same storey only. Work with a shovel or a pickaxe held in the
  hand (`{"do": "use", "choose": "Cellar Steps"}`, `"Cut"`) digs down in the direction faced.

### Change lists, prompts and sounds

Every `character_observe` returns a `rev`. Passing it back as `since_rev`
makes `nearby` list only the rows that appeared or changed since that observe
(a row's position is compared in map coordinates, so walking does not mark
everything changed), with `nearby_removed` refs and a `nearby_unchanged`
count. When the baseline is gone (another observe ran in between) the full
list comes back without `changes_since`.

`brief` is for asking often while the character works, walks or drives. It
returns `self` with health, `busy` and the vehicle it drives (`driving`),
`here`, `surroundings`, the queue, and only the mobs, walls and fires of
`nearby`: a full observe also reads every item, recipe and verb, which costs
the server far more. A brief observe has no `rev`, so it leaves the baseline
alone.

Both kinds of reply end with `time`, the world's clock in tenths of a second. Wait
for timed work by it: a busy server runs slower than a real clock. `self.buckled` is
the bed, chair or saddle that holds the character, and the `resist` step leaves it.

<a id="prompts"></a>Game prompts reach agent characters through `WWinput` and through
`player_input`/`player_alert`, which gameplay code uses instead of raw `input()`
and `alert()` (amounts, names, text, colours and picks from a list). A player
sees the same prompt as before; an agent character answers it from its step's
`choose` (a number for amounts, the text itself, `#rrggbb` for colours, or the
option or button name, matched without case). A prompt the step did not
answer with `choose` is listed under `prompts` (after `prompt_since`, newest id
in `last_prompt`) with its text, the `choices` (or the input `kind`) and what
the character `took`, so the agent can repeat the step with `choose`.

<a id="sounds"></a>Sounds played within hearing range are listed under `sounds` (after
`sound_since`, newest id in `last_sound`) with the sound's name, `dx`/`dy` and
volume. Footsteps are left out unless `footsteps` is true. A deafened
character hears nothing.

<a id="movement"></a>`move` follows the rules a player's step follows in `/client/Move`
(`code/modules/agent_control/agent_movement.dm`): the grace-period wall, a level
being saved, nooses, crouching, being held while restrained, and being pinned
refuse it. While prone or lying the step is a crawl, which runs only from
`character_queue`. A wheelchair rolls. The step's cooldown is the movement mode's
delay (run, walk, sneak) plus ground (snow, mud, flood, the floor's own delay),
hills, drowsiness, a deployed sarissa, pulling and speed traits, and it costs
food, water, stamina and warmth the same way. A runner out of stamina drops to
walking. Riding a mount moves at the mount's pace. A step up in a tree climbs down first,
as a movement key does.

<a id="stance"></a>`stance` sets what players change with HUD buttons: `move` (`run`, `walk`,
`sneak`, `crawl`), `defense` (`dodge`, `parry`), `tactic` (`charge`, `aim`,
`rush`, `defend`), `combat` (the combat stance: `manual`, `measured`,
`aggressive`, `disarming`, `low`, `guarded`, `restrain`; any but `manual` makes attacks
pick their own body part), `secondary` (the middle-click attack: `kick`, `jump`,
`bite`), `face_lock` and `aim` (gun aim mode), any of them in one step; the
character's `stance` reports them. `equip` takes an optional `slot` (`back`,
`belt`, `head`, `suit`, `uniform`, `shoes`, `gloves`, `mask`, `eyes`,
`shoulder`, `id`, `l_ear`, `r_ear`, `l_store`, `r_store`), as
dragging the item onto that inventory slot does. A storage container next to
the character lists its `contents` (refs and names, as opening it shows), and
`click` reaches an item inside a container that is next to the character or
carried by it. `here` reports the tile's terrain `height` and `light` (0-1).
For a lasting character `here.ground` is a 9 by 9 grid of the heights around it,
rows from south to north, null for water and rock, so it can choose where to
build. `here.on_roof` says it stands on a rooftop, which only Climb Down leaves.
`self.up_tree` is the ref of the tree it sits in, out of reach of all animals but those that climb
(panthers, snakes and gorillas). Climb Down or any step takes it back to the ground.

<a id="windows"></a>Menu windows (research, trade posts, suppliers, faction and recruitment
desks, books and other HTML windows a player sees) are listed under `windows`
(shown or refreshed after `window_since`, newest id in `last_window`; the six
newest open windows are kept) with the window name, title, plain text and
numbered `links`. Game code opens them with `show_browse(target, html,
options)` instead of `target << browse(...)`, which keeps that copy for agent
characters. `topic` (`window` plus `link`, a number, or `label`; queue only)
presses one as the player's client would: the link's object gets its `Topic`
with the character as `usr`. Only links the character was shown can be
pressed, raw hrefs are never returned, and client, preference and admin routes
are refused with `unsupported`. `close_window` forgets a window.

The client takes `wait_s` (0-60) on `character_observe`: it polls twice a
second until there is a message after `since`, a queue result after
`queue_since`, a prompt after `prompt_since`, a sound after `sound_since` or a
nearby change after `since_rev`, and reports `waited_s`. The world never sleeps
inside a Topic reply.

### Seeing the view

`character_view` returns what a character sees within `radius` (1-7, default 7):
an appearance dump in the byond-devtools `ingame` format, with overlays,
underlays, colours, planes and the plane masters a player's HUD builds. Only
turfs in the character's view are listed, and things it cannot see are left
out. Icons from the source tree are named by path. Icons made at runtime (human
bodies, blended overlays) travel as base64 DMI bytes, up to 48 per view. A Topic
reply holds at most 64 KB, so the dump is built once and read in parts
(`view`, `part`, `parts`). The Python client and the MCP tool fetch every part.

With `BYOND_DEVTOOLS` set to a byond-devtools checkout (Node 22+), the
`civ13_character_view` MCP tool returns a PNG of the view next to a short
summary. `civ13_agent.py view <character> out.png [radius]` writes the PNG.
Without byond-devtools, the tool returns the dump, which byond-devtools'
`dump_render` MCP tool or `node src/cli.js ingame --root <Civ13> --dump view.json
--out view.png` can render. Filters, maptext and animation past the first frame
are not modelled.

- `frames` (2-8) and `interval_s` (0.2-10, default 1) take that many snapshots
  apart in time and return an animated PNG (the client waits between them; the
  world never sleeps in a reply). `civ13_agent.py view <character> out.png
  [radius] [frames] [interval_s]` does the same.
- When a player is in the body, the dump also carries the HUD: `client.screen`
  objects with their `screen_loc` and `client.view` (`hud` is 1). A body driven
  only through agent control has no client and so no HUD.
- The render report lists `undrawn`: things in view a player could click
  (`mouse_opacity` not 0) whose whole appearance put no pixel on the map. Each
  one breaks the rule that anything a player can interact with must be rendered,
  so treat it as a bug to look into.

### Right-click menus

`context_menu` (observe scope) works out on the server what right-clicking a
tile would list for a mob: `{"target": <mob>, "at": "turf:x,y,z"}`, where `at`
defaults to the mob's own tile. It returns `menu` (the tile and the things on it
the mob would see listed) and `left_out`, each row with a `why`: invisible to
them, takes no clicks, on another storey (the storey filter in
`multiz/storey_sight_filter.dm`, applied whether or not a client holds the
blanks), or blanked for their client (an override image with `mouse_opacity`
0). It works for players, ghosts and agent characters, so a headless world can
be checked. It models the game's rules, not the Dream Seeker menu itself.

### Clothes, armor and bags

What a character wears, and what a kind of garment does
(`code/modules/agent_control/agent_gear.dm`):

- `self.worn_slots` lists each worn thing by slot: `ref`, `type`, `name`,
  `condition`, what a look at it tells (`dirt` 0-100, `fleas`) and `accessories`,
  the things that hang from it. Each of those has its `ref`, the accessory `slot`
  it takes, and for a pouch, sheath, loop or harness its `contents` and how much
  still goes in (`room`, `places`).
- `self.dress` tells how the weather feels: `feel` is the word a player reads
  (bitter, freezing, cold, cool, mild, warm, hot), `degrees` is there only while a
  thermometer is carried. `skin` says how wet the character is, `suits` whether the
  clothes suit the weather, as the mood judges it, and `fleas` that it has them.
- An `items` row names in `in` the bag, pouch or harness the thing is in; one
  without `in` is in a hand or a pocket.
- `gear_sheet` (`types`: 1 to 64 type paths) tells what each kind does when worn:
  the `slots` it fits, by the names `equip` takes, its `size`, how much it slows
  (`slow`), what it holds (`holds`: `places`, `size`, `space`, `only`), the body
  parts it `covers` and `warms`, the coldest air in degrees C it still warms in
  (`warm_to`), `armor` (`melee`, `arrow`, `gun`), the percent of `wind`, `sun` and
  `rain` it keeps off, its `health`, whether rags and cloth mend it (`patched`),
  which accessories it `takes` (`takes_one`: only one of that slot), and the slot it
  hangs in itself (`hangs`). Kinds that cannot be worn are left out. It is the same
  for every garment of a kind, so ask once.

They are changed with a player's own actions:

- `equip` puts the held thing on, `take` takes a worn one off into the empty hand.
  What is in the pockets falls to the ground with the uniform.
- `click` a garment with an accessory in the hand to hang it on. The verb "Remove
  Accessory" on the garment takes it off, with its contents still in it; when
  several hang there, `choose` names the one.
- A held thing goes into a pouch, loop, sheath or harness that takes it before it
  goes into the bag.
- `use` with `alternate` tears a garment in the hand into rags. A click on a worn
  garment with rags or cloth in the hand patches it.

### Boats

Characters use the same boats players do (`code/modules/agent_control/agent_boats.dm`):
a raft (10 wood logs and 2 rope, crafted where the character stands,
research-gated like any recipe), and outrigger, sail and motor boats.

- `board` (`target`: a raft or boat within one tile) climbs on, as dragging
  yourself onto it does. The first one aboard drives; a boat with a rudder
  needs a free hand for it.
- While driving, `move` steers one tile at the vehicle's own speed: rafts are
  paddled, sail boats sail, and motor boats need fuel and a running engine
  (`use` the rudder once to start it; a second `use` puts it in gear and it
  then moves by itself, with `move` only turning it). A boat stops at land.
  A stalled boat fails with `no_propulsion` and says why.
- `disembark` gets off onto the boat's tile; the next `move` steps ashore.
- `drag` (`target` dragged `onto` another thing, both next to the character)
  is the mouse drag: a crate onto a boat's deck, an engine onto a frame, or
  the character's own ref onto a boat.
- Refuelling is a `click` on the boat holding a container of its fuel.
- `board`, `disembark` and `drag` are timed, so they run only from
  `character_queue`; a direct `character_act` is refused with `use_queue`.

`character_state` adds `vehicle` (name, role, seats, cargo and cargo space,
fuel and accepted fuels, engine, sails, `stalled` reason) and `can_steer`;
nearby boats carry the same details, and `surroundings` marks `deep_water`,
which is `blocked` for a walker without a lifejacket and open for a driver.

`here.deep_sides` lists the directions, corners included, that lead into deep
water: the four sides in `surroundings` do not show the corners, and a corner
step past a shoreline ends in the lake. While the character swims,
`here.swimming` gives the way to the nearest ground (`dx`, `dy`). `here.forage`
is set where a ground search can find food now, `here.seeds` names the seeds it
can find there, as the foraging panel lists them. A wild food plant shows
`ripe` when it is in season and not picked bare, a patch of wild herbs when it has a
sprig to pick, as examining it says. `here.season` is the season. The autopilot swims out before
any other need, gathers wild food before it hunts, attacks only living things
and lets an animal go when a fight costs it 40 health.

`character_route` (`x`, `y` or `target` on the character's level, at most 150
tiles away, optional `reach`) plans a route over dry and shallow ground first.
When only deep water connects the two, it plans across it, with as few
crossings as it can, and returns `needs_boat`, `legs` (`walk` and `boat` legs
as strings of `n`/`s`/`e`/`w` moves), the `launch` tile (last dry tile), the
`landing` tile, up to five free `boats` near the launch with a `board_from`
tile each, and the raft recipe. A shut door on the way opens when the character
walks into it; one that is barred or locked against them is no way through. The
route goes round a burning campfire, which singes whoever walks over it, and round
sharp shards for somebody barefoot, and up
onto the floor of a cart or lorry where no wall stands on it. Stairs and cellar steps
it crosses from the side only: walked onto the way they climb they lead to another
storey. A tile of a jungle
river counts as twelve of dry ground (other shallows as two), because of its piranhas. A
boat leg starts on the launch tile and includes the shallows on either side, so
a raft built there can take it.
`shun` takes the refs of living creatures to keep away from: the route stays 5
tiles off each of them when there is such a way, and as far off as the
character already is when they start closer. When the only way leads past one,
the route comes back with `past_shunned`.

### Cars, tanks, aircraft, turrets and drones

Modular vehicles are driven from a driver's seat
(`code/modules/agent_control/agent_vehicles.dm`). `drag` the character onto the
seat to sit in it; the steering wheel goes into the active hand.

- `drive` (`control`) presses a driver's seat HUD button: `gear_up` (starts the
  engine, then shifts up), `gear_down` (shifts down, stops, then turns the
  engine off), `forward`, `reverse`, `turn_left`, `turn_right`, and for
  aircraft `climb` and `descend`. A keyed vehicle needs its key carried.
  Climbing on the ground fails with the takeoff hint a player reads.
- `move` presses that arrow key, as `/client/verb/startmoving*` does: with the
  wheel in hand, east and west turn, and north and south pick forward or
  reverse while stopped. Held turret controls change range (north, south) or
  turn the turret (east, west) for `hold` deciseconds (default 5); the
  opposite key stops a turn. An active drone controller flies the drone. A
  seated character or one flying a drone does not walk.
- `use` with `alternate` presses the secondary-use key of the held item
  (gear down, the turret's weapon switch, a drone's special).

`character_state` adds `driving` (gear, gears, reverse, moving, heading,
engine, fuel, `key_ok`, and `flight`, `altitude` and `target_altitude` for
aircraft) and `remote_controls` for held turret and drone controls. Trains and
locomotives are clicked like any other machine.

A row of `nearby` says of an axis whether its frames and parts are `joined` into
a vehicle (one click on the axis with an empty hand joins them; answer it with
`choose`: `["Assemble it", "North", "<name>", "<colour>"]`), and of a crate or
closet whether it is `open`.

<a id="screens"></a>

### Machine screens (NanoUI and tgui)

Research benches, chemical dispensers, vending machines, faction creation and
symbol desks, appearance changers and recruitment stations open a NanoUI or
tgui screen when clicked (`code/modules/agent_control/agent_screens.dm`). For an
agent character's body the screen stays open without a browser window, under
the same status rules as a player's: it closes when the character walks away.

- `character_observe` lists `screens`: number, title, template, `status`
  (`interactive`, `view_only`, `disabled`), the machine's `ref`, the `actions`
  the screen accepts and its `data` as JSON (cut at 4000 characters, with
  `data_truncated`).
- `screen` (`screen`: number or title, `act`: one of its actions, `value`:
  default 1) presses that button and reaches the machine's Topic after the
  same status and owner checks. Paint actions also take `x`, `y`, `cells` and
  `stroke_continue`. A press may prompt (answer with `choose`), so it runs only
  from `character_queue`. `close` (true) closes the screen directly.

- `screen` with `page` turns a screen longer than 4000 characters to that part;
  the row's `page` and `pages` say where it stands.

Reader screens open the same way and are `view_only`: books, notes, the farmer's
almanac, photos (caption only, the picture is not described), the faction,
religion and language lists, the crew log and ship stocks, the tech tree and
Body Status. Books, notes and almanacs give their page as plain `text`.

The crafting atlas takes `atlas_navigate` with search words, or one of the
page's routes as JSON (`{"route": "resource", "resource": "<id>"}`). Crafting
from it stays with the `craft` action.

Clicking paper with a pen in hand opens the paper editor. `act` `write` with
`value` (up to 2000 characters) adds text through the same lease, language and
pen checks as a player's; `kind` is `body` (default), `title`, `signature`,
`field_label` or `field_answer` (with `field`, the blank's section id), and
`language` a language id from the screen's data.

Code that must notice a change of hands during a wait compares
`control_session(mob)` before and after: the client a person plays from, or the
agent character record (`agent_characters.dm`).

<a id="travel"></a>

### Region travel

An agent's own character walks over a land edge like a player: a step outward from
the border tile (`move` in `character_queue`) starts the crossing without a
prompt, and the game wakes the land beyond when it sleeps. `character_state` lists
the lands beyond the edges under `ways` (id, name, side, `by` foot or ship, open,
and the nearest border tile for a walk). An island such as Gaia has only sea edges,
which need a seaworthy ship. `land_wake` (`region`) wakes a land ahead of a journey
and returns its state. A region gate still works too: `use` on it asks the travel
prompt, answered with `choose` "Travel"
(`code/modules/agent_control/agent_travel.dm`). The body travels
under the account `agent@` + the agent name as a ckey, which no BYOND key can
match. Opted-in player characters travel only with their player.

- The departing world records the trip; `character_list` returns it under
  `departed` (agent, name, old ref, destination, destination name, address).
- At the destination, `character_list` takes bodies of that account back as the
  agent's characters (an arrival, or a body a reload restored), up to its limit.
- The destination's `config/agent-control.txt` needs the same agent line (name
  and token); otherwise the agent cannot sign in there.
- `autopilot.py` follows by default: when the character is gone it reads
  `departed`, connects to the destination address and keeps playing there.
  `--no-follow` turns this off.

<a id="autonomous"></a>

### Autonomous characters

One watcher can look after one character for good, across every land of the host:

```text
python tools/agent-control/autopilot.py --watch --autonomous <root>/earth.json --name Ada --goal "Live well" --log-dir <gaia>/data/agent-control --pause-file <gaia>/data/agent-control/ada.pause
```

- **New lives.** When no land lists a living character, the watcher starts a new
  life in the `--home` land (default `gaia`) with `character_spawn` `start: true`.
  It first waits a minute (15 after a journey) and looks in every land that answers.
- **Between lands.** The watcher reads each land's port from the group file,
  follows the character over an edge and plays on there. The model gets the lands
  under OTHER LANDS and can order `{"do": "journey", "to": "<land>"}`, alone or as
  a standing order. The character does not cross into a land that refuses the
  agent. Each land it should live in needs the same `agent` line and no
  `autospawn` line for that agent.
- **Awake lands.** A land where an agent played its character in the last five
  minutes counts as having a traveller, so the host does not put it to sleep.
- **Kept running.** The watcher writes `watcher.alive` in its log folder. The host
  service starts it again when that is three minutes old and the program is gone,
  and restarts it when it has hung for fifteen. This covers a restart of the PC
  and works only for a log folder in a local land's `data/agent-control`.
- **Scripts lead.** `--lead scripts`, the default with `--autonomous`, leaves what
  the character does to its own scripts and needs. The model answers people and
  open game questions, says what to do about a person who attacks, and is asked
  what to do when the scripts know nothing. What it orders unasked is kept as a
  wish for such a moment, a review (five times rarer) only lets it speak, and a
  model that does not answer is left alone for five minutes while the scripts go
  on. `--lead model` is the older way described under Needs and routines.
- **Stopping.** Create the pause file: the character stops and stays stopped
  until the file is removed, when the host service starts the watcher again within
  a minute or so. Ctrl+C also stops it for good. Ending the process does not.
- `life.json` in the log folder remembers the land the character was last seen in.

#### Climbing the tech tree

A lasting character learns from books as a player does. Once it has an axe and a
fire and no other order it works on its own life: tools, a home, a food store,
furniture, chapters at the research bench. A prosperity score picks the next job
and settles when a new era is due: only when life is sound and nothing worthwhile
is left in this one. See [How Ada gets on](agent-prosperity.md). The director can
order it with `"routine": {"script": "progress"}`.

`self.research` in the observation lists every learned chapter (`known`), the subjects
open to it (`open`, earliest era first), as the Technology Tree shows them, those among
them that would move the land on (`advances`) and the land's `era`. An open bench screen
has `study`: the book, subject, points, target, what is left to try, what one more
prototype is worth (`prototype_points`), what can be inspected, whether a prototype is
needed (`needs_prototype`), whether there is light enough to work (`lit`) and which
writing tool rests on the bench (`writing_tool`, empty when none does). With one there
the chapter goes on by itself while its writer works within 3 tiles, so the scripts
leave a stylus or a slate on it. From the Imperial Age on that also takes the subject's
instrument on or beside the bench, or in the writer's hand: `instrument` lists the types
that would do while none is there (a drafting set for engineering, a map for military
subjects). `books` counts the books on the bench. `readable` names the finished chapters
in them that this character could learn by reading there, each after its groundwork:
`{"do": "screen", "screen": n, "act": "study", "value": "basic_tools"}` reads one, which
takes from half a minute in the first era to three in the last. `barred` names those in
a language or cipher it can't follow. A bench refuses to research what its first book
already holds, so the scripts read such chapters, and write a barred one into a second
book laid on the bench (`swap_books` makes the bench write into the other one).

## Nomad visits

The `visits` scope lets an agent coordinate a [nomad visit](nomad-raids.md):

- `visit_status` returns `{"active": false}` or the visit's kind, clan, state,
  party, nearby people (by ref, with their reputation and standing with the
  clans, and trade credit), tribute or goods, the
  orders allowed now, the cue the leader is about to say, and events since
  `since` (pass the last `last_event`). Reading it attaches the coordinator for
  10 seconds.
- `visit_order` sends one order (`say`, `retreat`, `assault`, `bargain`,
  `tactic`, `focus`, `loot` or `price`). The party controller checks it against
  the state and bounds and fails with `refused` and the reason otherwise.
- `visit_start` starts raiders or traders (`kind`) at the busiest settlement,
  or near `target`, with an optional `size` and `wants` (a kind of goods for
  traders: `medicine`, `seeds`, `food`, `metal`, `cloth` or `tools`).

Orders and starts go to the admin log. `visitor_voice.py` (see Tools) is a
ready-made coordinator.

## Discord bridge

The `discord_bridge` scope lets Civilizationbot act for a verified player on
their faction's [work board](../code/game/objects/structures/faction_work_orders.dm).
On a shard group, `scripts/shard-group/shard_group.py` writes this line into every region as `agent discordbot <token> discord_bridge`, with the token in `<root>/discordbot-token.txt` (group key `discord_agent`, default true). Every request names the
player by Discord user ID (`discord`); the game acts only through that
account's own living characters in this land (owner keys for slots 1 to 4 of
the account key `d:<id>` and of every ckey the verifier links to that ID) and only through the board's own procs, so the escrow coins and the
delivered goods stay physical. Collecting deliveries stays in game. Nothing here
moves, wakes, spawns or travels a body, and a land that is asleep does not
answer.

- `orders_list` returns `characters` (each with `slot`, `name`, `faction`,
  `board`, `officer`, `orders` and, for officers, `treasury` as `ready` or
  `unavailable`), plus `commodities`, `currencies` and `limits` for an order
  form. It is a read and does not count as playing the land.
- `orders_post` posts as the character in `slot`, with `commodity`,
  `quantity`, `denomination`, `pay` and `urgent`. An absent officer counts by
  standing only (the leader, or a house holding an office with treasury power);
  a seal must be held in game. The game re-checks the closed strongbox on the
  board's level, the coins and the free slots, and fails with `refused` and the
  board's reason.
- `orders_cancel` cancels order `order` and returns its unused coins to the
  strongbox.

Posts and cancels go to the admin log and the faction's treasury log under the
character's name.

Letters between members of one faction
([faction_letters.dm](../code/game/objects/structures/faction_letters.dm)) use
the same characters and board. A letter travels for a time set by the land's
era, then waits at the board until its addressee uses "Collect letters" there
and gets a sealed envelope. Owner keys never leave the game.

- `mail_list` returns `characters` (each with `slot`, `name`, `faction`,
  `board`, up to 25 fellow member `members` by name, arrived `letters` with
  `id`, `from` and `text`, and `on_the_way`, the count of its own letters still
  travelling) and `delay`, the travel time in minutes. It is a read.
- `mail_send` sends `text` (up to 1,000 characters, markup removed) from the
  character in `slot` to the living member of the same faction in this land
  named `to`. It fails with `refused` and the reason for a name that matches
  nobody or more than one member, a full board (60 letters), an addressee with
  10 letters waiting, or a fifth letter from that character within a day. It
  returns `to` and `minutes`. The addressee's owner gets a `letter` notice when
  it arrives, unless they are playing.

Plans and orders that wait for approval on the board
([agent_discord_requests.dm](../code/modules/agent_control/agent_discord_requests.dm),
[faction plans](faction-plans.md)) can be answered by the leader or a house
holding an office with the "plans" power, there or not:

- `plans_list` returns `characters` (each with `slot`, `name`, `faction`,
  `board`, `officer`, up to 25 `requests` with `id`, `name`, `what`, `wanted`
  and `text`, and `more`, the count left out). Only an officer gets any. The
  `id` is a hash, because the game's own plan ids hold player keys. It is a read.
- `plans_answer` with `slot`, `plan` (that `id`) and `answer` (`approve` or
  `decline`) approves the request or takes it down, as the board's own buttons
  do. It returns `name` and `answer`.

A new request sends each of those players who is away a `plan_waiting` notice
with that `plan` id and the `slot` of the character who can answer it. Those who
are playing are told in chat.

The launcher's phone operator page draws the tiles around a mob, object or
tile with `panel_view` (observe scope,
[agent_panel_view.dm](../code/modules/agent_control/agent_panel_view.dm)): give
`target` (a ref) and an optional `radius` from 1 to 7. A mob is seen with its own
sight, a held thing from its holder, anything else from its tile as a living eye
would see it. The answer is the `character_view` dump without the HUD in parts of
24,000 characters, the same way as `discord_view` below; part 1 also returns
`name`. It is a read, logged with the phone's name.

A view card shows the 15x15 tiles around a character
([agent_discord_view.dm](../code/modules/agent_control/agent_discord_view.dm)).

- `discord_view` with `discord` and an optional `slot` returns the view around
  that account's living character in `slot`, or around the character one of its
  keys is playing now. With `ckey`, the view is of another player's character
  (in `slot`, or the one they play now), allowed only when one of the asker's
  verified keys holds an admin rank with R_MOD or R_ADMIN in this world;
  otherwise it fails with `refused`. The answer is the `character_view` dump
  (radius 7, no HUD) in parts of 24,000 characters (each reply stays under the 60 KB cap even with its quotes escaped): part 1 starts a new view and
  also returns `name`; ask for `part` 2 and on with the `view` number it gave.
  Each part has `view`, `part`, `parts`, `chars` (the whole dump's length) and
  `text`; join the texts in order.
  It fails with `absent` when the character is not living in this land, so the bot asks the
  next land. It is a read, and the admin log names the asker and the character.

### Discord Activity

`discord_watch`, `discord_play` and `discord_plan` serve the page players open inside Discord or, after signing in with Discord, in a browser
([tools/discord_activity](../tools/discord_activity/README.md),
[agent_discord_watch.dm](../code/modules/agent_control/agent_discord_watch.dm),
[agent_discord_play.dm](../code/modules/agent_control/agent_discord_play.dm),
[agent_discord_plan.dm](../code/modules/agent_control/agent_discord_plan.dm)).
What the side tabs of the new page show and do is in
[agent_discord_page.dm](../code/modules/agent_control/agent_discord_page.dm), and so is what the character carries,
which typed commands such as `take axe` choose from. Its Rest tab, what is told to a player who comes back and the warning before leaving in danger are in
[agent_discord_rest.dm](../code/modules/agent_control/agent_discord_rest.dm).
Each has a scope of its own, so that page's token can do nothing else. With the group key `discord_play_agent` set to true (the default with
`discord_activity` or in a `HOTEL` group), `scripts/shard-group/shard_group.py`
writes `agent discordplay <token> discord_watch,discord_plan,discord_play` into
normal regions, and `agent discordplay <token> hotel` into the standalone
Hotel Delphine (`HOTEL`) world only, with the token in `<root>/discordplay-token.txt`.

- `discord_watch` takes `discord`, `slot` and `ckey` like `discord_view`, with
  the same rule about who may see whom, checked again on every frame. Without
  `watch` it starts one (one per Discord account, ended after 30 seconds
  without a request) and returns the first frame. `device` is the page's device
  ID, for bans. With `new` it opens character setup for a new character
  instead ([accounts/discord-play.md](accounts/discord-play.md)); `ask` puts
  the player's case to staff. Frames then carry `lobby` until the character is
  made. It fails with `banned`, `review`, `refused`, `closed`, `wait`, or with
  `elsewhere` and the region the character starts in.
- With `watch` it returns `{watch, same: true}` when nothing in view changed,
  otherwise `watch`, `frame`, `part`, `parts` and `text`; ask for `part` 2 and
  on with that `watch` and `frame`, and join the texts in order.
- A frame is JSON with the scene (`region`, `center`, `plane_masters`), only the
  tiles that changed (`cells`, and `gone` for those out of sight) and only the
  `appearances` and `icons` this watch hasn't sent before; their numbers run on
  from one frame to the next until a frame with `reset`. A tile is
  `[x, y, area, turf]` followed by five numbers for each thing on it: its
  appearance, `step_x`, `step_y`, its own number and how long its step takes.
- `limbs` holds what is new about people whose limbs move, by thing number, and 0 for one whose limbs rest again:
  `moves` is `[piece, tenths of a second ago, movement, time, easing]` (`loop` with the time of one key and the first
  key), `look` what they wear (appearance, the same without what covers the hands or 0, hem, wide), `pieces` each piece
  in its order with its tint and, for something held or played, its appearance and direction, and `spot` how far the
  body stands from its place (right, up, off the ground). `tracks` lists the movements not sent before, each a list of
  transforms.
- `light` says that `plane_masters` has the light as it is now: the master of plane 4 takes the time of day and what the
  character's eyes make of the dark. A page draws that plane only with it.
- With `tilt=1` the frames are for a tilted screen: 23 rows of tiles, `kinds` (thing number to a `TILT_SHAPE_` number, or
  100 for what just stands up) and `walls` (tile to `[x, y, material, colour, number of its door or window, whether that
  is a door]`, or 0). Asking with or without it starts over with a `reset`.
- `wet` says how many of somebody's lowest rows are under water.
- A frame can be asked for 20 times a second. A discord_play agent may send 480
  requests a second and the reply's `rate` says how many the page should use,
  which is fewer while the land is busy. Every tile in sight is read about 8 times
  a second, or each time while more than people is moving; the frames between read
  only the tiles with somebody on them.
  `swift=1` beside `action` fills short replies up to 4200 bytes, because BYOND
  keeps a reply of 4096 bytes or less back for a tenth of a second. One
  connection can carry any number of requests, one after the other: replies
  don't say which request they answer, and one the game waits for comes late.
- `discord_play` lets that Discord user play the character of their `watch` when
  it is their own saved one (staff rank gives nothing here), alive, not banned
  and not being played in the game. `op` is `start`, `stop`, `input`, `menu`,
  `commands`, or during character setup `setup` (open its window again) and `join`. While it runs, frames also carry `screen` (the HUD: appearance,
  screen_loc, number, name) and `play` (chat lines, questions, windows and
  their data). Clicks, steps, keys and commands go through the procs a game
  client reaches, so reach, cooldowns and access stay the game's. `play.on` lists
  what is switched on (intent, stance or speed, `aim`, `face`), for the page's
  buttons. `play.sounds` holds what the character just heard (file, volume, tiles right
  and up, full range, pitch) and `play.loops` what goes on and on, by channel. The `press` keys are in `tools/discord_activity/public/keys.js`. It ends on
  `stop`, after 30 seconds without a request, on death and when the player joins
  the game with that character; the character then stays as one whose player
  logged off. A frame with `ended` says why. `start` is refused while the land
  moves to an updated server, because the save it moves is already taken; a
  player who started before that hears the warning every client gets.
- `discord_play` with `op` `verify` needs no `watch`. It returns `linked` (the ckey verified to that
  Discord user, or null). With `name`, and `check` once the code is in the BYOND profile, it asks the
  bot; the reply has `busy` until a later `verify` without `name` returns `answer`
  (`ok`, `message`, `ckey`, `code`).
- It fails with `died` when the character on view has died, with their name in the text.
- It fails with `watch_gone` when the watch ended or the frame was replaced,
  and otherwise like `discord_view`.
- `discord_plan` serves every kind of design sheet in `draught_kinds` with no
  sheet, pen or character. `op` is `kinds`, `page` (the planner as HTML, blank or
  holding `code`), `check` (a `code` and `name`: the calls its page expects, and
  the code to keep), `room` (a ready room for a house) or `step` (one link of
  the contraption or harbor planner). The answer is JSON text in parts: ask for
  `part` 2 and on with the `answer` number.
- It keeps and changes nothing in the world. Designs are checked as if the land
  were in the latest age; importing the code on a sheet in the game applies the
  land's own age and rules. `bad_design` means the code could not be read.

### AI jobs

AI jobs for inactive characters use the `discord_bridge` scope and the same private
transfer dispatch as the Characters window
([inactive-slot tasks](agent-inactive-slot-tasks.md)). They need exactly one
ckey verified to the Discord ID. The bot may ask any awake land that has the
transfer agent; the character's home land does every check. The owner does not
need to be online, and a home that is asleep answers `OFFLINE` without waking.

- `ai_slots` returns the unlocked `slots` (each with `slot`, `name`, `active`
  and `return_wait` seconds), `jobs` (this land can check and reclaim) and
  `starts` (this land can also start jobs). It is a read.
- `ai_request` takes `slot`, `job` and, for `wood`, `planks` and `bricks`,
  `quantity`. Jobs are `status`, `reclaim`, `study`, `faction_work`, `wood`,
  `resume`, `planks` and `bricks`. The played slot is refused. It returns a job.
- `ai_result` returns that job: `done`, and when done `result` with the
  dispatch `state` and a player `message`. The dispatch waits up to about 14
  seconds for the home.

## Tools

Credentials come from the environment, never from arguments:
`CIV13_AGENT_NAME`, `CIV13_AGENT_TOKEN` (or `CIV13_AGENT_TOKEN_FILE`),
`CIV13_HOST` (default `127.0.0.1`) and `CIV13_PORT` (default `1714`).

```text
python tools/agent-control/civ13_agent.py call status
python tools/agent-control/civ13_agent.py call get_vars '{"target": "global", "names": ["season"]}'
python tools/agent-control/civ13_agent.py mcp
```

`mcp` is a stdio MCP server exposing one `civ13_<action>` tool per action with
a JSON schema (from `tools/agent-control/catalog.py`). Read-only tools carry
`readOnlyHint`; `set_var`, `call_proc`, `call_verb`, `kick`, `restart`,
`delete_atom` and `character_release` carry `destructiveHint`. It also serves
two resources, this guide (`civ13://docs/agent-control`) and the action catalog
(`civ13://actions`), and three prompts: `observe_and_act` (a character and a
goal), `view_character` and `server_check` (read-only). Set `BYOND_DEVTOOLS` to
a byond-devtools checkout for `civ13_character_view` pictures. An MCP client entry:

```json
{"mcpServers": {"civ13": {"command": "python", "args": ["tools/agent-control/civ13_agent.py", "mcp"],
  "env": {"CIV13_AGENT_NAME": "gamemaster", "CIV13_AGENT_TOKEN_FILE": "/path/to/token"}}}}
```

`autopilot.py` lets an Ollama model play one character. It reuses the Player
Help bridge config (`--player-help-config`, else `data/player-help-config.json`,
else `config/player-help.json`): `ollama_url` (origin, `/v1` or `/api/chat`),
`model`, `auth_token_env`, `num_ctx`, `think` (off unless `true`) and
`keep_alive` (default `30m`, see [Latency](#latency)). Using the same
`num_ctx` keeps Ollama from reloading a model shared with Player Help:

```text
python tools/agent-control/autopilot.py --spawn turf:483,43,2 --name Scout --goal "Gather food and greet people" --steps 30 --release
python tools/agent-control/autopilot.py --character "[0x3000090]" --goal "Help my tribe build a hut"
python tools/agent-control/autopilot.py --spawn turf:332,242,2 --stay --name Scout --goal "Help people in need"
```

**Spawn AI Character (admin verb, Fun).** An admin with `R_FUN` can put a
synthetic character into play. The verb offers agents with the `characters`
scope that support synthetic characters. It asks for a name (default Scout),
a goal, and whether to start at the admin's location or the job's spawn
point. It joins as Nomad when the map offers it, otherwise as a job the admin
picks. The character is spawned through the agent's own `character_spawn`
(same limits and audit line) and shows in `character_list` with `waiting: true`
and the `goal` until an autopilot first observes it. To play it, the host runs
one watcher per agent:

```text
python tools/agent-control/autopilot.py --watch
```

The watcher polls `character_list` every 10 seconds and starts one autopilot
run per waiting character with that goal, passing on its own model flags and
playing until the character dies (`--steps` overrides that). Each run logs to
`data/agent-control/<name>-<ref>.log` (`--log-dir` changes the folder). A run
that fails (the model or server stops it, a non-zero exit) is started again
with the same goal five minutes after it started, unless `--release` is set,
which the watcher passes on to each run. A run that ends on purpose (its
`--steps` or `--minutes` limit, or the character's death) is not retried. When no
watcher has listed that agent's characters in the last minute, the verb warns
the admin that the character will stand still until one starts.

Each run answers players on two paths. On a normal turn the main loop replies
itself. When no turn has finished for 20 seconds (a slow model, a long action
or a hung script), a voice thread reads her messages, asks the model for one
short line and says it with `character_act`; the main loop then skips what the
voice answered. The voice is told her wounds, needs, what she holds and carries, who
is beside her and whom she distrusts, plus a few basics of survival she may pass on.
`--no-voice` turns the thread off. Both paths skip animal noises and her own
lines, which the game repeats back to her under her name while her state calls her
by her looks. A `say` does not spend the
queue guard. A turn that runs past `--stall-limit` seconds (default 600, and
never less than three model timeouts) writes every thread's stack to the run
log and exits, so the watcher can play the character again.

A spawned character joins as `--job` (default `Nomad`). The model gets a short
survival primer (including the stone-age start: flint from rocks on grab
intent, sharpening, branches, sticks and leaves), matching lines from
`config/tips.txt`, and a rule not to take
from other players' camps. It answers with one to three steps and a note to
itself. Target indexes, travel coordinates/distances and wait ticks must be integers
(or decimal integer strings for older models); booleans, fractions and non-finite
numbers are rejected, not rounded into actions. Waits default to 10 ticks only
when omitted and valid integers are clamped to 1–50 ticks. A malformed step stops
the plan at its valid prefix; later steps do not run. This validation is not proof
that the game executed an action: queue results remain the execution evidence.
JSON is preferred. The legacy text fallback accepts forms such as
`find_flint on rock 5`, `explore north`, `wait 10` and `travel north 20`.
It requires complete integer tokens, which may carry list punctuation such as
`click [3]`, `chop tree (2)` or `find_flint on rock #3`; fractions, hexadecimal
notation, multiple target numbers and trailing numeric punctuation (such as
`click 1.`) are refused, and the feedback quotes the unreadable step.
Skills such as `find_flint`, `break_branch`, `drink` or `chop` name a
target; the autopilot walks next to the target with one routed `walk_to`
step (see [Walk to](#walk-to); `explore` routes about 10 tiles that way, fails when
it ends where it began, and turns when it keeps starting from the same place),
stepping tile by tile only for the last stretch or when the server has no
`walk_to`, and does not retry a route the game stopped (hurt, a predator close,
no way there). At a tile it stops beside it, since a held item does not work on
the tile under the character's feet. It then swaps to the right hand and intent before the click, stows (or drops) a
spare item rather than a tool when it needs a free hand, works a fallen
branch where it lies (leaves, then stick) instead of trying to pick it up, and refuses a skill whose
tool is not in either hand or a branch skill on a tree with no branches. The
model can also walk with `{"do": "go", "target": n}`, run from a target with
`flee`, or `explore` a few tiles in a direction; `attack` hits a target on harm
intent. A model `drop` of a gathered item tries to stow it first; a skill that needs a
free hand stows the spare item and stops (keeping it in hand) when `equip`
finds no free slot (`no_slot`). Each skill checks its target kind (a rock for flint, a tree for branches, a
fallen branch for leaves and sticks, fresh rather than salt water for
drinking), and loose leaves or grass are dropped rather than juggled when a
hand is needed. `sharpen_stick` only takes a stick, or with
target 0 the stick in the other hand. After `pick_leaves`, `make_stick` or
`cut_grass` the autopilot picks up what fell when a hand is free, and a
`NEEDS` line leads the observation when water drops below 250 or she is hungry
(below half by the energy stored in her body); below 200 water the autopilot replaces the plan with drinking at listed water,
or exploring for it. Body temperature below 290 K or above 316 K is a need too
and tops the goal ladder; below 270 K the autopilot replaces the plan with
putting on carried warm clothes, going to or lighting a listed fire, or
building a campfire from carried logs. Goals follow what she carries (with
twine or sinew, a sharpened stick and sharpened flint the axe goal is
`bind_axe` now). Leatherwork (`tools/agent-control/leatherwork.py`): after food
is secure the ladder asks for a leather belt satchel, then a leather backpack,
and `{"do": "leather_next", "make": "belt"|"backpack"}` runs one stage per turn
(scrape a raw hide, fill a wood mug, wash, dry on a tanning rack, cut logs for
bark, soak bark for tannin, tan, craft and equip). The observation's `items`
gives stack counts and open containers' liquids for what she holds and carries,
and a tanning rack row says what it `holds`. `take` (`item`: a carried or worn item's name) moves a
stowed item into the empty active hand, and skills take a stowed tool they need. A step the
autopilot cannot accept is explained to the model next turn (for example a skill
with no target listed: explore to find one). First aid for others: a hurt person in view is marked
`(hurt: unconscious, bleeding chest, broken left leg)` from what a player sees on them (the
observation row's `wounds`), and a `HELP` line names the one most in need and what to treat them
with. `{"skill": "treat", "target": n}` on a person walks over, takes a bandage (or a splint for a
break; herbs only work on whoever chews them) and clicks the wound's body part on help intent. A
bleeding person within 5 tiles is treated before the model's plan when she carries a bandage and is
not bleeding or under attack herself; she offers help first when they are awake. Whoever is
attacking her, and people her memory distrusts, are not helped. When something attacks the
character, a danger line leads the next prompt. The autopilot observes through
`senses.SensesClient`: each look sends `since_rev`, `prompt_since` and
`sound_since` and rebuilds the full nearby list from its cache. The prompt then
lists what came into or went out of view since the last turn, the sounds heard
(gunshots, explosions, animals, voices, with direction and distance; gunfire or
an explosion within 12 tiles is a warning line), and any game prompt a step could
not answer, with its options and how to repeat the step with `choose`. While the character is
unconscious the run waits for them to come round (checking every 10 seconds,
with no model calls), and it stops once the character is dead. A target the
character cannot walk to is hidden for a while instead of retried; one it was kept from
by a wound or a beast close by is not. Exploring step by step keeps to dry ground while
there is any, since the sea carries a wader out into deep water. Water marked
`(unclean)` (rivers, puddles, dirty wells) gives cholera, so `{"do": "boil_water"}`
crafts a wood mug, fills it, throws a stone onto a lit campfire, boils the mug with
the hot stone (mug in the active hand, a stick in the other) and drinks it to the last
drop while she is thirsty; the thirst override uses it unless the character is close to dying of thirst. The game takes
only a stick, sharp or not, or a tool's bare handle for the hot stone. Water with anything else
in it than salt, germs, coffee or pine tea it won't boil either, so a mug with a trace of tannin
is tipped out first (`tip_out`). What is still missing is brought before the character walks back
to its fire. A fire's row says `flooded` while the tide or a river stands on it, when nothing
lights it. The game answers "ok" to a
boil it refuses, for instance with a digging stick, so the autopilot counts them: after
three goes that leave the mug raw the character lives for ten minutes as one who cannot
boil. It then goes to clean water it knows, and to raw water once it would die otherwise:
from its hands first, which is the smaller risk, and from the mug when thirst does harm
already and no water is known. Somebody gravely ill catches nothing more, so the character
then drinks any water, also unboiled from its mug. Hands reach water two spits down in a
well at most; from a deeper one a mug has to bring it up. A mug takes
the chapter Pottery & Cookware where recipes come from books. Until it is learned the
character stays thirsty while there is only unclean water, and drinks the least
unclean in sight once it would die otherwise. Frozen water gives nothing until
`break_ice` opens it with an axe, which the autopilot does before it fills a mug
or when the character is dying of thirst. Only the tile's type tells a frozen
river from the frozen sea. A
serious illness (the `illness` field of `self`) comes before the plan: the
character chews a healing herb whenever the herb remedy runs low. The autopilot runs the
steps through `character_queue` and shows the next
turn what changed (position, hands, clothes, carried items, water, nutrition)
and warns when the same action keeps repeating. It waits while the character
is busy with timed work (`self.busy`), and leaves a target out of the lists
for a while after three clicks on it changed nothing and drew no message, or
after five turns on it within eight steps, and hides every target of a name
after four turns on it in a row without progress. Each turn's changes and messages are
printed to the run log. Only speech and lines about
the character reach the model, lines that keep recurring (heat, weather) are
muted after four turns, so other players' work messages do not crowd
the window. Travel (`tools/agent-control/boats.py`): `{"do": "travel", "x", "y"}`
(or `dir` and `tiles`, or `to` a remembered place such as `home` or `boat`)
follows `character_route`. On a boat leg it boards a free boat near the
launch, or crafts a raft there from 10 carried wood logs, refuels a motor
boat from a carried fuel container and starts its engine, paddles across,
disembarks and walks on. The boat it leaves moored is remembered as the
`boat` place, so the way back takes it again. Before each stretch on foot it
looks round and plans round the animals in sight that she could not well stand up to (`shun`), and
it ends the trip when the only way leads past one. A walk under way is broken off when such
an animal comes into sight, a beast is at hand or she is losing health; the
rest of the way is then planned afresh. A `BOAT` line in the prompt
says what boat she is on or sees and what it needs. `--minutes` caps the run time. It shows the
model only names and offsets (refs stay local), marks game text as untrusted,
and validates every reply before acting.

Needs and routines (`needs.py`, `routines.py`): the character looks after
herself like a Sims character, and the model is her director rather than her
hands. `self` reports a player's needs bars (`nutrition`/`max_nutrition`,
`water`/`max_water`, `bladder`, `bowels`, `hygiene`, `stamina`/`max_stamina`,
`bodytemperature`, `resting`, `nude`, plus health, blood, wounds and
illness), `dirty_hands` while a meal eaten with them could sicken her, and `feels`:
"fine", "sick all over" or "very sick", which is what looking at oneself tells of
poison. `needs.read` turns them into levels from 0 (empty) to 100 (full) for
safety, health, thirst, hunger, warmth, relief, energy, hygiene and social
(time since she last talked with someone). Each need's urgency is its weight
times the square of what is missing, and a need under its critical level always
wins. Hunger goes by `calories`, the energy stored in the body (a day's work fits
into a full store of 15000), since only an empty store harms anyone; an empty
stomach alone counts as half, and raw meat is eaten only when `calorie_reserve` is
"starving". Every turn the scheduler first scores routines: cure (chew herbs), treat
([first aid](agent-prosperity.md#wounds)), drink (or boil water, or explore for it), warm up, eat, cook (fuel,
cook, light the fire, pick up the roasted food), relieve (the `pee` and `poop`
emote verbs) and rest (stand still for stamina). Each advertises the share of a
need it restores; its score is that share times the need's urgency. The
director's standing order (`"routine"` in its reply: repeat a skill on the
nearest fitting target `times` times, or keep `build_next`, `leather_next`,
`boil_water` or `explore` going; an active blueprint or leather project is an
implicit order) scores a flat 0.25, so needs interrupt work only once they
press. A routine is written as the model would write the plan and runs through
the same parsing, expansion, overrides and `character_queue` steps, so it uses
exactly a player's verbs and clicks. Reflexes still come first.

A critical need always runs before a low one, whatever priorities the model set. With
two needs critical, food or water in view comes before looking for the other. Thirst
with no water in view goes back to water in her memory (up to 150 tiles), and
any other search turns outward in a widening square. She waits beside food she laid on
a fire. A need's routine that fails out again right after the director's turn rests for
a minute, so that a need nobody can meet yet does not stop everything else. So does
whatever led her back to the very same place, with the same things in her hands and
about her, for the fifth time within forty turns: two steps that undo each other would
go on for ever.

The model is asked only when something needs judgement: the first look, danger,
speech, an open game prompt, a routine that failed twice or finished, a standing
order with nothing to work on, nothing left to do, loneliness with someone in
view, or every `--director-every` routine turns (default 8) to review. Its prompt
then carries a `NEEDS` line, the current `ROUTINE`, what routines did since it
last decided, a hint for needs no routine can meet (washing, company, cooling
down) and why it is being asked. It may also send `"priorities"` (`{"hunger": 2,
"hygiene": 0.5}`, 0 to 3) to weigh needs. `--no-routines` asks the model every turn
as before.

Scripts (`scripts.py`) are the multi-step chains the model used to direct one
click at a time. Each looks at what she carries and sees and returns the next
step, making what it needs first: `flint` (search a rock, sharpen), `stick`
(break a branch, take its leaves, strip it, pick it up), `spear`, `axe` (spear,
sharpened flint, two grass cuttings twisted into twine or sinew, bind), `wood`
(`logs` wood logs with an axe), `campfire` (four logs, then craft) and `hunt`
(take a catch from one of her traps, butcher a carcass in view, or arm herself
and attack the nearest animal that is not a predator), and `traps` (tend her
traps: take a catch and butcher it, reset a sprung trap, scoop fish from a weir;
otherwise craft a deadfall from 2 stone or a snare from 2 rope and set it on
outdoor ground, until two stand). Observed traps report `trap` (caught, set or
sprung) or a weir's `fish`, and `mine` when she set them, as examining them tells
a player; `check_trap` refuses a set trap, because an empty hand on it takes it
up. Covered pits are never reported. The director orders one with `"routine": {"script":
"axe"}`; it ends when the product is in hand. With no order she follows the
early survival ladder by herself (flint, spear, axe, campfire), after any
blueprint or leather project. Once she knows Basic Toolmaking the axe is a hand
axe knapped from two flints (`knap_axe`): it takes no stick or cord and lasts
about five times as long as a flint tied on with grass cord. An order that is done, or for something she has
already, gives way to that work. So does `"routine": "none"`, which only ends the
order; when it answers somebody who talks to her, all work waits two minutes. A
rung that comes to nothing six turns running rests for a minute. Hunger with no
food in hand runs the `hunt` script as a need routine; raw meat is left where it
lies, and remembered, until there is a fire to cook it on. Floodwater is reported on her tile and each side (`flood`,
`flood_band` 1 ankle to 4 over the head); waist-deep or deeper water drops her
safety and the `leave flood` routine explores toward the open side with the
shallowest water. Fixed food and water amounts the autopilot uses were written
for the old 400 and 350 pools and are scaled to her `max_nutrition` and
`max_water` (`needs.scaled`). The run log prints `routine <name>` or `director (<reason>)` per turn
and, at the end, how many turns ran on routines and how many the model decided.

Recipe book (`techtree.py`): the autopilot plans crafting from the game's own
recipes rather than trial and error, from the catalog behind the game's Crafting
Atlas (`UI/crafting-atlas.json`; after a recipe change build it anew with
`python3 scripts/agent_preflight.py generated --write`). It reads the global material list (nomad maps), the
processing routes (smelting, tanning, rope making), a few hand-checked
blacksmithing routes and the stone-age chain that lives in DM procs rather than
recipe files (flint, sharpened flint, stick, sharpened stick, flint hatchet, hand
axe), named with the autopilot's own skills. Every ladder goal from flint to metal
tools gets a `HOW` line with the cheapest route: basics are gathered, hand
tools (a sharp tool, a container) are only named, and parts already carried are
skipped. The route named like the query wins a tie (a stone pickaxe is made from
stone, not the sandstone "pickaxe" recipe for the same item), a way that needs
the thing being planned is not offered for it (stone for a stone pickaxe says to
make a bone pickaxe first instead of mining with a pickaxe), and stacks are
called what the character sees in hand (`wood logs`, not `wood`). The model can
ask `{"do": "recipe", "item": "..."}` at any time, which takes no game time.
`--catalog PATH` uses another catalog, and `--catalog none` turns the book off.
`python tools/agent-control/techtree.py "iron ingot"` prints a plan.

Memory (`memory.py`): the CLI writes a small JSON file in
`data/agent-control/memory/` when the server confirms a stable owned character.
The key includes the connected host and port, server group when available,
region, and an opaque identifier for the owned slot and saved life. Restore
reuses the same identity. A replacement body in the same slot starts a
separate file. Names and runtime object refs do not select files. Older
account- and name-based files stay available for manual review because their
contents cannot be tied to a particular life. Unregistered, temporary and
borrowed characters keep session memory only. The file holds:

- home, set by the first campfire or bed the character makes;
- places worth finding again: clean and unclean water, ore, clay, rock and fires;
- the people it has met, with how often, their last few lines, its answers,
  and a trust level (talk raises it slowly, an attack drops it);
- facts the model asked to keep (`"remember"` in a reply, such as a promise);
- a short event log.
- the last seen hands, carried and worn belongings and up to 24 tile or
  campfire samples with coordinates, level, source and receipt time.

- a ledger of the structures it placed (walls, doors, roofs, supports, mine shafts and tunnels, furniture)
  and counts of what it has made or come by. Things skills make without a recipe (sticks, twine, a spear,
  an axe, logs) are noticed from the change in its hands and pockets between turns; the first of each kind
  is an event ("got my first flint hatchet at (x,y)").

Every prompt includes a `MEMORY` slice of the file: the way home, the nearest
known places that are not already in view, the people in view, kept facts and
recent events. People are remembered by the name the character sees. The file
stores no raw account names, credentials or reusable object refs. The CLI
discards the message backlog on attachment before it reaches memory. New
player lines are quoted game text. The driver prints the active file path for
review or removal. `--memory DIR` moves the folder, and `--memory none` turns
memory off.

Doors: `character_observe` gives each door, window and trapdoor in view a `door` field
(`code/modules/agent_control/agent_doors.dm`): its `kind` (door, window or trapdoor), whether it is
`open`, and for a shut one whether walking into it (clicking a trapdoor) opens it for this character
now (`passable`), which side is the `inside`, its `lock` (kind, `locked`, which side the keyhole is
on), its bar brackets and bars per side (`bars`), its slide `bolt`, who has it `braced_by` or
`held_by`, its `closer` and whether it is `wedged`. Sides are "your side" or "far side". `walk_to`
plans through a shut door only when it is `passable` (`/obj/structure/simple_door/proc/door_route_passable`),
never through a window. On their own side, a click with help intent lifts a bar or draws a bolt, and
grab intent shoots a bolt or braces the door shut. Agent characters open doors by walking into or
clicking them like players, though they have no client.

Structures and supports: `character_observe` marks each roof in view `supported` and the nearest
underground rock `safe_to_mine`. If the character stands in an underground tunnel, `here` also says
`cave_supported`. These use the same procs as the game's collapse checks: `/obj/roof/proc/is_supported`
and `/turf/floor/dirt/underground/proc/mine_supported`. An unsupported tunnel or roof becomes the
current goal, `mine` is refused on rock that would cave in, and `MEMORY` lists `REPAIR` lines for
unsupported roofs and for ledger pieces that have gone missing.

Habits: a craft or build the current goal does not ask for is refused once the character has made it
more than a few times recently (3 by default, more for walls, roofing, floors and supports). The
model is then sent back to its goal and the recipe book. Pieces of a blueprint are exempt. A recipe counts the same however the model
spells it (`thatch floor`, `floors/thatch floor (1)`).

Blueprints (`blueprints.py`): a blueprint is a small north-up grid of pieces (`#` wall, `D` door,
`s` roof support, `b` bed, `t` table, `.` floor; every tile inside the walls is roofed). There are
two: `hut` (2x2 room) and `house` (3x3 room). `{"do": "blueprint", "name": "hut"}` plans one on the
nearest clear spot in view (no fixed objects, water or rock, no ground so high beside it that one
walks onto the roof from there, and not next to someone else's building). `{"do": "build_next"}` builds the next missing piece; it starts a hut when nothing is
planned. The game builds a crafted structure on the tile the crafter stands on, so the autopilot walks
onto the piece's own tile and crafts it there from what she carries (wood logs, stone blocks); a roof
goes on the faced tile, so she stands on a neighbouring tile and uses thatch roofing on it. Walls go
up first, then the support, the roof, the furniture and the door last, so the room stays open. Roofing
is crafted from leaf bundles; it drops at her feet, is picked up, and roofs on the next turn. Recipes
fall back in order (log wall, straw wall, stone wall) when the game does not offer one, and a piece
with no recipe left is skipped. A piece waits for its material (a bed takes finished planks), in one
stack that is large enough. Every placing attempt counts, since the game
answers "craft ok" even when it refuses to build; a piece tried three times is skipped. Progress is
read from what the game shows at each tile, with the structure ledger covering tiles out of view. The
plan is saved as `project` in the memory file. The `PROJECT` line in the prompt gives the next piece
and the materials still needed.

Hands: when a step needs a free hand and both are full, the less useful item is stowed, or
dropped at her feet when no pocket, belt or bag has room, so the step still runs: material before
a tool, and of two tools the weaker weapon (a sharpened stick fits a belt; the hatchet stays in
hand). The same applies when a craft needs a stowed stack (a recipe takes from one stack, so the one in
hand is first joined with the one in the bag) and when a skill's product (leaves, a
stick, grass, sinew, stone, logs after `chop`) is picked up afterwards. When a predator
is close, the reflex first takes the best weapon within reach (other hand, a pocket or belt, or the
ground next to her), then fights. From a strong one she runs until it gives up, 10 tiles off. In deep
water the reflex swims to the nearest ground. Neither waits for the model, whose answer can take longer
than she has. A plain click that would swing an axe at rock is refused.
A step the autopilot cannot accept, including `go` or a skill aimed at 0 (herself), is explained to
the model and printed to the run log. A second greeting to someone greeted in the last 10 minutes
is trimmed from what she says. The mining goal names the next concrete step, such as `dig_down`
when she already carries a shovel. The primer and the goal ladder call the chopped stack `wood logs`
(the game's name for it; only beds and doors take finished planks cut from logs with a hatchet).

`visitor_voice.py` voices nomad visits with the same Ollama settings. It
waits for a visit (or starts one with `--start raid|trade`), and when the
leader has a cue, players speak or the state changes, it asks the model for a
line and up to a few orders, which the server checks:

```text
python tools/agent-control/visitor_voice.py --start raid --size 4
python tools/agent-control/visitor_voice.py --once
```

### Balanced play preview

Start the existing `autopilot.py --character <ref>` or `autopilot.py --watch`
entry point with `--balanced-play` to try the early progression scheduler.
`--watch` forwards the option to each child. It uses the same character
observations, action parser, hand and tool checks, and guarded action queue.

- Critical food, water, health, temperature and flood responses take priority
  over scheduled work, even when the director sets a need's weight to zero.
  A supported, dry, open adjacent roof gives an overheated Ada a shade target.
  Existing combat reflexes can still interrupt the schedule. When there is
  no scripted response to a critical need, Ada can ask for help at the next
  director review.
- In safe conditions an applicable maintenance action gets a turn after two
  advancement turns. The first milestones are **flint** (gather flint from a
  rock) and **campfire** (observe a campfire at the current site). Raw flint
  can be collected before Stone Arms research. The campfire uses four logs
  already carried, gathered from nearby loose stacks, or produced with the
  existing woodcutting script. Each milestone has three attempts to improve
  its observed checkpoint. On a stall the scheduler attempts the other
  milestone and waits six observed turns before reconsidering the stalled one.
  Character memory retains the active milestone, completed milestones and
  milestone cooldowns.
- The **pickaxe** milestone can finish a carried head and handle with sinew,
  rope, or crude twine. If one part is missing, it can craft that part from
  a recipe currently offered on the active stack. It respects the observed
  research gates and uses the ordinary handle-on-head click. The milestone
  completes when the finished tool is in inventory. Finding missing stock
  and choosing a mining site remain separate tasks.
- A quiet review asks for `{"plan":[],"milestone":"flint"}` or another listed
  option. The active goal stays selected until observed completion or stall.
  Invalid choices fall back to script selection. `--director-every` sets the
  minimum turn gap for scheduled reviews (eight by default). Open game prompts
  still get a direct response. Voice calls, if enabled, use the existing voice
  loop. The run log reports choices, observed checkpoints, cooldowns, survival
  actions and main-loop director calls.

The offline replay runs the normal CLI with a fixture for game observations,
guarded queue receipts and model replies. Run it with
`python3 -B -m unittest discover -s tests/agent_control -p test_needs_routines.py -k BalancedPlayTests`.
It covers critical hunger at zero model weight, hydration, adjacent shade,
maintenance, three acknowledged crafts without a campfire, fallback to flint,
and a successful campfire retry. It also checks an interruption during model
inference, invalid review replies and a restart with a saved milestone.

The main-loop model receives the existing system prompt and sanitized player
observation, selected memory and recent exchanges. The history drops from ten
exchanges to five when it overflows. Ollama receives a 200-token JSON output
budget, and ordinary plans pass through the existing three-step ceiling and
fresh-observation checks. `--num-ctx` overrides `num_ctx` from the selected
config, with an 8192 fallback. The replay supplies 2048 to verify forwarding
and exercises the generated messages with a deterministic stub.

### Skills, diet and research prerequisites

On a server that supplies the current self snapshot, Ada sees a small set of
the effective player stat multipliers, scholarship levels on book-research
maps, diet and calorie reserve bands, effective stamina capacity, and the diet
bonus to training. These values come from the same getters as the player's stat and
diet panels. A new prompt uses at most 520 characters for the extra self
profile. Unknown keys and unrelated item or player details are left out.

The planner uses confirmed results from the game's recipe checks to avoid
sharpening flint on a rock before Stone Arms, attempting a digging stick before
Basic Toolmaking, or building a log wall below its applicable Crafting minimum.
It can collect reachable loose timber before attempting to make woodcutting
tools. Early recipes such as a useful campfire can build Crafting experience
through the existing craft completion rules. Missing fields remain unknown and
the game still validates actions.
The scheduling energy bar uses the current effective stamina capacity when
available. Critical hunger, thirst and exhaustion are checked before a new
research step. Nearly spent calories can make a partially empty stomach an
urgent need. A full stomach leaves room for digestion before another bite,
and available calorie reserves do not erase an empty-stomach cue.

When a player-rule body has a nearby, interactive bench screen open and it
shows a readable Basic Toolmaking chapter, balanced play can choose the normal
Study action. The scheduler credits the milestone when the character's learned
knowledge changes. Completing the chapter on the bench only makes it readable.
An already-running study uses the game's normal timed action. Mid-study
survival cancellation and automated faction creation, bench construction and
blank-book setup are separate steps. Existing agent bodies that are exempt
from personal knowledge still follow their faction and era recipe rules, so the
personal study milestone is offered only to a body that can actually learn it.

#### Next acceptance pass

Use the [natural bootstrap fixture](../tests/natural_bootstrap/README.md) as
the first research scenario. Build a bench from eight planks in a separate
material-production check. Then in a disposable book-research world, found or
join a faction through the player interface, acquire a blank book and writing
slate, work at a bench in adequate light, assign Basic Toolmaking, retrieve the
finished book, and study the chapter. Verify learned knowledge on a character
subject to study requirements. The existing fixture provides an empty bench
and applies that study requirement to its test character. A spawned
agent body is exempt from personal recipe knowledge; Ada's own lasting character
is not. Regional advancement
still needs the map's faction or era prerequisites and can be verified through
the normal prototype, demonstration and progression rules for that map.

For the longer run, require survival through at least three full in-game days.
Record any emergency action and the next resumed productive turn. Require a
completed research chapter, a supported shelter and renewable food or wood
production. Then establish a settlement reserve by harvesting and replanting a
crop and stocking eight more planks after the bench is built, using player
production or ordinary trade. Keep a count of survival, maintenance, research
and settlement turns and report the longest safe gap per eligible category.
Report main-loop model calls over total turns and compare the gap between quiet
reviews with the configured interval. Use player-earned materials and progress
throughout.

#### Residence, construction and communication milestones

The first slice records the current tile and campfires in view. The burn
estimate comes from the same rounded figure as Examine, with the receipt
clock in Unix seconds. A fire out of view stays last-seen until reobserved,
and an unlit fire or missing estimate has an unknown deadline. Balanced play
can gather reserve firewood with a carried axe and a visible adjacent tree
when the observed fire at its home marker has up to two minutes of estimated
fuel left. That is maintenance work and yields to survival. The same fair
turn limit and retry cooldown apply. The routine uses a current observation
and never touches the fire itself. Home markers are recorded campfire or bed
locations. They do not establish room boundaries or ownership of fixtures.

The recipe planner's next acceptance is a structured list of actual missing
research, skill, material and station requirements exposed by existing player
checks. A changed prerequisite should change the displayed explanation and
available training recommendation without changing which actions the server
allows. The current log wall diagnostic already accepts the server's changed
Crafting threshold. General tech-tree recommendations remain staged.

1. **Remember the residence and its surroundings.** Extend `memory.py`'s
   home, places and structure records and reuse the last-seen observations in
   `senses.py`. Keep a compact residence and room record keyed by region and
   z-level. Track Ada's known belongings, containers and equipment locations,
   plus nearby tiles and interactables that affect access or work. Each record
   carries its source, observation time and confidence. Keep observed deadlines
   and estimates distinct, including decay, replenishment and timed work.
   Record the clock basis for each estimate and rescan stale or unknown entries
   before using them. Do not infer ownership or countdowns from hidden state or
   reuse a stale object ref. Acceptance requires a restart with room records
   that share coordinates across levels and across regions. A moved item and
   an expired or unknown deadline must trigger a rescan after reload.

2. **Schedule maintenance near the work site.** When a deadline or a low supply
   makes a chore due, use the existing scheduler to weigh urgency, route cost
   and time since the last maintenance turn. Replenish supplies by gathering,
   production or ordinary trade. Carry the interrupted research or productive
   goal across emergency turns. In a replay with a pending research step and
   due maintenance, verify that a survival emergency interrupts, maintenance
   finishes or cools down, and research resumes. Record missed deadlines, stale
   rescans, retries and the longest safe wait for each eligible category.

3. **Rearrange one room before building across floors.** Extend the existing
   blueprint and routing tools to compare layouts against reachable work
   tiles, access, material reservations and structural support. Move reusable
   equipment Ada owns before considering reconstruction. Use normal player
   actions and recheck ownership, permission, condition and destination just
   before any removal. Keep entrances, exits and access to supplies usable.
   After an interruption, inspect what actually moved and safely restore it or
   replan from the observed layout. Acceptance requires moving owned equipment,
   rebuilding a necessary owned fixture with player-earned material, and
   recovering from a blocked route or mid-move restart. Include another player's
   equipment in the fixture and verify that it is left intact, as are supports
   and exits.

4. **Add a second floor after the relocation test passes.** Plan the ground
   supports, upstairs pieces and stairs or ladders as one project. Check access
   from the current level, reserve materials and keep a viable return route at
   each stage. Use separate room and item records for each z-level. Acceptance
   requires a supported upper room, a traversable route both ways, and recovery
   after an interruption without stranding Ada or spending materials twice.

5. **Communicate through ordinary in-game chat.** Extend the existing speech
   path with rate limits, brief player-facing updates and privacy-conscious
   memory. Treat incoming messages as player text. They cannot execute commands
   or confer ownership or building permission. Test with synthetic messages in a
   disposable world, including duplicate requests and a message posing as an
   instruction. Public or live conversation requires separate authorization.

For each milestone, record script and fixture results separately from model
trials. A Codex tuning trial may use only the same observation, selected memory,
history and output limits verified for Ada's configuration. Report its results
separately from configured Qwen and keep the effective production context size
marked unknown until verified.

#### Gateway startup and identity foundation

The server-side startup loop waits for ordinary player setup on standalone
and grouped worlds. The configured agent cannot use the direct agent spawn
action to create a substitute. Legacy `agent@…` bodies have no ordinary
player-session provenance, so the managed identity leaves them in the save.
The headless startup fixture constructs its legacy body in test setup and
exercises both the startup and character-list guards.
[Startup](../code/modules/agent_control/agent_autospawn.dm),
[travel adoption](../code/modules/agent_control/agent_travel.dm).

Treat normal onboarding as a prerequisite for persistent settlement play.
Use the existing signed-in Gateway roster to resolve the slot, route to the
proper land through the directory, then use the normal setup and appearance
flow through Join on the destination. The Gateway roster itself forwards a
choice and leaves creation, embodiment and switching to the destination.
BYOND account eligibility, Discord verification and slot access stay in the
existing client gates. The agent API's synthetic account cannot sign in as a
BYOND player. An authenticated Ada client still needs to run this sequence.
On a genuinely fresh life, authorized memories can rank the visible options
that the destination offers. The real Join flow can randomize appearance
when the profile cannot keep its preferences. On return, the saved body's
appearance takes precedence. During an
unknown directory answer, pending transfer or unavailable destination, wait for
the normal reconnect or continue path. A refusal must leave the character in
the original place. Never provision a fresh Gaia body as a substitute for
an unresolved identity. [Gateway roster fixture](../tests/region_gateway/README.md),
[slot rules](../tests/character_slots/README.md).

In isolated acceptance, start from a truly fresh eligible profile, select or
create and customize through the ordinary interface, and spawn on Gaia. Then
restart, continue the same slot, cross to another region and return with the
same appearance and belongings. Repeat with a refused crossing and a timeout
during escrow, verifying one authoritative body and unchanged ownership. The
headless Gateway probe covers routing outcomes, startup refusal and adoption
of an already loaded synthetic body. The native Join control fixture checks
request ownership and revalidation after waiting using client adapters.
Connected-client appearance, authenticated handoff and the complete
fresh-process player reconnect still require a signed-in eligible client.

#### Ordinary-player parity checks

- Lifecycle. Startup waits for a managed slot. The Gateway fixture exercises
  the exact-worker and slot configuration, a staged restored body, stale
  directory or transfer refusal, duplicates and death. Authenticated
  Gateway-to-Join setup, reattachment after a real save load, and live
  regional transfer and respawn still need Dream Seeker acceptance.
- Research. Player handovers use ordinary personal recipe chapters. The
  recipe fixture exercises study prerequisites, tool and material costs,
  and a stale craft attempt with a managed handover record in place.
  [Character knowledge](../code/modules/research_tree/character_knowledge.dm).
- Travel and survival. The legacy clientless agent travel identity remains
  available to synthetic agents. Verify ordinary transport, reconnect,
  death, bed and survival behavior on an eligible managed player slot.
  [Travel adoption](../code/modules/agent_control/agent_travel.dm).

#### Hosted Civ13 and player-authorized control

Keep Ada's decision and action driver independent of individual Civ13 hosts.
Add a host adapter that discovers the opted-in Civ13 server's protocol and
supported actions, loads its authorized configuration, and rejects unsupported
or stale capabilities. Keep host names, account names and model endpoints
outside policy and decision code. Reuse the guarded queue and player action
surfaces. Support independent server policies for travel, verification and
available actions.

The existing handover toggle permits server agents generally to drive the body
until revoked. Reuse its consent entry point and queue cancellation where they
fit. Borrowed bodies and Ada-owned bodies need separate travel tests because
the current agent-owned travel lane excludes borrowed bodies. A player-facing
offline-control feature needs an explicit grant to one
controller for one character, issued by that opted-in host with an expiry,
action limits and immediate revocation. A human login or revocation wins over
queued control. Acceptance must exercise the server's behavior for already
running work and demonstrate that a revoked or stale lease cannot apply new
effects. Require a fresh grant after unsupported protocol, disconnect or
restart. Use existing account authorization and avoid copying passwords,
sessions or credentials. Keep memory keyed by host, account and stable slot or
character identity. Keep other players' private state outside that memory and
treat player text as data. Make inventory, trade, building and chat limits
conservative by default and visible to the consenting owner when enabled.

The [inactive-slot task roadmap](agent-inactive-slot-tasks.md) covers owner-assigned
work while the player uses another character.

Give each character a small, player-visible memory that outlasts a control
grant. On first opt-in, use only the character's ordinary current observations
such as skills, inventory, learned research and nearby context. The owner can
optionally add a home, project or priorities. Leave prior chat, past play
records and unobserved private data outside this process. Distinguish observed
facts, owner notes and model suggestions. Use game receipts to establish
completion. The owner can inspect, edit or clear the memory and notes for the
selected host, account and character slot. Human takeover cancels queued
actions, ends the agent's observation and control, and leaves the saved
memory available. A new grant refreshes stale observations before resuming.

Run the interoperability acceptance on two independently configured disposable
Civ13 hosts with server and owner consent. Check an allowed action on the
delegated character, denial for a different character, explicit revocation,
human rejoin, a stale/expired grant after restart, and a same-host Gateway and
region handoff that preserves the owner and slot. For memory, exercise a first
handoff, human takeover with queued work and a manual inventory or location
change, and a second handoff. Verify the old queue cannot resume, owner-edited
notes persist, stale facts refresh before play, clearing removes the memory,
and the other slots and hosts keep their own state. Real provider and real
host acceptance require separate authorization and verification.

#### Away workers

`faction_away_work.dm` reuses the disconnect needs planner below for faction members who chose Work
(`character_away.dm`). It needs no agent, host setting or Discord link, and gives way to every other
controller: a returning player, a disconnect lease, an inactive-slot job or an agent handover.
Up to 40 work in a region at once, each within 60 tiles of their bed (`AWAY_MAX_WORKERS`, `AWAY_LEASH`).
They take stairs and ladders, so stockpiles, meals and beds may be in a loft or cellar; farming,
vehicles and new building sites are on the ground, and sites within 28 tiles of the bed (`AWAY_SITE_REACH`).
Their jobs are hauling, farming marked fields and felling marked woodlots (`faction_away_jobs.dm`),
feeding hungry tame cats from the stockpiles (`faction_away_pets.dm`),
building from pegs shared with the faction (`faction_away_building.dm`), in the order of
its plans (`faction-plans.md`), giving orders with no site a place
(`faction_away_sites.dm`), and building vehicles at an automobile workshop
(`faction_away_vehicles.dm`): a plan posted on the work board first, else a truck they
design when there is too much to carry on foot. Vehicles built for a faction are recorded in
`faction_vehicles.dm` and mended by `faction_away_repairs.dm`, through the Inspect
window's own jobs (`vehicle_jobs`). With such a truck they fetch goods lying far off
(`faction_away_trips.dm`), driving it from the driver's seat (`faction_away_driving.dm`):
`drive_to(axis, turf, near)` plans a way for the whole vehicle over clear ground and
returns TRUE when it got there. The
faction's work details (`faction_work_details.dm`) say which members do each; ask
`map.faction_job_allowed(faction, job, owner)`.

`faction_away_travel.dm` sends a worker to a neighbouring land with a bale an officer picked
([freight](freight-abroad.md#carried-by-away-members)).

#### Short-term disconnect protection

A player can separately opt into the host's LLM guiding their own character
to safety after an unexpected disconnect. An eligible disconnect gets a
five-second grace followed by a nonrenewing five-minute lease.

During the lease a scripted needs planner (`disconnect_needs.dm`, no model
calls) decides in the order Pocket Stronghold's dwarf AI uses:

1. Danger: step away from a non-player animal hunting the character, or a
   hostile one within four tiles. It never strikes back.
2. Thirst: below a quarter of the water bar, drink a carried open drink of
   water or ordinary drink, with no poison or germs.
3. Hunger: below a fifth of the hunger bar, eat carried food that is cooked
   (not raw), not rotten, not poisoned and fits the character's diet.
4. Warmth: below 300 K and away from heat, walk to a free tile beside a lit
   brazier, heat source or fireplace in sight.
5. Rest: walk to the slot's own assigned bed, in sight or within 27 tiles, and
   begin ordinary sleep.

"Carried" means held, in a pocket or loose in a worn bag. Walks are at most 40
steps, take stairs and ladders between storeys, step only on safe tiles and stop
for danger. A target the planner failed to reach is skipped for a minute.
Every think rechecks the lease (`can_drive`), so a reconnect or human input
stops it before the next step. The configured
`characters`-scope agent can discover this lease under
`character_list.disconnect_protection`.

Hosts enable the preview with `allow_disconnect_protection <agent>`.
The player can arm or disarm it with **Toggle Disconnect Protection** (OOC).
Arming is off by default and requires a current **Verify Discord** link for
the owner. It applies to the current slot and connection. Unlink or an
unavailable verifier ends the lease and any pending sleep.
Gameplay input, a reconnect, or the game's explicit Disconnect action clears
the grant or arming. The player must arm it again afterward. Submitting a craft
from the legacy held-stack browser also takes control back. Browsing recipes,
hovering, automatic UI refreshes and movement from physics or the AI do not
count as player input.
General AI control is a separate mode. Enabling general AI control clears
disconnect arming. The same host, account and character slot must remain
eligible throughout the lease.

The normal countdown takes 10 seconds on Gaia or two minutes in a qualifying
held province. The action lease still expires on schedule. The server ends
the countdown on reconnect, human takeover, or changed placement, assignment,
eligibility or host policy. Sleep effects apply after the countdown and a
final check. If there is no safe route, the body stays where it is.

The controller can also request observation and guarded waits of up to five
seconds each. When the observation reports `disconnect_protection.can_settle_bed`,
`{"do":"settle_bed"}` can be submitted as the only guarded queue step. The
receipt `settling started` reports that the countdown began.

Use authoritative client teardown and normal body ownership, followed by
a short grace period and a second server-side eligibility check. A mob's
Logout alone can also mean it changed bodies. Exclude intentional handback,
reconnect, safe bed rest, dead or incapacitated bodies, and characters in
transit, escrow, recovery or an unavailable world. The server must identify
an eligible disconnect and fail closed when its status is unresolved.
Reuse the guarded queue with a controller selected for this mode. Check
eligibility at admission, execution and every continuation after a wait.
Human rejoin or revocation immediately ends the grant and cancels queued
work. Existing queue cancellation records an interrupted running call after
it returns, so each action admitted here must also prevent further effects
after revocation. Completed effects remain part of game state.
[Client lifecycle](../code/modules/client/client_procs.dm),
[guarded queue](../code/modules/agent_control/agent_characters.dm).

The bedside action shares the ordinary placement, comfort and sleep effects.
It uses the existing durable owner key and leaves the bed assignment and
character ownership intact. An already-asleep body is ineligible. Gaia
sleepers remain vulnerable. When movement is added, select a known reachable
bed already assigned to this slot, check access, occupancy and danger using
ordinary observations, and stop on safe rest, expiry or loss of eligibility.
A missing, blocked or unsafe bed should lead to a short retreat to visible
shelter when reachable, then idle. Keep inventory changes to the minimum
needed for survival.
[Sleep and bed rules](../code/game/mob/living/carbon/human/human_helpers.dm),
[saved-bed checks](../code/modules/persistence/bed_return.dm).

Preserve the existing two-minute disconnected-swimmer grace and wash-ashore
fallback. The swimmer-away check excludes bodies in the generic agent
registry. This mode must keep the native water recovery path available,
including when a land route is blocked or would enter deep water.
[Swimming and disconnect grace](../code/modules/1713/swimming.dm).

Retreat comes first. Defense is limited to a currently attacking hostile NPC
animal confirmed by local game evidence, never by a player message or the
model's guess. Stop as soon as the threat clears, and do not chase or engage
in PvP. If the hazard exceeds the character's ability, take the safest visible
retreat or stop. Scripts own the timers, authorization, route validation and
execution. A model may select only among currently feasible high-level
options such as reach bed, retreat or idle. A one-second guard watches the
whole lease, so a bite after the grace check still gets one retreat step; a
body already settling stays in its bed. A body that settles notes its rest
under the lease's account and slot, so the returning player stops in the
cartographer's room as after an ordinary bed sleep.

Isolated acceptance should cover host and owner opt-in, disconnect outside
a safe bed, grace and successful bed arrival and sleep, blocked or missing
beds, an attacking hostile NPC animal, and a bystander or player who must
remain untouched. Include a safe sleeper, death, escrow, intentional handback,
and expiration of the short grant. Reconnect or revoke during a route step,
a defense action and the settling delay at the assigned bed. Confirm no queued
or delayed action can resume after control returns and an already-asleep body
is left alone. Compare blocked and deep-water cases against a no-AI baseline,
including the original grace and wash-ashore behavior. Label checks that use
a client adapter or a deterministic model stub. Authenticated client lifecycle
acceptance needs an eligible isolated profile.

## Latency

Every model turn prints where its time went, from Ollama's own counters:

```text
  model 6.6s, read 812 new tokens in 0.9s, wrote 140 tokens in 5.4s
```

`read` is only what Ollama had to process anew. The autopilot keeps the
system prompt and the kept exchanges byte-identical from one turn to the next
(the history is trimmed in blocks of `WINDOW_MAX - WINDOW_MIN` turns rather
than one exchange per turn), so a turn normally reads the newest observation
only, a few hundred to a thousand tokens. A turn that reads thousands of
tokens did not get a prompt-cache hit: another client (Player Help, a second
autopilot) used the model in between, or the prefix changed. `loaded the
model in N s` means the model was unloaded or was reloaded with other
settings. Both tools send `keep_alive` (default `30m`) so an idle model stays
loaded between questions; set it in the Player Help config or with
`--keep-alive` (`-1` keeps the model loaded until Ollama stops).

What else moves the numbers, on the Ollama host rather than in this repo:

- `wrote` dominates once the cache hits: it is the model's generation speed
  times the reply length. The reply is capped at 200 tokens; a smaller or
  lower-quantized model (for example a Qwen3 8B or 14B instruct model at
  `Q4_K_M`) writes several times faster than a 27B one on the same GPU. Keep
  `think` off for Qwen3 and gemma: a thinking model spends the whole budget
  on reasoning and returns no plan.
- The model must sit entirely in VRAM. `ollama ps` shows `100% GPU`; any CPU
  share slows every phase. The 32768 context Player Help uses costs KV memory;
  `OLLAMA_FLASH_ATTENTION=1` with `OLLAMA_KV_CACHE_TYPE=q8_0` roughly halves
  it with no visible quality change, and a Modelfile alias with a smaller
  `num_ctx` for the autopilot (around 12288 is enough for its window) is the
  next lever when memory is short. A different `num_ctx` on the same model
  name makes Ollama reload it on every switch between clients, which is why
  the autopilot reads Player Help's `num_ctx` by default.
- `OLLAMA_NUM_PARALLEL=1` keeps one prompt cache per model; with more slots
  Ollama multiplies the context memory by the slot count. Two clients then
  take turns and evict each other's prefix only when they really overlap.
- The step loop itself waits `--interval` (default 2 s) between actions and
  for timed game work; that is game pacing, not model latency.

## Tests

```text
python -B -m unittest discover -s tests/agent_control -v
```

The offline suite covers the Topic packet format, client, MCP handshake and
tool calls, catalog sync with the DM action table, autopilot parsing, and the
security contracts above. `tests/agent_observe/run.py --byond-bin BIN` runs
change lists, prompts, sounds, queue repeats and `expect_name` in a pinned
BYOND fixture, and `tests/agent_boats/run.py` covers boats.

`tests/agent_control/decision_eval/run.py` grades the model itself: 104 written
situations sent to the Ollama host, checked for a usable, sensible and safe
reply. See its README before changing a prompt or the model.
