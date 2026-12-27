// ============================================================
// Dreams, omens and prophecies (playable gods expansion, step 3). Hidden
// mechanic: keep it out of changelog lines, the wiki and the public Crafting
// Atlas.
// ------------------------------------------------------------
// - Dream: words for one follower, who dreams them the next time they wake from
//   a sleep, even if they are away or in another land when it is sent. Kept in
//   the god's shared pantheon record until then, for "dream_days".
// - Omen: a sign in the sky over this land. Everyone out of doors sees it and
//   the light changes for a while; everyone indoors notices. It never names the
//   god, but the god's own followers know whose it is.
// - Prophecy: words written down with a date. The faithful in every land hear
//   it, and can read it at an altar. The god may declare it fulfilled until the
//   date; after that it stands as one that did not come to pass.
//
// Who a dream can reach: god_flock lists the followers seen in the last
// GOD_FLOCK_DAYS in any land. A player seen as a follower is noted at most once
// a day (god_conduct_tick, god_might.dm).
//
// All of it is paid from the reserve, capped daily, written to the divine log
// and works on persistent worlds only. Kill switches: "dreams", "omens",
// "prophecies" (config/god_balance.json).
// ============================================================

#define PORTENT_DAY 864000
#define PORTENT_DREAM_MAX 300          // characters
#define PORTENT_PROPHECY_MAX 240
#define PORTENT_DREAMS_WAITING 60      // for one god
#define PORTENT_DREAMS_EACH 3          // waiting for one person
#define PORTENT_PROPHECIES_KEPT 12
#define PORTENT_OMEN_TIME 450          // deciseconds the light stays changed
#define PORTENT_OMEN_GAP 6000          // deciseconds between omens over one land
#define GOD_FLOCK_DAYS 30
#define GOD_FLOCK_MAX 200

var/global/divine_omen_next = 0        // world.time the sky here is free again

/mob/living/human
	var/tmp/god_flock_noted = null     // the god this body was last noted under

/obj/screen/divine_omen
	name = "sky"
	icon = 'icons/effects/weather_roof.dmi'
	icon_state = "roof"
	screen_loc = "WEST,SOUTH to EAST,NORTH"
	plane = HUD_PLANE
	layer = -1
	mouse_opacity = 0
	alpha = 0
	should_save = FALSE

/client/var/tmp/obj/screen/divine_omen/divine_omen_view // owned

// ---- Reading and paying ------------------------------------------------------------

// Texts the players wrote are kept short and as saved (sanitized by the menu).
/proc/divine_portent_text(text, limit)
	return istext(text) && length(trim(text)) ? copytext(trim(text), 1, limit + 1) : null

/proc/divine_dreams_clean(list/dreams)
	if (!islist(dreams))
		return null
	. = list()
	for (var/list/D in dreams)
		if (istext(D["to"]) && istext(D["name"]) && istext(D["text"]) && isnum(D["until"]) && D["until"] > world.realtime && length(.) < PORTENT_DREAMS_WAITING)
			. += list(list("to" = ckey(D["to"]), "name" = D["name"], "text" = copytext(D["text"], 1, PORTENT_DREAM_MAX + 1), "until" = D["until"]))
	var/list/L = .
	return L.len ? L : null

/proc/divine_prophecies_clean(list/prophecies)
	if (!islist(prophecies))
		return null
	. = list()
	for (var/list/P in prophecies)
		if (istext(P["id"]) && istext(P["text"]) && isnum(P["until"]))
			var/list/clean = list("id" = P["id"], "text" = copytext(P["text"], 1, PORTENT_PROPHECY_MAX + 1), "until" = P["until"])
			if (isnum(P["fulfilled"]))
				clean["fulfilled"] = P["fulfilled"]
			. += list(clean)
	var/list/L = .
	if (L.len > PORTENT_PROPHECIES_KEPT)
		L.Cut(1, L.len - PORTENT_PROPHECIES_KEPT + 1)
	return L.len ? L : null

/proc/god_flock_clean(list/flock)
	if (!islist(flock))
		return null
	. = list()
	for (var/id in flock)
		if (istext(id) && findtext(id, "|") && isnum(flock[id]) && world.realtime - flock[id] < GOD_FLOCK_DAYS * PORTENT_DAY && length(.) < GOD_FLOCK_MAX)
			.[id] = flock[id]
	var/list/L = .
	return L.len ? L : null

// kind: "dream", "omen" or "prophecy". feature is its kill switch.
/proc/divine_portent_cost(kind)
	return max(0, round(magic_era_cost(god_balance_num("[kind]_cost", kind == "omen" ? 80 : (kind == "dream" ? 10 : 50)))))

/proc/divine_portent_cap(kind)
	return god_balance_num("[kind]_daily", kind == "dream" ? 10 : 1)

// Why god can send no portent of this kind now, or null.
/proc/divine_portent_refusal(god, kind)
	if (!magic_access_applies())
		return "this works only on persistent worlds"
	var/feature = kind == "prophecy" ? "prophecies" : "[kind]s"
	if (!god_feature_enabled(feature))
		return "[feature] are switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (pantheon_daily_count(god, kind) >= divine_portent_cap(kind))
		return "you have sent [divine_portent_cap(kind)] today already"
	if (divine_means_of(god) < divine_portent_cost(kind)) // divine_alliances.dm
		return "your reserve holds less than [divine_portent_cost(kind)]"
	if (kind == "omen" && world.time < divine_omen_next)
		return "another sign hung over this land a short while ago"
	if (kind == "prophecy" && length(divine_prophecies_open(god)) >= god_balance_num("prophecies_open", 3))
		return "[god_balance_num("prophecies_open", 3)] of your prophecies still wait for their day"
	return null

/proc/divine_portent_pay(god, kind, actor, what, target)
	if (divine_portent_refusal(god, kind) || !pantheon_daily_use(god, kind, divine_portent_cap(kind)))
		return FALSE
	return divine_spend_shared(god, divine_portent_cost(kind), actor, what, target)

// ---- The flock ---------------------------------------------------------------------

/mob/living/human/proc/god_flock_note()
	var/god = divine_book_key(divine_patron)
	if (!god || god_flock_noted == god || !client || !magic_allowed() || !magic_access_applies())
		return FALSE
	god_flock_noted = god
	var/list/row = pantheon_god(god, FALSE)
	if (!row)
		return FALSE
	var/id = "[magic_key()]|[real_name]"
	if (islist(row["flock"]) && isnum(row["flock"][id]) && world.realtime - row["flock"][id] < PORTENT_DAY)
		return FALSE
	var/list/L = pantheon_load(TRUE)
	row = L["gods"][god]
	if (!islist(row))
		return FALSE
	var/list/flock = god_flock_clean(row["flock"]) || list()
	if (!(id in flock) && flock.len >= GOD_FLOCK_MAX)
		return FALSE
	flock[id] = world.realtime
	row["flock"] = flock
	pantheon_save()
	return TRUE

// Everyone a dream from god can reach: "account|name" ids, those in this land included.
/proc/god_flock_of(god)
	. = list()
	var/list/row = pantheon_god(god, FALSE)
	var/list/flock = row ? god_flock_clean(row["flock"]) : null
	for (var/id in flock)
		. |= id
	for (var/mob/living/human/H in god_window_followers(divine_book_key(god))) // god_window.dm
		if (H.magic_allowed())
			. |= "[H.magic_key()]|[H.real_name]"

/proc/god_flock_name(id)
	return copytext(id, findtext(id, "|") + 1)

/proc/god_flock_account(id)
	return copytext(id, 1, findtext(id, "|"))

// ---- Dreams ----------------------------------------------------------------------------

/proc/divine_dreams_waiting(god)
	var/list/row = pantheon_god(god, FALSE)
	return (row ? divine_dreams_clean(row["dreams"]) : null) || list()

// Why god can't send the follower id a dream, or null. player_ckey plays the god.
/proc/divine_dream_refusal(god, id, player_ckey)
	var/why = divine_portent_refusal(god, "dream")
	if (why)
		return why
	if (!(id in god_flock_of(god)))
		return "they do not follow you"
	var/account = god_flock_account(id)
	if (divine_is_admin_staff(account) || admin_datums[account] || ckey(player_ckey) == account || pantheon_player(god) == account)
		return "never staff or your own characters"
	if (!magic_key_allowed(account))
		return "they have not verified a Discord account"
	var/count = 0
	var/list/waiting = divine_dreams_waiting(god)
	for (var/list/D in waiting)
		if (D["to"] == account && D["name"] == god_flock_name(id))
			count++
	if (count >= PORTENT_DREAMS_EACH)
		return "[count] of your dreams already wait for them"
	if (waiting.len >= PORTENT_DREAMS_WAITING)
		return "too many of your dreams still wait to be dreamt"
	return null

/proc/divine_dream_send(god, id, text, actor)
	god = divine_book_key(god)
	text = divine_portent_text(text, PORTENT_DREAM_MAX)
	if (!text || divine_dream_refusal(god, id, actor))
		return FALSE
	if (!divine_portent_pay(god, "dream", actor, "sent a dream", god_flock_name(id)))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	var/list/dreams = divine_dreams_clean(row["dreams"]) || list()
	dreams += list(list("to" = god_flock_account(id), "name" = god_flock_name(id), "text" = text, "until" = world.realtime + god_balance_num("dream_days", 14) * PORTENT_DAY))
	row["dreams"] = dreams
	pantheon_save()
	log_admin("Dream from [god] by [actor] to [id]: [text]")
	return TRUE

// Waking from a sleep (divine_rested, covenant.dm). Returns how many were dreamt.
/mob/living/human/proc/divine_dream()
	. = 0
	var/god = divine_book_key(divine_patron)
	if (!god || !magic_access_applies() || !god_feature_enabled("dreams"))
		return
	var/account = magic_key()
	var/mine = FALSE
	for (var/list/D in divine_dreams_waiting(god))
		if (D["to"] == account && D["name"] == real_name)
			mine = TRUE
			break
	if (!mine)
		return
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row))
		return
	var/list/kept = list()
	var/list/texts = list()
	for (var/list/D in divine_dreams_clean(row["dreams"]))
		if (D["to"] == account && D["name"] == real_name)
			texts += D["text"]
		else
			kept += list(D)
	if (kept.len)
		row["dreams"] = kept
	else
		row -= "dreams"
	pantheon_save()
	for (var/text in texts)
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span style='color:[pantheon_colour_hex(god)]'><i>While you slept, [divine_label_for(god)] came to you in a dream:</i> <b>[text]</b></span>"))
		.++
	log_game("[key_name(src)] dreamt [.] dream\s from [god].")
	faith_god_tell(god, "[real_name] has dreamt your dream.")

// ---- Omens -----------------------------------------------------------------------------

// kind -> list(name, colour of the light, its strength, seen outside, noticed inside)
/proc/divine_omens()
	var/static/list/omens
	if (!omens)
		omens = list(
			"red" = list("A red sky", "#a01010", 80, "The whole sky turns red, from one horizon to the other.", "The light from outside turns red."),
			"dark" = list("A darkened sky", "#05060c", 130, "The light goes out of the sky, though no cloud has passed.", "It grows dark outside all at once."),
			"gold" = list("A ring of gold", "#d8a830", 65, "A ring of golden light opens in the sky and hangs there.", "Golden light falls in from outside."),
			"green" = list("Dancing lights", "#20a070", 65, "Ribbons of green light ripple across the sky without a sound.", "A green light flickers outside."),
			"star" = list("A falling star", "#dfe8ff", 60, "A star falls across the sky, trailing white fire, and is gone.", "A white light flares outside."),
			"birds" = list("Circling birds", null, 0, "Hundreds of birds gather overhead and circle in silence.", "Outside, every bird has fallen silent."))
	return omens

// Returns how many people here noticed it, or null when it was refused.
/proc/divine_omen_show(god, kind, actor)
	god = divine_book_key(god)
	var/list/omen = divine_omens()[kind]
	if (!omen || divine_portent_refusal(god, "omen"))
		return null
	if (!divine_portent_pay(god, "omen", actor, "hung a sign in the sky", omen[1]))
		return null
	divine_omen_next = world.time + PORTENT_OMEN_GAP
	. = 0
	for (var/client/C in clients)
		var/mob/M = C.mob
		var/turf/T = M ? get_turf(M) : null
		if (!T)
			continue
		var/area/place = T.loc
		var/outside = istype(place) && place.location == AREA_OUTSIDE
		if (isliving(M))
			if (M.stat)
				continue // asleep or worse: they miss it
			to_chat(M, SPAN_NOTICE("<big>[outside ? omen[4] : omen[5]]</big>"))
			var/mob/living/human/H = M
			if (istype(H) && H.divine_follows(god)) // divine_domains.dm
				to_chat(H, "<span style='color:[pantheon_colour_hex(god)]'><i>You know it for a sign from [divine_label_for(god)].</i></span>")
			.++
		if (outside && omen[2])
			C.divine_omen_light(omen[2], omen[3])
	log_game("Omen: [actor] as [god] showed \"[omen[1]]\" to [.] people.")

// The light changes over 3 seconds, holds, and fades.
/client/proc/divine_omen_light(colour, strength)
	if (divine_omen_view)
		screen -= divine_omen_view
	divine_omen_view = new
	screen |= divine_omen_view
	divine_omen_view.color = colour
	divine_omen_view.alpha = 0
	animate(divine_omen_view, alpha = strength, time = 30)
	animate(alpha = strength, time = PORTENT_OMEN_TIME)
	animate(alpha = 0, time = 80)
	divine_omen_light_end(src, divine_omen_view)

/proc/divine_omen_light_end(client/C, obj/screen/divine_omen/view)
	set waitfor = FALSE
	sleep(PORTENT_OMEN_TIME + 120)
	if (C && C.divine_omen_view == view)
		C.screen -= view
		C.divine_omen_view = null

// ---- Prophecies ------------------------------------------------------------------------------

/proc/divine_prophecies_of(god)
	var/list/row = pantheon_god(god, FALSE)
	return (row ? divine_prophecies_clean(row["prophecies"]) : null) || list()

/proc/divine_prophecy_open(list/P)
	return islist(P) && !P["fulfilled"] && P["until"] > world.realtime

/proc/divine_prophecies_open(god)
	. = list()
	for (var/list/P in divine_prophecies_of(god))
		if (divine_prophecy_open(P))
			. += list(P)

/proc/divine_prophecy_day(time)
	return time2text(time, "DD Month YYYY")

/proc/divine_prophecy_line(list/P)
	if (P["fulfilled"])
		return "\"[P["text"]]\" It came to pass on [divine_prophecy_day(P["fulfilled"])]."
	if (P["until"] > world.realtime)
		return "\"[P["text"]]\" It is to come to pass by [divine_prophecy_day(P["until"])]."
	return "\"[P["text"]]\" It did not come to pass by [divine_prophecy_day(P["until"])]."

/proc/divine_prophecy_speak(god, text, days, actor)
	god = divine_book_key(god)
	text = divine_portent_text(text, PORTENT_PROPHECY_MAX)
	if (!text || !isnum(days) || divine_portent_refusal(god, "prophecy"))
		return null
	days = clamp(round(days), 1, god_balance_num("prophecy_days_max", 30))
	if (!divine_portent_pay(god, "prophecy", actor, "spoke a prophecy", "[days] days"))
		return null
	var/list/P = list("id" = "[rand(100000, 999999)]-[rand(1000, 9999)]", "text" = text, "until" = world.realtime + days * PORTENT_DAY)
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	var/list/prophecies = divine_prophecies_clean(row["prophecies"]) || list()
	prophecies += list(P)
	row["prophecies"] = prophecies
	pantheon_save()
	divine_voice_everywhere(god, actor, "Hear a prophecy. [divine_prophecy_line(P)]") // divine_voice.dm
	log_admin("Prophecy by [actor] as [god]: [divine_prophecy_line(P)]")
	return P

/proc/divine_prophecy_fulfil(god, id, actor)
	god = divine_book_key(god)
	if (!pantheon_god_awake(god) || !god_feature_enabled("prophecies"))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row))
		return FALSE
	for (var/list/P in row["prophecies"])
		if (P["id"] != id || !divine_prophecy_open(P))
			continue
		P["fulfilled"] = world.realtime
		pantheon_save()
		divine_log_add(god, actor, "declared a prophecy fulfilled", null, 0, copytext(P["text"], 1, 120))
		divine_voice_everywhere(god, actor, "A prophecy is fulfilled. [divine_prophecy_line(P)]")
		return TRUE
	return FALSE

// What a follower reads at an altar (Learn of the gods, pantheon.dm).
/mob/living/human/proc/divine_prophecy_lines()
	. = list()
	var/god = divine_book_key(divine_patron)
	if (!god && istext(religion) && religion != "none")
		god = faith_god_of(religion)
	if (!god || !divine_follows(god))
		return
	var/list/all = divine_prophecies_of(god)
	for (var/i in all.len to max(1, all.len - 5) step -1)
		. += divine_prophecy_line(all[i])

#undef PORTENT_DAY
#undef PORTENT_DREAM_MAX
#undef PORTENT_PROPHECY_MAX
#undef PORTENT_DREAMS_WAITING
#undef PORTENT_DREAMS_EACH
#undef PORTENT_PROPHECIES_KEPT
#undef PORTENT_OMEN_TIME
#undef PORTENT_OMEN_GAP
#undef GOD_FLOCK_DAYS
#undef GOD_FLOCK_MAX
