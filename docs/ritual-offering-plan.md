# Ritual offering: a knowledge reset for living characters

Status: **all six PRs built 2026-12-06** (rite core, Offering rank, god favour, heir, unwilling offerings, memorial funerals);
the rite is switched on in `config/offering_balance.json`. Written 2026-12-01 against master
`4c118049`. A character's age and play time are counted from the first time
the character is seen alive after PR 1 (`offering_seen_at`, `offering_played`),
so older characters start their 7 days and 10 hours then.
Val asked (2026-12-01) for ritual suicide or sacrifice, run through religion,
as the way to remove what living characters know: a "prestige" reset. This
document does not authorize merging, deployment, live-server work or feature
activation; each phase below is its own PR once Val approves building. The
god-side effects are part of the hidden magic system: those PRs leave the
`Changelog:` line blank and nothing about them goes in the wiki or the public
Crafting Atlas. The rite itself and Offering rank are public religion
(decision 1): their PRs get a Changelog line that never mentions gods' powers.

Related plans: `docs/taboo-magic-plan.md`, the clergy rebuild plan (faiths,
sanctified clergy, burying the dead, a god's might), `docs/death-legacy.md`,
`docs/land-eras.md`.

## The gap

Today nothing reliably resets what a living player knows:

- **Death keeps most of it.** `death_legacy.dm` keeps a dead character's
  knowledge for a day. A first death at another player's hand, followed by an
  eligible return (within 150 tiles, at a working recruitment station or a bed
  held for a day), costs only the three subjects learned last and a fifth of
  scholarship. Other causes cost a share of skill or scholarship gains and no
  subjects. Each further return within a day doubles the loss.
- **Revival restores it.** A revived body gets back what it knew
  (`resuscitation.dm`, #5139).
- **Burial will restore more.** The clergy rebuild plan's "Burying the dead"
  gives 25/50/75% of a record back after a burial within 3 days.
- **Books are not memory.** `era_loss.dm` (#6993) drops a land's era when its
  last capstone copy is gone, but never makes anyone forget. Anyone who
  remembers the capstone writes it again and the era returns at once.
- **The only full wipes are punishments or accidents.** A destroyed body, a
  death flagged `died_by_own_hand` (today only the gun mouth-shot in
  `gun.dm`), or an enforced court death mark leave no legacy. None of them is
  a choice a player makes for a reward, and none of them is tied to religion.

So killing scholars and burning books slows a land down, but the knowledge
lives on in its players. A ritual offering closes that gap: a character gives
up everything they know on purpose, at an altar, and gets something lasting in
return.

## Summary

A character who has lived long enough may **offer themselves** at a faith altar
or holy site. Sanctified clergy of that faith lead a rite; the offerer kneels
through a short vigil and confirms twice; at the end the character dies and
**nothing they knew survives**: no death legacy, no burial restoration, no
revival. The body is marked as offered.

In return:

- **The account** gains an **Offering rank** (1 to 5), kept for good in the
  shared player records. Each rank makes every later character of that
  account learn a little faster.
- **The god** (if one has taken up the faith and accepts offerings) gains
  charge in the faith's temple repository, scaled by what was given up, and a
  temporary boost to its might. Hidden.
- **An heir**, a living member of the faith the offerer names, receives a
  week-long blessing of quicker study.

Offering someone else against their will is not a reset: it is an ordinary
killing with a heavier death cost, and a taboo act.

## The rite: Offering of the self

| Step | What happens |
| --- | --- |
| Where | A faith altar or dedicated holy site (clergy plan) of the offerer's own faith, on a persistent map |
| Who leads | A sanctified clergy member of that faith, on another account (no shared account, CID or IP), starts **Lead an offering** on the offerer |
| Consent | The offerer gets a `player_alert` naming exactly what is lost (all research, scholarship, skill gains above the starting level, mastery) and what is gained, with Offer / Refuse. A second confirmation comes at the end of the vigil |
| Vigil | 60 seconds kneeling at the altar, both present. Interrupted by any hit, by being moved, by either party leaving, or by Refuse at any time |
| End | The character dies of the rite. Cause recorded as "offered". The body gets `offered_to_god = TRUE` and a short examine line |

**Who may offer themselves (all must hold):**

- Discord-verified (`verified_discord_id()`), since the rewards are abusable.
- The character is at least 7 real days old and has 10 hours played.
- The character holds at least 15 research subjects, or 50 total scholarship,
  so a fresh character cannot farm ranks.
- Not restrained, buckled, grabbed, downed or unconscious; not hit in the last
  5 minutes; not under a court sentence, judgment or death mark (the law plan
  hooks), not in custody. The rite is never an escape route.
- At most one offering per account per 14 real days.
- Not in TDM, tutorials, practice rooms, Backrooms or round maps
  (`death_legacy_enabled()` and the persistent-map checks).
- Gods' own Nomads (`divine_is_own_god()`) cannot offer or be offered.

**What is lost:**

- `death_legacy_note()` treats `offered_to_god` like `died_by_own_hand`: the
  record keeps `kept = 0`. Unlike a plain suicide, it also writes
  `"offered" = 1` so other systems can tell the two apart.
- Revival is refused for an offered body (CPR, defibrillator, revival kits,
  shrines and magic). Staff can still revive.
- **Revival and burial are separate checks** (Val, 2026-12-02). The burying
  code (`death_burial.dm`) uses one check, `body_unrevivable()`, both for
  every revival path and for `burial_refuses()` on graves. If the offering
  added its flag to that check, an offered character could not even be put in
  a coffin. So PR 1 splits it:
  - `body_unrevivable()` (revival only): `body_desecrated || offered_to_god`.
    Every revival path keeps calling it.
  - `body_unburiable()` (burial only): `body_desecrated`. `burial_refuses()`
    calls this instead. An offered body goes into a coffin and a grave like
    any other.
- **The memorial is its own record.** An offered death writes no death legacy
  knowledge (`kept = 0`), so there is nothing for a burial to restore, and
  the burial code never marks one. Instead the rite writes a memorial record on
  the body (`offering_memorial`: name, faith, faction, time, account hash) and
  in the shared `offering` record. When the body is buried, the usual burial
  levels (plain burial, burial with rites, full funeral) mark the memorial
  record, never the death legacy record. The level counts the funeral as a rite
  of the faith (feeding the temple and the mourners' faith points as any
  member's funeral does), puts the offered character's name and faith on the
  grave's examine text, and is shown to the god as "a martyr was honoured".
  It never restores knowledge, never shortens anything on the next character,
  and never permits revival. Each memorial is marked once, like a burial.
- The death weakness (`DEATH_WEAKNESS_SECONDS`) is skipped for the next
  character: a chosen reset should not also be punished (decision 6).
- Per-character taboo titles, Stain and divine knowledge die with the
  character as they do on any death. Account-level records (accolades, the
  taboo anti-farm ledger, Offering rank) stay.

**What is not affected:**

- The land's era. Books are the land's memory; this only removes people's.
  When the last living scholar who remembers a capstone offers themselves,
  the books become the land's only record, which is the point.
- Other players' knowledge, and the offerer's items, which drop as on any
  death.

## What the offering is for

### 1. The account: Offering rank (prestige)

Kept per account in the shared player records store
(`shared_player_records.dm`), kind `offering`, so every region sees the same
rank. Ranks run 1 to 5.

| Rank | Every later character of the account |
| --- | --- |
| 1 to 5 | +4% per rank to scholarship gains (`trait_scholarship_gain_mult`), research reading speed and skill training gains (beside `birth_chart_gain_mult`). Cap +20% at rank 5 |

- A small examine line is optional (decision 3). Recommended: none, so the
  rank is a private reward and cannot mark a character as a target.
- One accolade, claimed once ever, for the first offering (public if the rite
  is public, otherwise none).
- The rank is a speed bonus, never a head start: no knowledge comes back.

### 2. The god: favour (hidden)

Only when a god has taken up the faith (clergy plan) **and** that god has ticked
"Accepts offerings of the self" in Set requirements. A faith whose god does not
accept offerings can still hold the rite; the account still gains its rank,
but the god gains nothing.

- **Temple charge.** The faith's temple repository gains charge equal to what
  was given up: 1 per research subject plus 1 per 10 scholarship, times the
  land's `magic_era_mult()`, capped at 25% of the temple's tier ceiling.
- **Martyr might.** +2 to the god's might score (the clergy plan's follower
  curve) for 30 real days per accepted offering, written to the shared might
  file like other might parts. Bounded so it cannot outweigh real followers
  (4 active followers already give 1.25x): each account counts at most once per
  god per 30 days, a god's total martyr score caps at +6, and unwilling
  offerings never count.
- **Requirement kind.** "Accepts offerings of the self" is a light rule in the
  requirements catalogue. "Requires an offering from a head of faith each
  season" is not proposed: no requirement may force a player to give up a
  character.
- **God told.** The god sees "an offering was made at <faith>" on the Faiths
  page with the date, not who.

### 3. The heir: a blessing (optional)

During the vigil the offerer may name one living member of the same faith who is
present. The heir must be Discord-verified, on another account with no shared
CID or IP, and at least 5 hours played.

- **Inheritor's insight:** 7 real days of x1.5 scholarship gains and research
  reading speed. Saved on the heir's character and carried by region travel
  (faith block of `region_travel_faith.dm`), so it follows them between lands.
- An account can be named heir at most once per 14 real days.
- No knowledge passes to the heir. Gifting one subject of the offered life is
  the alternative in decision 5; it is not recommended, because a pair of
  friends could use it to hand specialities around.

### 4. Taboo: offering the unwilling

Offering another player's character who did not consent (restrained, downed,
or refusing the alert) is not a reset and is not prestige:

- It is an ordinary killing for `death_legacy`, but recorded as cause
  `"sacrificed"`, which costs double a PvP death on return: the six subjects
  learned last and two fifths of scholarship. The victim still keeps the rest
  and can still be buried for the clergy share. It removes no one from the
  game, so it stays inside the persistent server rules.
- It is a taboo act, **Unwilling offering**, on the Severed Thread path, under
  the taboo plan's anti-farm rules (real victim with 5 hours played, no shared
  account, CID or IP, one count per pair per path per week).
- It is **always** taboo, whatever the god's stance: the act goes on the
  taboo plan's `stance_exempt` list, as `desecrate_dead` does. A god's stance
  (forbidden by default, tolerated, or sanctioned) only decides whether the
  god is rewarded: a sanctioning god gains half the temple charge a willing
  offering gives, never martyr might. A stance never excuses the act.
- A court that has sentenced a character to death may carry out the sentence as
  an offering. The court death mark already wipes the character; the rite
  adds only the god's temple charge, and never Offering rank for anyone.

The existing taboo act "Ritual sacrifice" (animals and NPCs on an altar) is
unchanged.

## Balance options

| Topic | Recommended | Alternatives |
| --- | --- | --- |
| Who can offer | Characters 7+ days old, 10 h played, 15+ subjects or 50 scholarship; verified; one per account per 14 days | Any character (farmable); or only characters who know a capstone (too narrow) |
| Account reward | +4% learning per rank, cap 5 ranks (+20%) | +5% cap 3 (+15%, fewer offerings needed); or keep one chosen basic subject per rank (undercuts the reset) |
| God reward | Temple charge by what was given up, cap 25% of tier ceiling; +2 might score for 30 days, once per account per god per 30 days, total cap +6 | Charge only; or might only; or a flat amount regardless of knowledge |
| Heir | x1.5 study for 7 days, no knowledge passes | Gift one subject the heir has the prerequisites for; or no heir |
| Weakness after | Skipped | Kept as on any death |
| Unwilling offering | Double PvP cost, taboo act, never a full wipe | Full wipe as for a willing offering (lets anyone erase a rival's scholar, close to removing a player from the game); or not allowed at all |
| Who leads | Sanctified clergy of the faith, other account | Any faith member; or the offerer alone at their own altar (makes it a solo suicide button) |
| Public or hidden | The rite and Offering rank are public religion; god favour is hidden | All hidden (players learn it in fiction); or all public (would reveal gods' magic) |

## Data, travel and globals

- **Per character:** `offered_to_god` (saved, like `body_desecrated`, so a
  body kept through a save still refuses revival; set at the rite's end) and
  `offering_memorial` (saved on the body, the memorial record above). `inheritors_insight_until` (saved, travels in the faith
  block, cleaned like the other faith fields).
- **Per account:** shared player records kinds `offering` (rank, at, land) and
  `offering_heir` (named-at), ids from md5 of kind and ckey like accolades, so
  two regions writing the same claim store it once.
- **Per god:** martyr entries in the clergy plan's shared might file, each with
  its expiry. Temple charge uses the existing repository writes.
- **Death legacy:** `death_legacy_loss()` gains cause `"sacrificed"`; the
  record gains `"offered"`. `death_legacy_clean()` accepts both.
- **Globals:** none new. Any table (for example the rank-to-bonus list) is a
  proc or a lazily built list, never `var/global/x = list(...)`.
- **Config:** `config/offering_balance.json` with `enabled`, ranks, bonus per
  rank, age and knowledge gates, cooldowns, charge cap and might values, so
  numbers change without code.
- **Staff:** an admin verb listing recent offerings (account, character, land,
  faith, rank, heir) and a kill switch. Every offering is logged.

## Phased PRs

1. **Rite core.** Lead an offering, consent alerts, vigil, eligibility gates,
   `offered_to_god`, death legacy skip with `"offered"`, weakness skip, staff
   log and kill switch, balance JSON. Revival refusal lands here too: the PR
   splits `death_burial.dm`'s single check into `body_unrevivable()` (revival,
   desecrated or offered) and `body_unburiable()` (burial, desecrated only),
   so an offered body can still be buried. Each offering is written to
   the shared player records (`offering` kind) at the rite's end, so ranks are
   never lost. The rite ships with `enabled` off in the balance JSON and is
   switched on only once PR 2 is merged, so no one makes an irreversible
   offering before its reward exists. Needs the clergy plan's sanctified
   clergy and holy sites for the leader and place; until those land it can
   run at any faith altar with any other faith member.
2. **Offering rank.** Rank read from the `offering` records written by PR 1,
   learning bonus hooks in scholarship, research reading and skill gains, the
   accolade (the rite is public). Turns the rite on.
3. **God favour (hidden).** Accept toggle in Set requirements, temple charge,
   martyr might. After the clergy plan's temple and might PRs.
4. **Heir blessing.** Naming during the vigil, Inheritor's insight, travel
   payload and round-trip test.
5. **Unwilling offerings (hidden part taboo).** Cause `"sacrificed"`, the
   taboo act through `taboo_record_act()`, faith stance, court sentence
   carried out as an offering. After the taboo plan's act PR and the law plan
   hooks.
6. **Memorial funerals.** Burial levels mark the offering's memorial record
   instead of a death legacy record: rite feed and faith points, the grave's
   examine line, "a martyr was honoured" for the god. No knowledge returns.

Every PR: native probe for the rite's death path and travel, offline tests for
the record cleaners and gates, compile, preflight.

## Decisions for Val

1. **Public or hidden rite.** Decided by Val, 2026-12-01: the rite and Offering
   rank are public religion (a Changelog line and a religion guide entry that
   never mention gods' powers); god favour and the taboo side stay hidden.
2. **Account reward size.** Recommended: +4% learning per rank, 5 ranks.
3. **Show the rank.** Recommended: no examine line.
4. **God reward.** Recommended: temple charge by knowledge given up plus +2
   might score for 30 days (once per account per god per 30 days, total cap
   +6), only for gods who accept offerings.
5. **Heir.** Recommended: a 7-day study blessing, no knowledge passes.
6. **Weakness after an offering.** Recommended: skipped.
7. **Unwilling offerings.** Recommended: double PvP cost plus a taboo act
   that no god's stance excuses, never a full wipe.
8. **Who leads.** Recommended: sanctified clergy on another account.
