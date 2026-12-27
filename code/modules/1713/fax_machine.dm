// Fax machine: sends a facsimile of a written page down the telephone pole
// line to another fax machine, which prints it on its own blank paper.
//
// The copy follows the printing press rules (paperwork/copy.dm): only sheets
// that machine could copy are sent, and the original stays with the sender.
// Nothing ticks and nothing is registered globally: a send walks the pole line
// once (utility_line_stations in telex.dm).
#define FAX_PAPER_LIMIT 20
#define FAX_NUMBER_MIN 1000
#define FAX_NUMBER_MAX 9999
#define FAX_SCAN_TIME (5 SECONDS)
#define FAX_ANIMATION_TIME (2 SECONDS)

/obj/structure/fax_machine
	name = "fax machine"
	desc = "A telecopier wired to the telephone poles. Load blank paper to receive, power it with an adjacent cable, then use a written page on it and dial another fax machine's number on the same line."
	icon = 'icons/obj/fax_machine.dmi'
	icon_state = "fax"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 20
	var/fax_number = 0
	var/paper_sheets = 0
	var/tmp/busy = FALSE
	var/tmp/animation_until = 0
	var/tmp/animation_state = ""

/obj/structure/fax_machine/persistence_runtime_var(var_name)
	if (var_name in list("busy", "animation_until", "animation_state"))
		return TRUE
	return ..()

/obj/structure/fax_machine/after_load()
	..()
	// The live printing animation does not survive a restart.
	update_icon()

/obj/structure/fax_machine/on_runtime_spawn()
	..()
	if (!fax_number)
		fax_number = rand(FAX_NUMBER_MIN, FAX_NUMBER_MAX)

/obj/structure/fax_machine/examine(mob/user)
	..()
	to_chat(user, "Fax number: [fax_number]. Paper: [paper_sheets] of [FAX_PAPER_LIMIT] sheets.")

/obj/structure/fax_machine/update_icon()
	..()
	if (world.time < animation_until && animation_state)
		icon_state = animation_state
	else if (paper_sheets > 0)
		icon_state = "fax_paper"
	else
		icon_state = "fax"

/// Shows the given animation state on the fax machine for a short time.
/obj/structure/fax_machine/proc/animate_fax(state)
	animation_state = state
	animation_until = world.time + FAX_ANIMATION_TIME
	update_icon()
	addtimer(CALLBACK(src, PROC_REF(update_icon)), FAX_ANIMATION_TIME + 1)

/obj/structure/fax_machine/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)

/// Returns TRUE when the fax machine is anchored and draws power.
/obj/structure/fax_machine/proc/fax_powered()
	return !QDELETED(src) && anchored && isturf(loc) && draw_cable_power()

/// Returns TRUE when H is standing next to the machine and able to operate it.
/obj/structure/fax_machine/proc/fax_operator_ready(mob/living/human/H)
	return istype(H) && !QDELETED(src) && control_session(H) && !H.incapacitated() && H.can_use_hands() && isturf(H.loc) && H.z == z && within_reach(H, src)

/// Returns the list of anchored fax machines on the same line.
/obj/structure/fax_machine/proc/line_machines()
	var/list/machines = list()
	for (var/obj/structure/fax_machine/F in utility_line_stations(src, /obj/structure/fax_machine))
		if (!QDELETED(F) && F.anchored)
			machines += F
	return machines

/// Returns the fax machine on this line with the given number, or null.
/obj/structure/fax_machine/proc/line_machine(number)
	for (var/obj/structure/fax_machine/F in line_machines())
		if (F.fax_number == number)
			return F
	return null

/obj/structure/fax_machine/attack_hand(mob/living/human/H)
	if (!fax_operator_ready(H))
		return
	var/choice = player_input(H, "Fax number [fax_number]. Use a written page on the machine to send it. Drag an adjacent laid cable onto the machine to power it.", name, null, "anything", list("Set Number", "Cancel"), FALSE)
	if (choice == "Set Number" && fax_operator_ready(H))
		set_number(H)

/// Asks H for a new four digit fax number and sets it when it is valid and unused on the line.
/obj/structure/fax_machine/proc/set_number(mob/living/human/H)
	var/number = player_input(H, "Fax number ([FAX_NUMBER_MIN] to [FAX_NUMBER_MAX]):", name, fax_number, "num", null, TRUE)
	if (isnull(number) || !fax_operator_ready(H))
		return
	number = round(number)
	if (number < FAX_NUMBER_MIN || number > FAX_NUMBER_MAX)
		to_chat(H, SPAN_WARNING("A fax number has four digits."))
		return
	if (line_machine(number))
		to_chat(H, SPAN_WARNING("Another fax machine on this line already answers to [number]."))
		return
	fax_number = number
	to_chat(H, SPAN_NOTICE("This fax machine now answers to [fax_number]."))

/obj/structure/fax_machine/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/paper))
		var/obj/item/weapon/paper/P = W
		if (P.type == /obj/item/weapon/paper && !length(P.info) && !length(P.stamps) && isnull(P.document_record))
			load_paper(P, user)
		else
			send_fax(P, user)
		return
	return ..()

/// Loads blank paper P into the paper tray. Returns TRUE when it was loaded.
/obj/structure/fax_machine/proc/load_paper(obj/item/weapon/paper/P, mob/user)
	if (paper_sheets >= FAX_PAPER_LIMIT)
		to_chat(user, SPAN_WARNING("The paper tray is full."))
		return FALSE
	user.drop_from_inventory(P)
	qdel(P)
	paper_sheets++
	to_chat(user, SPAN_NOTICE("You load a blank sheet into \the [src]. It holds [paper_sheets] sheet\s."))
	update_icon()
	return TRUE

/// Sends a copy of paper original held by H to a dialled machine. Returns TRUE when the fax was sent.
/obj/structure/fax_machine/proc/send_fax(obj/item/weapon/paper/original, mob/living/human/H)
	var/expected_client = control_session(H)
	if (busy || !fax_operator_ready(H) || original.loc != H)
		return FALSE
	if (!fax_powered())
		to_chat(H, SPAN_WARNING("\The [src] has no power."))
		return FALSE
	var/list/snapshot = paper_document_copy_snapshot(original)
	if (!snapshot)
		to_chat(H, SPAN_WARNING("\The [src] cannot read that page."))
		return FALSE
	var/number = player_input(H, "Dial which fax number?", name, null, "num", null, TRUE)
	if (isnull(number) || !fax_operator_ready(H) || original.loc != H || !paper_document_copy_current(snapshot))
		return FALSE
	number = round(number)
	var/obj/structure/fax_machine/receiver = line_machine(number)
	if (!receiver || receiver == src)
		to_chat(H, SPAN_WARNING("No fax machine answers at [number] on this line."))
		return FALSE
	busy = TRUE
	animate_fax("fax_sending")
	visible_message(SPAN_NOTICE("[H] feeds a page into \the [src] and it starts to whine."))
	var/completed = do_after(H, FAX_SCAN_TIME, src)
	busy = FALSE
	if (!completed || QDELETED(src) || !paper_document_copy_actor_valid(H, expected_client, src) || original.loc != H || !paper_document_copy_current(snapshot))
		update_icon()
		return FALSE
	if (!fax_powered() || QDELETED(receiver) || receiver != line_machine(number))
		to_chat(H, SPAN_WARNING("The line dropped before the page went through."))
		update_icon()
		return FALSE
	var/result = receiver.receive_fax(snapshot, fax_number)
	switch (result)
		if ("printed")
			to_chat(H, SPAN_NOTICE("The fax went through to [number]. \The [src] hands your page back."))
			log_game("Fax: [key_name(H)] sent [original] from [fax_number] ([x],[y],[z]) to [number].")
		if ("no paper")
			to_chat(H, SPAN_WARNING("The machine at [number] answered but is out of paper."))
		else
			to_chat(H, SPAN_WARNING("The machine at [number] did not answer."))
	update_icon()
	return result == "printed"

// Returns "printed", "no paper" or "no answer".
/// Prints a received fax from snapshot. Returns a status text such as no answer or no paper on failure.
/obj/structure/fax_machine/proc/receive_fax(list/snapshot, from_number)
	if (!fax_powered() || !isturf(loc))
		return "no answer"
	if (paper_sheets <= 0)
		visible_message(SPAN_NOTICE("\The [src] beeps: out of paper."))
		return "no paper"
	var/obj/item/weapon/paper/result = paper_document_create_copy(snapshot)
	if (!result)
		return "no answer"
	if (QDELETED(src) || !isturf(loc))
		qdel(result)
		return "no answer"
	paper_sheets--
	result.loc = loc
	// A structured document keeps its own title, which its record validates.
	if (isnull(result.document_record))
		result.name = "fax: [result.name]"
	animate_fax("fax_receiving")
	playsound(loc, 'sound/machines/telegraph.ogg', 30)
	visible_message(SPAN_NOTICE("\The [src] prints a page from [from_number]."))
	return "printed"

#undef FAX_PAPER_LIMIT
#undef FAX_NUMBER_MIN
#undef FAX_NUMBER_MAX
#undef FAX_SCAN_TIME
#undef FAX_ANIMATION_TIME
