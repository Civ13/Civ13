// ============================================================
// Traitor uplink
// ------------------------------------------------------------
// Each traitor has an uplink with crystals to spend and a code. Sending the
// code as a Messenger message on a crew computer (crew_programs.dm) opens the
// uplink on that computer: the Uplink program appears there for whoever uses
// it, until it is locked again. Bought items land in the buyer's hands.
// Hooks: crew_message_send() calls traitor_uplink_try_unlock();
// installed_programs(), ui_data() and computer_action() (computer_ui.dm) call
// the uplink_computer_* procs.
// ============================================================

#define UPLINK_START_CRYSTALS 20

/datum/computer_program/uplink
	id = "uplink"
	name = "Uplink"
	desc = "Buys tools for the job with crystals."

/obj/structure/modular_computer
	// The traitor uplink opened on this computer, or null (uplink.dm).
	var/tmp/datum/uplink/uplink = null

/datum/uplink
	var/datum/antagonist/traitor/traitor = null
	var/code = null
	var/crystals = UPLINK_START_CRYSTALS
	var/spent = 0
	// Names of everything bought, for the round-end report.
	var/list/bought = list()

/datum/uplink/New(datum/antagonist/traitor/T)
	..()
	traitor = T
	var/list/words = list("Alpha", "Bravo", "Delta", "Echo", "Foxtrot", "Kilo", "Lima", "Oscar", "Romeo", "Sierra", "Tango", "Victor", "Zulu")
	code = "[pick(words)]-[rand(100, 999)]"

/datum/uplink/Destroy()
	var/list/open = uplink_open_computers()
	for (var/obj/structure/modular_computer/C in open.Copy())
		if (C.uplink == src)
			C.uplink = null
			open -= C
	traitor = null
	return ..()

/// Returns every computer with an uplink open on it.
/proc/uplink_open_computers()
	var/static/list/computers = null
	if (!computers)
		computers = list()
	return computers

/// Opens the uplink of the traitor sending text on computer when text is their code. Returns TRUE when it opened.
/proc/traitor_uplink_try_unlock(datum/mind/sender, text, obj/structure/modular_computer/computer)
	var/datum/antagonist/traitor/T = sender?.has_antag_datum(/datum/antagonist/traitor)
	if (!T?.uplink || !istype(computer) || trim("[text]") != T.uplink.code)
		return FALSE
	computer.uplink = T.uplink
	var/list/open = uplink_open_computers()
	open |= computer
	return TRUE

/// Closes the uplink on computer.
/proc/uplink_lock(obj/structure/modular_computer/computer)
	var/list/open = uplink_open_computers()
	open -= computer
	if (!computer?.uplink)
		return FALSE
	computer.uplink = null
	return TRUE

// ---------------------------------------------------------------- catalogue

/datum/uplink_item
	var/id = null
	var/name = "item"
	var/desc = ""
	var/category = "Tools"
	var/cost = 1
	// What the buyer gets, all at once.
	var/list/paths = null

/// Makes the items for buyer, in their hands or at their feet. Returns the first one.
/datum/uplink_item/proc/deliver(mob/living/buyer, turf/at)
	. = null
	for (var/path in paths)
		var/obj/item/I = new path(at)
		if (!.)
			. = I
		if (istype(buyer, /mob/living/human))
			var/mob/living/human/H = buyer
			H.put_in_hands(I)
		// Hands full: it lies at their feet on their own storey.
		if (I.loc == at)
			I.loft_item_settle(buyer)

/datum/uplink_item/silenced_pistol
	id = "silenced_pistol"
	name = "Silenced pistol"
	desc = "A small pistol with a silencer fitted, and a spare magazine."
	category = "Weapons"
	cost = 7
	paths = list(/obj/item/weapon/gun/projectile/pistol/makarov/silenced, /obj/item/ammo_magazine/makarov)

/datum/uplink_item/garrote
	id = "garrote"
	name = "Garrote"
	desc = "A wire with two handles. Loop it over someone's neck from behind and they cannot call out."
	category = "Weapons"
	cost = 4
	paths = list(/obj/item/garrote)

/datum/uplink_item/dynamite
	id = "dynamite"
	name = "Dynamite"
	desc = "A stick of dynamite with a fuse."
	category = "Weapons"
	cost = 4
	paths = list(/obj/item/weapon/grenade/dynamite/ready)

/datum/uplink_item/cyanide
	id = "cyanide"
	name = "Cyanide pill"
	desc = "Slipped into food or drink, it kills within minutes."
	category = "Weapons"
	cost = 3
	paths = list(/obj/item/weapon/reagent_containers/pill/cyanide)

/datum/uplink_item/stunbaton
	id = "stunbaton"
	name = "Stun baton"
	desc = "Security's own baton, charged."
	category = "Weapons"
	cost = 3
	paths = list(/obj/item/weapon/melee/stunbaton)

/datum/uplink_item/agent_badge
	id = "agent_badge"
	name = "Agent ID badge"
	desc = "Write any name and job on it and wear it to pass as that person. Touch it to another badge to copy that badge's access."
	category = "Stealth"
	cost = 2
	paths = list(/obj/item/weapon/id_badge/agent)

/datum/uplink_item/thermals
	id = "thermals"
	name = "Thermal goggles"
	desc = "See warm bodies through walls."
	category = "Stealth"
	cost = 4
	paths = list(/obj/item/clothing/glasses/thermal)

/datum/uplink_item/smoke
	id = "smoke"
	name = "Smoke bomb"
	desc = "Fills a room with smoke to slip away in."
	category = "Stealth"
	cost = 1
	paths = list(/obj/item/weapon/grenade/smokebomb)

/datum/uplink_item/flashbang
	id = "flashbang"
	name = "Flashbang"
	desc = "Blinds and deafens everyone near it."
	category = "Tools"
	cost = 2
	paths = list(/obj/item/weapon/grenade/flashbang)

/datum/uplink_item/lockpick
	id = "lockpick"
	name = "Lockpick"
	desc = "Opens keyed locks."
	category = "Tools"
	cost = 1
	paths = list(/obj/item/weapon/lockpick)

/datum/uplink_item/handcuffs
	id = "handcuffs"
	name = "Handcuffs"
	desc = "A pair of steel cuffs."
	category = "Tools"
	cost = 1
	paths = list(/obj/item/weapon/handcuffs)

/// Returns every uplink item by id, made on first use.
/proc/uplink_catalogue()
	var/static/list/catalogue = null
	if (!catalogue)
		catalogue = list()
		for (var/path in subtypesof(/datum/uplink_item))
			var/datum/uplink_item/I = new path
			if (I.id)
				catalogue[I.id] = I
	return catalogue

/// Buys item_id for buyer at computer. Returns the status line.
/datum/uplink/proc/buy(item_id, mob/living/buyer, turf/at)
	var/datum/uplink_item/I = uplink_catalogue()[item_id]
	if (!I)
		return "Choose something to buy."
	if (I.cost > crystals)
		return "Not enough crystals for the [I.name]."
	crystals -= I.cost
	spent += I.cost
	bought += I.name
	I.deliver(buyer, at)
	return "The [I.name] is yours. [crystals] crystal\s left."

// ---------------------------------------------------------------- computer hooks

/// Returns the program ids the uplink adds to computer.
/proc/uplink_computer_programs(obj/structure/modular_computer/computer)
	return computer?.uplink ? list("uplink") : list()

/// Returns the window actions of the uplink.
/proc/uplink_computer_actions()
	return list("uplink_buy", "uplink_lock")

/// Returns the uplink's data for the window.
/proc/uplink_computer_data(obj/structure/modular_computer/computer)
	var/datum/uplink/U = computer?.uplink
	if (!U)
		return null
	var/list/items = list()
	for (var/id in uplink_catalogue())
		var/datum/uplink_item/I = uplink_catalogue()[id]
		items += list(list("id" = I.id, "name" = I.name, "desc" = I.desc, "category" = I.category, "cost" = I.cost, "affordable" = I.cost <= U.crystals ? 1 : 0))
	return list("crystals" = U.crystals, "items" = items)

/// Runs an uplink action on computer for H. Returns the status line.
/proc/uplink_computer_action(obj/structure/modular_computer/computer, action, list/params, mob/living/human/H)
	if (action == "uplink_lock")
		uplink_lock(computer)
		return "Locked."
	if (action != "uplink_buy" || !computer?.uplink)
		return "Choose something on the screen."
	return computer.uplink.buy(params ? params["value"] : null, H, get_turf(H || computer))

// ---------------------------------------------------------------- agent badge

/obj/item/weapon/id_badge/agent
	desc = "A station ID badge. Door readers check the access written on its chip. Its chip takes any name, and it can copy another badge's access."

/obj/item/weapon/id_badge/agent/attack_self(mob/user)
	var/new_name = player_input(user, "Name to write on the badge:", "Agent ID badge", registered_name, "text")
	if (isnull(new_name))
		return
	var/new_job = player_input(user, "Job to write on the badge:", "Agent ID badge", assignment, "text")
	if (isnull(new_job))
		return
	registered_name = trim(sanitize(copytext("[new_name]", 1, MAX_NAME_LEN)))
	assignment = trim(sanitize(copytext("[new_job]", 1, MAX_NAME_LEN)))
	refresh_look()
	to_chat(user, SPAN_NOTICE("The badge now reads [registered_name || "nobody"], [assignment || "no job"]."))

/obj/item/weapon/id_badge/agent/afterattack(atom/target, mob/user, proximity)
	if (!proximity || target == src)
		return ..()
	var/obj/item/weapon/id_badge/other = target
	if (!istype(other))
		return ..()
	agent_copy_access(other)
	to_chat(user, SPAN_NOTICE("You touch the badges together. Yours now opens what \the [other] opens."))

/// Adds other's access to this badge. Returns the number of access words it gained.
/obj/item/weapon/id_badge/agent/proc/agent_copy_access(obj/item/weapon/id_badge/other)
	. = 0
	for (var/word in other.access)
		if (!(word in access))
			access += word
			.++

#undef UPLINK_START_CRYSTALS
