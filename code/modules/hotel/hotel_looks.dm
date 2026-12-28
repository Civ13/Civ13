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

/// The dances of the hotel, in the order the page lists them.
/proc/hotel_dances()
	return list("sway", "two step", "disco", "twist", "shuffle", "moonwalk", "charleston", "robot", "floss", "running man", "hip roll", "arm wave", "raise the roof", "jig", "flamenco", "star jump")

/// The gestures of the hotel, in the order the page lists them.
/proc/hotel_gestures()
	return list("wave", "bow", "laugh", "clap", "shrug", "nod", "high five", "beckon", "yawn", "salute")

/// Picks clothes, hair and skin.
/datum/hotel_guest/proc/dress_at_random()
	outfit = rand(1, hotel_outfits().len)
	woman = length(hotel_outfits()[outfit]) > 2
	hair = woman ? pick("Long Hair", "Ponytail 1", "Bun", "Bob", "Shoulder-length Hair") : pick("Short Hair", "Cut Hair", "Crewcut", "Parted", "Slick")
	hair_colour = pick("#2b1d14", "#4a3020", "#6e4426", "#a3703c", "#c9a063", "#8a3a22", "#3a3a40")
	skin = pick(0, 0, -20, -45, -80, -120)

/// Puts on the next outfit that suits them.
/datum/hotel_guest/proc/change()
	var/list/outfits = hotel_outfits()
	do
		outfit = outfit % outfits.len + 1
	while ((length(outfits[outfit]) > 2) != woman)
	wear()

/// Takes a cup of coffee in the right hand.
/datum/hotel_guest/proc/take_drink()
	sips = 4
	next_sip = world.time + 15
	wear()

/// Looks as they are dressed now, and tells the room when that is new.
/datum/hotel_guest/proc/wear()
	var/now = "[outfit] [hair] [hair_colour] [skin] [sips > 0]"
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
	while (to_draw.len)
		var/datum/hotel_guest/next = to_draw[1]
		var/id = next.look
		if (!drawn[id])
			drawn[id] = draw_look(next)
		if (next.look == id) // they didn't change again meanwhile
			to_draw -= next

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
		H.equip_to_slot_or_del(new /obj/item/weapon/reagent_containers/food/drinks/coffee(H), slot_r_hand)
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
	var/image/held = R.held_images["r"]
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
		else if (name == "keys")
			for (var/list/P in limb_music_poses(name, way))
				steps += list(list(4, "ease", way, P))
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
			if (!(name in hotel_gestures()) && !(name in list("press", "reach", "open door", "pull on", "browse", "turn knob", "read", "sip", "talk", "shout", "breathe", "shift weight", "look round")))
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
