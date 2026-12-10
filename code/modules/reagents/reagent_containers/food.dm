#define CELLS 8
#define CELLSIZE (32/CELLS)

////////////////////////////////////////////////////////////////////////////////
/// Food.
////////////////////////////////////////////////////////////////////////////////
/obj/item/weapon/reagent_containers/food
	possible_transfer_amounts = null
	volume = 50 //Sets the default container amount for all food items.
	var/filling_color = "#FFFFFF" //Used by sandwiches.
	var/list/center_of_mass = list() // Used for table placement
	var/roasted = FALSE
	var/boiled = FALSE
	var/raw = FALSE
	var/decay = 0 //Decay time limit, in deciseconds. 0 means it doesn't decay.
	var/decaytimer = 0 //counter of decay
	var/satisfaction = 0
	var/disgusting = FALSE

	var/rots = FALSE
	var/rotten = FALSE
	var/rotten_icon_state = ""
	// Optional dedicated roasted art. Oven roasting uses it instead of the orange tint.
	var/roasted_icon = null
	var/roasted_icon_state = null
	var/roasted_rotten_icon_state = null // Must be in roasted_icon.
	// The decay chain that is current: a fresh food_decay() supersedes any
	// chain still waiting, so a rack or reload restart never ages food twice.
	var/tmp/decay_chain = 0

/obj/item/weapon/reagent_containers/food/New()
	..()
	if (decay > 0 && fertilizer_value <= 0) // fertilizer (manure, compost) never rots away
		food_decay()
	if (center_of_mass.len && !pixel_x && !pixel_y)
		pixel_x = rand(-6.0, 6) //Randomizes position
		pixel_y = rand(-6.0, 6)

/// Makes the food rotten, changing its name and icon and removing protein.
/obj/item/weapon/reagent_containers/food/proc/rot()
	if (rotten || !rots)
		return
	icon_state = rotten_icon_state
	name = "rotten [name]"
	if (reagents)
		reagents.remove_reagent("protein", 2)
		reagents.add_reagent("food_poisoning", 1)
		note_food_toxin("rotted while decaying")
	rotten = TRUE
	disgusting = TRUE
	satisfaction = -30
	// Rot no longer creates pests: mice, cockroaches and flies come from their own sources.


/// Schedules the food to decay over time, advancing its decay timer.
/obj/item/weapon/reagent_containers/food/proc/food_decay(chain = null)
	if (isnull(chain))
		chain = ++decay_chain
	spawn(rand(590,610)) //some spreading and randomness
		if (chain != decay_chain)
			return
		if (decay == 0 || fertilizer_value > 0)
			return
		if (istype(loc, /obj/structure/vending))
			food_decay(chain)
			return
		// Carried by a character kept away during an event (region_event.dm): its clock is stopped.
		if (!isturf(loc) && event_stash_holds(src))
			food_decay(chain)
			return
		else if (istype(loc, /obj/item/weapon/can))
			var/obj/item/weapon/can/C = loc
			if (!C.open)
				food_decay(chain)
				return
		if (civil_defence_rations_keep(loc)) // a sealed ration box (civil_defence.dm)
			food_decay(chain)
			return
		//temp until I put a continuing proc somewhere else like by the potatoes but i can't figure it right now because i have other stuff to do k thx bye.
		if(istype(src, /obj/item/weapon/reagent_containers/food/snacks/grown/potato))
			if (isturf(loc))
				if(prob(10))
					new/obj/item/weapon/reagent_containers/food/snacks/grown/greenpotato(src.loc)
					qdel(src)
					return
		var/decay_before = decaytimer
		if (istype(loc, /obj/structure/closet/fridge))
			var/obj/structure/closet/fridge/F = loc
			if (F.refrigeration_powered())
				decaytimer += 75 //much slower
			else
				decaytimer += 200 //unpowered fridge still better, than storage container
		else if (istype(loc, /obj/structure/closet/ice_house))
			var/obj/structure/closet/ice_house/IH = loc
			decaytimer += IH.is_cold() ? 50 : 300 // packed with snow it keeps food like a freezer
		else if (istype(loc, /obj/structure/closet/crate/freezer))
			decaytimer += 50 //to be readjusted according to gameplay, since freezers don't require power
		else if (istype(loc, /obj/item/weapon/storage/internal))
			decaytimer += storage_food_decay_step(loc) // a jar or pit keeps food longer (stone_age_storage.dm)
		else if (istype(loc, /obj/item/weapon/reagent_containers/glass/crock))
			decaytimer += crock_food_decay_step(src, loc) // potted food keeps in a closed crock (butter.dm)
		else if (isturf(loc) || istype(loc, /obj/structure/cutting_board)) // Exposed board food ages like loose food.
			decaytimer += 600
		else // Closed cans already returned above; opened cans age like ordinary storage.
			decaytimer += 300
		decaytimer = decay_before + cool_cellar_decay_step(src, decaytimer - decay_before) // a cellar keeps food cool (cool_cellars.dm)
		if (decaytimer >= decay)
			expire_food()
			return
		else if (decaytimer >= decay/2 && !rotten && rots)
			rot()
		food_decay(chain)

/// Removes food that has reached its decay limit.
/obj/item/weapon/reagent_containers/food/proc/expire_food()
	var/obj/item/weapon/can/can = loc
	if (istype(can) && can.stored?.Remove(src))
		if (!can.stored.len)
			can.name = "empty [can.brand]can"
		can.update_icon()
	qdel(src)

/obj/item/weapon/reagent_containers/food/afterattack(atom/A, mob/user, proximity, params)
	if (center_of_mass.len && proximity && params && istype(A, /obj/structure/table))
		//Places the item on a grid
		var/list/mouse_control = params2list(params)

		var/mouse_x = text2num(mouse_control["icon-x"])
		var/mouse_y = text2num(mouse_control["icon-y"])

		if (!isnum(mouse_x) || !isnum(mouse_y))
			return

		var/cell_x = max(0, min(CELLS-1, round(mouse_x/CELLSIZE)))
		var/cell_y = max(0, min(CELLS-1, round(mouse_y/CELLSIZE)))

		pixel_x = (CELLSIZE * (0.5 + cell_x)) - center_of_mass["x"]
		pixel_y = (CELLSIZE * (0.5 + cell_y)) - center_of_mass["y"]

#undef CELLS
#undef CELLSIZE
