// ============================================================
// Domain acts (playable gods expansion, step 1). Hidden mechanic: keep it out
// of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Each of a god's domains (pantheon.dm, up to three) gives it one act no other
// domain has. An act happens around one of the god's temples or holy sites in
// this land, on one of its followers, or between two people who both agree.
// divine_acts() lists all eighteen; costs live in config/god_balance.json
// under "act_costs", the shared daily cap is "act_daily" and the kill switch
// is "domains".
//
// - Site acts that last (warmth, free fuel, kept bodies, fight, fog, shoal)
//   are kept as blessings in the god's pantheon record, by land, so a restart
//   does not end them. divine_blessed() answers "is this place under one?" and
//   costs one list check in a land with none.
// - Acts on a person that last are kept on the character (divine_gifts), saved
//   and carried by region travel (region_travel_faith.dm).
// - Ethos changes prices: a benevolent god pays less to help and more to harm,
//   a malign god the reverse (divine_ethos_mult). Rites, favour and disfavour
//   follow the same rule.
//
// Never permanent, never deadly. Lightning warns first and never strikes down
// someone already badly hurt. Never on the god's own characters, staff or
// accounts shared with its player (divine_person_refusal, divine_favour.dm).
// ============================================================

#define DIVINE_ACT_HOUR 36000
#define DIVINE_BLESSING_REACH 12        // tiles from the altar a blessing covers
#define DIVINE_FOG_REACH 40
#define DIVINE_SHOAL_SEARCH 40          // how far from the altar salt water is looked for
#define DIVINE_LIGHTNING_REACH 30
#define DIVINE_LIGHTNING_WARNING 100    // deciseconds between the warning and the strike
#define DIVINE_LIGHTNING_BURN 15
#define DIVINE_ORE_REACH 10
#define DIVINE_SUN_C 18                 // C the air never feels colder than
#define DIVINE_HARVEST_CROPS 40
#define DIVINE_ASK_TIME 600             // deciseconds two people have to answer
#define DIVINE_GIFT_MAX_HOURS 200

// Blessings in this land, null until first asked for: rows of
// list("god", "act", "x", "y", "z", "until", "power").
var/global/list/divine_blessings_here = null

/mob/living/human
	var/list/divine_gifts = null // saved: act -> list("god", "until", ...)

// ---- The eighteen acts ----------------------------------------------------------

// domain -> list(name, target, bent, cost, hours). target: "site", "spot" (open
// ground near a site), "wind", "follower" or "pair". bent: 1 helps, -1 harms, 0 neither.
/proc/divine_acts()
	var/static/list/acts
	if (!acts)
		acts = list(
			"sea" = list("Bring a shoal to the shore", "site", 1, 60, 2),
			"war" = list("Lend strength in a fight", "site", 1, 120, 1),
			"harvest" = list("Water and hasten the crops", "site", 1, 120, 0),
			"death" = list("Keep the dead and let one speak", "site", 1, 75, 24),
			"craft" = list("Guide a follower's next piece of work", "follower", 1, 60, 24),
			"wisdom" = list("Open a follower's mind to their next chapter", "follower", 1, 60, 24),
			"wilds" = list("Turn wild animals from a follower", "follower", 1, 60, 24),
			"sky" = list("Turn the wind", "wind", 0, 60, 0),
			"fire" = list("Keep hearths and forges burning", "site", 1, 120, 24),
			"love" = list("Mend a grudge", "pair", 1, 40, 0),
			"trickery" = list("Give a follower another name", "follower", 0, 60, 1),
			"law" = list("Bind two people to an oath of peace", "pair", 0, 60, 168),
			"night" = list("Bring down fog", "site", 0, 80, 1),
			"sun" = list("Hold off cold and frost", "site", 1, 120, 24),
			"healing" = list("Close a follower's wounds and ease their pain", "follower", 1, 75, 0),
			"trade" = list("Lighten a follower's load", "follower", 1, 40, 24),
			"storms" = list("Call down lightning", "spot", -1, 120, 0),
			"earth" = list("Show a follower the ore nearby", "follower", 1, 60, 0))
	return acts

/proc/divine_act_name(act)
	var/list/row = divine_acts()[act]
	return row ? row[1] : null

// What the act does, for the god's window (god_window.dm).
/proc/divine_act_about(act)
	switch (act)
		if ("sea")
			return "Fish gather at the salt water near one of your temples or holy sites."
		if ("war")
			return "Your followers tire less with each blow they strike near one of your temples or holy sites."
		if ("harvest")
			return "The crops around one of your temples or holy sites are watered and grow at once."
		if ("death")
			return "Bodies near one of your temples or holy sites do not rot, and one spirit whose body lies there may speak once."
		if ("craft")
			return "The next thing a follower makes turns out finer."
		if ("wisdom")
			return "The next chapter a follower studies takes less time and teaches more."
		if ("wilds")
			return "Wild animals leave a follower alone unless the follower hurts them."
		if ("sky")
			return "You choose where the wind blows from."
		if ("fire")
			return "Hearths and forges near one of your temples or holy sites burn without using fuel."
		if ("love")
			return "Two people who both agree let go of their grudge."
		if ("trickery")
			return "Strangers know a follower by a name you choose."
		if ("law")
			return "Two people who both agree swear peace. Whoever strikes the other first carries your mark."
		if ("night")
			return "Fog gathers around one of your temples or holy sites."
		if ("sun")
			return "Neither cold nor frost reaches people and crops near one of your temples or holy sites."
		if ("healing")
			return "A follower stops bleeding and feels no pain. The wounds still have to heal."
		if ("trade")
			return "A follower can carry more."
		if ("storms")
			return "Lightning strikes the open ground you are watching from, near one of your temples or holy sites, 10 seconds after a warning."
		if ("earth")
			return "A follower learns what ore lies under the ground nearby."
	return ""

/proc/divine_act_target(act)
	var/list/row = divine_acts()[act]
	return row ? row[2] : null

// How long an act lasts, in deciseconds of world.realtime. Land era and the
// god's might stretch or shorten it, as they do favour.
/proc/divine_act_time(god, act)
	var/list/row = divine_acts()[act]
	return row ? round(row[5] * DIVINE_ACT_HOUR * clamp(magic_god_power(1, god), 0.35, 1.5)) : 0

// Price multiplier for an act that helps (bent 1), harms (-1) or neither (0).
/proc/divine_ethos_mult(god, bent)
	if (!god || !bent)
		return 1
	var/list/row = pantheon_god(god, FALSE)
	if (!row || !(row["ethos"] in list("benevolent", "malign")))
		return 1
	var/suits = (row["ethos"] == "benevolent") == (bent > 0)
	return suits ? god_balance_num("ethos_discount", 0.8) : god_balance_num("ethos_surcharge", 1.25)

/proc/divine_has_domain(god, domain)
	var/list/row = pantheon_god(god, FALSE)
	return row && islist(row["domains"]) && (domain in row["domains"])

/proc/divine_act_cost(god, act)
	var/list/row = divine_acts()[act]
	if (!row)
		return 0
	var/list/costs = god_balance("act_costs")
	var/base = islist(costs) && isnum(costs[act]) ? costs[act] : row[4]
	return max(0, round(magic_era_cost(base) * divine_ethos_mult(god, row[3]) * divine_avatar_act_m(god) * divine_council_act_m())) // divine_avatar_touch.dm, divine_council.dm

// Why god can't work this act now, or null.
/proc/divine_act_refusal(god, act)
	if (!magic_access_applies())
		return "these acts work only on persistent worlds"
	if (!god_feature_enabled("domains"))
		return "domain acts are switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (!divine_acts()[act] || !divine_has_domain(god, act))
		return "that is not one of your domains"
	var/cap = god_balance_num("act_daily", 3)
	if (pantheon_daily_count(god, "act") >= cap)
		return "you have worked [cap] domain acts today already"
	if (divine_means_of(god) < divine_act_cost(god, act)) // divine_alliances.dm
		return "your reserve holds less than [divine_act_cost(god, act)]"
	return null

// Spends and counts one act. TRUE when paid.
/proc/divine_act_pay(god, act, actor, target)
	if (divine_act_refusal(god, act))
		return FALSE
	if (!pantheon_daily_use(god, "act", god_balance_num("act_daily", 3)))
		return FALSE
	return divine_spend_shared(god, divine_act_cost(god, act), actor, lowertext(divine_act_name(act)), target)

// ---- Blessings on a place -----------------------------------------------------------

/proc/divine_blessing_clean(list/B)
	if (!islist(B) || !divine_acts()[B["act"]] || !istext(B["land"]) || !isnum(B["until"]) || B["until"] <= world.realtime)
		return null
	for (var/field in list("x", "y", "z"))
		if (!isnum(B[field]))
			return null
	return list("act" = B["act"], "land" = B["land"], "x" = B["x"], "y" = B["y"], "z" = B["z"], "storey" = isnum(B["storey"]) ? max(0, round(B["storey"])) : 0, "until" = min(B["until"], world.realtime + DIVINE_GIFT_MAX_HOURS * DIVINE_ACT_HOUR))

// The blessings of one pantheon row still running, or null (pantheon_clean_god).
/proc/divine_blessings_clean(list/L)
	if (!islist(L))
		return null
	var/list/out = list()
	for (var/list/B in L)
		var/list/row = divine_blessing_clean(B)
		if (row)
			out += list(row)
	return out.len ? out : null

/proc/divine_blessings_load()
	if (!map) // too early to know the land; look again next time
		return list()
	divine_blessings_here = list()
	if (!magic_access_applies())
		return divine_blessings_here
	var/land = faith_temple_land() // faith_temples.dm
	var/list/gods = pantheon_load()["gods"]
	for (var/god in gods)
		if (pantheon_god_fallen(god))
			continue
		for (var/list/B in divine_blessings_clean(gods[god]["blessings"]))
			if (B["land"] == land)
				B["god"] = god
				divine_blessings_here += list(B)
	return divine_blessings_here

// Lays act on the ground at where for as long as the god's might allows.
/proc/divine_bless_place(god, act, atom/where)
	var/key = divine_book_key(god)
	var/turf/T = get_turf(where)
	if (!key || !istype(T))
		return FALSE
	var/storey = isturf(where) ? 0 : storey_of(where)
	var/list/B = list("act" = act, "land" = faith_temple_land(), "x" = T.x, "y" = T.y, "z" = T.z, "storey" = storey, "until" = world.realtime + divine_act_time(god, act))
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	if (!islist(row))
		return FALSE
	var/list/running = divine_blessings_clean(row["blessings"]) || list()
	running += list(B)
	row["blessings"] = running
	pantheon_save()
	divine_blessings_load()
	return TRUE

// The blessing of kind act that covers A, or null. Hot paths call this, so the
// first test is a list length.
/proc/divine_blessed(act, atom/A)
	if (isnull(divine_blessings_here))
		divine_blessings_load()
	if (!length(divine_blessings_here))
		return null
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/storey = isturf(A) ? 0 : storey_of(A)
	for (var/list/B in divine_blessings_here)
		if (B["act"] != act || B["z"] != T.z || abs(B["x"] - T.x) > DIVINE_BLESSING_REACH || abs(B["y"] - T.y) > DIVINE_BLESSING_REACH)
			continue
		if ((isnum(B["storey"]) ? B["storey"] : 0) != storey)
			continue
		if (B["until"] > world.realtime)
			return B
	return null

// Rows of one kind still running here, for shoals and fog.
/proc/divine_blessings_of(act)
	. = list()
	if (isnull(divine_blessings_here))
		divine_blessings_load()
	for (var/list/B in divine_blessings_here)
		if (B["act"] == act && B["until"] > world.realtime)
			. += list(B)

// ---- What the blessings do (hooks) ------------------------------------------------------

// Sun: the coldest the air feels here (handle_environment, human_life.dm).
/proc/divine_sun_warmth(atom/A, temp)
	return temp < DIVINE_SUN_C && divine_blessed("sun", A) ? DIVINE_SUN_C : temp

// Night: the fog this spot of sky calls for, 0 to 1 (fog_target, weather_fog.dm).
/proc/divine_fog_at(x, y)
	. = 0
	for (var/list/B in divine_blessings_of("night"))
		var/away = max(abs(B["x"] - x), abs(B["y"] - y))
		if (away <= DIVINE_FOG_REACH)
			. = max(., 1 - 0.4 * away / DIVINE_FOG_REACH)

// War: what a swing costs in stamina (combat_weapon_swing_stamina, combat_reactions.dm).
/mob/living/human/proc/divine_war_effort_m()
	var/list/B = divine_blessed("war", src)
	return B && divine_follows(B["god"]) ? 0.7 : 1

// ---- Gifts on a person ----------------------------------------------------------------------

// Whether this character follows god: taken in by it, or of a faith it has taken up.
/mob/living/human/proc/divine_follows(god)
	god = divine_book_key(god)
	if (!god)
		return FALSE
	if (divine_book_key(divine_patron) == god)
		return !faith_god_dormant() // faith_gods.dm
	return istext(religion) && religion != "none" && faith_god_of(religion) == god

// The gift of kind act this character carries now, or null.
/mob/living/human/proc/divine_gift(act)
	if (!islist(divine_gifts)) // cheap: several callers run often
		return null
	var/list/G = divine_gifts[act]
	if (!islist(G))
		return null
	if (!isnum(G["until"]) || G["until"] <= world.realtime)
		divine_gift_end(act)
		if (client)
			to_chat(src, SPAN_NOTICE("<i>[act == "law" ? "Your oath has run its course." : "Something that was with you has gone."]</i>"))
		return null
	return G

/mob/living/human/proc/divine_gift_end(act)
	if (!islist(divine_gifts))
		return
	divine_gifts -= act
	if (!divine_gifts.len)
		divine_gifts = null

/mob/living/human/proc/divine_gift_give(god, act, list/extra = null)
	if (!islist(divine_gifts))
		divine_gifts = list()
	var/list/G = list("god" = divine_book_key(god), "until" = world.realtime + divine_act_time(god, act))
	for (var/field in extra)
		G[field] = extra[field]
	divine_gifts[act] = G

// Region travel (region_travel_faith.dm): a clean copy of carried gifts, or null.
/proc/divine_gifts_clean(list/L)
	if (!islist(L))
		return null
	var/list/out = list()
	for (var/act in L)
		var/list/G = L[act]
		if (!istext(act) || !divine_acts()[act] || !islist(G) || !istext(G["god"]) || !length(G["god"]) || length(G["god"]) > 64)
			continue
		if (!isnum(G["until"]) || G["until"] <= world.realtime)
			continue
		var/list/row = list("god" = G["god"], "until" = min(G["until"], world.realtime + DIVINE_GIFT_MAX_HOURS * DIVINE_ACT_HOUR))
		var/name = recognition_clean_name(G["name"]) // recognition.dm
		if (name)
			row["name"] = name
		if (recognition_token_valid(G["with"]))
			row["with"] = G["with"]
		if ((act == "trickery" && !row["name"]) || (act == "law" && !row["with"]))
			continue
		out[act] = row
	return out.len ? out : null

// Craft: the next made thing is finer (crafting_skill_roll, crafting_quality.dm).
/mob/living/human/proc/divine_craft_bonus()
	if (!divine_gift("craft"))
		return 0
	divine_gift_end("craft")
	to_chat(src, SPAN_NOTICE("<i>Your hands seem to know the work before you do.</i>"))
	return 0.15

// Trade: how much more they carry (carried_movement_slowdown, mob_movement.dm).
/mob/living/human/proc/divine_carry_m()
	return divine_gift("trade") ? 1.3 : 1

// Wisdom: the next chapter is read in half the time and teaches twice as much (book_research.dm).
/mob/living/human/proc/divine_study_time_m()
	return divine_gift("wisdom") ? 0.5 : 1

/mob/living/human/proc/divine_study_gain_m()
	if (!divine_gift("wisdom"))
		return 1
	divine_gift_end("wisdom")
	to_chat(src, SPAN_NOTICE("<i>The words settle in your mind as if you had always known them.</i>"))
	return 2

// Trickery: the name strangers know them by, or null (known_name_of, recognition.dm).
/mob/living/human/proc/divine_false_name()
	var/list/G = divine_gift("trickery")
	return G ? G["name"] : null

// Law: harm between two people under an oath breaks it (justice_magic_struck, faction_magic_law.dm).
/proc/divine_oath_struck(mob/living/human/attacker, mob/living/human/victim)
	var/list/G = attacker.divine_gift("law")
	if (!G || attacker == victim || G["with"] != victim.identity_token)
		return FALSE
	var/god = G["god"]
	attacker.divine_gift_end("law")
	victim.divine_gift_end("law")
	attacker.divine_mark(god, god_balance_num("defiler_mark_days", 14)) // divine_avatar.dm
	to_chat(attacker, SPAN_DANGER("You have broken your oath of peace, and now you carry a mark for it."))
	to_chat(victim, SPAN_WARNING("The oath between you is broken, and not by you."))
	divine_log_add(god, null, "oath broken", attacker.magic_key(), 0, "[attacker.real_name] struck [victim.real_name]")
	faith_god_tell(god, "[attacker.real_name] broke their oath of peace with [victim.real_name] and carries your mark.")
	return TRUE

// ---- Site acts --------------------------------------------------------------------------------

// Whether A is one of god's temples or holy sites here (divine_rites.dm).
/proc/divine_act_site(god, obj/A)
	if (!istype(A) || QDELETED(A) || !isturf(A.loc))
		return FALSE
	var/list/places = divine_rite_altars(god)
	for (var/label in places)
		if (places[label] == A)
			return TRUE
	return FALSE

// The salt water nearest to T, or null.
/proc/divine_shoal_water(turf/T)
	var/best = null // squared distance
	for (var/turf/floor/beach/water/W in block(locate(max(1, T.x - DIVINE_SHOAL_SEARCH), max(1, T.y - DIVINE_SHOAL_SEARCH), T.z), locate(min(world.maxx, T.x + DIVINE_SHOAL_SEARCH), min(world.maxy, T.y + DIVINE_SHOAL_SEARCH), T.z)))
		var/away = (W.x - T.x) * (W.x - T.x) + (W.y - T.y) * (W.y - T.y)
		if ((isnull(best) || away < best) && fish_water_kind(W) == FISH_WATER_SALT) // fishing_grounds.dm
			best = away
			. = W

// The living crops around T a harvest act reaches, nearest first come first served.
/proc/divine_harvest_crops(turf/T)
	. = list()
	for (var/obj/structure/farming/plant/P in range(DIVINE_BLESSING_REACH, T))
		if (P.vstatic || P.wild || P.stage > P.readyStageMax)
			continue
		if (P.water >= P.max_water && !P.thirsty_minutes && P.stage >= P.readyStageMin)
			continue
		. += P
		if (length(.) >= DIVINE_HARVEST_CROPS)
			return

// Why this site act would do nothing at A, or null.
/proc/divine_site_refusal(god, act, obj/A)
	if (!divine_act_site(god, A))
		return "that is not one of your temples or holy sites"
	switch (act)
		if ("sea")
			if (!divine_shoal_water(get_turf(A)))
				return "there is no salt water within [DIVINE_SHOAL_SEARCH] tiles of it"
		if ("harvest")
			if (!length(divine_harvest_crops(get_turf(A))))
				return "no crop around it needs you"
		if ("night")
			if (map.weather_switched_off())
				return "this land has no weather"
	if (act != "sea" && act != "harvest" && act != "night" && divine_blessed(act, A))
		return "it already lies under such a blessing"
	return null

// Works a site act around A. TRUE when done.
/proc/divine_act_at_site(god, act, obj/A, actor)
	if (divine_act_target(act) != "site" || divine_act_refusal(god, act) || divine_site_refusal(god, act, A))
		return FALSE
	var/turf/T = get_turf(A)
	if (!divine_act_pay(god, act, actor, "[A.name] at [A.x],[A.y],[A.z]"))
		return FALSE
	switch (act)
		if ("sea")
			divine_bless_place(god, act, divine_shoal_water(T))
			A.visible_message(SPAN_NOTICE("Gulls wheel and cry out over the water."))
		if ("harvest")
			for (var/obj/structure/farming/plant/P in divine_harvest_crops(T))
				P.water = P.max_water
				P.thirsty_minutes = 0
				if (P.stage < P.readyStageMin)
					P.stage++
			A.visible_message(SPAN_NOTICE("The crops stand taller than they did a moment ago."))
		else
			divine_bless_place(god, act, A)
			switch (act)
				if ("sun")
					A.visible_message(SPAN_NOTICE("A gentle warmth spreads out from \the [A]."))
				if ("fire")
					A.visible_message(SPAN_NOTICE("Every flame near \the [A] burns a little steadier."))
				if ("night")
					A.visible_message(SPAN_NOTICE("The air turns damp and still, and mist begins to gather."))
				if ("war")
					A.visible_message(SPAN_NOTICE("A fierce heart beats in everyone who keeps faith at \the [A]."))
				if ("death")
					A.visible_message(SPAN_NOTICE("A cold hush falls around \the [A]."))
					divine_spirit_speaks(god, T)
	log_game("Domain act: [actor] worked [act] for [god] at [A.name] ([A.x],[A.y],[A.z]).")
	return TRUE

// Death: the ghosts whose bodies lie around the site are asked, and the first
// to accept says one line to the living there.
/proc/divine_spirits_at(turf/T)
	. = list()
	for (var/mob/observer/ghost/G in player_list)
		var/mob/body = G.mind ? G.mind.current : null
		var/turf/B = get_turf(body)
		if (G.client && !G.admin_ghosted && body && body.stat == DEAD && B && B.z == T.z && get_dist(B, T) <= DIVINE_BLESSING_REACH)
			. += G

/proc/divine_spirit_speaks(god, turf/T)
	var/list/answered = list()
	for (var/mob/observer/ghost/G in divine_spirits_at(T))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(divine_spirit_ask), god, G, T, answered), 1)

// Asks one spirit. answered is shared by all of them: only the first to answer is heard.
/proc/divine_spirit_ask(god, mob/observer/ghost/G, turf/T, list/answered)
	set waitfor = FALSE
	var/said = player_input(G, "You may speak once to the living near where your body lies. What do you say? Leave it empty to stay silent.", "A voice for the dead", null, "text", null, TRUE)
	said = said ? sanitize(said, 200) : null
	if (!said || answered.len || QDELETED(G) || !(G in divine_spirits_at(T)))
		if (said && G)
			to_chat(G, SPAN_NOTICE("The moment has passed."))
		return
	answered += G
	divine_spirit_say(god, G, T, said)

/proc/divine_spirit_say(god, mob/observer/ghost/G, turf/T, said)
	var/mob/body = G.mind ? G.mind.current : null
	var/voice = body ? body.real_name : G.real_name
	. = 0
	for (var/mob/living/human/H in range(DIVINE_BLESSING_REACH, T))
		if (H.client && H.stat == CONSCIOUS)
			var/known = ishuman(body) ? H.known_name_of(body) : voice
			to_chat(H, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("<i>A voice from the dead, [known]: \"[said]\"</i>")))
			.++
	to_chat(G, SPAN_NOTICE("You speak, and the living hear: \"[said]\""))
	log_game("Domain act: the spirit [key_name(G)] spoke through [god] at [T.x],[T.y],[T.z]: [said]")

// ---- Lightning ---------------------------------------------------------------------------------

// Why god can't call lightning onto T, or null.
/proc/divine_lightning_refusal(god, turf/T)
	if (!istype(T) || T.density)
		return "that is not open ground"
	var/area/place = T.loc
	if (!istype(place) || place.location != AREA_OUTSIDE || (locate(/obj/roof) in T))
		return "that spot is under a roof"
	for (var/level = multiz_level_above(T.z), level, level = multiz_level_above(level))
		if (!istype(locate(T.x, T.y, level), /turf/sky))
			return "that spot is under a roof"
	var/list/places = divine_rite_altars(god)
	for (var/label in places)
		var/obj/A = places[label]
		if (A.z == T.z && get_dist(A, T) <= DIVINE_LIGHTNING_REACH)
			return null
	return "it is more than [DIVINE_LIGHTNING_REACH] tiles from your temples and holy sites"

/proc/divine_act_lightning(god, turf/T, actor)
	if (divine_act_refusal(god, "storms") || divine_lightning_refusal(god, T))
		return FALSE
	if (!divine_act_pay(god, "storms", actor, "[T.x],[T.y],[T.z]"))
		return FALSE
	log_game("Domain act: [actor] called lightning for [god] on [T.x],[T.y],[T.z].")
	for (var/mob/living/human/H in viewers(world.view, T))
		to_chat(H, get_dist(H, T) <= 1 ? SPAN_DANGER("The hair on your arms stands up and the air hums. Get away from here!") : SPAN_WARNING("The air over there hums and crackles. Lightning is about to strike."))
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(divine_lightning_strike), T.x, T.y, T.z), DIVINE_LIGHTNING_WARNING)
	return TRUE

// The strike itself. A rod in reach takes it (lightning_rod.dm). It burns and
// knocks down whoever stayed, and only knocks down someone already badly hurt.
/proc/divine_lightning_strike(x, y, z)
	var/obj/structure/lightning_rod/rod = lightning_rod_catching(x, y)
	if (rod)
		rod.take_strike()
		return 0
	weather_lightning(x, y)
	. = 0
	var/turf/T = locate(x, y, z)
	for (var/mob/living/human/H in storey_contents_at(T)) // it strikes the ground, not a floor above it
		if (H.stat == DEAD || H.divine_is_own_god() || (H.ckey && admin_datums[H.ckey]))
			continue
		H.Weaken(3)
		if (H.health > H.maxHealth * 0.5)
			H.apply_damage(DIVINE_LIGHTNING_BURN, BURN, "chest")
		to_chat(H, SPAN_DANGER("Lightning throws you to the ground!"))
		.++

// ---- The wind -------------------------------------------------------------------------------------

/proc/divine_winds()
	return list("North", "Northeast", "East", "Southeast", "South", "Southwest", "West", "Northwest")

/proc/divine_wind_refusal(direction)
	if (!(direction in divine_winds()))
		return "no such wind"
	if (map.weather_switched_off())
		return "this land has no weather"
	if (map.winddirection == direction)
		return "the wind already blows from there"
	return null

/proc/divine_act_wind(god, direction, actor)
	if (divine_act_refusal(god, "sky") || divine_wind_refusal(direction))
		return FALSE
	if (!divine_act_pay(god, "sky", actor, "from the [lowertext(direction)]"))
		return FALSE
	map.winddesc = replacetext(map.winddesc, "[map.winddirection]ern", "[direction]ern")
	map.winddirection = direction
	to_chat(world, "<big>The wind changes direction. It is now blowing from the <b>[direction]</b>.</big>")
	log_game("Domain act: [actor] turned the wind for [god] to [direction].")
	return TRUE

// ---- Acts on one follower ----------------------------------------------------------------------------

// Why god can't work act on H, or null.
/proc/divine_person_act_refusal(god, act, mob/living/human/H, player_ckey)
	if (!istype(H) || QDELETED(H) || H.stat == DEAD)
		return "they are not alive"
	var/why = divine_person_refusal(H, player_ckey) // divine_favour.dm
	if (why)
		return why
	if (!H.divine_follows(god))
		return "they do not follow you"
	if (H.divine_gift(act))
		return "they already carry that gift"
	switch (act)
		if ("healing")
			if (!H.divine_bleeding() && !H.shock_stage && !H.getHalLoss())
				return "they are neither bleeding nor in pain"
		if ("earth")
			if (!divine_ore_near(get_turf(H)))
				return "there is no ore under the ground near them"
	return null

// name: the name to go by, for trickery only.
/proc/divine_act_on_person(god, act, mob/living/human/H, actor, name = null)
	if (divine_act_target(act) != "follower" || divine_act_refusal(god, act) || divine_person_act_refusal(god, act, H, actor))
		return FALSE
	var/list/extra = null
	if (act == "trickery")
		name = divine_false_name_clean(name)
		if (!name)
			return FALSE
		extra = list("name" = name)
	if (!divine_act_pay(god, act, actor, H.real_name))
		return FALSE
	switch (act)
		if ("healing")
			H.divine_close_wounds()
			to_chat(H, SPAN_NOTICE("Warmth runs through your wounds. The bleeding stops and the pain grows distant."))
		if ("earth")
			to_chat(H, SPAN_NOTICE("<i>You feel the ground beneath you as if it were your own hand. [divine_ore_near(get_turf(H))]</i>"))
		else
			H.divine_gift_give(god, act, extra)
			switch (act)
				if ("craft")
					to_chat(H, SPAN_NOTICE("<i>Your hands feel sure. The next thing you make will be finer.</i>"))
				if ("wisdom")
					to_chat(H, SPAN_NOTICE("<i>Your mind feels clear. The next chapter you study will come easily.</i>"))
				if ("wilds")
					to_chat(H, SPAN_NOTICE("<i>You smell of leaves and rain. Wild animals will leave you alone for a while, unless you hurt them.</i>"))
				if ("trade")
					to_chat(H, SPAN_NOTICE("<i>Your load feels lighter. You can carry more for a while.</i>"))
				if ("trickery")
					to_chat(H, SPAN_NOTICE("<i>For a while, people who don't know you will know you as [name].</i>"))
	log_game("Domain act: [actor] worked [act] for [god] on [key_name(H)][name ? " as [name]" : ""].")
	return TRUE

/mob/living/human/proc/divine_bleeding()
	for (var/obj/item/organ/external/E in organs)
		if (E.status & ORGAN_BLEEDING)
			return TRUE
	return FALSE

// Healing: stops the bleeding and eases the pain. The wounds still need to heal.
/mob/living/human/proc/divine_close_wounds()
	for (var/obj/item/organ/external/E in organs)
		E.bandage()
	shock_stage = 0
	adjustHalLoss(-getHalLoss())

// A name a follower may go by, or null: clean, and nobody else's here.
/proc/divine_false_name_clean(name)
	name = recognition_clean_name(istext(name) ? sanitize(name, 40) : null) // recognition.dm
	if (!name)
		return null
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && lowertext(H.real_name) == lowertext(name))
			return null
	return name

// Earth: the best ore in the top bed of rock near T and the way to it, or null.
/proc/divine_ore_near(turf/T)
	if (!T)
		return null
	var/list/worth = list("diamond", "gold", "silver", "uranium", "tin", "copper", "iron", "lead", "zinc", "coal", "sulphur", "saltpeter", "bauxite", "rocksalt", "obsidian")
	var/list/nearest = list()
	for (var/turf/S in block(locate(max(1, T.x - DIVINE_ORE_REACH), max(1, T.y - DIVINE_ORE_REACH), T.z), locate(min(world.maxx, T.x + DIVINE_ORE_REACH), min(world.maxy, T.y + DIVINE_ORE_REACH), T.z)))
		var/kind = rock_face_vein_at(S, ROCK_STOREY_TOP) // storey_rock.dm
		if (kind && (!nearest[kind] || get_dist(S, T) < get_dist(nearest[kind], T)))
			nearest[kind] = S
	var/list/found = list()
	for (var/kind in worth)
		var/turf/S = nearest[kind]
		if (!S)
			continue
		var/away = get_dist(S, T)
		found += "[rock_face_vein_kinds()[kind][4]] [away ? "[away] step\s [dir2text(get_dir(T, S))]" : "right below you"]"
		if (found.len >= 3)
			break
	return found.len ? "In the rock under the cellars there is [english_list(found)]." : null

// ---- Acts between two people ---------------------------------------------------------------------------

// Why god can't work act between A and B, or null.
/proc/divine_pair_refusal(god, act, mob/living/human/A, mob/living/human/B, player_ckey)
	if (A == B)
		return "it takes two people"
	for (var/mob/living/human/H in list(A, B))
		if (QDELETED(H) || H.stat != CONSCIOUS)
			return "both must be awake"
		var/why = divine_person_refusal(H, player_ckey)
		if (why)
			return "[H.real_name]: [why]"
	if (!istype(A) || !istype(B))
		return "both must be awake"
	if (!A.divine_follows(god) && !B.divine_follows(god))
		return "neither of them follows you"
	if (act == "law" && (A.divine_gift("law") || B.divine_gift("law")))
		return "one of them is already under an oath"
	if (act == "love" && !divine_grudge(A, B) && !divine_grudge(B, A))
		return "there is no grudge between them"
	return null

/proc/divine_grudge(mob/living/human/A, mob/living/human/B)
	var/list/entry = A.relationship_entry(B.get_identity_token()) // relationships.dm
	return entry && entry["g"] ? TRUE : FALSE

// Asks both. The act is paid for and worked only if both agree in time.
/proc/divine_act_ask_pair(god, act, mob/living/human/A, mob/living/human/B, actor)
	if (divine_act_target(act) != "pair" || divine_act_refusal(god, act) || divine_pair_refusal(god, act, A, B, actor))
		return FALSE
	var/until = world.time + DIVINE_ASK_TIME
	var/list/agreed = list()
	for (var/mob/living/human/H in list(A, B))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(divine_pair_ask), god, act, H, H == A ? B : A, actor, until, agreed), 1)
	return TRUE

// Asks one of the two. agreed is shared by both; the second to agree sets the act going.
/proc/divine_pair_ask(god, act, mob/living/human/H, mob/living/human/other, actor, until, list/agreed)
	set waitfor = FALSE
	var/asks = act == "law" ? "A voice asks you to swear an oath of peace with [H.known_name_of(other)]. Whoever strikes the other first will carry a mark for it. Do you swear?" : "A voice asks you to set aside your grudge with [H.known_name_of(other)]. Will you?"
	var/answer = player_alert(H, asks, act == "law" ? "An oath of peace" : "A mended grudge", list("Yes", "No"))
	if (QDELETED(H) || QDELETED(other))
		return
	if (answer != "Yes" || world.time > until)
		faith_god_tell(god, "[H.real_name] did not agree.")
		return
	agreed |= H
	if (agreed.len < 2)
		return
	if (divine_act_on_pair(god, act, other, H, actor))
		faith_god_tell(god, "[other.real_name] and [H.real_name] agreed.")
	else
		faith_god_tell(god, "[other.real_name] and [H.real_name] agreed, but it could not be done now.")

/proc/divine_act_on_pair(god, act, mob/living/human/A, mob/living/human/B, actor)
	if (divine_act_target(act) != "pair" || divine_act_refusal(god, act) || divine_pair_refusal(god, act, A, B, actor))
		return FALSE
	if (!divine_act_pay(god, act, actor, "[A.real_name] and [B.real_name]"))
		return FALSE
	for (var/mob/living/human/H in list(A, B))
		var/mob/living/human/other = H == A ? B : A
		if (act == "law")
			H.divine_gift_give(god, act, list("with" = other.get_identity_token()))
			to_chat(H, SPAN_NOTICE("You are sworn to peace with [H.known_name_of(other)]. Whoever strikes the other first will carry a mark for it."))
		else
			var/list/entry = H.relationship_entry(other.get_identity_token())
			if (entry)
				entry -= "g"
			to_chat(H, SPAN_NOTICE("You let go of your grudge with [H.known_name_of(other)]."))
	log_game("Domain act: [actor] worked [act] for [god] between [key_name(A)] and [key_name(B)].")
	return TRUE

#undef DIVINE_ACT_HOUR
#undef DIVINE_BLESSING_REACH
#undef DIVINE_FOG_REACH
#undef DIVINE_SHOAL_SEARCH
#undef DIVINE_LIGHTNING_REACH
#undef DIVINE_LIGHTNING_WARNING
#undef DIVINE_LIGHTNING_BURN
#undef DIVINE_ORE_REACH
#undef DIVINE_SUN_C
#undef DIVINE_HARVEST_CROPS
#undef DIVINE_ASK_TIME
#undef DIVINE_GIFT_MAX_HOURS
