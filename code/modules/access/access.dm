// ============================================================
// ID badges and door access (round maps with crews, such as a station)
// ------------------------------------------------------------
// A badge carries its holder's name, post and a list of access words. A door
// with req_access opens only for someone holding or wearing a badge with at
// least one of those words. Departments (crew_round/crew_roster.dm) declare
// the words their members and heads get; whenever the roster gives, takes
// away or moves a post, the member's badge is rewritten to match, so a head
// changes their own department's access just by assigning people.
//
// Access words are plain text chosen by the game ("engineering",
// "engineering_head", "maintenance", "eva", ...). The top department (the
// Captain) gets every word; the personnel department's head also gets
// "personnel", which lets them use the ID console.
// ============================================================

#define ACCESS_ICON 'icons/obj/structures/station_access.dmi'

/obj/structure/simple_door
	// Access words (access.dm): the door opens for a badge with any one of them.
	var/list/req_access = null

/datum/department
	// Access words for every member, and extra ones for its head (access.dm).
	var/list/access = null
	var/list/head_access = null

// ---------------------------------------------------------------- badges

/obj/item/weapon/id_badge
	name = "ID badge"
	desc = "A station ID badge. Door readers check the access written on its chip."
	icon = ACCESS_ICON
	icon_state = "id_badge"
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_ID | SLOT_BELT | SLOT_POCKET
	var/registered_name = null
	var/assignment = null
	var/department_colour = null
	var/list/access = list()
	// The mind this badge was registered to, so the roster can rewrite it.
	var/tmp/datum/mind/owner = null

/obj/item/weapon/id_badge/New()
	..()
	var/list/all = world_id_badges()
	all |= src

/obj/item/weapon/id_badge/Destroy()
	var/list/all = world_id_badges()
	all -= src
	owner = null
	return ..()

/// Every ID badge in the world, so the roster can rewrite badges wherever they lie.
/proc/world_id_badges()
	var/static/list/badges = list()
	return badges

/obj/item/weapon/id_badge/proc/refresh_look()
	overlays.Cut()
	if (department_colour)
		var/image/I = image(ACCESS_ICON, "id_badge_stripe")
		I.color = department_colour
		overlays += I
	name = registered_name ? "[registered_name]'s ID badge[assignment ? " ([assignment])" : ""]" : initial(name)
	if (ishuman(loc))
		var/mob/living/human/H = loc
		H.badge_changed() // recognition_badges.dm

/obj/item/weapon/id_badge/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	if (registered_name)
		to_chat(user, SPAN_NOTICE("Name: [registered_name]. Post: [assignment || "none"]."))

/// Writes holder, post, colour and access onto this badge.
/obj/item/weapon/id_badge/proc/register(datum/mind/M, new_name, new_assignment, colour, list/new_access)
	owner = M
	registered_name = new_name
	assignment = new_assignment
	department_colour = colour
	access = new_access ? new_access.Copy() : list()
	refresh_look()

/// Returns the badges user holds in either hand or wears, hands first.
/proc/access_badges_of(mob/user)
	. = list()
	if (!user)
		return
	for (var/obj/item/weapon/id_badge/B in list(user.get_active_hand(), user.get_inactive_hand()))
		. += B
	if (ishuman(user))
		var/mob/living/human/H = user
		if (istype(H.wear_id, /obj/item/weapon/id_badge))
			. |= H.wear_id

/// Returns the badge user holds in a hand or wears, hands first, or null.
/proc/access_badge_of(mob/user)
	var/list/badges = access_badges_of(user)
	return badges.len ? badges[1] : null

/// Returns TRUE when user carries a badge with any of the access words in needed (an empty list needs nothing).
/proc/access_allows(mob/user, list/needed)
	if (!length(needed))
		return TRUE
	for (var/obj/item/weapon/id_badge/B in access_badges_of(user))
		for (var/word in needed)
			if (word in B.access)
				return TRUE
	return FALSE

// Called by the keypad (door.dm) and by mechanisms (mechanisms.dm), which open
// the door without canOpen: neither gets round the reader, a cell timer or the
// escape dock. A mechanism (user null) never passes a reader.
/// Returns TRUE when the reader, a cell timer or the escape dock holds this closed door shut against user (null for a mechanism).
/obj/structure/simple_door/proc/door_held_shut(mob/user)
	if (state)
		return FALSE
	if (brig_held)
		if (user)
			brig_refuses(user)
		return TRUE
	if (escape_dock && escape_dock_refuses(user))
		return TRUE
	if (length(req_access))
		return user ? access_refuses(user) : TRUE
	return FALSE

// Called from canOpen (door.dm) for doors with req_access.
/// Returns TRUE when this door's reader refuses user; flashes the reader.
/obj/structure/simple_door/proc/access_refuses(mob/user)
	if (!length(req_access) || state || !user)
		return FALSE
	if (brig_refuses(user)) // station_security.dm: a cell timer holds it shut
		return TRUE
	if (access_allows(user, req_access))
		return FALSE
	to_chat(user, SPAN_WARNING("The card reader on \the [src] flashes red."))
	playsound(get_turf(src), 'sound/machines/door_locked.ogg', 40, TRUE)
	return TRUE

// ---------------------------------------------------------------- roster

/// Returns the access words crew member M should carry now.
/proc/crew_access_for(datum/crew_member/M)
	. = list()
	if (!M || !M.department)
		return
	var/datum/department/D = M.department
	if (D.access)
		. |= D.access
	if (M.head)
		if (D.head_access)
			. |= D.head_access
		if (D.personnel_authority)
			. |= "personnel"
		if (D.top_authority)
			var/datum/crew_roster/R = crew_roster()
			for (var/id in R?.departments)
				var/datum/department/other = R.departments[id]
				if (other.access)
					. |= other.access
				if (other.head_access)
					. |= other.head_access
			. |= "personnel"

// Called by the roster (crew_roster.dm) after joining, assigning, taking away
// or moving a post.
/// Rewrites every badge registered to M's mind, wherever it lies, to match their department and post.
/proc/crew_access_refresh(datum/crew_member/M)
	if (!M?.mind)
		return 0
	. = 0
	var/mob/living/L = M.mind.current
	var/holder_name = L ? L.real_name : M.mind.name
	for (var/obj/item/weapon/id_badge/B in world_id_badges())
		if (B.owner == M.mind)
			B.register(M.mind, holder_name, M.post || M.department.name, M.department.colour, crew_access_for(M))
			.++

/// Gives M's body a badge registered to them when they carry none. Returns the badge.
/proc/crew_issue_badge(datum/crew_member/M)
	var/mob/living/L = M?.mind?.current
	if (!L)
		return null
	for (var/obj/item/weapon/id_badge/B in L.get_contents())
		if (B.owner == M.mind)
			return B
	var/obj/item/weapon/id_badge/B = new(get_turf(L))
	B.register(M.mind, L.real_name, M.post || M.department.name, M.department.colour, crew_access_for(M))
	if (ishuman(L))
		var/mob/living/human/H = L
		if (!H.equip_to_slot_if_possible(B, slot_wear_id, FALSE, TRUE))
			H.put_in_hands(B)
	if (B.loc != L && !ishuman(L))
		B.forceMove(L)
	return B

// ---------------------------------------------------------------- ID console

/obj/structure/id_console
	name = "ID console"
	desc = "Writes ID badges. The Head of Personnel and the Captain register badges for anyone; other heads for their own department."
	icon = ACCESS_ICON
	icon_state = "id_console"
	anchored = TRUE
	density = TRUE
	LAZY_VAR(/obj/item/weapon/id_badge, inserted)

/obj/structure/id_console/Destroy()
	if (inserted)
		inserted.forceMove(get_turf(src))
		SET_LAZY(inserted, null)
	return ..()

/obj/structure/id_console/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/id_badge) && !inserted)
		user.drop_from_inventory(W)
		W.forceMove(src)
		SET_LAZY(inserted, W)
		to_chat(user, SPAN_NOTICE("You slide \the [W] into \the [src]."))
		return
	return ..()

/// Returns TRUE when actor may register a badge for crew member target from this console.
/obj/structure/id_console/proc/may_register(datum/mind/actor, datum/crew_member/target)
	var/datum/crew_roster/R = crew_roster()
	var/datum/crew_member/A = R?.member(actor)
	if (!A || !A.head || !target)
		return FALSE
	if (A.department.personnel_authority || A.department.top_authority)
		return TRUE
	return A.department == target.department

/// Registers the inserted badge to target. Returns a refusal message, or null.
/obj/structure/id_console/proc/register_inserted(datum/mind/actor, datum/crew_member/target)
	if (!inserted)
		return "Insert a badge first."
	if (!may_register(actor, target))
		return "Only the Head of Personnel, the Captain or that department's head may do that."
	var/mob/living/L = target.mind?.current
	inserted.register(target.mind, L ? L.real_name : target.mind.name, target.post || target.department.name, target.department.colour, crew_access_for(target))
	return null

/obj/structure/id_console/attack_hand(mob/user)
	if (!inserted)
		to_chat(user, SPAN_NOTICE("Insert a blank or old badge to register it."))
		return
	var/datum/crew_roster/R = crew_roster()
	var/list/choices = list("Eject the badge")
	var/list/by_label = list()
	for (var/datum/crew_member/M in R?.members)
		if (!M.mind)
			continue
		var/label = "[M.mind.name] - [M.post || M.department.name]"
		choices += label
		by_label[label] = M
	var/obj/item/weapon/id_badge/badge = inserted
	var/pick = player_input(user, "Register \the [inserted] to whom?", name, null, "anything", choices, TRUE)
	if (!pick || QDELETED(src) || inserted != badge || !within_reach(user, src))
		return
	if (pick == "Eject the badge")
		user.put_in_hands(inserted)
		SET_LAZY(inserted, null)
		return
	var/refusal = register_inserted(user.mind, by_label[pick])
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return
	to_chat(user, SPAN_NOTICE("The console writes \the [inserted]."))
	user.put_in_hands(inserted)
	SET_LAZY(inserted, null)

#undef ACCESS_ICON
