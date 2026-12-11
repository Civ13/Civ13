// Spinning (docs/spinning.md): fibre to yarn before the loom.
//
// Weaving raw fibre on a loom still works, one cloth for each pile. Spinning
// it into yarn first doubles what the loom gets from it: a skein of yarn
// weaves two cloth, by hand or on a power loom.
//
// - Spinning wheel (Tailoring, 1013): one spinner spins a pile of cotton,
//   retted fibre or wool into yarn, a few seconds a skein.
// - Spinning jenny (Fine Garments, 1713): a hand-cranked frame of eight
//   spindles that spins a whole pile four times as fast.
// - Cotton gin (Fine Garments, 1713): cranks the seeds out of picked cotton.
//   Ginned cotton spins in half the time, and every five piles give back a
//   handful of cotton seed.

#define SPIN_SECONDS_PER_SKEIN 3
#define GIN_SECONDS_PER_PILE 1
#define GIN_PILES_PER_SEED 5
#define CLOTH_PER_SKEIN 2

// ---- Yarn ----

/obj/item/stack/yarn
	name = "yarn"
	desc = "Spun yarn. A loom weaves two cloth from every skein."
	singular_name = "skein"
	icon = 'icons/obj/spinning.dmi'
	icon_state = "cotton_yarn"
	item_state = "cotton_yarn"
	item_icons = list(
		slot_l_hand_str = 'icons/obj/spinning.dmi',
		slot_r_hand_str = 'icons/obj/spinning.dmi',
		)
	item_state_slots = list(
		slot_l_hand_str = "cotton_yarn_l",
		slot_r_hand_str = "cotton_yarn_r",
		)
	w_class = ITEM_SIZE_SMALL
	max_amount = 50
	value = 2
	flammable = TRUE
	// What a loom weaves from it, two for each skein.
	var/cloth_type = /obj/item/stack/material/cloth

/obj/item/stack/yarn/cotton
	name = "cotton yarn"
	desc = "Spun cotton yarn. A loom weaves two cloth from every skein."

/obj/item/stack/yarn/linen
	name = "linen yarn"
	desc = "Spun flax yarn. A loom weaves two cloth from every skein."
	icon_state = "linen_yarn"
	item_state = "linen_yarn"
	item_state_slots = list(
		slot_l_hand_str = "linen_yarn_l",
		slot_r_hand_str = "linen_yarn_r",
		)

/obj/item/stack/yarn/wool
	name = "wool yarn"
	desc = "Spun wool yarn. A loom weaves two wool cloth from every skein."
	icon_state = "wool_yarn2"
	item_state = "wool_yarn2"
	item_state_slots = list(
		slot_l_hand_str = "wool_yarn2_l",
		slot_r_hand_str = "wool_yarn2_r",
		)
	value = 3
	cloth_type = /obj/item/stack/material/woolcloth

/obj/item/stack/ginned_cotton
	name = "ginned cotton"
	desc = "Cotton lint with the seeds cranked out of it. It spins in half the time of picked cotton."
	singular_name = "pile"
	icon = 'icons/obj/spinning.dmi'
	icon_state = "ginned_cotton"
	item_state = "ginned_cotton"
	item_icons = list(
		slot_l_hand_str = 'icons/obj/spinning.dmi',
		slot_r_hand_str = 'icons/obj/spinning.dmi',
		)
	item_state_slots = list(
		slot_l_hand_str = "ginned_cotton_l",
		slot_r_hand_str = "ginned_cotton_r",
		)
	w_class = ITEM_SIZE_SMALL
	max_amount = 50
	value = 2
	flammable = TRUE

// The yarn a fibre spins into and the seconds a skein takes at speed 1, or
// null when it is not a spinnable fibre.
/// Returns the yarn yield information for fibre stack F, or null if it cannot be spun.
/proc/spinning_yield(obj/item/stack/F)
	if (!istype(F) || F.amount <= 0)
		return null
	if (F.type == /obj/item/stack/ginned_cotton)
		return list(/obj/item/stack/yarn/cotton, SPIN_SECONDS_PER_SKEIN / 2)
	if (F.type == /obj/item/stack/material/cotton)
		return list(/obj/item/stack/yarn/cotton, SPIN_SECONDS_PER_SKEIN)
	if (F.type == /obj/item/stack/material/rettedfabric)
		return list(/obj/item/stack/yarn/linen, SPIN_SECONDS_PER_SKEIN)
	if (F.type == /obj/item/stack/material/wool)
		return list(/obj/item/stack/yarn/wool, SPIN_SECONDS_PER_SKEIN)
	return null

// What one pile of feed weaves into on a hand loom (production.dm).
/// Returns how much cloth the loom makes from stack W, more for yarn skeins than for other stacks.
/obj/structure/loom/proc/loom_yield(obj/item/stack/W)
	return istype(W, /obj/item/stack/yarn) ? CLOTH_PER_SKEIN : 1

// Power looms store feed counts by kind, so read the yarn type without making an item.
/// Returns the loom recipe list for the given yarn type: yarn, resulting cloth and cloth per skein.
/proc/spun_yarn_loom_recipe(yarn_type)
	var/obj/item/stack/yarn/yarn = yarn_type
	return list(yarn_type, initial(yarn.cloth_type), CLOTH_PER_SKEIN)

// ---- Spinning machines ----

/obj/structure/spinning
	name = "spinning wheel"
	desc = "A treadle spinning wheel. Use cotton, ginned cotton, retted fibre or wool on it to spin the pile into yarn."
	icon = 'icons/obj/spinning.dmi'
	icon_state = "spinning_wheel"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/base_state = "spinning_wheel"
	var/spin_speed = 1 // skeins at once
	var/refund_planks = 4
	var/tmp/busy = FALSE

/obj/structure/spinning/jenny
	name = "spinning jenny"
	desc = "A hand-cranked frame of eight spindles. Use cotton, ginned cotton, retted fibre or wool on it to spin the whole pile into yarn, four times as fast as a wheel."
	icon_state = "spinning_jenny"
	base_state = "spinning_jenny"
	spin_speed = 4
	refund_planks = 8

/obj/structure/spinning/persistence_runtime_var(key)
	return key == "busy" || ..()

/obj/structure/spinning/after_load()
	..()
	if (icon_state == "[base_state]_on")
		icon_state = base_state

// Seconds to spin F here.
/// Returns the time needed to spin the fibre stack F, or 0 if it cannot be spun.
/obj/structure/spinning/proc/spin_time(obj/item/stack/F)
	var/list/Y = spinning_yield(F)
	if (!Y)
		return 0
	return max(1, F.amount * Y[2] / spin_speed)

// Turns the pile into yarn in user's hand. Returns the yarn, or null.
/// Spins the fibre stack F into yarn and gives it to user. Returns the yarn, or null if F cannot be spun.
/obj/structure/spinning/proc/spin_pile(obj/item/stack/F, mob/living/human/user)
	var/list/Y = spinning_yield(F)
	var/turf/T = get_turf(user)
	if (!Y || !istype(user) || !T)
		return null
	var/path = Y[1]
	var/amount = F.amount
	if (!user.transfer_held_item_to(F, src))
		to_chat(user, SPAN_WARNING("You could not feed the fibre into the machine."))
		return null
	qdel(F)
	var/obj/item/stack/yarn/out = new path(T, amount)
	user.put_in_hands(out)
	return out

/obj/structure/spinning/attackby(obj/item/W, mob/living/human/user)
	if (!istype(user))
		return ..()
	if (is_tool(W, TOOL_WRENCH))
		if (busy)
			to_chat(user, SPAN_WARNING(icon_state == "[base_state]_on" ? "Someone is already spinning on \the [src]." : "Someone is already dismantling \the [src]."))
			return
		wrench_action(user)
		return
	if (is_tool(W, TOOL_HAMMER))
		if (busy)
			to_chat(user, SPAN_WARNING("You cannot dismantle \the [src] while someone is using it."))
			return
		busy = TRUE
		hammer_action(user, W, 100, list("/obj/item/stack/material/woodplank"), list(refund_planks))
		if (!QDELETED(src))
			busy = FALSE
		return
	var/obj/item/stack/F = W
	if (!istype(F) || !spinning_yield(F))
		return ..()
	if (!anchored)
		to_chat(user, SPAN_WARNING("Fix \the [src] in place first."))
		return
	if (busy)
		to_chat(user, SPAN_WARNING(icon_state == "[base_state]_on" ? "Someone is already spinning on \the [src]." : "Someone is already dismantling \the [src]."))
		return
	if (!machine_hand_work(src, user)) // machine_upkeep.dm
		return
	var/amount = F.amount
	var/time = spin_time(F)
	busy = TRUE
	icon_state = "[base_state]_on"
	user.visible_message(SPAN_NOTICE("[user] starts spinning \the [F] on \the [src]."), SPAN_NOTICE("You start spinning \the [F] into yarn."))
	var/done = do_after(user, time * 10 / user.getStatCoeff("dexterity"), src)
	busy = FALSE
	icon_state = base_state
	if (!done || QDELETED(F) || F.amount != amount || F.loc != user)
		return
	var/obj/item/stack/yarn/Y = spin_pile(F, user)
	if (Y)
		to_chat(user, SPAN_NOTICE("You spin [Y.amount] [Y.singular_name]\s of [Y.name]."))
		user.give_exp(list("crafting", "dexterity"), list(50, 50), time * 10)

/obj/structure/spinning/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE("A skein of yarn weaves two cloth on a loom; a pile of raw fibre weaves one."))

// ---- Cotton gin ----

/obj/structure/cotton_gin
	name = "cotton gin"
	desc = "A hand-cranked box of toothed rollers that pulls cotton lint off its seeds. Use picked cotton on it."
	icon = 'icons/obj/spinning.dmi'
	icon_state = "cotton_gin"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/busy = FALSE
	var/seed_carry = 0 // cotton ginned toward the next handful of seed
	var/refund_planks = 6

/obj/structure/cotton_gin/persistence_runtime_var(key)
	return key == "busy" || ..()

/obj/structure/cotton_gin/after_load()
	..()
	if (icon_state == "cotton_gin_on")
		icon_state = initial(icon_state)

// Gins the pile in user's hand. Returns the ginned cotton.
/// Gins the cotton pile C into ginned cotton, and sometimes yields seeds. Returns the ginned cotton, or null.
/obj/structure/cotton_gin/proc/gin_pile(obj/item/stack/material/cotton/C, mob/living/human/user)
	var/turf/T = get_turf(user)
	if (!istype(C) || C.amount <= 0 || !istype(user) || !T)
		return null
	var/amount = C.amount
	if (!user.transfer_held_item_to(C, src))
		to_chat(user, SPAN_WARNING("You could not feed the cotton into the gin."))
		return null
	qdel(C)
	var/obj/item/stack/ginned_cotton/out = new(T, amount)
	seed_carry += amount
	var/seeds = round(seed_carry / GIN_PILES_PER_SEED)
	if (seeds > 0)
		seed_carry -= seeds * GIN_PILES_PER_SEED
		var/obj/item/stack/farming/seeds/cotton/recovered = new(T, seeds)
		recovered.loft_item_settle(user)
	user.put_in_hands(out)
	return out

/obj/structure/cotton_gin/attackby(obj/item/W, mob/living/human/user)
	if (!istype(user))
		return ..()
	if (is_tool(W, TOOL_WRENCH))
		if (busy)
			to_chat(user, SPAN_WARNING(icon_state == "cotton_gin_on" ? "Someone is already cranking \the [src]." : "Someone is already dismantling \the [src]."))
			return
		wrench_action(user)
		return
	if (is_tool(W, TOOL_HAMMER))
		if (busy)
			to_chat(user, SPAN_WARNING("You cannot dismantle \the [src] while someone is using it."))
			return
		busy = TRUE
		hammer_action(user, W, 100, list("/obj/item/stack/material/woodplank"), list(refund_planks))
		if (!QDELETED(src))
			busy = FALSE
		return
	if (W.type != /obj/item/stack/material/cotton)
		return ..()
	var/obj/item/stack/material/cotton/C = W
	if (!anchored)
		to_chat(user, SPAN_WARNING("Fix \the [src] in place first."))
		return
	if (busy)
		to_chat(user, SPAN_WARNING(icon_state == "cotton_gin_on" ? "Someone is already cranking \the [src]." : "Someone is already dismantling \the [src]."))
		return
	if (!machine_hand_work(src, user)) // machine_upkeep.dm
		return
	var/amount = C.amount
	busy = TRUE
	icon_state = "cotton_gin_on"
	user.visible_message(SPAN_NOTICE("[user] cranks \the [C] through \the [src]."), SPAN_NOTICE("You crank \the [C] through \the [src]."))
	var/done = do_after(user, max(10, amount * GIN_SECONDS_PER_PILE * 10), src)
	busy = FALSE
	icon_state = "cotton_gin"
	if (!done || QDELETED(C) || C.amount != amount || C.loc != user)
		return
	var/obj/item/stack/ginned_cotton/G = gin_pile(C, user)
	if (G)
		to_chat(user, SPAN_NOTICE("You gin [G.amount] pile\s of cotton."))

#undef SPIN_SECONDS_PER_SKEIN
#undef GIN_SECONDS_PER_PILE
#undef GIN_PILES_PER_SEED
#undef CLOTH_PER_SKEIN
