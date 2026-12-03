// Local opt-in music leases. The game sends metadata; the browser fetches
// immutable files from a host-configured HTTPS origin.
#define RADIO_MUSIC_MAX_TRACKS 16
#define RADIO_MUSIC_MAX_STATIONS 4
#define RADIO_MUSIC_MAX_LISTENERS 32
#define RADIO_MUSIC_START_LEAD (2 SECONDS)
#define RADIO_MUSIC_RESYNC (15 SECONDS)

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
	var/list/listeners = list()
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
	var/regex/host_pattern = regex(@"^https://(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$")
	if (!host_pattern.Find(host) || host_pattern.match != host)
		return FALSE
	var/regex/private_suffix = regex(@"\.(?:local|localhost|internal|lan|home|test|invalid)$")
	if (private_suffix.Find(host))
		return FALSE
	var/regex/id_pattern = regex(@"^[a-z0-9][a-z0-9_-]{0,31}$")
	var/list/validated = list()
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
		validated[id] = list("id" = id, "title" = title, "duration" = duration * 10)
	origin = host
	tracks = validated
	return TRUE

/datum/civ_radio_music/proc/prompt_track(obj/structure/telecom/station/S, mob/living/human/H)
	if (!tracks.len || H != S.presenter)
		to_chat(H, "Present live at this desk to play music.")
		return
	var/list/options = list()
	for (var/id in tracks)
		options += id
	var/choice = player_input(H, "Choose an approved music track by ID", S.name, null, "anything", options, TRUE)
	if (choice && !start_track(S, H, choice))
		to_chat(H, "Music could not start. Check the station, its power and antenna, or try again in a moment.")

/datum/civ_radio_music/proc/start_track(obj/structure/telecom/station/S, mob/living/human/H, id)
	if (!istext(id) || !tracks[id] || QDELETED(S) || S.television || !H || H != S.presenter || !S.can_present(H) || !H.can_use_hands())
		return FALSE
	var/now = world.time
	if (now < next_start || (!playing[S] && playing.len >= RADIO_MUSIC_MAX_STATIONS) || !S.operational() || !S.has_antenna())
		return FALSE
	next_start = now + RADIO_MUSIC_START_LEAD
	var/list/play = tracks[id].Copy()
	play["presenter"] = H
	play["sequence"] = ++sequence
	play["start"] = now + RADIO_MUSIC_START_LEAD
	playing[S] = play
	civ_relay_log_line("RADIO MUSIC", "[key_name(H)] started [id] at [S.frequency] (sequence [sequence])")
	return TRUE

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

/datum/civ_radio_music/proc/open_receiver(obj/structure/telecom/R, mob/living/human/H)
	var/client/C = H.client
	if (!C || !C.prefs || !tracks.len || R.type != /obj/structure/telecom || !H.station_can_hear() || (C.prefs.muted & MUTE_IC) || !R.operational() || !(H in view(3, R)))
		to_chat(H, "Use a powered receiver while you are close enough to hear it.")
		return
	if (!C.radio_music_listener && listeners.len >= RADIO_MUSIC_MAX_LISTENERS)
		to_chat(H, "The music listener limit is full.")
		return
	if (C.radio_music_listener)
		C.radio_music_listener.close()
	var/datum/civ_radio_music_listener/L = new
	L.service = src
	L.owner = C
	L.listener = H
	L.receiver = R
	listeners += L
	C.radio_music_listener = L
	L.open()

// One pass from the existing one-second telecom process. Only open panels
// take work. Each receiver is sampled once, even if several people share it.
/datum/civ_radio_music/proc/tick()
	if (!playing.len && !listeners.len)
		return
	var/now = world.time
	for (var/obj/structure/telecom/station/S in playing.Copy())
		var/list/play = playing[S]
		if (QDELETED(S) || now >= play["start"] + play["duration"] || S.presenter != play["presenter"] || !S.can_present(S.presenter) || !S.operational() || !S.has_antenna())
			stop_station(S)
	if (!listeners.len)
		return
	var/list/audiences = list()
	var/list/stations = list()
	for (var/datum/civ_radio_music_listener/L in listeners.Copy())
		var/obj/structure/telecom/R = L.receiver
		if (!L.valid_owner() || QDELETED(R) || !isturf(R.loc) || !L.listener.station_can_hear() || !L.owner.prefs || (L.owner.prefs.muted & MUTE_IC))
			L.close()
			continue
		if (!audiences[R])
			audiences[R] = view(3, R)
			// First active station in reception order wins a shared frequency.
			for (var/obj/structure/telecom/station/S in playing)
				if (S.node_receiver_available(R))
					stations[R] = S
					break
		var/list/audience = audiences[R]
		if (!(L.listener in audience))
			L.close()
			continue
		var/obj/structure/telecom/station/S = stations[R]
		if (L.ready)
			L.publish(S, S ? playing[S] : null, now)

/datum/civ_radio_music_listener
	var/datum/civ_radio_music/service
	var/client/owner
	var/mob/living/human/listener
	var/obj/structure/telecom/receiver
	var/obj/structure/telecom/station/station
	var/ready = FALSE
	var/sent_sequence = 0
	var/revision = 0
	var/next_resync = 0

/datum/civ_radio_music_listener/proc/valid_owner()
	return owner && listener && owner.radio_music_listener == src && owner.mob == listener && listener.client == owner

/datum/civ_radio_music_listener/proc/open()
	var/script = file2text('code/js/radio_music.js')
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

/datum/civ_radio_music_listener/proc/publish(obj/structure/telecom/station/S, list/play, now)
	var/current_sequence = play ? play["sequence"] : 0
	if (!ready || (sent_sequence == current_sequence && (!current_sequence || now < next_resync)))
		return
	var/list/packet = list("session" = "\ref[src]", "revision" = ++revision, "now" = now)
	if (play)
		packet["track"] = list("id" = play["id"], "title" = play["title"], "sequence" = current_sequence, "start" = play["start"], "duration" = play["duration"])
	else
		packet["track"] = null
	station = S
	sent_sequence = current_sequence
	next_resync = now + RADIO_MUSIC_RESYNC
	owner << output(list2params(list(json_encode(packet))), "civ_radio_music.browser:receiveRadioMusic")

/datum/civ_radio_music_listener/proc/close(close_window = TRUE)
	service.listeners -= src
	if (owner && owner.radio_music_listener == src)
		owner.radio_music_listener = null
		if (close_window)
			publish(null, null, world.time)
			show_browse(owner, null, "window=civ_radio_music")
	owner = null
	listener = null
	receiver = null
	station = null

#undef RADIO_MUSIC_MAX_TRACKS
#undef RADIO_MUSIC_MAX_STATIONS
#undef RADIO_MUSIC_MAX_LISTENERS
#undef RADIO_MUSIC_START_LEAD
#undef RADIO_MUSIC_RESYNC
