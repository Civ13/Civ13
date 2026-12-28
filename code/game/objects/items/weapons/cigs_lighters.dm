//cleansed 9/15/2012 17:48

/*
CONTAINS:
MATCHES
CIGARETTES
CIGARS
SMOKING PIPES
CHEAP LIGHTERS
ZIPPO

CIGARETTE PACKETS ARE IN FANCY.DM
*/

//For anything that can light stuff on fire
/obj/item/weapon/flame
	var/lit = FALSE

// The shared "can this light a wick" check: a burning open flame, never an
// electric light or a glowstick. Things that can be lit (candles, smokables)
// ask isflamesource(); a new flame source overrides is_open_flame().
/// Returns TRUE when A is an atom that is an open flame.
/proc/isflamesource(A)
	if (!isatom(A))
		return FALSE
	var/atom/AT = A
	return AT.is_open_flame()

/// Returns TRUE when this atom is an open flame. FALSE by default.
/atom/proc/is_open_flame()
	return FALSE

/obj/item/weapon/flame/is_open_flame()
	return lit

/obj/item/flashlight/is_open_flame()
	return open_flame && on

/obj/structure/oven/is_open_flame()
	return on && open_flame

/obj/structure/furnace/is_open_flame()
	return on

/obj/structure/brazier/is_open_flame()
	return on

/obj/effect/fire/is_open_flame()
	return TRUE

// A wall mount is lit when it holds a lit torch or lantern.
/obj/structure/torch_stand/is_open_flame()
	if (!storage)
		return FALSE
	for (var/obj/item/I in storage.contents)
		if (isflamesource(I))
			return TRUE
	return FALSE

///////////
//MATCHES//
///////////
/obj/item/weapon/flame/match
	name = "match"
	desc = "A simple match stick, used for lighting fine smokables."
	icon = 'icons/obj/cigarettes.dmi'
	icon_state = "match_unlit"
	var/burnt = FALSE
	var/smoketime = 5
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_EARS
	attack_verb = list("burnt", "singed")

/obj/item/weapon/flame/match/process()
	return process_interval(2)

/obj/item/weapon/flame/match/process_interval(configured_seconds = 2)
	if (isliving(loc))
		var/mob/living/M = loc
		M.IgniteMob()
	smoketime -= configured_seconds / 2
	if (smoketime <= 0)
		burn_out()
		return

/obj/item/weapon/flame/match/dropped(mob/user as mob)
	//If dropped, put ourselves out
	//not before lighting up the turf we land on, though.
	if (lit)
		spawn(0)
			burn_out()
	return ..()

/// Burns the match out, leaving a burnt match.
/obj/item/weapon/flame/match/proc/burn_out()
	lit = FALSE
	burnt = TRUE
	damtype = "brute"
	icon_state = "match_burnt"
	item_state = "cigoff"
	name = "burnt match"
	desc = "A match. This one has seen better days."
	processing_objects -= src

// A match saved while lit keeps burning down after a load.
/obj/item/weapon/flame/match/after_load()
	..()
	if (lit)
		processing_objects |= src

//////////////////
//FINE SMOKABLES//
//////////////////
/obj/item/clothing/mask/smokable
	name = "smokable item"
	desc = "You're not sure what this is. You should probably ahelp it."
	body_parts_covered = FALSE
	var/lit = FALSE
	var/icon_on
	var/icon_off
	var/type_butt = null
	var/chem_volume = FALSE
	var/smoketime = FALSE
	var/matchmes = "USER lights NAME with FLAME"
	var/lightermes = "USER lights NAME with FLAME"
	var/zippomes = "USER lights NAME with FLAME"
	heat_protection = 0
/obj/item/clothing/mask/smokable/New()
	..()
	flags |= NOREACT // so it doesn't react until you light it
	create_reagents(chem_volume) // making the cigarette a chemical holder with a maximum volume of 15

/// Refreshes the mask and hand icons of M after the smokable changes.
/obj/item/clothing/mask/smokable/proc/update_smokable_inventory(mob/M)
	M.update_inv_wear_mask(0)
	M.update_inv_l_hand(0)
	M.update_inv_r_hand(1)

/obj/item/clothing/mask/smokable/persistence_restore_finished()
	. = ..()
	if (lit)
		processing_objects |= src

/obj/item/clothing/mask/smokable/process()
	smoketime--
	if (smoketime < 1)
		die()
		return
	if (prob(8) && ishuman(loc))
		var/mob/living/human/smoker = loc
		if (smoker.wear_mask == src && (!smoker.dance_rig || smoker.dance_rig.breathing))
			smoker.limb_act("puff", smoker.limb_free_hand())
	if (reagents && reagents.total_volume) // check if it has any reagents at all
		if (ishuman(loc))
			var/mob/living/human/C = loc
			if (src == C.wear_mask && C.check_has_mouth()) // if it's in the human/monkey mouth, transfer reagents to the mob
				reagents.trans_to_mob(C, REM, CHEM_INGEST, 0.2, FALSE, TRUE) // Most of it is not inhaled... balance reasons.
		else // else just remove some of the reagents
			reagents.remove_any(REM)

/// Shows the one who has this in their mouth or hand cupping the flame.
/obj/item/clothing/mask/smokable/proc/lit_by_smoker()
	if (ishuman(loc))
		var/mob/living/human/smoker = loc
		smoker.limb_act("light up")

/// Lights the smokable and shows flavor_text.
/obj/item/clothing/mask/smokable/proc/light(var/flavor_text = "[usr] lights the [name].")
	if (!lit)
		lit = TRUE
		lit_by_smoker()
		damtype = "fire"
		playsound(src, 'sound/items/cig_light.ogg', 75, TRUE, -1)//Play the nice sound.
		if (reagents.get_reagent_amount("plasma")) // the plasma explodes when exposed to fire
			var/datum/effect/effect/system/reagents_explosion/e = new()
			e.set_up(round(reagents.get_reagent_amount("plasma") / 2.5, TRUE), get_turf(src), FALSE, FALSE)
			e.start()
			qdel(src)
			return
		if (reagents.get_reagent_amount("fuel")) // the fuel explodes, too, but much less violently
			var/datum/effect/effect/system/reagents_explosion/e = new()
			e.set_up(round(reagents.get_reagent_amount("fuel") / 5, TRUE), get_turf(src), FALSE, FALSE)
			e.start()
			qdel(src)
			return
		flags &= ~NOREACT // allowing reagents to react after being lit
		reagents.handle_reactions()
		icon_state = icon_on
		item_state = icon_on
		if (ismob(loc))
			var/mob/living/M = loc
			update_smokable_inventory(M)
		var/turf/T = get_turf(src)
		T.visible_message(flavor_text)
		set_light(2, 0.25, "#E38F46")
		processing_objects += src

/// Burns the smokable out, leaving a butt if it has one. Pass nomessage to stay quiet.
/obj/item/clothing/mask/smokable/proc/die(var/nomessage = FALSE)
	var/turf/T = get_turf(src)
	set_light(0)
	if (type_butt)
		var/obj/item/butt = new type_butt(T)
		transfer_fingerprints_to(butt)
		if (ismob(loc))
			var/mob/living/M = loc
			if (!nomessage)
				to_chat(M, "<span class='notice'>Your [name] goes out.</span>")
			M.remove_from_mob(src) //un-equip it so the overlays can update
			update_smokable_inventory(M)
		processing_objects -= src
		qdel(src)
	else
		new /obj/effect/decal/cleanable/ash(T)
		lit = FALSE
		icon_state = icon_off
		item_state = icon_off
		if (ismob(loc))
			var/mob/living/M = loc
			if (!nomessage)
				to_chat(M, "<span class='notice'>Your [name] goes out, and you empty the ash.</span>")
			update_smokable_inventory(M)
		processing_objects -= src

/obj/item/clothing/mask/smokable/attackby(obj/item/weapon/W as obj, mob/user as mob)
	..()
	if (isflamesource(W))
		var/text = matchmes
		if (istype(W, /obj/item/weapon/flame/match))
			text = matchmes
		else if (istype(W, /obj/item/weapon/flame/lighter/zippo))
			text = zippomes
		else if (istype(W, /obj/item/weapon/flame/lighter))
			text = lightermes
		text = replacetext(text, "USER", "[user]")
		text = replacetext(text, "NAME", "[name]")
		text = replacetext(text, "FLAME", "[W.name]")
		light(text)

/obj/item/clothing/mask/smokable/attack(var/mob/living/M, var/mob/living/user, def_zone)
	if (istype(M) && M.on_fire)
		user.do_attack_animation(M)
		light("<span class='notice'>\The [user] coldly lights \the [src] with the burning body of \the [M].</span>")
		return TRUE
	else
		return ..()

/obj/item/clothing/mask/smokable/cigarette
	name = "cigarette"
	desc = "A roll of tobacco and nicotine. This one has a filter"
	icon_state = "cigoff"
	throw_speed = 0.5
	item_state = "cigoff"
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_EARS | SLOT_MASK
	attack_verb = list("burnt", "singed")
	icon_on = "cigon"  //Note - these are in masks.dmi not in cigarette.dmi
	icon_off = "cigoff"
	type_butt = /obj/item/weapon/cigbutt
	chem_volume = 15
	smoketime = 300
	matchmes = "<span class='notice'>USER lights their NAME with their FLAME.</span>"
	lightermes = "<span class='notice'>USER manages to light their NAME with FLAME.</span>"
	zippomes = "<span class='rose'>With a flick of their wrist, USER lights their NAME with their FLAME.</span>"

	New()
		..()
		reagents.add_reagent("nicotine",15)
/obj/item/clothing/mask/smokable/cigarette/afterattack(obj/item/weapon/reagent_containers/glass/glass, mob/user as mob, proximity)
	..()
	if (!proximity)
		return
	if (istype(glass)) //you can dip cigarettes into beakers
		var/transfered = glass.reagents.trans_to_obj(src, chem_volume)
		if (transfered)	//if reagents were transferred, show the message
			to_chat(user, "<span class='notice'>You dip \the [src] into \the [glass].</span>")
		else			//if not, either the beaker was empty, or the cigarette was full
			if (!glass.reagents.total_volume)
				to_chat(user, "<span class='notice'>[glass] is empty.</span>")
			else
				to_chat(user, "<span class='notice'>[src] is full.</span>")

/obj/item/clothing/mask/smokable/cigarette/attack_self(mob/user as mob)
	if (lit == TRUE)
		user.visible_message("<span class='notice'>[user] calmly drops and treads on the lit [src], putting it out instantly.</span>")
		die(1)
	return ..()

/obj/item/clothing/mask/smokable/cigarette/unfiltered
	name = "unfiltered cigarette"
	desc = "A roll of tobacco and nicotine. This one has no filter."
	icon_state = "ucigoff"
	item_state = "ucigoff"
	icon_on = "ucigon"
	icon_off ="ucigoff"
	chem_volume = 20
	smoketime = 400
	type_butt = /obj/item/weapon/cigbutt/unfiltered

/obj/item/clothing/mask/smokable/cigarette/unfiltered/New()
	..()
	reagents.add_reagent("nicotine",20)
/obj/item/weapon/cigbutt/unfiltered
	icon_state = "ucigbutt"

////////////
// CIGARS //
////////////
/obj/item/clothing/mask/smokable/cigarette/cigar
	name = "cigar"
	desc = "A brown roll of tobacco and... well, you're not quite sure. This thing's huge!"
	icon_state = "cigar2off"
	icon_on = "cigar2on"
	icon_off = "cigar2off"
	type_butt = /obj/item/weapon/cigbutt/cigarbutt
	throw_speed = 0.5
	item_state = "cigaroff"
	smoketime = 1500
	chem_volume = 30
	matchmes = "<span class='notice'>USER lights their NAME with their FLAME.</span>"
	lightermes = "<span class='notice'>USER manages to offend their NAME by lighting it with FLAME.</span>"
	zippomes = "<span class='rose'>With a flick of their wrist, USER lights their NAME with their FLAME.</span>"
	value = 17

	New()
		..()
		reagents.add_reagent("nicotine",30)

/obj/item/clothing/mask/smokable/cigarette/joint
	name = "joint"
	desc = "A joint filled with weed."
	icon_state = "joint"
	icon_on = "jointon"
	icon_off = "joint"
	smoketime = 200
	chem_volume = 70
	value = 28
	is_contraband = TRUE
	New()
		..()
		reagents.add_reagent("thc",30)

/obj/item/clothing/mask/smokable/cigarette/cigar/havana
	name = "Cuban cigar"
	desc = "A cigar fit for only the best of the best."
	icon_state = "cigar2off"
	icon_on = "cigar2on"
	icon_off = "cigar2off"
	smoketime = 7200
	chem_volume = 40
	value = 24
	New()
		..()
		reagents.add_reagent("nicotine",40)

/obj/item/weapon/cigbutt
	name = "cigarette butt"
	desc = "A manky old cigarette butt."
	icon = 'icons/obj/clothing/masks.dmi'
	icon_state = "cigbutt"
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_EARS
	throwforce = TRUE
	flags = FALSE

/obj/item/weapon/cigbutt/New()
	..()
	pixel_x = rand(-10,10)
	pixel_y = rand(-10,10)
	transform = turn(transform,rand(0,360))

/obj/item/weapon/cigbutt/cigarbutt
	name = "cigar butt"
	desc = "A manky old cigar butt."
	icon_state = "cigarbutt"

/obj/item/clothing/mask/smokable/cigarette/cigar/attackby(obj/item/weapon/W as obj, mob/user as mob)
	..()

	update_smokable_inventory(user)

/////////////////
//SMOKING PIPES//
/////////////////
/obj/item/clothing/mask/smokable/pipe
	name = "smoking pipe"
	desc = "A hollow stem for drawing air through with an attached bowl for burning smokables. This one is carved from wood."
	icon_state = "pipeoff"
	item_state = "pipeoff"
	icon_on = "pipeon"  //Note - these are in masks.dmi
	icon_off = "pipeoff"
	smoketime = FALSE
	chem_volume = 50
	w_class = ITEM_SIZE_SMALL
	matchmes = "<span class='notice'>USER lights their NAME with their FLAME.</span>"
	lightermes = "<span class='notice'>USER manages to light their NAME with FLAME.</span>"
	zippomes = "<span class='rose'>With much care, USER lights their NAME with their FLAME.</span>"

/obj/item/clothing/mask/smokable/pipe/New()
	..()
	name = "empty [initial(name)]"

/obj/item/clothing/mask/smokable/pipe/light(var/flavor_text = "[usr] lights the [name].")
	if (!lit && smoketime)
		lit = TRUE
		lit_by_smoker()
		damtype = "fire"
		icon_state = icon_on
		item_state = icon_on
		var/turf/T = get_turf(src)
		T.visible_message(flavor_text)
		processing_objects += src
		if (ismob(loc))
			var/mob/living/M = loc
			update_smokable_inventory(M)

/obj/item/clothing/mask/smokable/pipe/attack_self(mob/user as mob)
	if (lit == TRUE)
		user.visible_message("<span class='notice'>[user] puts out [src].</span>", "<span class='notice'>You put out [src].</span>")
		lit = FALSE
		icon_state = icon_off
		item_state = icon_off
		processing_objects -= src
	else if (smoketime)
		var/turf/location = get_turf(user)
		user.visible_message("<span class='notice'>[user] empties out [src].</span>", "<span class='notice'>You empty out [src].</span>")
		new /obj/effect/decal/cleanable/ash(location)
		smoketime = FALSE
		reagents.clear_reagents()
		name = "empty [initial(name)]"

/obj/item/clothing/mask/smokable/pipe/attackby(obj/item/weapon/W as obj, mob/user as mob)

	..()
	if (istype(W, /obj/item/stack/material/tobacco))
		var/obj/item/stack/material/tobacco/G = W
		if (smoketime)
			to_chat(user, "<span class='notice'>[src] is already packed.</span>")
			return
		smoketime = 1000
		reagents.add_reagent("nicotine",15)
		name = "tobacco-packed [initial(name)]"
		if (G.amount > 1)
			G.amount -= 1
		else
			qdel(G)
	else if (istype(W, /obj/item/stack/material/cannabis))
		var/obj/item/stack/material/cannabis/G = W
		if (smoketime)
			to_chat(user, "<span class='notice'>[src] is already packed.</span>")
			return
		smoketime = 800
		reagents.add_reagent("thc", 15)
		name = "cannabis-packed [initial(name)]"
		G.use(1)
	else if (istype(W, /obj/item/weapon/reagent_containers/pill/hashish))
		if (smoketime)
			to_chat(user, "<span class='notice'>[src] is already packed.</span>")
			return
		smoketime = 800
		reagents.add_reagent("thc", 20)
		name = "hashish-packed [initial(name)]"
		qdel(W)
	else if (istype(W, /obj/item/weapon/reagent_containers/pill/opium))
		var/obj/item/weapon/reagent_containers/pill/opium/G = W
		if (smoketime)
			to_chat(user, "<span class='notice'>[src] is already packed.</span>")
			return
		smoketime = 500
		reagents.add_reagent("opium",5)
		name = "opium-packed [initial(name)]"
		qdel(G)

	else if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/grown/peyote))
		var/obj/item/weapon/reagent_containers/food/snacks/grown/peyote/G = W
		if (smoketime)
			to_chat(user, "<span class='notice'>[src] is already packed.</span>")
			return
		smoketime = 200
		reagents.add_reagent("peyote", 5)
		name = "peyote-packed [initial(name)]"
		qdel(G)

	else if (istype(W, /obj/item/weapon/reagent_containers/food/snacks))
		var/obj/item/weapon/reagent_containers/food/snacks/grown/G = W
		if (!G.dry)
			to_chat(user, "<span class='notice'>[G] must be dried before you stuff it into [src].</span>")
			return
		if (smoketime)
			to_chat(user, "<span class='notice'>[src] is already packed.</span>")
			return
		smoketime = 1000
		if (G.reagents)
			G.reagents.trans_to_obj(src, G.reagents.total_volume)
		name = "[G.name]-packed [initial(name)]"
		qdel(G)

	else if (istype(W, /obj/item/weapon/flame/lighter))
		var/obj/item/weapon/flame/lighter/L = W
		if (L.lit)
			light("<span class='notice'>[user] manages to light their [name] with [W].</span>")

	else if (istype(W, /obj/item/weapon/flame/match))
		var/obj/item/weapon/flame/match/M = W
		if (M.lit)
			light("<span class='notice'>[user] lights their [name] with the [W].</span>")
	update_smokable_inventory(user)

/obj/item/clothing/mask/smokable/pipe/cobpipe
	name = "corn cob pipe"
	desc = "A hollow stem for drawing air through with an attached bowl for burning smokables. This one is carved from a corn cob."
	icon_state = "cobpipeoff"
	item_state = "cobpipeoff"
	icon_on = "cobpipeon"  //Note - these are in masks.dmi
	icon_off = "cobpipeoff"
	chem_volume = 35

/obj/item/clothing/mask/smokable/pipe/glass
	name = "glass pipe"
	desc = "A small glass pipe. Often used as drug paraphernalia."
	icon_state = "crackpipeoff"
	item_state = "crackpipeoff"
	icon_on = "crackpipeon"  //Note - these are in masks.dmi
	icon_off = "crackpipeoff"
	chem_volume = 15

/obj/item/clothing/mask/smokable/pipe/attackby(obj/item/weapon/W as obj, mob/user as mob)
	..()
	if (istype(W, /obj/item/weapon/reagent_containers/pill/crack))
		var/obj/item/weapon/reagent_containers/pill/crack/G = W
		if (smoketime)
			to_chat(user, "<span class='notice'>[src] is already stuffed.</span>")
			return
		smoketime = 300
		reagents.add_reagent("crack",5)
		name = "crack-stuffed [initial(name)]"
		visible_message("<span class='notice'> [user] stuffs their [src] with some [W].</span>")
		if (G.amount > 1)
			G.amount -= 1
		else
			qdel(G)
	else if (istype(W, /obj/item/weapon/flame/lighter))
		var/obj/item/weapon/flame/lighter/L = W
		if (L.lit)
			light("<span class='notice'>[user] manages to light their [name] with the [W].</span>")
	else if (istype(W, /obj/item/weapon/flame/match))
		var/obj/item/weapon/flame/match/M = W
		if (M.lit)
			light("<span class='notice'>[user] lights their [name] with the [W].</span>")
	update_smokable_inventory(user)

/////////
//ZIPPO//
/////////
/obj/item/weapon/flame/lighter
	name = "cheap lighter"
	desc = "A cheap-as-free lighter."
	icon = 'icons/obj/items.dmi'
	icon_state = "lighter-g"
	item_state = "lighter-g"
	w_class = ITEM_SIZE_TINY
	throwforce = 4
	flags = CONDUCT
	slot_flags = SLOT_BELT
	attack_verb = list("burnt", "singed")
	var/base_state
	var/sound_toggleON = 'sound/items/lighter_on.ogg'
	var/sound_toggleOFF = 'sound/items/lighter_off.ogg'
	flammable = TRUE
	var/fuel = 1200 // seconds lit
	var/max_fuel = 1200
	var/list/refuel_reagents = list("gasoline" = 60, "ethanol" = 30) // id = seconds per unit

/obj/item/weapon/flame/lighter/bullet
	name = "bullet lighter"
	desc = "A casing that is now a lighter, cheeki breeki."
	icon_state = "bullet"
	item_state = "bullet"
	sound_toggleON = 'sound/items/zippo_on.ogg'
	sound_toggleOFF = 'sound/items/zippo_off.ogg'
	fuel = 2400
	max_fuel = 2400

/obj/item/weapon/flame/lighter/zippo
	name = "\improper Zippo lighter"
	desc = "The zippo. Refill it with gasoline or alcohol."
	icon_state = "zippo"
	item_state = "zippo"
	sound_toggleON = 'sound/items/zippo_on.ogg'
	sound_toggleOFF = 'sound/items/zippo_off.ogg'
	fuel = 2400
	max_fuel = 2400

/obj/item/weapon/flame/lighter/random
	New()
		icon_state = "lighter-[pick("r","c","y","g")]"
		item_state = icon_state
		base_state = icon_state

/obj/item/weapon/flame/lighter/attack_self(mob/living/user)
	if (!base_state)
		base_state = icon_state
	if (user.r_hand == src || user.l_hand == src)
		if (!lit && fuel <= 0)
			playsound(src, sound_toggleON, 30, FALSE)
			to_chat(user, "<span class='warning'>\The [src] sparks, but it is out of fluid.</span>")
			return
		if (!lit)
			playsound(src, sound_toggleON, 30, FALSE)
			lit = TRUE
			icon_state = "[base_state]on"
			item_state = "[base_state]on"
			if (!istype(src, /obj/item/weapon/flame/lighter/zippo) )
				if (prob(5))
					to_chat(user, "<span class='warning'>You burn yourself while lighting the lighter.</span>")
					if (user.l_hand == src)
						user.apply_damage(2,BURN,"l_hand")
					else
						user.apply_damage(2,BURN,"r_hand")


			set_light(2)
			processing_objects += src
		else
			playsound(src, sound_toggleOFF, 30, FALSE)
			lit = FALSE
			icon_state = "[base_state]"
			item_state = "[base_state]"
			set_light(0)
			processing_objects -= src
	else
		return ..()
	return


/obj/item/weapon/flame/lighter/attack(mob/living/human/M as mob, mob/living/human/user as mob)
	if (!istype(M, /mob))
		return
	if (lit) // only a burning lighter can set a fuel-soaked person alight (#6265)
		M.IgniteMob()

	if (istype(M.wear_mask, /obj/item/clothing/mask/smokable/cigarette) && user.targeted_organ == "mouth" && lit)
		var/obj/item/clothing/mask/smokable/cigarette/cig = M.wear_mask
		if (M == user)
			cig.attackby(src, user)
		else
			if (istype(src, /obj/item/weapon/flame/lighter/zippo))
				cig.light("<span class='rose'>[user] whips the [name] out and holds it for [M].</span>")
			else
				cig.light("<span class='notice'>[user] holds the [name] out for [M], and lights the [cig.name].</span>")
	else
		..()

/obj/item/weapon/flame/lighter/process()
	return process_interval(2)

/obj/item/weapon/flame/lighter/process_interval(configured_seconds = 2)
	if (!lit)
		return PROCESS_KILL
	fuel = max(0, fuel - configured_seconds)
	if (fuel <= 0)
		lit = FALSE
		if (!base_state)
			base_state = initial(icon_state)
		icon_state = "[base_state]"
		item_state = "[base_state]"
		set_light(0)
		visible_message("\The [src] sputters out.")
		if (ismob(loc))
			var/mob/M = loc
			M.update_inv_l_hand()
			M.update_inv_r_hand()
		return PROCESS_KILL
