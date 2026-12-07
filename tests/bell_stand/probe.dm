// Save and restore bells and gongs while their in-process rings are still active.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/bell_restore_probe/New()
	map = src

/obj/structure/gong/bell_restore_probe
	var/tmp/ring_messages = 0

/obj/structure/gong/bell_restore_probe/visible_message(message, blind_message)
	if (findtext(message, "hits the gong!"))
		ring_messages++
	return ..()

var/bell_restore_probe_checks = 0
var/bell_restore_probe_failures = 0
var/bell_restore_probe_runtime_error = FALSE

/proc/bell_restore_probe_check(condition, label)
	bell_restore_probe_checks++
	if (!condition)
		bell_restore_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	bell_restore_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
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
		new /obj/map_metadata/bell_restore_probe

		var/turf/T = locate(3, 2, 1)
		var/mob/living/human/H = new(T)
		var/obj/item/weapon/handbell/handbell = new(T)
		bell_restore_probe_check(H.put_in_r_hand(handbell), "the player holds the handbell")
		handbell.attack_self(H)
		bell_restore_probe_check(handbell.cooldown_handbell, "the original handbell rings before saving")
		var/obj/item/weapon/handbell/restored_handbell = bell_restore_round_trip(handbell, "handbell.sav", "cooldown_handbell")
		bell_restore_probe_check(restored_handbell && !restored_handbell.cooldown_handbell, "old saved cooldowns do not leave the handbell silent")
		restored_handbell.attack_self(H)
		bell_restore_probe_check(restored_handbell.cooldown_handbell, "a restored handbell can ring again")
		for (var/path in list(/obj/structure/bell_stand, /obj/structure/bell_stand/church))
			var/obj/structure/bell_stand/B = new path(locate(4, 2, 1))
			B.attack_hand(H)
			bell_restore_probe_check(B.cooldown_bell_stand && B.icon_state == "bell_stand_ringing", "[B] is ringing when saved")
			var/obj/structure/bell_stand/restored = bell_restore_round_trip(B, "[B.name].sav", "cooldown_bell_stand")
			bell_restore_probe_check(restored && !restored.cooldown_bell_stand && restored.icon_state == "bell_stand", "[B] restores quiet and ready")
			restored.attack_hand(H)
			bell_restore_probe_check(restored.cooldown_bell_stand && restored.icon_state == "bell_stand_ringing", "restored [B] can ring again")
		var/obj/structure/gong/bell_restore_probe/gong = new(locate(5, 2, 1))
		var/obj/item/weapon/gongmallet/mallet = new(T)
		H.a_intent = I_HELP
		H.drop_item()
		bell_restore_probe_check(H.put_in_r_hand(mallet), "the player holds the gong mallet")
		gong.attackby(mallet, H)
		bell_restore_probe_check(gong.cooldown_gong && gong.ring_messages == 1, "the gong has rung before saving")
		gong.attackby(mallet, H)
		bell_restore_probe_check(gong.ring_messages == 1, "a second strike during cooldown does not ring")
		var/obj/structure/gong/bell_restore_probe/restored_gong = bell_restore_round_trip(gong, "gong.sav", "cooldown_gong")
		bell_restore_probe_check(restored_gong && !restored_gong.cooldown_gong, "old cooldown fields cannot silence a restored gong")
		if (restored_gong)
			restored_gong.attackby(mallet, H)
			bell_restore_probe_check(restored_gong.cooldown_gong && restored_gong.ring_messages == 1, "the restored gong can ring")
	catch(var/exception/e)
		bell_restore_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = bell_restore_probe_checks, "failures" = bell_restore_probe_failures, "runtime_error" = bell_restore_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/bell_restore_round_trip(obj/B, filename, cooldown_field)
	var/savefile/F = new(filename)
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, B, 1)
	F.cd = map_storage.entry_path(F, ref)
	bell_restore_probe_check(!(cooldown_field in F.dir), "[B] saves no process-local cooldown")
	F[cooldown_field] << TRUE // Also exercise historical save fields.
	F.Flush()
	del(F)
	F = new(filename)
	map_storage.clear_bookkeeping()
	var/obj/restored = map_storage.Load_Entry(F, ref, starting_loc = locate(6, 6, 1))
	restored?.after_load()
	return restored
