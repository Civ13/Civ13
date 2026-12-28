#include "action_contract_probe.dm"
#include "bed_settling_probe.dm"
#include "inactive_slot_probe.dm"
#include "faction_order_probe.dm"
#include "inactive_work_probe.dm"
#include "sharded_slot_probe.dm"
#include "sharded_study_probe.dm"
#include "sharded_workshop_probe.dm"
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/observe_failures = 0
var/observe_checks = 0
var/observe_runtime_error = FALSE
/obj/map_metadata/observe_probe/New()
	return
/obj/map_metadata/observe_probe/uses_durable_metadata()
	return bed_fixture || inactive_slot_fixture || ..()
/proc/observe_check(condition, label)
	observe_checks++
	if (!condition)
		observe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	observe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/observe_probe
		if (!all_species.len)
			makeDatumRefLists()
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		if (fexists("inactive-work-only"))
			observe_inactive_work_orders()
		else if (fexists("custody-region"))
			observe_sharded_slot_jobs(trim(file2text("custody-region")))
		else
			observe_change_checks()
			observe_maintenance_checks()
			observe_prompt_checks()
			observe_sound_checks()
			observe_queue_checks()
			observe_action_contract_checks()
			observe_disconnect_protection_checks()
			observe_verified_handover()
			observe_view_checks()
			if (!fexists("memory-slots.sav"))
				observe_inactive_slot_jobs()
				observe_bed_settling_checks()
			observe_memory_slots()
	catch(var/exception/e)
		observe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("checks" = observe_checks, "failures" = observe_failures, "runtime_error" = observe_runtime_error)), "result.json")
	del(world)

/proc/observe_character(x, y, name)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.name = name
	var/datum/agent_character/C = new
	C.body = H
	C.owner_agent = "probe"
	agent_characters[H] = C
	return C

/proc/observe_identity()
	var/static/datum/agent_identity/A
	if (!A)
		A = new
		A.name = "probe"
		A.scopes = list("characters")
		agent_control.reload() // no config file: queued steps look their agent up here
		agent_control.agents[A.name] = A
	return A

/proc/observe_call(proc_name, datum/agent_character/C, list/req)
	req["character"] = agent_ref(C.body)
	try
		switch (proc_name)
			if ("observe")
				return agent_control.act_character_observe(observe_identity(), req)
			if ("queue")
				return agent_control.act_character_queue(observe_identity(), req)
			if ("act")
				return agent_control.act_character_act(observe_identity(), req)
			if ("step")
				return agent_control.perform_step(observe_identity(), C, req, TRUE)
			if ("view")
				return agent_control.act_character_view(observe_identity(), req)
	catch(var/exception/e)
		return "[e.desc || e.name]"

/proc/observe_refs(list/rows)
	var/list/out = list()
	for (var/list/row in rows)
		out += row["ref"]
	return out

/proc/observe_maintenance_checks()
	var/datum/agent_character/C = observe_character(9, 9, "Home Probe")
	var/mob/living/human/H = C.body
	var/prior_map_id = map.ID
	map.ID = "home_probe"
	var/obj/structure/oven/fireplace/F = new(locate(10, 9, 1))
	F.fuel = 0.25
	var/list/result = observe_call("observe", C, list())
	observe_check(islist(result) && !result["memory_identity"], "an unregistered body has no durable memory identity")
	H.persistence_owner_ckey = agent_account_for(C.owner_agent)
	result = observe_call("observe", C, list())
	var/list/identity = result["memory_identity"]
	observe_check(identity?["region"] == "home_probe" && length(identity?["character"]) == 32 && identity["character"] != H.persistence_owner_ckey, "controlled own body has a scoped opaque identity")
	for (var/list/row in result["nearby"])
		if (row["ref"] == agent_ref(F))
			observe_check(row["burn_minutes_estimate"] == 2 && row["burn_minutes_estimate"] == F.burn_minutes_estimate(), "visible fuel estimate matches ordinary examine")
			break
	var/visible_fire = (agent_ref(F) in observe_refs(result["nearby"]))
	observe_check(visible_fire, "campfire is in normal view")
	H.persistence_owner_ckey = "@2other"
	result = observe_call("observe", C, list())
	observe_check(islist(result) && !result["memory_identity"], "a different account cannot supply this agent's durable identity")
	map.ID = prior_map_id
	qdel(F)
	qdel(H)

/// Reads the public observation key for a body already controlled by the fixture agent.
/proc/observe_memory_identity(datum/agent_character/C)
	var/list/result = observe_call("observe", C, list())
	return islist(result) ? result["memory_identity"] : null

/// Exercises slot and incarnation boundaries with production observation and save codecs.
/proc/observe_memory_slots()
	var/account = agent_account_for(observe_identity().name)
	var/save_path = "memory-slots.sav"
	var/prior_map_id = map.ID
	map.ID = "home_probe"
	map_storage.clear_bookkeeping()
	if (fexists(save_path))
		// This path runs in a new DreamDaemon. Only the saved bodies and
		// opaque expected receipts survive the first process.
		var/savefile/F = new(save_path)
		for (var/slot in 1 to 2)
			var/entry
			var/expected
			F["/slot[slot]"] >> entry
			F["/identity[slot]"] >> expected
			var/mob/living/human/H = map_storage.Load_Entry(F, entry, starting_loc = locate(8 + slot, 8, 1))
			H.after_load()
			var/datum/agent_character/C = new
			C.body = H
			C.owner_agent = observe_identity().name
			agent_characters[H] = C
			var/list/identity = observe_memory_identity(C)
			observe_check(H.persistence_owner_ckey == owner_key_for(account, slot) && expected && identity?["character"] == expected, "a daemon restart keeps slot [slot]'s opaque memory identity")
		map.ID = prior_map_id
		return

	var/datum/agent_character/first = observe_character(9, 8, "Same Name")
	var/datum/agent_character/second = observe_character(10, 8, "Same Name")
	var/mob/living/human/H1 = first.body
	var/mob/living/human/H2 = second.body
	H1.real_name = "Same Name"
	H2.real_name = "Same Name"
	H1.take_persistence_ownership(owner_key_for(account, 1))
	H2.take_persistence_ownership(owner_key_for(account, 2))
	var/list/one = observe_memory_identity(first)
	var/list/two = observe_memory_identity(second)
	observe_check(one?["character"] && two?["character"] && one["character"] != two["character"], "two durable slots under one agent have distinct memory identities")
	var/second_incarnation = H2.agent_memory_incarnation
	H2.agent_memory_incarnation = H1.agent_memory_incarnation
	var/list/with_shared_incarnation = observe_memory_identity(second)
	observe_check(with_shared_incarnation?["character"] && with_shared_incarnation["character"] != one?["character"], "the owner slot separates identical incarnation values")
	H2.agent_memory_incarnation = second_incarnation
	observe_check(one?["character"] != H1.agent_memory_incarnation && two?["character"] != H2.agent_memory_incarnation && !findtext(json_encode(two), H2.persistence_owner_ckey), "observations emit neither the owner slot nor the internal incarnation")

	var/savefile/F = new(save_path)
	F["/format_version"] << 2
	map_storage.saving_z = 1
	var/entry1 = map_storage.BuildVarDirectory(F, H1, 1)
	var/entry2 = map_storage.BuildVarDirectory(F, H2, 1)
	F["/slot1"] << entry1
	F["/slot2"] << entry2
	F["/identity1"] << one?["character"]
	F["/identity2"] << two?["character"]
	F.Flush()

	var/datum/agent_character/replacement = observe_character(11, 8, "Same Name")
	var/mob/living/human/reborn = replacement.body
	reborn.take_persistence_ownership(owner_key_for(account, 1))
	var/list/replacement_identity = observe_memory_identity(replacement)
	observe_check(replacement_identity?["character"] && replacement_identity["character"] != one?["character"], "a new life in slot one has separate memory")
	observe_check(!observe_memory_identity(first), "the old body loses its memory identity when ownership moves")
	var/list/travel = region_travel_decode(H2.region_travel_payload(list()))
	observe_check(travel?["agent_memory_incarnation"] && travel["agent_memory_incarnation"] == H2.agent_memory_incarnation, "the region codec carries the opaque incarnation for the same owned body")
	map.ID = prior_map_id

/proc/observe_change_checks()
	var/datum/agent_character/C = observe_character(10, 10, "Watcher")
	var/obj/item/weapon/material/spear/spear = new(locate(12, 10, 1))
	var/list/first = observe_call("observe", C, list())
	observe_check(islist(first) && first["rev"] && !("changes_since" in first), "a first observe is a full list with a rev")
	observe_check(islist(first) && (agent_ref(spear) in observe_refs(first["nearby"])), "the spear is listed")
	var/list/same = observe_call("observe", C, list("since_rev" = first["rev"]))
	observe_check(islist(same) && same["changes_since"] == first["rev"] && !length(same["nearby"]) && !length(same["nearby_removed"]), "nothing changed: an empty change list")
	observe_check(islist(same) && same["nearby_unchanged"] >= 1, "unchanged rows are counted ([islist(same) ? same["nearby_unchanged"] : same])")
	observe_call("step", C, list("do" = "move", "dir" = "north"))
	var/list/moved = observe_call("observe", C, list("since_rev" = same["rev"]))
	observe_check(islist(moved) && !length(moved["nearby"]), "walking does not mark everything changed ([islist(moved) ? json_encode(moved["nearby"]) : moved])")
	var/obj/item/weapon/material/spear/second = new(locate(9, 11, 1))
	qdel(spear)
	var/list/changed = observe_call("observe", C, list("since_rev" = moved["rev"]))
	observe_check(islist(changed) && observe_refs(changed["nearby"]) ~= list(agent_ref(second)), "a new object is listed as changed")
	observe_check(islist(changed) && (agent_ref(spear) in changed["nearby_removed"]), "a removed object is listed in nearby_removed")
	var/list/stale = observe_call("observe", C, list("since_rev" = first["rev"]))
	observe_check(islist(stale) && !("changes_since" in stale) && length(stale["nearby"]), "an old baseline gives the full list")
	agent_characters -= C.body
	qdel(C.body)

/proc/observe_prompt_checks()
	var/datum/agent_character/C = observe_character(20, 20, "Asked")
	var/answer = WWinput(C.body, "Dig what?", "Shovel", "Pit", list("Tunnel", "Pit"))
	observe_check(answer == "Pit", "an unanswered prompt takes the default ([answer])")
	var/list/seen = observe_call("observe", C, list())
	var/list/prompts = islist(seen) ? seen["prompts"] : null
	observe_check(length(prompts) == 1 && prompts[1]["choices"] ~= list("Tunnel", "Pit") && prompts[1]["took"] == "Pit" && prompts[1]["text"] == "Dig what?", "observe lists the prompt, its choices and what was taken ([json_encode(prompts)])")
	C.pending_choice = "Tunnel"
	C.pending_choice_until = world.time + 10
	answer = WWinput(C.body, "Dig what?", "Shovel", "Pit", list("Tunnel", "Pit"))
	var/list/after = observe_call("observe", C, list("prompt_since" = seen["last_prompt"]))
	observe_check(answer == "Tunnel" && islist(after) && !length(after["prompts"]), "a prompt the step answered is not listed")
	WWinput(C.body, "How many?", "Count", null, "num")
	after = observe_call("observe", C, list("prompt_since" = after["last_prompt"]))
	observe_check(islist(after) && length(after["prompts"]) == 1 && after["prompts"][1]["kind"] == "num" && isnull(after["prompts"][1]["took"]), "a number prompt without a default records its kind and no answer")
	agent_characters -= C.body
	qdel(C.body)

/proc/observe_sound_checks()
	var/datum/agent_character/C = observe_character(5, 25, "Listener")
	var/mob/living/human/H = C.body
	playsound(locate(8, 25, 1), 'sound/effects/Explosion1.ogg', 80)
	playsound(locate(6, 25, 1), "grassfootsteps", 40)
	var/list/heard = observe_call("observe", C, list())
	var/list/sounds = islist(heard) ? heard["sounds"] : null
	observe_check(length(sounds) == 1 && lowertext(sounds[1]["sound"]) == "explosion1" && sounds[1]["dx"] == 3 && sounds[1]["dy"] == 0 && sounds[1]["volume"] == 80 && sounds[1]["kind"] == "explosion", "a nearby sound is heard with its offset and kind ([json_encode(sounds)])")
	var/list/steps = observe_call("observe", C, list("footsteps" = TRUE))
	observe_check(islist(steps) && length(steps["sounds"]) == 2 && steps["sounds"][2]["footsteps"] && steps["sounds"][2]["kind"] == "footsteps", "footsteps are listed only when asked")
	playsound(locate(5, 25, 1), 'sound/effects/Explosion1.ogg', 80)
	var/list/later = observe_call("observe", C, list("sound_since" = heard["last_sound"]))
	observe_check(islist(later) && length(later["sounds"]) == 1, "sound_since returns only newer sounds")
	H.ear_deaf = 5
	playsound(locate(6, 25, 1), 'sound/effects/Explosion1.ogg', 80)
	var/list/deaf = observe_call("observe", C, list("sound_since" = later["last_sound"]))
	observe_check(islist(deaf) && !length(deaf["sounds"]), "a deafened character hears nothing")
	agent_characters -= C.body
	qdel(C.body)

/proc/observe_queue_checks()
	var/datum/agent_character/C = observe_character(25, 5, "Worker")
	var/mob/living/human/H = C.body
	var/list/queued = observe_call("queue", C, list("actions" = list(list("do" = "face", "dir" = "north", "repeat" = 3))))
	observe_check(islist(queued), "a repeat step is queued ([islist(queued) ? "ok" : queued])")
	sleep(10)
	var/list/seen = observe_call("observe", C, list())
	var/list/results = islist(seen) ? seen["queue"]["results"] : null
	observe_check(length(results) == 1 && results[1]["detail"] == "done x3", "a repeated step runs three times and is recorded once ([json_encode(results)])")
	var/obj/item/stack/material/wood/wood = new(get_turf(H))
	H.put_in_inactive_hand(wood)
	observe_call("queue", C, list("actions" = list(list("do" = "swap_hand", "repeat" = 5, "until" = list("holding" = "wood")))))
	sleep(10)
	seen = observe_call("observe", C, list("queue_since" = results[1]["id"]))
	results = islist(seen) ? seen["queue"]["results"] : null
	observe_check(length(results) == 1 && results[1]["detail"] == "done x1 (until met)" && H.get_active_hand() == wood, "until stops the repeats once it holds ([json_encode(results)])")
	var/bad = observe_call("queue", C, list("actions" = list(list("do" = "swap_hand", "repeat" = 31))))
	observe_check(istext(bad) && findtext(bad, "repeat must be"), "repeat is bounded ([bad])")
	bad = observe_call("queue", C, list("actions" = list(list("do" = "swap_hand", "until" = list("hunger" = 1)))))
	observe_check(istext(bad) && findtext(bad, "until takes"), "unknown until keys are refused ([bad])")
	var/obj/item/weapon/material/spear/spear = new(locate(26, 5, 1))
	var/result = observe_call("step", C, list("do" = "examine", "target" = agent_ref(spear), "expect_name" = "spear"))
	observe_check(islist(result), "expect_name passes when the name matches ([islist(result) ? "ok" : result])")
	result = observe_call("step", C, list("do" = "examine", "target" = agent_ref(spear), "expect_name" = "wolf"))
	observe_check(istext(result) && findtext(result, "target_changed"), "expect_name refuses a different object ([result])")
	agent_characters -= C.body
	qdel(C.body)

// A rig that only hides its owner's own picture, as one with moving pieces does.
/obj/effect/limb_rig/view_probe/New(loc, mob/M)
	owner = M
	take_over()

/// Returns the alpha a one-tile view shows C's body with, or null when the body is not in it.
/proc/observe_view_body_alpha(datum/agent_character/C)
	var/list/dump = agent_view_dump(C.body, 1)
	for (var/list/cell in dump["cells"])
		for (var/list/movable in cell[5])
			if (movable[4] == "[C.body.type]" && cell[1] == C.body.x && cell[2] == C.body.y)
				var/list/look = dump["appearances"][movable[1]]
				return look["alpha"]
	return null

/// Returns how many tiles of a one-tile view of C's body are missing or outside its region with the body at this offset.
/proc/observe_view_off(datum/agent_character/C, step_x, step_y)
	C.body.step_x = step_x
	C.body.step_y = step_y
	var/list/dump = agent_view_dump(C.body, 1)
	var/list/region = dump["region"]
	. = 9
	for (var/list/cell in dump["cells"])
		if (cell[1] >= region[1] && cell[1] <= region[3] && cell[2] >= region[2] && cell[2] <= region[4])
			.--
		else
			.++
	C.body.step_x = 0
	C.body.step_y = 0

/// Checks that the play-in-Discord page is sent exactly the tiles it shows, with the body at any offset.
/proc/observe_watch_checks(datum/agent_character/C)
	for (var/tilted in list(FALSE, TRUE))
		var/datum/discord_watch/civ13/W = new
		W.start_over()
		W.tilt(tilted)
		for (var/list/at in list(list(0, 0), list(-4, -14), list(4, 14), list(16, 16)))
			C.body.step_x = at[1]
			C.body.step_y = at[2]
			W.next_whole = 0
			var/list/want = block(locate(max(1, C.body.x - 7), max(1, C.body.y - W.rows), 1), locate(min(world.maxx, C.body.x + 7), min(world.maxy, C.body.y + W.rows), 1))
			var/list/got = W.look(C.body)
			observe_check(got.len == want.len && !length(want - got), "the Discord page ([tilted ? "tilted" : "flat"]) from [at[1]], [at[2]] gets every tile it shows and no other ([got.len] of [want.len])")
		qdel(W)
	C.body.step_x = 0
	C.body.step_y = 0

/proc/observe_view_checks()
	var/datum/agent_character/C = observe_character(15, 15, "Looker")
	var/obj/item/weapon/material/spear/spear = new(locate(16, 15, 1))
	// A runtime icon (as human bodies are): it travels as base64 DMI bytes.
	var/obj/tinted = new(locate(14, 15, 1))
	var/icon/I = new(spear.icon, spear.icon_state)
	I.Blend("#ff0000", ICON_MULTIPLY)
	tinted.icon = I
	var/list/head = observe_call("view", C, list("radius" = 3))
	observe_check(islist(head) && head["part"] == 1 && head["parts"] >= 1 && head["view"] == C.view_id, "a view starts with part 1 of parts ([islist(head) ? "[head["parts"]] parts, [head["bytes"]] bytes" : head])")
	if (!islist(head))
		return
	var/text = head["text"]
	for (var/n in 2 to head["parts"])
		var/list/part = observe_call("view", C, list("view" = head["view"], "part" = n))
		text += islist(part) ? part["text"] : ""
	observe_check(length(text) == head["bytes"], "the parts join into the whole dump")
	var/list/dump = json_decode(text)
	observe_check(dump["region"] ~= list(12, 12, 18, 18, 1) && dump["center"] ~= list(15, 15), "the region is the radius around the character")
	observe_check(length(dump["cells"]) == 49 && length(dump["appearances"]) > 3, "every seen tile has a cell ([length(dump["cells"])] cells, [length(dump["appearances"])] appearances)")
	var/named = 0
	var/inline = 0
	for (var/list/icon in dump["icons"])
		if (icon["source"])
			named++
		if (icon["base64"])
			inline++
	observe_check(named > 0 && inline > 0, "source icons are named by path, runtime icons sent inline ([named] named, [inline] inline)")
	var/found = FALSE
	for (var/list/cell in dump["cells"])
		for (var/list/movable in cell[5])
			if (movable[4] == "[C.body.type]")
				found = TRUE
	observe_check(found, "the character is in its own view")
	for (var/list/at in list(list(-4, -14), list(4, 14), list(-16, 0), list(16, 16)))
		observe_check(observe_view_off(C, at[1], at[2]) == 0, "a view from between tiles ([at[1]], [at[2]]) holds every tile of its region and no other")
	observe_watch_checks(C)
	var/at_rest = observe_view_body_alpha(C)
	var/obj/effect/limb_rig/view_probe/rig = new(null, C.body)
	observe_check(C.body.alpha == 0 && at_rest == 255 && observe_view_body_alpha(C) == 255, "somebody whose limbs move is still seen in a still view ([observe_view_body_alpha(C)])")
	rig.give_back()
	C.body.alpha = 90
	rig.take_over()
	observe_check(observe_view_body_alpha(C) == 90, "somebody half hidden stays so while their limbs move ([observe_view_body_alpha(C)])")
	rig.give_back()
	C.body.alpha = 255
	rig.owner = null
	qdel(rig)
	var/list/first_app = dump["appearances"][1]
	observe_check(islist(first_app) && !isnull(first_app["mouse_opacity"]), "appearances carry mouse_opacity for the undrawn check")
	observe_check(islist(dump["screen"]) && !length(dump["screen"]) && !dump["hud"], "a body without a player has no HUD in its view")
	text2file(text, "view.json")
	var/stale = observe_call("view", C, list("view" = head["view"] - 1, "part" = 1 + 1))
	observe_check(istext(stale) && findtext(stale, "view_gone"), "an old view id is refused ([stale])")
	agent_characters -= C.body
	qdel(C.body)
