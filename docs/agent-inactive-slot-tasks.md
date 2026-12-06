# AI tasks for an inactive character slot

A verified player can assign work to one of their own inactive characters while playing another slot. Characters shows progress and can revoke the single active assignment. Standalone workshops support ongoing wood stock and plank orders. The preview also offers short flint and study tasks. This is separate from disconnect protection and active-character AI handover.

## Gathering and study preview

An opted-in persistent world can offer **Gather one flint** in **Characters** for an owned, awake, inactive body after its ordinary return cooldown. It is a staff test of the inactive-slot pipeline: only clients with debug rights see the button, and the window refuses the action from anyone else. The job searches a reachable rock without moving or picking up other items. The slot card reports waiting, active, completed or stopped work and offers **Reclaim AI control**. Normal Play and Continue still follow their usual rules. The job expires after two minutes or three unsuccessful searches.

An enrolled shard needs updated region transfer agents and coordinator. The coordinator checks that the exact slot has an explicit home in the requesting region and that every enrolled agent reports clear custody at the same ledger revision. The game checks at assignment and before an award. A missing home, stale ledger, travel, arrival waiting for its owner, or unavailable service blocks work. The custody request cannot claim a home, move a character, or create a body. After ordinary arrival and the owner's return, the eligible inactive slot can take a fresh assignment on its new home shard.

The coordinator allows each account one inactive job across the realm, including when that account owns slots on different home shards. Each assignment has its own expiring grant. Reclaim, unlink and loss of custody stop the local job and release that exact grant. An undelivered release expires automatically. An old grant cannot award work or release a newer assignment, and a recent award proof briefly blocks reacquisition until its delivery window closes.

In a sharded realm, use **Characters** while playing the active slot. A request goes through the private transfer service to the inactive slot's confirmed home. The home must be awake and have the exact eligible body. **Check AI job** reports a running or waiting assignment, and **Reclaim AI control** cancels the matching grant even if the owner's Discord link has since been removed. If the home is offline, stale, or handling travel, the request returns a reason and expires without waking the land. The player keeps playing their current character.

**Study Basic Toolmaking** requires the eligible inactive character to hold a readable chapter in their active hand. The assignment uses the ordinary study rules and completes only when the character learns the chapter. It keeps the two-minute limit and stops if the book, eligibility, or authority changes. Study choices run through the script without a model call.

The host sets `allow_inactive_slot_jobs <agent>` for an existing `characters`-scope agent and runs `python3 tools/agent-control/inactive_jobs.py` with the ordinary agent connection configuration. The worker uses scripted choices by default. `--choose-with-model` uses the already configured model and context limit to choose among at most four direction labels. It receives no account identity, chat, history or object references. When a decision is pending, other assignments keep using scripted choices. Reclaim and stale observations invalidate late work.

The owner needs a current Discord link recorded by **Verify Discord**. A launcher ticket alone does not grant durable permission. An unavailable verifier and a valid revision removing the link stop work for distinct reasons. Neither is needed for **Reclaim AI control**. The [online handover and disconnect follow-up](https://github.com/Civ13/Civ13/issues/8677) tracks extending the shared gate to those modes, including queued and delayed completions after unlink.

## Wood stock, planks and stone bricks

On an opted-in persistent world, play the character who will work.
Use **Designate Work Chest** on an empty, unlocked hewn log chest. Leave the
character awake within reach of the chest and outdoor live trees, with a
chopping tool in hand. For plank orders, fit a sharpened flint blade in a
primitive sawmill within reach while playing that character.

From **Characters** while playing your other slot, select **Start wood orders**
and enter a log stock target between 1 and 40. A tree yields its ordinary batch
of logs, which can put the chest above the target. To make planks, use **Queue
planks** to add up to four orders, each for 1 to 40 planks. The mill consumes one
log and a use of this character's blade per plank and deposits the plank and
bark in the chest. Orders only use logs this assignment gathered. Existing
contents and other players' blades are excluded from work orders. Normal
manual access to the chest and mill still applies.

Use **Queue stone bricks** for an even quantity from 2 to 40. Leave real stone
blocks in the worker's hand beside an anchored mason's saw. The worker needs
the usual brickmaking research. Each cut consumes one held block and puts two
bricks in the work chest. It leaves materials already in the chest alone.
Plank and brick orders share the four-order limit and run in queue order.

The job runs in the server and can gather and stock the chest again as logs
are used. It waits for safe conditions, stamina, a reachable tree or usable
storage. At the stock target, a chest withdrawal or a new craft order wakes
the worker. Full chests, exhausted sources and blocked craft orders get longer
pauses between readiness checks. In a region group, use **Check AI job** for
the waiting reason, work done and remaining order quantities from the worker's
home. The home must already be running. **Reclaim AI control** cancels the plan.

Workshops pause during ordinary world saves, which keep the chest contents and
the remaining order quantities together. After a restart, designate your prior
chest again while playing the worker, then choose **Resume saved workshop** from
your other slot. The home checks the saved character life and land and asks the
coordinator for a fresh grant. If the coordinator still holds the old grant
after an abrupt stop, use **Reclaim AI control** when the home is back. The saved
order stays paused until you resume it. Take older logs out for manual use if
they already fill the target. A cut that is absent from an ordinary save has
neither its debit nor its output in that save.

The world renews a workshop's exact-slot grant with the region coordinator.
Reclaim retires the grant, and expired grants require a fresh assignment. A
changed slot selection or Discord link, a lost home, or a changed character
life stops work. The job checks custody again before committing each batch of
logs, planks or bricks. These checks also fence the recipe queue and other assignments
for the account.

## Follow-up scope

- Extend the typed recipe catalog when ordinary crafting paths can enforce
  their materials, station, output capacity and per-batch progress. Personal
  and faction orders can share recipe IDs and batch rules. The owner of each
  order still controls which ingredients and storage it may use.
- Evaluate adding the assignment controls to the separate pre-join Gateway roster. Keep ownership and home verification, with no automatic wake. Extend the status view with terminal receipts and explicit milestones. A host or server restart requires new consent for work to resume.
- Give the task a scoped, expiring server grant addressed to the host, owner, slot and saved character life. Bind its memory, pending decisions and action receipts to that identity and grant. A switch or Continue into that slot invalidates queued and yielded AI work synchronously before human admission. Revocation and supported human input taking over that same slot use the same path. Movement, chat or other ordinary input on the player's active slot leaves the inactive slot's explicit assignment alone. Keep the inactive and active slots' inventories, observations and memory separate.
- Different accounts can run jobs at the same time. When one model worker must serve requests serially, give runnable jobs bounded turns in fair rotation, with per-request timeouts and bounded retries. Keep routine actions independent of model requests where possible. Skip waiting or cancelled jobs, and discard late responses after the matching grant ends. A slow, failed or cancelled job must leave the others able to make progress.
- Reuse ordinary actions and verified game receipts. For gathering, check lawful access, terrain, tools, skill, stock and carrying limits. For progress toward research, check actual learned prerequisites, skill, materials, bench, book and faction or regional rights. Stop on completion, limit, changed authority, unsafe conditions or persistent infeasibility. Keep the first grant narrow and omit combat, cross-region actions and external actions. Preserve the normal rules for production, custody and ownership.

## Isolated acceptance

Use two ordinary durable slots under one eligible fixture account on an opted-in host. With slot A selected by the human, assign one bounded task to inactive slot B. Exercise a real game action and confirm that its receipt updates only B's task status and inventory or research. Confirm ordinary input on A leaves B running. Continue into B or revoke it while work is queued or yielded. Verify synchronous handback, no later effects from the old task, and one body for B. Reopen the fixture and verify the saved status remains available while work waits for a new grant. Also test active-slot, wrong-owner, busy and escrow rejections, and preservation of access and observed prerequisites during re-assignment.

On the same disposable host, start distinct jobs for two opted-in accounts during the same interval. Verify both advance with separate receipts and private memory even when one test model worker serves requests serially. Delay or fail one model response and observe progress on the other account. Reclaim one character with a decision or action outstanding, then let the stale response return. The reclaimed slot must see no new effects from that response, while the other job continues under its own grant.

Run `python3 tests/agent_observe/run.py --byond-bin <pinned-linux-bin> --sharded-custody` for the isolated sharded acceptance. It uses two closed worlds, two real transfer agents and the coordinator. It checks missing-home and stale-copy refusal, starts two owners' flint searches, and moves one slot into ordinary escrow while the search waits. The unaffected slot can finish. The source must award nothing and refuse a new assignment. The destination builds the ordinary imported body, refuses it while the owner has yet to return, and then checks a new assignment can award just one flint. The fixture supplies the post-reconnect boundary. Authenticated client verification is a separate acceptance step.

The same run starts two home worlds simultaneously with separate slots of a single account. It expects one assignment to win and both independent owners to gather. It then reclaims the winning grant and confirms the other world can take a fresh assignment. An old award and a repeated old release are rejected while the successor completes its own search. Unlinking a separate waiting assignment exercises cancellation without relying on a worker poll.

The remote dispatch case submits from the active slots' home, runs overlapping native flint actions on two existing inactive bodies on the other home, and reclaims one queued action after its owner loses verification. The other owner receives one flint. The fixture supplies authenticated command input at the Characters boundary. The socket tests exercise offline, stale and missing-home responses, command expiry and exact-grant routing.

Run `python3 tests/agent_observe/run.py --byond-bin <pinned-linux-bin> --sharded-work-orders`
for the workshop fixture. Two closed game processes submit typed Characters
orders to each other's homes. The check waits beyond the original lease,
reclaims one worker during a cut, lets the other finish, and restarts a home
from its ordinary world save. The fixture supplies the authenticated click
and chest designation boundary. Dream Seeker covers those UI interactions
separately.

Relevant paths include the [Gateway roster](../code/modules/persistence/region_gateway.dm), [durable slot authority](../code/modules/persistence/player_reclaim.dm), [character control](../code/modules/agent_control/agent_characters.dm) and [agent roadmap](agent-control.md).
