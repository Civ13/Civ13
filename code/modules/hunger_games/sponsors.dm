// Hunger Games sponsors: ghosts and observers send gifts to living tributes by
// parachute. Points come with time, and better gifts cost more of them.

#define SPONSOR_POINT_EVERY (3 MINUTES)
#define SPONSOR_POINTS_MAX 4
// Gifts to one tribute come at least this far apart.
#define SPONSOR_GIFT_GAP (90 SECONDS)

/// Returns the gifts by name: list(points, description, item paths).
/proc/sponsor_gifts()
	return list(
		"Bread and water" = list(1, "A bun and a filled waterskin.", list(/obj/item/weapon/reagent_containers/food/snacks/bun, /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin)),
		"Bandages" = list(1, "Stops bleeding.", list(/obj/item/stack/medical/bruise_pack/bint)),
		"Gas mask" = list(1, "Keeps out the poison fog.", list(/obj/item/clothing/mask/gas/modern)),
		"Medicine" = list(2, "Antitoxin and a painkiller.", list(/obj/item/weapon/pill_pack/antitox, /obj/item/weapon/pill_pack/tramadol)),
		"Knife" = list(2, "A survival knife.", list(/obj/item/weapon/material/kitchen/utensil/knife/survival)),
		"Bow" = list(3, "A short bow and a quiver of arrows.", list(/obj/item/weapon/gun/projectile/bow/shortbow, /obj/item/weapon/storage/backpack/quiver/medieval)),
		"Chainmail" = list(4, "A shirt of chainmail.", list(/obj/item/clothing/suit/armor/medieval/chainmail)))

/// Makes sponsors of the ghosts and observers, and gives them points as time passes.
/obj/map_metadata/battleroyale/hunger_games/proc/sponsor_tick(now)
	for (var/mob/observer/ghost/G in player_list)
		if (!G.client || !can_sponsor(G.client.ckey))
			continue
		var/key = G.client.ckey
		var/list/S = sponsors[key]
		if (!S)
			S = list("points" = 1, "next" = now + SPONSOR_POINT_EVERY)
			sponsors[key] = S
		else if (now >= S["next"])
			S["points"] = min(SPONSOR_POINTS_MAX, S["points"] + 1)
			S["next"] = now + SPONSOR_POINT_EVERY
		if (!(/mob/observer/ghost/proc/sponsor_tribute in G.verbs))
			G.verbs += /mob/observer/ghost/proc/sponsor_tribute
			to_chat(G, "<big>You are now a sponsor. Use <b>Sponsor a Tribute</b> in the Ghost tab to send a gift. You gain a point every 3 minutes.</big>")

/// Returns TRUE when the player with key may sponsor: a tribute still alive may not.
/obj/map_metadata/battleroyale/hunger_games/proc/can_sponsor(key)
	var/datum/arena_tribute/T = tribute_by_key(key)
	return !T || !T.alive

/// Returns why the sponsor with key cannot send the gift to T at playtime now, or null.
/obj/map_metadata/battleroyale/hunger_games/proc/gift_refusal(key, datum/arena_tribute/T, gift, now)
	if (games_over || isnull(gong_at))
		return "The games are not running."
	if (!can_sponsor(key))
		return "You are still a tribute yourself."
	if (!T || !T.alive || QDELETED(T.body))
		return "That tribute has fallen."
	var/list/G = sponsor_gifts()[gift]
	var/list/S = sponsors[key]
	if (!G || !S || S["points"] < G[1])
		return "You do not have enough points for that gift."
	if (now < T.next_gift)
		return "[T.key] has just had a gift. Try again in [ceil((T.next_gift - now) / 10)] seconds."
	if (!gift_landing(T))
		return "[T.key] is somewhere a parachute cannot reach."
	return null

/// Returns a free tile outdoors beside T where a parachute can land, or null.
/obj/map_metadata/battleroyale/hunger_games/proc/gift_landing(datum/arena_tribute/T)
	var/turf/here = get_turf(T.body)
	if (!here || here.z != arena_z)
		return null
	var/list/free = list()
	for (var/turf/near in view(2, here))
		if (near != here && arena_ground_free(near) && !((zone_of(get_area(near))) in closed_areas))
			free += near
	return length(free) ? pick(free) : null

/// Pays for the gift and drops it beside T. Returns the parcel, or null when it was refused.
/obj/map_metadata/battleroyale/hunger_games/proc/send_gift(key, datum/arena_tribute/T, gift, now)
	if (gift_refusal(key, T, gift, now))
		return null
	var/list/G = sponsor_gifts()[gift]
	sponsors[key]["points"] -= G[1]
	T.next_gift = now + SPONSOR_GIFT_GAP
	var/obj/structure/closet/crate/parcel = arena_crate(gift_landing(T), /obj/structure/closet/crate/empty, G[3])
	parcel.name = "sponsor's parcel"
	parcel.desc = "A crate under a silver parachute."
	parcel.drift_down()
	to_chat(T.body, "<big>A silver parachute drifts down beside you. A sponsor has sent you a gift.</big>")
	return parcel

/// Draws the crate floating down on a parachute for two and a half seconds.
/obj/structure/closet/crate/proc/drift_down()
	var/image/chute = image('icons/effects/parachute.dmi', src, layer = MOB_LAYER + 1)
	chute.pixel_x = -16
	chute.pixel_y = 16
	overlays += chute
	pixel_y = 256
	animate(src, time = 25, pixel_y = 0, easing = QUAD_EASING | EASE_OUT)
	addtimer(CALLBACK(src, PROC_REF(drift_landed), chute), 25)

/// Takes the parachute off a crate that has landed.
/obj/structure/closet/crate/proc/drift_landed(image/chute)
	overlays -= chute
	pixel_y = 0
	playsound(get_turf(src), 'sound/effects/thud.ogg', 50)

/// Ghost verb of the Hunger Games: pick a tribute and a gift for them.
/mob/observer/ghost/proc/sponsor_tribute()
	set name = "Sponsor a Tribute"
	set category = "Ghost"
	set desc = "Send a parachute gift to a living tribute."

	var/obj/map_metadata/battleroyale/hunger_games/games = map
	if (!istype(games) || !client)
		return
	var/key = client.ckey
	var/list/S = games.sponsors[key]
	if (!S)
		return
	var/list/people = list()
	for (var/datum/arena_tribute/T in games.living_tributes())
		people += list(picker_option(T.key, "District [T.district]", T.body, value = T))
	var/datum/arena_tribute/chosen = pick_option(src, "Who should have your gift?", "Sponsor a Tribute", people)
	if (!istype(chosen) || !client)
		return
	var/list/options = list()
	var/list/gifts = sponsor_gifts()
	for (var/gift in gifts)
		var/list/G = gifts[gift]
		var/short = S["points"] < G[1] ? "You have [S["points"]] of [G[1]] points" : null
		options += list(picker_option(gift, G[2], G[3][1], list("[G[1]] point\s"), short, gift))
	var/gift = pick_option(src, "You have [S["points"]] point\s. What do you send [chosen.key]?", "Sponsor a Tribute", options)
	if (!gift || !client || client.ckey != key || map != games)
		return
	var/now = processes.ticker.playtime_elapsed
	var/refusal = games.gift_refusal(key, chosen, gift, now)
	if (refusal)
		to_chat(src, SPAN_WARNING(refusal))
		return
	if (games.send_gift(key, chosen, gift, now))
		to_chat(src, SPAN_NOTICE("Your gift is on its way to [chosen.key]."))

#undef SPONSOR_POINT_EVERY
#undef SPONSOR_POINTS_MAX
#undef SPONSOR_GIFT_GAP
