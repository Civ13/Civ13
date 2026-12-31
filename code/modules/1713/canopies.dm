// ============================================================
// Canopies, ship deck awnings and staked guyed tarps
// ------------------------------------------------------------
// A canopy shelters the tile under it from rain, snow, sleet and hail without
// adding a storey or a walkable floor overhead, and without counting toward a
// ship's or airship's deck limit (hull_storeys.dm, built_body.dm).
//
// Shared rules for every /obj/structure/canopy:
//   - No storey added: lays no /obj/structure/loft, no /obj/roof and no upper
//     z-level floor. Placed on an upper storey or a ship's upper or second
//     deck, it is a fitting of that storey (storey_fittings.dm).
//   - No climbing onto or through it: refuses climbs, Climb Up and ladders
//     under it.
//   - Collapses under falling weight: anyone or anything falling onto its tile
//     from above brings that canopy down and leaves its kit or sheet to pick up.
//   - Blocks the rain: under_canopy() counts it, its WEATHER_ROOF_PLANE mask
//     cuts precipitation off the tile on its storey, and ground weather leaves
//     ground-storey canopies out in the 2.5D view.
//
// Two families:
//   1. Framed and ship canopies (/obj/structure/canopy/ship, /thatch, /palm,
//      /hide, /cloth): self-framed awnings. Ship canopies bolt to any ship or
//      boat deck (main deck, upper deck or second deck), ride, turn and cross
//      with her, and never add a deck or count toward BUILT_HULL_MAX_DECK_TILES
//      or HULL_STOREY_TOP.
//   2. Staked canopies (/obj/structure/canopy/staked): players drive stakes
//      (/obj/structure/canopy_stake) or poles (/obj/structure/canopy_pole)
//      into the ground, string connecting guy ropes (/obj/structure/canopy_rope)
//      between them, and pitch canopy sheets over the rigged line. Stakes,
//      poles and guy ropes all have density = FALSE so people walk through
//      them freely; any vehicle hitting a pole, stake or connecting rope
//      brings the connected canopy down.
// ============================================================

#define CANOPY_ROPE_MAX_SPAN 4
#define CANOPY_RIG_SCAN_RANGE 10
#define CANOPY_PITCH_TIME 30
#define CANOPY_DRIVE_TIME 25
#define CANOPY_DRIVE_HAMMER_TIME 12
#define CANOPY_PULL_TIME 20

var/global/canopy_rig_counter = 0

/mob/living/human/var/tmp/canopy_rope_tie_key = null

/// Generates a unique save-safe identifier for a connected canopy rig or guy line.
/proc/canopy_new_id(prefix = "rig")
	return "[prefix]-[md5("[world.realtime]|[world.time]|[++canopy_rig_counter]")]"

/// Returns the canopy standing on turf T on storey, or null.
/proc/canopy_at_storey(turf/T, storey = 0)
	if (!T)
		return null
	return storey_locate_at(/obj/structure/canopy, T, storey)

/// Returns TRUE when a ground-storey canopy on T masks ground weather in the 2.5D view.
/proc/canopy_masks_ground_weather(turf/T)
	if (!T)
		return FALSE
	for (var/obj/structure/canopy/C in T) // any storey: checked for storey 0 below
		if (!QDELETED(C) && !storey_of_own(C))
			return TRUE
	return FALSE

/// Returns TRUE when AM is a vehicle whose impact knocks down canopy poles, stakes or guy ropes.
/proc/is_canopy_collapsing_vehicle(atom/movable/AM)
	if (!AM || QDELETED(AM))
		return FALSE
	if (istype(AM, /obj/structure/vehicleparts/frame) || istype(AM, /obj/structure/vehicleparts/axis))
		return TRUE
	if (istype(AM, /obj/structure/vehicle))
		return TRUE
	if (istype(AM, /obj/structure/trains) || istype(AM, /obj/structure/train_part))
		return TRUE
	if (istype(AM, /obj/structure/closet/crate/cart))
		return TRUE
	return FALSE

/// Returns TRUE when turf T is a ship or boat deck on storey that can hold a ship canopy.
/proc/canopy_ship_surface_ok(turf/T, storey = 0)
	if (!istype(T) || T.density)
		return FALSE
	if (storey > 0)
		var/obj/structure/loft/L = loft_at(T, storey)
		return istype(L, /obj/structure/loft/upper_deck) && !L.blocks && !QDELETED(L)
	if (storey < 0)
		return FALSE
	if (hull_storey_hull_at(T))
		return !!below_deck_plank(T)
	if (istype(T, /turf/floor/ship) || istype(T, /turf/floor/wood/ship) || istype(T, /turf/floor/sub_deck))
		return TRUE
	for (var/obj/covers/C in T) // any storey: floor covers sit on storey 0
		if (!QDELETED(C) && !C.wall && !C.incomplete && (C.afloat || istype(C, /obj/covers/repairedfloor/ship) || is_liquid_water(T)))
			return TRUE
	for (var/obj/structure/vehicleparts/frame/F in T) // any storey: frames sit on storey 0
		if (!QDELETED(F) && F.axis && (istype(F.axis, /obj/structure/vehicleparts/axis/ship) || istype(F.axis, /obj/structure/vehicleparts/axis/boat)))
			return TRUE
	return FALSE

/// Returns TRUE when turf T has solid footing on storey for a framed canopy.
/proc/canopy_framed_surface_ok(turf/T, storey = 0)
	if (!istype(T) || T.density || istype(T, /turf/floor/space) || istype(T, /turf/floor/lava))
		return FALSE
	if (storey > 0)
		var/obj/structure/loft/L = loft_at(T, storey)
		return L && !L.blocks && !QDELETED(L)
	if (storey < 0)
		return FALSE
	if (building_open_turf(T))
		for (var/obj/covers/C in T) // any storey: floor covers sit on storey 0
			if (!QDELETED(C) && !C.wall && !C.incomplete)
				return TRUE
		return FALSE
	if (is_liquid_water(T))
		for (var/obj/covers/C in T) // any storey: floor covers sit on storey 0
			if (!QDELETED(C) && !C.wall && !C.incomplete)
				return TRUE
		return FALSE
	return istype(T, /turf/floor)

/// Returns TRUE when bare earth, grass, sand, gravel or snow on T can take a driven stake or pole.
/proc/canopy_ground_driveable(turf/T)
	if (!istype(T, /turf/floor) || T.density || building_open_turf(T) || is_liquid_water(T) || istype(T, /turf/floor/space) || istype(T, /turf/floor/lava))
		return FALSE
	if (hull_storey_hull_at(T) || istype(T, /turf/floor/ship) || istype(T, /turf/floor/wood/ship) || istype(T, /turf/floor/sub_deck) || istype(T, /turf/floor/habitat) || istype(T, /turf/floor/lander_deck))
		return FALSE
	for (var/obj/covers/C in T) // any storey: floor covers sit on storey 0
		if (!QDELETED(C) && !C.wall)
			return FALSE
	if (locate(/obj/structure/vehicleparts/frame) in T) // any storey: vehicles stand on the ground
		return FALSE
	if (istype(T, /turf/floor/dirt) || istype(T, /turf/floor/grass) || istype(T, /turf/floor/winter) || istype(T, /turf/floor/beach) || istype(T, /turf/floor/gravel) || istype(T, /turf/floor/rocky) || istype(T, /turf/floor/trench) || istype(T, /turf/floor/plating/ironsand))
		return TRUE
	return FALSE

/// Returns a refusal reason when a canopy cannot be pitched on T at storey, or null when clear.
/proc/canopy_tile_refusal(turf/T, storey = 0)
	if (!istype(T) || T.density)
		return "You need an open tile to pitch the canopy."
	if (storey < 0)
		return "There is no room to pitch a canopy below ground."
	if (storey == 0)
		var/area/A = get_area(T)
		if (A && A.location == AREA_INSIDE)
			return "This spot is already indoors."
		if (locate(/obj/roof) in T) // any storey: /obj/roof roofs storey 0
			return "This tile already has a roof over it."
	else
		for (var/obj/structure/loft/L in T) // any storey: matched against L.storey below
			if (!QDELETED(L) && L.storey == storey && L.blocks)
				return "There is a wall in the way."
		for (var/obj/structure/loft/above in T) // any storey: checks storeys above storey
			if (!QDELETED(above) && above.storey > storey)
				return "There is already a deck or floor overhead."
	if (canopy_at_storey(T, storey) || storey_locate_at(/obj/structure/tent, T, storey) || storey_locate_at(/obj/structure/lean_to, T, storey))
		return "There is already a canopy or shelter here."
	for (var/obj/O in storey_contents_at(T, storey))
		if (QDELETED(O))
			continue
		if (istype(O, /obj/covers))
			var/obj/covers/C = O
			if (C.wall)
				return "There is a wall in the way."
		else if (istype(O, /obj/structure/vehicleparts/movement/sail))
			return "The mast is in the way."
	return null

/// Collapses any canopy on turf T at landing_storey when something falls onto it from above. Returns how many collapsed.
/proc/canopy_fall_impact(turf/T, landing_storey = 0, atom/movable/fallen = null)
	. = 0
	if (!istype(T))
		return
	for (var/obj/structure/canopy/C in T) // any storey: matched against landing_storey below
		if (QDELETED(C) || storey_of_own(C) != landing_storey)
			continue
		var/what = (fallen && !QDELETED(fallen)) ? "\the [fallen]" : "falling weight"
		C.collapse("\The [C] tears loose and collapses as [what] crashes onto it!")
		.++

/// Re-checks every canopy on turf T after a floor, deck or rigging piece there goes away.
/proc/canopy_recheck_tile(turf/T)
	if (!istype(T))
		return
	for (var/obj/structure/canopy/C in T.contents.Copy()) // any storey: each canopy checks its own storey support
		if (!QDELETED(C) && !C.support_ok())
			C.collapse("\The [C] loses its footing and collapses!")

// ============================================================
// Base canopy structure
// ============================================================

/obj/structure/canopy
	name = "canopy"
	desc = "An overhead rain shelter stretched on light stanchions that collapses if someone or something falls onto it."
	icon = 'icons/obj/canopies.dmi'
	icon_state = "frame_wood_0"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	climbable = FALSE
	flammable = TRUE
	health = 60
	not_movable = TRUE
	not_disassemblable = TRUE
	var/cover_style = "cloth"
	var/frame_style = "frame_wood"
	var/kit_type = /obj/item/canopy_kit/cloth
	var/material_name = "cloth"
	var/join_group = "framed"
	var/tmp/collapsing = FALSE
	var/tmp/image/cover_overlay = null // owned
	var/tmp/image/weather_mask_overlay = null // owned

/obj/structure/canopy/persistence_runtime_var(key)
	return key == "collapsing" || key == "cover_overlay" || key == "weather_mask_overlay" || ..()

/obj/structure/canopy/structure_impact_material()
	return material_name

/obj/structure/canopy/is_climbable_with_support()
	return FALSE

/obj/structure/canopy/do_climb(mob/living/user)
	if (user)
		to_chat(user, SPAN_WARNING("\The [src] will not bear your weight."))
	return FALSE

/obj/structure/canopy/MouseDrop_T(mob/target, mob/user)
	if (target == user && isliving(user))
		to_chat(user, SPAN_WARNING("\The [src] will not bear your weight."))
		return
	return ..()

/obj/structure/canopy/New()
	..()
	if (isturf(loc))
		update_icon()
		refresh_neighbors()

/obj/structure/canopy/after_load()
	..()
	if (isturf(loc))
		update_icon()

/obj/structure/canopy/Destroy()
	var/turf/site = isturf(loc) ? loc : null
	var/own_storey = storey_fitting
	overlays.Cut()
	cover_overlay = null
	weather_mask_overlay = null
	. = ..()
	if (site)
		for (var/d in cardinal)
			var/turf/N = get_step(site, d)
			if (!N)
				continue
			for (var/obj/structure/canopy/C in storey_contents_at(N, own_storey))
				if (!QDELETED(C))
					C.update_icon()

/obj/structure/canopy/storey_fitting_put(storey)
	..()
	update_icon()
	refresh_neighbors()

/obj/structure/canopy/storey_fitting_loaded()
	..()
	update_icon()
	refresh_neighbors()

/obj/structure/canopy/craft_carried(list/aboard)
	..()
	if (QDELETED(src) || !isturf(loc))
		return
	if (!support_ok())
		collapse("\The [src] tears loose and collapses!")
		return
	update_icon()

/// Refreshes border joins on cardinal neighbour canopies on the same storey.
/obj/structure/canopy/proc/refresh_neighbors()
	if (!isturf(loc))
		return
	var/own_storey = storey_of_own(src)
	for (var/d in cardinal)
		var/turf/N = get_step(loc, d)
		if (!N)
			continue
		for (var/obj/structure/canopy/C in storey_contents_at(N, own_storey))
			if (C != src && !QDELETED(C))
				C.update_icon()

/// Returns TRUE when other joins seamlessly with this canopy along a shared edge.
/obj/structure/canopy/proc/joins_with(obj/structure/canopy/other)
	return istype(other) && !QDELETED(other) && other.join_group == join_group && storey_of_own(other) == storey_of_own(src)

/// Computes the 4-bit cardinal connection mask (NORTH=1, SOUTH=2, EAST=4, WEST=8) on this storey.
/obj/structure/canopy/proc/neighbor_mask()
	if (!isturf(loc))
		return 0
	var/mask = 0
	var/own_storey = storey_of_own(src)
	for (var/d in cardinal)
		var/turf/N = get_step(loc, d)
		if (!N)
			continue
		for (var/obj/structure/canopy/C in storey_contents_at(N, own_storey))
			if (C != src && joins_with(C))
				mask |= d
				break
	return mask

/obj/structure/canopy/update_icon()
	overlays.Cut()
	var/mask = neighbor_mask()
	icon_state = frame_style ? "[frame_style]_[mask]" : ""

	var/cover_layer = storey_fitting ? (LOFT_WALKER_LAYER + 0.25) : (MOB_LAYER + 1)
	cover_overlay = image(icon, "[cover_style]_[mask]", layer = cover_layer)
	cover_overlay.mouse_opacity = 0
	overlays += cover_overlay

	weather_mask_overlay = image('icons/effects/weather_roof.dmi', icon_state = "roof")
	weather_mask_overlay.plane = WEATHER_ROOF_PLANE
	weather_mask_overlay.alpha = 3
	weather_mask_overlay.mouse_opacity = 0
	weather_mask_overlay.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	overlays += weather_mask_overlay

/// On a tilted 2.5D screen: the canopy lid overhead and poles on unjoined north/south ends.
/obj/structure/canopy/tilt_faces()
	var/mask = neighbor_mask()
	. = list(list("[cover_style]_[mask]", "lid", 0, 0, 20))
	if (!(mask & SOUTH))
		. += list(list("canopy_poles_tilt", "both", 0, -13, 0))
	if (!(mask & NORTH))
		. += list(list("canopy_poles_tilt", "both", 0, 13, 0))

/// Returns TRUE when the surface or rigging holding this canopy up is still intact.
/obj/structure/canopy/proc/support_ok()
	if (!isturf(loc))
		return FALSE
	return canopy_framed_surface_ok(loc, storey_of_own(src))

/// Spawns the folded kit or tarp sheet on turf T at own_storey when this canopy comes down.
/obj/structure/canopy/proc/drop_recovered_item(turf/T, own_storey)
	if (!T || !kit_type)
		return null
	var/obj/item/dropped = new kit_type(T)
	if (own_storey > 0)
		dropped.loft_item_put_up(own_storey)
	return dropped

/// Collapses this canopy, announcing reason_msg and dropping its kit or sheet when drop_kit is TRUE.
/obj/structure/canopy/proc/collapse(reason_msg = null, drop_kit = TRUE)
	if (collapsing || QDELETED(src))
		return
	collapsing = TRUE
	var/turf/site = get_turf(src)
	var/own_storey = storey_of_own(src)
	if (site)
		playsound(site, 'sound/effects/wood_cutting.ogg', 65, TRUE)
		visible_message(SPAN_DANGER(reason_msg || "\The [src] collapses!"))
	if (drop_kit && site && !persistence_save_in_progress)
		drop_recovered_item(site, own_storey)
	qdel(src)

/obj/structure/canopy/verb/take_down_verb()
	set name = "Take Down Canopy"
	set category = null
	set src in view(1)
	take_down(usr)

/// Folds and removes this canopy for user after a short work delay.
/obj/structure/canopy/proc/take_down(mob/user)
	var/turf/site = get_turf(src)
	var/datum/save_epoch = persistence_admission_identity
	if (!site || !ismob(user) || !canopy_actor_ready(user, site, save_epoch) || !within_reach(user, src))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts taking down \the [src]."), SPAN_NOTICE("You start taking down \the [src]."))
	var/wait_ok = hull_storey_hull_at(site) && isliving(user) ? hull_wait(user, CANOPY_PITCH_TIME, src) : do_after(user, CANOPY_PITCH_TIME, src)
	if (!wait_ok || QDELETED(src) || loc != site || !canopy_actor_ready(user, site, save_epoch) || !within_reach(user, src))
		return FALSE
	var/own_storey = storey_of_own(src)
	user.visible_message(SPAN_NOTICE("[user] takes down \the [src]."), SPAN_NOTICE("You take down \the [src]."))
	var/obj/item/packed = drop_recovered_item(site, own_storey)
	if (packed && ishuman(user) && !own_storey)
		var/mob/living/human/H = user
		H.put_in_any_hand_if_possible(packed)
	qdel(src)
	return TRUE

/obj/structure/canopy/attack_hand(mob/user)
	if (!ishuman(user) || !within_reach(user, src))
		return ..()
	if (user.a_intent == I_GRAB)
		to_chat(user, SPAN_WARNING("\The [src] will not bear your weight."))
		return
	if (user.a_intent == I_HARM)
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		user.do_attack_animation(src)
		playsound(get_turf(src), 'sound/weapons/punch1.ogg', 50, TRUE)
		health -= 8
		if (health <= 0)
			collapse("\The [src] tears apart and collapses!")
		return
	take_down(user)

/obj/structure/canopy/attackby(obj/item/W, mob/user)
	if (!within_reach(user, src))
		return
	if (is_tool(W, TOOL_CROWBAR) || is_tool(W, TOOL_WRENCH))
		take_down(user)
		return
	if (flammable && istype(W, /obj/item/flashlight/torch))
		var/obj/item/flashlight/torch/T = W
		if (T.on)
			user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
			user.do_attack_animation(src)
			health -= 25
			if (prob(40) && isturf(loc))
				var/obj/effect/fire/F = new(loc)
				if (storey_fitting)
					F.storey_fitting = storey_fitting
			if (health <= 0)
				collapse("\The [src] burns through and collapses!", FALSE)
			return
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.do_attack_animation(src)
	playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 65, TRUE)
	health -= max(4, W.force)
	if (health <= 0)
		collapse("\The [src] gives way and collapses!", !flammable || W.damtype != "fire")

/obj/structure/canopy/ex_act(severity)
	collapse("\The [src] is blown apart!", severity >= 3)

// ============================================================
// Family 1A: Ship canopies (deck awnings)
// ============================================================

/obj/structure/canopy/ship
	name = "canvas ship canopy"
	desc = "A sailcloth deck awning lashed to stanchions. It keeps rain off the deck without adding an upper deck, and collapses if anyone falls onto it."
	icon_state = "frame_ship_0"
	cover_style = "ship_canvas"
	frame_style = "frame_ship"
	kit_type = /obj/item/canopy_kit/ship
	material_name = "canvas"
	join_group = "ship_canvas"
	health = 75

/obj/structure/canopy/ship/support_ok()
	if (!isturf(loc))
		return FALSE
	return canopy_ship_surface_ok(loc, storey_of_own(src))

/obj/structure/canopy/ship/tarred
	name = "tarred ship canopy"
	desc = "A heavy weather-cloth deck awning treated against spray and rain. It adds no deck above and collapses under falling weight."
	cover_style = "ship_tarred"
	kit_type = /obj/item/canopy_kit/ship/tarred
	material_name = "canvas"
	join_group = "ship_tarred"
	health = 95

/obj/structure/canopy/ship/nylon
	name = "marine nylon canopy"
	desc = "A synthetic marine awning on metal stanchions. It shelters the deck from rain without adding a storey, and collapses if someone falls onto it."
	icon_state = "frame_metal_0"
	cover_style = "ship_nylon"
	frame_style = "frame_metal"
	kit_type = /obj/item/canopy_kit/ship/nylon
	material_name = "cloth"
	join_group = "ship_nylon"
	flammable = FALSE
	health = 100

// ============================================================
// Family 1B: Framed land and veranda canopies
// ============================================================

/obj/structure/canopy/thatch
	name = "thatch canopy"
	desc = "Woven reeds and straw propped on light poles to keep the rain off, collapsing if someone or something falls onto it."
	cover_style = "thatch"
	kit_type = /obj/item/canopy_kit/thatch
	material_name = "thatch"
	join_group = "thatch"
	health = 50

/obj/structure/canopy/palm
	name = "palm frond canopy"
	desc = "Layered palm fronds lashed over light poles to shed tropical rain, collapsing if someone or something falls onto it."
	cover_style = "palm"
	kit_type = /obj/item/canopy_kit/palm
	material_name = "palm"
	join_group = "palm"
	health = 50

/obj/structure/canopy/hide
	name = "hide canopy"
	desc = "Stitched hides stretched on wooden posts to block the rain. It collapses if anyone or anything falls onto it."
	cover_style = "hide"
	kit_type = /obj/item/canopy_kit/hide
	material_name = "leather"
	join_group = "hide"
	health = 70

/obj/structure/canopy/cloth
	name = "cloth canopy"
	desc = "A woven cloth awning on slender wooden posts that keeps the rain off. It adds no floor overhead and collapses under falling weight."
	cover_style = "cloth"
	kit_type = /obj/item/canopy_kit/cloth
	material_name = "cloth"
	join_group = "cloth"
	health = 60

// ============================================================
// Canopy kits (framed and ship canopies)
// ============================================================

/obj/item/canopy_kit
	name = "cloth canopy kit"
	desc = "A rolled canopy with light corner stanchions. Use it in hand or on a deck tile to pitch rain shelter without adding a storey."
	icon = 'icons/obj/canopies.dmi'
	icon_state = "kit_cloth"
	w_class = ITEM_SIZE_NORMAL
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	flammable = TRUE
	var/canopy_type = /obj/structure/canopy/cloth
	var/ship_only = FALSE

/// Returns a refusal reason when user cannot pitch this kit on site, or null when allowed.
/obj/item/canopy_kit/proc/pitch_refusal(mob/user, turf/site)
	if (!ismob(user) || !isturf(site) || user.z != site.z || get_dist(user, site) > 1)
		return "Stand on or beside the tile where you want to pitch \the [src]."
	var/storey = storey_of_own(user)
	if (storey_out_of_reach(site, user) && storey_of_own(user) == 0)
		return "You cannot reach that spot."
	var/tile_err = canopy_tile_refusal(site, storey)
	if (tile_err)
		return tile_err
	if (ship_only)
		if (!canopy_ship_surface_ok(site, storey))
			return "Rig \the [src] on the planked deck of a ship or boat."
	else if (!canopy_framed_surface_ok(site, storey))
		return "There is no solid floor or ground there to hold \the [src]."
	return null

/// Pitches this canopy kit on site for user. Returns TRUE when handled.
/obj/item/canopy_kit/proc/pitch_at(mob/user, turf/site)
	var/datum/save_epoch = persistence_admission_identity
	if (!canopy_actor_ready(user, site, save_epoch))
		return TRUE
	var/why = pitch_refusal(user, site)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return TRUE
	var/storey = storey_of_own(user)
	user.visible_message(SPAN_NOTICE("[user] starts rigging \the [src]."), SPAN_NOTICE("You start rigging \the [src]."))
	var/wait_ok = hull_storey_hull_at(site) && isliving(user) ? hull_wait(user, CANOPY_PITCH_TIME, site) : do_after(user, CANOPY_PITCH_TIME, site)
	if (!wait_ok || QDELETED(src) || (loc != user && loc != get_turf(user)) || !canopy_actor_ready(user, site, save_epoch) || storey_of_own(user) != storey)
		return TRUE
	why = pitch_refusal(user, site)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return TRUE
	var/obj/structure/canopy/C = new canopy_type(site)
	if (storey)
		C.storey_fitting_put(storey)
	playsound(site, 'sound/effects/wood_cutting.ogg', 50, TRUE)
	user.visible_message(SPAN_NOTICE("[user] pitches \the [C]."), SPAN_NOTICE("You pitch \the [C]."))
	qdel(src)
	return TRUE

/obj/item/canopy_kit/attack_self(mob/user)
	var/turf/here = get_turf(user)
	if (!here)
		return
	var/storey = storey_of_own(user)
	// Pitch underfoot first; if already covered, pitch one step ahead.
	if (canopy_at_storey(here, storey))
		var/turf/ahead = get_step(here, user.dir)
		if (ahead)
			here = ahead
	pitch_at(user, here)

/obj/item/canopy_kit/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag || istype(target, /obj/item/weapon/storage))
		return ..()
	var/turf/site = get_turf(target)
	if (site && !istype(target, /obj/structure/canopy))
		pitch_at(user, site)
		return TRUE
	return ..()

/obj/item/canopy_kit/ship
	name = "canvas ship canopy kit"
	desc = "Sailcloth and deck stanchions for roofing part of a ship against rain without adding a deck or counting toward her deck limit."
	icon_state = "kit_ship_canvas"
	canopy_type = /obj/structure/canopy/ship
	ship_only = TRUE

/obj/item/canopy_kit/ship/tarred
	name = "tarred ship canopy kit"
	desc = "Tarred weather-cloth and deck stanchions for sheltering a ship's deck, upper deck or second deck from rain without adding a storey."
	icon_state = "kit_ship_tarred"
	canopy_type = /obj/structure/canopy/ship/tarred

/obj/item/canopy_kit/ship/nylon
	name = "marine nylon canopy kit"
	desc = "Synthetic marine cloth and metal stanchions for roofing part of a vessel's deck without adding a storey."
	icon_state = "kit_ship_nylon"
	canopy_type = /obj/structure/canopy/ship/nylon
	flammable = FALSE

/obj/item/canopy_kit/thatch
	name = "thatch canopy kit"
	desc = "Bundled thatch and light poles for a simple rain canopy."
	icon_state = "kit_thatch"
	canopy_type = /obj/structure/canopy/thatch

/obj/item/canopy_kit/palm
	name = "palm canopy kit"
	desc = "Palm fronds and light poles for a rain-shedding shade canopy."
	icon_state = "kit_palm"
	canopy_type = /obj/structure/canopy/palm

/obj/item/canopy_kit/hide
	name = "hide canopy kit"
	desc = "Stitched hides and wooden posts for an overhead rain canopy."
	icon_state = "kit_hide"
	canopy_type = /obj/structure/canopy/hide

/obj/item/canopy_kit/cloth
	name = "cloth canopy kit"
	desc = "Woven cloth and wooden posts for an overhead rain canopy."
	icon_state = "kit_cloth"
	canopy_type = /obj/structure/canopy/cloth

// ============================================================
// Family 2: Ground-driven stakes, poles, guy ropes and staked canopies
// ============================================================

/obj/item/canopy_stake
	name = "canopy stake"
	desc = "A notched wooden peg driven into bare ground to anchor canopy guy ropes. People walk past it freely, while a vehicle hitting it collapses the rig."
	icon = 'icons/obj/canopies.dmi'
	icon_state = "canopy_stake"
	w_class = ITEM_SIZE_SMALL
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	flammable = TRUE
	amount = 1
	loose_pile_max = LOOSE_PILE_MAX
	var/placed_type = /obj/structure/canopy_stake

/obj/item/canopy_stake/New()
	..()
	loose_pile_update()

/obj/item/canopy_stake/dropped(mob/user)
	..()
	loose_pile_dropped()

/obj/item/canopy_stake/attackby(obj/item/W, mob/user)
	if (loose_pile_gather(W, user))
		return
	..()

/obj/item/canopy_stake/attack_hand(mob/user)
	if (loose_pile_take_one(user))
		return
	..()

/obj/item/canopy_stake/examine(mob/user)
	..()
	loose_pile_examine(user)

/// Returns TRUE when user carries a hammer in their other hand to drive stakes or poles faster.
/proc/canopy_user_has_hammer(mob/user, obj/item/driving)
	if (!ishuman(user))
		return FALSE
	var/mob/living/human/H = user
	for (var/obj/item/held in list(H.l_hand, H.r_hand))
		if (held && held != driving && is_tool(held, TOOL_HAMMER))
			return TRUE
	return FALSE

/// Returns a refusal reason when user cannot drive this stake or pole into site, or null when allowed.
/obj/item/canopy_stake/proc/drive_refusal(mob/user, turf/site)
	if (!ismob(user) || !isturf(site) || user.z != site.z || get_dist(user, site) > 1)
		return "Stand on or beside the ground where you want to drive \the [src]."
	if (storey_of_own(user) != 0)
		return "Drive \the [src] into the ground, not on an upper storey."
	if (!canopy_ground_driveable(site))
		return "You need bare earth, grass, sand, gravel or snow to drive \the [src] into."
	if (storey_locate_at(/obj/structure/canopy_anchor, site, 0))
		return "There is already a stake or pole driven into the ground here."
	return null

/// Drives one stake or pole into site for user. Returns TRUE when handled.
/obj/item/canopy_stake/proc/drive_into(mob/user, turf/site)
	var/datum/save_epoch = persistence_admission_identity
	if (!canopy_actor_ready(user, site, save_epoch))
		return TRUE
	var/why = drive_refusal(user, site)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return TRUE
	var/delay = canopy_user_has_hammer(user, src) ? CANOPY_DRIVE_HAMMER_TIME : CANOPY_DRIVE_TIME
	user.visible_message(SPAN_NOTICE("[user] starts driving \the [src] into the ground."), SPAN_NOTICE("You start driving \the [src] into the ground."))
	if (!do_after(user, delay, site) || QDELETED(src) || (loc != user && loc != get_turf(user)) || !canopy_actor_ready(user, site, save_epoch))
		return TRUE
	why = drive_refusal(user, site)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return TRUE
	var/obj/structure/canopy_anchor/driven = new placed_type(site)
	playsound(site, 'sound/effects/wood_cutting.ogg', 55, TRUE)
	user.visible_message(SPAN_NOTICE("[user] drives \the [driven] into the ground."), SPAN_NOTICE("You drive \the [driven] into the ground. Tie rope between poles and stakes to rig a canopy."))
	loose_pile_use(1)
	return TRUE

/obj/item/canopy_stake/attack_self(mob/user)
	var/turf/site = get_turf(user)
	if (!site)
		return
	if (storey_locate_at(/obj/structure/canopy_anchor, site, 0))
		var/turf/ahead = get_step(site, user.dir)
		if (ahead)
			site = ahead
	drive_into(user, site)

/obj/item/canopy_stake/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag || istype(target, /obj/item/weapon/storage) || istype(target, /obj/item/canopy_stake))
		return ..()
	var/turf/site = get_turf(target)
	if (site && !istype(target, /obj/structure/canopy_anchor))
		drive_into(user, site)
		return TRUE
	return ..()

/obj/item/canopy_pole
	parent_type = /obj/item/canopy_stake
	name = "canopy pole"
	desc = "A slender upright pole driven into the ground to hold up a staked canopy. Players walk freely past it, while a vehicle hitting it brings the canopy down."
	icon_state = "canopy_pole"
	w_class = ITEM_SIZE_NORMAL
	placed_type = /obj/structure/canopy_pole

// ---- Driven anchors (stakes & poles): non-dense so players walk through freely ----

/obj/structure/canopy_anchor
	name = "driven canopy stake"
	desc = "A wooden peg driven into the ground for canopy guy ropes."
	icon = 'icons/obj/canopies.dmi'
	icon_state = "stake_driven"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	climbable = FALSE
	flammable = TRUE
	health = 35
	layer = 2.85
	not_movable = TRUE
	not_disassemblable = TRUE
	var/item_type = /obj/item/canopy_stake
	var/base_state = "stake_driven"
	var/tied_state = "stake_tied"
	var/rig_id = null
	var/tmp/collapsing = FALSE

/obj/structure/canopy_anchor/persistence_runtime_var(key)
	return key == "collapsing" || ..()

/obj/structure/canopy_anchor/craft_left_behind()
	return TRUE

/obj/structure/canopy_anchor/is_climbable_with_support()
	return FALSE

/obj/structure/canopy_anchor/after_load()
	..()
	update_icon()

/// Returns TRUE when at least one connecting guy rope is tied to this anchor's tile.
/obj/structure/canopy_anchor/proc/has_tied_rope()
	var/turf/T = get_turf(src)
	if (!T || !rig_id)
		return FALSE
	for (var/obj/structure/canopy_rope/R in range(CANOPY_ROPE_MAX_SPAN, T))
		if (!QDELETED(R) && R.rig_id == rig_id && ((R.end1_x == T.x && R.end1_y == T.y) || (R.end2_x == T.x && R.end2_y == T.y)))
			return TRUE
	return FALSE

/obj/structure/canopy_anchor/update_icon()
	icon_state = has_tied_rope() ? tied_state : base_state

/obj/structure/canopy_anchor/Crossed(atom/movable/AM)
	if (!AM || (AM.aloft_in && aloft_aboard(AM)) || !storey_same_actual_floor(src, AM))
		return
	..()
	if (is_canopy_collapsing_vehicle(AM))
		canopy_rig_vehicle_hit(src, AM)

/obj/structure/canopy_anchor/Bumped(atom/movable/AM)
	..()
	if (AM && !(AM.aloft_in && aloft_aboard(AM)) && storey_same_actual_floor(src, AM) && is_canopy_collapsing_vehicle(AM))
		canopy_rig_vehicle_hit(src, AM)

/obj/structure/canopy_anchor/verb/pull_up_verb()
	set name = "Pull Up"
	set category = null
	set src in view(1)
	pull_up(usr)

/// Pulls this driven stake or pole out of the ground, dropping any lines tied to it and rechecking canopies.
/obj/structure/canopy_anchor/proc/pull_up(mob/user)
	var/turf/site = get_turf(src)
	var/datum/save_epoch = persistence_admission_identity
	if (!site || !ismob(user) || !canopy_actor_ready(user, site, save_epoch) || !within_reach(user, src))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts pulling up \the [src]."), SPAN_NOTICE("You start pulling up \the [src]."))
	if (!do_after(user, CANOPY_PULL_TIME, src) || QDELETED(src) || loc != site || !canopy_actor_ready(user, site, save_epoch) || !within_reach(user, src))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] pulls up \the [src]."), SPAN_NOTICE("You pull up \the [src]."))
	uproot(TRUE)
	return TRUE

/// Removes this anchor from the ground, snapping ropes attached to its coordinates and collapsing unsupported staked canopies.
/obj/structure/canopy_anchor/proc/uproot(drop_item = TRUE, collapse_whole_rig = FALSE, reason_msg = null)
	if (collapsing || QDELETED(src))
		return
	collapsing = TRUE
	var/turf/site = get_turf(src)
	var/my_rig = rig_id
	if (drop_item && site && item_type && !persistence_save_in_progress)
		loose_pile_spawn(item_type, site, 1)
	if (site && my_rig)
		canopy_sever_lines_at(site, my_rig, TRUE)
	qdel(src)
	if (site && my_rig)
		if (collapse_whole_rig)
			canopy_collapse_rig(site, my_rig, reason_msg)
		else
			canopy_recheck_rig(site, my_rig, reason_msg)

/obj/structure/canopy_anchor/attack_hand(mob/user)
	if (!ishuman(user) || !within_reach(user, src))
		return ..()
	if (user.a_intent == I_HARM)
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		user.do_attack_animation(src)
		playsound(get_turf(src), 'sound/weapons/punch1.ogg', 50, TRUE)
		health -= 6
		if (health <= 0)
			visible_message(SPAN_DANGER("\The [src] snaps!"))
			uproot(FALSE)
		return
	pull_up(user)

/obj/structure/canopy_anchor/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/material/rope) || istype(W, /obj/item/stack/crude_twine))
		canopy_rope_use_on_anchor(src, W, user)
		return
	if (istype(W, /obj/item/canopy_sheet))
		var/obj/item/canopy_sheet/S = W
		S.pitch_at(user, get_turf(src))
		return
	if (!within_reach(user, src))
		return
	if (is_tool(W, TOOL_CROWBAR) || is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_SHOVEL))
		pull_up(user)
		return
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.do_attack_animation(src)
	playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 65, TRUE)
	health -= max(5, W.force)
	if (health <= 0)
		visible_message(SPAN_DANGER("\The [src] splinters and gives way!"))
		uproot(FALSE)

/obj/structure/canopy_anchor/ex_act(severity)
	uproot(FALSE, TRUE, "The blast tears down the staked canopy!")

/obj/structure/canopy_stake
	parent_type = /obj/structure/canopy_anchor
	name = "driven canopy stake"
	desc = "A wooden peg driven flush enough for people to walk freely past. Tie rope between it and a canopy pole; a vehicle hitting it collapses the canopy."
	icon_state = "stake_driven"
	item_type = /obj/item/canopy_stake
	base_state = "stake_driven"
	tied_state = "stake_tied"
	health = 35
	layer = 2.85

/obj/structure/canopy_pole
	parent_type = /obj/structure/canopy_anchor
	name = "driven canopy pole"
	desc = "A slender wooden canopy pole driven into the earth. People walk past it freely; tie guy ropes from it to driven stakes or poles, and watch for vehicles."
	icon_state = "pole_driven"
	item_type = /obj/item/canopy_pole
	base_state = "pole_driven"
	tied_state = "pole_tied"
	health = 45
	layer = 2.95

// ---- Connecting guy ropes (non-dense, vehicle-collapsible) ----

/obj/structure/canopy_rope
	name = "canopy guy rope"
	desc = "A taut line stretched between canopy poles and ground stakes. People step past it freely, while a vehicle running into it brings the canopy down."
	icon = 'icons/obj/canopies.dmi'
	icon_state = "guy_rope_ns"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	climbable = FALSE
	flammable = TRUE
	health = 20
	layer = 2.88
	not_movable = TRUE
	not_disassemblable = TRUE
	var/rig_id = null
	var/line_id = null
	var/rope_kind = "ns"
	var/end1_x = 0
	var/end1_y = 0
	var/end2_x = 0
	var/end2_y = 0
	var/refund_path = /obj/item/stack/material/rope
	var/drops_refund = FALSE
	var/tmp/collapsing = FALSE

/obj/structure/canopy_rope/persistence_runtime_var(key)
	return key == "collapsing" || ..()

/obj/structure/canopy_rope/craft_left_behind()
	return TRUE

/obj/structure/canopy_rope/is_climbable_with_support()
	return FALSE

/obj/structure/canopy_rope/after_load()
	..()
	update_icon()

/obj/structure/canopy_rope/update_icon()
	icon_state = "guy_rope_[rope_kind]"

/obj/structure/canopy_rope/Crossed(atom/movable/AM)
	if (!AM || (AM.aloft_in && aloft_aboard(AM)) || !storey_same_actual_floor(src, AM))
		return
	..()
	if (is_canopy_collapsing_vehicle(AM))
		canopy_rig_vehicle_hit(src, AM)

/obj/structure/canopy_rope/Bumped(atom/movable/AM)
	..()
	if (AM && !(AM.aloft_in && aloft_aboard(AM)) && storey_same_actual_floor(src, AM) && is_canopy_collapsing_vehicle(AM))
		canopy_rig_vehicle_hit(src, AM)

/obj/structure/canopy_rope/verb/untie_verb()
	set name = "Untie Guy Rope"
	set category = null
	set src in view(1)
	untie(usr)

/// Unties this guy line, returning its rope and collapsing any canopy that depended on it.
/obj/structure/canopy_rope/proc/untie(mob/user)
	var/turf/site = get_turf(src)
	var/datum/save_epoch = persistence_admission_identity
	if (!site || !ismob(user) || !canopy_actor_ready(user, site, save_epoch) || !within_reach(user, src))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts untying \the [src]."), SPAN_NOTICE("You start untying \the [src]."))
	if (!do_after(user, 15, src) || QDELETED(src) || loc != site || !canopy_actor_ready(user, site, save_epoch) || !within_reach(user, src))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] unties \the [src]."), SPAN_NOTICE("You untie \the [src]."))
	sever_line(TRUE, FALSE)
	return TRUE

/// Removes every segment of this guy line, optionally refunding its rope and collapsing or rechecking the rig.
/obj/structure/canopy_rope/proc/sever_line(drop_rope = TRUE, collapse_whole_rig = FALSE, reason_msg = null)
	if (collapsing || QDELETED(src))
		return
	var/turf/site = get_turf(src)
	var/my_rig = rig_id
	var/my_line = line_id
	if (site && my_line)
		canopy_remove_line_segments(site, my_line, drop_rope)
	else
		collapsing = TRUE
		if (drop_rope && drops_refund && site && refund_path && !persistence_save_in_progress)
			new refund_path(site, 1)
		qdel(src)
	if (site && my_rig)
		canopy_refresh_anchor_icons(site, my_rig)
		if (collapse_whole_rig)
			canopy_collapse_rig(site, my_rig, reason_msg)
		else
			canopy_recheck_rig(site, my_rig, reason_msg)

/obj/structure/canopy_rope/attack_hand(mob/user)
	if (!ishuman(user) || !within_reach(user, src))
		return ..()
	untie(user)

/obj/structure/canopy_rope/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/canopy_sheet))
		var/obj/item/canopy_sheet/S = W
		S.pitch_at(user, get_turf(src))
		return
	if (!within_reach(user, src))
		return
	if (is_tool(W, TOOL_KNIFE) || is_tool(W, TOOL_WIRECUTTER) || is_tool(W, TOOL_HATCHET) || istype(W, /obj/item/weapon/material/machete))
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		user.do_attack_animation(src)
		playsound(get_turf(src), 'sound/weapons/slice.ogg', 55, TRUE)
		user.visible_message(SPAN_WARNING("[user] cuts \the [src]!"), SPAN_NOTICE("You cut \the [src]."))
		sever_line(TRUE, FALSE, "With its guy rope cut, the staked canopy collapses!")
		return
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.do_attack_animation(src)
	health -= max(5, W.force)
	if (health <= 0)
		visible_message(SPAN_DANGER("\The [src] parts!"))
		sever_line(FALSE, FALSE, "With its guy rope snapped, the staked canopy collapses!")

/obj/structure/canopy_rope/ex_act(severity)
	sever_line(FALSE, TRUE, "The blast tears down the staked canopy!")

// ---- Rigging helpers: stringing, merging, vehicle hits and collapse ----

/// Ranged and adjacent hook for rope or crude twine clicked on a driven canopy pole or stake.
/proc/canopy_rope_afterattack(obj/item/stack/cord, atom/target, mob/user, proximity_flag)
	if (!istype(cord) || !ismob(user))
		return FALSE
	var/obj/structure/canopy_anchor/A = istype(target, /obj/structure/canopy_anchor) ? target : null
	if (!A && isturf(target))
		A = storey_locate_at(/obj/structure/canopy_anchor, target, 0)
	if (!A || QDELETED(A))
		return FALSE
	// Adjacent clicks already ran through A.attackby(); handle ranged clicks here.
	if (proximity_flag && target == A)
		return FALSE
	if (user.z != A.z || get_dist(user, A) > CANOPY_ROPE_MAX_SPAN + 1)
		return FALSE
	return canopy_rope_use_on_anchor(A, cord, user)

/obj/item/stack/crude_twine/afterattack(atom/target, mob/user, proximity_flag, params)
	if (canopy_rope_afterattack(src, target, user, proximity_flag))
		return TRUE
	return ..()

/// Handles user clicking anchor A with rope or twine stack cord to start or finish a guy line.
/proc/canopy_rope_use_on_anchor(obj/structure/canopy_anchor/A, obj/item/stack/cord, mob/user)
	if (QDELETED(A) || QDELETED(cord) || !ishuman(user) || user.incapacitated())
		return FALSE
	var/mob/living/human/H = user
	var/turf/TA = get_turf(A)
	if (!TA || storey_of_own(H) != 0)
		return FALSE
	var/here_key = "[TA.x],[TA.y],[TA.z]"
	if (!H.canopy_rope_tie_key)
		if (get_dist(H, TA) > 1)
			to_chat(H, SPAN_WARNING("Stand beside the first pole or stake to tie the line on."))
			return TRUE
		H.canopy_rope_tie_key = here_key
		to_chat(H, SPAN_NOTICE("You loop \the [cord] round \the [A]. Click another driven stake or pole up to [CANOPY_ROPE_MAX_SPAN] tiles away in line to string it taut."))
		return TRUE
	if (H.canopy_rope_tie_key == here_key)
		H.canopy_rope_tie_key = null
		to_chat(H, SPAN_NOTICE("You unloop \the [cord] from \the [A]."))
		return TRUE
	var/list/parts = splittext(H.canopy_rope_tie_key, ",")
	H.canopy_rope_tie_key = null
	if (parts.len != 3)
		return TRUE
	var/turf/T1 = locate(text2num(parts[1]), text2num(parts[2]), text2num(parts[3]))
	var/obj/structure/canopy_anchor/first = T1 ? storey_locate_at(/obj/structure/canopy_anchor, T1, 0) : null
	if (!first || QDELETED(first))
		to_chat(H, SPAN_WARNING("The first stake or pole is no longer there."))
		return TRUE
	canopy_string_rope(first, A, cord, H)
	return TRUE

/// Returns a refusal reason when anchor A and anchor B cannot be joined by a guy rope, or null when valid.
/proc/canopy_rope_span_refusal(obj/structure/canopy_anchor/A, obj/structure/canopy_anchor/B)
	if (!istype(A) || !istype(B) || A == B || QDELETED(A) || QDELETED(B))
		return "Pick two different driven stakes or poles."
	var/turf/T1 = get_turf(A)
	var/turf/T2 = get_turf(B)
	if (!T1 || !T2 || T1.z != T2.z)
		return "Both ends must stand on the same ground."
	var/dx = T2.x - T1.x
	var/dy = T2.y - T1.y
	var/ax = abs(dx)
	var/ay = abs(dy)
	var/span = max(ax, ay)
	if (span < 1 || span > CANOPY_ROPE_MAX_SPAN)
		return "A guy rope reaches at most [CANOPY_ROPE_MAX_SPAN] tiles between stakes and poles."
	if (ax != 0 && ay != 0 && ax != ay)
		return "Line the stakes and poles up straight (north-south, east-west or diagonally) so the rope pulls taut."
	for (var/obj/structure/canopy_rope/existing in range(CANOPY_ROPE_MAX_SPAN, T1))
		if (QDELETED(existing))
			continue
		if ((existing.end1_x == T1.x && existing.end1_y == T1.y && existing.end2_x == T2.x && existing.end2_y == T2.y) || (existing.end1_x == T2.x && existing.end1_y == T2.y && existing.end2_x == T1.x && existing.end2_y == T1.y))
			return "Those two are already joined by a guy rope."
	var/sx = dx > 0 ? 1 : (dx < 0 ? -1 : 0)
	var/sy = dy > 0 ? 1 : (dy < 0 ? -1 : 0)
	for (var/step_i = 1, step_i < span, step_i++)
		var/turf/mid = locate(T1.x + sx * step_i, T1.y + sy * step_i, T1.z)
		if (!mid || mid.density || building_open_turf(mid))
			return "Something solid blocks the line between \the [A] and \the [B]."
		for (var/obj/covers/C in mid) // any storey: ground walls sit on storey 0
			if (!QDELETED(C) && C.wall)
				return "A wall blocks the line between \the [A] and \the [B]."
	return null

/// Merges every stake, pole, guy rope and staked canopy of old_rig near centre onto new_rig.
/proc/canopy_merge_rig_id(turf/centre, old_rig, new_rig)
	if (!centre || !old_rig || !new_rig || old_rig == new_rig)
		return
	for (var/obj/structure/canopy_anchor/A in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (!QDELETED(A) && A.rig_id == old_rig)
			A.rig_id = new_rig
	for (var/obj/structure/canopy_rope/R in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (!QDELETED(R) && R.rig_id == old_rig)
			R.rig_id = new_rig
	for (var/obj/structure/canopy/staked/C in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (!QDELETED(C) && C.rig_id == old_rig)
			C.rig_id = new_rig

/// Returns the guy-rope icon kind for a line running along step vector (sx, sy); end_towards names a 1-tile guy stub.
/proc/canopy_rope_kind_for(sx, sy, end_only = FALSE)
	if (end_only)
		if (sx == 0 && sy > 0)
			return "end_n"
		if (sx == 0 && sy < 0)
			return "end_s"
		if (sx > 0 && sy == 0)
			return "end_e"
		if (sx < 0 && sy == 0)
			return "end_w"
		if (sx > 0 && sy > 0)
			return "end_ne"
		if (sx < 0 && sy > 0)
			return "end_nw"
		if (sx > 0 && sy < 0)
			return "end_se"
		return "end_sw"
	if (sx == 0)
		return "ns"
	if (sy == 0)
		return "ew"
	return (sx * sy > 0) ? "nesw" : "nwse"

/// Strings a non-dense connecting guy rope between anchors A and B, consuming 1 unit from cord when provided. Returns the rig_id or null.
/proc/canopy_string_rope(obj/structure/canopy_anchor/A, obj/structure/canopy_anchor/B, obj/item/stack/cord = null, mob/user = null)
	var/why = canopy_rope_span_refusal(A, B)
	if (why)
		if (user)
			to_chat(user, SPAN_WARNING(why))
		return null
	if (cord)
		if (QDELETED(cord) || cord.amount < 1)
			if (user)
				to_chat(user, SPAN_WARNING("You need at least one length of rope or twine."))
			return null
		if (user)
			var/datum/save_epoch = persistence_admission_identity
			var/turf/work_at = get_turf(user)
			user.visible_message(SPAN_NOTICE("[user] starts stringing a guy rope between \the [A] and \the [B]."), SPAN_NOTICE("You pull a guy rope taut between \the [A] and \the [B]."))
			if (!do_after(user, 15, work_at) || QDELETED(A) || QDELETED(B) || QDELETED(cord) || !canopy_actor_ready(user, work_at, save_epoch))
				return null
			why = canopy_rope_span_refusal(A, B)
			if (why)
				to_chat(user, SPAN_WARNING(why))
				return null
		if (!cord.use(1))
			return null
	var/turf/T1 = get_turf(A)
	var/turf/T2 = get_turf(B)
	var/rig = A.rig_id || B.rig_id || canopy_new_id("rig")
	if (A.rig_id && B.rig_id && A.rig_id != B.rig_id)
		canopy_merge_rig_id(T1, B.rig_id, rig)
	A.rig_id = rig
	B.rig_id = rig

	var/line = canopy_new_id("line")
	var/dx = T2.x - T1.x
	var/dy = T2.y - T1.y
	var/span = max(abs(dx), abs(dy))
	var/sx = dx > 0 ? 1 : (dx < 0 ? -1 : 0)
	var/sy = dy > 0 ? 1 : (dy < 0 ? -1 : 0)
	var/refund_type = istype(cord, /obj/item/stack/crude_twine) ? /obj/item/stack/crude_twine : /obj/item/stack/material/rope

	if (span == 1)
		// Adjacent pole and stake: place the guy-rope segment on the stake end (or B)
		// reaching back toward the other end so the rope itself can be examined, cut or hit.
		var/turf/stub_turf = istype(B, /obj/structure/canopy_stake) ? T2 : (istype(A, /obj/structure/canopy_stake) ? T1 : T2)
		var/towards_x = (stub_turf == T2) ? -sx : sx
		var/towards_y = (stub_turf == T2) ? -sy : sy
		var/obj/structure/canopy_rope/R = new(stub_turf)
		R.rig_id = rig
		R.line_id = line
		R.end1_x = T1.x
		R.end1_y = T1.y
		R.end2_x = T2.x
		R.end2_y = T2.y
		R.rope_kind = canopy_rope_kind_for(towards_x, towards_y, TRUE)
		R.refund_path = refund_type
		R.drops_refund = TRUE
		R.update_icon()
	else
		var/kind = canopy_rope_kind_for(sx, sy, FALSE)
		for (var/step_i = 1, step_i < span, step_i++)
			var/turf/mid = locate(T1.x + sx * step_i, T1.y + sy * step_i, T1.z)
			var/obj/structure/canopy_rope/R = new(mid)
			R.rig_id = rig
			R.line_id = line
			R.end1_x = T1.x
			R.end1_y = T1.y
			R.end2_x = T2.x
			R.end2_y = T2.y
			R.rope_kind = kind
			R.refund_path = refund_type
			R.drops_refund = (step_i == 1)
			R.update_icon()

	A.update_icon()
	B.update_icon()
	return rig

/// Removes every segment belonging to guy line target_line near centre, refunding once when drop_rope is TRUE.
/proc/canopy_remove_line_segments(turf/centre, target_line, drop_rope = TRUE)
	if (!centre || !target_line)
		return
	var/refunded = FALSE
	for (var/obj/structure/canopy_rope/R in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (QDELETED(R) || R.line_id != target_line)
			continue
		R.collapsing = TRUE
		if (drop_rope && !refunded && R.drops_refund && R.refund_path && isturf(R.loc) && !persistence_save_in_progress)
			new R.refund_path(R.loc, 1)
			refunded = TRUE
		qdel(R)

/// Severs every guy line tied to anchor_turf within target_rig.
/proc/canopy_sever_lines_at(turf/anchor_turf, target_rig, drop_rope = TRUE)
	if (!anchor_turf || !target_rig)
		return
	var/list/lines = list()
	for (var/obj/structure/canopy_rope/R in range(CANOPY_ROPE_MAX_SPAN + 1, anchor_turf))
		if (QDELETED(R) || R.rig_id != target_rig || !R.line_id)
			continue
		if ((R.end1_x == anchor_turf.x && R.end1_y == anchor_turf.y) || (R.end2_x == anchor_turf.x && R.end2_y == anchor_turf.y))
			lines[R.line_id] = TRUE
	for (var/lid in lines)
		canopy_remove_line_segments(anchor_turf, lid, drop_rope)
	canopy_refresh_anchor_icons(anchor_turf, target_rig)

/// Updates tied/untied sprites on anchors belonging to target_rig near centre.
/proc/canopy_refresh_anchor_icons(turf/centre, target_rig)
	if (!centre || !target_rig)
		return
	for (var/obj/structure/canopy_anchor/A in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (!QDELETED(A) && A.rig_id == target_rig)
			A.update_icon()

/// Returns a supported rig_id that can hold a staked canopy on turf T, or null when no taut rig is in reach.
/proc/canopy_staked_rig_at(turf/T, want_rig = null)
	if (!istype(T))
		return null
	// A staked canopy tile sits within 1 tile of a rope-tied pole or stake, or
	// directly over a taut connecting rope whose two endpoints are still standing.
	for (var/obj/structure/canopy_anchor/A in range(1, T))
		if (QDELETED(A) || !A.rig_id || (want_rig && A.rig_id != want_rig))
			continue
		if (canopy_anchor_line_intact(A))
			return A.rig_id
	for (var/obj/structure/canopy_rope/R in range(1, T))
		if (QDELETED(R) || !R.rig_id || (want_rig && R.rig_id != want_rig))
			continue
		if (canopy_rope_ends_intact(R))
			return R.rig_id
	return null

/// Returns TRUE when both driven endpoints of guy rope R are still standing in the ground.
/proc/canopy_rope_ends_intact(obj/structure/canopy_rope/R)
	if (!R || QDELETED(R) || !isturf(R.loc) || !R.rig_id)
		return FALSE
	var/turf/T1 = locate(R.end1_x, R.end1_y, R.z)
	var/turf/T2 = locate(R.end2_x, R.end2_y, R.z)
	var/obj/structure/canopy_anchor/A1 = T1 ? storey_locate_at(/obj/structure/canopy_anchor, T1, 0) : null
	var/obj/structure/canopy_anchor/A2 = T2 ? storey_locate_at(/obj/structure/canopy_anchor, T2, 0) : null
	return A1 && !QDELETED(A1) && !A1.collapsing && A2 && !QDELETED(A2) && !A2.collapsing

/// Returns TRUE when anchor A is tied into at least one intact guy rope with another standing anchor.
/proc/canopy_anchor_line_intact(obj/structure/canopy_anchor/A)
	var/turf/TA = get_turf(A)
	if (!A || QDELETED(A) || A.collapsing || !TA || !A.rig_id)
		return FALSE
	for (var/obj/structure/canopy_rope/R in range(CANOPY_ROPE_MAX_SPAN, TA))
		if (QDELETED(R) || R.collapsing || R.rig_id != A.rig_id)
			continue
		if (((R.end1_x == TA.x && R.end1_y == TA.y) || (R.end2_x == TA.x && R.end2_y == TA.y)) && canopy_rope_ends_intact(R))
			return TRUE
	return FALSE

/// Collapses every staked canopy belonging to target_rig near centre.
/proc/canopy_collapse_rig(turf/centre, target_rig, reason_msg = null)
	if (!centre || !target_rig)
		return 0
	. = 0
	for (var/obj/structure/canopy/staked/C in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (!QDELETED(C) && C.rig_id == target_rig)
			C.collapse(reason_msg || "\The [C] loses tension and collapses!")
			.++

/// Re-checks every staked canopy in target_rig near centre and collapses any that lost its taut support.
/proc/canopy_recheck_rig(turf/centre, target_rig, reason_msg = null)
	if (!centre || !target_rig)
		return 0
	. = 0
	for (var/obj/structure/canopy/staked/C in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (!QDELETED(C) && C.rig_id == target_rig && !C.support_ok())
			C.collapse(reason_msg || "\The [C] sags off its lines and collapses!")
			.++

/// Returns TRUE when at least one pitched staked canopy belongs to target_rig near centre.
/proc/canopy_rig_has_canopy(turf/centre, target_rig)
	if (!centre || !target_rig)
		return FALSE
	for (var/obj/structure/canopy/staked/C in range(CANOPY_RIG_SCAN_RANGE, centre))
		if (!QDELETED(C) && C.rig_id == target_rig)
			return TRUE
	return FALSE

/// Handles a vehicle running into driven pole/stake or guy rope part: knocks the part out and collapses the connected canopy.
/proc/canopy_rig_vehicle_hit(obj/structure/part, atom/movable/vehicle)
	if (!part || QDELETED(part))
		return
	var/turf/site = get_turf(part)
	if (!site)
		return
	var/vname = (vehicle && !QDELETED(vehicle)) ? "\The [vehicle]" : "A vehicle"
	playsound(site, 'sound/effects/wood_cutting.ogg', 75, TRUE)
	if (istype(part, /obj/structure/canopy_anchor))
		var/obj/structure/canopy_anchor/A = part
		if (A.collapsing)
			return
		var/had_canopy = canopy_rig_has_canopy(site, A.rig_id)
		part.visible_message(SPAN_DANGER(had_canopy ? "[vname] runs over \the [A], yanking the lines and collapsing the canopy!" : "[vname] runs over \the [A] and knocks it flat!"))
		A.uproot(TRUE, TRUE, "[vname] tears down the canopy rigging!")
		return
	if (istype(part, /obj/structure/canopy_rope))
		var/obj/structure/canopy_rope/R = part
		if (R.collapsing)
			return
		var/had_canopy = canopy_rig_has_canopy(site, R.rig_id)
		part.visible_message(SPAN_DANGER(had_canopy ? "[vname] snags \the [R] and brings the canopy crashing down!" : "[vname] snags \the [R] and tears it loose!"))
		R.sever_line(TRUE, TRUE, "[vname] snags the guy rope and collapses the canopy!")

// ---- Staked canopy structures & pitchable tarp sheets ----

/obj/structure/canopy/staked
	name = "staked cloth canopy"
	desc = "A cloth tarp stretched taut over ground poles, stakes and guy ropes. People walk freely past its poles and lines, while a vehicle hitting any of them brings it down."
	icon_state = ""
	cover_style = "tarp_cloth"
	frame_style = null
	kit_type = /obj/item/canopy_sheet/cloth
	material_name = "cloth"
	join_group = "staked_cloth"
	mouse_opacity = 0
	var/rig_id = null

/obj/structure/canopy/staked/craft_left_behind()
	return TRUE

/obj/structure/canopy/staked/support_ok()
	if (!isturf(loc) || storey_of_own(src) != 0)
		return FALSE
	return !!canopy_staked_rig_at(loc, rig_id)

/obj/structure/canopy/staked/tilt_faces()
	var/mask = neighbor_mask()
	return list(list("[cover_style]_[mask]", "lid", 0, 0, 20))

/obj/structure/canopy/staked/cloth
	name = "staked cloth canopy"
	cover_style = "tarp_cloth"
	kit_type = /obj/item/canopy_sheet/cloth
	material_name = "cloth"
	join_group = "staked_cloth"

/obj/structure/canopy/staked/tarred
	name = "staked tarred canopy"
	desc = "A tarred canvas tarp pitched over driven stakes, poles and guy ropes. It blocks the rain without adding a storey, and collapses if a vehicle hits its rigging or someone falls onto it."
	cover_style = "tarp_tarred"
	kit_type = /obj/item/canopy_sheet/tarred
	material_name = "canvas"
	join_group = "staked_tarred"
	health = 85

/obj/structure/canopy/staked/hide
	name = "staked hide canopy"
	desc = "Stitched leather hides pitched over driven poles, stakes and guy lines to keep the rain off."
	cover_style = "tarp_hide"
	kit_type = /obj/item/canopy_sheet/hide
	material_name = "leather"
	join_group = "staked_hide"
	health = 70

/obj/structure/canopy/staked/nylon
	name = "staked nylon canopy"
	desc = "A ripstop nylon tarp pitched over driven poles, stakes and guy ropes. It blocks rain without adding a storey."
	cover_style = "tarp_nylon"
	kit_type = /obj/item/canopy_sheet/nylon
	material_name = "cloth"
	join_group = "staked_nylon"
	flammable = FALSE
	health = 90

/obj/item/canopy_sheet
	name = "cloth canopy sheet"
	desc = "A hemmed tarp sheet with corner grommets. Drive canopy poles or stakes into the ground, tie rope between them, then pitch this sheet over the rig."
	icon = 'icons/obj/canopies.dmi'
	icon_state = "sheet_cloth"
	w_class = ITEM_SIZE_NORMAL
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	flammable = TRUE
	var/canopy_type = /obj/structure/canopy/staked/cloth

/// Returns a refusal reason when user cannot pitch this staked canopy sheet on site, or null when allowed.
/obj/item/canopy_sheet/proc/pitch_refusal(mob/user, turf/site)
	if (!ismob(user) || !isturf(site) || user.z != site.z || get_dist(user, site) > 1)
		return "Stand on or beside the rigged ground where you want to pitch \the [src]."
	if (storey_of_own(user) != 0)
		return "Pitch \the [src] on the ground over driven stakes and poles."
	var/tile_err = canopy_tile_refusal(site, 0)
	if (tile_err)
		return tile_err
	if (!canopy_framed_surface_ok(site, 0))
		return "There is no solid ground there to pitch \the [src] over."
	if (!canopy_staked_rig_at(site))
		return "Drive canopy poles or stakes nearby and string rope taut between them before pitching \the [src]."
	return null

/// Pitches this staked canopy sheet on site for user. Returns TRUE when handled.
/obj/item/canopy_sheet/proc/pitch_at(mob/user, turf/site)
	var/datum/save_epoch = persistence_admission_identity
	if (!canopy_actor_ready(user, site, save_epoch))
		return TRUE
	var/why = pitch_refusal(user, site)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts tying \the [src] onto the canopy lines."), SPAN_NOTICE("You start tying \the [src] onto the canopy lines."))
	if (!do_after(user, CANOPY_PITCH_TIME, site) || QDELETED(src) || (loc != user && loc != get_turf(user)) || !canopy_actor_ready(user, site, save_epoch))
		return TRUE
	why = pitch_refusal(user, site)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return TRUE
	var/rig = canopy_staked_rig_at(site)
	if (!rig)
		return TRUE
	var/obj/structure/canopy/staked/C = new canopy_type(site)
	C.rig_id = rig
	C.update_icon()
	C.refresh_neighbors()
	playsound(site, 'sound/effects/wood_cutting.ogg', 45, TRUE)
	user.visible_message(SPAN_NOTICE("[user] pitches \the [C] over the lines."), SPAN_NOTICE("You pitch \the [C] taut over the lines."))
	qdel(src)
	return TRUE

/obj/item/canopy_sheet/attack_self(mob/user)
	var/turf/site = get_turf(user)
	if (!site)
		return
	if (canopy_at_storey(site, 0))
		var/turf/ahead = get_step(site, user.dir)
		if (ahead)
			site = ahead
	pitch_at(user, site)

/obj/item/canopy_sheet/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag || istype(target, /obj/item/weapon/storage))
		return ..()
	var/turf/site = get_turf(target)
	if (site && !istype(target, /obj/structure/canopy))
		pitch_at(user, site)
		return TRUE
	return ..()

/obj/item/canopy_sheet/cloth
	name = "cloth canopy sheet"
	icon_state = "sheet_cloth"
	canopy_type = /obj/structure/canopy/staked/cloth

/obj/item/canopy_sheet/tarred
	name = "tarred canopy sheet"
	desc = "A tarred canvas tarp sheet with corner grommets for pitching over driven canopy poles, stakes and guy ropes."
	icon_state = "sheet_tarred"
	canopy_type = /obj/structure/canopy/staked/tarred

/obj/item/canopy_sheet/hide
	name = "hide canopy sheet"
	desc = "Stitched hides with leather loops for pitching over driven canopy poles, stakes and guy ropes."
	icon_state = "sheet_hide"
	canopy_type = /obj/structure/canopy/staked/hide

/obj/item/canopy_sheet/nylon
	name = "nylon tarp"
	desc = "A lightweight ripstop tarp with metal grommets for pitching over driven canopy poles, stakes and guy ropes."
	icon_state = "sheet_nylon"
	canopy_type = /obj/structure/canopy/staked/nylon
	flammable = FALSE

#undef CANOPY_ROPE_MAX_SPAN
#undef CANOPY_RIG_SCAN_RANGE
#undef CANOPY_PITCH_TIME
#undef CANOPY_DRIVE_TIME
#undef CANOPY_DRIVE_HAMMER_TIME
#undef CANOPY_PULL_TIME
