# Per-use divine approval foundation

Scope: a server-only, runtime-only authorization state machine.
Publication is authorized in public source; in-game discovery remains restricted
to eligible players. This foundation does not implement that presentation layer.
Stop after opening a draft PR and reporting exact-head checks; no merge or deploy.

The approval foundation adds no UI, prayer routing, magic effect or feature activation.
The journal slice below is separate from that approval foundation.
The approval and ritual datums are included in civ13.dme for full-game compiler
coverage. No production object creates a covenant or request, so this is a
reviewable foundation, not an implemented player feature.

Each requested use requires its own explicit deity-operator approval. Granting
knowledge alone is not sufficient. Request fields and the effect/cost scope ID
must be created by a trusted server adapter, never populated from browser data.
The same client, body, origin tiles, covenant revision, spell and target are
required when consuming it. Current mismatches, revocation, expiry and second
consumption fail closed. Checks are snapshots, not a lifecycle event history:
moving out and back or temporarily losing then regaining a role/client can be
invisible unless the adapter invalidates the covenant revision on that event.
Integration MUST invalidate on movement, logout/body switch, role/operator change
and every region-transfer boundary, including returns to the same coordinates.
These runtime objects do not survive restart. No lifecycle hooks are added here.

The future adapter must validate gameplay eligibility/resources and perform
consume, charging and effect dispatch without sleeping between them. This file
is not a resource transaction engine and must not be represented as one.
Operator disconnect currently invalidates approval; persistent approval while an
operator is offline is intentionally unsupported. Denied/consumed requests must
be retained by the future audit owner as needed, then explicitly qdeleted.

## Verification

Run `python3 -m unittest discover -s tests/divine_approval -v` for structural
contracts. These source checks are not runtime or gameplay proof.

`probe.dm` defines a native behavioral probe procedure with stubbed connection/
authorization boundaries; it is not a standalone world and does not invoke
itself. A reviewed isolated harness must include it and call
`divine_approval_probe()` instead of normal world startup. Compile with the pinned
compiler after the game, following the isolated-fixture guide. Do not simply
launch a full game with this file appended. It must not run without OS-level
initial-bind and outbound-network containment. This task does not authorize
launching the existing unrestricted native runner.

## Remaining integration gates

- Durable deity/covenant identity, server-owned permission assignment and revoke.
- Per-use beseeching inbox, all-god channel, divine-name alerts and direct reply.
- Antagonist/secret-society rules and initiated-only projections without concrete
  confirmation for outsiders. Generic failures must not falsely claim progress.
- Cipher advancement books: server-side authorization before plaintext/content
  projection and every progress write. Mathematicians may recognize or attempt
  the cipher without magic eligibility or progress. No client-hidden plaintext.
- Influence from active followers, including unaware faction subordinates,
  contribution caps, persistence and exactly-once transfer.
- Native channel tests, real-client visibility and audit tests.

## Ordinary-book sealed ledger slice (2026-11-14)

`journal.dm` is included in the game and adds no new item type. Every ordinary
book retains its original appearance, name, description, inventory behavior,
writing, copying, printing and research interfaces. Optional sealed advancement
entries live separately from public `dat`, written pages and research chapters.
The existing content reader requests an authorized projection only; outsiders
receive exactly the prior public content, with no marker, count or extra menu.
Ordinary copies reproduce public content only, not sealed entries or permission.
A copy is not a new covenant or source of magic power. Destruction still destroys
the physical book; this slice is not an authoritative character progress store.

The default `can_read_divine_journal()` hook returns FALSE for everyone, including
admins. There is no provisioning UI, automatic journal creation or grant.
Integration with durable character initiation and progression is unfinished;
this is safe ordinary-book groundwork, NOT a playable magic research system.
Do not replace the hook with possession, a password, browser data or account-wide
staff privilege. Bind eligibility and revocation to the actual character.

The server-only `record_divine_advancement` API stores at most 32 entries with
80-character titles and 1024-character notes. Reads/writes recheck authorization.
Plaintext is HTML-escaped and only projected after that check. It never enters
ordinary cipher, copying, printing, study, chapter or public Atlas data. Writing
an entry does not teach, request, approve or cast a spell. Physical ledger data
uses ordinary item persistence; native save/load acceptance remains unverified.
Already disclosed text cannot be erased from a former reader's memory/window.

The latest requirement that magical gear look and behave like ordinary gear
superseded the initial standalone-journal prototype. No special journal subtype
or conspicuous deciphering interaction is published. The following are deferred:

- Durable initiation, character progress, patron ownership and revocation.
- A cipher-writing facade shared with ordinary books: mathematicians can attempt
  interpretation without gaining sealed knowledge or being told it is impossible.
  Existing normal ciphers gain real progress and show chapter metadata, so they
  cannot safely be reused unchanged for this purpose.
- Revealed chapters, material costs and advancement events from actual gameplay.
- Per-use spell requests, immutable effect/cost scopes and approved dispatch.
- Channelled group rites, participant validation and interruption handling.

Run `python3 -m unittest discover -s tests/divine_approval -v` for source contracts.
`journal_probe.dm` provides DM assertions with a test-only initiation override;
include after `probe.dm` in a reviewed isolated full-game fixture and explicitly
invoke `divine_journal_probe()`. Neither file is a runner or network sandbox.
No unrestricted native launch is authorized. Real-client UI, lifecycle revocation,
save/load and regional transfer are still acceptance work, not passed checks.

## God's book (`code/modules/divine/divine_book.dm`)

Included in the game build; the verb lives in `code/modules/admin/verbs/divine_book.dm`. Staff playing a god use the admin verb Write God's
Book to write that god's one original and hand it to a player (or drop it where
they stand). While an original of that god (matched by name, ignoring case)
exists anywhere in this world, including restored from a save, another cannot
be written; burning, destroying or deleting it frees the god to write a new one,
and staff are told when it is gone. The verb waits while a save runs or a load
is still restoring characters. Players can copy the original with a printing
press or a monk, which makes an ordinary book containing only public pages.
Ordinary writing, research, cipher and page-removal interactions remain unchanged. `test_divine_book.py` guards these rules from source.


## Ordinary-book confidentiality correction (2026-11-14)

The original-book subtype remains only for durable registry compatibility. It
inherits ordinary book appearance, examination and editing; new originals do not
label the author as a deity. Staff choose a mundane public title and optional
public pages separately from private contents. The latter are saved outside
`dat` and `written_pages` and shown only through the fail-closed initiation gate
introduced in #5154. Until that service is implemented, nobody can read them.
This change does not enable spells or grant initiation.

On `after_load`, an older original preserves both legacy `dat` and a copy of
`written_pages` in private saved fields before clearing their public projection.
The saved migration flag makes this one-time, preserving subsequent ordinary
writing. Only exact automatically generated author/description values are
cleared; chosen cover titles and other metadata are not rewritten. Legacy HTML
is escaped for private display. Ordinary printing, monk copying and torn pages
copy public material only, never private notes or original status.

Already distributed ordinary copies and text already read cannot be recalled or
identified reliably. Staff must inspect old chosen titles separately if they
reveal secrets. Live migration, native round trips, regional transfer and client
rendering remain unverified; no operational migration is performed by this PR.
## Wizard gear stays ordinary (`test_mundane_gear.py`)

Val's rule (2026-11-14): on persistent worlds a wizard's gear must look like
ordinary items to everyone (name, description, sprite, examine text). Magic
comes from the wizard, not from a unique item type; a sharpened stick can serve
as a wand, and any decoration on it is a cosmetic change anyone can make to any
item. The only exception is a god's original book.

Audit at the time of writing: no wizard gear is reachable on persistent worlds.
Wands, wand parts, robes, potions, brooms and magic swords belong to Wizard Boy
and a few fantasy round maps, and every drop of a wand part from ordinary
objects (tables, beds, branches, pigeons) is gated to Wizard Boy. The test keeps
it that way: no magic-module type on persistent-world maps (`maps/nomads`,
`maps/sea`, `maps/space`) or in crafting recipes, magic recipes stay on Wizard
Boy, and code outside the module only creates magic gear behind a Wizard Boy
check or in the listed round-map files. Run
`python3 -m unittest tests.divine_approval.test_mundane_gear -v`.

## Group channel contract (2026-11-14)

`ritual.dm` extends one approved request rather than issuing a second token. It
copies an explicitly enrolled roster (proposed prototype: leader plus two to
seven other conscious, connected players), locks their session/body/origin and
an ordinary held focus, and requires same-z visibility within at most three tiles.
These counts, radius and a default 30-second channel are balance proposals, not
user-mandated final values. No special magical item identity is introduced.
NPC crowds, disconnected bodies and duplicate sessions are rejected. Enrollment
is an adapter obligation: proximity alone never consents a player to a rite.
Unaware followers can join a mundane-facing ceremony without learning its purpose.

`start_channel()` needs explicit prior approval with enough lifetime remaining;
it never refreshes the original expiry. `consume()` checks elapsed channel time,
current context and the parent's exact-target/scope, approver and single-use
checks. It does not charge slots/resources, heal, harm, or dispatch any effect.
There is no per-frame loop or timer. A future bounded scheduler must call
`current()` and send `invalidate_channel()` on movement, hand change, logout,
body switch, role/covenant changes, incapacitation, transfer and save boundaries.
Snapshot polling alone cannot detect leave-and-return between observations.
Pending/channelling/approved state must never be restored after restart.
The adapter owns cleanup of terminal requests and retains audit evidence first.

`ritual_probe.dm` supplies optional actual-DM assertions with stubbed connection
boundaries; include after `probe.dm` in an authorized isolated fixture and invoke
`divine_ritual_probe()`. Its manual clock-boundary assertion is not a duration or
scheduler measurement. No native fixture is launched by offline tests or CI
admission in this change. Full-game compile covers the production types only.

### Playable integration and initial spell plan

The ledger is not authority to cast; initiation, patron-granted learning and
per-use permission remain independent. Build the shared adapter before effects:

1. Resolve a durable character/covenant and a learned invocation server-side.
2. Select target and, for a rite, explicitly enrolled participants and held
   ordinary focus. Freeze effect version, intensity, duration and cost in the
   server-generated scope specification shown to the patron.
3. Patron approves that one request. A different roster, target or cost needs a
   new request. Never expose hidden details to unauthorized reader projections.
4. Start the channel, hook all cancellation boundaries, and check legality/costs.
5. Revalidate, consume permission, charge resources and dispatch synchronously
   without a yield. Failure after consumption cannot silently refund permission.
   Add idempotent effect/audit receipts before connecting persistence or recovery.

Proposed first invocations (none implemented by this PR):

| Invocation | Effect and delivery | Limit |
| --- | --- | --- |
| Mercy | Touch-channel modest pain/exhaustion relief | Not injury repair, organ regrowth or resurrection |
| Affliction | Short visible-target weakness/pain | Bounded duration/magnitude, ordinary symptom messages |
| Omen | Patron-authored private clue | No automated omniscient tracking or secret fact lookup |
| Vigil of Recovery | Group channel around one patient | Bounded support through existing recovery rules, not universal cure |

One spell slot plus fatigue and qualified rest recovery are initial cost
proposals. Recovery belongs to character state, not book replacement/copying.
Keep ordinary Wizard Boy spells separate: their public names, projectiles,
`revive()`/`gib()` and unrestricted dispatch violate this system's constraints.
Disease rites require later immunity, treatment, contagion, offline protection
and persistence tests. Weather rites need capped footprint/lifetime and actual
moving-storm validation. Book-burning rites additionally need provenance and
anti-copy farming; destroyed physical books cannot be implicitly refunded.

## Casting on persistent worlds (`code/modules/divine/covenant.dm`, #5142)

The adapter that makes the foundation playable. Staff use the admin verb
Divine Patron to speak as a god (runtime claim, per staff member), initiate a
character, teach or take back invocations, release followers, list followers
and re-post pending prayers. An initiated character gets the Beseech verb; no
one else has it. Saved on the character: `divine_patron`, `divine_known`,
`divine_slot_spent` and `divine_spent_realtime`. Covenants, requests and vigil
membership are tmp and excluded through `persistence_runtime_var`.

Each Beseech builds a fresh covenant and one request (a ritual request for the
vigil) and posts Grant/Refuse links to the god's online claimants. Nothing
happens without that click. Moving, logging out, a body change or transfer
breaks a pending prayer or vigil. Granting rechecks, consumes, charges and
applies in one synchronous call (`divine_dispatch`). Costs: a held stick
(`/obj/item/weapon/branch`) as focus, one item used up from a worn belt pouch,
energy, and one invocation until the follower sleeps and wakes (or an hour of
real time passes). Effects are bounded: Mercy eases pain and restores some
energy (adjacent), Affliction adds pain and drains energy (visible, 7 tiles),
Omen delivers one private line the god writes, Vigil of Recovery heals 15
brute and 15 burn on a patient after a 15 second vigil kept by the leader and
two to seven others who agree.

Followers can read sealed advancement notes; a god's original book shows its
private text only to that god's own followers.

Not verified in a live client: the prompts, links, timings and effects.
`test_covenant.py` guards the structure from source.

## Travel between regions

`test_travel_faith.py` checks that the character's religion and everything a
god gave them ride the region travel payload
(`code/modules/persistence/region_travel_faith.dm`, the `faith` and `divine`
blocks): faith, clergy rank and title; patron, taught invocations, uses needing approval, policy version and
spent slot; apostate state; attunement and communion rests; a granted true form.
Repository ids and altar spots wait under the region they stand in and come
back when the character returns there. `travel_faith_probe.dm` sends a body
there and back through `region_travel_payload`, `region_travel_decode` and
`region_travel_build` (15 checks):

```sh
python3 -B -m unittest tests/divine_approval/test_travel_faith.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/travel_faith_probe.dm 300
```

## Pantheon

`test_pantheon.py` checks the pantheon (`code/modules/divine/pantheon.dm`,
Divine Patron > Pantheon in `code/modules/admin/verbs/pantheon.dm`): shared
pantheon and divine log files, fixed domain, ethos, sigil and colour lists, the
`config/god_balance.json` kill switches, and the hooks in identity, faiths,
covenant and Divine Sight. `pantheon_probe.dm` runs the records natively
(36 checks): existing divine names becoming records, domains in the Pray list,
sleeping after 30 days and waking, relations (rival alone, allied and feud by
both, a holy war's feud), one staff member per god and handover, fallen gods
leaving the Pray list with their faiths in grace and gifts dormant, restore,
public lines without players, and the capped log:

```sh
python3 -B -m unittest tests/divine_approval/test_pantheon.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/pantheon_probe.dm 300
```

## Divine voice

`test_divine_voice.py` checks the divine voice (`code/modules/divine/divine_voice.dm`):
Speak to the faithful (admin rights, the god's own claim, the `voice` kill
switch, 6 a day counted in the shared pantheon file, logged), delivery to
followers only, never to Discord (cross-region lines ride the admin chat ring
as already posted and are taken out before admin chat handling in
`region_asay.dm`), the pantheon channel and the name alert hooks in `say.dm`
and `pray.dm`. `divine_voice_probe.dm` runs it natively (24 checks):

```sh
python3 -B -m unittest tests/divine_approval/test_divine_voice.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_voice_probe.dm 300
```

## Divine reserve and favour

`test_divine_favour.py` checks the divine reserve and favour
(`code/modules/divine/divine_favour.dm`): the reserve in a shared file, fed
only by 20% of temple feeds (`ward_refill`) and offerings at faith altars, at
most 1000 a day; the four favour and disfavour tiers (25/75/200/500, at most 3
high a day per god) and their refusals (persistent worlds, verified players,
no staff, alts, custody, disfavour only on the god's own); the effect hooks
(mood, learning, hunger, damage, stats, examine) and region travel.
`divine_favour_probe.dm` runs it natively (67 checks):

```sh
python3 -B -m unittest tests/divine_approval/test_divine_favour.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_favour_probe.dm 300
```

## Avatars and defiler marks

`test_divine_avatar.py` checks avatars (`code/modules/divine/divine_avatar.dm`):
taken from Divine Sight on holy ground of the god's faiths (300 from the
reserve, once a day, one at a time, persistent worlds only), never saved (a
save sends every avatar home through `practice_rooms_close_for_save`; no magic or repositories), never dying (slain, it vanishes
before any death handling in `death.dm`: the god pays 300 again, takes no
avatar for a day and the slayer carries its defiler mark for 14 days), dropping
everything it held when it ends, and marks travelling between regions.
The same probe covers the weather and sickness rites
(`code/modules/divine/divine_rites.dm`, source checks in
`test_divine_favour.py`): rain, tempest, heat wave or a clear sky over a
temple or holy site of the god's faiths, lifting a sickness, or a flu on those
the god may curse; paid from the reserve, 3 a day. It also checks the avatar's
chosen look (`divine_avatar_look.dm`): body, skin, hair, hair colour, beard and
eyes kept in the pantheon record, from the game's own styles.
It also covers the avatar's touch (`divine_avatar_touch.dm`): healing and
blessing within reach at a daily cap, domain acts at half cost while it walks,
and no faction, house or vote.
`divine_avatar_probe.dm` runs it natively:

```sh
python3 -B -m unittest tests/divine_approval/test_divine_avatar.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_avatar_probe.dm 300
```

## Trials, promotion and Champions

`test_divine_trials.py` checks `code/modules/divine/divine_trials.dm`: trials
posted to the god's own faiths (at most 3 open each, 14 days, logged), progress
only for verified members (offer, worship, pilgrimage, burial, house, judged;
hooks in `divine_favour.dm`, `faith_worship.dm` and `death_burial.dm`), rewards
(faith points past the daily cap, favour paid from the reserve, a rank step),
direct promotion that never touches the head, and one Champion per god whose
Echo your god verb only the Champion sees. Saints (PR 7, `divine_saints.dm`):
a god raises its fallen Champion or a martyr of its faiths' offerings (at most
5); the faithful pray to "Saint <name>, of <god>" and the god answers; altars
name them; the record keeps no account. `divine_trials_probe.dm` runs it
natively (37 checks):

```sh
python3 -B -m unittest tests/divine_approval/test_divine_trials.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_trials_probe.dm 300
```

## Holy wars, defiler marks and the restore rite

`test_divine_war.py` checks `code/modules/divine/divine_holy_war.dm`: holy wars
between rival gods (at most 7 days, one at a time, 14 days' pause), enemy altars
broken and repositories drawn excused from taboo during war and counted as
sites taken, the outcome (+1 might score for 30 days, 10% of the loser's
reserve, 30 days' feud), defiler marks outside war (altars and temples), ruins
and the 60-second restore rite, and Champion challenges that cost no death
legacy. `divine_war_probe.dm` runs it natively (27 checks):

```sh
python3 -B -m unittest tests/divine_approval/test_divine_war.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_war_probe.dm 300
```

## The God role

`test_divine_god_role.py` checks `code/modules/divine/divine_god_role.dm`: the
`God` rank in `SQL/admins.txt` and `config/admin_ranks.txt` gives no admin datum
and no staff rights, only Divine Patron and Divine Sight for the god staff gave
the player. Divine tools check `divine_rights()` (admin rights or the God role);
staff-only tools keep `R_ADMIN`; a God-role player never sees keys, karma, the
pantheon roster, bound spirits or the Admin Map. `divine_god_role_probe.dm`
runs it natively (24 checks):

```sh
python3 -B -m unittest tests/divine_approval/test_divine_god_role.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_god_role_probe.dm 300
```

## Offering of the self (rite core)

`test_offering.py` checks `code/game/mob/groups/faith_offering.dm` (public
religion, docs/ritual-offering-plan.md PR 1): clergy of the faith on another
account lead the rite at an altar, the offerer confirms twice around a vigil,
the offering is written to the shared player records before the character
dies, the death legacy keeps nothing (marked `offered`, no weakness), and
revival (`body_unrevivable()`) is split from burial (`body_unburiable()`). Offering
rank (PR 2) gives every later character of the account +4% learning per
offering, up to rank 5, and the Devoted accolade. `offering_probe.dm` runs it
natively (67 checks). The heir (PR 4): the offerer may name a member of the
faith present, who studies 1.5 times faster for 7 days; the blessing travels
in the faith block. What a god gains (PR 3, hidden, `offering_favour.dm`):
only a god that sets "I accept offerings of the self" gets temple charge (cap
25% of the temple) and a martyr in its might. Unwilling offerings (PR 5,
hidden, `offering_unwilling.dm`): clergy may offer a helpless person; cause
`sacrificed` costs double a killing on return, the taboo act
`unwilling_offering` no stance excuses, a sanctioning god gains half the
temple charge, and a court's death sentence carried out this way feeds an
accepting god in full with no taboo. Memorial funerals (PR 6, public,
`faith_memorial.dm`): the offered body's memorial is buried with the usual
levels; the rite feeds the temple and gives mourners of the faith a point, a
feast completes the funeral, the grave names the offered character, and
nothing returns to the account.

```sh
python3 -B -m unittest tests/divine_approval/test_offering.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/offering_probe.dm 300
```

## Domain acts

`test_divine_domains.py` checks `code/modules/divine/divine_domains.dm`: one act
for each of the eighteen domains, priced in `config/god_balance.json`
("act_costs", 3 a day, kill switch "domains"); every act refused, paid and
logged through one path; ethos prices; matching domains halving the old rites;
domains kept for 30 days; and each hook in the weather, crop, fire, fishing,
fight, craft, study, carry, name and corpse code. `divine_domains_probe.dm`
runs it natively:

```sh
python3 -B -m unittest tests/divine_approval/test_divine_domains.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_domains_probe.dm 300
```

## The god's window

`test_god_window.py` checks `code/modules/divine/god_window.dm`, the panel that
Divine Patron opens: every tool the old list had is still reachable, staff
tools stay staff-only, buttons are matched against what is really there now
(followers, waiting requests, gods), and prayers and news redraw it without a
timer. `god_window_probe.dm` builds every tab natively, without a client:

```sh
python3 -B -m unittest tests/divine_approval/test_god_window.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/god_window_probe.dm 300
```

## Dreams, omens and prophecies

`test_divine_portents.py` checks `code/modules/divine/divine_portents.dm`: one
gate and one payment for all three, dreams kept in the shared record until the
follower next wakes (away or in another land), omens that name no god to
strangers, and prophecies that can only be declared fulfilled before their
date. `divine_portents_probe.dm` runs it natively:

```sh
python3 -B -m unittest tests/divine_approval/test_divine_portents.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_portents_probe.dm 300
```

## Relics

`test_divine_relics.py` checks `code/modules/divine/divine_relics.dm`: one lasting
object in a follower's hand made holy, its history kept by name in the shared
record, a small favour for its bearer, whole-item travel, and its count in a
holy war. `divine_relics_probe.dm` runs it natively:

```sh
python3 -B -m unittest tests/divine_approval/test_divine_relics.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_relics_probe.dm 300
```

## Alliances and the council

`test_divine_alliances.py` checks `code/modules/divine/divine_alliances.dm` and
`divine_council.dm`: pledges that pay half of an ally's acts, joint trials,
joining an ally's holy war, and the weekly vote of the gods with its rules.
`divine_alliances_probe.dm` runs them natively:

```sh
python3 -B -m unittest tests/divine_approval/test_divine_alliances.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_alliances_probe.dm 300
```

## Rising to godhood

`test_divine_rising.py` checks `code/modules/divine/divine_rising.dm`: a Champion
who has served long enough is called by its god, answers with a name and a
domain, and becomes a minor god only when staff approve, with one domain, a
small reserve and no staff rights. `divine_rising_probe.dm` runs it natively:

```sh
python3 -B -m unittest tests/divine_approval/test_divine_rising.py -v
python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_rising_probe.dm 300
```
