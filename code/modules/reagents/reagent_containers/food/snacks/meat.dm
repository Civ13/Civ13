#define SEAFOOD_DRY_MODIFIER 19 //temporary it placed here. TO DO - move after categorising snacks to snacks.dm
#define MEAT_DRY_MODIFIER 17 //temporary it placed here. TO DO - move after categorising snacks to snacks.dm
#define SALT_MODIFIER 10 //temporary it placed here. TO DO - move after categorising snacks and reworking salting to snacks.dm
#define DRY_MODIFIER 15 //temporary it placed here. TO DO - move after categorising snacks to snacks.dm
#define GROWN_DRY_MODIFIER 21 //temporary it placed here. TO DO - move after categorising snacks to snacks.dm

// Provisional balance: one unit of table salt doubles meat life, or quadruples
// dried meat life. Scaling both values retains the fraction already spent.
/// Marks the meat as salted, slowing its decay and changing its name.
/obj/item/weapon/reagent_containers/food/snacks/proc/mark_salted_meat()
	salted_meat = TRUE
	var/multiplier = istype(src, /obj/item/weapon/reagent_containers/food/snacks/driedmeat) ? 4 : 2
	food_age()
	decay *= multiplier
	decaytimer *= multiplier
	name = "salted [name]"
	food_decay()

/// Returns TRUE when the food is a kind of meat that can be salted.
/obj/item/weapon/reagent_containers/food/snacks/proc/can_salt_meat()
	return istype(src, /obj/item/weapon/reagent_containers/food/snacks/meat) || istype(src, /obj/item/weapon/reagent_containers/food/snacks/bearmeat) || istype(src, /obj/item/weapon/reagent_containers/food/snacks/rawcutlet) || istype(src, /obj/item/weapon/reagent_containers/food/snacks/driedmeat) || (istype(src, /obj/item/weapon/reagent_containers/food/snacks/rawfish) && !istype(src, /obj/item/weapon/reagent_containers/food/snacks/rawfish/cod/salted)) // salt fish (naval/ship_fishing.dm)

// A disabled decay limit has no meaningful age fraction to transfer.
/// Returns TRUE when the meat is fresh enough to be cut into preserved pieces.
/obj/item/weapon/reagent_containers/food/snacks/proc/can_cut_preserved_meat()
	food_age()
	return !rotten && decay > 0 && decaytimer < decay && (!rots || decaytimer < decay / 2)

/// Sets up cutlet from this meat, carrying over its salting and age, split into pieces.
/obj/item/weapon/reagent_containers/food/snacks/proc/prepare_meat_cutlet(obj/item/weapon/reagent_containers/food/snacks/rawcutlet/cutlet, pieces = 2)
	food_age()
	if (salted_meat)
		cutlet.mark_salted_meat()
	// Cutting must not turn an aged slab into fresh preservable food.
	cutlet.decaytimer = decaytimer * cutlet.decay / decay
	if (cutlet.rots && cutlet.decaytimer >= cutlet.decay / 2)
		cutlet.rot()
	cutlet.food_decay()
	// The pieces share the slab's germs and toxins evenly, so cutting neither
	// loses nor multiplies them (#6938); only cooking kills germs.
	if (reagents && cutlet.reagents && pieces > 0)
		for (var/germ in germ_reagent_disease)
			var/amount = reagents.get_reagent_amount(germ)
			if (amount > 0)
				cutlet.reagents.add_reagent(germ, amount / pieces)
		for (var/datum/reagent/toxin/T in reagents.reagent_list)
			if (T.volume > 0 && !(T.id in germ_reagent_disease))
				cutlet.reagents.add_reagent(T.id, T.volume / pieces)
		if (food_toxin_origin && length(food_toxin_amounts(cutlet.reagents)))
			cutlet.note_food_toxin(food_toxin_origin)

/// Salts the meat using salt_source for user, unless it is already salted or too spoiled.
/obj/item/weapon/reagent_containers/food/snacks/proc/salt_meat(obj/item/weapon/reagent_containers/food/condiment/salt_source, mob/user)
	if (salted_meat)
		to_chat(user, SPAN_WARNING("\The [src] is already salted."))
		return
	food_age()
	if (rotten || decay <= 0 || decaytimer >= decay || (rots && decaytimer >= decay / 2))
		to_chat(user, SPAN_WARNING("\The [src] is too spoiled to preserve."))
		return
	if (!salt_source.reagents || !salt_source.reagents.has_reagent("sodiumchloride", 1))
		to_chat(user, SPAN_WARNING("You need one unit of table salt to preserve \the [src]."))
		return
	salt_source.reagents.remove_reagent("sodiumchloride", 1)
	mark_salted_meat()
	to_chat(user, SPAN_NOTICE("You salt \the [src] to preserve it."))

/obj/item/weapon/reagent_containers/food/snacks/meat
	name = "meat"
	desc = "A slab of meat."
	icon_state = "meat"
	health = 180
	filling_color = "#FF1C1C"
	center_of_mass = list("x"=16, "y"=14)
	raw = TRUE
	rotten_icon_state = "rottenmeat"
	rots = TRUE
	non_vegetarian = TRUE
	decay = 15*600
	New()
		..()
		reagents.add_reagent("protein", 5)
		bitesize = 3
	satisfaction = -4
/obj/item/weapon/reagent_containers/food/snacks/meat/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if(istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
		var/obj/item/weapon/reagent_containers/glass/extraction_kit/kit = W
		if(kit.extract_biological(src))
			to_chat(user, SPAN_NOTICE("You extract collagen proteins from the raw meat."))
		return
	if (!roasted && (istype(W,/obj/item/weapon/attachment/bayonet)  || is_tool(W, TOOL_HATCHET) || is_tool(W, TOOL_KNIFE)))
		if (!can_cut_preserved_meat())
			to_chat(user, SPAN_WARNING("\The [src] cannot be cut into preservable meat."))
			return
		for (var/i = 1 to 2)
			var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/cutlet = new(src)
			prepare_meat_cutlet(cutlet, 2)
		to_chat(user, "You cut the meat into thin strips.")
		qdel(src)
	else
		..()

// Separate definitions because some food likes to know if it's human.
// TODO: rewrite kitchen code to check a var on the meat item so we can remove
// all these sybtypes.
/obj/item/weapon/reagent_containers/food/snacks/meat/human
	name = "human meat"
	desc = "Tastes like kind of like ham..."
	disgusting = TRUE

/obj/item/weapon/reagent_containers/food/snacks/meat/monkey
	name = "monkey meat"
	desc = "Tastes like human."

/obj/item/weapon/reagent_containers/food/snacks/meat/turtle
	name = "turtle meat"
	desc = "Tastes like... something."

/obj/item/weapon/reagent_containers/food/snacks/meat/poisonfrog
	food_toxin_origin = "poisonous frog meat"
	name = "poisonous frog meat"
	desc = "Probably not a good idea to put it in the stew."
	disgusting = TRUE
	var/uses = 4
	New()
		..()
		reagents.add_reagent("food_poisoning", 15)
		reagents.add_reagent("cyanide", 25)

/obj/item/weapon/reagent_containers/food/snacks/meat/poisonfrog/attack_self(mob/user as mob)

	var/obj/item/ammo_casing/CURRENT = null
	if (user.l_hand == src && (istype(user.r_hand, /obj/item/ammo_casing/arrow) || istype(user.r_hand, /obj/item/ammo_casing/bolt)) && uses >= 1)
		CURRENT = user.r_hand
	else if (user.r_hand == src && (istype(user.l_hand, /obj/item/ammo_casing/arrow) || istype(user.l_hand, /obj/item/ammo_casing/bolt)) && uses >= 1)
		CURRENT = user.l_hand
	if (CURRENT)
		// Frog skin poison is an ordinary arrow or bolt coating (poison_coatings.dm).
		if (!poison_prep_allowed(user))
			return
		if (istype(CURRENT, /obj/item/ammo_casing/arrow))
			to_chat(user, "You dip the arrow into the poisonous frog's skin.")
			CURRENT.apply_coating("batrachotoxin", 3, 1, 2 HOURS)
			uses = (uses - 1)
		else if (istype(CURRENT, /obj/item/ammo_casing/bolt))
			to_chat(user, "You dip the bolt into the poisonous frog's skin.")
			CURRENT.apply_coating("batrachotoxin", 3, 1, 2 HOURS)
			uses = (uses - 1)
		poison_prep_log(user, "a coating of 3 units of batrachotoxin on [CURRENT] from frog meat", CURRENT)
		return
	else
		return
/obj/item/weapon/reagent_containers/food/snacks/rawfish
	food_toxin_origin = "raw fish, may be caught contaminated"
	name = "raw fish"
	desc = "A fresh fish. Should probably cook it first."
	icon_state = "rawfish"
	health = 180
	filling_color = "#606060"
	center_of_mass = list("x"=16, "y"=14)
	raw = TRUE
	rotten_icon_state = "rottenfish"
	rots = TRUE
	non_vegetarian = TRUE
	decay = 15*600
	New()
		..()
		reagents.add_reagent("protein", 4)
		reagents.add_reagent("food_poisoning", 1)
		bitesize = 3
	satisfaction = -4

/obj/item/weapon/reagent_containers/food/snacks/rawfish/salmon
	name = "raw salmon"
	desc = "A fresh salmon. Should probably cook it first."
	icon_state = "salmon"

/obj/item/weapon/reagent_containers/food/snacks/rawfish/cod
	name = "raw cod"
	desc = "A fresh cod salmon. Should probably cook it first."
	icon_state = "cod"
	rotten_icon_state = "rotten_cod"
	rots = TRUE
	New()
		..()
		reagents.add_reagent("protein", 2)
	satisfaction = -6
/obj/item/weapon/reagent_containers/food/snacks/rawfish/cod/salted
	name = "salted cod"
	desc = "A piece of salted cod."
	icon_state = "salted_cod"
	rotten_icon_state = "salted_cod"
	rots = FALSE
	rotten = FALSE
	decay = 0
	New()
		..()
		reagents.remove_reagent("food_poisoning",1)
	satisfaction = 4
/obj/item/weapon/reagent_containers/food/snacks/rawfish/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (!roasted && !istype(src,/obj/item/weapon/reagent_containers/food/snacks/rawfish/cod) && !rotten && (istype(W,/obj/item/weapon/attachment/bayonet) || is_tool(W, TOOL_KNIFE) || is_tool(W, TOOL_HATCHET)))
		for (var/i=1, i<=3, i++)
			new /obj/item/weapon/reagent_containers/food/snacks/fishfillet(src)
		to_chat(user, "You cut the fish into thin fillets.")
		qdel(src)
	else
		..()

/obj/item/weapon/reagent_containers/food/snacks/rawfish/salmon/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (!roasted && !rotten && (istype(W,/obj/item/weapon/attachment/bayonet) || is_tool(W, TOOL_KNIFE) || is_tool(W, TOOL_HATCHET)))
		for (var/i=1, i<=3, i++)
			new /obj/item/weapon/reagent_containers/food/snacks/salmonfillet(src)
		to_chat(user, "You cut the salmon into thin fillets.")
		qdel(src)
	else
		..()

/obj/item/weapon/reagent_containers/food/snacks/rawcrab
	food_toxin_origin = "raw crab, may be caught contaminated"
	name = "crab meat"
	desc = "Fresh crab meat. Looks tasty."
	icon_state = "raw_crabmeat"
	health = 180
	filling_color = "#7F0000"
	center_of_mass = list("x"=16, "y"=14)
	raw = TRUE
	rotten_icon_state = "rotraw_crabmeat"
	// Roasted art adapted from Pocket Stronghold 13; see the DMI's LICENSE.md.
	roasted_icon = 'icons/obj/food/pocket_stronghold_food.dmi'
	roasted_icon_state = "crab_meat_roasted"
	roasted_rotten_icon_state = "food_ruined"
	rots = TRUE
	non_vegetarian = TRUE
	satisfaction = -10
	New()
		..()
		reagents.add_reagent("protein", 4)
		reagents.add_reagent("food_poisoning", 1)
		bitesize = 3

/obj/item/weapon/reagent_containers/food/snacks/rawlobster
	food_toxin_origin = "raw lobster, may be caught contaminated"
	name = "lobster"
	desc = "A fresh lobster. Yum!"
	icon_state = "lobster_raw"
	health = 180
	filling_color = "#7F0000"
	center_of_mass = list("x"=16, "y"=14)
	raw = TRUE
	rotten_icon_state = "lobster_rottenraw"
	rots = TRUE
	non_vegetarian = TRUE
	satisfaction = -10
	New()
		..()
		reagents.add_reagent("protein", 4)
		reagents.add_reagent("food_poisoning", 1)
		bitesize = 3

/obj/item/weapon/reagent_containers/food/snacks/rawlobster/boiled
	name = "boiled lobster"
	desc = "A boiled lobster. Looks very tasty."
	icon_state = "lobster_boiled"
	health = 180
	filling_color = "#7F0000"
	center_of_mass = list("x"=16, "y"=14)
	raw = FALSE
	rotten_icon_state = "lobster_rottenboiled"
	rots = TRUE
	non_vegetarian = TRUE
	satisfaction = 25
	New()
		..()
		reagents.remove_reagent("food_poisoning")

/obj/item/weapon/reagent_containers/food/snacks/cockroach
	food_toxin_origin = "cockroach"
	name = "cockroach"
	desc = "A dead cockroach. No, please don't make me eat it..."
	icon_state = "cockroach"
	rotten_icon_state = "rotten_cockroach"
	filling_color = "#773B00"
	raw = TRUE
	disgusting = TRUE
	non_vegetarian = TRUE
	satisfaction = -20
	rots = TRUE
	New()
		..()
		reagents.add_reagent("protein", 1)
		reagents.add_reagent("food_poisoning", 1)
		bitesize = 3

/obj/item/weapon/reagent_containers/food/snacks/octopus
	food_toxin_origin = "raw octopus, may be caught contaminated"
	name = "octopus"
	desc = "A fresh octopus. Yum!"
	icon_state = "purple_octopus"
	filling_color = "#7F0000"
	center_of_mass = list("x"=16, "y"=14)
	raw = TRUE
	rotten_icon_state = "octopus_rotten"
	rots = TRUE
	non_vegetarian = TRUE
	satisfaction = -10
	dried_type = /obj/item/weapon/reagent_containers/food/snacks/octopus/dried
	dry_size = 7
	New()
		..()
		icon_state = pick("purple_octopus", "red_octopus")
		reagents.add_reagent("protein", 1)
		reagents.add_reagent("nutriment", 5, list("seafood"=3))
		reagents.add_reagent("food_poisoning", pick(0,1,1,2)) //25% chance not poison, 50% poison, 25% double poison

/obj/item/weapon/reagent_containers/food/snacks/octopus/dried
	icon = 'icons/obj/food/dryed.dmi'
	name = "dried octopus rings"
	desc = "Good snack, where to get a beer?"
	filling_color = "#9b5a1d"
	center_of_mass = list("x"=16, "y"=16)
	rots = FALSE
	raw = FALSE
	dried_type = null
	satisfaction = 9
	biteamount = 6
	New()
		..()
		icon_state = "octopus_rings"
		reagents.del_reagent("food_poisoning")
		decay *= SEAFOOD_DRY_MODIFIER

/obj/item/weapon/reagent_containers/food/snacks/cracked_shellfish
	food_toxin_origin = "raw shellfish, may be caught contaminated"
	name = "cracked shellfish"
	desc = "Fresh shellfish, cracked open with a knife."
	icon_state = "cracked_shellfish"
	health = 30
	filling_color = "#7F0000"
	raw = TRUE
	rotten_icon_state = "cracked_shellfish_rotten"
	rots = TRUE
	non_vegetarian = TRUE
	satisfaction = -4
	decay = 5*600
	New()
		..()
		reagents.add_reagent("protein", 1)
		reagents.add_reagent("food_poisoning", 1)
		bitesize = 1

/obj/item/weapon/reagent_containers/food/snacks/animalfat
	name = "animal fat"
	desc = "Fresh, raw animal fat. It spoils quickly: grind it into a container for lard, then boil the lard in a pot on a fire to render fat oil that keeps."
	icon_state = "animalfat"
	health = 100
	filling_color = "#FFF783"
	raw = TRUE
	rotten_icon_state = "rottenanimalfat"
	rots = TRUE
	non_vegetarian = TRUE
	disgusting = TRUE
	decay = 5*600
	New()
		..()
		reagents.add_reagent("lard", 10)
		bitesize = 3
	satisfaction = -7 //Its disgusting raw,

/obj/item/shellfish
	name = "shellfish"
	desc = "A fresh, closed shellfish. You need a knife to open it."
	icon_state = "shellfish"
	icon = 'icons/obj/food/food.dmi'

	attackby(obj/item/I, mob/user)
		if (istype(I, /obj/item/weapon/attachment/bayonet) || is_tool(I, TOOL_KNIFE) || is_tool(I, TOOL_HATCHET))
			to_chat(user, "You crack open \the [src].")
			new /obj/item/weapon/reagent_containers/food/snacks/cracked_shellfish(user.loc)
			qdel(src)
			return
