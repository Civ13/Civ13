#define DRYING_TIME 5 * 60*10						//for TRUE unit of depth in puddle (amount var)


/obj/effect/decal/cleanable/blood
	name = "blood"
	var/dryname = "dried blood"
	desc = "It's thick and gooey. Perhaps it's the chef's cooking?"
	var/drydesc = "It's dry and crusty. Someone is not doing their job."
	gender = PLURAL
	density = FALSE
	anchored = TRUE
	layer = 2
	icon = 'icons/effects/blood.dmi'
	icon_state = "mfloor1"
	random_icon_states = list("mfloor1", "mfloor2", "mfloor3", "mfloor4", "mfloor5", "mfloor6", "mfloor7")
	var/base_icon = 'icons/effects/blood.dmi'
	var/list/viruses = list()
	blood_DNA = list()
	var/basecolor="#A10808" // Color when wet.
	var/amount = 5
	var/drytime
	decay_timer = 216000

/obj/effect/decal/cleanable/blood/reveal_blood()
	if (!fluorescent)
		fluorescent = TRUE
	basecolor = COLOR_LUMINOL
	update_icon()

/obj/effect/decal/cleanable/blood/clean_blood()
	fluorescent = FALSE
	if (invisibility != 100)
		invisibility = 100
		amount = 0
		object_wake_cancel(src)
	..(ignore=1)

/obj/effect/decal/cleanable/blood/Destroy()
	object_wake_cancel(src)
	global.blood -= src
	return ..()

/obj/effect/decal/cleanable/blood/New()
	..()
	update_icon()
	if (istype(src, /obj/effect/decal/cleanable/blood/gibs))
		return
	if (type == /obj/effect/decal/cleanable/blood)
		if (loc && isturf(loc))
			for (var/obj/effect/decal/cleanable/blood/B in loc)
				if (B != src)
					if (B.blood_DNA)
						blood_DNA |= B.blood_DNA.Copy()
					qdel(B)
	drytime = world.time + DRYING_TIME * (amount+1)
	object_wake_at(src, drytime + 1) // dries then (object_wake.dm)
	global.blood += src

// drytime is a world.time stamp; keep the fresh one New() sets on load.
/obj/effect/decal/cleanable/blood/persistence_runtime_var(key)
	if (key == "drytime")
		return TRUE
	return ..()

/obj/effect/decal/cleanable/blood/after_load()
	..()
	if (!amount)
		object_wake_cancel(src)

/obj/effect/decal/cleanable/blood/deadline_wake()
	if (!amount || QDELETED(src))
		return
	if (world.time > drytime)
		dry() // oil never dries and simply stops waking
	else
		object_wake_at(src, drytime + 1)

/obj/effect/decal/cleanable/blood/update_icon()
	if (basecolor == "rainbow") basecolor = get_random_colour(1)
	color = basecolor

/obj/effect/decal/cleanable/blood/Crossed(mob/living/human/perp)
	if (!storey_crossed_here(src, perp)) // only what passes on this storey (storey_world_queries.dm)
		return
	if (!istype(perp))
		return
	if (amount < 1)
		return

	var/obj/item/organ/external/l_foot = perp.get_organ("l_foot")
	var/obj/item/organ/external/r_foot = perp.get_organ("r_foot")
	var/hasfeet = TRUE
	if ((!l_foot || l_foot.is_stump()) && (!r_foot || r_foot.is_stump()))
		hasfeet = FALSE
	if (perp.shoes && !perp.buckled)//Adding blood to shoes
		var/obj/item/clothing/shoes/S = perp.shoes
		if (istype(S))
			S.blood_color = basecolor
			S.track_blood = max(amount,S.track_blood)
			if (!S.blood_overlay)
				S.generate_blood_overlay()
			if (!S.blood_DNA)
				S.blood_DNA = list()
				S.blood_overlay.color = basecolor
				S.overlays += S.blood_overlay
			if (S.blood_overlay && S.blood_overlay.color != basecolor)
				S.blood_overlay.color = basecolor
				S.overlays.Cut()
				S.overlays += S.blood_overlay

	else if (hasfeet)//Or feet
		perp.feet_blood_color = basecolor
		perp.track_blood = max(amount,perp.track_blood)
		if (!perp.feet_blood_DNA)
			perp.feet_blood_DNA = list()
	else if (perp.buckled && istype(perp.buckled, /obj/structure/bed/chair/wheelchair))
		var/obj/structure/bed/chair/wheelchair/W = perp.buckled
		W.bloodiness = 4

	perp.update_inv_shoes(1)
	amount--

/// Dries the blood, changing its name, description and color.
/obj/effect/decal/cleanable/blood/proc/dry()
	name = dryname
	desc = drydesc
	color = adjust_brightness(color, -50)
	amount = FALSE
	object_wake_cancel(src)

/obj/effect/decal/cleanable/blood/attack_hand(mob/living/human/user)
	..()
	if (amount && istype(user))
		add_fingerprint(user)
		if (user.gloves)
			return
		var/taken = rand(1,amount)
		amount -= taken
		to_chat(user, SPAN_NOTICE("You get some of \the [src] on your hands."))
		if (!user.blood_DNA)
			user.blood_DNA = list()
		user.bloody_hands += taken
		user.hand_blood_color = basecolor
		user.update_inv_gloves(1)

/obj/effect/decal/cleanable/blood/splatter
		random_icon_states = list("mgibbl1", "mgibbl2", "mgibbl3", "mgibbl4", "mgibbl5")
		amount = 2

/obj/effect/decal/cleanable/blood/drip
	name = "drips of blood"
	desc = "It's red."
	gender = PLURAL
	icon = 'icons/effects/drip.dmi'
	icon_state = "1"
	random_icon_states = list("1","2","3","4","5")
	amount = FALSE
	var/list/drips = list()

/obj/effect/decal/cleanable/blood/drip/New()
	..()
	drips |= icon_state

/obj/effect/decal/cleanable/blood/writing
	icon_state = "tracks"
	desc = "It looks like a writing in blood."
	gender = NEUTER
	random_icon_states = list("writing1","writing2","writing3","writing4","writing5")
	amount = FALSE
	var/message

/obj/effect/decal/cleanable/blood/writing/New()
	..()
	if (random_icon_states.len)
		for (var/obj/effect/decal/cleanable/blood/writing/W in loc)
			random_icon_states.Remove(W.icon_state)
		icon_state = pick(random_icon_states)
	else
		icon_state = "writing1"

/obj/effect/decal/cleanable/blood/writing/examine(mob/user)
	..(user)
	to_chat(user, "It reads: <font color='[basecolor]'>\"[message]\"</font>")

/obj/effect/decal/cleanable/blood/gibs
	name = "gibs"
	desc = "They look bloody and gruesome."
	gender = PLURAL
	density = FALSE
	anchored = TRUE
	layer = 2
	icon = 'icons/effects/blood.dmi'
	icon_state = "gib1"
	random_icon_states = list("gib1", "gib2", "gib3", "gib5", "gib6")
	var/fleshcolor = "#FFFFFF"

/obj/effect/decal/cleanable/blood/gibs/update_icon()

	var/image/giblets = new(base_icon, "[icon_state]_flesh", dir)
	if (!fleshcolor || fleshcolor == "rainbow")
		fleshcolor = get_random_colour(1)
	giblets.color = fleshcolor

	var/icon/blood = new(base_icon,"[icon_state]",dir)
	if (basecolor == "rainbow") basecolor = get_random_colour(1)
	blood.Blend(basecolor,ICON_MULTIPLY)

	icon = blood
	overlays.Cut()
	overlays += giblets

	// hack
	global.blood |= src

/obj/effect/decal/cleanable/blood/gibs/up
	random_icon_states = list("gib1", "gib2", "gib3", "gib5", "gib6","gibup1","gibup1","gibup1")

/obj/effect/decal/cleanable/blood/gibs/down
	random_icon_states = list("gib1", "gib2", "gib3", "gib5", "gib6","gibdown1","gibdown1","gibdown1")

/obj/effect/decal/cleanable/blood/gibs/body
	random_icon_states = list("gibhead", "gibtorso")

/obj/effect/decal/cleanable/blood/gibs/limb
	random_icon_states = list("gibleg", "gibarm")

/obj/effect/decal/cleanable/blood/gibs/core
	random_icon_states = list("gibmid1", "gibmid2", "gibmid3")


/// Sends gibs along one of the given directions, leaving blood splatters.
/obj/effect/decal/cleanable/blood/gibs/proc/streak(var/list/directions)
		spawn (0)
				var/direction = pick(directions)
				for (var/i = FALSE, i < pick(1, 200; 2, 150; 3, 50; 4), i++)
						sleep(3)
						if (i > 0)
								var/obj/effect/decal/cleanable/blood/b = PoolOrNew(/obj/effect/decal/cleanable/blood/splatter, loc)
								b.basecolor = basecolor
								b.update_icon()

						if (step_to(src, get_step(src, direction), FALSE))
								break


/obj/effect/decal/cleanable/mucus
	name = "mucus"
	desc = "Disgusting mucus."
	gender = PLURAL
	density = FALSE
	anchored = TRUE
	layer = 2
	icon = 'icons/effects/blood.dmi'
	icon_state = "mucus"
	random_icon_states = list("mucus")

	var/dry=0 // Keeps the lag down

/obj/effect/decal/cleanable/mucus/New()
	..()
	spawn(DRYING_TIME * 2)
		dry=1
