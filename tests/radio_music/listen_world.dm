// Listening test world for radio music in Dream Seeker.
// tests/radio_music/listen_world.py builds it from the real sources with an
// isolated startup and serves it on 127.0.0.1 only. The tester connects with
// Dream Seeker, and the real listener window, jukebox menu, catalogue checks
// and media origin are used. Ordinary login, preferences, the skin and maps
// are left out, so the radio's tgui panel is replaced by a verb that calls
// the same open_receiver() the panel's "Listen to music" button calls.
/world
	maxx = 20
	maxy = 12
	maxz = 1
	turf = /turf
	hub = ""
	visibility = 0
	name = "Civ13 radio music listening test"

/world/IsBanned(key, address, computer_id)
	return !(isnull(address) || address == "127.0.0.1")

/obj/map_metadata/radio_music_listen/New()
	return

/mob/living/human/radio_music_listen
	name = "listener"
	var/presenter = FALSE

/mob/living/human/radio_music_listen/New()
	return

/mob/living/human/radio_music_listen/broadcast_online()
	return presenter || !!client

/mob/living/human/radio_music_listen/Login()
	client.eye = src
	client.perspective = MOB_PERSPECTIVE

/mob/living/human/radio_music_listen/Logout()
	return

// No preferences exist here; the IC-mute check is the only part skipped.
/datum/civ_radio_music/listen/client_permits(mob/living/human/H)
	return !!H.client

var/list/radio_music_listen_catalogue = null
var/obj/structure/telecom/station/radio_music_listen_station
var/mob/living/human/radio_music_listen/radio_music_listen_presenter
var/obj/structure/radio/receiver/loudspeaker/radio_music_listen_box
var/obj/structure/postwar_appliance/music_player/jukebox/radio_music_listen_jukebox
var/radio_music_listen_origin = "https://civ13.github.io"

/client/New(TopicData)
	var/datum/civ_radio_music/listen/service = civ_radio_music
	var/list/tracks = radio_music_listen_catalogue["tracks"]
	tracks["player-calibration-01"]["jukebox_owner"] = ckey
	if (!service.load_catalogue(json_encode(radio_music_listen_catalogue)))
		src << "The test catalogue did not load. Tell Claude."
	var/mob/living/human/radio_music_listen/H = new(locate(6, 6, 1))
	H.name = key
	mob = H
	src << "<b>Radio music listening test.</b> Media origin: [service.origin]"
	src << "Open the <b>Music test</b> tab. Start with <b>Listen to radio</b>, press <b>Enable playback</b> in the window, and say what you hear."
	return H

/client/Del()
	if (radio_music_listener)
		radio_music_listener.close(FALSE)
	if (mob)
		qdel(mob)
	return

/client/Topic(href, list/href_list, hsrc)
	var/datum/civ_radio_music_listener/L = hsrc
	if (istype(L))
		return L.Topic(href, href_list)

/client/Stat()
	return

/client/Click(object, location, control, params)
	return

/proc/radio_music_listen_start_radio()
	var/datum/civ_radio_music/service = civ_radio_music
	service.stop_station(radio_music_listen_station)
	service.next_start = 0
	return service.start_track(radio_music_listen_station, radio_music_listen_presenter, "calibration-01")

/mob/living/human/radio_music_listen/verb/listen_radio()
	set name = "Listen to radio"
	set category = "Music test"
	if (!civ_radio_music.playing[radio_music_listen_station] && !radio_music_listen_start_radio())
		src << "The radio desk could not start the calibration tone."
		return
	loc = locate(6, 6, 1)
	if (!civ_radio_music.open_receiver(radio_music_listen_box, src))
		src << "The loudspeaker did not open a music window."

/mob/living/human/radio_music_listen/verb/restart_radio()
	set name = "Restart radio track"
	set category = "Music test"
	src << (radio_music_listen_start_radio() ? "The radio desk restarted the calibration tone. It starts in two seconds." : "Wait a moment and try again.")

/mob/living/human/radio_music_listen/verb/stop_radio()
	set name = "Stop radio broadcast"
	set category = "Music test"
	civ_radio_music.stop_station(radio_music_listen_station)
	src << "The radio desk stopped broadcasting."

/mob/living/human/radio_music_listen/verb/use_jukebox()
	set name = "Use jukebox"
	set category = "Music test"
	loc = locate(5, 9, 1)
	radio_music_listen_jukebox.attack_hand(src)

/mob/living/human/radio_music_listen/verb/stand_from_jukebox(tiles as num)
	set name = "Stand away from jukebox"
	set category = "Music test"
	tiles = clamp(round(tiles), 1, 10)
	loc = locate(4 + tiles, 9, 1)
	src << "You stand [tiles] tile\s from the jukebox. Volume falls 12 points a tile, and playback stops past seven tiles."

/world/New()
	generate_gameid()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	movementMachine = new
	map = new /obj/map_metadata/radio_music_listen
	map.ordinal_age = 5
	var/datum/civ_radio_music/listen/service = new
	civ_radio_music = service
	radio_music_listen_catalogue = list("origin" = radio_music_listen_origin, "tracks" = list(
		"calibration-01" = list("title" = "Calibration tone", "seconds" = 181, "rights" = "CC0 synthetic tone made for Civ13 verification"),
		"player-calibration-01" = list("title" = "Player calibration scale", "seconds" = 121, "rights" = "CC0 synthetic tone made for Civ13 verification", "jukebox_owner" = "nobody", "approval" = "civ13-radio-verify-2026-12-19")))
	if (!service.load_catalogue(json_encode(radio_music_listen_catalogue)))
		world.log << "RADIO LISTEN: catalogue rejected"

	var/obj/structure/cable/C = new(locate(3, 3, 1))
	var/obj/structure/engine/E = new(locate(3, 3, 1))
	E.on = TRUE
	E.maxpower = 1000
	C.connections |= E
	E.connections |= C
	var/obj/structure/telecom/station/S = new(locate(3, 3, 1))
	var/obj/structure/telecom/R = new(locate(4, 3, 1))
	new /obj/structure/telecom/antenna(locate(3, 4, 1))
	S.enabled = TRUE
	R.enabled = TRUE
	S.powersource = C
	R.powersource = C
	C.connections |= S
	C.connections |= R
	radio_music_listen_station = S
	var/mob/living/human/radio_music_listen/P = new(locate(3, 3, 1))
	P.name = "presenter"
	P.presenter = TRUE
	S.presenter = P
	radio_music_listen_presenter = P

	var/obj/structure/radio/receiver/loudspeaker/box = new(locate(7, 6, 1))
	box.freq = S.frequency
	box.powersource = C
	C.connections |= box
	radio_music_listen_box = box

	var/obj/structure/postwar_appliance/music_player/jukebox/J = new(locate(4, 9, 1))
	J.anchored = TRUE
	J.powersource = C
	C.connections |= J
	radio_music_listen_jukebox = J

	world.log << "RADIO LISTEN: ready, origin [service.origin], radio [service.has_radio_tracks], jukebox [service.has_jukebox_tracks], start [radio_music_listen_start_radio()]"
	spawn(0)
		while (TRUE)
			service.tick()
			sleep(10)
