// Full-source probe: messages and sounds across storeys (storey_hearing.dm).
// Visible messages from the room do not reach someone on the loft over the
// spot (only at the open edge); speech through a floor is muffled; a whisper
// stays on its storey; a sound from another storey is quieter; a sound at a
// plain turf is not. Footsteps carry their storey explicitly.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_hearing_probe/New()
	map = src

/mob/living/human/storey_hearing_probe
	var/list/got = list()

/mob/living/human/storey_hearing_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/storey_hearing_probe/show_message(msg, type, alt, alt_type)
	got += "[msg]"

var/list/storey_hearing_probe_log = list()
var/storey_hearing_probe_failures = 0

/proc/storey_hearing_probe_check(ok, label)
	storey_hearing_probe_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		storey_hearing_probe_failures++

/proc/storey_hearing_probe_human(x, y)
	var/mob/living/human/storey_hearing_probe/H = new(locate(x, y, 1))
	H.stat = CONSCIOUS
	return H

/proc/storey_hearing_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_hearing_probe

	var/mob/living/human/storey_hearing_probe/A = storey_hearing_probe_human(3, 3)
	var/mob/living/human/storey_hearing_probe/B = storey_hearing_probe_human(4, 3)
	storey_hearing_probe_check(!storey_sight_hidden(A, B) && storey_sound_volume(A, B, 40) == 40 && storey_heard_words(A, B, "hello there") == "hello there", "no_lofts_no_change")

	storey_hearing_probe_check(!length(loft_pieces) && storey_of(A) == 0 && storey_of(B) == 0 && !storey_footstep_barriers(get_turf(A), storey_of(A), get_turf(B), storey_of(B)), "flat_map_footsteps_share_ground_storey_zero")

	// A loft over (5,5)-(8,5); (9,5) is open floor at its edge.
	for (var/x = 5 to 8)
		new /obj/structure/loft(locate(x, 5, 1))
	var/mob/living/human/storey_hearing_probe/up = storey_hearing_probe_human(8, 5)
	up.loft_floor = loft_at(locate(8, 5, 1), 1)
	up.invisibility = 30
	up.see_invisible = 30
	var/mob/living/human/storey_hearing_probe/under = storey_hearing_probe_human(6, 5)
	var/mob/living/human/storey_hearing_probe/edge = storey_hearing_probe_human(9, 5)
	var/mob/living/human/storey_hearing_probe/mate = storey_hearing_probe_human(7, 5)
	mate.loft_floor = loft_at(locate(7, 5, 1), 1)
	mate.invisibility = 30
	mate.see_invisible = 30

	under.visible_message("UNDERSEEN", null, "UNDERHEARD")
	storey_hearing_probe_check(!("UNDERSEEN" in up.got), "loft_does_not_see_through_boards")
	storey_hearing_probe_check(("UNDERSEEN" in edge.got), "room_sees_room")
	edge.visible_message("EDGESEEN")
	storey_hearing_probe_check(("EDGESEEN" in up.got), "loft_sees_open_edge")
	var/obj/item/stack/rods/R = new(locate(6, 5, 1))
	R.visible_message("ITEMSEEN")
	storey_hearing_probe_check(!("ITEMSEEN" in up.got) && ("ITEMSEEN" in edge.got), "atom_message_hidden_under_boards")
	mate.visible_message("MATESEEN")
	storey_hearing_probe_check(("MATESEEN" in up.got) && !("MATESEEN" in under.got), "loft_message_stays_up")

	storey_hearing_probe_check(storey_sound_volume(under, up, 40) == 20 && storey_sound_volume(mate, up, 40) == 40, "sound_through_floor_quieter")
	storey_hearing_probe_check(storey_sound_volume(under, get_turf(up), 30) == 30, "generic_turf_sound_is_unchanged")
	var/turf/step_site = get_turf(up)
	var/turf/below = get_turf(under)
	var/turf/open_edge = get_turf(edge)
	var/obj/structure/loft/second_above_source = new(step_site)
	second_above_source.storey = 2
	var/obj/structure/loft/second_above_listener = new(below)
	second_above_listener.storey = 2
	storey_hearing_probe_check(storey_footstep_barriers(step_site, 1, get_turf(mate), 1) == 0, "same_floor_footsteps_clear")
	storey_hearing_probe_check(storey_footstep_barriers(step_site, 1, open_edge, 0) == 0, "open_edge_footsteps_clear")
	var/obj/structure/loft_stairs/stairs = new(open_edge)
	stairs.storey = 1
	var/obj/structure/simple_door/lid = storey_trapdoor_lay(open_edge, /obj/structure/simple_door/key_door/anyone/trapdoor, 1)
	lid.state = FALSE
	storey_hearing_probe_check(storey_footstep_barriers(step_site, 1, open_edge, 0) == 1, "closed_hatch_muffles_footsteps")
	lid.state = TRUE
	storey_hearing_probe_check(storey_footstep_barriers(step_site, 1, open_edge, 0) == 0, "open_stair_hatch_keeps_footsteps_clear")
	storey_hearing_probe_check(storey_footstep_barriers(step_site, 1, below, 0) == 1, "one_closed_floor_muffles_footsteps")
	storey_hearing_probe_check(storey_footstep_barriers(below, 0, step_site, 1) == 1, "footsteps_muffle_in_both_directions")
	storey_hearing_probe_check(storey_footstep_barriers(step_site, 2, below, 0) == 2, "second_closed_floor_adds_muffling")
	storey_hearing_probe_check(storey_footstep_barriers(step_site, 0, below, AIRCRAFT_SKY_STOREY) == -1 && storey_footstep_barriers(step_site, SEA_DIVED_STOREY, below, AIRCRAFT_SKY_STOREY) == -1 && storey_footstep_barriers(step_site, SEA_DIVED_STOREY, below, SEA_DIVED_STOREY) == 0, "vehicle_sentinel_storeys_are_not_mapped_to_hundreds_of_floors")
	storey_hearing_probe_check(storey_footstep_volume(40, 0, 1) == 20 && storey_footstep_volume(40, 0, 2) == 10, "half_volume_per_closed_floor")
	storey_hearing_probe_check(storey_footstep_volume(40, 4, 1) < 20 && !storey_footstep_volume(40, 20, 10), "diffuse_thuds_fade_with_distance")
	var/obj/structure/simple_door/cabin_door = new(locate(7, 5, 1))
	var/obj/structure/oven/fireplace/fireplace = new(locate(7, 5, 1))
	cabin_door.storey_fitting_put(1)
	fireplace.storey_fitting_put(1)
	storey_hearing_probe_check(storey_sound_volume(under, cabin_door, 40) == 20 && storey_sound_volume(mate, cabin_door, 40) == 40, "loft_door_clear_upstairs_muffled_downstairs")
	storey_hearing_probe_check(storey_sound_volume(under, fireplace, 40) == 20 && storey_sound_volume(mate, fireplace, 40) == 40, "loft_fire_clear_upstairs_muffled_downstairs")
	storey_hearing_probe_check(storey_sound_volume(edge, cabin_door, 40) == 40, "loft_door_clear_through_open_edge")

	storey_hearing_probe_check(storey_heard_words(mate, up, "hello there") == "hello there", "same_storey_words_clear")
	var/muffled = FALSE
	for (var/i = 1 to 10)
		if (storey_heard_words(under, up, "hello there, how are you today friend") != "hello there, how are you today friend")
			muffled = TRUE
	storey_hearing_probe_check(muffled, "speech_through_floor_muffled")
	var/list/heard = storey_same_floor_only(list(up, mate, under, edge), up)
	storey_hearing_probe_check((mate in heard) && !(under in heard) && (edge in heard), "whisper_stays_on_storey_except_open_edge")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_hearing_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	world.log << jointext(storey_hearing_probe_log, "\n")
	text2file(json_encode(list("failures" = storey_hearing_probe_failures + (error ? 1 : 0), "runtime_error" = error, "log" = storey_hearing_probe_log)), "result.json")
	del(world)
