// ============================================================
// The divine voice (staff-played gods plan, PR 2). Hidden mechanic: keep it
// out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// - Speak to the faithful: one message from a god to every follower of it who
//   is online, in every region, as a voice in their head in the god's colour.
//   Nobody nearby sees it. GOD_BALANCE "voice_daily" (6) a day per god,
//   counted across regions in the pantheon file.
// - Pantheon channel: a private channel for staff who play a god, to plan
//   feuds and events. Lines show divine names, never ckeys.
// - Name alerts: when someone says a god's name aloud or in a prayer, the
//   staff member playing it gets a quiet line. Off by default; each god picks
//   off, followers only, or everyone (Divine Patron > Pantheon).
//
// Other regions hear the voice and the channel through the admin chat ring
// on the transfer agent (region_asay.dm): the envelope's rank carries
// "divine-voice:<god>" or "divine-pantheon", and it is marked as already
// posted so no region ever sends it to Discord. Receiving worlds hand those
// envelopes here instead of showing them as admin chat.
// ============================================================

#define DIVINE_VOICE_MAX 300           // characters in one message to the faithful
#define DIVINE_VOICE_RANK "divine-voice:"
#define DIVINE_PANTHEON_RANK "divine-pantheon"
#define DIVINE_ALERT_REFRESH 600       // deciseconds between rebuilding the alert list
#define DIVINE_ALERT_GAP 600           // deciseconds between alerts for one speaker and god

var/global/list/divine_alert_gods = null      // god key -> list(name, mode); gods with alerts on
var/global/divine_alert_gods_at = 0
var/global/list/divine_alert_next = null      // "god|ckey" -> world.time the next alert may come

// ---- Speak to the faithful -------------------------------------------------------

// Returns how many followers here heard it, or null when it was refused.
/client/proc/divine_speak_faithful(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return null
	if (!god_feature_enabled("voice"))
		to_chat(src, SPAN_WARNING("The divine voice is switched off in config/god_balance.json."))
		return null
	if (pantheon_god_fallen(god))
		return null
	var/cap = god_balance_num("voice_daily", 6)
	var/left = cap - pantheon_daily_count(god, "voice")
	if (left <= 0)
		to_chat(src, SPAN_WARNING("[divine_label_for(god)] has spoken to the faithful [cap] times today. The voice returns tomorrow."))
		return null
	var/msg = player_input(src, "What do you say to every follower of [divine_label_for(god)], in every region? They hear it as a voice in their head. [left] left today.", "Speak to the faithful", null, "message", null, TRUE)
	msg = trim(sanitize(msg, DIVINE_VOICE_MAX))
	if (!length(msg) || !divine_rights() || divine_claim_of(src) != god)
		return null
	if (!pantheon_daily_use(god, "voice", cap))
		return null
	. = divine_voice_everywhere(god, ckey, msg)
	divine_log_add(god, ckey, "spoke to the faithful", null, 0, copytext(msg, 1, 120))
	to_chat(src, SPAN_NOTICE("[.] follower\s here heard you. Followers in other regions hear it shortly."))

// A god's words to its followers here and in every other region. Returns how many heard it here.
/proc/divine_voice_everywhere(god, speaker_ckey, msg)
	. = divine_voice_deliver(god, msg)
	divine_voice_outbound(divine_label_for(god), speaker_ckey, msg, "[DIVINE_VOICE_RANK][god]")

// Shows one message from a god to its followers in this world.
/proc/divine_voice_deliver(god, msg)
	. = 0
	var/key = divine_book_key(god)
	if (!key || !istext(msg) || !length(msg))
		return
	var/colour = pantheon_colour_hex(key)
	var/label = divine_label_for(key)
	divine_voice_remember(key, msg) // divine_trials.dm: the Champion may echo it
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || (!H.client && !discord_play_session(H)) || H.stat == DEAD || divine_book_key(H.divine_patron) != key || H.faith_god_dormant())
			continue
		to_chat(H, "<span style='color:[colour]'><i>A voice fills your mind, and you know it for [label]:</i> <b>[msg]</b></span>")
		.++

// Divine Sight verbs (divine_sight.dm lists them).
/mob/observer/ghost/proc/divine_speak_faithful_verb()
	set category = "Divine"
	set name = "Speak to the Faithful"
	set desc = "Speak to every follower of your god, in every region."
	if (!divine_allowed() || !client)
		return
	var/god = divine_claim_of(client)
	if (!god)
		to_chat(src, SPAN_WARNING("Speak as your god first (Divine Patron > Speak as a god)."))
		return
	client.divine_speak_faithful(god)

/mob/observer/ghost/proc/divine_pantheon_say_verb()
	set category = "Divine"
	set name = "Pantheon Channel"
	set desc = "Speak to the other staff who play gods."
	if (!divine_allowed() || !client)
		return
	client.divine_pantheon_say()

// ---- Pantheon channel --------------------------------------------------------------

// Staff who play a god that has not fallen, online here.
/proc/divine_pantheon_members()
	. = list()
	for (var/client/C in clients)
		if (!divine_client_allowed(C)) // divine_god_role.dm
			continue
		var/list/entry = divine_identity_of(C.ckey)
		if (entry && !pantheon_god_fallen(entry["name"]))
			. += C

/client/proc/divine_pantheon_say()
	if (!divine_rights())
		return
	var/list/entry = divine_identity_of(ckey)
	if (!entry || pantheon_god_fallen(entry["name"]))
		to_chat(src, SPAN_WARNING("Only staff playing a god may speak in the pantheon."))
		return
	var/msg = player_input(src, "Say to the other gods (staff who play a god, in every region):", "Pantheon channel", null, "text", null, TRUE)
	msg = trim(sanitize(msg))
	if (!length(msg) || !divine_rights())
		return
	var/label = divine_identity_label(entry)
	divine_pantheon_show(label, msg, "")
	divine_voice_outbound(label, ckey, msg, DIVINE_PANTHEON_RANK)
	log_admin("PANTHEON: [key_name(src)] as [label]: [msg]")

/proc/divine_pantheon_show(label, msg, region)
	. = 0
	for (var/client/C in divine_pantheon_members())
		to_chat(C, "<span class='notice'><b>\[Pantheon\]</b>[length(region) ? " <small>\[[region]\]</small>" : ""] <b>[label]:</b> [msg]</span>")
		.++

// ---- Other regions -----------------------------------------------------------------

// Queues a voice or pantheon line on the admin chat ring, already "posted" so
// no region hands it to Discord.
/proc/divine_voice_outbound(label, speaker_ckey, msg, rank)
	if (!istext(label) || !istext(msg) || !length(msg) || !region_ooc_linked())
		return FALSE
	region_asay_outbound_queue += list(list("name" = copytext(label, 1, 64), "ckey" = speaker_ckey ? speaker_ckey : "god", "message" = msg, "rank" = rank, "posted" = TRUE, "queued" = world.time))
	if (region_asay_outbound_queue.len > 50)
		region_asay_outbound_queue.Cut(1, 2)
	return TRUE

/proc/divine_voice_envelope(list/envelope)
	var/rank = envelope["rank"]
	return istext(rank) && (rank == DIVINE_PANTHEON_RANK || findtext(rank, DIVINE_VOICE_RANK) == 1)

// An envelope from another region (region_asay_receive has checked its source and markup).
/proc/divine_voice_receive(list/envelope, source)
	var/rank = envelope["rank"]
	var/msg = envelope["message"]
	var/region_name = html_encode(region_ooc_region_name(source))
	if (rank == DIVINE_PANTHEON_RANK)
		var/label = html_encode(envelope["name"])
		log_admin("PANTHEON: \[[region_name]\] [label]: [msg]")
		return divine_pantheon_show(label, msg, region_name)
	var/god = divine_book_key(copytext(rank, length(DIVINE_VOICE_RANK) + 1))
	if (!god || !pantheon_god(god, FALSE) || pantheon_god_fallen(god))
		return FALSE
	log_game("Divine voice of [god] from [region_name]: [msg]")
	return divine_voice_deliver(god, msg)

// ---- Name alerts ---------------------------------------------------------------------

/proc/divine_alert_list()
	if (islist(divine_alert_gods) && world.time < divine_alert_gods_at)
		return divine_alert_gods
	divine_alert_gods = list()
	divine_alert_gods_at = world.time + DIVINE_ALERT_REFRESH
	var/list/L = pantheon_load()
	var/list/gods = L["gods"]
	for (var/key in gods)
		var/list/row = gods[key]
		if (row["alerts"] in list("followers", "all"))
			if (row["status"] != "fallen" && length(key) >= 3)
				divine_alert_gods[key] = row["alerts"]
	return divine_alert_gods

// Whether text holds the name as a word of its own (no letters either side).
/proc/divine_text_names(text, name)
	if (!istext(text) || !istext(name) || !length(name))
		return FALSE
	text = lowertext(text)
	var/at = findtext(text, name)
	while (at)
		var/before = at > 1 ? text2ascii(text, at - 1) : 32
		var/after_at = at + length(name)
		var/after = after_at <= length(text) ? text2ascii(text, after_at) : 32
		if (!divine_letter(before) && !divine_letter(after))
			return TRUE
		at = findtext(text, name, at + 1)
	return FALSE

/proc/divine_letter(code)
	return (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code >= 192

// Called when a living character speaks aloud (say.dm) or prays (pray.dm).
/mob/proc/divine_name_heard(text, how = "said")
	if (!istext(text) || !ckey)
		return 0
	var/list/gods = divine_alert_list()
	if (!gods.len)
		return 0
	. = 0
	var/mob/living/human/H = ishuman(src) ? src : null
	for (var/key in gods)
		if (!divine_text_names(text, key))
			continue
		if (gods[key] == "followers" && (!H || divine_book_key(H.divine_patron) != key))
			continue
		if (!islist(divine_alert_next))
			divine_alert_next = list()
		var/slot = "[key]|[ckey]"
		if (world.time < (divine_alert_next[slot] || 0))
			continue
		divine_alert_next[slot] = world.time + DIVINE_ALERT_GAP
		var/turf/T = get_turf(src)
		for (var/client/C in divine_staff_for(key))
			to_chat(C, "<span class='notice'><i>[divine_label_for(key)] hears its name:</i> [real_name ? real_name : name][divine_staff_client(C) ? " ([ckey])" : ""] [how] \"[text]\"[T ? " ([T.x], [T.y], [T.z])" : ""].</span>")
			.++

#undef DIVINE_VOICE_MAX
#undef DIVINE_VOICE_RANK
#undef DIVINE_PANTHEON_RANK
#undef DIVINE_ALERT_REFRESH
#undef DIVINE_ALERT_GAP
