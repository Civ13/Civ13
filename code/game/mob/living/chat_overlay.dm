// Overlay chat mostly ported from BurgerStation, 17/05/2020.
// Redesigned to use lightweight /datum/chat_caption_entry records driven by a
// single bucket-wheel scheduler (/datum/chat_overlay_wheel) instead of
// per-listener /obj/chat_text atoms and per-line spawn()/sleep() coroutines.

#define TILE_SIZE 32
#define SPEECH_CAPTION_COLUMNS 28
// The map draws maptext in 7pt sans-serif (skin.dmf); with its outline and
// Windows display scaling a line runs past 14 pixels, so leave room for 16.
#define SPEECH_CAPTION_LINE_HEIGHT 16
// A caption box keeps this much spare room so a larger font never clips a line.
#define SPEECH_CAPTION_BOX_SLACK 32
#define RUNECHAT_WHEEL_BUCKETS 64
#define RUNECHAT_WHEEL_TICK_DS 2
#define RUNECHAT_MAX_PER_VIEWER 12
#define RUNECHAT_MAX_TOTAL 512
#define RUNECHAT_WRAP_CACHE_LIMIT 256

/client
	var/list/stored_chat_text = list()
	var/list/seen_chat_text = list()

// Kept as a minimal type stub for callers doing istype(M, /obj/chat_text) or
// /obj/chat_text/craft_cargo() without allocating atoms per speech line.
/obj/chat_text
	name = "overlay"
	desc = "overlay object"
	mouse_opacity = FALSE
	plane = CHAT_PLANE
	icon = null

/obj/chat_text/Move()
	return FALSE

/obj/chat_text/forceMove(atom/destination, var/special_event, list/throw_hop_token = null)
	loc = null
	return FALSE

/image/var/target = null
/image/var/owner = null

var/global/datum/chat_overlay_wheel/chat_overlay_wheel = null

/proc/get_chat_overlay_wheel()
	if (!chat_overlay_wheel)
		chat_overlay_wheel = new
	return chat_overlay_wheel

/proc/chat_overlay_wheel_tick()
	if (!chat_overlay_wheel)
		return
	chat_overlay_wheel.tick()

/// Lightweight datum representing one active speech caption for one listener.
/datum/chat_caption_entry
	var/client/owner
	var/client/target
	LAZY_VAR(/mob, origin_mob)
	LAZY_VAR(/mob, target_mob)
	var/image/message
	var/pending_caption
	var/is_speech_caption = FALSE
	var/stack_y = 0
	var/caption_alignment = "bottom"
	var/reveal_at = 0
	var/fade_at = 0
	var/expires_at = 0
	var/bucket_slot = 0

/datum/chat_caption_entry/Destroy()
	if (owner)
		owner.stored_chat_text -= src
		owner.seen_chat_text -= src
		owner = null
	if (target)
		target.stored_chat_text -= src
		target.seen_chat_text -= src
		if (message)
			target.images -= message
		target = null
	SET_LAZY(origin_mob, null)
	SET_LAZY(target_mob, null)
	message = null
	pending_caption = null
	return ..()

/// Sets the caption maptext shown with this chat caption entry.
/datum/chat_caption_entry/proc/set_caption_text(text)
	if (message)
		message.maptext = "<center><span style=\"-dm-text-outline: 1 black; vertical-align: [caption_alignment];\">[text]</span></center>"

/// Single bucket-wheel scheduler for all active floating speech captions.
/datum/chat_overlay_wheel
	var/list/buckets = null
	var/list/active = null
	var/list/wrap_cache = null
	var/list/wrap_order = null
	var/current_slot = 1
	var/last_tick = 0
	var/timer_id = null
	var/next_tick_running = FALSE

/datum/chat_overlay_wheel/New()
	..()
	buckets = new /list(RUNECHAT_WHEEL_BUCKETS)
	for (var/i in 1 to RUNECHAT_WHEEL_BUCKETS)
		buckets[i] = list()
	active = list()

/datum/chat_overlay_wheel/Destroy()
	if (timer_id)
		deltimer(timer_id)
		timer_id = null
	var/list/snapshot = active ? active.Copy() : list()
	for (var/datum/chat_caption_entry/E in snapshot)
		remove(E)
		qdel(E)
	buckets = null
	active = null
	wrap_cache = null
	wrap_order = null
	return ..()

/datum/chat_overlay_wheel/proc/cached_lines(text)
	var/cache_key = "[text]"
	if (islist(wrap_cache) && (cache_key in wrap_cache))
		var/list/hit = wrap_cache[cache_key]
		return hit.Copy()
	var/list/lines = speech_caption_lines(text)
	if (!islist(wrap_cache))
		wrap_cache = list()
	if (!islist(wrap_order))
		wrap_order = list()
	while (wrap_order.len >= RUNECHAT_WRAP_CACHE_LIMIT)
		var/oldest = wrap_order[1]
		wrap_order.Cut(1, 2)
		wrap_cache -= oldest
	wrap_cache[cache_key] = lines
	wrap_order += cache_key
	return lines.Copy()

/datum/chat_overlay_wheel/proc/place_in_slot(datum/chat_caption_entry/E, due_time)
	var/old_slot = E.bucket_slot
	if (old_slot >= 1 && old_slot <= buckets.len)
		var/list/old_bucket = buckets[old_slot]
		old_bucket -= E
	var/delta = max(RUNECHAT_WHEEL_TICK_DS, due_time - world.time)
	var/steps = max(1, min(RUNECHAT_WHEEL_BUCKETS - 1, round((delta + RUNECHAT_WHEEL_TICK_DS - 1) / RUNECHAT_WHEEL_TICK_DS)))
	var/slot = ((current_slot - 1 + steps) % RUNECHAT_WHEEL_BUCKETS) + 1
	E.bucket_slot = slot
	var/list/bucket = buckets[slot]
	bucket |= E

/datum/chat_overlay_wheel/proc/schedule(datum/chat_caption_entry/E)
	if (!istype(E))
		return
	while (active.len >= RUNECHAT_MAX_TOTAL && active.len > 0)
		var/datum/chat_caption_entry/oldest = active[1]
		remove(oldest)
		qdel(oldest)
	active += E
	var/next_due = E.reveal_at ? E.reveal_at : E.fade_at
	place_in_slot(E, next_due)
	if (!last_tick)
		last_tick = world.time
	if (!next_tick_running)
		next_tick_running = TRUE
		timer_id = addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(chat_overlay_wheel_tick)), RUNECHAT_WHEEL_TICK_DS, TIMER_STOPPABLE)

/datum/chat_overlay_wheel/proc/remove(datum/chat_caption_entry/E)
	if (!istype(E))
		return
	var/slot = E.bucket_slot
	if (islist(buckets) && slot >= 1 && slot <= buckets.len)
		var/list/bucket = buckets[slot]
		bucket -= E
	E.bucket_slot = 0
	if (islist(active))
		active -= E

/datum/chat_overlay_wheel/proc/tick()
	timer_id = null
	next_tick_running = FALSE
	if (!islist(active) || !active.len)
		last_tick = 0
		return
	var/now = world.time
	var/steps = min(RUNECHAT_WHEEL_BUCKETS, max(1, round((now - last_tick) / RUNECHAT_WHEEL_TICK_DS)))
	last_tick = now
	for (var/s in 1 to steps)
		current_slot = (current_slot % RUNECHAT_WHEEL_BUCKETS) + 1
		var/list/bucket = buckets[current_slot]
		if (!bucket.len)
			continue
		var/list/snapshot = bucket.Copy()
		for (var/datum/chat_caption_entry/E in snapshot)
			if (QDELETED(E) || !E.target || !E.message)
				remove(E)
				if (!QDELETED(E))
					qdel(E)
				continue
			if (E.reveal_at && now >= E.reveal_at)
				E.reveal_at = 0
				if (E.pending_caption && E.target.mob == E.target_mob && !QDELETED(E.origin_mob) && E.message.loc == E.origin_mob)
					E.set_caption_text(E.pending_caption)
					E.pending_caption = null
				place_in_slot(E, E.fade_at)
				continue
			if (E.fade_at && now >= E.fade_at)
				E.fade_at = 0
				animate(E.message, alpha = 0, time = 10)
				place_in_slot(E, E.expires_at)
				continue
			if (now >= E.expires_at)
				remove(E)
				qdel(E)
				continue
			var/next_due = E.reveal_at ? E.reveal_at : (E.fade_at ? E.fade_at : E.expires_at)
			place_in_slot(E, next_due)
	if (active.len && !next_tick_running)
		next_tick_running = TRUE
		timer_id = addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(chat_overlay_wheel_tick)), RUNECHAT_WHEEL_TICK_DS, TIMER_STOPPABLE)

/// At most two short lines overhead; the complete utterance is already in chat.
/proc/speech_caption_lines(text)
	var/plain = trim(html_decode(strip_html_properly(text)))
	if (length_char(plain) <= SPEECH_CAPTION_COLUMNS)
		return list(plain)
	var/first_end = speech_caption_break(plain, SPEECH_CAPTION_COLUMNS, TRUE)
	var/first = trim(copytext_char(plain, 1, first_end))
	var/second = trim(copytext_char(plain, first_end))
	if (length_char(second) > SPEECH_CAPTION_COLUMNS)
		var/second_end = speech_caption_break(second, SPEECH_CAPTION_COLUMNS - 1)
		second = "[trim_right(copytext_char(second, 1, second_end))]…"
	return list(first, second)

/// Return the character index where the next line starts, favoring a natural pause.
/proc/speech_caption_break(text, columns, prefer_pause = FALSE)
	var/space = 0
	for (var/i = 2 to columns + 1)
		if (text2ascii(copytext_char(text, i, i + 1)) > 32)
			continue
		space = i
		if (prefer_pause && findtext(".!?;:", copytext_char(text, i - 1, i)))
			return i
	return space ? space : columns + 1

/// TRUE when captions over speakers at these two turfs would be drawn over each other.
/proc/speech_captions_overlap(turf/a, turf/b)
	if (!a || !b || a == b || a.z != b.z)
		return FALSE
	// A caption is up to seven tiles wide, centred on its speaker.
	return abs(a.x - b.x) <= 3 && abs(a.y - b.y) <= 1

/// Shows text from speaker as a chat bubble overlay to this mob, if its preferences allow.
/mob/proc/show_chat_overlay(var/mob/speaker, var/text, var/color = null, var/progressive_speech = FALSE)
	if (!client || !speaker || !text || !isliving(speaker))
		return
	if (!client.is_preference_enabled(/datum/client_preference/show_chat_overlays))
		return

	var/overlay_text = text
	if (color)
		overlay_text = "<span style=\"color:[color];\">[overlay_text]</span>"
	var/use_progressive = progressive_speech && !color
	var/datum/chat_overlay_wheel/wheel = get_chat_overlay_wheel()

	var/list/lines = use_progressive ? wheel.cached_lines(overlay_text) : null
	var/two_lines = lines && lines.len == 2
	var/new_height = two_lines ? SPEECH_CAPTION_LINE_HEIGHT * 2 : SPEECH_CAPTION_LINE_HEIGHT
	var/turf/origin_turf = get_turf(speaker)
	var/datum/chat_caption_entry/replaced_caption
	var/client/speaker_client = speaker.client

	for (var/datum/chat_caption_entry/old in client.seen_chat_text)
		if (!istype(old) || !old.message)
			continue
		var/image/previous = old.message
		if (previous.loc != speaker && !(speaker_client && old.owner == speaker_client))
			if (speech_captions_overlap(origin_turf, get_turf(previous.loc)))
				old.stack_y += new_height
				animate(previous, pixel_z = old.stack_y, time = 1)
			continue
		if (use_progressive && old.is_speech_caption)
			replaced_caption = old
			continue
		old.pending_caption = null
		old.reveal_at = 0
		old.stack_y += new_height
		animate(previous, pixel_z = old.stack_y, time = 1)
	if (replaced_caption)
		wheel.remove(replaced_caption)
		qdel(replaced_caption)

	while (client.seen_chat_text.len >= RUNECHAT_MAX_PER_VIEWER)
		var/datum/chat_caption_entry/evicted = client.seen_chat_text[1]
		if (istype(evicted))
			wheel.remove(evicted)
			qdel(evicted)
		else
			client.seen_chat_text.Cut(1, 2)

	var/datum/chat_caption_entry/E = new
	E.owner = speaker_client
	E.target = client
	SET_LAZY_ON(E, origin_mob, speaker)
	SET_LAZY_ON(E, target_mob, src)
	E.is_speech_caption = use_progressive

	var/image/message = image(loc = speaker)
	message.target = client
	message.owner = speaker_client
	message.plane = CHAT_PLANE
	message.appearance_flags |= RESET_TRANSFORM
	message.maptext_width = TILE_SIZE * 7
	message.maptext_x = (TILE_SIZE - message.maptext_width) * 0.5
	message.maptext_y = TILE_SIZE * 1
	if (ishuman(speaker))
		var/mob/living/human/H = speaker
		if (!H.lying && !H.prone && H.size_multiplier > 1)
			message.maptext_y += round(TILE_SIZE * (H.size_multiplier - 1))
	if (two_lines)
		E.caption_alignment = "top"
		message.maptext_height = SPEECH_CAPTION_LINE_HEIGHT * 2 + SPEECH_CAPTION_BOX_SLACK
		message.maptext_y -= SPEECH_CAPTION_BOX_SLACK
	else if (use_progressive)
		message.maptext_height = SPEECH_CAPTION_LINE_HEIGHT + SPEECH_CAPTION_BOX_SLACK
	else
		message.maptext_height = TILE_SIZE * 3

	var/visible_text = use_progressive ? html_encode(lines[1]) : overlay_text
	if (two_lines)
		E.pending_caption = "[visible_text]<br>[html_encode(lines[2])]"
		E.reveal_at = world.time + clamp(round(length_char(lines[1]) / 3), 4, 10)
	E.fade_at = world.time + 50
	E.expires_at = world.time + 60
	E.message = message
	E.set_caption_text(visible_text)

	client.images += message
	if (client.free_view)
		client.free_view.stand_text(message)
	client.seen_chat_text += E
	if (speaker_client)
		speaker_client.stored_chat_text += E
	wheel.schedule(E)

#undef RUNECHAT_WRAP_CACHE_LIMIT
#undef RUNECHAT_MAX_TOTAL
#undef RUNECHAT_MAX_PER_VIEWER
#undef RUNECHAT_WHEEL_TICK_DS
#undef RUNECHAT_WHEEL_BUCKETS
#undef SPEECH_CAPTION_BOX_SLACK
#undef SPEECH_CAPTION_LINE_HEIGHT
#undef SPEECH_CAPTION_COLUMNS
#undef TILE_SIZE
