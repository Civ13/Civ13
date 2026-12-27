// Local opt-in music leases. The game sends metadata; the browser fetches
// immutable files from a host-configured HTTPS origin.
#define RADIO_MUSIC_MAX_TRACKS 16
#define RADIO_MUSIC_MAX_SOURCES 4
#define RADIO_MUSIC_MAX_LISTENERS 32
#define RADIO_MUSIC_START_LEAD (2 SECONDS)
#define RADIO_MUSIC_RESYNC (15 SECONDS)
#define RADIO_BOX_HEARING_RANGE 7

var/global/datum/civ_radio_music/civ_radio_music
/client/var/tmp/datum/civ_radio_music_listener/radio_music_listener

/proc/civ_radio_music_service()
	if (!civ_radio_music)
		civ_radio_music = new
		if (fexists("config/radio-music.json") && !civ_radio_music.load_catalogue(file2text("config/radio-music.json")))
			world.log << "Radio music disabled: config/radio-music.json is invalid."
	return civ_radio_music

/datum/civ_radio_music
	var/origin
	var/list/tracks = list()
	var/list/playing = list()
	var/list/local_playing = list()
	var/list/listeners = list()
	var/has_radio_tracks = FALSE
	var/has_jukebox_tracks = FALSE
	var/sequence = 0
	var/next_start = 0

// All paths are derived from IDs. Catalogue contents are operator input;
// the game never resolves the host or downloads anything from it.
/datum/civ_radio_music/proc/load_catalogue(text)
	if (!istext(text) || !length(text) || length(text) > 8192)
		return FALSE
	var/list/document
	try
		document = json_decode(text)
	catch
		return FALSE
	if (!islist(document))
		return FALSE
	var/host = document["origin"]
	var/list/entries = document["tracks"]
	if (!istext(host) || length(host) > 160 || !islist(entries) || !entries.len || entries.len > RADIO_MUSIC_MAX_TRACKS)
		return FALSE
	if (!civ_radio_music_valid_origin(host))
		return FALSE
	var/regex/private_suffix = regex(@"\.(?:local|localhost|internal|lan|home|test|invalid)$")
	if (private_suffix.Find(host))
		return FALSE
	var/regex/id_pattern = regex(@"^[a-z0-9][a-z0-9_-]{0,31}$")
	var/regex/owner_pattern = regex(@"^[a-z0-9]{1,32}$")
	var/list/validated = list()
	var/radio_enabled = FALSE
	var/jukebox_enabled = FALSE
	for (var/id in entries)
		if (!istext(id) || !id_pattern.Find(id) || id_pattern.match != id)
			return FALSE
		var/list/track = entries[id]
		if (!islist(track))
			return FALSE
		var/title = track["title"]
		var/duration = track["seconds"]
		var/rights = track["rights"]
		if (!istext(title) || !length(trim(title)) || length(title) > 80 || !istext(rights) || !length(trim(rights)) || length(rights) > 180)
			return FALSE
		if (!isnum(duration) || duration != round(duration) || duration < 3 || duration > 900)
			return FALSE
		var/owner = track["jukebox_owner"]
		var/approval = track["approval"]
		if (!isnull(owner) || !isnull(approval))
			if (!istext(owner) || !owner_pattern.Find(owner) || owner_pattern.match != owner || !istext(approval) || !length(trim(approval)) || length(approval) > 120)
				return FALSE
			jukebox_enabled = TRUE
		else
			radio_enabled = TRUE
		validated[id] = list("id" = id, "title" = title, "duration" = duration * 10, "owner" = owner)
	origin = host
	tracks = validated
	has_radio_tracks = radio_enabled
	has_jukebox_tracks = jukebox_enabled
	return TRUE

/// Returns TRUE for "https://" followed by a lowercase DNS name with at least two labels and a letter-only top label.
// Checked label by label: one regex over the whole name misses names such as
// civ13.github.io in BYOND's engine.
/proc/civ_radio_music_valid_origin(host)
	if (!istext(host) || copytext(host, 1, 9) != "https://")
		return FALSE
	var/list/labels = splittext(copytext(host, 9), ".")
	if (labels.len < 2)
		return FALSE
	var/regex/label_pattern = regex(@"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")
	for (var/label in labels)
		if (!label_pattern.Find(label) || label_pattern.match != label)
			return FALSE
	var/regex/top_pattern = regex(@"^[a-z]{2,24}$")
	var/top = labels[labels.len]
	return top_pattern.Find(top) && top_pattern.match == top

/datum/civ_radio_music/proc/prompt_track(obj/structure/telecom/station/S, mob/living/human/H)
	if (H != S.presenter)
		to_chat(H, "Present live at this desk to play music.")
		return
	var/list/options = list()
	for (var/id in tracks)
		if (!tracks[id]["owner"])
			options += id
	if (!options.len)
		to_chat(H, "There are no approved radio tracks.")
		return
	var/choice = player_input(H, "Choose an approved music track by ID", S.name, null, "anything", options, TRUE)
	if (choice && !start_track(S, H, choice))
		to_chat(H, "Music could not start. Check the station, its power and antenna, or try again in a moment.")

/datum/civ_radio_music/proc/start_track(obj/structure/telecom/station/S, mob/living/human/H, id)
	if (!istext(id) || !tracks[id] || tracks[id]["owner"] || QDELETED(S) || S.television || !H || H != S.presenter || !S.can_present(H) || !H.can_use_hands())
		return FALSE
	if (!can_start(playing[S]) || !S.operational() || !S.has_antenna())
		return FALSE
	var/list/play = begin_play(id)
	play["presenter"] = H
	playing[S] = play
	civ_relay_log_line("RADIO MUSIC", "[key_name(H)] started [id] at [S.frequency] (sequence [sequence])")
	return TRUE

/datum/civ_radio_music/proc/can_start(replacing)
	return world.time >= next_start && (replacing || playing.len + local_playing.len < RADIO_MUSIC_MAX_SOURCES)

/datum/civ_radio_music/proc/begin_play(id)
	next_start = world.time + RADIO_MUSIC_START_LEAD
	var/list/play = tracks[id].Copy()
	play["sequence"] = ++sequence
	play["start"] = next_start
	return play

/datum/civ_radio_music/proc/jukebox_account(mob/living/human/H)
	return H.client?.ckey

/datum/civ_radio_music/proc/jukebox_tracks(mob/living/human/H)
	var/list/owned = list()
	var/account = jukebox_account(H)
	if (account)
		for (var/id in tracks)
			if (tracks[id]["owner"] == account)
				owned += id
	return owned

/datum/civ_radio_music/proc/start_jukebox(obj/structure/postwar_appliance/music_player/jukebox/J, mob/living/human/H, id)
	if (!istext(id) || !tracks[id] || QDELETED(J) || !J.can_use_approved_music(H) || J.running || local_playing[J] || !can_start(FALSE))
		return FALSE
	var/account = jukebox_account(H)
	if (!account || tracks[id]["owner"] != account || !J.appliance_power())
		return FALSE
	var/list/play = begin_play(id)
	play["location"] = J.loc
	local_playing[J] = play
	J.update_icon()
	civ_relay_log_line("JUKEBOX MUSIC", "[key_name(H)] started [id] (sequence [sequence])")
	return TRUE

/datum/civ_radio_music/proc/stop_jukebox(obj/structure/postwar_appliance/music_player/jukebox/J)
	if (!local_playing[J])
		return
	local_playing -= J
	J.release_power()
	J.update_icon()
	for (var/datum/civ_radio_music_listener/L in listeners.Copy())
		if (L.receiver == J)
			L.close()

/datum/civ_radio_music/proc/open_jukebox(obj/structure/postwar_appliance/music_player/jukebox/J, mob/living/human/H)
	if (!J.can_use_approved_music(H) || !local_playing[J] || !H.station_can_hear() || !client_permits(H) || !J.appliance_power() || !(H in J.approved_music_audience()))
		return FALSE
	return attach_receiver(J, H, null)

/datum/civ_radio_music/proc/stop_station(obj/structure/telecom/station/S)
	var/list/play = playing[S]
	if (!play)
		return
	playing -= S
	civ_relay_log_line("RADIO MUSIC", "Stopped [play["id"]] (sequence [play["sequence"]])")
	for (var/datum/civ_radio_music_listener/L in listeners)
		if (L.station == S)
			L.publish(null, null, world.time)

/datum/civ_radio_music/proc/equipment_interrupted(obj/structure/telecom/R)
	if (istype(R, /obj/structure/telecom/station))
		stop_station(R)
		return
	if (R.type != /obj/structure/telecom)
		return
	for (var/datum/civ_radio_music_listener/L in listeners)
		if (L.receiver == R)
			L.publish(null, null, world.time)

/// Returns the numeric channel advertised by an ordinary stationary radio box.
/obj/structure/radio/proc/music_channel()
	if (receiver && receiver_on && !multifreq && isnum(freq) && freq >= 150 && freq <= 300 && isturf(loc))
		return freq

/datum/civ_radio_music/proc/box_changed(obj/R)
	var/obj/structure/radio/box = R
	if (!istype(box) || !listeners.len)
		return
	var/channel = box.music_channel()
	for (var/datum/civ_radio_music_listener/L in listeners.Copy())
		if (L.receiver == box && L.channel != channel)
			L.close()

// Cheap eligibility checks and the ordinary cable draw are shared across all
// open leases for the same receiver. No radio registry is scanned.
/datum/civ_radio_music/proc/receiver_channel(obj/R)
	if (QDELETED(R) || !isturf(R.loc))
		return
	if (R.type == /obj/structure/telecom)
		var/obj/structure/telecom/telecom = R
		if (telecom.operational())
			return telecom.frequency
	var/obj/structure/radio/box = R
	if (istype(box))
		var/channel = box.music_channel()
		if (channel && (!box.powerneeded || box.check_power()) && !radio_jammed(box))
			return channel

/datum/civ_radio_music/proc/within_receiver_view(obj/R, mob/living/human/H)
	if (!H.z || H.z != R.z)
		return FALSE
	if (istype(R, /obj/structure/radio))
		return get_dist(H, R) <= RADIO_BOX_HEARING_RANGE && (R in view(RADIO_BOX_HEARING_RANGE, H))
	return H in view(3, R)

/datum/civ_radio_music/proc/client_permits(mob/living/human/H)
	if (H.client)
		return H.client.prefs && !(H.client.prefs.muted & MUTE_IC)
	return !!discord_play_session(H)

/datum/civ_radio_music/proc/open_receiver(obj/R, mob/living/human/H)
	if (!has_radio_tracks || !H.station_can_hear() || !client_permits(H))
		return FALSE
	var/channel = receiver_channel(R)
	if (!channel || !within_receiver_view(R, H))
		to_chat(H, "Turn on a working receiver while you are close enough to hear it.")
		return FALSE
	return attach_receiver(R, H, channel)

/datum/civ_radio_music/proc/attach_receiver(obj/R, mob/living/human/H, channel)
	var/client/C = H.client
	var/datum/civ_radio_music_listener/existing = null
	if (C)
		existing = C.radio_music_listener
	else
		for (var/datum/civ_radio_music_listener/cand in listeners)
			if (!cand.owner && cand.listener == H)
				existing = cand
				break
	if (!existing && listeners.len >= RADIO_MUSIC_MAX_LISTENERS)
		to_chat(H, "The music listener limit is full.")
		return FALSE
	if (existing)
		existing.close()
	var/datum/civ_radio_music_listener/L = new
	L.service = src
	L.owner = C
	L.listener = H
	L.receiver = R
	L.channel = channel
	listeners += L
	if (C)
		C.radio_music_listener = L
	L.open()
	return TRUE

// One pass from the existing one-second telecom process. Only open panels
// take work. Each receiver is sampled once, even if several people share it.
/datum/civ_radio_music/proc/tick()
	if (!playing.len && !local_playing.len && !listeners.len)
		return
	var/now = world.time
	for (var/obj/structure/telecom/station/S in playing.Copy())
		var/list/play = playing[S]
		if (QDELETED(S) || now >= play["start"] + play["duration"] || S.presenter != play["presenter"] || !S.can_present(S.presenter) || !S.operational() || !S.has_antenna())
			stop_station(S)
	for (var/obj/structure/postwar_appliance/music_player/jukebox/J in local_playing.Copy())
		var/list/play = local_playing[J]
		if (QDELETED(J) || now >= play["start"] + play["duration"] || J.loc != play["location"] || !J.appliance_power())
			stop_jukebox(J)
	if (!listeners.len)
		return
	var/list/channels = list()
	var/list/stations = list()
	var/list/local_audiences = list()
	for (var/datum/civ_radio_music_listener/L in listeners.Copy())
		var/obj/R = L.receiver
		var/mob/living/human/H = L.listener
		if (!L.valid_owner() || QDELETED(R) || !H.station_can_hear() || !client_permits(H))
			L.close()
			continue
		var/obj/structure/postwar_appliance/music_player/jukebox/J = R
		if (istype(J))
			update_jukebox_listener(L, J, local_audiences, now)
			continue
		var/is_box = istype(R, /obj/structure/radio)
		if (!(R in channels))
			var/channel = receiver_channel(R)
			channels[R] = channel
			// First active station in reception order wins a shared frequency.
			if (channel)
				for (var/obj/structure/telecom/station/S in playing)
					if (S.frequency == channel && S.broadcast_receiver_in_range(R) && (!is_box || !radio_jammed(S)))
						stations[R] = S
						break
		if (!channels[R] || (is_box && channels[R] != L.channel) || !within_receiver_view(R, H))
			L.close()
			continue
		var/obj/structure/telecom/station/S = stations[R]
		if (L.ready)
			L.publish(S, S ? playing[S] : null, now)

/datum/civ_radio_music/proc/update_jukebox_listener(datum/civ_radio_music_listener/L, obj/structure/postwar_appliance/music_player/jukebox/J, list/audiences, now)
	var/list/play = local_playing[J]
	if (!play || J.z != L.listener.z)
		L.close()
		return
	if (!audiences[J])
		audiences[J] = J.approved_music_audience()
	var/list/audience = audiences[J]
	if (!(L.listener in audience))
		L.close()
		return
	if (L.ready)
		L.publish(null, play, now, 100 - 12 * get_dist(J, L.listener))

/datum/civ_radio_music_listener
	var/datum/civ_radio_music/service
	var/client/owner
	var/mob/living/human/listener
	var/obj/receiver
	var/channel
	var/obj/structure/telecom/station/station
	var/ready = FALSE
	var/sent_sequence = 0
	var/sent_gain = 100
	var/revision = 0
	var/next_resync = 0

/datum/civ_radio_music_listener/proc/valid_owner()
	if (owner)
		return listener && owner.radio_music_listener == src && owner.mob == listener && listener.client == owner
	return listener && !QDELETED(listener) && !listener.client && discord_play_session(listener)

/// Returns the cached radio_music.js script text so opening a panel avoids repeated disk reads.
/proc/civ_radio_music_script()
	var/static/script
	if (isnull(script))
		script = file2text('code/js/radio_music.js')
	return script

/datum/civ_radio_music_listener/proc/open()
	if (!owner)
		ready = TRUE
		return
	var/script = civ_radio_music_script()
	var/safe_origin = html_encode(service.origin)
	show_browse(owner, {"
<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; media-src [safe_origin]; base-uri 'none'">
<title>Radio music</title>
</head><body data-session="\ref[src]" data-origin="[safe_origin]">
<h1>Radio music</h1>
<p id="radio-status" role="status">Waiting for the receiver.</p>
<button id="radio-play" type="button">Enable playback</button>
<label for="radio-volume">Volume</label>
<input id="radio-volume" type="range" min="0" max="100" value="35" />
<button id="radio-stop" type="button">Stop listening</button>
<audio id="radio-audio" preload="none"></audio>
<script>[script]</script>
</body></html>
"}, "window=civ_radio_music;title=Radio music;size=400x200")
	winset(owner, "civ_radio_music", "on-close=\".radio_music_close \ref[src]\"")

/client/verb/radio_music_close(session as text)
	set hidden = TRUE
	set name = ".radio_music_close"
	if (radio_music_listener && session == "\ref[radio_music_listener]")
		radio_music_listener.close()

/datum/civ_radio_music_listener/Topic(href, list/href_list)
	if (!valid_owner() || usr != listener)
		return
	if (href_list["close"] == "1")
		close()
	else if (!ready && href_list["radio_music_ready"] == "1")
		ready = TRUE

/datum/civ_radio_music_listener/proc/publish(obj/structure/telecom/station/S, list/play, now, gain = 100)
	var/current_sequence = play ? play["sequence"] : 0
	if (!ready || (sent_sequence == current_sequence && sent_gain == gain && (!current_sequence || now < next_resync)))
		return
	var/list/packet = list("session" = "\ref[src]", "revision" = ++revision, "now" = now, "gain" = gain)
	if (play)
		packet["track"] = list("id" = play["id"], "title" = play["title"], "sequence" = current_sequence, "start" = play["start"], "duration" = play["duration"])
	else
		packet["track"] = null
	station = S
	sent_sequence = current_sequence
	sent_gain = gain
	next_resync = now + RADIO_MUSIC_RESYNC
	send_packet(packet)

/datum/civ_radio_music_listener/proc/send_packet(list/packet)
	if (owner)
		owner << output(list2params(list(json_encode(packet))), "civ_radio_music.browser:receiveRadioMusic")
		return
	var/datum/agent_character/discord/S = discord_play_session(listener)
	if (!S?.watch)
		return
	var/list/track = packet["track"]
	if (!islist(track))
		discord_watch_set_radio_music(S.watch, null)
		return
	var/offset = max(0, round((packet["now"] - track["start"]) / 10))
	var/vol = clamp(round(packet["gain"]), 0, 100)
	var/list/lease = list(
		"file" = "[track["id"]].mp3",
		"url" = "[service.origin]/civ13-radio/[track["id"]].mp3",
		"started" = track["start"],
		"offset" = offset,
		"volume" = vol,
	)
	discord_watch_set_radio_music(S.watch, lease)

/datum/civ_radio_music_listener/proc/close(close_window = TRUE)
	service.listeners -= src
	if (close_window && valid_owner())
		if (owner)
			publish(null, null, world.time)
		else
			var/datum/agent_character/discord/S = discord_play_session(listener)
			if (S?.watch)
				discord_watch_set_radio_music(S.watch, null)
	if (owner && owner.radio_music_listener == src)
		owner.radio_music_listener = null
		if (close_window)
			show_browse(owner, null, "window=civ_radio_music")
	owner = null
	listener = null
	receiver = null
	station = null

#undef RADIO_MUSIC_MAX_TRACKS
#undef RADIO_MUSIC_MAX_SOURCES
#undef RADIO_MUSIC_MAX_LISTENERS
#undef RADIO_MUSIC_START_LEAD
#undef RADIO_MUSIC_RESYNC
#undef RADIO_BOX_HEARING_RANGE
