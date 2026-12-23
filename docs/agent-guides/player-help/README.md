# Player help: scoped agent notes

Read only the entries relevant to the paths or behavior being changed.
Code paths and commands below are relative to the repository root unless
shown as Markdown links. These dated notes preserve subsystem contracts
and historical evidence; they are not a task-wide completion checklist.
Use the [PR completion skill](../../../.agents/skills/civ13-pr-completion/SKILL.md) for the finish line.

Explicit restrictions on live actions, held runners, credentials and feature
activation still apply to those actions. Missing native, graphical or
save/load evidence belongs in the report and never blocks a source fix.
Do not turn an evidence limitation into a new approval requirement.

<!-- 2026-10-20: bronze Help retrieval -->
Keep reviewed bronze production and availability evidence in one retrieval record;
separate ranking let iron-ingot excerpts displace bronze research gates. The route
uses copper/tin ore in fired blacksmith pots/jugs, then mold pouring and anvil work.
Ovens fire clay molds; kilns alloy the loaded ores. Preserve map and actual node
checks, and never infer a player's completed research from era metadata alone.

<!-- 2026-10-18: private Help conversation boundary -->
Help history belongs to an authenticated client session, never a saved mob.
`conversation_probe.dm` is included by the existing isolated Help fixture;
conversation generation and action-token negative controls check stale replies
and copied links. The role-free worker contract derives only user/assistant
turns, bounded by UTF-8 history and complete ASCII-JSON request bytes. Spool
cleanup is not encryption or guaranteed crash-time erasure. Server and worker
updates require separately coordinated restarts; offline checks do not prove them.
<!-- 2026-10-18: native help spool format -->
Native DM can interpolate world.realtime in scientific notation, and text2file
adds LF/CRLF to ready markers. The help bridge validates bounded opaque IDs and
removes exactly one native line ending at admission and completion. Run
tests/player_help/run-spool-controls.py for the three old-defect controls;
all model transports in these spool checks are injected and offline.

<!-- 2026-10-18: native Help line endings -->
BYOND 516.1681 rejects the DM string escape `\r`; use `ascii2text(13)` for
carriage-return normalization. `\n` is supported. JSON-decoded CRLF test data
must still exercise the actual native renderer, not only a Python equivalent.

<!-- 2026-12-19: the wiki lives in Civ13 -->
The player wiki moved from Civ13/civ13-wiki into `wiki/` in this repository.
Help reads the guides listed in `WIKI_GUIDES` (path -> search keywords) in
scripts/player_help_bridge.py straight from `wiki/src/` of the checkout it
serves, so a guide edit reaches Help with the next server update. The old
hash pins, the `UI/player-help-wiki/` copies, `wiki-repin.yml` and re-pin PRs
are gone. `agent_preflight.py wiki-guides` lists guide, region and mode pages
Help does not read yet and listed pages that went missing.

<!-- 2026-11-05: field care, trails and limb states -->
`medical_knowledge()` and `region_travel_knowledge()` in scripts/player_help_bridge.py
are compact reviewed records with marker checks over medical.dm, organ_external.dm,
organ.dm, heart.dm, predefines.dm, the silver reagent and region_travel.dm; a
changed marker leaves that record out for that land, and the worker's log names it.
`test_reviewed_notes.py` fails until the record is re-reviewed on the current code. The server snapshot's body_damage rows now carry the limb states a
player sees on self-examine (bleeding, artery_cut, tourniquet, broken, splinted);
either a field-care question or a reported state puts the medical record first.

<!-- 2026-11-22: answers scored against the wiki -->
Excerpts are cut at headings (`wiki_chunks`), carry their heading trail and a
section link, and are ranked by rarity-weighted matches on headings (x4), the
guide's keyword list (x2) and text. A new guide needs an entry with keywords in
`WIKI_GUIDES`; pages in `WIKI_UNPINNED` are left out on purpose.
`tests/player_help/wiki_eval/` holds the question set: `run.py` scores evidence
offline and, with `--ollama-url`, real answers. Keep hidden mechanics out:
`WIKI_HIDDEN_LINE` drops such lines and `public_wording()` rewords the internal
server name in excerpts and answers.

<!-- 2026-11-22: help window is the whole interface; follow-up retrieval -->
The queue, the limits, the spool files and `answer_markup()` are the shared
core's (`core/core/modules/help/player_help.dm`); `code/game/mob/player_help.dm`
is Civ13's subtype with the window and the character's details.
`render_window()` in player_help.dm draws the window from server state (turns,
`player_help_pending`, `player_help_notice`, `player_help_draft`); every refusal
goes through `refuse()` into the window, never only to chat, and the verb opens
the window instead of an input dialog. Model text reaches HTML only through
`answer_markup()`. Avoid `[` in the window's inline script (DM interpolates it)
and send questions with `encodeURIComponent` to a `byond://?` link. The native
fixture's `show_browse` keeps each stand-in client's last window as
`probe_window`. In the bridge the newest question leads retrieval, earlier
questions count half and the last answer's heading/keyword matches a quarter;
the three rarest question words each keep their best guide excerpt, and at most
two excerpts of one guide section lead. `wiki_eval` entries may carry `turns`
for follow-up questions. Default pacing is a 10 second cooldown and 5 questions
per 2 minutes.

2026-11-22: the game's mode label for a persistent world ("Persistent (Book
Research)") is internal. `public_game_context` gives the model
`public_mode()` wording instead, and `public_wording` rewords the label in any
answer. `wiki_eval` entries may carry `gamemode` (asked under that label) and
`forbid` (wrong claims that fail the answer, such as "cannot claim").

<!-- 2026-12-06: visible surroundings -->
The server snapshot carries `player.surroundings` from
`code/game/mob/player_help_surroundings.dm`: what the asker can see right now
within 7 tiles (in view, lit, or adjacent), or only the closed room and its
walls, doors and windows when `room_description_tiles()` finds one, plus that
room's own name, text and detail names. Other people are counted as "person",
never named; nothing is sent when the asker is asleep, blind or travelling.
At most 30 names, nearest first. `public_surroundings()` in the bridge is the
closed schema, and a prompt clause lets players ask about "this room", such as
drafting a room description within its length limits. Native checks live in
the tests/room_descriptions probe (it builds a real room); the Help fixture
stubs the proc.
