# Taboo magic

Status: **plan, not built.** Written 2026-12-01 against master `665d8264`.
Val asked (2026-12-01) for taboo magic where completing certain acts unlocks
more options in a skill tree. This document does not authorize merging,
deployment, live-server work or feature activation; each phase below is its
own PR once Val approves building. Magic is a hidden mechanic: every PR in this
plan leaves the `Changelog:` line blank and nothing goes in the wiki or the
public Crafting Atlas. Mechanics take inspiration from "taboo skill" and "curse
series" ideas in fiction; every name, path and power here is original.

## Summary

Taboo magic is a hidden second tree on the existing magic skill. A character
who commits a forbidden or costly act is offered a threshold the next time they
wake, and accepting it unlocks a power on one of five paths. Every threshold
and every strong power adds Stain, which turns the world against the character,
so the power is real and so is the price. Magic of every kind is strongest in
lands whose era is lowest, which sets magic users against science.

## Who can walk it

Any follower of a god can walk it, and so can apostates and renounced
followers, who keep their taboo progress. It works only on persistent maps and
needs `magic_allowed()` and `verified_discord_id()`.

Characters who are not yet followers still have their acts counted and earn
the matching titles, silently: no stir, no offers, no journal lines, so
ordinary players see no hint of it. Anti-farming rules apply the same way.
When that character becomes a follower, their sealed journal shows the titles
they already hold, and the thresholds their past acts qualify for are offered
on their next waking (still subject to magic gates and waits). Stain only comes
from accepting thresholds and using powers, so a non-follower never carries it.

- **Rides the magic skill.** No new stat. Each threshold has a magic-level gate
  (20 / 40 / 60, matching the repository tier gates), and accepting one grants
  a small `adaptStat("magic", ...)` with a `taboo_<node>` variety key.
- **Discovery is in fiction.** When an act counts for a follower, the character
  feels a one-line stir in chat (no mechanic named). On their next
  sleep-and-wake (`divine_rested()`), a threshold is offered with
  `player_alert`: Accept, Refuse or Not yet. Refused thresholds can be offered
  again after the next qualifying act.
- **The record is the sealed journal.** Accepted thresholds, titles and powers
  are written as lines in the character's sealed journal (journal.dm),
  readable only by them. No new HUD or window.
- **Powers are verbs.** Each unlocked power becomes a hidden verb beside the
  existing Beseech list, labelled as a whisper rather than an invocation. It
  never needs a god's approval (see Grant permissions below).
- **Kill switch.** `config/taboo_balance.json` has `enabled` plus per-path
  switches. Staff get Divine Patron > List the stained (stain band,
  thresholds, titles, recent acts), and every act and power use is logged.

## Acts

An act counts only when the game can see it happen, through a hook the base
code already calls, and each act feeds one path. Counts are per character; the
anti-farming ledger is per account.

| Act | Feeds path | What counts | Hook it rides |
| --- | --- | --- | --- |
| Killing the helpless | Severed Thread | Killing another player's character who was restrained or asleep (not merely knocked down in a fight), outside a court sentence | Human death, using the last attacker and the victim's restraint state |
| Kinslaying | Broken Vow | Killing a member of your own faction, or a follower of your own god | Human death, faction and patron check |
| Renouncing your god | Broken Vow | Completing the Renounce kneel | `arcane_renounce()` finish |
| Breaking a sworn deed | Broken Vow | Defaulting on a court judgment or fleeing a served sentence (after the law plan lands) | Law plan sentence and judgment hooks |
| Opening a grave | Open Grave | Uncovering a grave that holds a body you did not bury | `/obj/structure/religious/grave/uncover_grave()` |
| Bargaining with the dead | Open Grave | Communing with a lingering spirit and making a bargain (spirit must agree) | arcane_spirits.dm Commune |
| Eating the forbidden | Gnawing Hunger | Eating human meat | Food eaten, meat type check |
| Enduring starvation | Gnawing Hunger | Surviving 30 real minutes at zero nutrition or hydration | Life tick, rate-limited |
| Surviving poison or plague | Gnawing Hunger | Recovering from a serious poison or illness without treatment | Illness and poison recovery |
| Desecrating an altar | Stolen Fire | Breaking or undedicating another god's altar | arcane_altars.dm |
| Working an Unbinding | Stolen Fire | Completing an Unbinding against another god's ward | arcane_unbind.dm |
| Robbing a repository | Stolen Fire | Draining charge from a repository you are not tied to (Siphon, below) | repository.dm `ward_drain` |
| Burning the written word | Stolen Fire | Destroying a copy of a land's current capstone book | era_loss.dm book records |
| Ritual sacrifice | Severed Thread | Killing a restrained animal or NPC on an altar as an offering outside the god's listed rites | arcane_rites.dm altar offering |
| Desecrating the dead | Open Grave | Desecrating a player's corpse so it can never be revived or buried; the greatest taboo (most Stain of any act, never excused by a faith stance) | Clergy plan's Desecrate the body action |

Prevented acts never count: if a magic law stops the act, the act did not
happen. Acts in TDM, tutorials, practice rooms and Backrooms instances never
count.

## The tree

The tree has five paths of three thresholds each, plus one capstone. A path's
thresholds unlock in order; a character may walk several paths at once, but
each one adds Stain.

| Threshold | Acts on that path | Magic | Wait after the previous threshold | Stain on accepting |
| --- | --- | --- | --- | --- |
| 1. Glimpse | 1 | 20 | none | +5 |
| 2. Grasp | 3, against at least 2 different accounts or occasions | 40 | 3 real days | +10 |
| 3. Dominion | 6, against at least 4 different accounts or occasions | 60 | 7 real days | +15 |

| Path | Glimpse | Grasp | Dominion |
| --- | --- | --- | --- |
| **Severed Thread** (killing) | *Read the wound*: examining someone shows how close to death they are | *Drink the fading*: 10 s touching a bleeding, downed person moves their stamina to you | *Refuse the end*: once a real day, a blow that would kill you leaves you at the edge of death instead |
| **Open Grave** (the dead) | *Hear the last breath*: touching a corpse tells how it died and whether a person did it, never who | *Keep the vessel*: a corpse you touch does not rot for one real day | *Borrowed eyes*: a lingering spirit that agrees scouts for you for 10 minutes; you see what it sees inside its leash, and it can end this at any time |
| **Broken Vow** (betrayal) | *Two faces*: for 30 minutes, magic users get no faith or apostate tells from you | *Cut a thread*: silently sever your own repository ties, or one tie on a person you touch | *False allegiance*: once a real day, for 10 minutes, one province's faction-only wards treat you as a member; each crossing drains the ward double and is logged for its keeper |
| **Gnawing Hunger** (deprivation) | *Lean belly*: hunger and thirst fall 20% slower | *Bitter blood*: poison and illness progress 30% slower | *Feast of the fallen*: eating raw or human meat restores stamina and closes small wounds |
| **Stolen Fire** (sacrilege) | *Feel the weave*: sense wards and repositories within 5 tiles, as a direction and strength band | *Siphon*: 60 s still beside a repository you are not tied to moves up to 5% of its charge into your Hoard (max 50) | *Burn the hoard*: spend Hoard charge instead of your body for taboo powers, or to work an Unbinding without materials |

### Titles and achievements (per character)

Alongside thresholds, a character earns hidden taboo titles for milestones,
kept on that character only: a new character starts with none, and they are
not account accolades. Each title is a line in the sealed journal and a
`taboo_titles` entry that travels between regions and dies with the character.

| Title kind | Earned by | Effect |
| --- | --- | --- |
| First step | The first counted act on a path | Record only |
| Threshold | Accepting each Glimpse, Grasp and Dominion | Record only; the power is the reward |
| Deed count | 10 / 25 counted acts on one path | A small passive on that path, e.g. +10% duration on its powers |
| Crossing | Walking three or more paths, or reaching Stain 75 | Record, and one Ruin slot is waived |
| Return | Getting Stain from 75+ back under 25 through Absolution | Removes one passive title of the player's choice; marks the return |

Titles never show to other players. Staff see them in List the stained; mages
reading them is part of the later detection phase. Exact names are written in
the thresholds PR and kept in the balance JSON so they stay original and
editable.

### Capstone: The Unspoken

Offered once Stain reaches 100 or the character holds three Dominions. Its
power, *Name no god*, lets taboo powers cost no body and leave no Ruin for one
real hour, once a real day. It carries no automatic penalty from the gods: its
price is the Stain and Ruin it brings, and what the character's god chooses to
do about it, up to renouncing the follower.

## Costs

Taboo carries three kinds of price: Stain that builds and changes how the world
treats you, Ruin that lingers after each strong power, and the body cost of
every use.

**Body cost.** Every power is a minor work, so it draws on the user (stamina,
nutrition or blood), never on a repository, matching the repository rule that
only minor works cost the body. Stolen Fire's Hoard is the one exception.

**Stain (0 to 100, per character).** Accepting thresholds adds Stain (above),
each Grasp use adds 1, each Dominion use adds 2. It falls by 1 per real day
only while the character commits no new act; Absolution removes more.

| Stain | What changes |
| --- | --- |
| 25+ | Animals shy from you. (Magic users reading your taboo level is a later phase.) |
| 50+ | Your own god is told of every Grasp or Dominion you use. Mercy and Vigil heal you half as much. Your feed into repository ties counts half. |
| 75+ | Blessings fail on you. No repository will take you as a resident, so wards treat you as an outsider. At one tile, close examine shows a tell in the eyes (text only). |
| 100 | The Unspoken is offered. Your god is told. |

**Ruin (lingering curse).** Each Dominion use leaves a Ruin for one real hour:
one of max stamina -25%, hunger and thirst 1.5x, or one skill -2 levels,
picked by path. Ruins stack to at most 3 at once and use the same caps as the
law plan's magical sentences (1.5x drain, 75% pools, -2 skill levels), so a
taboo user under a court sentence never goes past them. Ruin is never lethal by
itself.

**Divine disfavour.** Every god speaking for the character's faith is told when
a follower crosses a threshold, as apostates are announced now. The god
decides the response: take back taught invocations with the existing Divine
Patron tools, or renounce the follower outright. The game never punishes on
the god's behalf.

## Gods, repositories and apostates

Taboo powers sit outside the gods: they need no Grant click, which is what
makes them forbidden, but gods see who walks the paths and can answer it.

- **Faith stance per god.** Divine Patron > Taboo stances:
  each god marks each path *forbidden* (default), *tolerated* or *sanctioned*.
  Tolerated halves that path's Stain and drops the per-threshold alert;
  sanctioned also counts that path's acts as devotion at the god's altars.
- **Renouncing a follower.** A god may renounce a follower for any reason,
  taboo or not: Divine Patron > Renounce a follower. The follower loses their
  patron but keeps their knowledge: everything they were taught stays in
  `divine_known`, and their repositories, ties and altars stay theirs.
  Anything that needs a god (every Beseech invocation, a god's Grant, worship
  feeding a god's repositories) goes dormant until the same or a different god
  takes them back as a follower, with no waiting period; then it all works
  again. They are told only that their god has turned away. Taboo paths and
  Stain are not god-given, so they keep working throughout.
- **Absolution.** A new god-granted invocation, *Absolve*, run at an altar with
  the stained follower present: Grant removes 25 Stain and costs the
  follower's chosen repository 10% of its tier ceiling. Not available to
  apostates or renounced followers.
- **Repositories.** A keeper at Stain 75+ cannot register new residents or
  targets; their existing ties keep working at half feed.
- **Apostates.** Renouncing is the first Broken Vow act, so apostates are
  natural taboo walkers. Kept invocations and taboo powers stack; if a god
  takes them back, Stain stays but the god sees it. No cooldown on rejoining:
  any god may take in an apostate or renounced follower at once, so the core
  PR also removes the existing 14-day wait before another god can accept a
  self-renounced apostate (`ARCANE_APOSTATE_DAYS` as a rejoin wait; the
  14-day fade of kept invocations is separate and unchanged).
- **Gods' own Nomads** (`divine_is_own_god()`) cannot walk taboo paths; staff
  play them and this is a player system.

## Grant permissions (all god-given magic)

Once a god grants a follower an ability, the follower uses it without a
per-use prompt, unless the god said at grant time that it needs approval
(Val, 2026-12-01). This changes Beseech for every god-given invocation, not
only taboo.

- **Per character, per ability.** Each taught ability carries a mode: *free*
  (default) or *ask*. Free uses skip the Grant/Refuse prompt but still cost
  the slot, focus and components as today; ask uses work exactly as Beseech
  does now. Stored on the human as `divine_ask` (ability ids that need
  approval) beside `divine_known`, text only, so it travels between regions.
- **Set at grant, changeable any time.** Divine Patron > Teach asks "free or
  needs approval?". A new Divine Patron > Permissions page lets a god change
  a follower's mode, grant or revoke any ability, at any time.
- **Faith policy.** Each god keeps a policy (default mode per ability) in the
  shared divine customs file. New grants follow it. When a god changes the
  policy they choose: new grants only, new followers only, or all existing
  followers too; offline followers pick it up when they next log in (policy
  version on the human).
- **Policy keyed by scope.** The policy is stored as rows keyed by scope
  (`all` today) and ability id, so the clergy rebuild plan can add rank-scoped
  rows (its PR 4 builds on this PR 1).
- **Gods still see use.** Free uses are not prompted but are listed for the
  god (Divine Patron > Recent uses) and logged for staff.
- **Taboo powers** are not god-given and never prompt; a god's lever over
  them is the faith stance and renouncing the follower.
- Whitelist, verification and the existing costs still apply to every use.

## Magic and the land's era

Magic is strongest where a land's era is lowest, which gives magic users a
reason to work against science. Each land already has its own era (0 Stone Age
to 9 Digital Age, `map.ordinal_age`, kept by the books in that land through
era_loss.dm), so one helper, `magic_era_mult()`, reads it and every magic
system uses it, not only taboo.

| Land's era | Magic strength | Example |
| --- | --- | --- |
| Stone Age | 1.5x | Wards drain at two-thirds the cost; taboo powers last half as long again |
| Classical Age | 1.4x | |
| Medieval Age | 1.25x | |
| Imperial Age | 1.0x | Today's numbers |
| Industrial Age | 0.85x | |
| WW1 | 0.7x | |
| WW2 | 0.6x | |
| Cold War | 0.5x | Wards drain at double the cost |
| Modern Age | 0.4x | |
| Digital Age | 0.35x | Floor: magic still works, weakly |

- **What it scales.** Effect strength and duration are multiplied; charge and
  body costs are divided. That covers taboo powers, Beseech invocations
  (strength and the caster's body cost), Imbue charges, blessed tool speed,
  blessing raises to force and armour (fixed at the strength of the land where
  the blessing is given; durability raises are not scaled), Unbinding drain,
  ward and law drain, and repository capacity (which follows the land a
  repository stands in). Upkeep costs no charge, so nothing there scales. The
  table is `era_strength` in `config/magic_law_balance.json`; the code is
  `code/modules/divine/magic_era.dm`.
- **Felt, not shown.** No number is ever displayed; magic users feel it in
  flavour text when they arrive in a land.
- **Why mages turn on science.** A land drops an era when its last copy of the
  current capstone book leaves or is destroyed and is not back within 2 hours.
  Destroying or carrying off a land's capstone books strengthens magic there
  over a few hours; burning one is the *Burning the written word* act.
- **Scientists' answer.** Keeping capstone copies safe and in more than one
  place protects a land's era, and with it weakens hostile wards and taboo
  powers there. No new science mechanic is needed.

## Binding law

Taboo never hides a crime from the law plan's ordinary mechanics; it only adds
magical sentences and closes bypasses. These parts wait for the matching law
PRs.

- **Crime signals still fire.** Every act that is also a mechanical crime in a
  held province raises the normal signal. No taboo power suppresses signals,
  testimony pages or forensics.
- **Hear the last breath is not evidence.** What it tells cannot be
  transcribed into the court record; a witness may still write it as their own
  narrative.
- **A new magical sentence, Seal.** Courts with magic can seal a convicted
  taboo walker: their taboo powers fail inside the court's ward reach for the
  sentence (same 7-day cap and hourly repository draw as other magical
  sentences).
- **Refuse the end vs the death mark.** Refuse the end fails while a served
  death mark is active, so it can never dodge a court's wipe.
- **False allegiance vs border laws.** It fools faction-only wards, never a
  nation's border ban on goods, and each crossing drains the ward double.
- **Breaking a sworn deed** only exists once the law plan's judgments and
  served sentences are built.

## Anti-farming and server rules

Acts against people only count when the other side is a real, separate player,
and the rules cap how fast anyone can climb.

- **Real victims only.** Victim-based acts need another account with a client
  attached and at least 5 hours played; NPCs, Ada, animals and staff-run
  characters never count, except ritual sacrifice on an altar. Ritual
  sacrifice counts at most once per character per real day, can fill at most
  half of a threshold's act count, and never meets the distinct-accounts
  requirement.
- **No alts.** If actor and victim share a CID or IP (the karma code's
  `shared_cid` check), the act does not count and staff are told.
- **One count per pair per week.** The same actor account and victim account
  produce at most one count per path per 7 real days, kept in an account-level
  ledger so it holds across regions and new characters.
- **Daily cap.** At most 2 counted acts per character per real day, across all
  paths.
- **Distinct victims for higher thresholds.** Grasp and Dominion need
  different accounts or occasions, so one willing partner cannot carry anyone
  up.
- **Mutual farming flag.** Two accounts that count acts against each other more
  than twice in 30 days are flagged to staff in List the stained.
- **Self-limiting price.** Every threshold adds Stain, so farming fast also
  ruins a character fast.

Persistent server rules hold throughout: no power targets an offline character,
traps a player, prevents respawn or holds a spirit past its move-on timer;
Borrowed eyes needs the spirit's consent; every debuff is capped and short; and
killing stays as allowed as it is today, taboo only rewards some kinds of it.

## Data, travel and globals

All taboo state is plain text and numbers on the character, and the farming
ledger lives with the account. Region travel does not carry any divine state
today: the character payload in `region_travel.dm` has no divine or apostate
fields (`region_travel_generic.dm` carries items only). The clergy rebuild
plan's PR 1 adds "faith" and "divine" payload blocks with validators; the
`taboo_*` fields and `divine_ask` go in that divine block.

- **On the human (saved, travels):** `taboo_acts` (act id to count),
  `taboo_nodes` (accepted node ids), `taboo_refused`, `taboo_titles`,
  `taboo_stain`, `taboo_ruin` (ruin id to expiry), `taboo_hoard`,
  `taboo_last_threshold_at`. Lists of text and numbers only, carried in the
  divine payload block with a validator; the travel round-trip probe
  (`tests/travel_roundtrip`) gets a human check for them. Taboo PRs that add
  saved fields wait for that divine block, or add it if they land first.
- **Death.** Taboo dies with the character, like the magic skill
  (death_legacy.dm skips magic). The account ledger stays.
- **On the account:** a taboo ledger through account_files.dm
  (`shared-accounts/`; pair cooldowns, daily counts, flags), never
  region-local `data/`.
- **Definitions:** `/datum/taboo_act`, `/datum/taboo_node` and
  `/datum/taboo_title` subtypes, built into a lookup on first use (lazy proc,
  no eager `var/global/list`), and `config/taboo_balance.json` for every number
  in this plan.
- **New file group:** `code/modules/divine/taboo_*.dm`, with tests in
  `tests/divine_approval/` registered in both CI baseline lists.

## Phased PRs

Nine PRs, each with a blank Changelog line and no wiki. PRs 1 to 8 need
nothing from the law plan; PR 9 waits for the law PRs it names.

1. **Grant permissions.** Free / ask mode per taught ability, `divine_ask`,
   Teach asks the mode, Divine Patron > Permissions and Recent uses, faith
   policy with new-only / all-followers scope and login catch-up. Can ship
   first, independent of taboo.
2. **Core.** Saved fields (including per-character titles), act, node and
   title datums, `taboo_record_act()`, account ledger and anti-farming rules,
   Stain, balance JSON with kill switch, journal lines, staff log and Divine
   Patron > List the stained; remove the apostate rejoin wait. No powers yet.
   Travel probe coverage.
3. **Era scaling.** `magic_era_mult()` from the land's `map.ordinal_age`,
   applied to every existing magic system (invocations, blessings, wards, law
   drain, repository upkeep and capacity) and to taboo powers as they land;
   arrival flavour text; balance JSON table.
4. **Act hooks.** Wire the acts table into death, graves, food, life tick,
   illness recovery, altars, Unbinding and renouncing, each through an
   existing hook proc (`code/modules/divine/taboo_hooks.dm`). Adds the
   *Desecrating the dead* act (Open Grave, the most Stain of any single act,
   never excused by a faith stance; the clergy plan's Desecrate the body action
   records it), per-act Stain (`act_stain`), and `taboo_stain_by` (the victim
   account of the act that last raised Stain). Acts with no base hook yet wait
   for the PR that makes them: bargaining with the dead (Open Grave powers),
   burning the written word (Stolen Fire powers), breaking a sworn deed (law
   tie-ins) and robbing a repository (the clergy plan's drawing from other
   repositories, counted only when the drawer's god forbids the draw).
5. **Thresholds and titles.** A quiet word on waking (never a prompt in the
   life tick); Beseech > Look inward offers each ready threshold (Take it /
   Not now, refused ones stay on offer there); magic gates and waits; god
   alerts; threshold titles and sealed-journal lines; held titles revealed on
   taking a god; faith stance per god in its own Divine Patron > Taboo stances
   page (`data/taboo_stances.json`); the `taboo_threshold_accepted()` hook for
   the clergy plan (`code/modules/divine/taboo_thresholds.dm`). Deed-title
   passives land with the powers they boost (PRs 6 and 7).
6. **Powers: Severed Thread, Open Grave, Gnawing Hunger.** One IC verb,
   *Draw Within*, for the active powers; passives ride existing hooks (human
   examine, death, corpse decay, eating, the magical-sentence minute tick).
   Body cost (stamina), Stain per Grasp/Dominion use, Ruin after Dominion uses
   through the court's own multipliers and caps
   (`code/modules/divine/taboo_powers.dm`). Borrowed eyes works through an
   existing communion and ends with it.
7. **Powers: Broken Vow, Stolen Fire.** Including Siphon and the Hoard
   (`code/modules/divine/taboo_powers_vow_fire.dm`, more choices on *Draw
   Within*). Two faces hides the apostate examine line and the tie hum; Cut a
   thread severs without telling the keeper; False allegiance fools warded
   laws and entry/exit border wards that spare members or papers holders in
   the place it was taken, never goods bans, and each fooled crossing drains
   the ward double and warns its keepers. Siphon records *Robbing a
   repository*; Burn the hoard pays for powers in place of the body, or burns
   the Hoard against another god's ward over a lit fire (an Unbinding with no
   materials) and records *Working an Unbinding*. Burning a torn chapter of
   the land's current capstone records *Burning the written word*. Deed
   titles add 10% each to their path's powers (`hoard_max` in the balance
   JSON).
8. **Stain consequences, Absolution and renouncing.** The Stain bands' effects
   on healing, blessings, ties and residents; the Absolve invocation; Divine
   Patron > Renounce a follower (knowledge kept, god-dependent abilities
   dormant until any god accepts them); the Unspoken capstone
   (`code/modules/divine/taboo_stain.dm`). Pets flee a walker at 25+; the
   god is told of Grasp and Dominion uses on forbidden paths at 50+; at 75+
   Bless fails in their hands and a nation's blessings do not reach them.
   `taboo_absolve(H, amount, floor, source, by_ckey, repo)` is the shared
   entry point for Absolve and the clergy plan's penance and petitions; a
   Return lets the walker set aside one deed title at Look inward.
9. **Law tie-ins.** Seal sentence and Breaking a sworn deed (Refuse the end
   already yields to a death mark, and False allegiance already skips goods
   bans). Built in `code/modules/divine/taboo_law.dm`: Seal is a warded
   sentence bane (never a nation's effect) that shuts taboo powers and
   passives while the convict stands in the court's reach; a sworn deed is
   broken when a court orders distraint on the walker's unpaid judgment, or
   when they leave every land of a court whose custody sentence they are
   serving, unrestrained. After the law plan's
   sentence, death-mark and border PRs merge.

Later phase, unscheduled: magic users detecting another character's taboo
level (for example an invocation or an examine tell at high magic skill),
including sensing a stained keeper's repository. No new art is planned (all
tells are text); any visible tell later goes to Fable 5.2 as its own PR.

## Decisions

Decided by Val, 2026-12-01:

- Any follower can walk the paths; apostates and renounced followers keep
  what they have. Non-followers still earn acts and titles silently.
- Titles and achievements are per character.
- The capstone has no automatic penalty from the gods; a god may renounce a
  follower instead. A renounced follower keeps their knowledge; god-dependent
  abilities are dormant until the same or another god accepts them. No
  rejoin cooldown.
- Era scaling applies to the whole magic system.
- God-given magic is used without a per-use prompt once granted, unless the
  god requires approval at grant time; gods change permissions per character
  or by faith policy at any time. Taboo powers never prompt.
- The plan is logged here in the public repository but not announced in
  changelogs.

- Gods can mark paths tolerated or sanctioned.
- NPC and animal victims count only through ritual sacrifice on an altar.
- Release a follower and self-renounced apostasy keep the follower's
  knowledge too, matching Renounce a follower; only god-dependent abilities go
  dormant until a god accepts them again. This changes `arcane_apostate.dm`
  (which keeps only 2 invocations today) and Release a follower (which clears
  `divine_known` today), in the grant permissions PR.
