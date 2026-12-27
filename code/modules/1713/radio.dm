/////////////////////////////RADIO/////////////////////////////////////
/obj/structure/radio
	name = "radio receiver"
	desc = "Used to communicate with distant places. Set to 150kHz."
	icon = 'icons/obj/device.dmi'
	icon_state = "radio_vintage"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	density = FALSE
	opacity = FALSE
	var/freq = 150 // kHz; its band decides how far it carries (radio_bands.dm)
	var/receiver = TRUE
	var/transmitter = FALSE
	var/receiver_on = TRUE
	var/transmitter_on = FALSE
	var/tmp/mob/user = null
	powerneeded = 5
	var/on = FALSE

	var/multifreq = FALSE
	var/list/multifreqlist = list(150)
	var/list/multifreqlist_selectable = list(150)
	var/tmp/list/subscribed_freqs = null
	anchored = TRUE

var/global/FREQ1 = rand(150,200)
var/global/FREQ2 = rand(201,250)

var/global/FREQR = rand(1,20)
var/global/FREQB = rand(21,40)
var/global/FREQY = rand(41,60)
var/global/FREQG = rand(61,80)
var/global/FREQP = rand(81,100)
var/global/FREQM = rand(101,120)

// Unified frequency pub-sub registry: O(N_tuned_receivers) lookup replacing
// human_mob_list x view(7) scans. Delegates to core/frequency_bus.dm when present.
var/global/list/civ_radio_freq_subs = null

/proc/civ_radio_sub_key(freq)
	if (isnum(freq))
		return "[freq]"
	if (istext(freq) && length(freq))
		return freq
	return null

/proc/civ_radio_subscribe(atom/R, freq)
	if (!R || QDELETED(R))
		return FALSE
#ifdef CORE_HAS_FREQUENCY_BUS
	return frequency_bus().subscribe(freq, R)
#else
	var/fkey = civ_radio_sub_key(freq)
	if (!fkey)
		return FALSE
	if (!civ_radio_freq_subs)
		civ_radio_freq_subs = alist()
	var/list/bucket = civ_radio_freq_subs[fkey]
	if (!bucket)
		bucket = alist()
		civ_radio_freq_subs[fkey] = bucket
	bucket[R] = TRUE
	return TRUE
#endif

/proc/civ_radio_unsubscribe(atom/R, freq)
	if (!R)
		return FALSE
#ifdef CORE_HAS_FREQUENCY_BUS
	return frequency_bus().unsubscribe(freq, R)
#else
	if (!civ_radio_freq_subs)
		return FALSE
	var/fkey = civ_radio_sub_key(freq)
	if (!fkey)
		return FALSE
	var/list/bucket = civ_radio_freq_subs[fkey]
	if (!bucket || !(R in bucket))
		return FALSE
	bucket -= R
	if (!bucket.len)
		civ_radio_freq_subs -= fkey
	return TRUE
#endif

/// Returns all frequencies radio R currently listens on (freq, multifreqlist, crystal_freq, crew channels).
/proc/civ_radio_receive_freqs(obj/R)
	var/list/freqs = list()
	if (!R)
		return freqs
	if (istype(R, /obj/structure/telecom))
		var/obj/structure/telecom/T = R
		if (!isnull(T.frequency))
			freqs |= T.frequency
		return freqs
	if (istype(R, /obj/structure/radio))
		var/obj/structure/radio/SR = R
		if (!SR.receiver)
			return freqs
		if (!isnull(SR.freq))
			freqs |= SR.freq
		if (SR.multifreq && islist(SR.multifreqlist))
			for (var/f in SR.multifreqlist)
				if (!isnull(f))
					freqs |= f
		return freqs
	if (istype(R, /obj/item/weapon/radio))
		var/obj/item/weapon/radio/IR = R
		if (!IR.receiver)
			return freqs
		if (!isnull(IR.freq))
			freqs |= IR.freq
		if (IR.multifreq && islist(IR.multifreqlist))
			for (var/f in IR.multifreqlist)
				if (!isnull(f))
					freqs |= f
		if (IR.crystal_freq)
			freqs |= IR.crystal_freq
		if (istype(IR, /obj/item/weapon/radio/walkietalkie/headset/crew))
			var/obj/item/weapon/radio/walkietalkie/headset/crew/CH = IR
			if (islist(CH.channels))
				for (var/ch in CH.channels)
					if (!isnull(ch))
						freqs |= ch
	return freqs

/proc/civ_radio_register(obj/R)
	if (!R || QDELETED(R))
		return
	var/list/want = civ_radio_receive_freqs(R)
	var/list/prev = null
	if (istype(R, /obj/structure/radio))
		var/obj/structure/radio/SR = R
		prev = SR.subscribed_freqs
		SR.subscribed_freqs = want.len ? want.Copy() : null
	else if (istype(R, /obj/item/weapon/radio))
		var/obj/item/weapon/radio/IR = R
		prev = IR.subscribed_freqs
		IR.subscribed_freqs = want.len ? want.Copy() : null
	if (islist(prev))
		for (var/old_f in prev)
			if (!(old_f in want))
				civ_radio_unsubscribe(R, old_f)
	for (var/f in want)
		civ_radio_subscribe(R, f)

/proc/civ_radio_unregister(obj/R)
	if (!R)
		return
	var/list/prev = null
	if (istype(R, /obj/structure/radio))
		var/obj/structure/radio/SR = R
		prev = SR.subscribed_freqs
		SR.subscribed_freqs = null
	else if (istype(R, /obj/item/weapon/radio))
		var/obj/item/weapon/radio/IR = R
		prev = IR.subscribed_freqs
		IR.subscribed_freqs = null
	if (islist(prev))
		for (var/old_f in prev)
			civ_radio_unsubscribe(R, old_f)
	for (var/f in civ_radio_receive_freqs(R))
		civ_radio_unsubscribe(R, f)

/proc/civ_radio_retune(obj/R, old_freq, new_freq)
	if (!R)
		return
	if (old_freq != new_freq)
		civ_radio_unsubscribe(R, old_freq)
	civ_radio_register(R)

/// Returns live receivers registered on freq, lazily pruning dead/retuned entries.
/proc/civ_radio_subscribers(freq)
	var/list/out = list()
#ifdef CORE_HAS_FREQUENCY_BUS
	var/list/raw = frequency_bus().subscribers(freq)
	for (var/atom/A as anything in raw)
		if (!A || QDELETED(A))
			continue
		if (istype(A, /obj/structure/radio) || istype(A, /obj/item/weapon/radio))
			var/list/rfreqs = civ_radio_receive_freqs(A)
			if (!(freq in rfreqs))
				frequency_bus().unsubscribe(freq, A)
				civ_radio_register(A)
				continue
		else if (istype(A, /obj/structure/telecom))
			var/obj/structure/telecom/T = A
			if (T.frequency != freq)
				frequency_bus().unsubscribe(freq, T)
				civ_radio_subscribe(T, T.frequency)
				continue
		out += A
	return out
#else
	if (!civ_radio_freq_subs)
		return out
	var/fkey = civ_radio_sub_key(freq)
	if (!fkey)
		return out
	var/list/bucket = civ_radio_freq_subs[fkey]
	if (!bucket)
		return out
	var/list/stale = null
	var/list/retune = null
	for (var/atom/A as anything in bucket)
		if (!A || QDELETED(A))
			LAZYADD(stale, A)
			continue
		if (istype(A, /obj/structure/radio) || istype(A, /obj/item/weapon/radio))
			var/list/rfreqs = civ_radio_receive_freqs(A)
			if (!(freq in rfreqs))
				LAZYADD(stale, A)
				LAZYADD(retune, A)
				continue
		else if (istype(A, /obj/structure/telecom))
			var/obj/structure/telecom/T = A
			if (T.frequency != freq)
				LAZYADD(stale, T)
				LAZYADD(retune, T)
				continue
		out += A
	if (stale)
		for (var/dead in stale)
			bucket -= dead
	if (!bucket.len)
		civ_radio_freq_subs -= fkey
	if (retune)
		for (var/obj/O in retune)
			civ_radio_register(O)
	return out
#endif

/// Walks container locs (bounded depth) to find the human carrying a portable radio, or null.
/proc/civ_radio_carrier(obj/item/weapon/radio/R)
	var/atom/A = R?.loc
	var/depth = 0
	while (A && !isturf(A) && ++depth <= 8)
		if (istype(A, /mob/living/human))
			return A
		A = A.loc
	return null

/// Collects live /obj/structure/radio and /obj/item/weapon/radio receivers matching transmitter R.
/proc/civ_radio_collect_targets(obj/R)
	var/list/freqs = list()
	if (!isnull(R:freq))
		freqs |= R:freq
	if (R:multifreq && islist(R:multifreqlist))
		for (var/f in R:multifreqlist)
			if (!isnull(f))
				freqs |= f
	var/list/seen = alist()
	var/list/out = list()
	for (var/f in freqs)
		for (var/obj/rec as anything in civ_radio_subscribers(f))
			if (seen[rec])
				continue
			seen[rec] = TRUE
			if (istype(rec, /obj/structure/radio) || istype(rec, /obj/item/weapon/radio))
				out += rec
	return out

/// Returns TRUE when the original transmitter matches this radio's frequencies.
/obj/item/weapon/radio/proc/check_freq(var/obj/original)
	// A crystal unit (gem_science.dm) also holds a receiver to its second frequency; a crew headset (crew_comms.dm) hears its department channels.
	return radio_transmitter_frequency_matches(original, freq, multifreq, multifreqlist) || radio_crystal_matches(original, freq, multifreq, multifreqlist) || radio_crew_channel_matches(original, freq)

/// Returns TRUE when the original transmitter matches this radio's frequencies.
/obj/structure/radio/proc/check_freq(var/obj/original)
	// A crystal unit (gem_science.dm) also holds a receiver to its second frequency; a crew headset (crew_comms.dm) hears its department channels.
	return radio_transmitter_frequency_matches(original, freq, multifreq, multifreqlist) || radio_crystal_matches(original, freq, multifreq, multifreqlist) || radio_crew_channel_matches(original, freq)

// Local transmitters match their own channels against the receiver's frequency.
/// Returns TRUE when the original radio, or its multifrequency list, can hear the source frequency.
/proc/radio_transmitter_frequency_matches(var/obj/original, source_freq, source_multifreq, list/source_multifreqlist)
	if (!original)
		return
	var/obj/item/weapon/radio/R = null
	var/obj/structure/radio/SR = null
	if (istype(original, /obj/item/weapon/radio))
		R = original
	else if (istype(original, /obj/structure/radio))
		SR = original
	else
		return FALSE
	if (SR)
		if (source_multifreq)
			if (SR.multifreq)
				for (var/f in source_multifreqlist)
					if (f in SR.multifreqlist)
						return TRUE
			else if (SR.freq in source_multifreqlist)
				return TRUE
		else if (SR.multifreq)
			if (source_freq in SR.multifreqlist)
				return TRUE
		else if (SR.freq == source_freq)
			return TRUE
	else if (R)
		if (source_multifreq)
			if (R.multifreq)
				for (var/f in source_multifreqlist)
					if (f in R.multifreqlist)
						return TRUE
			else if (R.freq in source_multifreqlist)
				return TRUE
		else if (R.multifreq)
			if (source_freq in R.multifreqlist)
				return TRUE
		else if (R.freq == source_freq)
			return TRUE
	return FALSE

/// Returns TRUE when the radio has cable power, switching it on.
/obj/structure/radio/proc/check_power()
	if (!powersource || powerneeded == 0)
		return FALSE
	else
		if (draw_cable_power())
			if (!on)
				on = TRUE
			return TRUE
		else
			if (on)
				powersource.update_power(-powerneeded,1,src)
				on = FALSE
			return FALSE


/obj/structure/radio/attack_hand(var/mob/attacker)
	interact(attacker)

/obj/structure/radio/interact(var/mob/m)
	radio_interact(src, m)

/obj/structure/radio/Topic(href, href_list, hsrc)
	radio_topic(src, usr, href_list)

/obj/structure/radio/verb/name_radio()
	set category = null
	set name = "Name"
	set desc = "Name this radio."
	set src in view(1)
	radio_name_prompt(src, usr)

/// Opens the radio's interface for mob m.
/obj/structure/radio/proc/do_html(var/mob/m)
	if (m)
		ui_interact(m)

/obj/structure/radio/ui_actions(ui_key)
	return list("set_frequency", "receiver", "transmitter", "radio_music")

/obj/structure/radio/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	if (action != "radio_music")
		return ..()
	var/mob/living/human/H = viewer
	if (istype(H) && src.user == H && H.z == z && within_reach(H, src) && radio_tuning_available(src, H))
		civ_radio_music_service().open_receiver(src, H)
	return TRUE

/obj/structure/radio/ui_interact(mob/viewer, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	var/style = "Radio Receiver/Transmitter"
	if (receiver && !transmitter)
		style = "Radio Receiver"
	if (!receiver && transmitter)
		style = "Radio Transmitter"
	var/unpowered = check_power() == FALSE && powerneeded > 0
	var/music = !unpowered && music_channel() && civ_radio_music_service().has_radio_tracks
	radio_panel(src, viewer, style, unpowered, ui, force_open, music)

/// Broadcasts msg from speaker over this radio using the given verbage.
/obj/structure/radio/proc/broadcast(var/msg, var/mob/living/human/speaker, var/verbage = "says")
	radio_broadcast(src, msg, speaker, verbage)

// Shared by /obj/structure/radio and /obj/item/weapon/radio. The two sit in
// different type trees but carry the same tuning vars (freq, receiver,
// transmitter, receiver_on, transmitter_on, multifreq, multifreqlist,
// multifreqlist_selectable, user) and procs (do_html, check_freq), so R's vars
// are read by name.
/// Starts or checks a user m using radio R, making sure only one player uses it at a time.
/proc/radio_interact(obj/R, mob/m)
	if (R:user)
		if (!in_range(R, R:user))
			SET_WEAK_ON(R, user, null)
	restart:
	var/mob/current = R:user
	if (current && current != m)
		if (window_viewer(current))
			return
		else
			SET_WEAK_ON(R, user, null)
			goto restart
	else
		SET_WEAK_ON(R, user, m)
		R:do_html(m)

// The radio's window: its frequency and the switches this set has.
/// Opens the radio panel window for user on radio R, showing frequency and power controls.
/proc/radio_panel(obj/R, mob/user, style, unpowered, datum/nanoui/ui, force_open = TRUE, music = FALSE)
	var/list/rows = list()
	if (unpowered)
		rows += list(panel_row("Power", "Off", "warn"))
	else
		rows += list(panel_row("Frequency", R:multifreq ? "[R:freq]" : radio_freq_text(R:freq), buttons = list(panel_button("Change", "set_frequency"))))
		if (!R:multifreq)
			rows += list(panel_row("Band", radio_band_text(R:freq), "muted"))
		if (R:transmitter)
			rows += list(panel_row("Transmitter", R:transmitter_on ? "On" : "Off", R:transmitter_on ? "good" : "muted", list(panel_button(R:transmitter_on ? "Turn off" : "Turn on", "transmitter"))))
		if (R:receiver)
			rows += list(panel_row("Receiver", R:receiver_on ? "On" : "Off", R:receiver_on ? "good" : "muted", list(panel_button(R:receiver_on ? "Turn off" : "Turn on", "receiver"))))
		if (music)
			rows += list(panel_row("Radio music", buttons = list(panel_button("Listen to music", "radio_music"))))
	R.open_panel(user, R.name, 400, 300, list(panel_section(style, rows = rows)), ui = ui, force_open = force_open)

// Prompts can suspend while either participant moves or becomes unusable.
/// Returns TRUE when user is close enough, upright and has hands free to tune radio R.
/proc/radio_tuning_available(obj/R, mob/user)
	return !QDELETED(R) && !QDELETED(user) && !user.lying && in_range(R, user) && user.can_use_hands()

/// Handles the radio panel buttons pressed by user on radio R.
/proc/radio_topic(obj/R, mob/user, list/href_list)
	if (QDELETED(R) || QDELETED(user) || user.lying)
		return

	user.face_atom(R)

	if (!in_range(R, user))
		to_chat(user, "<span class = 'danger'>Get close to the [R] to use it.</span>")
		return FALSE

	if (!user.can_use_hands())
		to_chat(user, "<span class = 'danger'>You have no hands to use this with.</span>")
		return FALSE

	if (href_list["set_frequency"])
		if (R:multifreq)
			var/input = WWinput(user, "Choose the frequency to broadcast to:", "Radio", R:freq, R:multifreqlist_selectable)
			if (!input || !radio_tuning_available(R, user) || input == R:freq)
				return
			var/old_freq = R:freq
			R:freq = input
			if (!(old_freq in R:multifreqlist))
				civ_radio_retune(R, old_freq, R:freq)
			civ_radio_music?.box_changed(R)
			to_chat(user, "Frequency set to <b>[R:freq]</b>.")
			R:do_html(user)
			return

		else
			// Each set tunes its own era's bands (radio_bands.dm).
			var/input = radio_tune_prompt(R, user)
			if (!input || !radio_tuning_available(R, user))
				return
			var/old_freq = R:freq
			R:freq = sanitize_integer(input, min=R:tune_min, max=R:tune_max, default=R:tune_min)
			civ_radio_retune(R, old_freq, R:freq)
			civ_radio_music?.box_changed(R)
			to_chat(user, "Frequency set to [radio_freq_text(R:freq)]: [radio_band_text(R:freq)].")
			R.desc = "Used to communicate with distant places. Set to [radio_freq_text(R:freq)]."
			R:do_html(user)
			return

	if (href_list["receiver"])
		if (R:receiver)
			R:receiver_on = !R:receiver_on
			civ_radio_music?.box_changed(R)
			R:do_html(user)
			return

	if (href_list["transmitter"])
		if (R:transmitter)
			R:transmitter_on = !R:transmitter_on
			R:do_html(user)
			return

	R:do_html(user)

/// Asks user whether to name radio R and applies the chosen name.
/proc/radio_name_prompt(obj/R, mob/user)
	var/yn = player_input(user, "Name this radio?", null, null, "anything", list("Yes", "No"), FALSE)
	if (yn == "Yes")
		var/_name = player_input(user, "What name?", null, null, "text", null, FALSE)
		R.name = sanitize(_name, 20)

/// Sends the spoken msg from speaker through radio R to hearers tuned to its frequency.
/proc/radio_broadcast(obj/R, msg, mob/living/human/speaker, verbage = "says", datum/source = null)
	// ignore emotes.
	if (dd_hasprefix(msg, "*"))
		return
	if (!R:transmitter || !R:transmitter_on)
		return
	// Integrated circuits listen to the same transmission as people do. The
	// source is set when a circuit asked for the broadcast, so it cannot hear
	// itself. This has to run before the human listeners: they may delete R.
	wiremod_radio_heard(R:freq, msg, speaker, source, R)
	sea_rdf_heard(R) // a direction finder can take its bearing (naval/sea_heading_instruments.dm)
	var/list/tried_mobs = alist()
	var/list/targets = civ_radio_collect_targets(R)
	for (var/obj/rec as anything in targets)
		if (QDELETED(rec) || !R:check_freq(rec))
			continue
		if (istype(rec, /obj/structure/radio))
			var/obj/structure/radio/sradio = rec
			if (!sradio.receiver_on || !(sradio.check_power() || sradio.powerneeded == 0))
				continue
			var/turf/rt = get_turf(sradio)
			if (!rt)
				continue
			for (var/mob/living/human/hearer in view(7, rt))
				if (tried_mobs[hearer] || hearer.stat != CONSCIOUS || !hearer.broadcast_online())
					continue
				tried_mobs[hearer] = TRUE
				hearer.hear_radio(msg, verbage, speaker.default_language, speaker, sradio, R)
		else if (istype(rec, /obj/item/weapon/radio))
			var/obj/item/weapon/radio/iradio = rec
			if (!iradio.receiver_on)
				continue
			if (isturf(iradio.loc))
				for (var/mob/living/human/hearer in view(2, iradio.loc))
					if (tried_mobs[hearer] || hearer.stat != CONSCIOUS || !hearer.broadcast_online())
						continue
					tried_mobs[hearer] = TRUE
					hearer.hear_radio(msg, verbage, speaker.default_language, speaker, iradio, R)
			else
				var/mob/living/human/carrier = civ_radio_carrier(iradio)
				if (carrier && !tried_mobs[carrier] && carrier.stat == CONSCIOUS && carrier.broadcast_online())
					tried_mobs[carrier] = TRUE
					carrier.hear_radio(msg, verbage, speaker.default_language, speaker, iradio, R)
	// let observers hear it
	for (var/mob/observer/O in mob_list)
		if (O.is_spirit_observer())
			continue
		O.hear_radio(msg, verbage, speaker.default_language, speaker, R, R)
	// other lands, through a keyed relay station (radio_relay.dm)
	// other lands need a set that reaches the surface (radio_underground.dm)
	radio_underground_warn(R, speaker)
	if (!radio_jammed(R) && radio_reaches_surface(R, R:freq))
		civ_relay_outbound(R:freq, speaker, radio_scrambled_text(R, null, msg), verbage)
	// strong sets make nearby rusty metal hum along (rusty_bolt.dm)
	rusty_bolt_from_radio(R, msg, speaker)

//broadcasts an announcement on the Police/Emergency frequency
/// Broadcasts msg on frequency tfreq to every listener with a radio tuned to it.
/proc/global_broadcast(var/tfreq, var/msg)

	var/list/tried_mobs = alist()
	for (var/obj/rec as anything in civ_radio_subscribers(tfreq))
		if (QDELETED(rec))
			continue
		if (istype(rec, /obj/structure/radio))
			var/obj/structure/radio/sradio = rec
			if (!sradio.receiver_on || sradio.freq != tfreq || !(sradio.check_power() || sradio.powerneeded == 0))
				continue
			var/turf/rt = get_turf(sradio)
			if (!rt)
				continue
			for (var/mob/living/human/hearer in view(7, rt))
				if (tried_mobs[hearer] || hearer.stat != CONSCIOUS || !hearer.broadcast_online())
					continue
				tried_mobs[hearer] = TRUE
				hearer.hear_radio_broadcast(msg, sradio)
		else if (istype(rec, /obj/item/weapon/radio))
			var/obj/item/weapon/radio/iradio = rec
			if (!iradio.receiver_on || iradio.freq != tfreq)
				continue
			if (isturf(iradio.loc))
				for (var/mob/living/human/hearer in range(1, iradio.loc))
					if (tried_mobs[hearer] || hearer.stat != CONSCIOUS || !hearer.broadcast_online())
						continue
					tried_mobs[hearer] = TRUE
					hearer.hear_radio_broadcast(msg, iradio)
			else
				var/mob/living/human/carrier = civ_radio_carrier(iradio)
				if (carrier && !tried_mobs[carrier] && carrier.stat == CONSCIOUS && carrier.broadcast_online())
					tried_mobs[carrier] = TRUE
					carrier.hear_radio_broadcast(msg, iradio)
	// let observers hear it
	for (var/mob/observer/O in mob_list)
		if (O.is_spirit_observer())
			continue
		O.hear_radio_broadcast(msg, null)

/// Shows a heard radio message to this mob, handling sleep, deafness and language.
/mob/proc/hear_radio_broadcast(var/message, var/obj/origin = null, var/obj/destination = null)

	if ((!client && !discord_play_session(src)) || !message)
		return

	message = capitalize(message)
	if (origin && !destination)
		destination = origin
	if (sleeping || stat==1) //If unconscious or sleeping
		hear_sleep(message)
		return

	if ((sdisabilities & DEAF) || ear_deaf || find_trait("Deaf"))
		if (prob(20))
			to_chat(src, "<span class='warning'>You feel the radio vibrate but can hear nothing from it!</span>")
	else
		var/fontsize = 2
		var/full_message = ""
		if (origin)
			if (istype(origin, /obj/structure/radio))
				var/obj/structure/radio/RD = origin
				if (RD)
					full_message = "<font size = [fontsize] color=#FFAE19><b>[origin.name], <i>[radio_freq_text(RD.freq)]</i>:</font></b><font size = [fontsize]> <b>Dispatch</b>: \"[message]\"</font>"
			else
				var/obj/item/weapon/radio/RD = origin
				if (RD)
					full_message = "<font size = [fontsize] color=#FFAE19><b>[origin.name], <i>[radio_freq_text(RD.freq)]</i>:</font></b><font size = [fontsize]> <b>Dispatch</b>: \"[message]\"</font>"
		else
			full_message = "<font size = [fontsize] color=#FFAE19><b>Radio:</font></b><font size = [fontsize]>\"[message]\"</font>"
		on_hear_radio(destination, full_message)

/obj/structure/radio/transmitter
	name = "radio transmitter"
	icon_state = "radio_transmitter"
	transmitter = TRUE
	receiver = FALSE
	receiver_on = FALSE
	transmitter_on = TRUE
	powerneeded = 20

/obj/structure/radio/transmitter/nopower
	powerneeded = 0

/obj/structure/radio/transmitter_receiver
	name = "two-way radio"
	icon_state = "radio"
	transmitter = TRUE
	receiver = TRUE
	receiver_on = TRUE
	transmitter_on = TRUE
	powerneeded = 20

/obj/structure/radio/transmitter_receiver/nopower
	powerneeded = 0

/obj/structure/radio/transmitter_receiver/nopower/tank
	name = "tank radio"
	desc = "A small and robust tank radio, allowing you to communicate with your fellows over long distances."
	icon_state = "tankradio"
	transmitter = TRUE
	receiver = TRUE
	receiver_on = TRUE
	transmitter_on = TRUE

/obj/structure/radio/transmitter_receiver/nopower/tank/New()
	..()
	desc = "A small and robust tank radio, allowing you to communicate with your fellows over long distances. Set to [freq]kHz."
	civ_radio_register(src)

/obj/structure/radio/transmitter_receiver/nopower/tank/faction1/New()
	..()
	freq = FREQ1
	desc = "A small and robust tank radio, allowing you to communicate with your fellows over long distances. Set to [freq]kHz."
	civ_radio_register(src)

/obj/structure/radio/transmitter_receiver/nopower/tank/faction2/New()
	..()
	freq = FREQ2
	desc = "A small and robust tank radio, allowing you to communicate with your fellows over long distances. Set to [freq]kHz."
	civ_radio_register(src)

/obj/structure/radio/transmitter_receiver/nopower/faction1/New()
	..()
	freq = FREQ1
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/structure/radio/transmitter_receiver/nopower/faction2/New()
	..()
	freq = FREQ2
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)

/obj/structure/radio/receiver/loudspeaker
	name = "loudspeaker"
	icon_state = "loudspeaker"
	transmitter = FALSE
	receiver = TRUE
	receiver_on = TRUE
	transmitter_on = FALSE
	powerneeded = 0

/obj/structure/radio/receiver/loudspeaker/faction1/New()
	..()
	freq = FREQ1
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)

/obj/structure/radio/New()
	..()
	civ_radio_register(src)

/obj/structure/radio/Destroy()
	civ_radio_unregister(src)
	return ..()

/obj/structure/radio/after_load()
	. = ..()
	civ_radio_register(src)

/obj/structure/radio/faction1/New()
	freq = FREQ1
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	powerneeded = 0
	civ_radio_register(src)
/obj/structure/radio/faction2/New()
	freq = FREQ2
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	powerneeded = 0
	civ_radio_register(src)
/obj/structure/radio/receiver/loudspeaker/faction2/New()
	..()
	freq = FREQ2
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/structure/radio/attackby(obj/item/W as obj, mob/user as mob)
	if (radio_scrambler_attackby(src, W, user))
		return
	if (!anchored && !is_tool(W, TOOL_WRENCH))
		to_chat(user, "<span class='notice'>Fix the radio in place with a wrench first.</span>")
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, "There's already a cable connected here! Split it further from the [src].")
			return
		var/obj/item/stack/cable_coil/CC = W
		SET_LAZY(powersource, CC.place_turf(get_turf(src), user, turn(get_dir(user,src),180)))
		if (!powersource)
			return
		powersource.connections += src
		var/opdir1 = 0
		var/opdir2 = 0
		if (powersource.tiledir == "horizontal")
			opdir1 = 4
			opdir2 = 8
		else if  (powersource.tiledir == "vertical")
			opdir1 = 1
			opdir2 = 2
		powersource.update_icon()

		if (opdir1 != 0 && opdir2 != 0)
			for(var/obj/structure/cable/NCOO in storey_contents(get_turf(get_step(powersource,opdir1)), src))
				if ((NCOO.tiledir == powersource.tiledir) && NCOO != powersource)
					if (!(powersource in NCOO.connections) && !list_cmp(powersource.connections, NCOO.connections))
						NCOO.connections += powersource
					if (!(NCOO in powersource.connections) && !list_cmp(powersource.connections, NCOO.connections))
						powersource.connections += NCOO
					to_chat(user, "You connect the two cables.")

			for(var/obj/structure/cable/NCOC in storey_contents(get_turf(get_step(powersource,opdir2)), src))
				if ((NCOC.tiledir == powersource.tiledir) && NCOC != powersource)
					if (!(powersource in NCOC.connections) && !list_cmp(powersource.connections, NCOC.connections))
						NCOC.connections += powersource
					if (!(NCOC in powersource.connections) && !list_cmp(powersource.connections, NCOC.connections))
						powersource.connections += NCOC
		to_chat(user, "You connect the cable to the [src].")
	else
		..()

////////////////PORTABLE RADIOS//////////////////
/obj/item/weapon/radio
	name = "portable radio"
	desc = "Used to communicate with distant places. Set to 150kHz."
	icon = 'icons/obj/device.dmi'
	icon_state = "portable_radio"
	item_state = "portable_radio"
	flammable = FALSE
	density = FALSE
	opacity = FALSE
	var/freq = 150 // kHz; its band decides how far it carries (radio_bands.dm)
	var/receiver = TRUE
	var/transmitter = TRUE
	var/receiver_on = TRUE
	var/transmitter_on = TRUE
	var/tmp/mob/user = null
	powerneeded = 0
	var/on = FALSE
	force = 4.0
	throwforce = 3.0

	var/multifreq = FALSE
	var/list/multifreqlist = list(150)
	var/list/multifreqlist_selectable = list(150)
	var/tmp/list/subscribed_freqs = null
	attack_verb = list("bashed", "bludgeoned", "whacked")
	sharp = FALSE
	edge = FALSE
	w_class = ITEM_SIZE_LARGE
	slot_flags = SLOT_BACK
	nothrow = TRUE
/obj/item/weapon/radio/New()
	..()
	civ_radio_register(src)

/obj/item/weapon/radio/Destroy()
	civ_radio_unregister(src)
	return ..()

/obj/item/weapon/radio/after_load()
	. = ..()
	civ_radio_register(src)

/obj/item/weapon/radio/faction1/New()
	..()
	freq = FREQ1
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/item/weapon/radio/faction1/spaceradio
	icon_state = "portable_radio_space"
	item_state = "portable_radio_space"
/obj/item/weapon/radio/faction2/New()
	..()
	freq = FREQ2
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/item/weapon/radio/faction2/spaceradio
	icon_state = "portable_radio_space"
	item_state = "portable_radio_space"

/obj/item/weapon/radio/attack_self(mob/user)
	interact(user)

/obj/item/weapon/radio/interact(var/mob/m)
	radio_interact(src, m)

/obj/item/weapon/radio/Topic(href, href_list, hsrc)
	radio_topic(src, usr, href_list)

/obj/item/weapon/radio/verb/name_radio()
	set category = null
	set name = "Name"
	set desc = "Name this radio."
	set src in view(1)
	radio_name_prompt(src, usr)

/// Opens the radio's interface for mob m.
/obj/item/weapon/radio/proc/do_html(var/mob/m)
	if (m)
		ui_interact(m)

/obj/item/weapon/radio/ui_actions(ui_key)
	return list("set_frequency", "receiver", "transmitter")

/obj/item/weapon/radio/ui_interact(mob/viewer, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	radio_panel(src, viewer, "Portable radio", FALSE, ui, force_open)

/// Broadcasts msg from speaker over this radio using the given verbage.
/obj/item/weapon/radio/proc/broadcast(var/msg, var/mob/living/human/speaker, var/verbage = "says")
	radio_broadcast(src, msg, speaker, verbage)

/obj/item/weapon/radio/galacticbattles
	name = "portable communications backpack"
	desc = "Used to communicate with others from a far. Set to 150kHz."
	icon = 'icons/obj/device.dmi'
	icon_state = "portable_radio_space"
	item_state = "portable_radio_space"
	flammable = FALSE
	density = FALSE
	opacity = FALSE
	powerneeded = 0
	force = 4.0
	throwforce = 3.0

//////////////"POUCH SLOT" RADIOS///////////////////////////
//For modern radios worn on your chest
/obj/item/weapon/radio/walkietalkie
	name = "walkie-talkie radio"
	desc = "Used to communicate with distant places. Set to 40 MHz."
	freq = 40000
	icon = 'icons/obj/device.dmi'
	icon_state = "walkietalkie"
	item_state = "walkietalkie"
	flammable = FALSE
	density = FALSE
	opacity = FALSE
	powerneeded = 0
	w_class = ITEM_SIZE_SMALL
	slot_flags = SLOT_BELT|SLOT_ID
	nothrow = FALSE
	icon_override = 'icons/mob/pouch.dmi'

/obj/item/weapon/radio/walkietalkie/yellow
	icon_state = "walkietalkie2"
	item_state = "walkietalkie2"

/obj/item/weapon/radio/walkietalkie/faction1/New()
	..()
	freq = FREQ1
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)

/obj/item/weapon/radio/walkietalkie/faction2/New()
	..()
	freq = FREQ2
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)

/obj/item/weapon/radio/walkietalkie/faction1/earradio1
	icon_state = "radio_headset"
	item_state = "radio_headset"
	slot_flags = SLOT_EARS | SLOT_TWOEARS
	var/ear_safety = 2

/obj/item/weapon/radio/walkietalkie/faction2/earradio2
	icon_state = "radio_headset"
	item_state = "radio_headset"
	slot_flags = SLOT_EARS | SLOT_TWOEARS
	var/ear_safety = 2

//////////////EAR-WORN RADIO HEADSETS///////////////////////////
//Craftable from the 2013 (modern) age. Works like any portable radio: it hears
//every radio on its frequency, and while worn you transmit by starting a
//message with ";". Use "Tune Headset" to change the frequency without taking it off.
/obj/item/weapon/radio/walkietalkie/headset
	name = "radio headset"
	desc = "A lightweight radio headset worn on one ear. Start a message with ; to talk on it. Set to 446 MHz."
	freq = 446000
	icon_state = "radio_headset"
	item_state = "headset"
	w_class = ITEM_SIZE_SMALL
	slot_flags = SLOT_EARS
	icon_override = null
	force = 1.0
	throwforce = 1.0

/obj/item/weapon/radio/walkietalkie/headset/verb/tune_headset()
	set category = "IC"
	set name = "Tune Headset"
	set desc = "Change your headset's frequency or switch its transmitter and receiver."
	set src in usr

	if (usr.stat || usr.restrained())
		return
	interact(usr)

/obj/item/weapon/radio/walkietalkie/faction1/comlink
	name = "comlink"
	icon_state = "comlink"
	item_state = "comlink"

/obj/item/weapon/radio/walkietalkie/faction2/comlink
	name = "comlink"
	icon_state = "comlink"
	item_state = "comlink"

/obj/item/weapon/radio/walkietalkie/factionred/New()
	..()
	freq = FREQR
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)

/obj/item/weapon/radio/walkietalkie/factionblue/New()
	..()
	freq = FREQB
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/item/weapon/radio/walkietalkie/factionyellow/New()
	..()
	freq = FREQY
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/item/weapon/radio/walkietalkie/factiongreen/New()
	..()
	freq = FREQG
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/item/weapon/radio/walkietalkie/factionmckellen/New()
	..()
	freq = FREQM
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)
/obj/item/weapon/radio/walkietalkie/factionpolice/New()
	..()
	freq = FREQP
	desc = "Used to communicate with distant places. Set to [freq]kHz."
	civ_radio_register(src)

/obj/item/weapon/radio/walkietalkie/red/New()
	..()
	name = "Red radio"
	freq = "Red (private)"
	multifreq = TRUE
	multifreqlist = list("Red (private)","Blue to Red","Red to Blue","Green to Red","Red to Green","Yellow to Red", "Red to Yellow")
	multifreqlist_selectable = list("Red (private)","Red to Blue","Red to Green","Red to Yellow")
	desc = "Used to communicate with distant places."
	civ_radio_register(src)
/obj/item/weapon/radio/walkietalkie/green/New()
	..()
	name = "Green radio"
	freq = "Green (private)"
	multifreq = TRUE
	multifreqlist = list("Green (private)","Blue to Green","Green to Blue","Red to Green","Green to Red", "Yellow to Green", "Green to Yellow")
	multifreqlist_selectable = list("Green (private)","Green to Blue","Green to Red","Green to Yellow")
	desc = "Used to communicate with distant places."
	civ_radio_register(src)
/obj/item/weapon/radio/walkietalkie/blue/New()
	..()
	name = "Blue radio"
	freq = "Blue (private)"
	multifreq = TRUE
	multifreqlist = list("Blue (private)","Red to Blue","Blue to Red","Green to Blue","Blue to Green","Yellow to Blue", "Blue to Yellow")
	multifreqlist_selectable = list("Blue (private)","Blue to Red","Blue to Green","Blue to Yellow")
	desc = "Used to communicate with distant places."
	civ_radio_register(src)
/obj/item/weapon/radio/walkietalkie/yellow/New()
	..()
	name = "Yellow radio"
	freq = "Yellow (private)"
	multifreq = TRUE
	multifreqlist = list("Yellow (private)","Blue to Yellow","Yellow to Blue","Green to Yellow","Yellow to Green","Red to Yellow", "Yellow to Red")
	multifreqlist_selectable = list("Yellow (private)","Yellow to Blue","Yellow to Green","Yellow to Red")
	desc = "Used to communicate with distant places."
	civ_radio_register(src)



/// Returns the text a speaker sends when reporting location, or message unchanged outside campaign maps.
/proc/reploc(message,mob/living/human/speaker)
	if (map.campaign)
		return "Reporting in, current location is [speaker.get_coded_loc(speaker)] ([speaker.x],[speaker.y])."
	else
		return message
/// Converts sheriff office ten-codes in message into plain phrases for Sheriff Office speakers, otherwise returns message.
/proc/ten_code(message,mob/living/human/speaker)
	if (!speaker)
		return message
	if (speaker.civilization != "Sheriff Office")
		return message
	var/dmessage = message
	dmessage = splittext(dmessage,"10-")
	var/tcode = copytext(dmessage[2],1)
	var/converted = FALSE
	switch(tcode)
		if ("0")
			converted = TRUE
			dmessage = "10-0: <b>On my way</b>, currently at [speaker.get_coded_loc(speaker)] ([speaker.x],[speaker.y])."
		if ("1")
			converted = TRUE
			dmessage = "10-1: Reporting in, current location is [speaker.get_coded_loc(speaker)] ([speaker.x],[speaker.y])."
		if ("2")
			converted = TRUE
			dmessage = "10-2: Reporting in, currently available."
		if ("3")
			converted = TRUE
			dmessage = "10-3: Reporting in, currently busy."
		if ("4")
			converted = TRUE
			dmessage = "10-4: Affirmative!"
		if ("5")
			converted = TRUE
			dmessage = "10-5: Negative!"
		if ("6")
			converted = TRUE
			dmessage = "10-6: Returning to the station."
		if ("7")
			converted = TRUE
			dmessage = "10-7: Prisoner in custody."
		if ("8")
			converted = TRUE
			dmessage = "10-8: NEED IMMEDIATE ASSISTANCE AT [speaker.get_coded_loc()] ([speaker.x],[speaker.y])!"

	if (converted)
		return dmessage
	else
		return message

/obj/structure/radio/transmitter/nopower/microphone
	name = "microphone"
	desc = "Used to communicate to distant places. Set to 150kHz."
	icon_state = "mic"
	w_class = ITEM_SIZE_SMALL
	density = FALSE
	opacity = FALSE
	anchored = FALSE
	nothrow = FALSE

/obj/structure/radio/transmitter/nopower/microphone/wired
	name = "wired microphone"
	desc = "Used to communicate to distant places. Set to 150kHz."
	icon_state = "mic2"

/obj/structure/radio/transmitter/nopower/microphone/desk
	name = "desk microphone"
	desc = "A microphone on a weighted stand, wired to a transmitter. Set to 150kHz."
	icon_state = "radio_mic1"

/obj/structure/radio/transmitter/nopower/microphone/desk/ring
	name = "ring microphone"
	desc = "A microphone hung on springs inside a ring, so bumps to the desk are not heard. Set to 150kHz."
	icon_state = "radio_mic2"

/obj/structure/radio/transmitter/nopower/microphone/desk/slim
	name = "slim desk microphone"
	desc = "A narrow microphone on a short stand, wired to a transmitter. Set to 150kHz."
	icon_state = "radio_mic3"
