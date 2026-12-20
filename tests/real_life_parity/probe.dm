// Full-source probe: real-life parity on persistent worlds
// (faction_door_parity.dm, hazard_knowledge.dm, strait_boom.dm). A faction
// door there opens by its lock and keys, not membership; members from before
// the lock find their key once and later members don't; traps spare only who
// knows where they are; a boom winch works by its key. On a round map the
// old team rules still hold.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/real_life_parity_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/real_life_parity_probe
	persistence = TRUE

/obj/map_metadata/real_life_parity_probe/New()
	map = src

/turf/floor/plating/real_life_parity_probe

var/real_life_parity_probe_checks = 0
var/real_life_parity_runtime = null

/world/Error(exception/e)
	if (!real_life_parity_runtime)
		real_life_parity_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/real_life_parity_assert(ok, label)
	real_life_parity_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/real_life_parity_actor(tx, ty, name, civ = "none", account = null)
	var/mob/living/human/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.real_name = name
	H.name = name
	H.hand = 0
	H.a_intent = I_HELP
	H.civilization = civ
	H.persistence_owner_ckey = account
	return H

/proc/real_life_parity_held_key(mob/living/human/H)
	for (var/obj/item/weapon/key/K in list(H.l_hand, H.r_hand))
		return K
	return null

/proc/real_life_parity_probe_run()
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
	map = new /obj/map_metadata/real_life_parity_probe
	real_life_parity_assert(real_life_parity_world(), "persistent_world_is_parity")

	// ---- faction door, built before the change ----
	var/mob/living/human/member = real_life_parity_actor(5, 4, "Old Member", "Reds", "oldmember")
	var/mob/living/human/outsider = real_life_parity_actor(5, 3, "Outsider", "Blues", "outsider")
	map.faction_roster_add("Reds", "oldmember")
	var/obj/structure/simple_door/key_door/faction_door/D = new(locate(5, 5, 1))
	D.faction = "Reds"
	D.name = "Reds's Door"
	real_life_parity_assert(!D.membership_door(), "no_membership_lock_on_persistent_world")
	D.after_load()
	real_life_parity_assert(D.door_lock && D.door_lock.locked && D.door_lock.keyed(), "old_door_gets_a_locked_warded_lock")
	real_life_parity_assert(D.parity_lock_fitted_at >= world.realtime - 10, "old_door_records_when")
	real_life_parity_assert(!D.door_hand_locked(member) && !D.door_locked_against(member), "membership_no_longer_decides")
	real_life_parity_assert(!lock_hand_access(D, member, TRUE) && !lock_hand_access(D, outsider, TRUE), "locked_against_member_and_outsider_alike")
	real_life_parity_assert(!D.door_route_passable(outsider), "outsider_route_blocked")
	real_life_parity_assert(!host_has_other_lock(D), "takes_fitted_locks")

	// The member from before finds their key once; the outsider gets none.
	real_life_parity_assert(D.parity_old_member_key(member), "old_member_finds_key")
	var/obj/item/weapon/key/K = real_life_parity_held_key(member)
	real_life_parity_assert(K && D.door_lock.matching_key(K), "old_member_key_fits")
	real_life_parity_assert(!D.parity_old_member_key(member), "old_member_key_only_once")
	real_life_parity_assert(!D.parity_old_member_key(outsider) && !real_life_parity_held_key(outsider), "outsider_gets_no_key")

	// Someone who joins after the lock went in gets none either.
	var/mob/living/human/newcomer = real_life_parity_actor(6, 4, "Newcomer", "Reds", "newcomer")
	map.faction_roster_add("Reds", "newcomer")
	var/list/roster = map.faction_roster("Reds")
	var/list/row = roster["newcomer"]
	row[1] = D.parity_lock_fitted_at + 36000 // an hour on: realtime is a float, so a small step would round away
	real_life_parity_assert(!D.parity_old_member_key(newcomer) && !real_life_parity_held_key(newcomer), "later_member_gets_no_key")

	// Handing the key over is how anyone else gets in.
	member.drop_from_inventory(K)
	outsider.put_in_hands(K)
	real_life_parity_assert(D.door_lock.matching_key(real_life_parity_held_key(outsider)), "handed_key_works_for_anyone")

	// A door built now: open lock keyed on the builder's side, two keys.
	var/mob/living/human/builder = real_life_parity_actor(8, 4, "Builder", "Reds", "builder")
	var/obj/structure/simple_door/key_door/faction_door/B = new(locate(8, 5, 1))
	B.faction = "Reds"
	B.parity_lock_fitted_at = -1
	B.after_load()
	real_life_parity_assert(!B.door_lock, "built_door_waits_for_builder")
	real_life_parity_assert(B.parity_fit_lock(builder, FALSE) && !B.door_lock.locked, "built_door_lock_open")
	real_life_parity_assert(host_lock_side(B, B.door_lock, builder) == "key", "built_door_keyed_on_builder_side")
	real_life_parity_assert(B.parity_hand_key(builder) && B.door_lock.matching_key(real_life_parity_held_key(builder)), "builder_key_fits")
	real_life_parity_assert(!B.parity_old_member_key(builder), "built_door_no_old_member_keys")

	// ---- traps ----
	var/mob/living/human/setter = real_life_parity_actor(2, 2, "Setter", "Reds", "setter")
	var/mob/living/human/comrade = real_life_parity_actor(10, 10, "Comrade", "Reds", "comrade")
	var/obj/structure/mechanism/pressure_plate/P = new(locate(2, 3, 1))
	P.set_owner(setter)
	P.hazard_learn(setter)
	real_life_parity_assert(!P.presses(setter), "setter_steps_around_plate")
	real_life_parity_assert(P.presses(comrade), "same_faction_stranger_presses_plate")
	real_life_parity_assert(P.presses(outsider), "outsider_presses_plate")
	P.hazard_learn(comrade)
	real_life_parity_assert(!P.presses(comrade), "shown_comrade_steps_around")

	var/obj/structure/tripwire_alarm/T = new(locate(3, 3, 1))
	T.set_owner(setter)
	real_life_parity_assert(!T.is_friend(setter) && !T.is_friend(comrade), "tripwire_knows_nobody_by_name")
	T.after_load()
	real_life_parity_assert(T.is_friend(setter) && !T.is_friend(comrade), "old_tripwire_setter_knows")

	var/obj/structure/stone_age_trap/pit/pit = new(locate(4, 3, 1))
	pit.dug_by(setter)
	real_life_parity_assert(pit.knows_pit(setter) && !pit.knows_pit(comrade), "pit_known_by_digger_not_faction")

	// ---- boom winch ----
	var/obj/structure/strait_winch/W = new(locate(10, 2, 1))
	W.owner_ckey = "builder"
	W.owner_civ = "Reds"
	W.winch_key_code = 424242
	W.winch_key_given = TRUE
	real_life_parity_assert(!W.owns(comrade), "winch_ignores_faction")
	var/obj/item/weapon/key/warded/WK = new(get_turf(comrade))
	WK.code = 424242
	comrade.put_in_hands(WK)
	real_life_parity_assert(W.owns(comrade), "winch_works_by_key")

	// ---- mooring buoy ----
	var/obj/structure/buoy/mooring/M = new(locate(11, 11, 1))
	M.owner_ckey = "builder"
	M.owner_name = "Builder"
	M.mooring_key_code = 515151
	M.mooring_key_given = TRUE
	real_life_parity_assert(!M.mooring_key_held(comrade), "mooring_needs_its_key")
	var/obj/item/weapon/key/warded/MK = new(get_turf(outsider))
	MK.code = 515151
	outsider.drop_from_inventory(K)
	outsider.put_in_hands(MK)
	real_life_parity_assert(M.mooring_key_held(outsider), "mooring_key_works_for_anyone")

	// ---- party train door ----
	var/obj/structure/simple_door/party_train/TD = new(locate(11, 6, 1))
	TD.parity_fit_lock()
	real_life_parity_assert(!TD.party_door() && TD.door_lock && TD.door_lock.locked && TD.door_lock.is_combination(), "train_door_gets_combination_lock")
	real_life_parity_assert(length(TD.door_lock.combo) == 4, "train_door_combination_set")
	real_life_parity_assert(!TD.door_hand_locked(outsider) && !TD.canOpen(outsider), "train_door_shut_by_lock_not_party")
	real_life_parity_assert(!host_has_other_lock(TD), "train_door_takes_fitted_locks")
	TD.door_lock.locked = FALSE
	real_life_parity_assert(TD.canOpen(outsider), "unlocked_train_door_opens_for_anyone")

	// ---- round map: team rules unchanged ----
	map.persistence = FALSE
	real_life_parity_assert(D.membership_door(), "round_map_membership_door")
	real_life_parity_assert(!D.door_hand_locked(newcomer) && D.door_hand_locked(outsider), "round_map_admits_members_only")
	real_life_parity_assert(!P.presses(comrade) || P.hazard_known(comrade), "round_map_plate_spares_side")
	var/obj/structure/mechanism/pressure_plate/P2 = new(locate(6, 8, 1))
	P2.set_owner(setter)
	real_life_parity_assert(!P2.presses(newcomer) && P2.presses(outsider), "round_map_plate_by_side")
	real_life_parity_assert(W.owns(comrade) && W.owns(newcomer), "round_map_winch_by_civ")
	real_life_parity_assert(TD.party_door(), "round_map_party_door")

/world/New()
	OpenPort("none")
	var/error = null
	try
		real_life_parity_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && real_life_parity_runtime)
		error = real_life_parity_runtime
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = real_life_parity_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
