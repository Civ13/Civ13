//overlay chat mostly ported from BurgerStation, 17/05/2020

#define TILE_SIZE 32
#ifdef OPENDREAM
#define SPEECH_CAPTION_COLUMNS 20
#else
#define SPEECH_CAPTION_COLUMNS 28
#endif
#define SPEECH_CAPTION_LINE_HEIGHT 14

/client
	var/obj/chat_text/chat_text
	var/list/stored_chat_text = list()
	var/list/seen_chat_text = list()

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

/obj/chat_text
	name = "overlay"
	desc = "overlay object"
	mouse_opacity = FALSE
	plane = CHAT_PLANE
	icon = null

	var/client/owner
	var/client/target
	var/image/message
	var/pending_caption
	var/is_speech_caption = FALSE
	var/stack_y = 0
	var/caption_alignment = "bottom"

/obj/chat_text/Destroy()
	if (owner)
		owner.stored_chat_text -= src
		owner.seen_chat_text -= src
		owner = null
	if (target)
		target.stored_chat_text -= src
		target.seen_chat_text -= src
		target.images -= src.message
		target = null
	message = null
	loc = null
	return ..()

/// A bubble only ever shows as its client image; it never lies on the map.
/obj/chat_text/Move()
	return FALSE

/obj/chat_text/forceMove(atom/destination, var/special_event, list/throw_hop_token = null)
	loc = null
	return FALSE

/image/var/target = null
/image/var/owner = null

/obj/chat_text/New(var/mob/origin_loc, var/desired_text, var/mob/target_mob, var/progressive_speech = FALSE)
	// Out of the speaker at once: a bubble left inside a mob is dropped onto the
	// floor with its other contents and then lies there for good.
	loc = null
	..()
	loc = null
	if(isliving(origin_loc) && target_mob && target_mob.client)
		owner = origin_loc.client
		target = target_mob.client

		is_speech_caption = progressive_speech
		var/list/lines
		if (progressive_speech)
			lines = speech_caption_lines(desired_text)
		var/two_lines = lines && lines.len == 2
		var/obj/chat_text/replaced_caption
		for (var/obj/chat_text/old in target.seen_chat_text)
			var/image/previous = old.message
			if (previous && (previous.loc == origin_loc || (owner && old.owner == owner)))
				// Fast speech replaces only this speaker's older speech caption.
				// The chat log still has both complete lines.
				if (progressive_speech && old.is_speech_caption)
					replaced_caption = old
					continue
				old.pending_caption = null
				old.stack_y += two_lines ? SPEECH_CAPTION_LINE_HEIGHT * 2 : SPEECH_CAPTION_LINE_HEIGHT
				animate(previous, pixel_y = old.stack_y, time = 1)
		if (replaced_caption)
			qdel(replaced_caption)

		message = image(loc = origin_loc)
		message.target = target
		message.owner = owner
		message.plane = CHAT_PLANE
		// Keep speech upright: do not inherit the speaker's lying or scale transform.
		message.appearance_flags |= RESET_TRANSFORM
		#ifdef OPENDREAM
		message.maptext_width = TILE_SIZE*5
		message.maptext_x = 0
		message.layer = 35
		#endif
		#ifndef OPENDREAM
		message.maptext_width = TILE_SIZE*7
		message.maptext_x = (maptext_width * -0.5)-TILE_SIZE*2.5
		#endif
		message.maptext_y = TILE_SIZE*1
		// RESET_TRANSFORM drops the standing scale, so lift text over the head of a larger human.
		if (ishuman(origin_loc))
			var/mob/living/human/H = origin_loc
			if (!H.lying && !H.prone && H.size_multiplier > 1)
				message.maptext_y += round(TILE_SIZE*(H.size_multiplier-1))
		message.maptext_height = progressive_speech ? SPEECH_CAPTION_LINE_HEIGHT * 2 : TILE_SIZE * 3
		if (two_lines)
			// Top-align in a fixed box so the first line never moves on reveal.
			caption_alignment = "top"
		var/visible_text = progressive_speech ? html_encode(lines[1]) : desired_text
		if (two_lines)
			pending_caption = "[visible_text]<br>[html_encode(lines[2])]"
		set_caption_text(visible_text)
		target.images += message

		if (two_lines)
			var/pause = clamp(round(length_char(lines[1]) / 3), 4, 10)
			spawn(pause)
				if (!QDELETED(src) && pending_caption && target && target.mob == target_mob && !QDELETED(origin_loc) && message && message.loc == origin_loc)
					set_caption_text(pending_caption)
					pending_caption = null

		spawn(50)
			if (!QDELETED(src) && message)
				animate(message, alpha = 0, time = 10)
				sleep(10)
				if (!QDELETED(src))
					qdel(src)
	else
		qdel(src)

	return FALSE

/// Sets the caption maptext shown with this chat text.
/obj/chat_text/proc/set_caption_text(text)
	message.maptext = "<center><span style=\"-dm-text-outline: 1 black; vertical-align: [caption_alignment];\">[text]</span></center>"

/// Shows text from speaker as a chat bubble overlay to this mob, if its preferences allow.
/mob/proc/show_chat_overlay(var/mob/speaker, var/text, var/color = null, var/progressive_speech = FALSE)
	if (!client || !speaker || !text)
		return
	if (!client.is_preference_enabled(/datum/client_preference/show_chat_overlays))
		return

	var/overlay_text = text
	if (color)
		overlay_text = "<span style=\"color:[color];\">[overlay_text]</span>"

	var/obj/chat_text/CT = new/obj/chat_text(speaker, overlay_text, src, progressive_speech && !color)
	// A speaker who is not a living mob (a ghost) gets no bubble: it is gone
	// already and must not be kept in the client's lists for good.
	if (QDELETED(CT))
		return
	client.seen_chat_text += CT
	if (speaker.client)
		speaker.client.stored_chat_text += CT

#undef SPEECH_CAPTION_LINE_HEIGHT
#undef SPEECH_CAPTION_COLUMNS
#undef TILE_SIZE
