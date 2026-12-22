# Optional gameplay help checks

`test_conversations.py` uses injected transports and temporary storage to check
role-free closed schemas, follow-up reference retrieval, private independent
snapshots, reset/empty snapshots, failures, worker replacement without a private
cache, old/new renderer compatibility, Unicode and complete request envelopes.
These are offline tests, not a running installed worker or model.

The existing `run.py` native fixture includes `conversation_probe.dm` and executes
production reset/remember/expiry/enqueue/poll/request-size/action-validation
procedures. Only client/input/output boundaries are adapted to offline probe
mobs and a fixture-owned connected-client list. It covers copied tokens,
per-session isolation, generations, duplicate pending/replies, wrong correlation,
failure/timeout, Unicode clipping, limits, disconnect/reconnect and old workers.
The `conversation-generation` and `conversation-action` mutations must fail the
corresponding regression assertions. Added executable tests select the existing
Help CI suite; its two new controls run only in that existing step. Production
compilation separately checks actual client types and Topic integration. No
browser clicks, installed-worker restart or live inference are established.

Game CI accepts PRs targeting `master` and the exact `help-markdown-byond-html`
dependency branch so the focused conversation stack receives automatic native
checks. Push triggers remain limited to `master`; no wildcard base or privileged
PR trigger is added. The offline branch-policy test enforces this allowlist.
The original conversation head `bb35d68e3` had no game CI because it preceded
this narrow trigger correction; use the successor's actual CI results.

`test_render_protocol.py` uses injected transports to check old/new/rollback
capabilities, admission before quota, immutable asynchronous format selection,
literal plaintext/code/URL preservation and complete serialized response bounds
(ASCII, CJK, non-BMP and malformed Unicode). The native fixture additionally checks
response metadata validation and verbatim escaped plaintext. Offline tests do not
prove a worker was installed or a native Help dialog was opened.

`run.py` also executes `render-cases.json` through the actual production
`answer_markup()` and Markdown helpers. Cases cover the reported winter-help
bullet/bold answer, headings, numbered/indented lists, paragraphs and CRLF,
code-span/fence precedence, unmatched input, raw HTML, encoded injection,
unsafe/obfuscated link schemes and image suppression. `render-results.json`
retains the actual HTML. `render_contract.py` independently checks required
text, forbidden output, balanced allowed tags and HTTP/HTTPS-only attributes.
`test_markdown.py` proves the oracle rejects injected markup/unsafe links and
malformed structure. The existing escaping mutation now removes the actual
Markdown text encoder and must still fail its original escaped-HTML assertion.
These checks do not prove native browser layout; verify the actual Help dialog
separately under an exclusive UI allocation, without contacting a model for the
deterministic rendering cases.

`run.py --byond-bin <BYOND-bin> --prepare-only --output <new-directory>`
writes the exact fixture and hashes without compiling or starting BYOND. This
supports an external coordinator's bounded process supervisor while a native
resource hold is active. Preparation does not verify a compiler version.

Run Python bridge tests with `python3 -m unittest discover -s tests/player_help -v`.
`python3 tests/player_help/run-spool-controls.py` requires temporary source
mutations of the old ID validator, admission marker and completion marker to fail
the native scientific-notation ID plus CRLF round trip. The spool tests also
reject malformed/oversized IDs, path or command characters, embedded/repeated
line endings and stale completion markers. These use injected model transports.
All storage is temporary and HTTP is an injected transport; no remote Ollama calls.

`test_recipe_context.py` checks the actual primitive-sawmill legacy catalog row
against its material recipe and captures the real bridge prompt through an
injected transport. Exact Material condition grammar maps floor/one-per-tile
0/1 flags to surface/duplicate rules and labels deciseconds as a base simulation
duration adjusted by strength and crafting (crafting squared), with rounding and
interruptions. All recognized installed Material rows retain their research/map
gate clauses. Unknown, malformed and unrelated conditions are not reinterpreted;
expansion beyond the existing 500-character budget reports unknown requirements
instead of silently dropping a gate. Existing recipe/prompt/privacy bounds stay
in force. These tests generate no model answer and do not establish live answer
quality. The running helper builds its corpus at startup; source changes need a
separately reviewed helper reload before they can affect it. No game build or
catalog regeneration is needed for this legacy-catalog formatting correction.

The transport deadline test verifies the child-process timeout contract, not a
network benchmark. Cases cover identity reuse, no replay, disabled/failure,
bounded answers, no source metadata and exclusive worker ownership.

Run `run.py --byond-bin <516.1688-bin>` and repeat with
`--negative-control escaping`, `heartbeat`, and `identity`. These compile the
actual production DM help service with minimal process/global adapters and no
normal world startup. The native fixture verifies heartbeat startup/expiry,
malformed files, escaped HTML, request identity and disconnected-slot cleanup.
The runner requires the exact 516.1688 compiler banner by default, matching
`tools/byond/version.json`. For historical 516.1681 fixtures, explicitly pass
`--expected-byond-version 516.1681` and use that version's binaries; accepting a
compiler version does not establish that its native assertions passed.
It compiles with hub visibility disabled, refuses port opening and client admission,
and uses isolated disk files. Native assertions check the closed port and refusal
to reopen it. The external supervisor separately rejects non-loopback connections.

Client ownership and absence of a duplicate mob verb are source-checked. The
production verb, window and action-handler bodies run relocated to a mob proxy
with an injected connected-client list; the fixture keeps the last window each
proxy was shown. Questions go through the real action handler and server enqueue;
same-account proxy reuse checks admission, not real login or body transfers. The probe
checks that the window opens while the helper is unavailable without spending
allowance, that refusals and failures appear in the window with the question
kept, ready request publication and failure cleanup. Native browser delivery
and client timeout notification, login/reconnect and body transfers remain
unverified by this isolated fixture.
No remote endpoint, deployed bridge or model knowledge is tested. Game compilation
is separate; screenshots are unnecessary for these file/protocol contracts.

CI selects this suite when its executable tests are newly introduced by this PR,
or when extensive regressions are explicitly enabled. Ordinary future edits do
not enable existing regressions automatically.

The native probe checks season/time, asking-human condition, active fire and detached fresh snapshots. `--negative-control player-context` replaces real health with a constant and must be rejected. Bridge tests verify the final prompt carries projected context while excluding identities, diagnoses, unrecognized effects, booleans used as numbers and nonfinite values. These are production-path fixtures with minimal human/area adapters, not client or complete-world acceptance.

The combined inventory budget probe counts entry and child visits in a generated
copy of production code. A bag with 70 non-item children must stop at exactly 64
combined inspections; `--negative-control inventory-budget` restores the faulty
doubled-child counter and must fail that boundary assertion.

Rate-limit probes exercise production account reservations, cooldown, burst and
long-window quotas, account-state capacity, global quota/queue saturation,
disconnect retention, timeout, response failure and write-failure cleanup.
Repeat with `--negative-control rate-limit`, `window-first` and `disconnect` to
remove those guards in generated source. Each must fail its named assertion
without runtime errors. `--output <new-directory>` preserves logs and source
hashes. These probes never connect to the retained game or an external LLM.

The Python suite also calls the real bridge dispatch boundary directly with
injected transport/clock: rapid repeats, account continuity, concurrency,
global saturation, state capacity/expiry and transport timeout are covered.
`run-bridge-control.py` removes admission from generated production source and
requires the direct rapid-repeat assertion to catch it. Account hashes must
never appear in the captured model payload.

`test_bronze_retrieval.py` captures the real prompt using the full installed atlas
and reviewed code, without wiki pages or model/network calls. Bronze production
and availability are one ranked evidence record so an ingot query cannot retrieve
manufacturing while losing its research gates. Exact source markers and bounded
file/excerpt sizes fail closed on drift. Source hashes cover kiln, molds, oven,
anvil and research/crafting gates. Controls remove the new evidence and reject
other-map recipe contamination. Bronze and toxin records are priority records
(#4195): a matching question sends the whole record or none of it. Optional
evidence shrinks first, then the oldest history pairs; when the bare record still
cannot fit (for example `num_ctx` 4096), the worker answers with an explicit
`evidence: insufficient` reply and makes no model call. Captured-prompt cases cover
long history at 8192/16384/32768, low context and a small `evidence_chars` cap.
Passing retrieval does not establish a model's answer quality, live faction
unlocks or a deployed worker.

Animal injury evidence (2026-10-30): `test_animal_attack.py` checks the direct
simple-animal combat path's audit-log parity and pre-hit visibility/actual damage
or detachment guards. This is a source contract, not native combat execution.
`test_animal_context.py` captures the real worker prompt through an injected
transport: confirmed alligator limb loss, missing/stale evidence, bounds and
private-field rejection. The existing native `injury_probe.dm` additionally
prepares production retention/body-projection assertions with fixture-owned
clients/organs; preparation alone does not execute those assertions.

Help does not read `attack_log` or dump `vars`. Legacy attack logs contain admin
identity information and record attack attempts, not proof of damage. Help keeps
at most six structured observations for less than ten minutes in the authenticated
client/body session; body changes, disconnect and conversation reset clear them.
Animal provenance is captured before a visible attack, committed only after actual
damage or confirmed limb detachment, and uses fixed labels (`alligator` or generic
`animal`) rather than arbitrary names/identities. Current external body-part
brute/burn/missing state is an eleven-part allowlist, not evidence of a cause.
Older wounds, unseen sources and causes absent from the snapshot remain unknown.
This source change requires separately authorized game/worker updates to affect
live Help; no deployment, restart or live inference is part of these checks.

`test_toxin_context.py` captures the exact reported poison-damage question,
aliases and follow-ups with injected transports. It verifies the complete compact
mechanics record survives generic damage matches and accepted envelope budgets;
insufficient budgets dispatch nothing. It checks empty-observation uncertainty,
hidden-field exclusion, qualified negative nutrition/hydration values, and
source-section hashes, changes, encoding and bounds. These are offline bridge
contracts, not a current-player diagnosis, model-quality or native gameplay test.
Run this file alone with `-m unittest discover -s tests/player_help -p test_toxin_context.py -v`.

Answer-context quality (2026-11-02): `test_context_quality.py` captures the real
prompt through an injected transport. It checks that round-start tips from
`config/tips.txt` are retrievable, that the asking player's job title (`role`,
sent by `game_context()` only when a job is assigned) is bounded and steers vague
questions toward the matching role or game-mode guide without outranking
question matches, plural folding with stopwords removed before folding,
per-source diversity so near-duplicate rows cannot crowd out a guide, and that
the prompt fits the configured `num_ctx` (default 8192) while larger windows
admit more evidence. Help reads the guides listed in `WIKI_GUIDES` from
`wiki/src/` in the same checkout, and the tests check every listed guide loads.
The native probe asserts the role snapshot is absent without a job and detached
once captured. No model answer quality is established by these checks.

Urine collection grounding in `test_bridge.py` captures the real bridge prompt
with an injected transport: pee/piss/urine aliases, follow-up questions, complete
priority evidence under a bounded budget, unrelated questions, and reviewed
source drift. Removing the record reproduces the missing collection guidance.
This verifies retrieval, not a live model answer or in-game collection. The
bridge builds its corpus at startup; deployment and worker restart remain
separate operations.

Lands on another build (2026-12-22): one shared worker answers for every land, and each
land's reviewed notes are checked against that land's own code. `test_reviewed_notes.py`
checks that a note whose code differs is left out and logged while the rest still answers,
that a build without `wiki/src/` reads the worker's guides, that unsafe paths still stop
the load, and that nothing is left out on the current code.
