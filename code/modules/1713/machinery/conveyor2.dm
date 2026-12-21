//conveyor2 is pretty much like the original, except it supports corners, but not diverters.
//note that corner pieces transfer stuff clockwise when running forward, and anti-clockwise backwards.

// Belts and switches find each other through these lists, not the object loop.
// A belt is on the object loop only while it runs; switches never are.
var/list/conveyor_belt_registry = null
var/list/conveyor_switch_registry = null

/// Returns every conveyor belt in the world.
/proc/conveyor_belts()
	if (!conveyor_belt_registry)
		conveyor_belt_registry = list()
	return conveyor_belt_registry

/// Returns every conveyor switch in the world.
/proc/conveyor_switches()
	if (!conveyor_switch_registry)
		conveyor_switch_registry = list()
	return conveyor_switch_registry

/obj/machinery/conveyor
	icon = 'icons/obj/recycling.dmi'
	icon_state = "conveyor0"
	name = "conveyor belt"
	desc = "A conveyor belt."
	layer = 2.9			// so they appear under stuff
	anchored = 1
	var/operating = 0	// 1 if running forward, -1 if backwards, 0 if off
	var/operable = 1	// true if can operate (no broken segments in this belt run)
	var/forwards		// this is the default (forward) direction, set by the map dir
	var/backwards		// hopefully self-explanatory
	var/movedir			// the actual direction to move stuff in

	var/id = ""			// the control ID	- must match controller ID
	// Machinery saves only these fields. The run state is kept so a running
	// line resumes after a reload; belt directions are derived from dir.
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;id;operating"

/obj/machinery/conveyor/New(loc, newdir, on = 0)
	..()
	conveyor_belts()
	conveyor_belt_registry |= src
	if(newdir)
		set_dir(newdir)

	set_belt_dirs()

	if(on)
		operating = 1
		setmove()

// Forward and backward movement follow the facing. Corner pieces carry
// clockwise when running forward.
/// Sets the forward and backward directions of the belt from its dir.
/obj/machinery/conveyor/proc/set_belt_dirs()
	if(dir & (dir-1)) // Diagonal. Forwards is *away* from dir, curving to the right.
		forwards = turn(dir, 135)
		backwards = turn(dir, 45)
	else
		forwards = dir
		backwards = turn(dir, 180)

// Load constructs the belt before the saved dir is applied, so the
// constructor saw the default facing. Rederive directions from the saved dir.
/obj/machinery/conveyor/after_load()
	. = ..()
	set_belt_dirs()
	if(operating != 1 && operating != -1)
		operating = 0
	setmove()

/obj/machinery/conveyor/Destroy()
	processing_objects -= src
	LAZYREMOVE(conveyor_belt_registry, src)
	..()

/// Sets the belt's movement direction from its operating state.
/obj/machinery/conveyor/proc/setmove()
	if(operating == 1)
		movedir = forwards
	else if(operating == -1)
		movedir = backwards
	else
		operating = 0
		movedir = 0
	update()
	// Only a running belt has anything to move each tick.
	if (movedir && !QDELETED(src))
		processing_objects |= src
	else
		processing_objects -= src

// A belt placed on a line takes the run state of its linked switch. Linked
// switches share one position, so the first one found speaks for the line.
/// Copies the position of the switch with the same id to this belt.
/obj/machinery/conveyor/proc/sync_with_switch()
	if(!id)
		return
	for(var/obj/machinery/conveyor_switch/S in conveyor_switches())
		if(S.id == id)
			operating = S.position
			setmove()
			return

/// Updates the belt's icon and movement from its state.
/obj/machinery/conveyor/proc/update()
	if(!operable)
		icon_state = "conveyor-broken"
		operating = 0
		return
	icon_state = "conveyor[operating]"

// A stopped or broken belt leaves the object loop; setmove() brings it back.
/obj/machinery/conveyor/process_interval(configured_seconds)
	if (!operating || !movedir)
		return PROCESS_KILL
	return ..()

	// machine process
	// move items to the target location
/obj/machinery/conveyor/process()
	if(!loc)
		return
	if(operating == 0 || !movedir)
		return
	// Keep this tick's snapshot only until its delayed movement finishes.
	// Only what lies on the belt's own storey: not who walks the floor over it.
	var/list/affecting = storey_contents(loc, src) - src
	if(!affecting.len)
		return
	spawn(1)	// slight delay to prevent infinite propagation due to map order	//TODO: please no spawn() in process(). It's a very bad idea
		var/items_moved = 0
		for(var/atom/movable/A in affecting)
			if(!A.anchored)
				if(A.loc == src.loc) // prevents the object from being affected if it's not currently here.
					step(A,movedir)
					items_moved++
			if(items_moved >= 10)
				break

// attack with item, place item on conveyor
/obj/machinery/conveyor/attackby(obj/item/I, mob/user, params)
	if(is_tool(I, TOOL_CROWBAR))
		if(operable)
			var/obj/item/conveyor_construct/C = new/obj/item/conveyor_construct(src.loc)
			C.id = id
			transfer_fingerprints_to(C)
		to_chat(user, "<span class='notice'>You remove the conveyor belt.</span>")
		qdel(src)
		return

	var/mob/living/carrier = user
	if (!istype(carrier) || I.loc != carrier || !carrier.item_is_in_hands(I))
		return
	// Move the selected item straight to the belt, not via the worker's tile.
	if (carrier.canUnEquip(I))
		carrier.transfer_held_item_to(I, get_turf(src))
	return TRUE

// attack with hand, move pulled object onto conveyor
/obj/machinery/conveyor/attack_hand(mob/user)
	if(!user.canmove || user.restrained() || !user.pulling)
		return
	if(user.pulling.anchored)
		return
	if(user.pulling.loc != user.loc && get_dist(user, user.pulling) > 1)
		return
	if(ismob(user.pulling))
		var/mob/M = user.pulling
		M.stop_pulling()
		step(user.pulling, get_dir(user.pulling.loc, src))
		user.stop_pulling()
	else
		step(user.pulling, get_dir(user.pulling.loc, src))
		user.stop_pulling()
	return


// make the conveyor broken
// also propagate inoperability to any connected conveyor with the same ID
/// Marks the belt as broken and updates it and the belt ahead.
/obj/machinery/conveyor/proc/broken()
	operable = 0
	update()

	var/obj/machinery/conveyor/C = storey_locate(/obj/machinery/conveyor, get_step(src, dir), src)
	if(C)
		C.set_operable(dir, id, 0)

	C = storey_locate(/obj/machinery/conveyor, get_step(src, turn(dir,180)), src)
	if(C)
		C.set_operable(turn(dir,180), id, 0)


//set the operable var if ID matches, propagating in the given direction

/// Sets whether the belt is operable for the matching id, passing it on down the line.
/obj/machinery/conveyor/proc/set_operable(stepdir, match_id, op)

	if(id != match_id || operable == op)
		return
	operable = op

	update()
	var/obj/machinery/conveyor/C = storey_locate(/obj/machinery/conveyor, get_step(src, stepdir), src)
	if(C)
		C.set_operable(stepdir, id, op)

// the conveyor control switch
//
//

/obj/machinery/conveyor_switch

	name = "conveyor switch"
	desc = "A conveyor control switch."
	icon = 'icons/obj/recycling.dmi'
	icon_state = "switch-off"
	var/position = 0			// 0 off, -1 reverse, 1 forward
	var/last_pos = -1			// last direction setting
	var/convdir = 0 // reversible by default; one-way switches use 1 or -1
	var/operated = 1			// true if just operated

	var/id = "" 				// must match conveyor IDs to control them

	var/list/conveyors		// the list of conveyors that are controlled by this switch
	anchored = 1
	// Saved with the icon so a reloaded switch shows the state its belts run in.
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;id;position;last_pos;convdir"



/obj/machinery/conveyor_switch/New(loc, newid)
	..(loc)
	conveyor_switches()
	conveyor_switch_registry |= src
	if(!id)
		id = newid
	update()

	spawn(5)		// allow map load, then put the line in the switch's position
		if (!QDELETED(src))
			process()

/obj/machinery/conveyor_switch/Destroy()
	LAZYREMOVE(conveyor_switch_registry, src)
	return ..()

// update the icon depending on the position

// A reloaded switch reapplies its saved position to its belts once the load settles.
/obj/machinery/conveyor_switch/after_load()
	. = ..()
	if(position != 1 && position != -1)
		position = 0
	operated = 1
	update()
	addtimer(CALLBACK(src, PROC_REF(process)), 5)

/// Updates the switch's icon from its position.
/obj/machinery/conveyor_switch/proc/update()

	if(position<0)
		icon_state = "switch-rev"
	else if(position>0)
		icon_state = "switch-fwd"
	else
		icon_state = "switch-off"


// Applies a pending change of position to the linked belts. Called when the
// switch is flipped, placed or reloaded; switches are not on the object loop.

/obj/machinery/conveyor_switch/process()
	if(!operated)
		return
	operated = 0
	// refresh by id to include newly constructed conveyors
	conveyors = list()
	for(var/obj/machinery/conveyor/C in conveyor_belts())
		if(C.id == id)
			conveyors += C
	for(var/obj/machinery/conveyor/C in conveyors)
		C.operating = position
		C.setmove()

// attack with hand, switch position
/obj/machinery/conveyor_switch/attack_hand(mob/user)
	if(user.incapacitated())
		return

	playsound(user, 'sound/machines/Conveyor_switch.ogg', 100, TRUE)
	if(position == 0)
		if(last_pos < 0)
			position = 1
			last_pos = 0
		else
			position = -1
			last_pos = 0
	else
		last_pos = position
		position = 0


	operated = 1
	update()

	// find any switches with same id as this one, and set their positions to match us
	for(var/obj/machinery/conveyor_switch/S in conveyor_switches())
		if(S.id == src.id)
			S.position = position
			S.update()
	process() // the belts follow at once


/obj/machinery/conveyor_switch/attackby(obj/item/I, mob/user, params)
	if(is_tool(I, TOOL_CROWBAR))
		var/obj/item/conveyor_switch_construct/C = new/obj/item/conveyor_switch_construct(src.loc)
		C.id = id
		if(istype(src, /obj/machinery/conveyor_switch/oneway))
			C.convdir = convdir
		transfer_fingerprints_to(C)
		to_chat(user, "<span class='notice'>You detach the conveyor switch.</span>")
		qdel(src)
		return TRUE
	return ..()

/obj/machinery/conveyor_switch/oneway
	convdir = 1
	desc = "A conveyor control switch. It appears to only go in one direction."

// attack with hand, switch position
/obj/machinery/conveyor_switch/oneway/attack_hand(mob/user)
	if(user.incapacitated())
		return
	playsound(user, 'sound/machines/Conveyor_switch.ogg', 100, TRUE)
	if(position == 0)
		position = convdir
	else
		position = 0

	operated = 1
	update()

	// find any switches with same id as this one, and set their positions to match us
	for(var/obj/machinery/conveyor_switch/S in conveyor_switches())
		if(S.id == src.id)
			S.position = position
			S.update()
	process() // the belts follow at once


//
// CONVEYOR CONSTRUCTION STARTS HERE
//

/obj/item/conveyor_construct
	icon = 'icons/obj/recycling.dmi'
	icon_state = "conveyor0"
	name = "conveyor belt assembly"
	desc = "A conveyor belt assembly."
	w_class = ITEM_SIZE_LARGE
	var/id = "" //inherited by the belt

/obj/item/conveyor_construct/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/conveyor_switch_construct))
		to_chat(user, "<span class='notice'>You link the switch to the conveyor belt assembly.</span>")
		var/obj/item/conveyor_switch_construct/C = I
		id = C.id
		return TRUE
	return ..()

/obj/item/conveyor_construct/afterattack(atom/A, mob/user, proximity)
	if(!proximity || user.incapacitated())
		return
	var/turf/T = get_turf(A)
	if(!T)
		return
	var/cdir = get_dir(T, user)
	if(!(cdir in cardinal) || T == user.loc)
		return
	for(var/obj/machinery/conveyor/CB in storey_contents(T, src))
		if(CB.dir == cdir || CB.dir == turn(cdir,180))
			return
		cdir |= CB.dir
		qdel(CB)
	var/obj/machinery/conveyor/C = new/obj/machinery/conveyor(T,cdir)
	C.id = id
	C.sync_with_switch()
	transfer_fingerprints_to(C)
	qdel(src)

/obj/item/conveyor_switch_construct
	name = "conveyor switch assembly"
	desc = "A conveyor control switch assembly."
	icon = 'icons/obj/recycling.dmi'
	icon_state = "switch-off"
	w_class = ITEM_SIZE_LARGE
	var/id = "" //inherited by the switch
	var/convdir = 0 // zero retains the behavior of a newly crafted assembly
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;id;convdir"

/obj/item/conveyor_switch_construct/New()
	..()
	if(!id)
		id = "[rand(100000, 999999)]"

/obj/item/conveyor_switch_construct/afterattack(atom/A, mob/user, proximity)
	if(!proximity || user.incapacitated())
		return
	var/turf/T = get_turf(A)
	if(!T)
		return
	var/found = 0
	for(var/obj/machinery/conveyor/C in view(user))
		if(C.id == src.id)
			found = 1
			break
	if(!found)
		to_chat(user, "<span class='notice'>The conveyor switch did not detect any linked conveyor belts in range.</span>")
		return
	var/obj/machinery/conveyor_switch/NC
	if(convdir == 1 || convdir == -1)
		NC = new /obj/machinery/conveyor_switch/oneway(T, id)
		NC.convdir = convdir
	else
		NC = new /obj/machinery/conveyor_switch(T, id)
	transfer_fingerprints_to(NC)
	qdel(src)
