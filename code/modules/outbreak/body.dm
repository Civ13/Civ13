// What is left of one of the dead: a body on the ground with its clothes and
// whatever was in its pockets. It is written down with the ground.

/// Game days until a body is bones.
#define BODY_BONES_DAYS 30

/obj/structure/outbreak_body
	name = "body"
	desc = "A dead body. Its pockets may hold something."
	icon = 'icons/mob/zombie1.dmi'
	icon_state = ""
	density = FALSE
	anchored = FALSE
	layer = MOB_LAYER - 0.2
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = TRUE
	health = 60
	/// Which of the three builds it has, its hair and skin, the parts it has and its clothes, as text: a record keeps them.
	var/build = 1
	var/face = ""
	var/limbs_left = ""
	var/outfit = ""
	/// ground_minute() it fell.
	var/fell = 0
	var/searched = FALSE
	/// TRUE with fuel poured over it.
	var/doused = FALSE

/// Takes over the looks and belongings of Z, which has just died.
/obj/structure/outbreak_body/proc/take_from(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	name = Z.once ? "body of [Z.name]" : "body"
	build = Z.build
	face = Z.face
	limbs_left = jointext(Z.bodyparts, ";")
	outfit = jointext(Z.outfit, ";")
	fell = ground_minute()
	for (var/obj/item/I in Z)
		I.forceMove(src)
	if (Z.once)
		searched = TRUE // it holds what they carried and nothing else
	dir = Z.dir
	draw()
	if (Z.pose == WALKER_STANDING && Z.body_motion_watched())
		transform = null
		body_motion_topple(src, matrix(), turn(matrix(), 90), 1)

/obj/structure/outbreak_body/after_load()
	. = ..()
	draw()

/// Draws the body from what it keeps of its looks.
/obj/structure/outbreak_body/proc/draw()
	icon = outbreak_body_icon(build)
	overlays.Cut()
	// It goes on rotting where it lies, faster than those who walk, down to the bones.
	var/lain = (ground_minute() - fell) / GROUND_DAY_MINUTES
	var/rot = min(1, (outbreak()?.rot() || 0) + lain / BODY_BONES_DAYS)
	if (lain >= BODY_BONES_DAYS)
		overlays += image('icons/mob/human.dmi', "skeleman")
	else
		overlays += outbreak_skin(build, splittext(limbs_left, ";"), face, rot)
		overlays += outbreak_head(face, rot)
	overlays += outbreak_worn(splittext(outfit, ";"), outbreak_dirt_colour(rot))
	transform = turn(matrix(), 90)

/obj/structure/outbreak_body/attack_hand(mob/living/human/user)
	if (!istype(user) || user.a_intent == I_GRAB)
		return ..()
	if (!Adjacent(user))
		return
	user.visible_message(SPAN_NOTICE("[user] goes through the pockets of [src]."), SPAN_NOTICE("You go through the pockets of [src]."))
	if (!do_after(user, 25, src) || QDELETED(src))
		return
	if (!searched)
		searched = TRUE
		fill_pockets()
	var/found = 0
	for (var/obj/item/I in src)
		I.forceMove(loc)
		if (storey_of(src))
			storey_put_new(I, storey_of(src))
		take_off(I.type)
		found++
	var/cloth = length(cloth_left()) // torn_clothes.dm
	if (found)
		if (cloth)
			to_chat(user, SPAN_NOTICE("The clothes left on it are only good for cloth. Click it again to tear them up."))
	else if (cloth && user.survivor)
		tear_clothes(user)
	else
		to_chat(user, SPAN_NOTICE("There is nothing left on it."))

/// Decides what it had on it, the first time somebody looks.
/obj/structure/outbreak_body/proc/fill_pockets()
	var/list/worn = splittext(outfit, ";")
	for (var/type in worn)
		var/path = text2path(type)
		// Most of what they wear is past use.
		if (path && prob(ispath(path, /obj/item/weapon/storage) ? 100 : 25))
			new path(src)
	if (prob(35))
		outbreak_roll_loot(src, ("[/obj/item/clothing/under/police]" in worn) ? "police" : "household")
	if (prob(12))
		var/datum/ground_source/outbreak/county = streamed_ground?.source
		if (istype(county))
			county.key_near(streamed_ground.world_x(src), streamed_ground.world_y(src), src)

/// Gives the looks of someone who died here before the world began, the same each time this ground is made.
/obj/structure/outbreak_body/proc/from_before(datum/ground_source/outbreak/county)
	var/wx = streamed_ground ? streamed_ground.world_x(src) : x
	var/wy = streamed_ground ? streamed_ground.world_y(src) : y
	var/roll = ground_hash(county.seed, wx, wy, 93)
	fell = (outbreak()?.began_at || ground_minute()) - 3 * GROUND_DAY_MINUTES
	var/datum/outbreak_look/L = outbreak_look(roll)
	build = L.build
	face = L.face
	outfit = jointext(county.outfit_at(wx, wy, roll), ";")
	limbs_left = jointext(outbreak_body_parts() - L.lacks, ";")
	draw()

/obj/structure/outbreak_body/attackby(obj/item/W, mob/living/human/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && !doused)
		for (var/fuel in list("gasoline", "ethanol", "diesel"))
			if (W.reagents?.has_reagent(fuel, 5))
				W.reagents.remove_reagent(fuel, 5)
				doused = TRUE
				user.visible_message(SPAN_NOTICE("[user] pours fuel over [src]."), SPAN_NOTICE("You pour fuel over [src]."))
				return
	if (isflamesource(W))
		if (!doused)
			to_chat(user, SPAN_WARNING("It won't catch. Pour some fuel over it first."))
			return
		user.visible_message(SPAN_WARNING("[user] sets [src] alight."), SPAN_NOTICE("You set [src] alight."))
		burn_away()
		return
	return ..()

/// Burns the body to ash, with what it had on it, and whatever bodies lie against it.
/obj/structure/outbreak_body/proc/burn_away()
	doused = FALSE
	set_light(3, 1, "#ff9a3c")
	playsound(src, 'sound/effects/fire_loop.ogg', 40, TRUE)
	QDEL_IN(src, 30 SECONDS)
	for (var/obj/structure/outbreak_body/B in range(1, src))
		if (B.doused)
			B.burn_away()

#undef BODY_BONES_DAYS
