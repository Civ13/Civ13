"""Offline crafting-view policy and physical wait checks, not client rendering."""
import ast
import hashlib
import importlib.util
import json
from pathlib import Path
import re
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
# The reviewed master merged into this branch, including #3370's movement rule.
BASE = '01566713425d9e923b6ed2e18332113d48f6bc67'
HUMAN = 'code/game/mob/living/carbon/human/subtile_movement.dm'
STACK = 'code/game/objects/items/stacks/stack.dm'
WAIT = 'code/_helpers/mobs.dm'
FLOOR = 'code/game/turfs/floor_attackby.dm'
BRIDGE = 'code/modules/gameplay_bridge/bridge.dm'
MECHANICS = 'code/modules/gameplay_bridge/mechanics.dm'


def replace_reviewed_once(source, current, previous):
    """Inverse only an exact reviewed addition, refusing omission or drift."""
    if source.count(current) != 1:
        raise AssertionError('reviewed projection edit missing or ambiguous: ' + current)
    return source.replace(current, previous, 1)


def restore_crafting_projection(path, source):
    # The original crafting reference stays fixed. Later independently reviewed
    # changes are recognized exactly, not erased by broad pattern substitution.
    if path == WAIT:
        # A raw source file has both conditional signatures, while a projected
        # one has only the selected signature. Preserve both historic contracts.
        signature_tail = ', datum/ship_construction/ship_craft = null)'
        if source.count(signature_tail) != source.count('/proc/do_after(mob/user, delay,'):
            raise AssertionError('ship construction context must be optional in every wait signature')
        source = source.replace(signature_tail, ')')
        edits = (
            # Remove only the player-handover checks from the older crafting reference.
            ('\tvar/datum/agent_character/handover = agent_handover_in_progress(user)\n'
             '\tvar/generation = handover?.queue_generation\n\tuser.may_do_mob = FALSE',
             '\tuser.may_do_mob = FALSE'),
            ('\tvar/datum/agent_character/handover = agent_handover_in_progress(user)\n'
             '\tvar/generation = handover?.queue_generation\n\tvar/workload = user.survival_action_started(target, mining_context)',
             '\tvar/workload = user.survival_action_started(target, mining_context)'),
            ('if (!user || !target || (handover && !handover.handover_current(generation)))', 'if (!user || !target)'),
            ('\t\tif (handover && !handover.handover_current(generation))\n\t\t\t. = FALSE\n\t\t\tbreak\n', ''),
            ('\tif (. && handover && !handover.handover_current(generation, TRUE))\n\t\t. = FALSE\n\tuser.may_do_mob',
             '\tuser.may_do_mob'),
            ('\tif (. && handover && !handover.handover_current(generation, TRUE))\n\t\t. = FALSE\n\tif (mining_context',
             '\tif (mining_context'),
            ('\t\tif (ship_craft && ship_craft.workpiece)\n'
             '\t\t\tif (!ship_craft.fixture_stationary(target))\n'
             '\t\t\t\t. = FALSE\n\t\t\t\tbreak\n'
             '\t\telse if (target_loc', '\t\tif (target_loc'),
            ('\t\t\tif (ship_craft)\n\t\t\t\tif (!ship_craft.stationary(user))\n\t\t\t\t\t. = FALSE\n\t\t\t\t\tbreak\n\t\t\telse if (user.loc', '\t\t\tif (user.loc'),
            ('\n\tvar/original_step_x = user.step_x\n\tvar/original_step_y = user.step_y', ''),
            ('\t\t\t// A stationary action also stops on physical movement within its tile.\n\t\t\t// Explicit can_move actions retain their existing contract.\n', ''),
            ('user.loc != original_loc || user.step_x != original_step_x || user.step_y != original_step_y', 'user.loc != original_loc'),
            # Timed actions move the worker's limbs (limb_work.dm); drawing only.
            ('/mob/proc/limb_work_start(atom/target, delay)\n\treturn 0\n/mob/proc/limb_work_stop(number)\n\treturn\n', ''),
            ('\tvar/work_motion = user.limb_work_start(target, time) // limb_work.dm\n', ''),
            ('\tvar/work_motion = user.limb_work_start(target, delay) // limb_work.dm\n\n', ''),
            ('\tuser.limb_work_stop(work_motion)\n\tuser.survival_action_finished', '\tuser.survival_action_finished'),
            ('\t\tuser.limb_work_stop(work_motion)\n', ''),
            # Hunger by workload (tests/idle_metabolism): timed actions report their target.
            ('/mob/proc/survival_action_started(atom/target, datum/pickaxe_mining_action/mining_context)\n\treturn 0\n',
             '/mob/proc/survival_action_started(atom/target, datum/pickaxe_mining_action/mining_context)\n\treturn\n'),
            ('/mob/proc/survival_action_started(atom/target, datum/pickaxe_mining_action/mining_context)', '/mob/proc/survival_action_started()'),
            ('/mob/proc/survival_action_finished(workload)', '/mob/proc/survival_action_finished()'),
            ('\tvar/workload = user.survival_action_started(target)\n', '\tuser.survival_action_started()\n'),
            ('\tvar/workload = user.survival_action_started(target, mining_context)\n'
             '\tif (mining_context)\n\t\tmining_context.wait_workload = workload\n'
             '\t\tmining_context.wait_repeat_lock = check_for_repeats\n\t\tmining_context.wait_started = TRUE\n',
             '\tif (mining_context)\n\t\tmining_context.wait_started = TRUE\n\tuser.survival_action_started()\n'),
            ('\tif (user)\n\t\tif (check_for_repeats)\n\t\t\tuser.may_do_after = TRUE\n'
             '\t\tif (mining_context)\n\t\t\tmining_context.wait_started = FALSE\n'
             '\t\t\tmining_context.wait_workload = 0\n\t\t\tmining_context.wait_repeat_lock = FALSE\n'
             '\t\tuser.survival_action_finished(workload)\n',
             '\tif (user)\n\t\tuser.may_do_after = TRUE\n'
             '\t\tif (mining_context)\n\t\t\tmining_context.wait_started = FALSE\n'
             '\t\tuser.survival_action_finished()\n'),
            ('\n\tuser.survival_action_finished(workload)\n', '\n\tuser.survival_action_finished()\n'),
        )
    elif path == MECHANICS:
        # 2026 age: recipe max-era 8 is open-ended, so the canopy gate no
        # longer refuses ages after the Modern Age.
        edits = (
            ('\tif (!N)\n\t\treturn FALSE\n\tif (N.tree == "Main")', '\tif (!N || map.ordinal_age > 8)\n\t\treturn FALSE\n\tif (N.tree == "Main")'),
            # Faith focus perks retired: the canopy no longer has a Production discount.
            ('\t\tvar/paid = 5\n', '\t\t// Match stack.use\'s current production religion adjustment at completion.\n\t\tvar/paid = builder.religion_check() == "Production" ? 4 : 5\n'),
        )
    elif path == BRIDGE:
        edits = (
            # Storeys as z-levels (loft_storeys.dm): a storey floor hides like a z-level.
            (' || A.z != actor.z || storey_blocks(A, actor))', ' || A.z != actor.z)'),
            # Bridge actions reuse gameplay without being classified as player input.
            ('actor.set_action_intent(', 'actor.a_intent_change('),
            ('actor_client.cycle_movement_intent()', 'actor_client.m_intent_change()'),
            ('actor_client.Move(destination, direction, human_input = FALSE)', 'actor_client.Move(destination, direction)'),
            # Idle breathing (PR #10798): a breathing body is see-through behind its limbs, so ask how solid the person is.
            (' || limbs_own_alpha(A) < 255 || ', ' || A.alpha < 255 || '),
            # #3233: agent observations share the geometric line-of-sight gate.
            ('\t// Same geometric line-of-sight authority as hover and examine: an entity\n'
             '\t// masked on the actor\'s screen is not reported to the agent either.\n'
             '\tif (!los_read_allowed(actor, A, "observe"))\n\t\treturn FALSE\n', ''),
            # Routing relay: a relayed client also has no address, so local-only
            # verbs ask client.local_connection() (region_relay.dm).
            ('\tset category = "Admin"\n\tif (!holder || !check_rights(R_ADMIN, 0, mob) || !local_connection())',
             '\tset category = "Admin"\n\tif (!holder || !check_rights(R_ADMIN, 0, mob) || (address && address != "127.0.0.1" && address != "::1"))'),
            ('below.\n\tif (!holder || !check_rights(R_ADMIN, 0, mob) || !local_connection())',
             'below.\n\tif (!holder || !check_rights(R_ADMIN, 0, mob) || (address && address != "127.0.0.1" && address != "::1"))'),
        )
    elif path == FLOOR:
        # Dug pits: invert only the two exact tunnel construction changes.
        for current, previous in (
            # Cooperative mining across rocky mining floors and underground walls.
            ('\t\tif (istype(H))\n\t\t\tvar/coop_key = coop_mining_site_key("mining_floor", src)\n\t\t\tif((src.mining_in_progress && !coop_mining_active(coop_key, src)) || !coop_mining_can_join(coop_key, H, src))\n\t\t\t\tif (coop_mining_has_actor(coop_key, H, src))\n\t\t\t\t\tto_chat(user, SPAN_WARNING("You are already trying to break the rocky floor with \\the [C.name]."))\n\t\t\t\treturn\n\t\t\tvar/joining = coop_mining_active(coop_key, src)\n\t\t\t// Set mining_in_progress to TRUE to indicate the process has started.\n\t\t\tsrc.mining_in_progress = TRUE\n\t\t\tif (joining)\n\t\t\t\tuser.visible_message(SPAN_NOTICE("[user] joins in to break the rocky floor with \\the [C.name]."), SPAN_NOTICE("You join in to break the rocky floor faster with \\the [C.name]."))\n\t\t\telse\n\t\t\t\tuser.visible_message(SPAN_NOTICE("[user] starts to break the rocky floor with \\the [C.name]."), SPAN_NOTICE("You start to break the rocky floor with \\the [C.name]."))\n\t\t\tplaysound(src,\'sound/effects/pickaxe.ogg\',100,1)\n\t\t\tvar/timera = resource_power_delay(H, work_delay(H, 320, WORK_MINE, C), 6)\n\t\t\tvar/datum/pickaxe_mining_action/coop/coop = coop_mining_join(coop_key, H, C, src, timera)\n\t\t\tvar/done = do_after(user, timera, src, mining_context = coop)\n\t\t\tif (coop.finish_wait(done))\n\t\t\t\tvar/obj/item/used_pick = coop.best_pickaxe(C)\n\t\t\t\tcoop.reward_helpers("the rocky floor")\n\t\t\t\tcoop.release()\n\t\t\t\tmining_proc(H, 0, used_pick)\n\t\t\t\ttool_apply_work_wear(C, 1, H)\n\t\t\t\tresource_work_finished(H) // weighted_stamina.dm\n\t\t\t\tsrc.mining_in_progress = FALSE // Reset the variable to FALSE after finishing the breaking process.\n\t\t\telse\n\t\t\t\tcoop.release()\n\t\t\t\tif (!coop_mining_active(coop_key, src))\n\t\t\t\t\tsrc.mining_in_progress = FALSE // In case we abort mid-way.\n\t\t\treturn ..(C, user)',
             '\t\tif (istype(H))\n\t\t\tif(src.mining_in_progress)\n\t\t\t\tto_chat(user, SPAN_WARNING("You are already trying to break the rocky floor with \\the [C.name]."))\n\t\t\t\treturn\n\t\t\t// Set mining_in_progress to TRUE to indicate the process has started.\n\t\t\tsrc.mining_in_progress = TRUE\n\t\t\tuser.visible_message(SPAN_NOTICE("[user] starts to break the rocky floor with \\the [C.name]."), SPAN_NOTICE("You start to break the rocky floor with \\the [C.name]."))\n\t\t\tplaysound(src,\'sound/effects/pickaxe.ogg\',100,1)\n\t\t\tvar/timera = resource_power_delay(H, work_delay(H, 320, WORK_MINE, C), 6)\n\t\t\tif (do_after(user, timera))\n\t\t\t\tmining_proc(H, 0, C)\n\t\t\t\ttool_apply_work_wear(C, 1, H)\n\t\t\t\tresource_work_finished(H) // weighted_stamina.dm\n\t\t\t\tsrc.mining_in_progress = FALSE // Reset the variable to FALSE after finishing the breaking process.\n\t\t\telse\n\t\t\t\tsrc.mining_in_progress = FALSE // In case we abort mid-way.\n\t\t\treturn ..(C, user)'),
            ('/turf/proc/start_pickaxe_mining(mob/living/human/H, obj/item/P, from_bump = FALSE)\n\tif (!istype(H) || !istype(src, /turf/floor/dirt/underground) || !is_mineable || (mining_in_progress && !pickaxe_mining_owner) || (pickaxe_mining_owner && !pickaxe_mining_owner.coop_can_join(H)) || H.pickaxe_mining_action || !H.may_do_after || !H.pickaxe_mining_ready() || !H.canClick())\n\t\treturn FALSE\n\tif (!istype(P, /obj/item/weapon/material/pickaxe) || P.loc != H || (H.l_hand != P && H.r_hand != P) || z != H.z || get_dist(H, src) > 1 || !Adjacent(H))\n\t\treturn FALSE\n\tif (!isnum(P:usespeed) || P:usespeed <= 0 || H.getStatCoeff("strength") <= 0)\n\t\treturn FALSE\n\tvar/datum/pickaxe_mining_action/M = new\n\tM.actor = H\n\tM.wall = src\n\tM.tool = P\n\tM.origin = H.loc\n\tM.sx = H.step_x\n\tM.sy = H.step_y\n\tM.active_tool = H.get_active_hand() == P\n\tH.pickaxe_mining_action = M\n\tif (pickaxe_mining_owner)\n\t\tpickaxe_mining_owner.coop_add_worker(M)\n\telse\n\t\tM.coop_lead = M\n\t\tM.coop_crew = list(M)\n\t\tM.coop_last_tick = world.time\n\t\tpickaxe_mining_owner = M\n\t\tmining_in_progress = TRUE\n\tif (from_bump)\n\t\tH.next_click = world.time + 1\n\t\tspawn(0)\n\t\t\tM.perform()\n\telse\n\t\tM.perform()\n\treturn TRUE\n\n/datum/pickaxe_mining_action\n\tshould_save = FALSE\n\tvar/mob/living/human/actor\n\tvar/turf/floor/dirt/underground/wall\n\tvar/obj/item/tool\n\tvar/atom/origin\n\tvar/sx\n\tvar/sy\n\tvar/active_tool\n\tvar/claimed = FALSE\n\tvar/committed = FALSE\n\tvar/wait_started = FALSE\n\tvar/wait_workload = 0\n\tvar/wait_repeat_lock = FALSE\n\tvar/datum/progressbar/progressbar\n\tvar/datum/resource_work_animation/work_animation\n\tvar/datum/pickaxe_mining_action/coop_lead\n\tvar/list/coop_crew\n\tvar/coop_rate = 0\n\tvar/coop_started_at = 0\n\tvar/coop_contributed = 0\n\tvar/coop_progress = 0\n\tvar/coop_last_tick = 0\n\tvar/coop_finished = FALSE\n\tvar/datum/pickaxe_mining_action/coop_finisher\n\tvar/coop_had_helpers = FALSE\n\tvar/obj/item/coop_best_tool // holder\n\n/// Returns the target atom this mining action works on.\n/datum/pickaxe_mining_action/proc/coop_work_target()\n\treturn wall\n\n/// Overridden in cooperative_mining.dm to synchronize overhead and MFD progress bars.\n/datum/pickaxe_mining_action/proc/sync_coop_progressbar(progress, start_time)\n\treturn\n\n/// Overridden in cooperative_mining.dm when candidate_tool upgrades the finishing pickaxe tier.\n/datum/pickaxe_mining_action/proc/coop_pickaxe_upgrades(obj/item/candidate_tool, obj/item/current_tool)\n\treturn FALSE\n\n/// Overridden in cooperative_mining.dm to credit assisting miners on shared completion.\n/datum/pickaxe_mining_action/proc/coop_on_assisted_finish(mob/living/human/finisher, target_label = "the rock")\n\treturn\n\n/// Returns TRUE when H is not already mining this wall and the wall has not committed.\n/datum/pickaxe_mining_action/proc/coop_can_join(mob/living/human/H)\n\tif (!H || committed || coop_finished || actor == H)\n\t\treturn FALSE\n\tif (islist(coop_crew))\n\t\tfor (var/datum/pickaxe_mining_action/W in coop_crew)\n\t\t\tif (W && W.actor == H)\n\t\t\t\treturn FALSE\n\treturn TRUE\n\n/// Attaches helper worker W to this lead mining action so their work rates combine.\n/datum/pickaxe_mining_action/proc/coop_add_worker(datum/pickaxe_mining_action/W)\n\tif (!W)\n\t\treturn\n\tcoop_step()\n\tif (!islist(coop_crew))\n\t\tcoop_crew = list(src)\n\tW.coop_lead = src\n\tW.coop_had_helpers = TRUE\n\tcoop_had_helpers = TRUE\n\tcoop_crew += W\n\n/// Records this miner\'s solo duration as per-tick work rate 1 / duration.\n/datum/pickaxe_mining_action/proc/coop_begin_wait(duration)\n\tcoop_started_at = world.time\n\tcoop_rate = (isnum(duration) && duration > 0) ? (1 / duration) : 1\n\tif (coop_lead && !coop_lead.coop_last_tick)\n\t\tcoop_lead.coop_last_tick = world.time\n\n/// Integrates shared mining progress across all valid miners on this target up to world.time.\n/datum/pickaxe_mining_action/proc/coop_step(datum/pickaxe_mining_action/caller = null)\n\tif (committed || coop_finished)\n\t\treturn\n\tif (!coop_last_tick)\n\t\tcoop_last_tick = world.time\n\tif (world.time <= coop_last_tick)\n\t\treturn\n\tvar/dt = world.time - coop_last_tick\n\tcoop_last_tick = world.time\n\tvar/total_rate = 0\n\tif (islist(coop_crew))\n\t\tfor (var/datum/pickaxe_mining_action/W in coop_crew)\n\t\t\tif (W && W.wait_started && W.coop_rate > 0 && W.physical_valid(W.actor, W.coop_work_target()))\n\t\t\t\ttotal_rate += W.coop_rate\n\t\t\t\tW.coop_contributed += dt * W.coop_rate\n\tif (total_rate <= 0)\n\t\treturn\n\tcoop_progress = min(1, coop_progress + dt * total_rate)\n\t// Only a miner whose own wait is running may finish. A step taken as someone\n\t// joins or leaves waits for the next miner to wake, so nobody is dropped first.\n\tif (coop_progress >= 0.999999 && caller)\n\t\tcoop_progress = 1\n\t\tcoop_finished = TRUE\n\t\tcoop_finisher = caller\n\n/// Marks this worker as the finisher when a solo or unassisted do_after ran to its full duration.\n/datum/pickaxe_mining_action/proc/coop_note_natural_finish()\n\tif (coop_lead && !coop_lead.committed && !coop_lead.coop_finished)\n\t\tcoop_lead.coop_progress = 1\n\t\tcoop_lead.coop_finished = TRUE\n\t\tcoop_lead.coop_finisher = src\n\n/// Returns TRUE when shared cooperative progress reached 100% and elected this worker to commit.\n/datum/pickaxe_mining_action/proc/coop_won()\n\treturn coop_lead && !coop_lead.committed && coop_lead.coop_finished && coop_lead.coop_finisher == src\n\n/// Drops crew members who stopped working since their last check. Call before committing, while physical_valid() still applies.\n/datum/pickaxe_mining_action/proc/coop_seal_crew()\n\tvar/datum/pickaxe_mining_action/lead = coop_lead\n\tif (!lead || !islist(lead.coop_crew))\n\t\treturn\n\tfor (var/datum/pickaxe_mining_action/W in lead.coop_crew.Copy())\n\t\tif (W != src && (!W.wait_started || W.coop_contributed <= 0 || !W.physical_valid(W.actor, W.coop_work_target())))\n\t\t\tlead.coop_crew -= W\n\n/// Credits assisting miners, records any higher-tier pickaxe in the crew, and seals the session on commit.\n/datum/pickaxe_mining_action/proc/coop_commit_crew()\n\tvar/datum/pickaxe_mining_action/lead = coop_lead\n\tif (!lead)\n\t\treturn\n\tlead.coop_finished = TRUE\n\tif (islist(lead.coop_crew))\n\t\tfor (var/datum/pickaxe_mining_action/W in lead.coop_crew)\n\t\t\tif (!W || W == src)\n\t\t\t\tcontinue\n\t\t\tif (W.actor && W.tool && W.tool.loc == W.actor && !W.committed)\n\t\t\t\tif (coop_pickaxe_upgrades(W.tool, coop_best_tool || tool))\n\t\t\t\t\tcoop_best_tool = W.tool\n\t\t\t\tW.coop_on_assisted_finish(actor, "the rock")\n\t\t\tW.committed = TRUE\n\tlead.committed = TRUE\n\tif (wall && wall.pickaxe_mining_owner == lead)\n\t\twall.pickaxe_mining_owner = null\n\t\twall.mining_in_progress = FALSE\n\n/// Returns TRUE when this miner still satisfies physical position, hand, tool and target requirements.\n/datum/pickaxe_mining_action/proc/physical_valid(mob/user, atom/target)\n\treturn actor && user == actor && target == wall && wall && istype(wall, /turf/floor/dirt/underground) && locate(wall.x, wall.y, wall.z) == wall && wall.is_mineable && coop_lead && !coop_lead.committed && wall.pickaxe_mining_owner == coop_lead && islist(coop_lead.coop_crew) && (src in coop_lead.coop_crew) && wall.mining_in_progress && actor.pickaxe_mining_action == src && actor.pickaxe_mining_ready() && actor.loc == origin && actor.step_x == sx && actor.step_y == sy && tool && !tool.gcDestroyed && !tool.gc_destroyed && tool.loc == actor && (actor.l_hand == tool || actor.r_hand == tool) && (!active_tool || actor.get_active_hand() == tool) && wall.Adjacent(actor) && !committed\n\n/datum/pickaxe_mining_action/proc/valid(mob/user, atom/target)\n\tif (!physical_valid(user, target))\n\t\treturn FALSE\n\tvar/datum/pickaxe_mining_action/lead = coop_lead\n\tif (wait_started)\n\t\tlead.coop_step(src)\n\t\tif (lead.coop_finished)\n\t\t\treturn !lead.coop_had_helpers\n\t\tif (lead.coop_had_helpers)\n\t\t\tsync_coop_progressbar(lead.coop_progress, coop_started_at)\n\t\treturn TRUE\n\tif (lead.coop_finished)\n\t\treturn lead.coop_finisher == src\n\treturn TRUE\n\n/datum/pickaxe_mining_action/proc/claim(mob/user, atom/target)\n\tif (claimed || !valid(user, target))\n\t\treturn FALSE\n\tclaimed = TRUE\n\treturn TRUE\n\n/datum/pickaxe_mining_action/proc/release()\n\tif (work_animation)\n\t\twork_animation.stop()\n\t\twork_animation = null\n\tif (progressbar)\n\t\tqdel(progressbar)\n\t\tprogressbar = null\n\tif (wait_started && actor && actor.pickaxe_mining_action == src)\n\t\twait_started = FALSE\n\t\tif (wait_repeat_lock)\n\t\t\twait_repeat_lock = FALSE\n\t\t\tactor.may_do_after = TRUE\n\t\tactor.survival_action_finished(wait_workload)\n\t\twait_workload = 0\n\tif (actor && actor.pickaxe_mining_action == src)\n\t\tactor.pickaxe_mining_action = null\n\tvar/datum/pickaxe_mining_action/lead = coop_lead\n\tif (lead && !committed && !lead.committed)\n\t\tlead.coop_step()\n\t\tif (islist(lead.coop_crew))\n\t\t\tlead.coop_crew -= src\n\t\tif (lead == src)\n\t\t\tvar/datum/pickaxe_mining_action/next_lead = null\n\t\t\tif (islist(coop_crew))\n\t\t\t\tfor (var/datum/pickaxe_mining_action/W in coop_crew)\n\t\t\t\t\tif (W && W != src && W.actor && !W.committed)\n\t\t\t\t\t\tnext_lead = W\n\t\t\t\t\t\tbreak\n\t\t\tif (next_lead)\n\t\t\t\tnext_lead.coop_crew = coop_crew\n\t\t\t\tnext_lead.coop_progress = (coop_finisher == src) ? min(coop_progress, 0.999) : coop_progress\n\t\t\t\tnext_lead.coop_last_tick = coop_last_tick\n\t\t\t\tnext_lead.coop_finished = (coop_finisher == src) ? FALSE : coop_finished\n\t\t\t\tnext_lead.coop_finisher = (coop_finisher == src) ? null : coop_finisher\n\t\t\t\tnext_lead.coop_had_helpers = TRUE\n\t\t\t\tfor (var/datum/pickaxe_mining_action/member in next_lead.coop_crew)\n\t\t\t\t\tif (member)\n\t\t\t\t\t\tmember.coop_lead = next_lead\n\t\t\t\tif (wall && wall.pickaxe_mining_owner == src)\n\t\t\t\t\twall.pickaxe_mining_owner = next_lead\n\t\t\telse if (wall && wall.pickaxe_mining_owner == src)\n\t\t\t\twall.pickaxe_mining_owner = null\n\t\t\t\twall.mining_in_progress = FALSE\n\t\telse if (lead.coop_finisher == src)\n\t\t\tlead.coop_finished = FALSE\n\t\t\tlead.coop_finisher = null\n\t\t\tlead.coop_progress = min(lead.coop_progress, 0.999)\n\telse if (wall && wall.pickaxe_mining_owner == src)\n\t\twall.pickaxe_mining_owner = null\n\t\twall.mining_in_progress = FALSE\n\tactor = null\n\twall = null\n\ttool = null\n\torigin = null\n\tcoop_lead = null\n\tcoop_crew = null\n\tcoop_finisher = null\n\tcoop_best_tool = null\n\n/datum/pickaxe_mining_action/proc/perform()\n\ttry\n\t\tif (valid(actor, wall))\n\t\t\tif (coop_lead && coop_lead != src)\n\t\t\t\tactor.visible_message("<span class = \'notice\'>[actor] joins in to break the rock with \\the [tool.name].</span>", "<span class = \'notice\'>You join in to break the rock faster with \\the [tool.name].</span>")\n\t\t\telse\n\t\t\t\tactor.visible_message("<span class = \'notice\'>[actor] starts to break the rock with \\the [tool.name].</span>", "<span class = \'notice\'>You start to break the rock with \\the [tool.name].</span>")\n\t\t\tplaysound(wall, \'sound/effects/pickaxe.ogg\', 100, 1)\n\t\t\tvar/duration = actor.hair_dusty_work_delay(work_delay(actor, 120, WORK_MINE, tool))\n\t\t\tduration = resource_power_delay(actor, duration, 6)\n\t\t\tcoop_begin_wait(duration)\n\t\t\twork_animation = actor.prepare_resource_work_animation(tool, wall, duration)\n\t\t\tvar/completed = do_after(actor, duration, wall, needhand = FALSE, mining_context = src)\n\t\t\tif (work_animation)\n\t\t\t\twork_animation.stop()\n\t\t\t\twork_animation = null\n\t\t\tif (completed)\n\t\t\t\tcoop_note_natural_finish()\n\t\t\telse if (coop_won())\n\t\t\t\tcompleted = TRUE\n\t\t\tif (completed && valid(actor, wall))\n\t\t\t\tcoop_seal_crew()\n\t\t\t\tcommitted = TRUE // Before mining_proc/collapse yields or replaces turf.\n\t\t\t\tcoop_commit_crew()\n\t\t\t\ttool_apply_work_wear(tool, 1, actor)\n\t\t\t\tresource_work_finished(actor) // weighted_stamina.dm\n\t\t\t\tif (coop_best_tool)\n\t\t\t\t\ttool = coop_best_tool\n\t\t\t\twall.collapse_check()\n\t\t\t\tif (wall && locate(wall.x, wall.y, wall.z) == wall)\n\t\t\t\t\tif (istype(wall, /turf/floor/dirt/underground/empty))\n\t\t\t\t\t\tvar/turf/floor/dirt/underground/empty/E = wall\n\t\t\t\t\t\tE.mining_clear_debris()\n\t\t\t\t\telse\n\t\t\t\t\t\twall.mining_proc(actor, 0, tool)\n\tcatch (var/exception/mining_error)\n\t\trelease()\n\t\tthrow mining_error\n\trelease()',
             '/turf/proc/start_pickaxe_mining(mob/living/human/H, obj/item/P, from_bump = FALSE)\n\tif (!istype(H) || !istype(src, /turf/floor/dirt/underground) || !is_mineable || mining_in_progress || pickaxe_mining_owner || H.pickaxe_mining_action || !H.may_do_after || !H.pickaxe_mining_ready() || !H.canClick())\n\t\treturn FALSE\n\tif (!istype(P, /obj/item/weapon/material/pickaxe) || P.loc != H || (H.l_hand != P && H.r_hand != P) || z != H.z || get_dist(H, src) > 1 || !Adjacent(H))\n\t\treturn FALSE\n\tif (!isnum(P:usespeed) || P:usespeed <= 0 || H.getStatCoeff("strength") <= 0)\n\t\treturn FALSE\n\tvar/datum/pickaxe_mining_action/M = new\n\tM.actor = H\n\tM.wall = src\n\tM.tool = P\n\tM.origin = H.loc\n\tM.sx = H.step_x\n\tM.sy = H.step_y\n\tM.active_tool = H.get_active_hand() == P\n\tH.pickaxe_mining_action = M\n\tpickaxe_mining_owner = M\n\tmining_in_progress = TRUE\n\tif (from_bump)\n\t\tH.next_click = world.time + 1\n\t\tspawn(0)\n\t\t\tM.perform()\n\telse\n\t\tM.perform()\n\treturn TRUE\n\n/datum/pickaxe_mining_action\n\tshould_save = FALSE\n\tvar/mob/living/human/actor\n\tvar/turf/floor/dirt/underground/wall\n\tvar/obj/item/tool\n\tvar/atom/origin\n\tvar/sx\n\tvar/sy\n\tvar/active_tool\n\tvar/claimed = FALSE\n\tvar/committed = FALSE\n\tvar/wait_started = FALSE\n\tvar/wait_workload = 0\n\tvar/wait_repeat_lock = FALSE\n\tvar/datum/progressbar/progressbar\n\tvar/datum/resource_work_animation/work_animation\n\n/datum/pickaxe_mining_action/proc/valid(mob/user, atom/target)\n\treturn actor && user == actor && target == wall && wall && istype(wall, /turf/floor/dirt/underground) && locate(wall.x, wall.y, wall.z) == wall && wall.is_mineable && wall.pickaxe_mining_owner == src && wall.mining_in_progress && actor.pickaxe_mining_action == src && actor.pickaxe_mining_ready() && actor.loc == origin && actor.step_x == sx && actor.step_y == sy && tool && !tool.gcDestroyed && !tool.gc_destroyed && tool.loc == actor && (actor.l_hand == tool || actor.r_hand == tool) && (!active_tool || actor.get_active_hand() == tool) && wall.Adjacent(actor) && !committed\n\n/datum/pickaxe_mining_action/proc/claim(mob/user, atom/target)\n\tif (claimed || !valid(user, target))\n\t\treturn FALSE\n\tclaimed = TRUE\n\treturn TRUE\n\n/datum/pickaxe_mining_action/proc/release()\n\tif (work_animation)\n\t\twork_animation.stop()\n\t\twork_animation = null\n\tif (progressbar)\n\t\tqdel(progressbar)\n\t\tprogressbar = null\n\tif (wait_started && actor && actor.pickaxe_mining_action == src)\n\t\twait_started = FALSE\n\t\tif (wait_repeat_lock)\n\t\t\twait_repeat_lock = FALSE\n\t\t\tactor.may_do_after = TRUE\n\t\tactor.survival_action_finished(wait_workload)\n\t\twait_workload = 0\n\tif (actor && actor.pickaxe_mining_action == src)\n\t\tactor.pickaxe_mining_action = null\n\tif (wall && wall.pickaxe_mining_owner == src)\n\t\twall.pickaxe_mining_owner = null\n\t\twall.mining_in_progress = FALSE\n\tactor = null\n\twall = null\n\ttool = null\n\torigin = null\n\n/datum/pickaxe_mining_action/proc/perform()\n\ttry\n\t\tif (valid(actor, wall))\n\t\t\tactor.visible_message("<span class = \'notice\'>[actor] starts to break the rock with \\the [tool.name].</span>", "<span class = \'notice\'>You start to break the rock with \\the [tool.name].</span>")\n\t\t\tplaysound(wall, \'sound/effects/pickaxe.ogg\', 100, 1)\n\t\t\tvar/duration = actor.hair_dusty_work_delay(work_delay(actor, 120, WORK_MINE, tool))\n\t\t\tduration = resource_power_delay(actor, duration, 6)\n\t\t\twork_animation = actor.prepare_resource_work_animation(tool, wall, duration)\n\t\t\tvar/completed = do_after(actor, duration, wall, needhand = FALSE, mining_context = src)\n\t\t\tif (work_animation)\n\t\t\t\twork_animation.stop()\n\t\t\t\twork_animation = null\n\t\t\tif (completed && valid(actor, wall))\n\t\t\t\tcommitted = TRUE // Before mining_proc/collapse yields or replaces turf.\n\t\t\t\ttool_apply_work_wear(tool, 1, actor)\n\t\t\t\tresource_work_finished(actor) // weighted_stamina.dm\n\t\t\t\twall.collapse_check()\n\t\t\t\tif (wall && locate(wall.x, wall.y, wall.z) == wall)\n\t\t\t\t\tif (istype(wall, /turf/floor/dirt/underground/empty))\n\t\t\t\t\t\tvar/turf/floor/dirt/underground/empty/E = wall\n\t\t\t\t\t\tE.mining_clear_debris()\n\t\t\t\t\telse\n\t\t\t\t\t\twall.mining_proc(actor, 0, tool)\n\tcatch (var/exception/mining_error)\n\t\trelease()\n\t\tthrow mining_error\n\trelease()'),
            # A treasure map in shovelled or ploughed earth (tests/buried_sites).
            ('(earthworking_tools.dm)\n\t\t\t\t\t\t\truin_map_found_in_earth(T, H) // ruin_maps.dm\n', '(earthworking_tools.dm)\n'),
            ('\t\t\t\t\t\t\truin_map_found_in_earth(user.loc, H) // ruin_maps.dm\n', ''),
            ('\t\t\t\t\t\tnew /obj/item/weapon/barrier(T)\n\t\t\t\t\t\truin_map_found_in_earth(T, H) // ruin_maps.dm\n', '\t\t\t\t\t\tnew /obj/item/weapon/barrier(T)\n'),
            # Retired cave levels (d8d9d33): the ore roll reads the level above
            # over the compiled ground, and the ant tunnel digs to the column's
            # next level rather than to z +/- 1 (multiz_level_below/above).
            ('\tvar/area/area_above = null\n\tif (underground_added(z))\n\t\tarea_above = get_area(locate(x, y, underground_surface_z()))\n\telse if (z == 1 && building_base_maxz() >= 2)\n',
             '\tvar/area/area_above = null\n\tvar/dug_z = dug_underground_z()\n\tif (underground_added(z))\n\t\tarea_above = get_area(locate(x, y, underground_surface_z()))\n\telse if (z==1 && world.maxz>=2 && !dug_z)\n'),
            ('\t\tvar/below_z = multiz_level_below(user.z)\n\t\tif (!below_z)\n\t\t\tvar/above_z = multiz_level_above(user.z)\n\t\t\tif (!above_z)\n\t\t\t\tto_chat(user, SPAN_NOTICE("You can\'t dig a tunnel here, there is no level to dig to."))\n\t\t\t\treturn\n\t\t\tvar/turf/TB = locate(user.x,user.y,above_z)\n',
             '\t\tif (user.z == 1)\n\t\t\tvar/turf/TB = locate(user.x,user.y,user.z+1)\n'),
            ('\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunneltop/pit(TB)\n',
             '\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunneltop/pit(locate(user.x, user.y, user.z+1))\n'),
            ('\t\telse\n\t\t\tif (turf_is_above_ground(get_turf(user)))\n',
             '\t\telse\n\t\t\tif (user.z <= 1)\n\t\t\t\tto_chat(user, "<span class=\'notice\'>You can\'t dig a tunnel here, the bedrock is right below.</span>")\n\t\t\t\treturn\n\t\t\tif (turf_is_above_ground(get_turf(user)))\n'),
            ('\t\t\t\tvar/turf/below = locate(user.x, user.y, below_z)\n',
             '\t\t\t\tvar/turf/below = locate(user.x, user.y, user.z-1)\n'),
            ('\t\t\t\tvar/turf/BL = get_turf(locate(user.x, user.y, below_z))\n',
             '\t\t\t\tvar/turf/BL = get_turf(locate(user.x, user.y, user.z-1))\n'),
            # Power effort adjusts only the existing timed pickaxe actions.
            ('resource_power_delay(H, work_delay(H, 320, WORK_MINE, C), 6)',
             'work_delay(H, 320, WORK_MINE, C)'),
            ('\n\t\t\tduration = resource_power_delay(actor, duration, 6)', ''),
            # A well-fed worker gets some stamina back for finished mining (diet/diet.dm).
            ('\t\t\t\tresource_work_finished(H) // weighted_stamina.dm\n', ''),
            ('\t\t\t\tresource_work_finished(actor) // weighted_stamina.dm\n', ''),
            # Hands cannot bypass the hard quarry wall's tool gate.
            ('if (H.ant && H.a_intent == I_GRAB && !quarry_hardness())',
             'if (H.ant && H.a_intent == I_GRAB)'),
            ('\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunneltop/pit(locate(user.x, user.y, user.z+1))\n',
             '\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunneltop(locate(user.x, user.y, user.z+1))\n\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunnelbottom(user.loc)\n'),
            ('\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunneltop/pit(user.loc)\n',
             '\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunneltop(user.loc)\n\t\t\t\tnew/obj/structure/multiz/ladder/ww2/tunnelbottom(locate(user.x, user.y, user.z-1))\n'),
            # Bump mining consumes the held movement key once mining starts
            # (tests/bump_mining).
            ('\tif (!T.start_pickaxe_mining(src, P, TRUE))\n\t\treturn FALSE\n\thalt_held_movement_toward(T)\n\treturn TRUE\n',
             '\treturn T.start_pickaxe_mining(src, P, TRUE)\n'),
            # A province's rich seam takes a pickaxe first (tests/provinces).
            ('\tif (province_rich_attackby(src, C, user)) // province_rich.dm\n\t\treturn TRUE\n', ''),
        ):
            source = replace_reviewed_once(source, current, previous)
        # Ground assay (extraction kit): two sites share the assay text; invert in order.
        assay_new = ('\t\tif (istype(H))\n\t\t\tuser.visible_message(SPAN_NOTICE("[user] assays \\the [src] with \\the [C.name]."), SPAN_NOTICE("You assay \\the [src] with \\the [C.name]."))\n\t\t\tif (do_after(user, 40, src))\n')
        kit_head = ('\t\tvar/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = C\n\t\tif (ET.reagents.total_volume > 0)\n\t\t\tto_chat(H, SPAN_NOTICE("Empty \\the [ET] first."))\n\t\t\treturn\n')
        assay_old = (
            '\t\t\tuser.visible_message(SPAN_NOTICE("[user] carefully examines \\the [src] with \\the [C.name]..."), SPAN_NOTICE("You start to carefully examine \\the [src] with \\the [C.name]."))\n\t\t\tplaysound(src,\'sound/effects/pickaxe.ogg\',100,1)\n\t\t\tvar/timera = 110/(H.getStatCoeff("dexterity"))\n\t\t\tif (do_after(user, timera))\n',
            '\t\t\tuser.visible_message(SPAN_NOTICE("[user] starts to carefully examine \\the [src] with \\the [C.name]..."), SPAN_NOTICE("You start to carefully examine \\the [src] with \\the [C.name]."))\n\t\t\tplaysound(src,\'sound/effects/pickaxe.ogg\',100,1)\n\t\t\tvar/timera = 110/(H.getStatCoeff("dexterity"))\n\t\t\tif (do_after(user, timera))\n')
        assay_body = '\t\t\tuser.visible_message(SPAN_NOTICE("[user] assays \\the [src] with \\the [C.name]."), SPAN_NOTICE("You assay \\the [src] with \\the [C.name]."))\n\t\t\tif (do_after(user, 40, src))\n'
        if source.count(assay_body) != 2:
            raise AssertionError('reviewed projection edit missing or ambiguous: ground assay')
        for old_body in assay_old:
            source = source.replace('\t\tvar/mob/living/human/H = user\n\t\tif (istype(H))\n' + assay_body, '\t\tvar/mob/living/human/H = user\n' + kit_head + '\t\tif (istype(H))\n' + old_body, 1)
        source = replace_reviewed_once(source, '\t\t\t\tmining_proc(H, 0, C)\n', '\t\t\t\tmining_proc(H)\n')
        source = replace_reviewed_once(source, 'wall.mining_proc(actor, 0, tool)', 'wall.mining_proc(actor)')
        # Ground assay is diagnostic only; invert the exact reviewed body back to the random element roll.
        assay_current = (
            '\t// Ground assay is purely diagnostic; purifying elements consumes mined ore, ash, brine or feedstock items.\n'
            '\tvar/list/home = continent_home()\n'
            '\tvar/area/A = get_area(src)\n'
            '\tvar/climate_text = (A && A.climate) ? A.climate : "rocky"\n'
            '\tif (islist(home) && home.len)\n'
            '\t\tto_chat(H, SPAN_NOTICE("Assay of this [climate_text] ground shows traces of [english_list(home)]. Purify mined ore, ash, brine or feedstock lumps with \\the [E]."))\n'
            '\telse\n'
            '\t\tto_chat(H, SPAN_NOTICE("Assay of this [climate_text] ground shows mixed rock dust. Purify mined ore, ash, brine or feedstock lumps with \\the [E]."))\n')
        assay_previous = (
            '\tvar/list/elements = list("hydrogen","oxygen","helium", "lithium", "nitrogen", "fluorine", "sodium", "magnesium", "aluminum", "silicon", "phosphorus", "chlorine", "potassium", "calcium", "arsenic", "iodine", "tungsten", "radium", "thorium", "bromine")\n'
            '\tvar/list/elements1 = list("nitrogen", "phosphorus", "chlorine", "potassium", "iodine")\n'
            '\tvar/list/elements2 = list("lithium", "fluorine", "magnesium", "aluminum", "calcium", "arsenic", "tungsten", "bromine")\n'
            '\n'
            '\tvar/randreg = pick(elements)\n'
            '\tif (prob(70))\n'
            '\t\trandreg = pick(elements1)\n'
            '\telse\n'
            '\t\trandreg = pick(elements2)\n'
            '\tif (E.reagents.total_volume <= 0)\n'
            '\t\tE.reagents.add_reagent(randreg,5)\n'
            '\t\tE.update_icon()\n')
        source = replace_reviewed_once(source, assay_current, assay_previous)
        # Mining balance is a separately checked production change. Invert only
        # this exact body so the original crafting reference remains frozen.
        # Includes the independent flint nodule roll (tests/flint_mining), the
        # gem pocket roll (tests/gemstones), the obsidian roll (tests/obsidian),
        # a land across the sea's lode roll (tests/naval_carrier/voyage_probe.dm),
        # the bauxite roll (tests/aluminium), the cinnabar roll (tests/mercury)
        # the lode ore roll (tests/lode), the nickel and cobalt roll
        # (tests/steelmaking), the feedstock ore roll (tests/chemical_feedstocks), one rubble batch for every ore find
        # (tests/mining_yields), each continent's ore rates (tests/provinces) and
        # an ore vein counted as Natural Science field work (tests/late_research),
        # deeper underground levels reading the surface area (tests/building_levels --cave)
        # zero-chance guards on fuel ore rolls, the finite blast quarry ore split and
        # the firedamp and blackdamp roll (tests/mine_damp) and the buried ruin map
        # found in plain stone (tests/ruin_maps), stone drops as the one stone block,
        # the barren-world bedrock ore roll (tests/landing_party) and sandstone in
        # place of stone in the desert (tests/mining_yields).
        mining_start = source.index('/turf/proc/mining_proc(')
        mining_end = source.index('/turf/floor/dirt/underground/attack_hand(', mining_start)
        mining = source[mining_start:mining_end]
        if hashlib.sha256(mining.encode()).hexdigest() != '98de45c1214644074bd096ec887a72841aa9e872e6865752b95ede71437441ee':
            raise AssertionError('unreviewed mining yield projection drift')
        previous = read('tests/human_subtile/fixtures/mining_before_multi_drop.dm.txt').rstrip('\n') + '\n' * 2
        source = source[:mining_start] + previous + source[mining_end:]
        # #3451: admission before announcements/effects. #3458: one owned work
        # image around the same wait, with release cleanup and unchanged reward.
        wait = 'do_after(actor, 240 / actor.getStatCoeff("strength") / tool:usespeed, wall, needhand = FALSE, mining_context = src)'
        edits = (
            # Frozen water (tests/water_turfs): project the reviewed action guards
            # out for the original crafting comparison; leave the frozen hashes intact.
            ("\n"
             "\tif (istype(src, /turf/floor/beach/water))\n"
             "\t\tvar/turf/floor/beach/water/WT = src\n"
             "\t\tvar/source_x = x\n"
             "\t\tvar/source_y = y\n"
             "\t\tvar/source_z = z\n"
             "\t\tif (istype(C, /obj/item/weapon/reagent_containers/glass) || istype(C, /obj/item/weapon/reagent_containers/food/drinks))\n"
             "\t\t\tvar/obj/item/weapon/reagent_containers/RG = C\n"
             "\t\t\tif (istype(RG) && RG.is_open_container() && !(istype(RG,/obj/item/weapon/reagent_containers/glass/fire_extinguisher)))\n"
             "\t\t\t\tif (!is_liquid_water(WT))\n"
             "\t\t\t\t\tto_chat(user, SPAN_WARNING(\"The water is frozen. Break the ice first.\"))\n"
             "\t\t\t\t\treturn TRUE\n"
             "\t\t\t\tif (do_after(user, 15, src, check_for_repeats = FALSE))\n"
             "\t\t\t\t\tvar/turf/current = locate(source_x, source_y, source_z)\n"
             "\t\t\t\t\tif (current != WT || !is_liquid_water(current) || QDELETED(RG) || !RG.reagents || !RG.is_open_container())\n"
             "\t\t\t\t\t\treturn TRUE\n"
             "\t\t\t\t\tvar/sumex = 0\n"
             "\t\t\t\t\tvar/germs = WT.water_germ_level()\n"
             "\t\t\t\t\tif (germs > 0)\n",
             "\n"
             "\tif (istype(src, /turf/floor/beach/water))\n"
             "\t\tvar/turf/floor/beach/water/WT = src\n"
             "\t\tif (istype(C, /obj/item/weapon/reagent_containers/glass) || istype(C, /obj/item/weapon/reagent_containers/food/drinks))\n"
             "\t\t\tvar/obj/item/weapon/reagent_containers/RG = C\n"
             "\t\t\tif (istype(RG) && RG.is_open_container() && !(istype(RG,/obj/item/weapon/reagent_containers/glass/fire_extinguisher)))\n"
             "\t\t\t\tif (do_after(user, 15, src, check_for_repeats = FALSE))\n"
             "\t\t\t\t\tvar/sumex = 0\n"
             "\t\t\t\t\tvar/germs = WT.water_germ_level()\n"
             "\t\t\t\t\tif (germs > 0)\n"),
            ("\t\t\t\t\t\tdrawer.arcane_drew_water(RG)\n"
             "\t\t\t\treturn\n"
             "\t\tif (istype(C, /obj/item/clothing) && !busy)\n"
             "\t\t\tif (!is_liquid_water(WT))\n"
             "\t\t\t\tto_chat(user, SPAN_WARNING(\"The water is frozen. Break the ice first.\"))\n"
             "\t\t\t\treturn TRUE\n"
             "\t\t\tvar/obj/item/clothing/CL = C\n"
             "\t\t\tto_chat(usr, SPAN_NOTICE(\"You start washing \\the [C].\"))\n"
             "\t\t\tvar/turf/location = user.loc\n"
             "\n"
             "\t\t\tbusy = TRUE\n"
             "\t\t\tsleep(40)\n"
             "\t\t\tif (QDELETED(src))\n"
             "\t\t\t\treturn\n"
             "\t\t\tbusy = FALSE\n"
             "\t\t\tvar/turf/current = locate(source_x, source_y, source_z)\n"
             "\t\t\tif (current != WT || !is_liquid_water(current))\n"
             "\t\t\t\treturn\n"
             "\n"
             "\t\t\tif (user.loc != location) return\t\t\t\t//User has moved\n"
             "\t\t\tif (!C) return \t\t\t\t\t\t\t\t//Item's been destroyed while washing\n",
             "\t\t\t\t\t\tdrawer.arcane_drew_water(RG)\n"
             "\t\t\t\treturn\n"
             "\t\tif (istype(C, /obj/item/clothing) && !busy)\n"
             "\t\t\tvar/obj/item/clothing/CL = C\n"
             "\t\t\tto_chat(usr, SPAN_NOTICE(\"You start washing \\the [C].\"))\n"
             "\t\t\tvar/turf/location = user.loc\n"
             "\n"
             "\t\t\tbusy = TRUE\n"
             "\t\t\tsleep(40)\n"
             "\t\t\tbusy = FALSE\n"
             "\n"
             "\t\t\tif (user.loc != location) return\t\t\t\t//User has moved\n"
             "\t\t\tif (!C) return \t\t\t\t\t\t\t\t//Item's been destroyed while washing\n"),
            ("\tif (!ishuman(H))\n"
             "\t\treturn\n"
             "\tif (H.a_intent == I_GRAB)\n"
             "\t\tif (!is_liquid_water(src))\n"
             "\t\t\tto_chat(H, SPAN_WARNING(\"The water is frozen. Break the ice first.\"))\n"
             "\t\t\treturn\n"
             "\t\tif (salty)\n"
             "\t\t\tto_chat(H, SPAN_WARNING(\"It's probably not a good idea to drink saltwater.\"))\n"
             "\t\t\treturn\n"
             "\t\tto_chat(H, SPAN_NOTICE(\"You start drinking some water from the ground...\"))\n"
             "\t\tvar/source_x = x\n"
             "\t\tvar/source_y = y\n"
             "\t\tvar/source_z = z\n"
             "\t\tvar/kneel = H.body_motion_kneel(src, 50, BODY_MOTION_FULL)\n"
             "\t\tvar/drank = do_after(H,50,src)\n"
             "\t\tif (kneel)\n"
             "\t\t\tH.body_motion_stop(kneel, 3)\n"
             "\t\tvar/turf/current = locate(source_x, source_y, source_z)\n"
             "\t\tif (!drank || current != src || !is_liquid_water(current))\n"
             "\t\t\treturn\n"
             "\t\tvar/watertype = \"water\"\n"
             "\t\tif (radiation > 0)\n",
             "\tif (!ishuman(H))\n"
             "\t\treturn\n"
             "\tif (H.a_intent == I_GRAB)\n"
             "\t\tif (salty)\n"
             "\t\t\tto_chat(H, SPAN_WARNING(\"It's probably not a good idea to drink saltwater.\"))\n"
             "\t\t\treturn\n"
             "\t\tto_chat(H, SPAN_NOTICE(\"You start drinking some water from the ground...\"))\n"
             "\t\tvar/kneel = H.body_motion_kneel(src, 50, BODY_MOTION_FULL)\n"
             "\t\tvar/drank = do_after(H,50,src)\n"
             "\t\tif (kneel)\n"
             "\t\t\tH.body_motion_stop(kneel, 3)\n"
             "\t\tif (!drank)\n"
             "\t\t\treturn\n"
             "\t\tvar/watertype = \"water\"\n"
             "\t\tif (radiation > 0)\n"),
            # Packed-road garden provenance: reverse only the reviewed post-wait
            # cover check and the new output type; leave the frozen comparison intact.
            ('if (!T || T.weather_snow > 0 || (locate(/obj/covers) in T))\n\t\t\t\t\t\treturn\n\t\t\t\t\tto_chat',
             'if (!T || T.weather_snow > 0)\n\t\t\t\t\t\treturn\n\t\t\t\t\tto_chat'),
            ('var/obj/covers/roads/dirt/DR = new /obj/covers/roads/dirt/worked(T)',
             'var/obj/covers/roads/dirt/DR = new/obj/covers/roads/dirt(T)'),
            # Labour speed (code/modules/materials/work_speed.dm, tests/work_speed):
            # digging, tilling and mining waits come from work_delay.
            ('\t\t\t\tif (do_after(user, work_delay(user, 50, WORK_TILL, PL), user.loc))\n\t\t\t\t\tif (!T || T.weather_snow > 0)\n\t\t\t\t\t\treturn\n\t\t\t\t\tto_chat',
             '\t\t\t\tif (do_after(user, 50/PL.usespeed, user.loc))\n\t\t\t\t\tif (!T || T.weather_snow > 0)\n\t\t\t\t\t\treturn\n\t\t\t\t\tto_chat'),
            ('\t\t\t\tif (do_after(user, work_delay(user, 50, WORK_TILL, PL), user.loc))\n\t\t\t\t\tif (!T || T.weather_snow > 0)\n\t\t\t\t\t\treturn\n\t\t\t\t\tChangeTurf',
             '\t\t\t\tif (do_after(user, 50/PL.usespeed, user.loc))\n\t\t\t\t\tif (!T || T.weather_snow > 0)\n\t\t\t\t\t\treturn\n\t\t\t\t\tChangeTurf'),
            # Dug earth goes into a wheelbarrow beside the digger (earthworking_tools.dm).
            ('\t\t\t\t\t\t\tearth_pile_out(T, user, "dirt") // a wheelbarrow beside you takes it (earthworking_tools.dm)',
             '\t\t\t\t\t\t\tnew /obj/item/weapon/barrier(T)'),
            ('\t\t\t\t\t\t\tearth_pile_out(T, user, "sand")',
             '\t\t\t\t\t\t\tnew /obj/item/stack/ore/glass(T)'),
            ('\t\t\t\t\tif (!do_after(user, work_delay(H, 40, WORK_SHIFT, SH)))',
             '\t\t\t\t\tif (!do_after(user, (60/(H.getStatCoeff("strength"))/SH.usespeed)))'),
            ('\t\t\t\t\t\tif (do_after(user, work_delay(H, 40, WORK_SHIFT, SH)))',
             '\t\t\t\t\t\tif (do_after(user, (60/(H.getStatCoeff("strength"))/SH.usespeed)))'),
            ('\t\t\t\t\t\tif (do_after(user, work_delay(H, 27, WORK_SHIFT, SH)))',
             '\t\t\t\t\t\tif (do_after(user, (40/(H.getStatCoeff("strength"))/SH.usespeed)))'),
            ('\t\t\t\tif (do_after(user, work_delay(H, 100, WORK_DIG, SH)))',
             '\t\t\t\tif (do_after(user, (150/(H.getStatCoeff("strength"))/SH.usespeed)))'),
            ('\t\t\t\tif (do_after(user, work_delay(H, 70, WORK_TILL, PL), user.loc))',
             '\t\t\t\tif (do_after(user, (70/H.getStatCoeff("farming"))/PL.usespeed, user.loc))'),
            ('\t\t\tvar/timera = work_delay(H, 320, WORK_MINE, C)',
             '\t\t\tvar/timera = 320/(H.getStatCoeff("strength"))'),
            # Agent support checks: collapse_check shares the read-only mine_supported proc.
            ("// An opened tile stays up with a mine support or load-bearing buttress within\n// two tiles, or a wall or open sky next to it. Undug rock does not hold it up.\n// Mining, Examine and agent observations share this check. By the time a\n// collapse is checked, the mined rock has already become an ordinary floor.\n/turf/floor/proc/mine_supported()\n\tfor (var/obj/structure/mine_support/RS in range(2, src))\n\t\treturn TRUE\n\tfor (var/obj/structure/building_brace/brace in range(2, src))\n\t\tif (brace.anchored && brace.brace_tier && brace.brace_works() && brace.building_brace_wall()?.building_support_tier())\n\t\t\treturn TRUE\n\tfor (var/turf/wall/W in range(1, src))\n\t\treturn TRUE\n\tfor (var/turf/TT in range(1, src))\n\t\tvar/area/AA = get_area(TT)\n\t\tif (AA.location == AREA_OUTSIDE)\n\t\t\treturn TRUE\n\treturn FALSE\n\n/turf/floor/dirt/underground/examine(mob/user)\n\t. = ..()\n\tvar/area/cave = get_area(src)\n\tif (density && is_mineable && cave && cave.location == AREA_INSIDE && !mine_supported())\n\t\tto_chat(user, SPAN_WARNING(\"It looks unstable! Mining here could cause a cave-in.\"))\n\n/turf/floor/dirt/underground/collapse_check()\n\tspawn(50)\n\t\t// ChangeTurf keeps the turf object, so by now the mined rock is an open\n\t\t// floor (e.g. /turf/floor/dirt/mine). Only a tile that is solid again\n\t\t// (filled back in, or mining did not finish) skips the cave-in roll.\n\t\tif (!istype(src, /turf/floor) || density)\n\t\t\treturn\n\t\tvar/area/A = get_area(src)\n\t\tif (A && A.location == AREA_INSIDE)\n\t\t\tvar/supportfound = mine_supported()",
             '/turf/floor/dirt/underground/collapse_check()\n\tspawn(50)\n\t\tvar/area/A = get_area(src)\n\t\tif (A.location == AREA_INSIDE)\n\t\t\t//check for supports\n\t\t\tvar/supportfound = FALSE\n\t\t\tvar/supportcount = 0\n\n\t\t\tfor (var/obj/structure/mine_support/RS in range(2))\n\t\t\t\tsupportfound = TRUE\n\n\t\t\tfor (var/turf/wall/W in range(1))\n\t\t\t\tsupportfound = TRUE\n\n\t\t\tfor (var/turf/TT in range(1))\n\t\t\t\tvar/area/AA = get_area(TT)\n\t\t\t\tif (AA.location == AREA_OUTSIDE)\n\t\t\t\t\tsupportfound = TRUE\n\n\t\t\tfor (var/turf/floor/dirt/underground/U in get_turf(locate(x-1,y,z)))\n\t\t\t\tsupportcount++\n\t\t\tfor (var/turf/floor/dirt/underground/U in get_turf(locate(x+1,y,z)))\n\t\t\t\tsupportcount++\n\t\t\tfor (var/turf/floor/dirt/underground/U in get_turf(locate(x,y+1,z)))\n\t\t\t\tsupportcount++\n\t\t\tfor (var/turf/floor/dirt/underground/U in get_turf(locate(x,y-1,z)))\n\t\t\t\tsupportcount++\n\t\t\tif (supportcount >= 3 && !supportfound)\n\t\t\t\tsupportfound = TRUE'),
            # Gameplay audit: the major cave-in centres on the dug tile, not usr.
            ('\t\t\t\t\tfor (var/turf/floor/UT in range(1, src))', '\t\t\t\t\tfor (var/turf/floor/UT in range (1))'),
            # Chitin uses (tests/chitin_uses): a fertilising pile spends one handful.
            ('\t\t\t\telse if (istype(C, /obj/item/stack))\n\t\t\t\t\tvar/obj/item/stack/FS = C\n\t\t\t\t\tFS.use(1) // one handful of a pile, such as crushed shell\n', ''),
            # Any sharp knife cuts grass tiles like sharpened flint (tests/animal_harvest).
            ('// Sharpened flint and any sharp knife cut grass fibres the same way.\n/turf/floor/grass/proc/grass_cutting_blade(obj/item/tool)\n\tif (QDELETED(tool))\n\t\treturn FALSE\n\tif (istype(tool, /obj/item/weapon/flint))\n\t\tvar/obj/item/weapon/flint/F = tool\n\t\treturn F.sharpened\n\treturn istype(tool, /obj/item/weapon/material/kitchen/utensil/knife) && tool.sharp\n\n', ''),
            ('gather_grass_cuttings(mob/user, obj/item/tool', 'gather_grass_cuttings(mob/user, obj/item/weapon/flint/tool'),
            ('QDELETED(tool) || user.stat != CONSCIOUS || tool.loc != user || !grass_cutting_blade(tool) || get_dist(user, src) > 1)\n',
             'QDELETED(tool) || user.stat != CONSCIOUS || tool.loc != user || !tool.sharpened || get_dist(user, src) > 1)\n'),
            ('QDELETED(tool) || tool.loc != user || !grass_cutting_blade(tool) || get_dist(user, src) > 1 || !istype(src, /turf/floor/grass))',
             'QDELETED(tool) || tool.loc != user || !tool.sharpened || get_dist(user, src) > 1 || !istype(src, /turf/floor/grass))'),
            ('\tif (istype(src, /turf/floor/grass) && istype(C, /obj/item/weapon/material/kitchen/utensil/knife) && C.sharp)\n\t\tvar/turf/floor/grass/G = src\n\t\tG.gather_grass_cuttings(user, C)\n\t\treturn TRUE\n', ''),
            # #3685: agent-controlled characters count as connected grass cutters.
            ('\t// An agent-controlled character has no client but is driven like a player.\n\treturn user && (user.client || agent_character_for(user))\n',
             '\treturn user && user.client\n'),
            ('\tif (!user || !user.may_do_after)\n\t\treturn\n\tif (has_snow_cover() || busy', '\tif (has_snow_cover() || busy'),
            # Timed work (tests/idle_metabolism): the mining error path releases only its own state.
            ('\tvar/wait_workload = 0\n\tvar/wait_repeat_lock = FALSE\n', ''),
            ('\t\tif (wait_repeat_lock)\n\t\t\twait_repeat_lock = FALSE\n\t\t\tactor.may_do_after = TRUE\n'
             '\t\tactor.survival_action_finished(wait_workload)\n\t\twait_workload = 0\n',
             '\t\tactor.may_do_after = TRUE\n\t\tactor.survival_action_finished()\n'),
            ('\tvar/datum/progressbar/progressbar\n\tvar/datum/resource_work_animation/work_animation\n', '\tvar/datum/progressbar/progressbar\n'),
            ('/datum/pickaxe_mining_action/proc/release()\n\tif (work_animation)\n\t\twork_animation.stop()\n\t\twork_animation = null\n', '/datum/pickaxe_mining_action/proc/release()\n'),
            # Labour speed (work_speed.dm): the rock wall wait comes from work_delay.
            ('\t\t\tvar/duration = actor.hair_dusty_work_delay(work_delay(actor, 120, WORK_MINE, tool))\n'
             + '\t\t\twork_animation = actor.prepare_resource_work_animation(tool, wall, duration)\n'
             + '\t\t\tvar/completed = do_after(actor, duration, wall, needhand = FALSE, mining_context = src)\n'
             + '\t\t\tif (work_animation)\n\t\t\t\twork_animation.stop()\n\t\t\t\twork_animation = null\n'
             + '\t\t\tif (completed && valid(actor, wall))', '\t\t\tif (' + wait + ' && valid(actor, wall))'),
            # Storey lookup marks: a tunnel takes the whole tile (tools/storeys).
            ('!(locate(/obj/structure/multiz/) in user.loc)) // any storey: a tunnel takes the whole tile\n', '!(locate(/obj/structure/multiz/) in user.loc))\n'),
            ('\t\t\tfor (var/obj/OB in TB) // any storey: the tile is on the level above\n', '\t\t\tfor (var/obj/OB in TB)\n'),
            ('\telse if (locate(/obj/structure/multiz/) in user.loc) // any storey: a tunnel takes the whole tile\n', '\telse if (locate(/obj/structure/multiz/) in user.loc)\n'),
            # #888: shared-turf stock and tunnel-entrance rechecks after the wait.
            ('\t\t\t\t\t\tif (!T || T.available_dirt <= 0) // someone else took the last dirt during the wait\n\t\t\t\t\t\t\tH.shoveling = FALSE\n\t\t\t\t\t\t\treturn\n', ''),
            ('\t\t\t\t\t\tif (!T || T.available_sand <= 0) // someone else took the last sand during the wait\n\t\t\t\t\t\t\tH.shoveling = FALSE\n\t\t\t\t\t\t\treturn\n', ''),
            ('\t\t\t\tif (!TB.is_diggable || (locate(/obj/structure/multiz) in user.loc) || (locate(/obj/structure/multiz) in TB)) // any storey: a tunnel takes the whole tile\n\t\t\t\t\treturn // another digger finished this entrance during the wait\n',
             '\t\t\t\tif (!TB.is_diggable)\n\t\t\t\t\treturn\n'),
            ('\t\t\t\tvar/turf/below = locate(user.x, user.y, user.z-1)\n\t\t\t\tif (!TO.is_diggable || (locate(/obj/structure/multiz) in user.loc) || (below && (locate(/obj/structure/multiz) in below))) // any storey: a tunnel takes the whole tile\n\t\t\t\t\treturn // another digger finished this entrance during the wait\n',
             '\t\t\t\tif (!TO.is_diggable)\n\t\t\t\t\treturn\n'),
            # #7490: field construction transfers soil stock and recovery.
            ('\t\t\t\t\t\tT.till_into_field(/turf/floor/dirt/ploughed/flooded)\n',
             '\t\t\t\t\t\tChangeTurf(/turf/floor/dirt/ploughed/flooded)\n'),
            ('\t\t\t\t\t\tT.till_into_field(/turf/floor/dirt/ploughed)\n',
             '\t\t\t\t\t\tChangeTurf(/turf/floor/dirt/ploughed)\n'),
            # Dig-down maps hand tunnel digging to dug_underground_tunnel first.
            ('\tif (user.ant && dug_underground_tunnel(user))\n\t\treturn\n', ''),
            # Laundry: washing clothes in water shares the hand_wash proc (tests/laundry).
            ('\t\t\tCL.hand_wash(user)\n',
             '\t\t\tCL.clean_blood()\n\t\t\tCL.radiation = 0\n\t\t\tCL.dirtyness = 0\n\t\t\tCL.fleas = FALSE\n'),
            # Centre-tile filing (tests/centre_tile): bump mining accepts any wall within a tile.
            ('// A free-moving body stands on the tile under its centre and may bump a wall\n// with its edge, so the wall need only be within a tile (get_dir follows pixel\n// positions and can point past it).\n/turf/proc/start_pickaxe_mining(',
             '/turf/proc/start_pickaxe_mining('),
            ('z != H.z || get_dist(H, src) > 1 || !Adjacent(H))', 'z != H.z || src != get_step(H, get_dir(H, src)) || !Adjacent(H))'),
            # Water quality (tests/water_quality): filling a container asks the water's germ level.
            ('\t\t\t\t\tvar/germs = WT.water_germ_level()\n\t\t\t\t\tif (germs > 0)\n\t\t\t\t\t\tRG.reagents.add_reagent("cholera", min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*(germs*0.05))\n\t\t\t\t\t\tsumex += min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*(germs*0.05)\n',
             '\t\t\t\t\tif (WT.sickness > 0)\n\t\t\t\t\t\tRG.reagents.add_reagent("cholera", min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*(WT.sickness*0.05))\n\t\t\t\t\t\tsumex += min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*(WT.sickness*0.05)\n'),
            # Water quality (tests/water_quality): drinking asks the water's germ level.
            # River bed mercury: drinking from a fouled reach adds burden (amalgam.dm).
            ('\t\t\triver_mercury_drink(H, src) // amalgam.dm\n', ''),
            ('\t\t\tH.catch_dirty_water_illness(water_germ_level()*15)\n',
             '\t\t\tH.catch_dirty_water_illness(sickness*15)\n'),
            # Illness carriers (tests/disease_immunity/test_carriers.py): drinking from the
            # ground rolls cholera and worms through one shared proc.
            ('\t\t\tH.catch_dirty_water_illness(sickness*15)\n',
             '\t\t\tvar/dmod = 1\n\t\t\tif (H.find_trait("Weak Immune System"))\n\t\t\t\tdmod = 2\n\t\t\tif (H.find_trait("Strong Immune System"))\n\t\t\t\tdmod = 0.2\n\t\t\tif (prob(sickness*15*dmod) && !H.orc && !H.crab)\n\t\t\t\tif (H.disease == 0)\n\t\t\t\t\tH.disease_progression = 0\n\t\t\t\t\tH.disease_type ="cholera"\n\t\t\t\t\tH.disease = 1\n'),
            # Explosion remains: no tunnel down from a turf above the ground.
            ('\t\t\tif (turf_is_above_ground(get_turf(user)))\n\t\t\t\tto_chat(user, SPAN_NOTICE("You can\'t dig a tunnel here, there is no earth below."))\n\t\t\t\treturn\n', ''),
            # Audit fixes: an empty sandbag stops after its warning; ant shoveling returns the parent's result.
            ('SPAN_NOTICE("You need to fill the sandbag with sand first!"))\n\t\t\treturn\n', 'SPAN_NOTICE("You need to fill the sandbag with sand first!"))\n'),
            ('\t\t\tif (H.shoveling)\n\t\t\t\treturn ..()\n', '\t\t\tif (H.shoveling)\n\t\t\t\t..()\n'),
            # Cut grass grows back in spring (tests/grass_regrowth).
            ('\tcut_to_ground() // grass_regrowth.dm\n', '\tchange_the_turf()\n'),
            # Opening dug-out rock to the sky (tests/open_cave_roof).
            ('\t\tif (open_cave_roof_attempt(H, C)) // open_cave_roof.dm\n\t\t\treturn\n', ''),
            # Hidden material virtue on water drawn at dawn (tests/divine_approval/test_arcane_materials.py).
            ('\t\t\t\t\tif (ishuman(user) && watertype == "water")\n\t\t\t\t\t\tvar/mob/living/human/drawer = user\n\t\t\t\t\t\tdrawer.arcane_drew_water(RG)\n', ''),
            # Hidden storm glass from sand dug near a lightning strike (tests/divine_approval/test_arcane_ward.py).
            ('\t\t\t\t\t\tH.arcane_dug_sand(T) // arcane_materials.dm: storm glass\n', ''),
            # Body motion (tests/body_motion): kneeling while drinking from the ground.
            ('\t\tvar/kneel = H.body_motion_kneel(src, 50, BODY_MOTION_FULL)\n\t\tvar/drank = do_after(H,50,src)\n\t\tif (kneel)\n\t\t\tH.body_motion_stop(kneel, 3)\n\t\tif (!drank)\n',
             '\t\tif (!do_after(H,50,src))\n'),
            # Streamed ground lazy flooring (tests/streamed_ground): read flooring via effective_flooring().
            ('\tif ((effective_flooring() && istype(C, /obj/item/stack/rods)))\n',
             '\tif ((flooring && istype(C, /obj/item/stack/rods)))\n'),
            ('\tvar/decl/flooring/current_flooring = effective_flooring()\n'
             '\tif (current_flooring)\n'
             '\t\tif (istype(C, /obj/item/weapon/crowbar))\n'
             '\t\t\tif (broken || burnt)\n'
             '\t\t\t\tto_chat(user, SPAN_NOTICE("You remove the broken [current_flooring.descriptor]."))\n'
             '\t\t\t\tmake_grass()\n'
             '\t\t\telse if (current_flooring.flags & TURF_IS_FRAGILE)\n'
             '\t\t\t\tto_chat(user, SPAN_NOTICE("You forcefully pry off the [current_flooring.descriptor], destroying them in the process."))\n'
             '\t\t\t\tmake_grass()\n'
             '\t\t\telse if (current_flooring.flags & TURF_REMOVE_CROWBAR)\n'
             '\t\t\t\tto_chat(user, SPAN_NOTICE("You lever off the [current_flooring.descriptor]."))\n'
             '\t\t\t\tmake_grass()\n'
             '\t\t\telse\n'
             '\t\t\t\treturn\n'
             '\t\t\tplaysound(src, \'sound/items/Crowbar.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n'
             '\t\telse if (istype(C, /obj/item/weapon/hammer) && (current_flooring.flags & TURF_REMOVE_SCREWDRIVER))\n'
             '\t\t\tif (broken || burnt || src.z > 1)\n'
             '\t\t\t\treturn\n'
             '\t\t\tto_chat(user, SPAN_NOTICE("You unscrew and remove the [current_flooring.descriptor]."))\n'
             '\t\t\tmake_grass()\n'
             '\t\t\tplaysound(src, \'sound/items/Screwdriver.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n'
             '\t\telse if (istype(C, /obj/item/weapon/wrench) && (current_flooring.flags & TURF_REMOVE_WRENCH))\n'
             '\t\t\tif (src.z > 1)\n'
             '\t\t\t\treturn\n'
             '\t\t\tto_chat(user, SPAN_NOTICE("You unwrench and remove the [current_flooring.descriptor]."))\n'
             '\t\t\tmake_grass()\n'
             '\t\t\tplaysound(src, \'sound/items/Ratchet.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n'
             '\t\telse if (istype(C, /obj/item/weapon/material/shovel) && (current_flooring.flags & TURF_REMOVE_SHOVEL))\n'
             '\t\t\tto_chat(user, SPAN_NOTICE("You shovel off the [current_flooring.descriptor]."))\n'
             '\t\t\tmake_grass()\n'
             '\t\t\tplaysound(src, \'sound/items/Deconstruct.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n',
             '\tif (flooring)\n'
             '\t\tif (istype(C, /obj/item/weapon/crowbar))\n'
             '\t\t\tif (broken || burnt)\n'
             '\t\t\t\tto_chat(user, SPAN_NOTICE("You remove the broken [flooring.descriptor]."))\n'
             '\t\t\t\tmake_grass()\n'
             '\t\t\telse if (flooring.flags & TURF_IS_FRAGILE)\n'
             '\t\t\t\tto_chat(user, SPAN_NOTICE("You forcefully pry off the [flooring.descriptor], destroying them in the process."))\n'
             '\t\t\t\tmake_grass()\n'
             '\t\t\telse if (flooring.flags & TURF_REMOVE_CROWBAR)\n'
             '\t\t\t\tto_chat(user, SPAN_NOTICE("You lever off the [flooring.descriptor]."))\n'
             '\t\t\t\tmake_grass()\n'
             '\t\t\telse\n'
             '\t\t\t\treturn\n'
             '\t\t\tplaysound(src, \'sound/items/Crowbar.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n'
             '\t\telse if (istype(C, /obj/item/weapon/hammer) && (flooring.flags & TURF_REMOVE_SCREWDRIVER))\n'
             '\t\t\tif (broken || burnt || src.z > 1)\n'
             '\t\t\t\treturn\n'
             '\t\t\tto_chat(user, SPAN_NOTICE("You unscrew and remove the [flooring.descriptor]."))\n'
             '\t\t\tmake_grass()\n'
             '\t\t\tplaysound(src, \'sound/items/Screwdriver.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n'
             '\t\telse if (istype(C, /obj/item/weapon/wrench) && (flooring.flags & TURF_REMOVE_WRENCH))\n'
             '\t\t\tif (src.z > 1)\n'
             '\t\t\t\treturn\n'
             '\t\t\tto_chat(user, SPAN_NOTICE("You unwrench and remove the [flooring.descriptor]."))\n'
             '\t\t\tmake_grass()\n'
             '\t\t\tplaysound(src, \'sound/items/Ratchet.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n'
             '\t\telse if (istype(C, /obj/item/weapon/material/shovel) && (flooring.flags & TURF_REMOVE_SHOVEL))\n'
             '\t\t\tto_chat(user, SPAN_NOTICE("You shovel off the [flooring.descriptor]."))\n'
             '\t\t\tmake_grass()\n'
             '\t\t\tplaysound(src, \'sound/items/Deconstruct.ogg\', 80, TRUE)\n'
             '\t\t\treturn\n'),
            ('\t\t\tif (effective_flooring() || !S || !user || !use_flooring)\n',
             '\t\t\tif (flooring || !S || !user || !use_flooring)\n'),
            # Unified tool work wear (PR #10649) applied on pickaxe mining completions.
            ('\t\t\t\ttool_apply_work_wear(C, 1, H)\n', ''),
            ('\t\t\t\ttool_apply_work_wear(tool, 1, actor)\n', ''),
            # Sol Zero / barren worlds (tests/landing_party): excavating barren rock leaves regolith and uses the barren ore table.
            ('\tif (barren_world())\n\t\tChangeTurf(barren_regolith_turf())\n\t\tis_mineable = FALSE\n\t\treturn\n', ''),
            ('/proc/barren_mining_ore_table()\n'
             '\tvar/static/list/table\n'
             '\tif (!table)\n'
             '\t\ttable = list(\n'
             '\t\t\t/obj/item/stack/ore/iron = 7,\n'
             '\t\t\t/obj/item/stack/material/stone = 5,\n'
             '\t\t\t/obj/item/stack/ore/glass = 4,\n'
             '\t\t\t/obj/item/stack/ore/ice = 4,\n'
             '\t\t\t/obj/item/stack/ore/copper = 3,\n'
             '\t\t\t/obj/item/stack/ore/sulphur = 1,\n'
             '\t\t)\n'
             '\treturn table\n\n', ''),
        )
    else:
        edits = ()
    for current, previous in edits:
        source = replace_reviewed_once(source, current, previous)
    return source


def verify_crafting_projection(module, references, path, raw_source, enabled):
    symbols = {module.FEATURE} if enabled else set()
    projected = module.project(raw_source, symbols)[0]
    restored = restore_crafting_projection(path, projected)
    mode = 'enabled_sha256' if enabled else 'disabled_sha256'
    if hashlib.sha256(restored.encode()).hexdigest() != references[path][mode]:
        raise AssertionError('unreviewed crafting projection drift: ' + path + ' ' + mode)
    if not enabled and hashlib.sha256(projected.encode()).hexdigest() != module.DISABLED_SHA256[path]:
        raise AssertionError('current disabled whole-file projection drift: ' + path)


def gather_projection_inputs():
    spec = importlib.util.spec_from_file_location('crafting_gather_projection', ROOT / 'scripts/gameplay_bridge/gather_context.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    frozen = json.loads(read('tests/human_subtile/crafting_gather_baseline.json'))
    if frozen['base_sha'] != BASE or set(frozen['source_files']) != set(module.PATHS):
        raise AssertionError('original crafting reference identity changed')
    return module, frozen['source_files']


def read(path):
    return (ROOT / path).read_text(encoding='utf-8')


def block(path, start, end):
    source = read(path)
    return source[source.index(start):source.index(end, source.index(start))]

ATLAS = 'code/game/mob/crafting_atlas.dm'
BROWSER = 'code/datums/browser.dm'
SKIN = 'interface/skin.dmf'
CONTRACTS = json.loads(read('tests/human_subtile/crafting_ui_contracts.json'))


def section(source, start, end=None):
    if source.count(start) != 1:
        raise AssertionError('missing or ambiguous contract start: ' + start)
    tail = source[source.index(start):]
    if end is None:
        next_proc = re.search(r"\n/(?![/*])", tail)
        return (tail[:next_proc.start()] if next_proc else tail).rstrip() + "\n"
    if tail.count(end) != 1:
        raise AssertionError('missing or ambiguous contract end: ' + end)
    return tail[:tail.index(end)]


def once(source, fragment):
    if source.count(fragment) != 1:
        raise AssertionError('missing or ambiguous contract: ' + fragment)


def ordered(source, *fragments):
    positions = []
    for fragment in fragments:
        once(source, fragment)
        positions.append(source.index(fragment))
    if positions != sorted(positions):
        raise AssertionError('contract order changed')


def passive(source):
    # This suite owns movement/focus effects, not recipe content or HTML.
    for forbidden in ('set_using_object', 'unset_using_object', 'forceMove',
                      'step_x =', 'step_y =', 'pixel_x =', 'pixel_y =',
                      'winset(', 'focus='):
        if forbidden in source:
            raise AssertionError('active UI side effect: ' + forbidden)


def required_flow(source):
    """Fingerprint direct cost references and their indentation-based owners.

    This is a source contract for the current procedure, not DM execution.
    Other recipe/output statements do not enter this fingerprint.
    """
    source = re.sub(r'/\*.*?\*/', '', source, flags=re.S)
    parents, references = [], []
    for raw in source.splitlines():
        code = raw.split('//', 1)[0].rstrip()
        if not code.strip():
            continue
        indent = len(code) - len(code.lstrip('\t'))
        code = code.strip()
        while parents and parents[-1][0] >= indent:
            parents.pop()
        identifiers = re.sub(r'"(?:\\.|[^"\\])*"', '""', code)
        if re.search(r'\brequired\b', identifiers):
            references.append({'ancestors': [owner for _, owner in parents],
                               'statement': code})
        parents.append((indent, code))
    return references


def verify_stack_contract(source):
    menu = section(source, '/obj/item/stack/proc/list_recipes', '// Custom qdel')
    ordered(menu, 'if (!recipes)\n\t\treturn',
            'if (!src || amount <= 0)\n\t\tuser << browse(null, "window=stack")',
            'user.set_using_object(src)',
            'user << browse(t1, "window=stack")', 'onclose(user, "stack")')
    # Owning the menu is deliberate; movement/focus changes are not.
    passive(menu.replace('user.set_using_object(src)', ''))
    produce = section(source, '/obj/item/stack/proc/produce_recipe', '/obj/item/stack/Topic')
    once(produce, 'var/required = quantity*recipe.req_amount')
    if required_flow(produce) != CONTRACTS['required_flow']:
        raise AssertionError('required value/reference ownership changed')
    admission = section(produce, '\n\tif (!can_use(required))\n',
                        '\n\tif (!ship_craft && recipe.one_per_turf').lstrip('\n')
    if admission != CONTRACTS['stack_admission']:
        raise AssertionError('insufficient-material admission/refusal changed')
    once(produce, CONTRACTS['stack_debit_entry'])
    once(produce, CONTRACTS['stack_wait'])
    once(produce, CONTRACTS['stack_refund'])
    debit = 'if (use(required, (joinery || carving) ? null : H))'
    if len(re.findall(r'(?<![.A-Za-z0-9_])(?:src\.)?use\(', '\n'.join(line.split('//', 1)[0] for line in produce.splitlines()))) != 1:
        raise AssertionError('primary debit count changed')
    ordered(produce, '\n\tif (!can_use(required))', CONTRACTS['stack_wait'],
            debit, 'O = new recipe.result_type(build_loc, recipe.use_material)',
            'O = new recipe.result_type(build_loc)', CONTRACTS['stack_refund'])
    topic = section(source, '/obj/item/stack/Topic', '// The normal menu')
    if topic != CONTRACTS['stack_topic']:
        raise AssertionError('crafting admission/ownership/refresh changed')


def verify_focus_contract(sources):
    atlas = section(sources[ATLAS], '/datum/crafting_atlas_reference/proc/show(',
                    '/datum/crafting_atlas_reference/proc/render_html(')
    passive(atlas)
    ordered(atlas, 'if (!nano_viewer_present(viewer))\n\t\treturn',
            'if (world.time < viewer.client.atlas_last_request + 10)\n\t\t\treturn',
            'viewer.client.atlas_last_request = world.time', 'if (!load_catalog())',
            'if (crafting_atlas_presenter && crafting_atlas_presenter.open(',
            'show_browse(viewer, render_html(')
    once(atlas, '"window=crafting_atlas;size=1000x700"')
    browser = sources[BROWSER]
    once(browser, 'var/window_options = "focus=0;can_close=1;')
    for key, start, end in (
        ('browser_open', '/datum/browser/proc/open(', '/datum/browser/proc/close('),
        ('browser_close', '/datum/browser/proc/close(', '// This will allow'),
        ('onclose', '/proc/onclose(', '// the on-close client verb'),
        ('windowclose', '/client/verb/windowclose(', None),
    ):
        if section(browser, start, end) != CONTRACTS[key]:
            raise AssertionError('browser focus/close contract changed: ' + key)
    for contract in ('mainwindow.macro=macro input.focus=true',
                     'mainwindow.macro=hotkeymode mapwindow.map.focus=true'):
        once(sources[SKIN], contract)


def verify_wait_contract(source):
    restored = restore_crafting_projection(WAIT, source)
    wait = section(restored, '/mob/var/may_do_after', '//Returns a list')
    if wait != CONTRACTS['legacy_wait']:
        raise AssertionError('wait signature/timing/claims/cleanup changed')



def expression(source):
    """Translate only the tiny boolean contract; no DM runtime emulation claim."""
    source = source.replace('&&', ' and ').replace('||', ' or ')
    source = re.sub(r'!(?!=)', ' not ', source).strip()
    tree = ast.parse(source, mode='eval')
    allowed = (ast.Expression, ast.BoolOp, ast.And, ast.Or, ast.UnaryOp, ast.Not,
               ast.Compare, ast.Eq, ast.NotEq, ast.Gt, ast.Name, ast.Load,
               ast.Attribute, ast.Call, ast.Constant)
    if any(not isinstance(node, allowed) for node in ast.walk(tree)):
        raise ValueError('Unsupported policy syntax')
    return compile(tree, '<source-derived boolean contract>', 'eval')


class CraftingMovementContracts(unittest.TestCase):
    def test_all_four_gather_projections_are_verified_against_reviewed_master(self):
        module, references = gather_projection_inputs()
        for path in module.PATHS:
            for enabled in (False, True):
                with self.subTest(path=path, enabled=enabled):
                    verify_crafting_projection(module, references, path, read(path), enabled)

    def test_projection_inverse_requires_admission_and_owned_animation(self):
        module, references = gather_projection_inputs()
        source = read(FLOOR)
        controls = (
            ('\tif (!user || !user.may_do_after)\n\t\treturn\n', ''),
            ('!user.may_do_after', 'user.may_do_after'),
            ('\tvar/datum/resource_work_animation/work_animation\n', ''),
            ('\tif (work_animation)\n\t\twork_animation.stop()\n\t\twork_animation = null\n', '\tif (work_animation)\n\t\twork_animation = null\n'),
            ('prepare_resource_work_animation(tool, wall,', 'prepare_resource_work_animation(null, wall,'),
            ('var/duration = actor.hair_dusty_work_delay(work_delay(actor, 120, WORK_MINE, tool))', 'var/duration = actor.hair_dusty_work_delay(work_delay(actor, 60, WORK_MINE, tool))'),
            ('var/completed = do_after(actor, duration, wall, needhand = FALSE, mining_context = src)', 'var/completed = do_after(actor, 1, wall, needhand = FALSE, mining_context = src)'),
            ('wall.mining_proc(actor, 0, tool)', 'wall.mining_proc(null, 0, tool)'),
            ('var/iron_chance = map.ordinal_age >= 1 ? 32 : 0', 'var/iron_chance = 32'),
            ('var/geology_allowed = prob(100 * legacy_remaining / no_ore_chance)', 'var/geology_allowed = TRUE'),
        )
        for before, after in controls:
            self.assertEqual(source.count(before), 1, before)
            mutated = source.replace(before, after, 1)
            for enabled in (False, True):
                with self.subTest(control=before, enabled=enabled), self.assertRaises(AssertionError):
                    verify_crafting_projection(module, references, FLOOR, mutated, enabled)

    def test_projection_controls_reject_wait_and_enabled_context_regressions(self):
        module, references = gather_projection_inputs()
        controls = (
            (WAIT, 'original_step_y = user.step_y', 'original_step_y = 0'),
            (WAIT, '!gameplay_lease.claim_gather_wait(user, target)', 'FALSE'),
            (FLOOR, 'grass_cutting_wait(user, gameplay_context)', 'grass_cutting_wait(user)'),
            (FLOOR, '!istype(gameplay_context, /datum/gameplay_action_lease)', 'FALSE'),
            ('code/modules/gameplay_bridge/bridge.dm', 'survival_action(kind, target, A["recipe"], worker_context)', 'survival_action(kind, target, A["recipe"])'),
            ('code/modules/gameplay_bridge/mechanics.dm', 'wait_claimed || !matches_gather_wait(user, wait_target)', 'FALSE'),
        )
        for path, before, after in controls:
            source = read(path)
            self.assertEqual(source.count(before), 1, before)
            with self.subTest(path=path, control=before), self.assertRaises(AssertionError):
                verify_crafting_projection(module, references, path, source.replace(before, after, 1), True)

    def test_all_projection_modes_reject_unreviewed_file_changes(self):
        module, references = gather_projection_inputs()
        for path in module.PATHS:
            for enabled in (False, True):
                with self.subTest(path=path, enabled=enabled), self.assertRaises(AssertionError):
                    verify_crafting_projection(module, references, path, read(path) + '// unexpected drift\n', enabled)

    def test_held_stack_policy_accepts_only_current_owned_valid_recipe_view(self):
        source = block(STACK, '/obj/item/stack/allows_smooth_movement_ui', '/obj/item/stack/proc/list_recipes')
        code = expression(next(line.strip()[7:] for line in source.splitlines() if line.strip().startswith('return ')))
        user = SimpleNamespace(deleted=False)
        stack = SimpleNamespace(deleted=False, loc=user)
        user.using_object = stack
        hand = [stack]
        user.get_active_hand = lambda: hand[0]
        values = dict(user=user, src=stack, recipes=True, amount=5, loc=user,
                      QDELETED=lambda value: value.deleted)
        self.assertTrue(eval(code, {'__builtins__': {}}, values))
        for changed in ('missing_user', 'deleted_user', 'deleted_stack', 'no_recipes',
                        'depleted', 'ground', 'transferred', 'inactive', 'other_window'):
            with self.subTest(changed=changed):
                user.deleted = stack.deleted = False
                user.using_object = hand[0] = stack
                current = dict(values)
                if changed == 'missing_user': current['user'] = None
                if changed == 'deleted_user': user.deleted = True
                if changed == 'deleted_stack': stack.deleted = True
                if changed == 'no_recipes': current['recipes'] = None
                if changed == 'depleted': current['amount'] = 0
                if changed in ('ground', 'transferred'): current['loc'] = object()
                if changed == 'inactive': hand[0] = object()
                if changed == 'other_window': user.using_object = object()
                self.assertFalse(eval(code, {'__builtins__': {}}, current))

    def test_admission_keeps_master_pulling_and_open_menu_rule(self):
        # #3370 is the accepted rule: pulling and every using_object except a
        # mounted gun keep smooth movement. The recipe-view contract never gates.
        unlinked = block(HUMAN, '/mob/living/human/proc/human_subtile_unlinked()', '\n\n')
        self.assertEqual(unlinked, '/mob/living/human/proc/human_subtile_unlinked()\n\treturn ' +
                         block(HUMAN, '!buckled && !riding', '\n'))
        self.assertEqual(unlinked, CONTRACTS['legacy_unlinked'])
        self.assertNotRegex(unlinked, r'!pulling\b')
        self.assertIn('!istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary)', unlinked)
        for gate in ('!using_object &&', 'allows_smooth_movement_ui', 'human_subtile_object_use_supported'):
            self.assertNotIn(gate, unlinked)
        human = read(HUMAN)
        self.assertNotIn('human_subtile_object_use_supported', human)
        for guard in ('!pulledby', '!buckled', '!riding', '!using_drone', '!control_object', '!using_cannon'):
            self.assertIn(guard, unlinked)
        self.assertIn('/atom/movable/proc/allows_smooth_movement_ui(mob/living/human/user)\n\treturn FALSE', human)

    def test_generated_old_allowlist_is_caught_restricting_pulling_and_menus(self):
        unlinked = block(HUMAN, '/mob/living/human/proc/human_subtile_unlinked()', '\n\n')
        rule = block(HUMAN, '!buckled && !riding', '\n')
        names = ('buckled', 'riding', 'riding_mob', 'using_drone', 'control_object', 'incorporeal_move',
                 'pulling', 'pulledby', 'grab_list', 'grabbed_by', 'using_cannon', 'football')

        def admitted(expression, pulling, menu):
            text = expression.replace('(!grab_list || !grab_list.len)', 'True').replace('(!grabbed_by || !grabbed_by.len)', 'True')
            text = text.replace('!istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary)', 'not mounted')
            text = text.replace('human_subtile_object_use_supported()', 'not menu').replace('!using_object', 'not menu')
            values = {name: False for name in names}
            values.update(pulling=pulling, menu=menu, mounted=False)
            code = compile(text.replace('&&', ' and ').replace('!', ' not ').strip(), '<rule>', 'eval')
            return bool(eval(code, {'__builtins__': {}}, values))

        for pulling, menu in ((True, False), (False, True), (True, True)):
            self.assertTrue(admitted(rule, pulling, menu), (pulling, menu))
        old = ('!buckled && !riding && !riding_mob && !using_drone && !control_object && !incorporeal_move && !pulling && !pulledby && '
               '(!grab_list || !grab_list.len) && (!grabbed_by || !grabbed_by.len) && human_subtile_object_use_supported() && !using_cannon && !football')
        self.assertFalse(admitted(old, True, False), 'control should refuse a pulling human')
        self.assertFalse(admitted(old, False, True), 'control should refuse an unlisted open menu')
        self.assertNotEqual(old, rule)
        self.assertIn(rule, unlinked)

    def test_prepared_fixture_matches_generic_object_eligibility(self):
        fixture = read('tests/human_subtile/crafting_ui.dm')
        expected = ('crafting_ui_movement_assert(H.human_subtile_eligible(EAST) && '
                    '!generic.allows_smooth_movement_ui(H), "crafting_nonstack_view_keeps_eligibility")')
        self.assertIn(expected, fixture)
        old = expected.replace('H.human_subtile_eligible(EAST)', '!H.human_subtile_eligible(EAST)', 1)
        self.assertNotIn(old, fixture, 'control must catch the old restrictive fixture assertion')
        self.assertEqual(fixture.count('crafting_nonstack_view_keeps_eligibility'), 1)

    def test_stale_recipe_view_closes_before_admission_without_snap_or_focus(self):
        source = block(HUMAN, '/mob/living/human/proc/human_subtile_prepare_ui_movement()', '/mob/living/human/proc/human_subtile_input_supported')
        self.assertIn('!istype(using_object, /obj/item/stack) || using_object.allows_smooth_movement_ui(src)', source)
        self.assertIn('human_subtile_enabled || human_subtile_default_pending || human_subtile_offset_owned', source)
        self.assertIn('unset_using_object()', source)
        self.assertIn('browse(null, "window=stack")', source)
        for forbidden in ('step_x =', 'step_y =', 'forceMove', 'winset', 'focus='):
            self.assertNotIn(forbidden, source)
        move = read('code/game/mob/mob_movement.dm')
        self.assertLess(move.index('subtile_input_actor.human_subtile_prepare_ui_movement()'),
                        move.index('subtile_input_actor.human_subtile_input_supported(direct)'))

    def test_source_derived_stationary_wait_cancels_both_offset_axes(self):
        source = read(WAIT)
        line = next(line.strip() for line in source.splitlines() if 'if (user.loc != original_loc ||' in line)
        code = expression(line.removeprefix('else ')[4:-1])
        anchor = object()
        original = dict(original_loc=anchor, original_step_x=6, original_step_y=8)
        for loc, sx, sy, cancels in ((anchor, 6, 8, False), (anchor, 8, 8, True),
                                     (anchor, 6, 10, True), (object(), 6, 8, True),
                                     (anchor, 0, 8, True)):
            values = dict(original, user=SimpleNamespace(loc=loc, step_x=sx, step_y=sy))
            self.assertEqual(bool(eval(code, {'__builtins__': {}}, values)), cancels)
        self.assertRegex(source, r'if \(!can_move\)\n\t\t\t//[^\n]*\n\t\t\t//[^\n]*\n\t\t\tif \(ship_craft\)')
        self.assertIn('else if (user.loc != original_loc', source)


    def test_wait_signature_timing_context_claims_and_cleanup_unchanged(self):
        verify_wait_contract(read(WAIT))

    def test_crafting_charges_refunds_refresh_and_close_paths_unchanged(self):
        verify_stack_contract(read(STACK))

    def test_crafting_contract_rejects_charge_refund_and_close_mutations(self):
        source = read(STACK)
        controls = (
            ('var/required = quantity*recipe.req_amount', 'var/required = recipe.req_amount'),
            ('buildtime = reference_build_time(H, "[recipe.result_type]", round(buildtime))', 'buildtime = 1'),
            ('buildtime /= H.getStatCoeff("strength")', 'buildtime *= H.getStatCoeff("strength")'),
            ('if (!do_after(user, buildtime, ship_craft = ship_craft) || !crafting_recipe_allowed(H, "[recipe.result_type]"))', 'if (do_after(user, buildtime, ship_craft = ship_craft))'),
            ('"[recipe.result_type]"))\n\t\t\tsecondary_refund(H)\n', '"[recipe.result_type]"))\n'),
            ('build \\the [recipe.title]!</span>")\n\t\tsecondary_refund(H)\n', 'build \\the [recipe.title]!</span>")\n'),
            ('if (required > 0)', 'if (required > 1)'),
            ('new type(get_turf(H), required)', 'new type(get_turf(H), 1)'),
            ('user.set_using_object(src)', 'user.set_using_object(null)'),
            ('onclose(user, "stack")', 'onclose(user, "wrong")'),
            ('if (H.can_build_recipe)', 'if (!H.can_build_recipe)'),
            ('if (src && usr.using_object == src) //do not reopen closed window', 'if (src) //do not reopen closed window'),
            ('H.can_build_recipe = FALSE', 'H.can_build_recipe = TRUE'),
        )
        for before, after in controls:
            self.assertEqual(source.count(before), 1, before)
            with self.subTest(control=before), self.assertRaises(AssertionError):
                verify_stack_contract(source.replace(before, after, 1))
        debit = 'if (use(required, (joinery || carving) ? null : H))'
        early = source.replace(debit, 'if (TRUE)', 1).replace(
            '\tif (recipe.time)\n', '\t' + debit + '\n\t\treturn\n\tif (recipe.time)\n', 1)
        with self.subTest(control='debit moved before wait'), self.assertRaises(AssertionError):
            verify_stack_contract(early)
        with self.subTest(control='double primary debit'), self.assertRaises(AssertionError):
            verify_stack_contract(source.replace(debit, 'use(required, H)\n\t' + debit, 1))


    def test_crafting_cost_envelope_rejects_required_reset_and_missing_refusal_return(self):
        source = read(STACK)
        debit = '\tif (use(required, (joinery || carving) ? null : H))'
        admission = section(source, '\n\tif (!can_use(required))\n',
                            '\n\tif (!ship_craft && recipe.one_per_turf')
        self.assertEqual(admission.count('\n\t\treturn'), 1)
        mutants = (
            ('zero required before debit', source.replace(debit, '\trequired = 0\n' + debit, 1)),
            ('remove insufficient-material return',
             source.replace(admission, admission.replace('\n\t\treturn', '', 1), 1)),
            ('compound required reset', source.replace(debit, '\trequired *= 0\n' + debit, 1)),
            ('decrement required', source.replace(debit, '\trequired--\n' + debit, 1)),
            ('reset refund amount', source.replace(
                '\t\t\tvar/obj/structure/research_bench/RBN = O',
                '\t\t\tvar/obj/structure/research_bench/RBN = O\n\t\t\trequired = 0', 1)),
            ('broaden variable-cost owner', source.replace(
                '\tvar/inpt = 50\n\tif (recipe.result_type == /obj/structure/cannon/modern/tank)',
                '\tvar/inpt = 50\n\tif (TRUE)', 1)),
            ('qualified primary debit before wait', source.replace(
                '\tif (recipe.time)\n', '\tsrc.use(1, H)\n\tif (recipe.time)\n', 1)),
        )
        for name, mutated in mutants:
            with self.subTest(control=name), self.assertRaises(AssertionError):
                verify_stack_contract(mutated)

    def test_wait_contract_rejects_signature_claim_timing_and_cleanup_mutations(self):
        source = read(WAIT)
        for before, after in (
            ('needhand = TRUE, progress = TRUE', 'needhand = FALSE, progress = TRUE'),
            ('check_for_repeats = TRUE', 'check_for_repeats = FALSE'),
            ('!gameplay_lease.claim_gather_wait(user, target)', 'FALSE'),
            ('user.may_do_after = FALSE', 'user.may_do_after = TRUE'),
            ('endtime = world.time + delay', 'endtime = world.time + 1'),
            ('user.may_do_after = TRUE', 'user.may_do_after = FALSE'),
            ('qdel(progbar)', 'progbar = null'),
        ):
            # qdel(progbar) also belongs to do_mob; mutate the selected wait only.
            start = source.index('/mob/var/may_do_after')
            prefix, wait = source[:start], source[start:]
            expected = 2 if before.startswith(('needhand =', 'check_for_repeats =')) else 1
            self.assertEqual(wait.count(before), expected, before)
            with self.subTest(control=before), self.assertRaises(AssertionError):
                verify_wait_contract(prefix + wait.replace(before, after))

    def test_player_authority_optout_cadence_save_and_prone_unchanged(self):
        # Focus on the contracts this suite owns, not whole-file historical
        # parity: independently tested precision movement extends this module.
        source = read(HUMAN)
        for contract in (
            'owner && client == owner && owner.mob == src && owner.canmove && owner.moving',
            'if (!enabled && (step_x || step_y))',
            'human_subtile_transaction || human_subtile_pulse || subtile_pull_ownership.owners[src]',
            'return human_subtile_pull_travel(n, direct, deadline)',
            'T.initial_prone = prone',
            'T.initial_lying = lying',
            'T.wait_paid_interval()',
        ):
            self.assertIn(contract, source)
        # Saves are tile-only and never stop a walking body: no offset capsule
        # is exported, and movement offsets are always runtime-only.
        save = source.split('/mob/living/human/before_save()', 1)[1].split('/mob/living/human/proc/human_subtile_destination_clear', 1)[0]
        self.assertNotIn('human_subtile_position = human_subtile_snapshot()', save)
        self.assertNotIn('human_subtile_transaction.cancelled = TRUE', save)
        self.assertIn('human_subtile_position = null', save)
        runtime = source.split('/mob/living/human/persistence_runtime_var(key)', 1)[1].split('/mob/living/human/proc/human_subtile_prepare_import', 1)[0]
        self.assertIn('\tif (key == "step_x" || key == "step_y") return TRUE\n', runtime)
        self.assertNotIn('#ifdef', runtime)


    def test_atlas_and_focus_paths_are_not_rewritten(self):
        verify_focus_contract({path: read(path) for path in (ATLAS, BROWSER, SKIN)})

    def test_focus_contract_rejects_active_ui_and_broken_close_mutations(self):
        sources = {path: read(path) for path in (ATLAS, BROWSER, SKIN)}
        controls = (
            (ATLAS, '\tviewer.client.atlas_last_request = world.time',
             '\tviewer.set_using_object(src)\n\tviewer.client.atlas_last_request = world.time'),
            (ATLAS, '\tviewer.client.atlas_last_request = world.time',
             '\twinset(viewer, null, "focus=1")\n\tviewer.client.atlas_last_request = world.time'),
            (BROWSER, 'var/window_options = "focus=0;', 'var/window_options = "focus=1;'),
            (BROWSER, 'open(var/use_onclose = TRUE)', 'open(var/use_onclose = FALSE)'),
            (BROWSER, 'onclose(user, window_id, ref)', 'onclose(user, window_id, null)'),
            (BROWSER, 'browse(null, "window=[window_id]")', 'browse(null, "window=wrong")'),
            (BROWSER, 'Topic("close=1", list("close"="1"), hsrc)', 'Topic("close=0", list("close"="0"), hsrc)'),
            (BROWSER, 'mob.unset_using_object()', 'mob.set_using_object(src)'),
            (SKIN, 'mainwindow.macro=macro input.focus=true', 'mainwindow.macro=macro input.focus=false'),
            (SKIN, 'mainwindow.macro=hotkeymode mapwindow.map.focus=true', 'mainwindow.macro=hotkeymode mapwindow.map.focus=false'),
        )
        for path, before, after in controls:
            self.assertEqual(sources[path].count(before), 1, before)
            changed = dict(sources, **{path: sources[path].replace(before, after, 1)})
            with self.subTest(path=path, control=before), self.assertRaises(AssertionError):
                verify_focus_contract(changed)

    def test_scoped_contracts_allow_unrelated_procedure_and_recipe_content_changes(self):
        stack = read(STACK)
        self.assertEqual(stack.count('Amount Left:'), 1)
        catalog = 'else if (recipe.result_type == /obj/item/stack/money/silvercoin)\n\t\tproduced = 10'
        self.assertEqual(stack.count(catalog), 1)
        stack = stack.replace(catalog, catalog.replace('produced = 10', 'produced = 12'))
        verify_stack_contract(stack.replace('Amount Left:', 'Stock Remaining:') + '\n/obj/item/stack/proc/unrelated_ui_probe()\n\treturn\n')
        verify_wait_contract(read(WAIT) + '\n/proc/unrelated_wait_probe()\n\treturn\n')
        sources = {path: read(path) for path in (ATLAS, BROWSER, SKIN)}
        self.assertIn('Full web atlas', sources[ATLAS])
        sources[ATLAS] = sources[ATLAS].replace('Full web atlas', 'Complete web reference')
        sources[ATLAS] += '\n/proc/unrelated_atlas_probe()\n\treturn\n'
        sources[BROWSER] += '\n/proc/unrelated_browser_probe()\n\treturn\n'
        verify_focus_contract(sources)



if __name__ == '__main__':
    unittest.main(verbosity=2)
