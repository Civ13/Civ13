// Real station authority, cables, and receiver checks in an isolated world.
/world
	maxx = 80
	maxy = 8
	maxz = 2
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
	var/fixture_ic_mute = FALSE
	var/fixture_account

/mob/living/human/radio_music_fixture/New()
	return

/mob/living/human/radio_music_fixture/broadcast_online()
	// Emulate the connected/disconnected authority gate without a network client.
	return fixture_online

// The fixture replaces client transport, so the real attack-hand interaction
// can produce a panel and accept a validated button action without a socket.
/datum/nanomanager/radio_music_fixture
	var/datum/nanoui/tgui/radio_music_fixture/panel

/datum/nanomanager/radio_music_fixture/try_update_ui(mob/user, src_object, ui_key, datum/nanoui/ui, data, force_open = FALSE)
	panel = new
	panel.user = user
	panel.src_object = src_object
	panel.ui_key = ui_key
	panel.captured_data = data
	return panel

/datum/nanoui/tgui/radio_music_fixture
	var/list/captured_data

/datum/nanoui/tgui/radio_music_fixture/New()
	return

/datum/nanoui/tgui/radio_music_fixture/proc/has_music_button()
	var/list/sections = captured_data["sections"]
	for (var/list/section in sections)
		for (var/list/row in section["rows"])
			for (var/list/button in row["buttons"])
				if (button["action"] == "radio_music")
					return TRUE
	return FALSE

/datum/civ_radio_music/fixture
	var/list/active = list()

/datum/civ_radio_music/fixture/client_permits(mob/living/human/radio_music_fixture/H)
	return !H.fixture_ic_mute

/datum/civ_radio_music/fixture/jukebox_account(mob/living/human/radio_music_fixture/H)
	return H.fixture_account

/datum/civ_radio_music/fixture/attach_receiver(obj/R, mob/living/human/H, channel)
	var/datum/civ_radio_music_listener/fixture/current = active[H]
	if (current?.listener)
		current.close()
	var/datum/civ_radio_music_listener/fixture/L = new
	L.service = src
	L.listener = H
	L.receiver = R
	L.channel = channel
	listeners += L
	active[H] = L
	return TRUE

/datum/civ_radio_music_listener/fixture
	var/list/packets = list()

/datum/civ_radio_music_listener/fixture/valid_owner()
	return !!listener

/datum/civ_radio_music_listener/fixture/send_packet(list/packet)
	packets += list(packet)

var/list/radio_music_failures = list()
var/radio_music_checks = 0

/proc/radio_music_check(condition, label)
	radio_music_checks++
	if (!condition)
		radio_music_failures += label

/world/Error(exception/e)
	radio_music_failures += "Runtime: [e] [e.file]:[e.line]"

/proc/radio_music_box_checks(datum/civ_radio_music/fixture/service, obj/structure/telecom/station/S, mob/living/human/H, obj/structure/cable/C, obj/structure/engine/E)
	var/datum/nanomanager/radio_music_fixture/manager = new
	GLOB.nanomanager = manager
	var/mob/living/human/radio_music_fixture/one = new(locate(4,3,1))
	var/mob/living/human/radio_music_fixture/two = new(locate(4,5,1))
	var/obj/structure/radio/transmitter_receiver/box = new(locate(4,3,1))
	var/obj/structure/radio/receiver/loudspeaker/speaker = new(locate(4,5,1))
	var/obj/structure/radio/transmitter/transmitter = new(locate(5,3,1))
	box.freq = speaker.freq = transmitter.freq = S.frequency

	box.attack_hand(one)
	radio_music_check(!manager.panel.has_music_button(), "unpowered two-way radio hides listening")
	manager.panel.act_typed("radio_music", list())
	radio_music_check(!service.listeners.len, "an unpowered box rejects the listen action")
	box.powersource = C
	C.connections |= box
	transmitter.attack_hand(one)
	radio_music_check(!manager.panel.has_music_button(), "transmit-only box hides listening")
	manager.panel.act_typed("radio_music", list())
	radio_music_check(!service.listeners.len, "transmit-only box rejects the listen action")

	box.attack_hand(one)
	var/datum/nanoui/tgui/radio_music_fixture/one_panel = manager.panel
	radio_music_check(box.user == one && one_panel.has_music_button() && ("radio_music" in one_panel.allowed_actions()), "attack hand opens the powered two-way radio panel with its music action")
	two.loc = locate(4,4,1)
	box.ui_act("radio_music", list(), two, one_panel)
	radio_music_check(!service.listeners.len, "a nearby player needs their own radio panel")
	two.loc = locate(4,5,1)
	one.loc = locate(7,3,1)
	one_panel.act_typed("radio_music", list())
	radio_music_check(!service.listeners.len, "a stale panel outside tuning range cannot open a session")
	one.loc = locate(4,3,1)
	one.lying = TRUE
	one_panel.act_typed("radio_music", list())
	radio_music_check(!service.listeners.len, "a player who cannot use the ordinary radio panel cannot open music")
	one.lying = FALSE
	one_panel.act_typed("radio_music", list())
	var/datum/civ_radio_music_listener/fixture/first = service.active[one]
	radio_music_check(first?.receiver == box, "first player opens music from the two-way radio")

	speaker.attack_hand(two)
	var/datum/nanoui/tgui/radio_music_fixture/two_panel = manager.panel
	radio_music_check(two_panel.has_music_button(), "attack hand opens the loudspeaker music control without cable power")
	two_panel.act_typed("radio_music", list())
	var/datum/civ_radio_music_listener/fixture/second = service.active[two]
	radio_music_check(second?.receiver == speaker && service.listeners.len == 2, "second player opens an independent loudspeaker session")
	if (!first || !second)
		return

	service.tick()
	radio_music_check(!first.packets.len && !second.packets.len, "server sends no track before browser readiness")
	usr = two
	first.Topic(null, list("radio_music_ready" = "1"))
	second.Topic(null, list("radio_music_ready" = "1"))
	service.tick()
	radio_music_check(!first.packets.len && second.packets.len == 1, "another listener cannot ready a receiver session")
	usr = one
	first.Topic(null, list("radio_music_ready" = "1"))
	service.tick()
	var/list/first_packet = first.packets.len ? first.packets[1] : null
	var/list/second_packet = second.packets.len ? second.packets[1] : null
	var/list/first_track = first_packet?["track"]
	var/list/second_track = second_packet?["track"]
	radio_music_check(first.station == S && second.station == S && first_track?["id"] == "tone-a" && first_track?["sequence"] == second_track?["sequence"] && first_track?["start"] == second_track?["start"], "both boxes receive the same approved track, sequence and start")
	service.tick()
	radio_music_check(first.packets.len == 1 && second.packets.len == 1, "steady reception emits no duplicate packet")

	// Feed the ordinary numeric tuning prompt and use the same Topic as the panel.
	var/datum/agent_character/choice = new
	choice.body = one
	choice.pending_choice = "[S.frequency + 1]"
	choice.pending_choice_until = world.time + 10
	agent_characters[one] = choice
	box.Topic(null, list("set_frequency" = "1"), null)
	agent_characters -= one
	radio_music_check(box.freq == S.frequency + 1 && !first.receiver && !first.sent_sequence && second.station == S, "ordinary retune stops only that box immediately")

	// Staying within seven tiles retains playback. The next tile or level
	// change revokes the lease through the normal telecom sample.
	two.loc = locate(11,5,1)
	service.tick()
	radio_music_check(second.station == S, "seven tiles retains the loudspeaker's lease")
	two.loc = locate(12,5,1)
	service.tick()
	radio_music_check(!second.receiver && !second.sent_sequence && !service.listeners.len, "eighth tile stops playback")
	two.loc = locate(4,5,1)
	two_panel.act_typed("radio_music", list())
	second = service.active[two]
	usr = two
	second.Topic(null, list("radio_music_ready" = "1"))
	service.tick()
	two.loc = locate(4,5,2)
	service.tick()
	radio_music_check(!second.receiver && !second.sent_sequence, "moving to another level stops playback")
	two.loc = locate(4,5,1)
	two_panel.act_typed("radio_music", list())
	second = service.active[two]
	second.Topic(null, list("radio_music_ready" = "1"))
	service.tick()
	two.fixture_ic_mute = TRUE
	service.tick()
	radio_music_check(!second.receiver && !second.sent_sequence, "IC mute retires the listening session")
	two_panel.act_typed("radio_music", list())
	radio_music_check(!service.listeners.len, "IC-muted players cannot reopen music")
	two.fixture_ic_mute = FALSE

	box.freq = S.frequency
	one_panel.act_typed("radio_music", list())
	first = service.active[one]
	usr = one
	first.Topic(null, list("radio_music_ready" = "1"))
	service.tick()
	E.on = FALSE
	radio_music_check(!service.receiver_channel(box), "the real two-way radio loses eligibility when its cable loses power")
	// Keep the station on air to exercise power loss at the receiver alone.
	E.on = TRUE
	box.powersource = null
	service.tick()
	radio_music_check(!first.receiver && !first.sent_sequence && service.playing[S], "disconnecting the box's cable stops audio while the station stays on air")

	two_panel.act_typed("radio_music", list())
	second = service.active[two]
	usr = two
	second.Topic(null, list("radio_music_ready" = "1"))
	service.tick()
	speaker.Topic(null, list("receiver" = "1"), null)
	radio_music_check(!speaker.receiver_on && !second.receiver && !second.sent_sequence, "ordinary receiver switch stops audio immediately")
	speaker.Topic(null, list("receiver" = "1"), null)
	two_panel.act_typed("radio_music", list())
	second = service.active[two]
	second.Topic(null, list("radio_music_ready" = "1"))
	service.tick()
	radio_music_check(S.stop_presenting(H) && !second.sent_sequence && second.receiver == speaker, "ending the presentation clears audio from a tuned box")
	second.close()
	usr = null

/proc/radio_music_jukebox_click(obj/structure/postwar_appliance/music_player/jukebox/J, mob/living/human/radio_music_fixture/H, label)
	var/datum/agent_character/choice = new
	choice.body = H
	choice.pending_choice = label
	choice.pending_choice_until = world.time + 10
	agent_characters[H] = choice
	J.attack_hand(H)
	agent_characters -= H

/proc/radio_music_ready(datum/civ_radio_music_listener/L, mob/living/human/H)
	var/mob/previous = usr
	usr = H
	L?.Topic(null, list("radio_music_ready" = "1"))
	usr = previous

/proc/radio_music_jukebox_checks(datum/civ_radio_music/fixture/service, obj/structure/cable/C, obj/structure/telecom/station/S, mob/living/human/radio_music_fixture/owner)
	var/mob/living/human/radio_music_fixture/guest = new(locate(4,4,1))
	var/obj/structure/postwar_appliance/music_player/jukebox/J = new(locate(3,4,1))
	var/obj/structure/radio/receiver/loudspeaker/box = new(locate(3,5,1))
	box.freq = S.frequency
	owner.fixture_account = "fixtureowner"
	guest.fixture_account = "fixtureguest"
	J.powersource = C
	C.connections |= J
	S.presenter = owner
	service.next_start = 0
	radio_music_check(!service.start_track(S, owner, "my-tone"), "presenter cannot rebroadcast a player-owned jukebox track")
	radio_music_check(!service.start_jukebox(J, owner, "tone-a"), "a regional radio ID is unavailable in the jukebox")
	radio_music_check(!service.start_jukebox(J, guest, "my-tone"), "direct play rejects another account's approved ID")
	radio_music_jukebox_click(J, guest, "Play my approved MP3")
	radio_music_check(!service.local_playing.len, "unapproved players cannot start a track from the jukebox controls")
	radio_music_jukebox_click(J, owner, "Play my approved MP3")
	var/list/play = service.local_playing[J]
	radio_music_check(play?["id"] == "my-tone" && !service.playing.len, "owner starts the approved file in the existing jukebox")
	if (!play)
		return

	guest.loc = locate(11,4,1)
	radio_music_jukebox_click(J, guest, "Listen to jukebox")
	radio_music_check(!service.active[guest] && !service.listeners.len, "far players cannot start a jukebox session")
	owner.loc = locate(3,4,1)
	radio_music_jukebox_click(J, owner, "Listen to jukebox")
	var/datum/civ_radio_music_listener/fixture/near = service.active[owner]
	radio_music_ready(near, owner)
	service.tick()
	radio_music_check(near?.sent_sequence == play["sequence"] && near?.sent_gain == 100, "owner's local receiver starts at full gain on the same tile")
	guest.loc = locate(4,4,1)
	radio_music_jukebox_click(J, guest, "Listen to jukebox")
	var/datum/civ_radio_music_listener/fixture/late = service.active[guest]
	service.tick()
	radio_music_check(late && !late.packets.len, "opening the jukebox receiver does not request playback")
	radio_music_ready(late, guest)
	service.tick()
	radio_music_check(late?.sent_sequence == near?.sent_sequence && late?.sent_gain == 88, "late listener receives the same sequence with adjacent-tile gain")
	radio_music_jukebox_click(J, guest, "Stop approved MP3")
	radio_music_check(service.local_playing[J] == play, "another listener cannot stop the owner's selection")
	guest.loc = locate(10,4,1)
	service.tick()
	radio_music_check(late?.sent_gain == 16 && late?.receiver == J, "jukebox attenuates at seven tiles")
	guest.loc = locate(11,4,1)
	service.tick()
	radio_music_check(late && !late.receiver && !late.sent_sequence, "walking out of jukebox hearing range closes the session")

	guest.loc = locate(4,4,1)
	guest.fixture_ic_mute = TRUE
	radio_music_jukebox_click(J, guest, "Listen to jukebox")
	radio_music_check(service.active[guest] == late && !late.receiver, "muted players cannot open local playback")
	guest.fixture_ic_mute = FALSE
	var/datum/nanomanager/radio_music_fixture/manager = GLOB.nanomanager
	box.attack_hand(guest)
	manager.panel.act_typed("radio_music", list())
	var/datum/civ_radio_music_listener/fixture/radio = service.active[guest]
	radio_music_ready(radio, guest)
	service.tick()
	radio_music_check(radio?.receiver == box && !radio.packets.len, "stationary radios do not pick up a jukebox")

	radio_music_jukebox_click(J, owner, "Stop approved MP3")
	radio_music_check(!service.local_playing.len && near && !near.receiver && !near.sent_sequence, "owner stops the local track at the jukebox")
	if (radio?.receiver)
		radio.close()
	service.next_start = 0
	radio_music_jukebox_click(J, owner, "Play my approved MP3")
	radio_music_jukebox_click(J, owner, "Listen to jukebox")
	near = service.active[owner]
	radio_music_ready(near, owner)
	service.tick()
	radio_music_check(near?.receiver == J && near.sent_sequence, "local playback resumed before the power-loss check")
	J.powersource = null
	service.tick()
	radio_music_check(!service.local_playing.len && !near.receiver && !near.sent_sequence, "jukebox power loss stops its receiver")
	J.powersource = C
	service.next_start = 0
	radio_music_jukebox_click(J, owner, "Play my approved MP3")
	J.loc = locate(4,4,1)
	service.tick()
	radio_music_check(!service.local_playing.len, "moving a still-powered jukebox ends its local track")
	J.loc = locate(3,4,1)
	var/obj/item/vinyl_record/vinyl = new(J)
	radio_music_check(J.start_music() && J.now_playing == vinyl, "ordinary vinyl still plays on the jukebox")
	J.attack_hand(owner)
	radio_music_check(!J.running, "ordinary hand interaction still stops vinyl")
	service.next_start = 0
	radio_music_jukebox_click(J, owner, "Play my approved MP3")
	radio_music_check(service.local_playing[J] && !J.start_music(), "vinyl cannot overlap an approved MP3 in the same jukebox")
	J.Destroy()
	radio_music_check(!service.local_playing.len, "destroying the jukebox clears local playback")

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
	var/datum/civ_radio_music/fixture/service = new
	civ_radio_music = service
	var/list/catalogue = list("origin" = "https://radio.example.com", "tracks" = list("tone-a" = list("title" = "Calibration tone", "seconds" = 180, "rights" = "CC0")))
	radio_music_check(!service.tracks.len, "disabled without a catalogue")
	for (var/origin in list("http://radio.example.com", "https://127.0.0.1", "https://\[::1]", "https://audio.internal", "https://radio.example.com:443", "https://radio.example.com/redirect", "https://sender@radio.example.com"))
		var/list/invalid = catalogue.Copy()
		invalid["origin"] = origin
		radio_music_check(!service.load_catalogue(json_encode(invalid)), "origin rejected: [origin]")
	for (var/origin in list("https://civ13.github.io", "https://radio.example.io", "https://a.b.example.org"))
		radio_music_check(civ_radio_music_valid_origin(origin), "origin accepted: [origin]")
	for (var/origin in list("https://io", "https://-bad.example.com", "https://Radio.example.com", "https://radio..example.com", "https://radio.example.c0m"))
		radio_music_check(!civ_radio_music_valid_origin(origin), "origin rejected: [origin]")
	radio_music_check(!service.load_catalogue("{broken"), "invalid JSON rejected")
	var/list/tracks = catalogue["tracks"]
	var/list/owned = list("title" = "Submitted fixture tone", "seconds" = 180, "rights" = "CC0", "jukebox_owner" = "fixtureowner")
	tracks["my-tone"] = owned
	radio_music_check(!service.load_catalogue(json_encode(catalogue)), "player submission without an operator approval reference rejected")
	owned["approval"] = "isolated-fixture"
	owned["jukebox_owner"] = "not-a-ckey"
	radio_music_check(!service.load_catalogue(json_encode(catalogue)), "noncanonical jukebox owner rejected")
	owned["jukebox_owner"] = "fixtureowner"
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
	S.presenter = H
	service.next_start = 0
	radio_music_check(service.start_track(S, H, "tone-a"), "authorized presenter starts the box fixture broadcast")
	radio_music_box_checks(service, S, H, C, E)
	radio_music_jukebox_checks(service, C, S, H)
	radio_music_check(!port && !OpenPort(0), "fixture refuses to open a port")
	text2file(json_encode(list("checks" = radio_music_checks, "failures" = radio_music_failures, "build" = world.byond_build)), "result.json")
	del(world)
