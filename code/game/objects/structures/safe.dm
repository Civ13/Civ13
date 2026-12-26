/*
CONTAINS:
SAFES
FLOOR SAFES
*/

#define SAFE_DIAL_TIME 30

//SAFES
/obj/structure/safe
	needs_world_init = TRUE
	name = "safe"
	desc = "A huge chunk of metal with a dial embedded in it. Fine print on the dial reads \"Scarborough Arms - 2 tumbler safe, guaranteed thermite resistant, explosion resistant, and assistant resistant.\""
	icon = 'icons/obj/structures.dmi'
	icon_state = "safe"
	anchored = TRUE
	density = TRUE
	var/open = FALSE		//is the safe open?
	var/tumbler_1_pos	//the tumbler position- from FALSE to 72
	var/tumbler_1_open	//the tumbler position to open at- 0 to 72
	var/tumbler_2_pos
	var/tumbler_2_open
	var/dial = FALSE		//where is the dial pointing?
	var/space = FALSE		//the combined w_class of everything in the safe
	var/maxspace = 24	//the maximum combined w_class of stuff in the safe
	var/tmp/listen_time = 3000	//how long finding the combination with a stethoscope takes
	not_movable = FALSE
	not_disassemblable = TRUE

/obj/structure/safe/New()
	..()
	tumbler_1_pos = rand(0, 71)
	tumbler_1_open = rand(0, 71)

	tumbler_2_pos = rand(0, 71)
	tumbler_2_open = rand(0, 71)


/obj/structure/safe/initialize()
	for (var/obj/item/I in storey_contents(loc, src))
		if (space >= maxspace)
			return
		if (I.w_class + space <= maxspace)
			space += I.w_class
			I.loc = src


/// Checks whether both tumblers are at their open positions, giving audible hints to user if canhear is set.
/obj/structure/safe/proc/check_unlocked(mob/user as mob, canhear)
	if (user && canhear)
		if (tumbler_1_pos == tumbler_1_open)
			to_chat(user, "<span class='notice'>You hear a [pick("tonk", "krunk", "plunk")] from [src].</span>")
		if (tumbler_2_pos == tumbler_2_open)
			to_chat(user, "<span class='notice'>You hear a [pick("tink", "krink", "plink")] from [src].</span>")
	if (tumbler_1_pos == tumbler_1_open && tumbler_2_pos == tumbler_2_open)
		if (user) visible_message("<b>[pick("Spring", "Sprang", "Sproing", "Clunk", "Krunk")]!</b>")
		return TRUE
	return FALSE


/// Returns position moved by step along the 72-position dial, wrapping when stepping down.
/obj/structure/safe/proc/step_dial_position(position, step)
	position += step
	if (step < 0 && position < 0)
		return 71
	if (step > 0 && position > 71)
		return FALSE
	return position


/// Turns the dial by step for user, moving the tumblers it catches and giving sound feedback if canhear.
/obj/structure/safe/proc/turn_dial(mob/user, canhear, step)
	dial = step_dial_position(dial, step)
	// The dial picks up the first tumbler one position away, including across the wrap.
	if (dial != tumbler_1_pos - step && dial != tumbler_1_pos + 71 * step)
		return
	tumbler_1_pos = step_dial_position(tumbler_1_pos, step)
	if (canhear)
		to_chat(user, "<span class='notice'>You hear a [pick("clack", "scrape", "clank")] from [src].</span>")
	// The first tumbler picks up the second at a 37-position offset on the same 72-position dial.
	if (tumbler_1_pos == tumbler_2_pos - 37 * step || tumbler_1_pos == tumbler_2_pos + 35 * step)
		tumbler_2_pos = step_dial_position(tumbler_2_pos, step)
		if (canhear)
			to_chat(user, "<span class='notice'>You hear a [pick("click", "chink", "clink")] from [src].</span>")
	check_unlocked(user, canhear)


/obj/structure/safe/update_icon()
	if (open)
		icon_state = "[initial(icon_state)]-open"
	else
		icon_state = initial(icon_state)


/obj/structure/safe/attack_hand(mob/user as mob)
	ui_interact(user)

/// Returns the combination as its two dial readings, such as "115-260".
/obj/structure/safe/proc/combination()
	return "[tumbler_1_open * 5]-[tumbler_2_open * 5]"

/// Returns TRUE when text gives the safe's two dial readings, parted by a dash or spaces.
/obj/structure/safe/proc/is_combination(text)
	var/list/numbers = list()
	for (var/part in splittext(replacetext("[text]", " ", "-"), "-"))
		if (part != "")
			numbers += text2num(part)
	return numbers.len == 2 && numbers[1] == tumbler_1_open * 5 && numbers[2] == tumbler_2_open * 5

/// Dials the combination, so the door can be opened.
/obj/structure/safe/proc/dial_combination()
	tumbler_1_pos = tumbler_1_open
	tumbler_2_pos = tumbler_2_open
	dial = tumbler_2_open

/// Spins the dial, so a shut door needs the combination again.
/obj/structure/safe/proc/spin_dial()
	dial = rand(0, 71)
	tumbler_1_pos = (tumbler_1_open + rand(1, 71)) % 72
	tumbler_2_pos = rand(0, 71)

/// Returns TRUE when user holds a stethoscope to hear the tumblers with.
/obj/structure/safe/proc/hears_tumblers(mob/user)
	return istype(user.get_active_hand(), /obj/item/clothing/accessory/stethoscope) || istype(user.get_inactive_hand(), /obj/item/clothing/accessory/stethoscope)

/obj/structure/safe/ui_actions(ui_key)
	return list("open", "decrement", "increment", "retrieve", "combination", "listen", "spin")

/obj/structure/safe/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	var/list/rows = list(
		panel_row("Dial", dial * 5, buttons = list(panel_button("-", "decrement"), panel_button("+", "increment"))),
		panel_row("Door", open ? "Open" : "Shut", open ? "good" : "muted"))
	var/list/buttons = list(panel_button("[open ? "Close" : "Open"] the safe", "open"))
	var/list/notes = null
	var/list/forms = null
	if (open)
		rows += list(panel_row("Combination", combination()))
	else
		buttons += list(panel_button("Spin the dial", "spin"), panel_button("Listen to the tumblers", "listen"))
		notes = list("Spinning the dial locks a shut safe. With a stethoscope in your hand you can listen for the combination.")
		forms = list(panel_form("Combination", "combination", 1, list(panel_field("value", "Two numbers, as 90-215", "", "text")), "Dial"))
	var/list/sections = list(panel_section("Lock", notes = notes, rows = rows, buttons = buttons, forms = forms))
	if (open)
		var/list/items = list()
		for (var/i = contents.len, i>=1, i--)
			var/obj/item/P = contents[i]
			items += list(panel_item(P.name, buttons = list(panel_button("Take", "retrieve", "\ref[P]"))))
		sections += list(panel_section("Contents", items = items, empty = "The safe is empty."))
	open_panel(user, name, 380, 480, sections, ui = ui, force_open = force_open)


/obj/structure/safe/Topic(href, href_list)
	if (..())
		return
	if (!ishuman(usr) || usr.incapacitated() || usr.restrained() || !within_reach(src, usr))
		return
	var/mob/living/human/user = usr

	var/canhear = hears_tumblers(user)

	if (href_list["open"])
		if (check_unlocked())
			to_chat(user, "<span class='notice'>You [open ? "close" : "open"] [src].</span>")
			open = !open
			update_icon()
			updateUsrDialog()
			return
		else
			to_chat(user, "<span class='notice'>You can't [open ? "close" : "open"] [src], the lock is engaged!</span>")
			return

	if (href_list["decrement"] || href_list["increment"])
		turn_dial(user, canhear, href_list["decrement"] ? -1 : 1)
		updateUsrDialog()
		return

	if (href_list["combination"] && !open)
		if (!is_combination(href_list["combination"]))
			to_chat(user, SPAN_WARNING("You dial it, and the lock stays shut."))
		else if (do_after(user, SAFE_DIAL_TIME, src) && !QDELETED(src) && !QDELETED(user) && !user.incapacitated() && !user.restrained() && within_reach(src, user) && !open)
			dial_combination()
			to_chat(user, SPAN_NOTICE("You dial the combination and the lock clicks open."))
			updateUsrDialog()
		return

	if (href_list["listen"] && !open)
		if (!canhear)
			to_chat(user, SPAN_WARNING("Hold a stethoscope to hear the tumblers."))
			return
		user.visible_message(SPAN_WARNING("[user] holds a stethoscope to [src] and turns the dial slowly."), SPAN_NOTICE("You listen to [src] and turn the dial slowly."))
		if (do_after(user, listen_time, src) && !QDELETED(src) && !QDELETED(user) && !user.incapacitated() && !user.restrained() && within_reach(src, user) && !open && hears_tumblers(user))
			dial_combination()
			to_chat(user, SPAN_NOTICE("The lock clicks open. The combination is [combination()]."))
			updateUsrDialog()
		return

	if (href_list["spin"] && !open)
		spin_dial()
		to_chat(user, SPAN_NOTICE("You spin the dial and the lock catches."))
		updateUsrDialog()
		return

	if (href_list["retrieve"])
		var/obj/item/P = locate(href_list["retrieve"]) in src
		if (open)
			if (!QDELETED(P) && P.loc == src && within_reach(src, user))
				space -= P.w_class
				user.put_in_hands(P)
				updateUsrDialog()


/obj/structure/safe/attackby(obj/item/I as obj, mob/user as mob)
	if (open)
		if (I.w_class + space <= maxspace)
			var/mob/living/actor = user
			if (!istype(actor) || !actor.transfer_held_item_to(I, src))
				to_chat(user, SPAN_WARNING("You can't put [I] in [src]."))
				return
			space += I.w_class
			to_chat(user, "<span class='notice'>You put [I] in [src].</span>")
			updateUsrDialog()
			return
		else
			to_chat(user, "<span class='notice'>[I] won't fit in [src].</span>")
			return


obj/structure/safe/ex_act(severity)
	return

//FLOOR SAFES
/obj/structure/safe/floor
	name = "floor safe"
	icon_state = "floorsafe"
	density = FALSE
	level = TRUE	//underfloor
	layer = 2.5

/obj/structure/safe/floor/initialize()
	..()
	var/turf/T = loc
	if (istype(T) && !T.is_plating())
		hide(1)
	update_icon()

/obj/structure/safe/floor/hide()
	invisibility = 101

/obj/structure/safe/floor/hides_under_flooring()
	return TRUE

#undef SAFE_DIAL_TIME
