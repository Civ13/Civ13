//for unfired clay stuff, i.e. unusable
/obj/item/weapon/clay
	name = "unfired clay"
	desc = "Unfired clay. Put it in the fire to dry it"
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "claylump"
	item_state = "claylump"
	throwforce = WEAPON_FORCE_WEAK
	force = WEAPON_FORCE_WEAK
	w_class = ITEM_SIZE_SMALL
	throw_speed = 3
	throw_range = 5
	var/result = "none"
	var/base_icon = "claylump"
	var/fired_yield = 1 // pieces fired from each piece in a pile
	value = 1
	flags = FALSE

// Bricks, clay blocks and roof tiles pile up (loose piles, item_piles.dm).
/obj/item/weapon/clay/New()
	..()
	loose_pile_update()

/obj/item/weapon/clay/dropped(mob/user)
	..()
	loose_pile_dropped()

/obj/item/weapon/clay/attackby(obj/item/W, mob/user)
	if (loose_pile_gather(W, user))
		return
	..()

/obj/item/weapon/clay/attack_hand(mob/user)
	if (loose_pile_take_one(user))
		return
	..()

/obj/item/weapon/clay/examine(mob/user)
	..()
	loose_pile_examine(user)

/obj/item/weapon/clay/roofing
	name = "unfired clay roof tiles"
	icon_state = "unfired_clayroofing"
	result = /obj/item/weapon/roofbuilder/clay
	loose_pile_max = LOOSE_PILE_MAX // fired roof tiles join the roofing pile in the kiln

/obj/item/weapon/clay/roofing/blue
	name = "unfired blue clay roof tiles"
	icon_state = "unfired_clayroofing"
	result = /obj/item/weapon/roofbuilder/clay/blue

/obj/item/weapon/clay/roofing/black
	name = "unfired black clay roof tiles"
	icon_state = "unfired_clayroofing"
	result = /obj/item/weapon/roofbuilder/clay/black

/obj/item/weapon/clay/roofing/kerawa
	name = "unfired black kerawa roof tiles"
	icon_state = "unfired_clayroofing"
	result = /obj/item/weapon/roofbuilder/clay/kerawa

/obj/item/weapon/clay/vase
	name = "unfired clay vase"
	icon_state = "unfired_clayvase"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/clayvase

/obj/item/weapon/clay/winecup
	name = "unfired clay wine cup"
	icon_state = "unfired_winecup"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/claywinecup

/obj/item/weapon/clay/claypot
	name = "unfired medium clay pot"
	icon_state = "unfired_claypot1"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/claypot
	New()
		..()
		icon_state = "unfired_claypot[pick(1,2,3)]"
/obj/item/weapon/clay/claybricks
	name = "unfired clay blocks"
	icon_state = "unfired_claybricks"
	result = /obj/item/weapon/clay/claybricks/fired
	loose_pile_max = LOOSE_PILE_MAX
	fired_yield = 2

/obj/item/weapon/clay/advclaybricks
	name = "unfired bricks"
	icon_state = "unfired_advclaybricks"
	result = /obj/item/weapon/clay/advclaybricks/fired
	loose_pile_max = LOOSE_PILE_MAX

/obj/item/weapon/clay/advclaybricks/cement
	name = "unfired cement bricks"
	icon_state = "unfired_cementbricks"
	result = /obj/item/weapon/clay/advclaybricks/fired/cement

/obj/item/weapon/clay/claybowl
	name = "unfired clay bowl"
	desc = "A bowl shaped from clay. Load it into a wood stove and run a firing cycle to make a usable bowl."
	icon_state = "unfired_claybowl"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/claybowl

/obj/item/weapon/clay/clayjug
	name = "unfired clay jug"
	icon_state = "unfired_bigclaypot1"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/clayjug
	New()
		..()
		icon_state = "unfired_clayjug[pick(1,2)]"
/obj/item/weapon/clay/claycup
	name = "unfired clay cup"
	icon_state = "unfired_claycup"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/claycup

/obj/item/weapon/clay/smallclaypot
	name = "unfired small clay pot"
	icon_state = "unfired_smallclaypot1"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/smallclaypot
	New()
		..()
		icon_state = "unfired_smallclaypot[pick(1,2)]"
/obj/item/weapon/clay/bigclaypot
	name = "unfired big clay pot"
	icon_state = "unfired_bigclaypot1"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/bigclaypot
	New()
		..()
		icon_state = "unfired_bigclaypot[pick(1,2)]"
/obj/item/weapon/clay/verysmallclaypot
	name = "unfired very small clay pot"
	icon_state = "unfired_verysmallclaypot"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/verysmallclaypot

/obj/item/weapon/clay/claypitcher
	name = "unfired clay picher"
	icon_state = "unfired_claypitcher"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/claypitcher

/obj/item/weapon/clay/largeclaypitcher
	name = "unfired large clay pitcher"
	icon_state = "unfired_largeclaypitcher"
	result = /obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher

/obj/item/weapon/clay/claybricks/fired
	name = "clay blocks"
	icon_state = "claybricks"
	desc = "Clay blocks. Can be used to make clay walls."
	throwforce = WEAPON_FORCE_WEAK+2
	force = WEAPON_FORCE_WEAK+4

/obj/item/weapon/clay/advclaybricks/fired
	name = "bricks"
	icon_state = "advclaybricks"
	desc = "Modern bricks. Can be used to make brick walls."
	throwforce = WEAPON_FORCE_WEAK+3
	force = WEAPON_FORCE_WEAK+5

/obj/item/weapon/clay/advclaybricks/fired/cement
	name = "cement bricks"
	icon_state = "cementbricks"
	desc = "Modern bricks. Can be used to make cement walls."
	throwforce = WEAPON_FORCE_WEAK+4
	force = WEAPON_FORCE_WEAK+6


/obj/item/weapon/clay/claybricks/fired/attack_self(mob/user)
	if (!wall_foundation_tile_free(user, /obj/covers/clay_wall/incomplete))
		return
	var/choice = WWinput(user, "What time of clay wall do you want to build?","Clay Walls","Clay Blocks",list("Clay Blocks","Sumerian Clay"))
	if (choice == "Clay Blocks")
		to_chat(user, "You start building the clay wall...")
		if (do_after(user, 25, src) && wall_foundation_tile_free(user, /obj/covers/clay_wall/incomplete) && wall_lay_foundation(src, user, /obj/covers/clay_wall/incomplete))
			to_chat(user, "You finish the placement of the clay block wall foundation.")
			return

	else if (choice == "Sumerian Clay")
		to_chat(user, "You start building the sumerian clay wall...")
		if (do_after(user, 25, src) && wall_foundation_tile_free(user, /obj/covers/clay_wall/sumerian/incomplete) && wall_lay_foundation(src, user, /obj/covers/clay_wall/sumerian/incomplete))
			to_chat(user, "You finish the placement of the sumerian clay wall foundation.")
			return

/obj/item/weapon/clay/advclaybricks/fired/attack_self(mob/user)
	// Bricks also lay a low railing along the edge of a floor (railing_built.dm).
	if (tile_has_floor(get_turf(user)))
		var/choice = WWinput(user, "Build a brick wall here, or a brick railing or gate along the edge you face?", "Bricks", "Brick Wall", list("Brick Wall", "Brick Railing", "Brick Railing Gate"))
		if (choice == "Brick Railing")
			build_brick_railing(user)
			return
		if (choice == "Brick Railing Gate")
			build_brick_railing(user, /obj/structure/railing/built/brick/gate)
			return
	if (!wall_foundation_tile_free(user, /obj/covers/brick_wall/incomplete))
		return
	to_chat(user, "You start building the brick wall...")
	if (do_after(user, 25, src) && wall_foundation_tile_free(user, /obj/covers/brick_wall/incomplete) && wall_lay_foundation(src, user, /obj/covers/brick_wall/incomplete))
		to_chat(user, "You finish the placement of the brick wall foundation.")
		return

/obj/item/weapon/clay/advclaybricks/fired/cement/attack_self(mob/user)
	if (!wall_foundation_tile_free(user, /obj/covers/cement_wall/incomplete))
		return
	to_chat(user, "You start building the cement wall...")
	if (do_after(user, 25, src) && wall_foundation_tile_free(user, /obj/covers/cement_wall/incomplete) && wall_lay_foundation(src, user, /obj/covers/cement_wall/incomplete))
		to_chat(user, "You finish the placement of the cement wall foundation.")
		return

//pots
/obj/item/weapon/reagent_containers/food/drinks/clay
	name = "clay pot"
	desc = "A clay pot."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "claypot1"
	amount_per_transfer_from_this = 10
	volume = 100
	center_of_mass = list("x"=17, "y"=10)
	w_class = ITEM_SIZE_SMALL


/obj/item/weapon/reagent_containers/food/drinks/clay/Bump(atom/A)
	if (isliving(A) || isturf(A) || (isobj(A) && A.density))
		shatter()

/// This code is not to be confused with apply_hit_effect()
///
/// This code handles the throwing of bottles.
///
/obj/item/weapon/reagent_containers/food/drinks/clay/throw_impact(atom/hit_atom, var/speed)

	..()
	if (reagents && reagents.total_volume > 0)
		hit_atom.visible_message("<span class='notice'>The contents of \the [src] splash all over [hit_atom]!</span>")
		reagents.splash(hit_atom, reagents.total_volume)
		
	else
		hit_atom.visible_message("<span class='notice'>The clay of \the [src] shatters all over [hit_atom]!</span>")
	shatter(loc, hit_atom)

// call shatter when you want it to become a broken_bottle


/// This code is not to be confused with throw_impact()
///
/// This code handles the hitting of bottles on people.
///
/obj/item/weapon/reagent_containers/food/drinks/clay/apply_hit_effect(mob/living/target, mob/living/user, var/hit_zone)
	var/blocked = ..()

	if (user.a_intent != I_HARM)
		return


	// You are going to knock someone out for longer if they are not wearing a helmet.
	var/weaken_duration = FALSE
	if (blocked < 2)
		weaken_duration = 5 + min(0, force - target.getarmor(hit_zone, "melee") + 10)

	var/mob/living/human/H = target
	if (istype(H) && H.headcheck(hit_zone))
		var/obj/item/organ/affecting = H.get_organ(hit_zone) //headcheck should ensure that affecting is not null
		user.visible_message("<span class='danger'>[user] shatters [src] into [H]'s [affecting.name]!</span>")
		if (weaken_duration)
			target.apply_effect(min(weaken_duration, 5), WEAKEN, blocked) // Never weaken more than a flash!
	else
		user.visible_message("<span class='danger'>\The [user] shatters [src] into [target]!</span>")

	if (reagents && reagents.total_volume > 0)
		user.visible_message("<span class='notice'>The contents of \the [src] splash all over [target]!</span>")
		reagents.splash(target, reagents.total_volume)
	else
		user.visible_message("<span class='notice'>The clay of \the [src] shatters all over [target]!</span>")

	var/obj/item/weapon/clayshards/B = shatter(target.loc, target)
	user.put_in_active_hand(B)

/// Shatters the clay container at newloc, spilling its contents and leaving shards.
/obj/item/weapon/reagent_containers/food/drinks/clay/proc/shatter(var/newloc, atom/against = null)

	if (!newloc)
		newloc = get_turf(src)


	if (src)
		if (ismob(loc))
			var/mob/M = loc
			M.drop_from_inventory(src)

		//Creates a shattering noise and replaces the bottle with a broken_bottle
		var/obj/item/weapon/clayshards/B = new/obj/item/weapon/clayshards(newloc) // Create a glass shard at the target's location!

		playsound(src,'sound/effects/drop_glass.ogg',100,1)
		transfer_fingerprints_to(B)

		qdel(src)
		return B

/obj/item/weapon/reagent_containers/food/drinks/clay/verysmallclaypot
	name = "very small clay pot"
	desc = "A very small clay pot."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "verysmallclaypot"
	amount_per_transfer_from_this = 2
	volume = 25
	w_class = ITEM_SIZE_TINY

/obj/item/weapon/reagent_containers/food/drinks/clay/smallclaypot
	name = "small clay pot"
	desc = "Small clay pot."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "smallclaypot"
	amount_per_transfer_from_this = 5
	volume = 55
	w_class = ITEM_SIZE_TINY
	New()
		..()
		icon_state = "smallclaypot[pick(1,2)]"

/obj/item/weapon/reagent_containers/food/drinks/clay/claypot
	name = "medium clay pot"
	desc = "Medium clay pot."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "claypot1"
	amount_per_transfer_from_this = 10
	volume = 90
	w_class = ITEM_SIZE_SMALL
	New()
		..()
		icon_state = "claypot[pick(1,2,3)]"


/obj/item/weapon/reagent_containers/food/drinks/clay/bigclaypot
	name = "big clay pot"
	desc = "Big clay pot."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "bigclaypot1"
	amount_per_transfer_from_this = 10
	volume = 130
	w_class = ITEM_SIZE_SMALL
	New()
		..()
		icon_state = "bigclaypot[pick(1,2)]"

/obj/item/weapon/reagent_containers/food/drinks/clay/clayjug
	name = "clay jug"
	desc = "Clay jug."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "clayjug1"
	amount_per_transfer_from_this = 10
	volume = 100
	w_class = ITEM_SIZE_SMALL
	New()
		..()
		icon_state = "clayjug[pick(1,2)]"

/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl
	name = "clay bowl"
	desc = "Clay bowl."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "claybowl"
	amount_per_transfer_from_this = 10
	volume = 55
	w_class = ITEM_SIZE_TINY

/obj/item/weapon/reagent_containers/food/drinks/clay/claycup
	name = "clay cup"
	desc = "Clay cup."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "claycup"
	amount_per_transfer_from_this = 10
	volume = 40
	w_class = ITEM_SIZE_TINY

/obj/item/weapon/reagent_containers/food/drinks/clay/claywinecup
	name = "clay wine cup"
	desc = "Clay wine cup."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "claywinecup"
	amount_per_transfer_from_this = 5
	volume = 30
	w_class = ITEM_SIZE_TINY

/obj/item/weapon/reagent_containers/food/drinks/clay/clayvase
	name = "clay vase"
	desc = "Clay vase."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "clayvase"
	amount_per_transfer_from_this = 15
	volume = 130
	w_class = ITEM_SIZE_SMALL

/obj/item/weapon/reagent_containers/food/drinks/clay/claypitcher
	name = "clay pitcher"
	desc = "Clay pitcher."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "claypitcher"
	amount_per_transfer_from_this = 15
	volume = 80
	w_class = ITEM_SIZE_SMALL

/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher
	name = "large clay pitcher"
	desc = "Large clay pitcher."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "largeclaypitcher"
	amount_per_transfer_from_this = 20
	volume = 130
	w_class = ITEM_SIZE_SMALL
	var/quality = 0

/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/attackby(var/obj/item/I, var/mob/living/human/H)
	if (istype(I, /obj/item/stack/material))
		var/obj/item/stack/material/S = I
		if (istype(I, /obj/item/stack/material/gold))
			if (S.amount >= 1)
				if (S.amount > 1)
					S.amount--
				else if (S.amount == 1)
					qdel(S)
				new/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/gold(H.loc)
				qdel(src)
				return
			else
				return
		else if (istype(I, /obj/item/stack/material/silver))
			if (S.amount >= 1)
				if (S.amount > 1)
					S.amount--
				else if (S.amount == 1)
					qdel(S)
				new/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/silver(H.loc)
				qdel(src)
				return
			else
				return
		else if (istype(I, /obj/item/stack/material/diamond))
			if (S.amount >= 1)
				if (S.amount > 1)
					S.amount--
				else if (S.amount == 1)
					qdel(S)
				new/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/diamond(H.loc)
				qdel(src)
				return
			else
				return
	..()

/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/gold
	name = "golden clay pitcher"
	icon_state = "pitcher_gold"
	quality = 10
/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/silver
	name = "silver clay pitcher"
	icon_state = "pitcher_silver"
	quality = 5
/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/diamond
	name = "diamond incrusted clay pitcher"
	icon_state = "pitcher_diamond"
	quality = 20

/obj/item/weapon/clayshards
	name = "clay shards"
	desc = "Clay shards from broken clay pottery."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "clayshards"
	item_state = "clayshards"
	throwforce = WEAPON_FORCE_WEAK+1
	force = WEAPON_FORCE_WEAK+4
	w_class = ITEM_SIZE_TINY
	throw_speed = 5
	throw_range = 8
	flags = FALSE


/obj/item/weapon/stucco
	name = "generic raw stucco"
	desc = "Raw stucco. Nothing particular in its composition, ready to be applied onto a surface"
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "stucco"
	item_state = "stucco"
	flags = FALSE
	throwforce = WEAPON_FORCE_WEAK
	force = WEAPON_FORCE_WEAK
	w_class = ITEM_SIZE_SMALL
	throw_speed = 3
	throw_range = 5
	var/result = "none"
	value = 1

/obj/item/weapon/stucco/generic

/obj/item/weapon/stucco/greek
	name = "greek raw stucco"
	desc = "Raw stucco. Dyed with blue streaks and clandestine white, ready to be applied onto a crude stone surface"
	icon_state = "greek_stucco"
	item_state = "greek_stucco"

/obj/item/weapon/stucco/roman
	name = "roman raw stucco"
	desc = "Raw stucco. It has a creamy complexion, ready to be applied onto a crude stone surface"
	icon_state = "roman_stucco"
	item_state = "roman_stucco"

/obj/item/weapon/clay/cookingpot
	name = "unfired clay cooking pot"
	icon_state = "unfired_cookingpot"
	result = /obj/item/weapon/reagent_containers/glass/small_pot/clay
