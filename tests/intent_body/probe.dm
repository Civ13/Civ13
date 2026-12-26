// Full-source probe: what intent does with the body
// (code/game/mob/living/carbon/human/intent_body.dm). Walking into someone,
// resisting a grab, and a weapon in the hand on each intent.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/intent_body_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/intent_body_probe/New()
	map = src

/turf/floor/plating/intent_body_probe

var/intent_body_probe_checks = 0
var/intent_body_runtime = null

/world/Error(exception/e)
	if (!intent_body_runtime)
		intent_body_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/intent_body_assert(ok, label)
	intent_body_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/intent_body_actor(tx, ty, name)
	var/mob/living/human/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.real_name = name
	H.name = name
	H.mood_modifier = 1
	H.stats["strength"] = list(100, 100)
	H.stats["dexterity"] = list(100, 100)
	H.stats["stamina"] = list(100, 100)
	return H

// Fresh, standing and free, with this intent.
/proc/intent_body_reset(mob/living/human/H, intent)
	for (var/obj/item/weapon/grab/G in H.grabbed_by)
		qdel(G)
	for (var/obj/item/I in list(H.l_hand, H.r_hand))
		qdel(I)
	H.SetWeakened(0)
	H.SetStunned(0)
	H.lying = FALSE
	H.canmove = TRUE
	for (var/stat in list("strength", "dexterity", "stamina")) // dodging trains dexterity
		H.stats[stat] = list(100, 100)
	H.next_body_bump = 0
	H.next_hold_ground = 0
	H.next_sprint_collision = 0
	H.slip_past_ref = null
	H.a_intent = intent
	H.targeted_organ = "chest"
	if (H.getBruteLoss() || H.stat)
		H.revive()

/proc/intent_body_grab(mob/living/human/by, mob/living/human/of, state)
	var/obj/item/weapon/grab/G = new(by, of)
	by.put_in_active_hand(G)
	G.synch()
	G.state = state
	return G

/proc/intent_body_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/intent_body_probe

	var/mob/living/human/A = intent_body_actor(5, 5, "Alice")
	var/mob/living/human/B = intent_body_actor(6, 5, "Bob")

	// Walking into someone. TRUE from intent_bump means nobody is pushed.
	intent_body_reset(A, I_GRAB)
	intent_body_reset(B, I_HELP)
	intent_body_assert(!A.intent_bump(B), "ordinary_push_stays")
	B.a_intent = I_GRAB
	intent_body_assert(A.intent_bump(B) && B.stats["stamina"][1] < 100, "held_ground_stops_push_and_costs")
	var/after = B.stats["stamina"][1]
	intent_body_assert(A.intent_bump(B) && B.stats["stamina"][1] == after, "held_ground_paid_once_a_second")
	B.stats["stamina"] = list(1, 100)
	intent_body_assert(!A.intent_bump(B), "winded_person_gives_way")
	B.stats["stamina"] = list(100, 100)
	B.lying = TRUE
	intent_body_assert(!B.holding_ground(), "lying_person_holds_no_ground")

	var/through = 0
	var/staggered = 0
	for (var/i in 1 to 200)
		intent_body_reset(A, I_HARM)
		intent_body_reset(B, I_GRAB)
		if (!A.intent_bump(B))
			through++
		intent_body_reset(A, I_HARM)
		intent_body_reset(B, I_HELP)
		intent_body_assert(!A.intent_bump(B), "shoulder_moves_free_person")
		if (B.stats["stamina"][1] < 100)
			staggered++
	intent_body_assert(through > 40 && through < 120, "shoulder_against_held_ground [through]")
	intent_body_assert(staggered > 20 && staggered < 90, "shoulder_staggers [staggered]")

	var/slipped = 0
	for (var/i in 1 to 200)
		intent_body_reset(A, I_DISARM)
		intent_body_reset(B, I_HARM)
		intent_body_assert(!A.swap_passable(B), "no_way_through_first")
		intent_body_assert(A.intent_bump(B), "disarm_never_pushes")
		if (A.slipping_past(B))
			slipped++
			intent_body_assert(A.swap_passable(B) && B.swap_passable(A), "slip_opens_the_way")
			A.slip_past_until = 0
			intent_body_assert(!A.slipping_past(B), "slip_ends_when_clear")
			A.slip_past_ref = "\ref[B]"
			A.forceMove(B.loc)
			intent_body_assert(A.slipping_past(B), "slip_lasts_while_overlapping")
			A.forceMove(locate(5, 5, 1))
	intent_body_assert(slipped > 90 && slipped < 150, "slip_odds [slipped]")

	var/list/knocked = list(0, 0)
	for (var/i in 1 to 400)
		for (var/held in 1 to 2)
			intent_body_reset(A, I_HELP)
			intent_body_reset(B, held == 2 ? I_GRAB : I_HELP)
			A.m_intent = "walk"
			A.dir = EAST
			A.start_sprint(FALSE)
			A.sprint_collide(B)
			if (B.weakened > 0)
				knocked[held]++
	intent_body_assert(knocked[2] < knocked[1] * 0.75, "held_ground_against_sprint [knocked[1]] [knocked[2]]")

	// Resisting a firm grab, by intent.
	var/list/freed = list(I_HELP = 0, I_HARM = 0, I_DISARM = 0, I_GRAB = 0)
	var/loosened = 0
	var/hurt = 0
	var/grabbed_back = 0
	for (var/i in 1 to 400)
		for (var/intent in freed)
			intent_body_reset(A, I_GRAB)
			intent_body_reset(B, intent)
			var/obj/item/weapon/grab/G = intent_body_grab(A, B, GRAB_AGGRESSIVE)
			B.resist_grab()
			if (QDELETED(G))
				freed[intent]++
			else if (intent == I_HARM && G.state == GRAB_PASSIVE)
				loosened++
			if (intent == I_HARM && A.getBruteLoss() > 0)
				hurt++
			if (intent == I_HELP || intent == I_DISARM)
				intent_body_assert(!A.getBruteLoss(), "only_harm_strikes")
			if (intent == I_GRAB && A.grabbed_by.len)
				grabbed_back++
	intent_body_assert(freed[I_DISARM] > freed[I_HELP] && freed[I_HELP] > freed[I_HARM], "resist_odds [json_encode(freed)]")
	intent_body_assert(freed[I_HELP] > 45 && freed[I_HELP] < 110, "help_keeps_old_odds [freed[I_HELP]]")
	intent_body_assert(loosened > 60 && hurt > 200, "harm_strikes_and_loosens [loosened] [hurt]")
	intent_body_assert(!freed[I_GRAB] && grabbed_back > 140 && grabbed_back < 260, "grab_grabs_back [grabbed_back]")
	intent_body_reset(A, I_GRAB)
	intent_body_reset(B, I_GRAB)
	var/obj/item/weapon/grab/loose = intent_body_grab(A, B, GRAB_PASSIVE)
	intent_body_grab(B, A, GRAB_PASSIVE)
	B.resist_grab()
	intent_body_assert(QDELETED(loose), "holding_them_already_breaks_free")

	// A weapon in the hand.
	var/list/hits = list(I_HELP = 0, I_HARM = 0, I_DISARM = 0)
	for (var/kind in list(/obj/item/weapon/material/sword/gladius, /obj/item/weapon/melee/classic_baton/club, /obj/item/weapon/material/spear))
		for (var/i in 1 to 60)
			for (var/intent in hits)
				intent_body_reset(A, intent)
				intent_body_reset(B, I_HELP)
				B.forceMove(locate(6, 5, 1))
				var/obj/item/W = new kind(A)
				A.put_in_active_hand(W)
				W.attack(B, A, A.resolve_attack_zone(B, W, COMBAT_ATTACK_WEAPON))
				if (B.getBruteLoss() > 0)
					hits[intent]++
				if (intent == I_HELP)
					intent_body_assert(!B.getBruteLoss() && B.x == 6, "help_never_strikes [kind]")
				if (intent == I_DISARM)
					for (var/zone in list("head", "chest", "groin"))
						var/obj/item/organ/external/part = B.get_organ(zone)
						intent_body_assert(!part.brute_dam, "takedown_spares_[zone] [kind]")
					for (var/zone in list("l_leg", "r_leg"))
						var/obj/item/organ/external/part = B.get_organ(zone)
						intent_body_assert(part && !part.is_stump() && !(part.status & ORGAN_ARTERY_CUT), "takedown_keeps_limb [kind]")
	intent_body_assert(hits[I_HARM] > 40 && hits[I_DISARM] > 30, "harm_and_disarm_strike [json_encode(hits)]")
	intent_body_reset(B, I_HELP)
	B.forceMove(locate(6, 5, 1))

	// Where a takedown aims, and what it does.
	intent_body_reset(A, I_DISARM)
	intent_body_assert(A.takedown_zone(B, "l_foot") == "l_foot", "aimed_limb_stands")
	A.a_intent = I_HARM
	intent_body_assert(A.takedown_zone(B, "head") == "head", "harm_keeps_its_aim")
	A.a_intent = I_DISARM
	for (var/i in 1 to 30)
		intent_body_assert(A.takedown_zone(B, "head") in list("l_leg", "r_leg"), "unarmed_target_legs")
	var/obj/item/organ/external/leg = B.get_organ("l_leg")
	leg.dislocated = 1
	for (var/i in 1 to 30)
		intent_body_assert(A.takedown_zone(B, "chest") == "r_leg", "goes_for_the_good_leg")
	leg.dislocated = 0
	B.put_in_r_hand(new /obj/item/weapon/wrench(B))
	for (var/i in 1 to 30)
		intent_body_assert(A.takedown_zone(B, "random") in list("r_hand", "r_arm"), "armed_target_weapon_arm")
	var/list/lost = list(0, 0)
	var/tripped = 0
	for (var/i in 1 to 300)
		for (var/held in 1 to 2)
			intent_body_reset(B, held == 2 ? I_GRAB : I_HELP)
			B.put_in_r_hand(new /obj/item/weapon/wrench(B))
			B.takedown_hit(A, null, "r_arm", 0)
			if (!B.r_hand)
				lost[held]++
		for (var/obj/item/weapon/wrench/dropped in B.loc)
			qdel(dropped)
		B.takedown_hit(A, null, "l_leg", 0)
		if (B.weakened > 0)
			tripped++
	intent_body_assert(lost[1] > 70 && lost[1] < 140 && lost[2] < lost[1], "takedown_disarms [json_encode(lost)]")
	intent_body_assert(tripped > 55 && tripped < 130, "takedown_trips [tripped]")

	// A gun: help keeps it down, disarm strikes with it instead of shooting.
	for (var/intent in list(I_HELP, I_DISARM))
		intent_body_reset(A, intent)
		intent_body_reset(B, I_HELP)
		var/obj/item/weapon/gun/projectile/pistol/P = new(A)
		A.put_in_active_hand(P)
		var/rounds = P.has_next_projectile()
		P.attack(B, A, A.resolve_attack_zone(B, P, COMBAT_ATTACK_WEAPON))
		intent_body_assert(P.has_next_projectile() == rounds, "gun_not_fired_on_[intent]")

/world/New()
	OpenPort("none")
	var/error = null
	try
		intent_body_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && intent_body_runtime)
		error = intent_body_runtime
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = intent_body_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
