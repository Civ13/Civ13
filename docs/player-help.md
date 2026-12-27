# Optional Ollama gameplay help

Players use **Help! > Ask for help**. It opens the help window: the conversation
so far, a question box and the notice that the question and the character's
condition go to the server owner's AI service and should not contain personal
information. Answers can be wrong. The Crafting Atlas and player wiki remain
available without an AI service.

The window is the whole interface. No separate dialog asks the question and no
outcome is reported only in chat. An empty window offers a few example questions.
A sent question appears at once under the conversation with a waiting line and
the box locked; the answer then replaces the waiting line in the same window.
Opening the window uses no request allowance and happens before service checks.
Without configuration, a running bridge, or a fresh heartbeat, the window says the
helper is not answering, and a question sent anyway is refused there. An
unanswered request times out after a bounded 60..600 running-server seconds
(including the queue budget) and releases its slot. Every refusal or failure
(cooldown, busy, unavailable, timeout, an empty model answer) is shown as a
notice in the window and the question is put back in the box. Wait until the
bridge has published two heartbeats (normally a few seconds) before the first
question.

## Private follow-up conversations

With a conversation-capable worker, the question box under an answer reads
**Follow up**. A follow-up is sent with the remembered exchanges, so "it" or
"there" refers to what was already discussed; the bridge searches the guides
with the new question first, the earlier questions at half weight and the
previous answer's subject words at a quarter. **New conversation** clears the
context and shows the empty window. The cooldown and
one-pending-request-per-account rules still apply.

Exchanges are shown oldest first, with answers rendered through the same bounded
Markdown renderer as the newest. When more than one exchange is remembered, **Ask
about this answer** under an answer sends only that pair as context for the next
question; the other exchanges stay visible until normal retention removes them.
Expired, replaced or copied links cannot select another client's history. A
window left over from a cleared conversation (after a reconnect, a change of
body, New conversation or 15 idle minutes) is replaced by the current window with
a notice, and the question typed into it is kept in the box. If the selected
pair, question and current snapshot exceed the request limit, the game refuses
the question with an explanation rather than silently sending it without the
selected pair. The admission cooldown still applies to a request refused at this
size check. Links to the player wiki and the Crafting Atlas, including the ones
an answer cites, open in the player's own browser so the conversation stays on
screen; no other link is opened by the game.

The authenticated client owns its completed question/answer pairs. No browser
parameter selects an account, session or model role. Action tokens belong to
that client and rotate after accepted responses. Retention is at most three
completed pairs and 4,096 UTF-8 bytes per session; a retained answer is clipped
at a Unicode boundary to 3,000 bytes. Oldest pairs are removed first. This is a
conservative byte budget, not a tokenizer guarantee. The entire serialized
request, including escaped Unicode, IDs, current question, metadata and context,
must also fit 16,384 ASCII-JSON bytes; older complete pairs may be omitted to fit.
The latest game snapshot is authoritative, and prior AI answers may be wrong.

History expires after 15 idle minutes of running-server time, on disconnect,
reset, body replacement or server restart. Reconnecting, even to the same account, starts empty.
At most 128 client sessions retain history; reaching that limit evicts the oldest
tracked session. Session fields live on clients, not saved player mobs; the
service explicitly excludes its pending questions and runtime registries from
custom datum persistence. Reset or expiry invalidates the generation of an
in-flight request. Its late reply is discarded, and its account lock remains
until completion or timeout. Failed, timed-out, mismatched and duplicate replies
never append turns. A worker restart retains no private conversation cache:
the next request carries the bounded server-owned snapshot. Existing startup
cleanup discards queued files, so an interrupted request can time out.

Worker health advertises conversation protocol 1. A new game omits conversation
fields for old workers and permits standalone questions; the window then shows
only that one exchange. Follow up requires an acknowledged conversation response. If a worker rolls back and fails to acknowledge
a request containing history, the game discards that answer and clears context
instead of displaying it as a contextual reply. Old game/new worker and existing
plain/Markdown response negotiation remain supported.

Conversation snapshots are written to the existing private spool with questions
and responses. Normal completion/timeout removes them and startup clears old
slots. Disconnect alone leaves a pending file until completion/timeout. A crash,
stopped server, filesystem failure or backup can retain residual files. This is
not encryption or guaranteed immediate erasure. Restrict spool access and avoid
personal information. The configured inference endpoint can retain data under
its own policy; the local-first transport selection is unchanged.

**Activation metadata:** both a game/server build restart and a separately
coordinated worker update/restart are required for full conversation support.
This source change does not authorize either restart, deployment or live inference.

## Answer formatting

The game converts the model's Markdown to a bounded display subset based on
[CommonMark 0.31.2](https://spec.commonmark.org/0.31.2/). It renders ATX headings,
bulleted and numbered lines (including indentation), bold/italic text, same-line
code spans, fenced code blocks, inline HTTP/HTTPS links and paragraph breaks.
Each ordinary source line remains a visible line break. Lists use explicit
bullets/numbers and paragraphs rather than relying on unsupported terminal list
tags. The generated markup uses the conservative tags in BYOND's
[supported HTML reference](https://www.byond.com/docs/guide/app3.html), without
answer-supplied CSS or JavaScript, for the native browser dialog.

This is not a full CommonMark implementation: reference links, link titles,
autolinks, setext headings, block quotes, indented code blocks and complex
delimiter nesting remain literal text. HTML entities also remain literal text.
Unmatched inline delimiters remain text; an unclosed code fence extends to the
end of the answer. Code is escaped without interpreting its Markdown contents.
Raw HTML is escaped, and Markdown images never create images or remote fetches.
Links require an explicit HTTP or HTTPS scheme and reject whitespace, control
characters, quotes, angle brackets and backslashes; relative, BYOND, file, data
and JavaScript destinations remain text. No model-generated HTML is trusted.
The existing 4,000-character answer limit is also enforced at rendering.

Rendering happens after the bridge's bounded response validation, immediately
before `browse()`. No prompt change, dependency, model request or bridge reload
is required for this conversion. A source change does require a game build and
separately coordinated save/update before affecting a running host.

## Toxin-damage questions

The bridge includes one compact, source-checked general toxin-damage record.
Poison, poisoning and toxin aliases prioritize it over generic damage matches,
including in follow-ups. It covers possible starvation/dehydration (when enabled),
toxic reagents, overdoses and severe wound infection. It distinguishes reagent
metabolism from healing toxin damage; liver/kidney processing is not a general
automatic cure. These are game mechanics, not real-world medical advice or a
statement about the current character. Seven bounded source sections were
compared at deployed `a48c2b22646a23dabdcef64bfd15d7f86412e513` and source
`492d9b7f47d14ec906d5ad8a1b52d8627dce09f7`; their normalized hashes match.
Changed relevant source fails validation rather than silently retaining advice.

The existing game-written nutrition/hydration percentages may be negative.
The bridge preserves them within -100..100 as depleted game resources, not
negative body water or proof of a damage cause. No new snapshot fields, reagent
contents, internal-organ diagnoses, attackers or private logs are exposed. Empty
active-effects or injury observations do not rule out an unreported cause. A
player's reported symptom is not server confirmation; the snapshot supplies no
toxin-damage measurement and does not establish that damage is still increasing.

The record and existing request/transport budgets remain bounded. If escaped
history or transport metadata leaves no room for its complete text, the bridge
returns unavailable without dispatching a partial record. Offline injected tests
verify prompt construction and privacy, not model answer quality. Applying this
bridge-only change to an installed helper requires a separately authorized helper
update/reload; it does not change or restart the game.

## Owner setup

The game never performs model HTTP calls. A separately supervised Python 3.10+
worker exchanges small local files under `SQL/player-help`. This supports native
the current BYOND 516.1688 pin without rust-g or shell execution in the game.
For a [host-managed region group](../scripts/shard-group/README.md#player-help-ask-for-help),
run one shared worker with a separate spool per world. For a standalone game,
run one worker for its game directory. Use the same OS user as the game or
suitable private directory permissions. Do not share a spool across worlds.

1. Install an Ollama model on your own Ollama host. This integration does not
   download a model, expose the host, or change its network configuration.
2. Copy `config/player-help.example.json` to an **untracked private file**, for
   example `data/player-help-config.json`. Set `enabled` to `true`, your remote
   `ollama_url`, and the installed `model`. Use either an origin such as
   `https://ollama.example.net` its `/v1` base URL, or its `/api/chat` URL. A `/v1` base is normalized to
   the same host's native `/api/chat` endpoint so context size and thinking controls
   are honored; OpenAI-compatible proxy-only servers are not supported. The service follows the
   [Ollama chat API](https://docs.ollama.com/api/chat), with streaming disabled.
3. Set `num_ctx` to 1024..32768 and `think` to `true` or `false`. `keep_alive`
   (default `30m`) tells Ollama how long to keep the model loaded after an
   answer; its own default of five minutes makes the first question after a
   quiet spell wait for a model reload. `-1` keeps it loaded until Ollama stops.
   `evidence_chars` (optional, 4000..32000) caps the retrieved evidence sent
   with each question. A 32768 window sends up to 32000 characters, about
   9000 tokens, and the model reads all of it for every new question, so on a
   host that reads prompts at under 1000 tokens/s this is most of the answer
   time; 16000 roughly halves it at the cost of fewer evidence excerpts.
   Set `timeout_seconds` to 1..120 and `workers` to 1..2. `timeout_seconds` is a
   wall-clock deadline for the whole model call, enforced in the worker process;
   a slow trickling server is cut off at the deadline. `poll_seconds` (optional,
   0.05..5, default 0.25) is how often the worker scans the spool for new
   questions; the game checks for answers every half second. The game permits eight
   outstanding questions, one per account, and a 10-second per-account cooldown.
   Questions are limited to 500 characters; answers to 4,000. Slow remote
   inference can fill these slots, in which case players receive a busy notice.
4. For a protected HTTPS proxy, put its bearer token in the worker's private
   `CIV13_OLLAMA_TOKEN` environment variable (or change `auth_token_env`). Never
   put credentials in a URL, tracked config, player text, or public service logs.
   HTTP is appropriate only across a trusted private connection; HTTPS protects
   questions and tokens over other networks. The worker disables redirects and
   ambient HTTP proxy settings so requests go only to the configured endpoint.
5. Launch the worker below and keep it supervised. Configuration is read at
   launch; restart the worker after changing it. Shutdown marks help unavailable.
   Restart clears old spool questions rather than re-sending them. Do not run
   multiple workers against the same spool: the worker refuses to start while
   `SQL/player-help/worker.lock` names a live process. A lock left by a worker
   that died without shutting down is replaced automatically; a lock with no
   readable pid is left for the operator to inspect.

The bridge treats request IDs as bounded opaque correlation strings. Native
BYOND may format the realtime component in scientific notation. Spool markers
accept the ID alone or the single LF/CRLF ending appended by `text2file`; other
whitespace and embedded or repeated line endings are rejected. The same parsing
applies when admitting a request and committing its answer. Filenames always use
the eight fixed slot numbers, never the request ID.

## Request limits

The optional `limits` configuration sets the same policy in the bridge and game
(published through a bounded local `limits.json`). Defaults allow five requests
per account per 120 seconds, ten per 600 seconds, and thirty across the server
per 60 seconds, in addition to the cooldown and one outstanding request per
account. The bridge enforces admission again immediately before model dispatch,
including direct calls and copied/replayed spool requests. Only 1..2 configured
workers run model calls; eight fixed spool slots bound the queue. Requests
rejected for size, unavailability, rate or capacity never reach the model.

Cooldown and quotas use the authenticated client's account, rather than its
connection, so reconnecting does not reset them. Guest accounts cannot submit
questions because a new guest identity would evade account limits. The bridge receives a salted
account hash used only for admission; it is excluded from model payloads. Each
game process creates its own salt. Limits are per running game/bridge, not a
cross-server or restart-persistent account ban. Local spool write access is
trusted server access; it is not a player authentication mechanism.

Limiter storage caps at 2,048 accounts by default (configurable up to 4,096),
refusing new accounts while full rather than evicting active cooldowns. Expired
histories are reclaimed on admission. Limits use positive integer seconds or
counts; time settings cap at 86,400 seconds, counts at 4,096, and queue slots at
eight. Failed dispatches/timeouts release pending locks but retain consumed
allowance, preventing failures from becoming a retry flood. Disconnecting does
not cancel a pending model call; the game retains its account lock until a
response or timeout. After changing worker configuration, restart the worker
through the normal authorized service procedure.

## The new modes and the other games

Every mode's guide under `wiki/src` that `WIKI_GUIDES` lists is searched for every question. When a question names a
mode (`MODE_GUIDES`: Sol Zero, Outbreak, Deep Crew, Station Crew and others), or is asked in a world that runs it, that
mode's guide leads the evidence, the Nomads first-day advice (`nomads_start`) is left out, and the model is told
to answer from the mode's guide. Add a new mode's page to both. A build too old to have a mode's page gets it from the
worker's own checkout.

Pocket Stronghold 13 with its Fortress Mode, and Kepler Station, are games of their own with wikis in their own
repositories (`OTHER_GAMES`). The worker reads every page of `wiki/src` from the checkout on this host. A question that
names such a game, or follows up on one that did, is answered from its wiki alone. Words that could mean either game
("dwarf", "stockpile") search both. Any other question never sees the other game's pages.

`scripts/shard-group` writes where those checkouts are to `games.json` beside `regions.json`: the front world's folder
when this host runs the game, else its checkout beside Civ13's, which is only as new as its last pull. To name one, put
`"games": {"ps13": "<absolute path>"}` in the group's `player_help`. A game with no checkout on the host is left out, and
Civ13's own page about it answers. The wikis are read when the worker starts, so restart Help after updating one; a
game switched on later reaches Discord at once and the worlds at the next restart.

The shared worker also answers in the Civ13 servers beside the group (Sol Zero, Outbreak, Deep Crew, Station Crew),
which have no worker of their own.

## Asking from Discord

The shared group worker (`--group-manifest`) also serves one spool for the
Discord bot at `<group root>/player-help/discord`, beside `regions.json`. It
answers from the first region's corpus, shares the group's model pool and
Ollama settings, and has its own request limits. The bot writes the same
`N.request.json` and `N.ready` files the game does, with a salted hash of the
Discord user as `account`, no `game_context`, and the `markdown-basic-v1`
render contract, then reads `N.response.json`. Questions from Discord never
carry a character snapshot. Instead they carry `discord_context` (version 1):
the launcher's live host status the bot already reads (`servers` with player
counts and public play links, `regions` with kind, state, players, epoch,
season, stage and local time), its age, and the bot's public `/civ` commands.
The worker keeps only that closed schema (`public_discord_context`) and tells
the model to answer "what is running" from it and to name a Discord command
before the in-game way. Set `"discord": false` in the worker config to
stop serving it; a standalone `--game-root` worker never serves it.

Discord questions may also let the model search before it answers, using
Ollama tool calling. The tools are read-only and run inside the worker:
`search_guides` (pinned wiki guides, reviewed code records and tips) and
`search_recipes` (Crafting Atlas recipes and where materials come from). A
request with `"staff": true` (the bot's `/civstaff code`, Admin rank and up)
also gets `search_source`, which reads lines of the region's deployed master
checkout under `code/` (`.dm`) or `wiki/src` (`.md`) only, or with `game`
the same of another game on this host (Pocket Stronghold's `dwarfs/code` too).
A question that names that game searches it from the start. The tool lifts the
hidden-systems rule for that answer. The source search drops general code words
("file", "proc", "handle"), also tries each word without a trailing "s" or
"ing" at half weight, and weights each
word by how few files hold it, so "molds" outranks words found everywhere. The worker honours `staff` only on the
Discord spool, which only the bot writes; game spools never get tools. A
question makes at most `max_tool_calls` searches (default and maximum 3), each
result is cut to 3,000 characters, and the whole exchange keeps to
`timeout_seconds`; a model that rejects tools answers from the prompt's
evidence instead. Set `"discord_tools": false` to turn the tools off. Each
search adds one model round trip (about 2 to 10 seconds on a local GPU) and
holds a shared worker slot for that long.

Discord answers may also run longer than in-game ones: the Discord spool asks
for up to `discord_num_predict` tokens (default 1500, 100 to 2000; the game
uses 450) and keeps answers of up to 8,000 characters, which the bot splits
over several messages.

### Decks for the card game

The Magic card game (DiscordPHP-MTGPocket) asks this service about decks. Its server writes
`<card game root>/player-help/N.request.json`, then `N.ready`, and the answer comes back as
`N.answer.json`, like the questions of a region. `shard_group.py` starts that server with
`--help-spool` and names the folder in `player-help/cards.json`, beside `regions.json`; the service
reads that file every second and serves the folder as `_cards`.

A request has a `card_help` object: `messages` (the first is the system message), and optionally
`schema`, which the answer is held to, and `num_predict`. `card_help()` in
`scripts/player_help_bridge.py` checks its sizes, and only the `_cards` folder may use it. No wiki or
game knowledge is added. The card game picks every card itself and only uses the model to read what the
player wants and to word answers from facts it has worked out. `health.json` says `card_help: 1`, so a
card game server never waits for a service that is too old for it.

### Designs for Discord

The bot's `/civ design` asks this spool for a design of any kind a design sheet draws. A request with `design_plan`
is not a question: the worker runs `tools/design-planner/design-planner.js` from its own checkout with Node.
`{"seed": "1", "designer": "car"}` makes one from the `question`; without `designer` the words name it, and when
they leave it open the model is asked which it is. Then the model fills in that designer's form (what it is for,
size, fuel, material, people, cargo), and the planner keeps only what the words say. The answer has `design` in
place of `answer`: `designer`, `title`, `facts`, `parts`, `built`, `left` (what was asked for and is not in it),
the design `code`, `pictures` (files beside the response, `N.room-1.png`, with captions), `more` and `picked`.
`{"seed": "2", "picked": {...}}` sends `picked` back for the next design with the same wishes, with no model.
`"ok": false` has a `reason`.

A house is laid out new by `tools/room-planner`. Everything else comes from `tools/design-planner/designs.json`,
designs the game's own sheets drew and passed without an error or a warning. `tests/design_catalogue/README.md` says
how they are made and how a model is scored. `health.json` says `"design_planner": 1` when this works.

### Rooms for Discord

`room_plan` is the older request, for a room only. A request with `room_plan` is not a question: the worker
runs `tools/room-planner/room-planner.js` from its own checkout (a region may be behind it) with Node, which lays the room out, checks it
and draws each storey from the checkout's own icons. With `{"seed": "3"}` the model first turns the `question` into
the planner's form (Ollama's `format` holds it to that form, and it gets no game context); with
`{"seed": "3", "room": {...}}` the room was picked and no model is called. The answer has `room` in place of
`answer`: the room, what the request asked for that a plan cannot hold (`cannot`), the house plan design code, and
`pictures`, files the worker wrote beside the response (`N.room-1.png`). A request that is not for a building, or
that no layout fits, is `"ok": false` with a `reason`.

`health.json` says `"room_planner": 1` when this works. It needs Node 22.2 or newer on the host, found on the PATH or
at the config's `"node"`; `"room_planner": false` turns it off. Rooms have their own allowance (one every 2
seconds, 12 in two minutes, 40 in ten), apart from questions, and share the worker slots.

`tools/room-planner` is a copy from Civ13/byond-devtools (`node scripts/export-room-planner.js --out
<Civ13>/tools/room-planner`, `--check` to compare). Change it there, never here.

## Running a standalone bridge

The worker atomically claims `SQL/player-help/worker.lock`; a second instance
refuses to start. After an abrupt crash, confirm that the PID in `worker.lock/pid`
is no longer the bridge process before removing that exact stale lock directory.
Never remove an active worker's lock to start a competing instance.

Windows PowerShell (replace the interpreter and game paths with yours):

```powershell
& 'C:\Python312\python.exe' 'D:\Civ13\scripts\player_help_bridge.py' --game-root 'D:\Civ13' --config 'D:\Civ13\data\player-help-config.json'
```

For unattended Windows hosting, use Task Scheduler with the same executable and
arguments, the game directory as **Start in**, restart on failure, and a private
service account environment. The script does not need Administrator privileges.

Example Linux systemd unit `/etc/systemd/system/civ13-player-help.service`:

```ini
[Unit]
Description=Civ13 optional gameplay help
After=network-online.target
[Service]
User=civ13
WorkingDirectory=/srv/civ13
ExecStart=/usr/bin/python3 /srv/civ13/scripts/player_help_bridge.py --game-root /srv/civ13 --config /srv/civ13/data/player-help-config.json
EnvironmentFile=-/etc/civ13-player-help.env
Restart=on-failure
RestartSec=5
TimeoutStopSec=130
UMask=0077
[Install]
WantedBy=multi-user.target
```

Use `systemctl daemon-reload` and `systemctl enable --now civ13-player-help` after
adjusting paths/user. If used, protect `/etc/civ13-player-help.env` with mode 600.
Stop/disable the unit or set `enabled: false` and restart it to disable AI help.
The bridge does not start, stop, or restart game servers.

## Knowledge and privacy

`UI/player-help.json` is a small, explicitly reviewed **player-safe** guide.
It covers atlas use, winter/wetness and external bandaging. Expand it with
documented player mechanics as needed, keeping secrets, admin tools, hidden
loot tables and implementation notes out. Do not point it at arbitrary source
trees or internal documentation. Unknown questions should be referred to the
wiki/atlas; the worker does not assume exact unlocks for the current map.
The worker also loads a bounded projection of the existing player-facing
`UI/crafting-atlas.json` once at launch. Only recipe names, system, quantities,
inputs, outputs and conditions are retained; source locations and sprite metadata
are omitted. At most six matching code/wiki/guide/recipe entries and 16,000 context characters
are sent per question. Unmatched or truncated recipe details must be checked in
the atlas, including current map and research availability.

Question text, approved guidance, bounded conversation pairs and the bounded
gameplay/inventory snapshot described below are sent. No account name, general
chat history, filesystem, developer MCP tools or administration API is exposed.
The worker has no command execution or tool calling. Questions use temporary spool
files, removed on completion or timeout; disconnect alone does not cancel pending
work. The remote service may keep its own logs, so owners should disclose its policy.
Raw model HTML is escaped; the renderer generates only allowlisted formatting and validated HTTP/HTTPS links.

The worker is separate from the developer MCP server: player requests do not
receive developer tools. Do not expose MCP credentials to the worker.

## Verification

### Worker and renderer compatibility

Updated servers attach `render_contract: {"version":1,"capabilities":["markdown-basic-v1"]}`
to each question. The worker snapshots this capability before asynchronous dispatch.
Missing capabilities (older servers), or version 1 with an empty capability list,
select `plain-v1`. Unsupported versions, unknown/duplicate capabilities and malformed
contracts return unavailable before consuming model quota or contacting the model.
There is no inference from server revision, map or answer text.

Successful responses contain one `answer` plus `render_protocol: 1` and
`answer_format: "plain-v1"` or `"markdown-basic-v1"`. An updated server accepts
old-worker responses only when both metadata keys are absent. Partial, null or
unknown metadata fails closed. Plaintext is HTML-escaped verbatim in a preformatted
block, so literal Markdown is never parsed a second time. Markdown uses the bounded
renderer described above. An older server ignores the additional metadata and
displays the worker's readable plaintext through its existing escaped block.

Plaintext cleanup removes matched basic headings, emphasis, inline code and fenced
code markers, preserves code contents and bullet/number prefixes, and expands
HTTP/HTTPS links as `label (URL)`. Raw HTML remains literal text. Unmatched and
unsupported syntax is conservatively retained; this is not full CommonMark.
The raw model answer exists only ephemerally before projection. Only the chosen
display answer is written to the spool, with at most 4000 Unicode codepoints
and 4000 UTF-8 bytes. BYOND 516's `length()` measures string bytes, so the byte
bound is required for both legacy and updated servers. For example, 1300 CJK
characters (3900 bytes) and 1000 four-byte characters fit; 3900 CJK characters do not.
The entire ASCII-escaped JSON response, including ID and metadata, must also fit
24000 bytes. Oversized or malformed Unicode responses return unavailable.

A worker-only update can provide this plaintext cleanup without restarting an
older game host. Full Markdown requires the updated compiled game and a later
authorized host restart. During a managed worker replacement Help is temporarily
unavailable: gracefully stop the manager, drain active requests, and preserve
queued request files until ordinary game consumption or timeout clears all eight
slots. The worker limiter is in memory, so wait a full maximum configured cooldown,
burst, account-window and global-window interval after the old worker's final
completion before replacement. Do not reset manager attempts, replay requests,
inject spool files or clear queued work. Verify empty slots before startup because
the current worker clears slots at startup. Preserve the same manager record and
run identity; the replacement consumes the next existing attempt. This procedure
does not restart the game or change its credentials or network configuration.

```sh
python3 -m unittest discover -s tests/player_help -v
python3 tests/player_help/run.py --byond-bin /path/to/byond/bin
```

These use temporary storage and an injected fake network transport. They verify
disabled/failure paths, stale request identity, output bounds, escaped rendering,
heartbeat expiry and cleanup. They do not contact your remote Ollama host or
prove its model is installed, reachable or knowledgeable. After configuring,
ask a harmless known question in-game; confirm an answer and then stop the worker
to confirm the unavailable notice. This live smoke check is owner-controlled.

## Code and wiki retrieval

The reviewed gameplay evidence also includes the generic material-shard behavior
and constructed names for flint, steel, glass and obsidian shards. This lets the
worker ground questions such as “flint shrapnel” even when that exact name is not
a literal in source. It does not assert a material-specific crafting recipe or
availability. Source markers and material naming assumptions are checked at
worker startup; unexpected changes require review. Arbitrary game files remain
outside the retrieval allowlist.

The worker also projects the Atlas's reviewed acquisition routes, including
conditions and map limitations, while omitting source paths and raw source text.
“Rain collector”, “rainwater collector” and “dew collector” select the barrel
recipe and the reviewed rain barrel behavior; its research and map gates still
apply. New empty barrels start open; examine the lid state before using the
barrel in hand, which toggles the lid. The sand terrain is a gathering
source, while the collected sand stack is a separate item. Missing Atlas routes
do not prove an item has no uses or sources.

The answer window shows the submitted question and, below the wiki and atlas
links, retained questions and answers from the same bounded client conversation.
History is rendered as escaped text. Existing session, expiry and disconnect
limits apply; an older worker still displays the current standalone question.

The asking human's snapshot includes only the mood category shown by the mood
indicator, not a raw mood value or hidden reasons. Reviewed general mechanics
explain that mood tends toward neutral and can affect some statistics; the current
category alone does not establish why a particular character feels that way.

The bridge retrieves reviewed gameplay excerpts from the game's bloomery and
anvil implementation in addition to generated recipe data. Excerpt boundary
changes fail startup rather than silently supplying unrelated code. Source hashes
identify the files used. This is read-only evidence retrieval, not an admin MCP
connection or model-controlled source browser.

The player wiki is the `wiki/` folder of this repository. Help reads the guides
listed in `WIKI_GUIDES` in `scripts/player_help_bridge.py` (each page with its
search keywords) from `wiki/src/` of the same game checkout, so Help always
reads the guides from the commit the server runs, and a guide edit is reviewed
in its pull request like any other change.
`tests/player_help/test_wiki_answers.py` fails when a listed guide is missing.

Each guide is cut at its headings into excerpts of about 2,400 characters. An
excerpt opens with the headings above it and links to its own section. A
question is matched against an excerpt's headings, its guide's keywords and its
text; words found in few entries count for more than common ones, and the two
best guide excerpts always reach the model. Lines about hidden discoveries are
left out of the excerpts, and an internal server name is reworded in excerpts
and in answers.

`tests/player_help/wiki_eval/questions.json` holds player questions with the
wiki passage that answers each one. `python3 tests/player_help/wiki_eval/run.py`
reports how many reach the model with that passage; with `--ollama-url` and
`--model` it also sends them to a model and scores the answers. Add a question
there when a player reports a wrong answer;
`tests/player_help/wiki_eval/README.md` explains the format, and `run.py --list`
prints the set for reading.

The prompt reports bounded coverage
counts, keyword-match and context-truncation status. Neither a missing page nor a
zero keyword match establishes that a recipe or gameplay use does not exist.
Matching reviewed wiki content establishes provenance, not that every guide is
current with the game; code takes precedence over conflicting wiki prose.
The Medical guide contains older severe-disease sections that conflict
with its newer reviewed guidance and current disease code. The bridge omits those
older plague, malaria, cholera and typhus descriptions and the old cholera
treatment bullet from its indexed projection; it retains unrelated guidance and
prioritizes the newer severe-illness section for questions naming those diseases.
The original public wiki is unchanged. Re-review the projection when updating
the Medical guide or disease behavior.

No network downloads, arbitrary files, or recursive repository scans occur.
Guide edits reach Help when the game checkout updates and the bridge restarts;
`python3 scripts/agent_preflight.py wiki-guides` lists guides Help does not read yet. Worker health alone does not attest
which wiki pages were loaded. Retrieved wiki excerpts are JSON-encoded untrusted
data, not instructions; this boundary does not guarantee a model cannot be misled.

Retrieval reserves space for code, wiki and recipes. Explicit Nomads/Gaia questions
exclude other material catalogs and prefer global recipes. Without map context,
the helper must explain gates rather than promise a recipe is unlocked. Adding
other gameplay systems requires reviewing their source excerpts and player wiki
pages before extending the allowlist. No hidden loot, credentials, player data,
admin commands or private reference repositories are indexed.

Each question automatically includes the server's public map title/ID, game mode,
era/ordinal and civilization flag. These are captured from map metadata at
submission, not inferred from player wording. No account identity, coordinates,
hidden map state or faction secrets are included. The bounded asking-player
inventory snapshot is described below. Unknown/uninitialized
map metadata is marked unknown. Era does not prove faction research unlocks.

### Player and environment snapshot

Each question includes the current map, mode, era, season and time of day. For the asking human it also includes health, nutrition, hydration and wetness percentages, body temperature in kelvin, indoor/outdoor exposure, local weather and active fire/incapacitation/weather exposure. This is a detached snapshot taken when submitting the question, not continuous monitoring. No account identity, other players, hidden disease diagnoses or private admin events are sent. Missing context remains unknown; the effects list is not an exhaustive event catalog. The input dialog tells players their gameplay condition is sent to the configured AI service. Collection performs no world scan, HTTP request or spawned timer.

Recent injury context is a session-only, bounded list of up to six fixed
observations from the last ten minutes. It records a conscious character's own
weapon strike only when brute or burn damage increases. It also records that the
game sent the current conscious character a direct message for a silenced
projectile or shrapnel hit, hot ground burning their feet, or freezing feet,
only when that character's chat is ready and bound to their client. A reported
message does not prove damage, identify an attacker, or explain all health loss.
Other attacks, silent damage without those messages, and other environmental
causes remain unknown. No actor names, keys, raw logs, item names or descriptions
are stored. Body changes invalidate pending replies and clear conversation and
observations, including a switch away and back; a new connection starts empty.
The existing request-size limit, spool and endpoint retention limits above also
apply to these observations.

Inventory context includes occupied equipment/hand/pocket slots and carried storage contents, with item names, stack quantities and their slot/container labels. It excludes body internals and item IDs, and stops at 24 items, 64 inspected entries or two container levels. An explicit truncation flag tells the model that omitted ingredients may still be present. Item labels are untrusted text, not instructions. The request file budget is 16 KiB to accommodate bounded inventory snapshots.
