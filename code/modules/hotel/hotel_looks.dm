// What the page inside Discord needs to draw a guest of Hotel Delphine: what they wear, cut into limbs, and every
// movement as the game plays it. All of it comes from the game's own clothes, dances and limbs, worn and posed by one
// body nobody sees (hotel.model), so whatever is added to those works in the hotel too.

/// The outfits of the wardrobe, each list(what is worn on the body, shoes, whether it is cut for a woman).
/proc/hotel_outfits()
	var/static/list/outfits = null
	if (!outfits)
		outfits = list(
			list(/obj/item/clothing/under/modern1, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/sundress, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/modern2, /obj/item/clothing/shoes/black),
			list(/obj/item/clothing/under/sundress/blue, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/modern3, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/blackdress/short, /obj/item/clothing/shoes/black, TRUE),
			list(/obj/item/clothing/under/modern4, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/sundress/orange, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/tacticool_hawaiian, /obj/item/clothing/shoes/sandal),
			list(/obj/item/clothing/under/sundress/purple, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/modern7, /obj/item/clothing/shoes/black),
			list(/obj/item/clothing/under/sundress/red, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/tacticool_hawaiian/green, /obj/item/clothing/shoes/sandal),
			list(/obj/item/clothing/under/blackdress, /obj/item/clothing/shoes/black, TRUE),
			list(/obj/item/clothing/under/modern8, /obj/item/clothing/shoes/laceup, TRUE),
			list(/obj/item/clothing/under/tacticool_hawaiian/purple, /obj/item/clothing/shoes/sandal))
	return outfits

/// Metadata for each outfit row so the look editor can label and gate unlockable styles.
/proc/hotel_outfit_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list(
			list("id" = 1, "name" = "Charcoal Suit", "woman" = FALSE, "unlock" = null),
			list("id" = 2, "name" = "Summer Sundress", "woman" = TRUE, "unlock" = null),
			list("id" = 3, "name" = "Evening Jacket", "woman" = FALSE, "unlock" = null),
			list("id" = 4, "name" = "Azure Sundress", "woman" = TRUE, "unlock" = null),
			list("id" = 5, "name" = "Lounge Blazer", "woman" = FALSE, "unlock" = null),
			list("id" = 6, "name" = "Cocktail Dress", "woman" = TRUE, "unlock" = null),
			list("id" = 7, "name" = "Resort Casual", "woman" = FALSE, "unlock" = null),
			list("id" = 8, "name" = "Sunset Sundress", "woman" = TRUE, "unlock" = null),
			list("id" = 9, "name" = "Tropical Shirt", "woman" = FALSE, "unlock" = null),
			list("id" = 10, "name" = "Violet Sundress", "woman" = TRUE, "unlock" = null),
			list("id" = 11, "name" = "Midnight Suit", "woman" = FALSE, "unlock" = null),
			list("id" = 12, "name" = "Crimson Sundress", "woman" = TRUE, "unlock" = null),
			list("id" = 13, "name" = "Emerald Resort", "woman" = FALSE, "unlock" = null),
			list("id" = 14, "name" = "Gala Gown", "woman" = TRUE, "unlock" = "patron"),
			list("id" = 15, "name" = "Tailored Ensemble", "woman" = TRUE, "unlock" = null),
			list("id" = 16, "name" = "Royal Resort", "woman" = FALSE, "unlock" = "veteran"))
	return meta

/// Hair styles available in the look editor (every name matches appearance.dm).
/proc/hotel_hairs_male()
	var/static/list/hairs = null
	if (!hairs)
		hairs = list("Short Hair", "Cut Hair", "Crewcut", "Parted", "Slick", "Buzzcut", "Pompadour", "Quiff", "Bedhead", "Bald")
	return hairs

/proc/hotel_hairs_female()
	var/static/list/hairs = null
	if (!hairs)
		hairs = list("Long Hair", "Ponytail 1", "Bun", "Bob", "Shoulder-length Hair", "Longer Hair", "Ponytail 2", "Side Ponytail", "Beehive", "Bobcurl")
	return hairs

/proc/hotel_all_hairs()
	var/static/list/all_hairs = null
	if (!all_hairs)
		all_hairs = hotel_hairs_male() + hotel_hairs_female()
	return all_hairs

/// Hair colour swatches available in the look editor.
/proc/hotel_hair_colours()
	var/static/list/colours = null
	if (!colours)
		colours = list("#1e1e24", "#2b1d14", "#4a3020", "#6e4426", "#a3703c", "#c9a063", "#8a3a22", "#3a3a40", "#d9d9e0", "#b84a62", "#3c6e8f")
	return colours

/// Skin tones available in the look editor.
/proc/hotel_skins()
	var/static/list/skins = null
	if (!skins)
		skins = list(
			list("tone" = 0, "name" = "Fair", "hex" = "#f1c7a6"),
			list("tone" = -20, "name" = "Light", "hex" = "#e0af8b"),
			list("tone" = -45, "name" = "Warm", "hex" = "#c78e65"),
			list("tone" = -80, "name" = "Tan", "hex" = "#9e6844"),
			list("tone" = -120, "name" = "Deep", "hex" = "#6e4229"),
			list("tone" = -150, "name" = "Rich", "hex" = "#472919"))
	return skins

/proc/hotel_skin_tones()
	var/static/list/tones = null
	if (!tones)
		tones = list(0, -20, -45, -80, -120, -150)
	return tones

/// Available drink kinds guests can hold.
/proc/hotel_drinks()
	var/static/list/drinks = null
	if (!drinks)
		drinks = list("water", "coffee", "tea", "cocktail", "soda")
	return drinks

/// The dances of the hotel, in the order the page lists them.
/proc/hotel_dances()
	return list("sway", "two step", "disco", "twist", "shuffle", "moonwalk", "charleston", "robot", "floss", "running man", "hip roll", "arm wave", "raise the roof", "jig", "flamenco", "star jump")

/// The gestures of the hotel, in the order the page lists them.
/proc/hotel_gestures()
	return list("wave", "bow", "laugh", "clap", "shrug", "nod", "high five", "beckon", "yawn", "salute")

/// Picks clothes, hair and skin.
/datum/hotel_guest/proc/dress_at_random()
	var/list/meta = hotel_outfit_meta()
	var/list/open_outfits = list()
	for (var/list/M in meta)
		if (!M["unlock"])
			open_outfits += M["id"]
	outfit = pick(open_outfits)
	woman = length(hotel_outfits()[outfit]) > 2
	hair = woman ? pick("Long Hair", "Ponytail 1", "Bun", "Bob", "Shoulder-length Hair") : pick("Short Hair", "Cut Hair", "Crewcut", "Parted", "Slick")
	hair_colour = pick("#2b1d14", "#4a3020", "#6e4426", "#a3703c", "#c9a063", "#8a3a22", "#3a3a40")
	skin = pick(0, 0, -20, -45, -80, -120)

/// Puts on the next unlocked outfit that suits them.
/datum/hotel_guest/proc/change()
	var/list/outfits = hotel_outfits()
	var/list/meta = hotel_outfit_meta()
	var/list/P = hotel.profile_of(player)
	var/list/earned = P["badges_earned"]
	for (var/step = 1 to outfits.len)
		outfit = outfit % outfits.len + 1
		var/list/M = meta[outfit]
		if ((length(outfits[outfit]) > 2) != woman)
			continue
		if (M["unlock"] && !(M["unlock"] in earned))
			continue
		break
	wear()
	hotel.save_guest_profile(src)

/// Updates a guest's look from the look editor. Returns error text or null.
/datum/hotel_guest/proc/set_look(list/req)
	var/list/outfits = hotel_outfits()
	var/list/meta = hotel_outfit_meta()
	var/list/P = hotel.profile_of(player)
	var/list/earned = P["badges_earned"]
	var/new_woman = ("woman" in req) ? !!req["woman"] : woman
	var/new_outfit = outfit
	if (isnum(req["outfit"]))
		var/o = round(req["outfit"])
		if (o < 1 || o > outfits.len)
			return "That outfit does not exist."
		var/list/M = meta[o]
		if (M["unlock"] && !(M["unlock"] in earned))
			return "That outfit is locked."
		new_outfit = o
		new_woman = !!M["woman"]
	var/new_hair = hair
	if (istext(req["hair"]))
		if (!(req["hair"] in hotel_all_hairs()))
			return "That hairstyle is not available."
		new_hair = req["hair"]
	var/new_colour = hair_colour
	if (istext(req["hair_colour"]))
		var/col = lowertext(req["hair_colour"])
		if (!(col in hotel_hair_colours()))
			return "That hair colour is not available."
		new_colour = col
	var/new_skin = skin
	if (isnum(req["skin"]))
		var/s = round(req["skin"])
		if (!(s in hotel_skin_tones()))
			return "That skin tone is not available."
		new_skin = s
	var/new_badge = badge
	if (istext(req["badge"]))
		if (req["badge"] == "")
			new_badge = null
		else if (!(req["badge"] in earned))
			return "You have not earned that badge yet."
		else
			new_badge = req["badge"]
	woman = new_woman
	outfit = new_outfit
	hair = new_hair
	hair_colour = new_colour
	skin = new_skin
	var/badge_changed = (badge != new_badge)
	badge = new_badge
	wear()
	if (badge_changed)
		room?.tell("badge", id, badge)
	hotel.save_guest_profile(src)
	return null

/// Takes a drink in the right hand.
/datum/hotel_guest/proc/take_drink(kind = "coffee")
	if (!(kind in hotel_drinks()))
		kind = "coffee"
	drink = kind
	sips = 4
	next_sip = world.time + 15
	wear()
	room?.tell("drink", id, drink)

/// Looks as they are dressed now, and tells the room when that is new.
/datum/hotel_guest/proc/wear()
	var/now = "[outfit] [hair] [hair_colour] [skin] [sips > 0 ? drink : 0]"
	if (!hotel.looks[now])
		hotel.looks[now] = "[hotel.looks.len + 1]"
	if (look == hotel.looks[now])
		return
	look = hotel.looks[now]
	hotel.want_look(src)
	room?.tell("look", id, look)

/// Draws the look of a guest if that wasn't done yet. One after the other, as there is one model, and never while
/// somebody waits for an answer: cutting an outfit sleeps when the world is busy.
/datum/hotel/proc/want_look(datum/hotel_guest/G)
	set waitfor = FALSE
	if (drawn[G.look] || (G in to_draw))
		return
	to_draw += G
	if (to_draw.len > 1)
		return
	sleep(0)
	draw_waiting()

/// Draws the looks that wait, one after the other.
/datum/hotel/proc/draw_waiting()
	while (to_draw.len)
		var/datum/hotel_guest/next = to_draw[1]
		var/id = next.look
		if (!drawn[id])
			drawn[id] = draw_look(next)
		if (next.look == id) // they didn't change again meanwhile
			to_draw -= next

/// Wears every outfit once while the world starts, so their pictures are read from the disk before the first guest comes.
/// A busy disk would otherwise hold up the whole world then. Stops after half a minute; the rest is read when it is worn.
/datum/hotel/proc/try_on_outfits()
	var/started = world.timeofday
	var/datum/hotel_guest/G = new
	to_draw += G // there is one model: a guest who comes meanwhile waits for it
	for (var/i = 1 to length(hotel_outfits()))
		G.dress_at_random()
		G.outfit = i
		G.woman = length(hotel_outfits()[i]) > 2
		try
			draw_look(G)
		catch (var/exception/E)
			world.log << "Hotel Delphine: outfit [i] could not be drawn: [E] ([E.file]:[E.line])"
		if (world.timeofday - started > 300)
			break
	to_draw -= G
	draw_waiting()
	world.log << "Hotel Delphine: open, with its pictures read in [round((world.timeofday - started) / 10, 0.1)] s."

/// Dresses the model as a guest and cuts that into limbs.
/datum/hotel/proc/draw_look(datum/hotel_guest/G)
	var/mob/living/human/H = model
	for (var/obj/item/I in H)
		if (!istype(I, /obj/item/organ))
			H.drop_from_inventory(I)
			qdel(I)
	var/list/outfit = hotel_outfits()[G.outfit]
	H.gender = G.woman ? FEMALE : MALE
	H.s_tone = G.skin
	H.h_style = G.hair
	H.r_hair = hex2num(copytext(G.hair_colour, 2, 4))
	H.g_hair = hex2num(copytext(G.hair_colour, 4, 6))
	H.b_hair = hex2num(copytext(G.hair_colour, 6, 8))
	H.f_style = "Shaved"
	var/uniform = outfit[1]
	var/shoes = outfit[2]
	H.equip_to_slot_or_del(new uniform(H), slot_w_uniform)
	H.equip_to_slot_or_del(new shoes(H), slot_shoes)
	if (G.sips > 0)
		var/drink_path = /obj/item/weapon/reagent_containers/food/drinks/coffee
		switch (G.drink)
			if ("tea")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/tea
			if ("cocktail")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/cocktail
			if ("soda")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/can/cola
			if ("water")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/drinkingglass
		H.equip_to_slot_or_del(new drink_path(H), slot_r_hand)
	H.force_update_limbs()
	H.update_body()
	H.update_hair()
	H.regenerate_icons()
	var/obj/effect/dance_rig/R = new(null, H)
	var/datum/limb_outfit/O = R.outfit
	if (!O || (!O.icon && !O.cut()))
		qdel(R)
		return null
	. = list("icon" = agent_icon_base64(O.icon), "hem" = R.hem, "wide" = R.wide)
	var/image/held = R.held_images?["r"]
	if (istype(held))
		var/list/holds = list()
		for (var/way in list(NORTH, SOUTH, EAST, WEST))
			holds["[way]"] = limb_picture_hold(held, way, R.joints.hand_x("r", way), R.joints.fist_y)
		.["held"] = list("source" = "[held.icon]", "icon" = "[held.icon]" ? null : agent_icon_base64(held.icon), "state" = held.icon_state, "x" = held.pixel_x, "y" = held.pixel_y, "holds" = holds)
	qdel(R)

/// Returns a movement by name for all four ways it can face, or null when there is none of that name:
/// list(steps = way -> list of list(tenths of a second, easing, way to face or 0, pose), loop, free = nothing stays in the hands,
/// wrist, keys = the ground in pixels that one round of a gait covers).
/datum/hotel/proc/move(name)
	. = list("steps" = list(), "loop" = 1)
	for (var/way in list(NORTH, SOUTH, EAST, WEST))
		var/list/steps = list()
		if (name == "walk")
			// A foot is down for half the round, and stays where it is on the floor.
			var/down = LIMB_KEYS / 2
			.["ground"] = limb_step_size(name)["ground"] * LIMB_KEYS / down
			for (var/i = 0 to LIMB_KEYS - 1)
				steps += list(list(1, "line", way, limb_step_pose(name, i * 360 / LIMB_KEYS, way, down, core_hooks().limb_joints(model))))
		else if (name == "sit")
			steps += list(list(3, "ease", way, limb_seat_pose(name, 0, way)))
		else if (name in list("keys", "drums"))
			for (var/list/P in limb_music_poses(name == "drums" ? "kit" : name, way))
				steps += list(list(4, "ease", way, P))
		else if (name in list("decks", "mic", "arcade"))
			// One movement of the hands after the other, over and over.
			for (var/act in (name == "decks" ? list("turn knob", "press", "turn knob", "look round") : (name == "mic" ? list("talk", "shout", "talk") : list("tap key", "tap key", "press"))))
				for (var/list/step in limb_act_moves(act, way, FALSE))
					steps += list(list(step[1], step[2], way, step[3]))
		else if (findtext(name, "dance:") == 1)
			var/dance = copytext(name, 7)
			if (!(dance in hotel_dances()))
				return null
			var/obj/effect/dance_rig/R = new(null, model)
			R.home = way
			R.facing = way
			R.dance = dance
			for (var/list/step in dance_steps(dance, R))
				steps += list(list(step[1] * 4, step[2], step[3], step[4]))
			qdel(R)
			.["free"] = (dance in dance_free_hands())
			.["wrist"] = 0.3
			.["grip"] = 0.45
		else
			if (!(name in hotel_gestures()) && !(name in list("press", "reach", "open door", "pull on", "browse", "turn knob", "read", "sip", "eat", "wash", "talk", "shout", "breathe", "shift weight", "look round")))
				return null
			.["loop"] = 0
			for (var/list/step in limb_act_moves(name, way, FALSE))
				steps += list(list(step[1], step[2], way, step[3]))
		for (var/list/step in steps)
			step[4] = hotel_short_pose(step[4])
		.["steps"]["[way]"] = steps

/// Returns a pose without the numbers that are 0, rounded for sending.
/proc/hotel_short_pose(list/P)
	if (!P)
		return null
	. = list()
	for (var/k in P)
		if (P[k])
			.[k] = round(P[k], 0.01)
	if (!length(.))
		.["hop"] = 0 // an empty list would arrive as an array
