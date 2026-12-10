/obj/structure/converter
	name = "philosophers stone"
	desc = "DONT USE THIS!!! (Lead to Gold)"
	icon = 'icons/obj/structures.dmi'
	icon_state = "wood_pole1"
	var/idlesprite = "wood_pole1" //Icon when not full.
	var/activesprite = "impaledskull" //Icon when full.
	density = FALSE
	anchored = TRUE
	var/delay = 10 //Time to wait for the conversion to complete.
	var/input = /obj/item/stack/material/lead //Input material
	var/input1 = null //Optional second accepted input; null accepts only input
	var/inputamount = 1 //How much material is required
	var/output = /obj/item/stack/material/gold //Finished material
	var/outputamount = 1 //How much material is produced.
	var/actiontext = "magicify"
	var/activesound = null
	var/endsound = null
	var/filled = FALSE
	var/overlayed = FALSE //if it should display the item on the thing.
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/converter/attackby(obj/item/M as obj, mob/user as mob)
	if(!filled)
		if(istype(M, input) || (input1 && istype(M, input1)))
			if (!crafting_recipe_allowed(user, "[output]")) return
			if(M.amount >= inputamount)
				M.amount -= inputamount
				if(M.amount <= 0)
					qdel(M)
				to_chat(user, "<span class='notice'>You insert [inputamount] [M.name] into the [name]!</span>")
				visible_message("<span class='notice'>The [M.name] starts [actiontext]ing.</span>")
				icon_state = activesprite
				playsound(src,activesound,60,1)
				if(overlayed)
					load_overlay(M)
				filled = TRUE
				spawn(delay)
					visible_message("<span class='alert'>The [name] finishes [actiontext]ing.</span>")
					for(var/i=1,i<=outputamount,i++)
						new output(src.loc)
					icon_state = idlesprite
					if(overlayed)
						remove_overlay(M)
					playsound(src,endsound,60,1)
					filled = FALSE
			else
				to_chat(user, "<span class='alert'> You need to insert [inputamount] [M.name]! </span>")
		else if (is_tool(M, TOOL_HAMMER) || is_tool(M, TOOL_WRENCH))
			..()
			return
		else
			to_chat(user, "<span class='alert'> That is not the right resource! </span>")
			return
	/*else
		to_chat(user, "<span class='alert'> You empty the [name]. </span>")
		for(var/i=0,i<=inputamount,i++)
			new player_input(usr, src.loc, null, null, "text", null, FALSE)
		icon_state = idlesprite
		if(overlayed)
			remove_overlay(M)
		filled = FALSE*/

/obj/structure/converter/proc/remove_overlay()
	src.overlays = null

/obj/structure/converter/proc/load_overlay(var/obj/item/stack/material/A as obj)
	//remove all overlays
	remove_overlay()
	//add overlay
	src.overlays += icon(A.icon,A.icon_state)

/obj/structure/converter/tanning
	name = "tanning rack"
	desc = "Use a held stack of wet hides on the empty rack. Remove them by hand after 30 seconds, then treat the dry hides with tannin. Early removal cancels drying."
	icon = 'icons/obj/structures.dmi'
	icon_state = "drying_rack_empty"
	idlesprite = "drying_rack_empty"
	activesprite = "drying_rack_full"
	delay = 300
	input = /obj/item/stack/material/wethide
	input1 = null
	inputamount = 1
	output = /obj/item/stack/material/dryhide
	outputamount = 1
	actiontext = "dry"
	overlayed = FALSE
	var/tmp/drying_epoch = 0

/obj/structure/converter/tanning/persistence_runtime_var(key)
	// Derived appearance is rebuilt from saved contents, never imported as image data.
	return (key in list("drying_epoch", "filled", "overlays")) || ..()

/obj/structure/converter/tanning/update_icon()
	// The full-rack state has a baked-in hide. Use the empty frame and the
	// actual stored hide's appearance so wet and dry batches stay distinct.
	icon_state = idlesprite
	overlays.Cut()
	for (var/obj/item/stack/material/hide in contents)
		if (QDELETED(hide) || hide.amount < 1 || (!istype(hide, /obj/item/stack/material/wethide) && !istype(hide, /obj/item/stack/material/dryhide)))
			continue
		var/image/hide_overlay = image(icon = hide.icon, icon_state = hide.icon_state, dir = hide.dir)
		hide_overlay.color = hide.color
		overlays += hide_overlay
		break

/obj/structure/converter/tanning/Exited(atom/movable/AM, atom/new_loc)
	. = ..()
	update_icon()
	return .

/obj/structure/converter/tanning/attackby(obj/item/W, mob/living/user)
	if (istype(W, /obj/item/stack/material/wethide))
		if (!user.hide_research_allowed(TRUE) || QDELETED(src) || contents.len || !hide_worker_can_reach(user, W) || W.loc != user || !user.item_is_in_hands(W) || !isturf(loc) || !user.Adjacent(src))
			return TRUE
		var/obj/item/stack/material/wethide/hide = W
		if (hide.amount < 1 || hide.amount > hide.max_amount)
			return TRUE
		var/count = hide.amount
		var/turf/site = loc
		// Preserve the actual stack without exposing it to floor Crossed/merge hooks.
		if (!user.transfer_held_item_to(hide, src))
			to_chat(user, SPAN_WARNING("The hides could not be placed on the rack."))
			return TRUE
		if (QDELETED(src) || QDELETED(hide))
			return TRUE
		if (QDELETED(user) || !user.hide_research_allowed() || loc != site || !user.Adjacent(src) || user.stat != CONSCIOUS || !user.hide_worker_connected() || contents.len != 1 || hide.loc != src || hide.amount != count)
			if (hide.loc == src)
				if (!QDELETED(user))
					user.put_in_hands(hide) // Normal inventory API falls back to a safe turf.
				else
					hide.forceMove(site)
			return TRUE
		start_hide_drying(hide)
		return TRUE
	if (is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_WRENCH))
		return ..()
	to_chat(user, SPAN_WARNING("Only washed wet hides go on this rack."))
	return TRUE

/obj/structure/converter/tanning/proc/start_hide_drying(obj/item/stack/material/wethide/hide)
	if (QDELETED(src) || QDELETED(hide) || hide.loc != src || !isturf(loc))
		return FALSE
	drying_epoch++
	var/epoch = drying_epoch
	var/turf/site = loc
	var/count = hide.amount
	filled = TRUE
	update_icon()
	spawn(delay)
		finish_hide_drying(hide, count, epoch, site)
	return TRUE

/obj/structure/converter/tanning/proc/finish_hide_drying(obj/item/stack/material/wethide/hide, count, epoch, turf/site)
	if (QDELETED(src) || epoch != drying_epoch || !filled || loc != site || QDELETED(hide) || hide.loc != src || hide.amount != count || count < 1 || count > hide.max_amount)
		return FALSE
	filled = FALSE
	// No yield between payment and output. Each piece stays one piece.
	if (!hide.use(count))
		return FALSE
	new /obj/item/stack/material/dryhide(src, count, FALSE)
	update_icon()
	visible_message(SPAN_NOTICE("The hides on [src] have dried. Remove them and apply tannin."))
	return TRUE

/obj/structure/converter/tanning/attack_hand(mob/living/user)
	if (QDELETED(user) || user.stat != CONSCIOUS || !user.hide_worker_connected() || !user.Adjacent(src) || !isturf(loc))
		return
	release_hides()

/obj/structure/converter/tanning/proc/release_hides()
	drying_epoch++
	filled = FALSE
	var/turf/site = get_turf(src)
	if (site)
		for (var/obj/item/I in contents.Copy())
			I.forceMove(site)
	update_icon()

/obj/structure/converter/tanning/after_load()
	..()
	filled = FALSE
	// Saved contents are durable. A restored wet batch gets a fresh full delay.
	var/obj/item/stack/material/wethide/hide = locate() in contents
	if (hide)
		start_hide_drying(hide)
	update_icon()

/obj/structure/converter/tanning/Destroy()
	release_hides()
	return ..()

/obj/structure/converter/tanning/Del()
	release_hides()
	return ..()

/obj/structure/converter/retting_trough
	name = "retting trough"
	desc = "Use a stack of at least two raw flax or two hemp on the empty trough. A batch uses 30 water and produces one retted fabric after 25 seconds. Weaving must be available."
	icon = 'icons/obj/structures.dmi'
	icon_state = "retting_trough"
	idlesprite = "retting_trough"
	activesprite = "retting_trough_full"
	delay = 250
	input = /obj/item/stack/material/hemp
	input1 = /obj/item/stack/material/flax
	inputamount = 2
	output = /obj/item/stack/material/rettedfabric
	outputamount = 1
	actiontext = "soak"
	overlayed = FALSE

/obj/structure/converter/acid_bath
	name = "industrial acidic bath"
	desc = "Soaks man-made fibres over time into usuable material. It would not be big or deep enough to fit say... a human body inside."
	icon = 'icons/obj/structures.dmi'
	icon_state = "kevlar_trough"
	idlesprite = "kevlar_trough"
	activesprite = "kevlar_trough_full"
	delay = 250
	input = /obj/item/stack/material/rawkevlar
	inputamount = 1
	output = /obj/item/stack/material/preparedkevlar
	outputamount = 1
	actiontext = "soak"
	overlayed = FALSE

/obj/structure/converter/retting_trough/var/tmp/soak_timer

/obj/structure/converter/retting_trough/persistence_runtime_var(key)
	return key == "soak_timer" || ..()

/obj/structure/converter/retting_trough/Destroy()
	if (soak_timer)
		deltimer(soak_timer)
		soak_timer = null
	return ..()

// Water was paid immediately before this call. A full trough is the durable
// record of the paid fibre; only the queued callback is transient.
/obj/structure/converter/retting_trough/proc/load_retting_batch(obj/item/stack/fibre, mob/user)
	var/fibre_name = fibre.name
	fibre.use(inputamount)
	filled = TRUE
	icon_state = activesprite
	to_chat(user, SPAN_NOTICE("You put [inputamount] [fibre_name] in the trough to soak."))
	visible_message(SPAN_NOTICE("The [fibre_name] starts soaking in [src]."))
	queue_retting_batch()

/obj/structure/converter/retting_trough/after_load()
	..()
	icon_state = filled ? activesprite : idlesprite
	if (filled)
		queue_retting_batch()

// Both new work and loaded batches use the same completion path. On restart
// the already-paid batch gets a fresh soaking interval without charging again.
/obj/structure/converter/retting_trough/proc/queue_retting_batch(wait = delay)
	if (soak_timer || !filled)
		return
	soak_timer = addtimer(CALLBACK(src, PROC_REF(finish_retting_batch)), wait, TIMER_STOPPABLE)

/obj/structure/converter/retting_trough/proc/finish_retting_batch()
	soak_timer = null
	if (QDELETED(src) || !filled || !isturf(loc))
		return
	if (persistence_admission_blocked())
		queue_retting_batch(10)
		return
	filled = FALSE
	icon_state = idlesprite
	for (var/i = 1; i <= outputamount; i++)
		new output(loc)
	visible_message(SPAN_NOTICE("The fibre finishes soaking in [src]."))
