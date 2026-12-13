/obj/structure/plant_pot
	name = "plant pot"
	icon = 'icons/obj/flora/plantpots.dmi'
	icon_state = null
	desc = "If you can see this, ping a @cotributor on the discord or a @sergeant"
	anchored = FALSE
	health = 20
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/planttype = null //saves immense amounts of time from copy-pasting
	var/plantverb = null //also saves time from the task of making sure its consistent across objects.
	var/mob/living/human/stored_unit = null
	var/protection_chance = 35 //odds of something hitting the src
	var/filled_type = null
	var/filled = FALSE
	var/potted_quinine = null	// quinine left in a potted cinchona; null means a whole plant
	var/potted_bitecount = 0
	var/list/potted_seed_strain = null

/// Asks user which plastic plant to make and finishes pot S with the chosen look.
/obj/structure/plant_pot/proc/finish_plastic_plant(obj/item/W, mob/user, obj/structure/plant_pot/S)
	var/list/designs = list("Plastic Tree", "Plastic Pine Tree", "Plastic Palm Tree", "Plastic Leaf Plant")
	var/choice = WWinput(user, "What type of plastic plant?", "Choose a plant type", null, designs + list("Cancel"))
	// A second click can answer after somebody filled this pot while the menu was open.
	var/obj/item/stack/material/plastic/P = W
	if (!(choice in designs) || QDELETED(src) || filled_type || filled || QDELETED(S) || QDELETED(P) || P.loc != user || !Adjacent(user) || !P.use(1))
		qdel(S)
		return
	if (choice == "Plastic Tree")
		S.icon_state = "[planttype]plastic1"
		S.desc = "A pot with a plastic, it won't fool anybody but it looks nice."

	if (choice == "Plastic Pine Tree")
		S.icon_state = "[planttype]plastic2"
		S.desc = "A pot with a plastic pine tree, it won't fool anybody but it looks nice."

	if (choice == "Plastic Palm Tree")
		S.icon_state = "[planttype]plastic3"
		S.desc = "A pot with a plastic palm tree, it won't fool anybody but it looks nice."

	if (choice == "Plastic Leaf Plant")
		S.icon_state = "[planttype]plastic4"
		S.desc = "A pot with a plastic leaf plant, it won't fool anybody but it looks nice."

	S.anchored = anchored
	S.filled_type = /obj/item/stack/material/plastic
	to_chat(user, "You finish moulding the plastic.")
	qdel(src)

/// Plants a cinchona W from user into the pot. Returns TRUE when handled.
/obj/structure/plant_pot/proc/plant_cinchona(obj/item/W, mob/user)
	if (filled_type || filled)
		to_chat(user, "<span class = 'warning'>You need to remove the current plant first with the trowel before you [plantverb] this.</span>")
		return TRUE
	to_chat(user, "You start [plantverb] the cinchona...")
	if (!do_after(user, 15, src))
		return FALSE
	// Another player can fill this pot while the action sleeps.
	if (QDELETED(src) || filled_type || filled || QDELETED(W) || W.loc != user)
		return TRUE
	to_chat(user, "You finish [plantverb] the cinchona.")
	icon = 'icons/obj/flora/filled_plantpots.dmi'
	icon_state = "[planttype]cinchona"
	desc = "A pot with a cinchona plant."
	record_potted_cinchona(W)
	qdel(W)
	return TRUE

/// Records the quinine and bite state of cinchona C planted in the pot.
/obj/structure/plant_pot/proc/record_potted_cinchona(obj/item/weapon/reagent_containers/food/snacks/grown/cinchona/C)
	filled_type = /obj/item/weapon/reagent_containers/food/snacks/grown/cinchona
	potted_quinine = C.reagents ? C.reagents.get_reagent_amount("quinine") : 0
	potted_bitecount = C.bitecount

/// Spends one held seed on a decorative plant and records its strain for trowel removal.
/obj/structure/plant_pot/proc/commit_potted_seed(obj/item/stack/farming/seeds/seed, mob/user, turf/site, decorated_type, container_name, design_suffix = "")
	if (QDELETED(src) || filled_type || filled || !site || loc != site || QDELETED(user) || user.incapacitated() || !Adjacent(user) || QDELETED(seed) || seed.loc != user || user.get_active_hand() != seed)
		return
	var/seed_name = seed.name
	var/seed_type = seed.type
	var/plant = seed.plant
	var/list/strain = list("radiation" = seed.radiation)
	for (var/field in crop_gene_fields())
		strain[field] = seed.vars[field]
	if (!seed.use(1))
		return
	var/obj/structure/plant_pot/replacement = new decorated_type(site)
	replacement.anchored = anchored
	replacement.icon_state = "[planttype][plant][design_suffix]"
	replacement.desc = "A [container_name] with a purely decorative [plant] plant."
	replacement.filled_type = seed_type
	replacement.potted_seed_strain = strain
	to_chat(user, "You finish [plantverb] the [seed_name]...")
	qdel(src)

// Trowel removal returns the potted plant as it went in: a partly eaten
// cinchona keeps only the quinine it had left (issue 6972).
/// Removes the planted plant from the pot and returns the item created, or null when empty.
/obj/structure/plant_pot/proc/remove_potted_plant()
	if (!filled_type)
		return null
	var/obj/item/P = new filled_type(loc)
	if (istype(P, /obj/item/weapon/reagent_containers/food/snacks/grown/cinchona) && !isnull(potted_quinine))
		var/obj/item/weapon/reagent_containers/food/snacks/grown/cinchona/C = P
		C.reagents.del_reagents()
		if (potted_quinine > 0)
			C.reagents.add_reagent("quinine", potted_quinine)
		C.bitecount = potted_bitecount
	if (istype(P, /obj/item/stack/farming/seeds) && islist(potted_seed_strain))
		var/obj/item/stack/farming/seeds/seed = P
		seed.radiation = potted_seed_strain["radiation"]
		for (var/field in crop_gene_fields())
			if (field in potted_seed_strain)
				seed.vars[field] = potted_seed_strain[field]
		seed.update_strain_name()
	return P

// Finishes a trowel choice only while the same pot and held tool are still available.
/obj/structure/plant_pot/proc/commit_trowel_design(choice, obj/item/tool, mob/user, turf/site, empty_type, decorated_type)
	if (!choice || QDELETED(src) || !site || loc != site || filled_type || QDELETED(user) || QDELETED(tool) || tool.loc != user || user.get_active_hand() != tool || !Adjacent(user) || user.incapacitated())
		return null
	var/emptying = choice == "Cancel & Empty Pot"
	if (emptying && !filled)
		return null
	var/replacement_type = emptying ? empty_type : decorated_type
	var/obj/structure/plant_pot/replacement = new replacement_type(site)
	replacement.anchored = anchored
	to_chat(user, emptying ? "You empty \the [src]." : "You finish refilling \the [src].")
	qdel(src)
	return emptying ? null : replacement

/// Sets the pot S to look like the chosen potted tree of planttype.
/proc/set_potted_tree_appearance(obj/structure/plant_pot/S, choice, planttype)
	if (choice == "Cherry Blossom Tree")
		S.icon_state = "[planttype]c"
		S.desc = "A pot with a cherry blossom tree."

	if (choice == "Small Fruit Tree")
		S.icon_state = "[planttype]a"
		S.desc = "A pot with an ornamental fruit tree."

	if (choice == "Bonsai Tree")
		S.icon_state = "[planttype]h"
		S.desc = "A pot with a bonsai minature tree."

	if (choice == "Small Cypress Tree")
		S.icon_state = "[planttype]f"
		S.desc = "A pot with a small cypress tree."

/// Sets the pot S to look like the chosen potted shrub of planttype.
/proc/set_potted_shrub_appearance(obj/structure/plant_pot/S, choice, planttype)
	if (choice == "Small Succulent")
		S.icon_state = "[planttype]d"
		S.desc = "A pot with a small, spiky succulent cacti."

	if (choice == "Rubber Plant")
		S.icon_state = "[planttype]g"
		S.desc = "A pot with a plant with wide rubbery leaves."

	if (choice == "Thin Stemmmed House Plant")
		S.icon_state = "[planttype]n"
		S.desc = "A pot with an ordinary thin stemmed house plant."

	if (choice == "Leafy Creeper")
		S.icon_state = "[planttype]i"
		S.desc = "A pot with a leafy creeper supported a wood stick-pole."

	if (choice == "Large Leafy Bush")
		S.icon_state = "[planttype]l"
		S.desc = "A pot with a large leafy bush."

/// Sets the pot S to look like the chosen potted flower of planttype.
/proc/set_potted_flower_appearance(obj/structure/plant_pot/S, choice, planttype, exotic_bouquet_suffix)
	if (choice == "Small Flower Bouquet")
		S.icon_state = "[planttype]b"
		S.desc = "A pot with a pretty bouquet of small flowers."

	if (choice == "Sunflower")
		S.icon_state = "[planttype]s"
		S.desc = "A pot with a sunflower."

	if (choice == "Purple Angel Trumpet")
		S.icon_state = "[planttype]v"
		S.desc = "A pot with a purple angel trumpet."

	if (choice == "Exotic Jungle Plant Flower Bouquet")
		S.icon_state = "[planttype][exotic_bouquet_suffix]"
		S.desc = "A pot with an exotic bouquet of jungle flowers."

	if (choice == "Titan-Anum Corpse Flower")
		S.icon_state = "[planttype]j"
		S.desc = "A pot filled with very large and brightly colored titan anum flower spilling over the sides, flies come and go to its attractive aroma."

	if (choice == "Corpse Flower")
		S.icon_state = "[planttype]u"
		S.desc = "A pot filled with a corpse flower, flies come and go to its attractive aroma."

	if (choice == "Purple Hicynth")
		S.icon_state = "[planttype]e"
		S.desc = "A pot with a tall and aromatic purple hicynth stooped under the weight of its own bulbs."

	if (choice == "Carnivorous Pitcher Plant")
		S.icon_state = "[planttype]k"
		S.desc = "A pot with a hungry pitcher plant, inert; it will prefer to wait for its prey to arrive."

/* Clay Plant-Pots*/

/obj/structure/plant_pot/clay/light
	name = "light clay plant pot"
	desc = "light clay plant pot."
	icon_state = "plant_pot-06"
	planttype = "plant-05"
	plantverb = "potting"

/obj/structure/plant_pot/clay/light/filled
	icon = 'icons/obj/flora/filled_plantpots.dmi'

/obj/structure/plant_pot/clay/light/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/material/trowel))
		if (filled_type)
			to_chat(user, "You start removing the plant from the pot.")
			if (do_after(user, 15, src))
				remove_potted_plant()
				var/obj/structure/plant_pot/empty_pot = new /obj/structure/plant_pot/clay/light(loc)
				empty_pot.anchored = anchored
				qdel(src)
				return

		else
			var/turf/trowel_site = get_turf(src)
			var/empty_type = /obj/structure/plant_pot/clay/light
			var/decorated_type = /obj/structure/plant_pot/clay/light/filled
			to_chat(user, "You start refilling the pot using the trowel...")
			if (do_after(user, 15, src))
				var/choice = WWinput(user, "What type of potted plant?","Choose a plant type","Normal",list("Cancel & Empty Pot", "Trees", "Shrubs", "Flowers"))
				if (choice == "Cancel & Empty Pot")
					commit_trowel_design(choice, W, user, trowel_site, empty_type, decorated_type)
					return
				if (!choice)
					return

				if (choice == "Trees")
					var/choice1 = WWinput(user, "Which kind of Tree?","Trees","Types",list("Cherry Blossom Tree","Small Fruit Tree", "Bonsai Tree", "Small Cypress Tree", "Small Conifer Tree", "Cancel & Empty Pot"))
					var/obj/structure/plant_pot/S = commit_trowel_design(choice1, W, user, trowel_site, empty_type, decorated_type)
					if (!S)
						return

					set_potted_tree_appearance(S, choice1, planttype)
					if (choice1 == "Small Conifer Tree")
						S.icon_state = "[planttype]m"
						S.desc = "A pot with a small conifer tree."
					S.filled = TRUE
					return

				if (choice == "Shrubs")
					var/choice2 = WWinput(user, "Which kind of Shrub?","Shrubbery","Types",list("Leafy Plant","Small Succulent", "Rubber Plant", "Thin Stemmmed House Plant", "Thick Stemmed House Plant", "Leafy Creeper", "Large Leafy Bush", "Cancel & Empty Pot"))
					var/obj/structure/plant_pot/S = commit_trowel_design(choice2, W, user, trowel_site, empty_type, decorated_type)
					if (!S)
						return

					set_potted_shrub_appearance(S, choice2, planttype)

					if (choice2 == "Leafy Plant")
						S.icon_state = "[planttype]"
						S.desc = "A pot with a leafy plant."

					if (choice2 == "Thick Stemmed House Plant")
						S.icon_state = "[planttype]o"
						S.desc = "A pot with an ordinary thick stemmed house plant."

					S.filled = TRUE
					return

				if (choice == "Flowers")
					var/choice3 = WWinput(user, "Which kind of Flower?","Flowers","Types",list("Small Flower Bouquet", "Sunflower", "Purple Angel Trumpet", "Exotic Jungle Plant Flower Bouquet", "Titan-Anum Corpse Flower", "Corpse Flower", "Purple Hicynth", "Carnivorous Pitcher Plant", "Cancel & Empty Pot"))
					var/obj/structure/plant_pot/S = commit_trowel_design(choice3, W, user, trowel_site, empty_type, decorated_type)
					if (!S)
						return

					set_potted_flower_appearance(S, choice3, planttype, "b")
					S.filled = TRUE
					return

	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/grown/cinchona) && plant_cinchona(W, user))
		return

	if (istype(W, /obj/item/stack/farming/seeds))
		var/obj/item/stack/farming/seeds/WS = W
		if (WS.plant in list("peyote", "poppy", "bamboo", "coffee", "grapes", "apple", "orange", "lime", "lemon", "cherry", "apricot"))
			if (filled_type || filled)
				to_chat(user, "<span class = 'warning'>You need to remove the current plant first with the trowel before you [plantverb] this.</span>")
				return

			var/turf/site = get_turf(src)
			to_chat(user, "You start [plantverb] the [WS.name]...")
			if (do_after(user, 15, src))
				commit_potted_seed(WS, user, site, /obj/structure/plant_pot/clay/light/filled, "pot")
				return

	if (istype(W, /obj/item/stack/material/plastic))
		if (filled_type || filled)
			to_chat(user, "<span class = 'warning'>You need to remove the current plant first with the trowel before you [plantverb] this.</span>")
			return

		to_chat(user, "You start to mould the plastic into a plant shape...")
		if (do_after(user, 15, src))
			var/obj/structure/plant_pot/clay/light/filled/S = new /obj/structure/plant_pot/clay/light/filled(loc)
			finish_plastic_plant(W, user, S)
			return
	..()

/* Clay Planters*/

/obj/structure/plant_pot/medium_planter/clay/yellow
	name = "medium sized yellow clay planter"
	desc = "medium sized, yellow clay planter."
	icon_state = "plant_pot-03"
	planttype = "plant-03"
	plantverb = "planting"

/obj/structure/plant_pot/medium_planter/clay/yellow/filled
	icon = 'icons/obj/flora/filled_plantpots.dmi'

/obj/structure/plant_pot/medium_planter/clay/yellow/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/material/trowel))
		if (filled_type)
			to_chat(user, "You start removing the plant from the planter.")
			if (do_after(user, 15, src))
				remove_potted_plant()
				var/obj/structure/plant_pot/empty_pot = new /obj/structure/plant_pot/medium_planter/clay/yellow(loc)
				empty_pot.anchored = anchored
				qdel(src)
				return

		else
			var/turf/trowel_site = get_turf(src)
			var/empty_type = /obj/structure/plant_pot/medium_planter/clay/yellow
			var/decorated_type = /obj/structure/plant_pot/medium_planter/clay/yellow/filled
			to_chat(user, "You start refilling the planter using the trowel...")
			if (do_after(user, 15, src))
				var/choice = WWinput(user, "What type of potted plant?","Choose a plant type","Normal",list("Cancel & Empty Pot", "Trees", "Shrubs", "Flowers", "Rocks"))
				if (choice == "Cancel & Empty Pot")
					commit_trowel_design(choice, W, user, trowel_site, empty_type, decorated_type)
					return
				if (!choice)
					return

				if (choice == "Trees")
					var/choice1 = WWinput(user, "Which kind of Tree?","Trees","Types",list("Cherry Blossom Tree","Small Fruit Tree", "Bonsai Tree", "Small Cypress Tree", "Large Cypress Tree", "Cancel & Empty Pot"))
					var/obj/structure/plant_pot/S = commit_trowel_design(choice1, W, user, trowel_site, empty_type, decorated_type)
					if (!S)
						return

					set_potted_tree_appearance(S, choice1, planttype)
					if (choice1 == "Large Cypress Tree")
						S.icon_state = "[planttype]r"
						S.desc = "A pot with a large cypress tree."
					S.filled = TRUE
					return

				if (choice == "Shrubs")
					var/choice2 = WWinput(user, "Which kind of Shrub?","Shrubbery","Types",list("Small Succulent", "Apple Topiary Bush", "Rubber Plant", "Thin Stemmmed House Plant", "Leafy Creeper", "Large Leafy Bush", "Large Jungle Bush", "Cancel & Empty Pot"))
					var/obj/structure/plant_pot/S = commit_trowel_design(choice2, W, user, trowel_site, empty_type, decorated_type)
					if (!S)
						return

					set_potted_shrub_appearance(S, choice2, planttype)

					if (choice2 == "Apple Topiary Bush")
						S.icon_state = "[planttype]applebush"
						S.desc = "A pot with a topiary bush in the shape of an apple."

					if (choice2 == "Large Jungle Bush")
						S.icon_state = "[planttype]q"
						S.desc = "A pot with a large jungle bush."
					S.filled = TRUE
					return

				if (choice == "Flowers")
					var/choice3 = WWinput(user, "Which kind of Flower?","Flowers","Types",list("Small Flower Bouquet", "Sunflower", "Purple Angel Trumpet", "Exotic Jungle Plant Flower Bouquet", "Flower Bush", "Titan-Anum Corpse Flower", "Corpse Flower", "Purple Hicynth", "Carnivorous Pitcher Plant", "Cancel & Empty Pot"))
					var/obj/structure/plant_pot/S = commit_trowel_design(choice3, W, user, trowel_site, empty_type, decorated_type)
					if (!S)
						return

					if (choice3 == "Flower Bush")
						S.icon_state = "[planttype]t"
						S.desc = "A pot with a flower bush."
					else
						set_potted_flower_appearance(S, choice3, planttype, "p")
					S.filled = TRUE
					return

				if (choice == "Rocks")
					var/choice4 = WWinput(user, "Which kind of Rock?","Rocks","Types",list("Solitary Rock", "Cancel & Empty Pot"))
					var/obj/structure/plant_pot/S = commit_trowel_design(choice4, W, user, trowel_site, empty_type, decorated_type)
					if (!S)
						return

					if (choice4 == "Solitary Rock")
						S.icon_state = "[planttype]rock"
						S.desc = "A pot with a solitary grey rock."
					S.filled = TRUE
					return

	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/grown/cinchona) && plant_cinchona(W, user))
		return

	if (istype(W, /obj/item/stack/farming/seeds))
		var/obj/item/stack/farming/seeds/WS = W
		if (WS.plant in list("peyote", "poppy", "bamboo", "coffee", "grapes", "apple", "orange", "lime", "lemon", "cherry", "apricot", "olives", "coconut", "pumpkin", "banana"))
			if (filled_type || filled)
				to_chat(user, "<span class = 'warning'>You need to remove the current plant first with the trowel before you [plantverb] this.</span>")
				return

			var/turf/site = get_turf(src)
			to_chat(user, "You start [plantverb] the [WS.name]...")
			if (do_after(user, 15, src))
				var/design
				if (WS?.plant == "coconut")
					design = WWinput(user, "What type of plant?", "Choose a plant type", null, list("Decorative Coconut Tree", "Wavy Coconut Tree", "Cancel"))
					if (design != "Decorative Coconut Tree" && design != "Wavy Coconut Tree")
						return
				commit_potted_seed(WS, user, site, /obj/structure/plant_pot/medium_planter/clay/yellow/filled, "planter", design == "Wavy Coconut Tree" ? "2" : "")
				return

	if (istype(W, /obj/item/stack/material/plastic))
		if (filled_type || filled)
			to_chat(user, "<span class = 'warning'>You need to remove the current plant first with the trowel before you [plantverb] this.</span>")
			return

		to_chat(user, "You start to mould the plastic into a plant shape...")
		if (do_after(user, 15, src))
			var/obj/structure/plant_pot/medium_planter/clay/yellow/filled/S = new /obj/structure/plant_pot/medium_planter/clay/yellow/filled(loc)
			finish_plastic_plant(W, user, S)
			return
	..()

/*
- to-do wishlist: 1.get some code to replace corpse flower & pitcher plant with realised potted plants that do the real thing against flies, mosquitos, mice and insects
- 2.exotic realised plants might need some exclusive resource from jungle biomes or where appropriate
- 3.potted plant climatization on continents, generalised on general maps
- potted plant climatization cont: allowed under a glass roof or something detrimental will happen to it to encourage greenhouses/exhibitions.
- 4. potted plant harvests for cinchona, greenhousing (see point 3)
- 5. A soil variant the previous points will rely upon closer to ye olde farming
- 6.bees
- bees cont: can react to potted plants if more realisation is brought in as a substitute to natural wild.dm structures
*/


/obj/structure/plant_pot/attackby(obj/O as obj, mob/living/human/user as mob)
	if (is_tool(O, TOOL_WRENCH))
		toggle_anchor(user)
	else if (is_tool(O, TOOL_HAMMER) || istype(O,/obj/item/weapon/hammer/modern))
		playsound(loc, 'sound/weapons/smash.ogg', 75, 1)
		to_chat(user, "<span class='notice'>You begin smashing apart \the [src].</span>")
		if (do_after(user,25,src))
			to_chat(user, "<span class='notice'>You smash apart \the [src].</span>")
			new /obj/item/weapon/clayshards(loc)
			qdel(src)

/obj/structure/plant_pot/attackby(obj/item/W as obj, mob/user as mob)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	switch(W.damtype)
		if ("fire")
			health -= W.force * TRUE
		if ("brute")
			health -= W.force * 0.20
	playsound(get_turf(src), 'sound/weapons/smash.ogg', 100)
	user.do_attack_animation(src)
	try_destroy()
	..()

/* imported*/

/obj/structure/plant_pot/fire_act(temperature)
	if (prob(35 * (temperature/500)))
		visible_message("<span class = 'warning'>[src] is damaged by the fire and breaks apart!.</span>")
		qdel(src)

/obj/structure/plant_pot/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (istype(mover, /obj/item/projectile))
		return prob(100-protection_chance)
	else
		return FALSE

/obj/structure/plant_pot/bullet_act(var/obj/item/projectile/proj)
	health -= proj.damage/3
	visible_message("<span class='warning'>\The [src] is hit by \the [proj.name]!</span>")
	try_destroy()

/obj/structure/plant_pot/on_break()
	if (stored_unit)
		release_stored()

/obj/structure/plant_pot/attack_hand(mob/user as mob)
	if (stored_unit)
		if (user == stored_unit)
			release_stored()
	else
		..()

/// Releases the unit stored in the pot back onto the pot's turf.
/obj/structure/plant_pot/proc/release_stored()
	if (stored_unit)
		if (stored_unit.client)
			stored_unit.client.eye = stored_unit.client.mob
			stored_unit.client.perspective = MOB_PERSPECTIVE
			stored_unit.forceMove(get_turf(src))
			stored_unit = null
			return
