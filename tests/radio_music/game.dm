// Real station authority, cables, and receiver checks in an isolated world.
/world
	maxx = 80
	maxy = 8
	maxz = 1
	turf = /turf
	hub = ""
	visibility = 0

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

/obj/map_metadata/radio_music_fixture/New()
	return

/mob/living/human/radio_music_fixture
	var/fixture_online = TRUE

/mob/living/human/radio_music_fixture/New()
	return

/mob/living/human/radio_music_fixture/broadcast_online()
	// Emulate the connected/disconnected authority gate without a network client.
	return fixture_online

var/list/radio_music_failures = list()
var/radio_music_checks = 0

/proc/radio_music_check(condition, label)
	radio_music_checks++
	if (!condition)
		radio_music_failures += label

/world/Error(exception/e)
	radio_music_failures += "Runtime: [e] [e.file]:[e.line]"

/world/New()
	generate_gameid()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	movementMachine = new
	map = new /obj/map_metadata/radio_music_fixture
	map.ordinal_age = 5
	var/datum/civ_radio_music/service = new
	civ_radio_music = service
	var/list/catalogue = list("origin" = "https://radio.example.com", "tracks" = list("tone-a" = list("title" = "Calibration tone", "seconds" = 180, "rights" = "CC0")))
	radio_music_check(!service.tracks.len, "disabled without a catalogue")
	for (var/origin in list("http://radio.example.com", "https://127.0.0.1", "https://\[::1]", "https://audio.internal", "https://radio.example.com:443", "https://radio.example.com/redirect", "https://sender@radio.example.com"))
		var/list/invalid = catalogue.Copy()
		invalid["origin"] = origin
		radio_music_check(!service.load_catalogue(json_encode(invalid)), "origin rejected: [origin]")
	radio_music_check(!service.load_catalogue("{broken"), "invalid JSON rejected")
	radio_music_check(service.load_catalogue(json_encode(catalogue)), "approved origin and ID accepted")
	radio_music_check(service.origin == "https://radio.example.com" && service.tracks["tone-a"]["duration"] == 1800, "approved data normalized to deciseconds")

	var/obj/structure/cable/C = new(locate(3,3,1))
	var/obj/structure/engine/E = new(locate(3,3,1))
	E.on = TRUE
	E.maxpower = 1000
	C.connections |= E
	E.connections |= C
	var/obj/structure/telecom/station/S = new(locate(3,3,1))
	var/obj/structure/telecom/R = new(locate(4,3,1))
	var/obj/structure/telecom/antenna/A = new(locate(3,4,1))
	S.enabled = TRUE
	R.enabled = TRUE
	S.powersource = C
	R.powersource = C
	C.connections |= S
	C.connections |= R
	var/mob/living/human/radio_music_fixture/H = new(locate(3,3,1))
	var/mob/living/human/radio_music_fixture/other = new(locate(3,3,1))
	S.presenter = H
	radio_music_check(!service.start_track(S, other, "tone-a"), "only the presenter can start a track")
	radio_music_check(!service.start_track(S, H, "https://radio.example.com/thing.mp3"), "unapproved ID rejected")
	radio_music_check(service.start_track(S, H, "tone-a"), "active presenter starts approved track")
	var/list/play = service.playing[S]
	radio_music_check(play["start"] == world.time + 20 && play["sequence"] == 1, "authoritative start and sequence")
	radio_music_check(!service.start_track(S, H, "tone-a"), "rapid restart refused")
	radio_music_check(S.node_receiver_available(R), "matching powered receiver admitted")
	R.frequency = 201
	radio_music_check(!S.node_receiver_available(R), "retuned receiver excluded from old station")
	R.frequency = 200
	R.loc = locate(70,3,1)
	radio_music_check(!S.node_receiver_available(R), "out of range receiver excluded")
	R.loc = locate(4,3,1)
	S.toggle_equipment_power()
	radio_music_check(!service.playing.len && !S.presenter, "desk power switch retires music and presenter")
	S.toggle_equipment_power()
	S.presenter = H
	service.next_start = 0
	radio_music_check(service.start_track(S, H, "tone-a") && service.playing[S]["sequence"] == 2, "next broadcast has a new sequence")
	radio_music_check(!S.stop_presenting(other) && service.playing.len, "someone else cannot end the presentation")
	H.fixture_online = FALSE
	service.tick()
	radio_music_check(!service.playing.len, "presenter disconnect retires music on telecom tick")
	H.fixture_online = TRUE
	service.next_start = 0
	radio_music_check(service.start_track(S, H, "tone-a"), "presenter can start again")
	A.anchored = FALSE
	service.tick()
	radio_music_check(!service.playing.len, "losing antenna retires music")
	A.anchored = TRUE
	service.next_start = 0
	radio_music_check(service.start_track(S, H, "tone-a"), "antenna restored")
	radio_music_check(S.stop_presenting(H) && !service.playing.len, "stop presenting retires music")
	radio_music_check(!port && !OpenPort(0), "fixture refuses to open a port")
	text2file(json_encode(list("checks" = radio_music_checks, "failures" = radio_music_failures, "build" = world.byond_build)), "result.json")
	del(world)
