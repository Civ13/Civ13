// Synthetic rubber (Val, 2026-11-30): Buna rubber in the bakelizer.
//
// Natural rubber comes only from the jungle trees of a few lands
// (rubber_tapping.dm), yet the late era bills and many machines want it. From
// 1943 the bakelizer (modern_items.dm, resin_laminate.dm) has a "synthetic
// rubber" setting. It makes one sheet of rubber a batch, the same rubber as a
// cured latex sheet, by either of two routes:
// - petroleum: five units a batch, like every other setting (Buna from oil);
// - alcohol: with the setting chosen, pour ethanol in instead; ten units make
//   a batch (the Lebedev process, butadiene from grain alcohol). Alcohol is
//   used before petroleum, and only for this setting.
// The sheets come out with the Remove verb. Alcohol in the machine is saved
// with it like the petroleum; nothing here sleeps.

#define SYNTHETIC_RUBBER_ALCOHOL 10

/obj/structure/bakelizer/var/alcohol = 0 // units of ethanol poured in for Buna rubber
/obj/structure/bakelizer/var/synthetic_rubber = 0 // sheets made and not yet taken out
/obj/structure/bakelizer/var/early_rubber = FALSE // saved: Era 4 combustion rate (10 petrol / 20 ethanol), halves with Era 6 industrial_plastics

/// Returns the petroleum units needed for one batch at the current setting.
/obj/structure/bakelizer/proc/bakelizer_petroleum_cost()
	return (setting == "synthetic_rubber" && early_rubber) ? 10 : 5

/// Returns the alcohol units needed for one synthetic rubber batch.
/obj/structure/bakelizer/proc/bakelizer_alcohol_cost()
	return early_rubber ? (SYNTHETIC_RUBBER_ALCOHOL * 2) : SYNTHETIC_RUBBER_ALCOHOL

// Whether a batch has its feed: petroleum, or alcohol for synthetic rubber.
/// Returns TRUE when the bakelizer has enough petroleum or alcohol for a batch.
/obj/structure/bakelizer/proc/bakelizer_batch_ready()
	if (volume >= bakelizer_petroleum_cost())
		return TRUE
	return setting == "synthetic_rubber" && alcohol >= bakelizer_alcohol_cost()

/// Returns text telling players what the bakelizer needs for one batch.
/obj/structure/bakelizer/proc/bakelizer_feed_hint()
	if (setting == "synthetic_rubber")
		return "The bakelizer needs [bakelizer_petroleum_cost()] units of crude petroleum or [bakelizer_alcohol_cost()] units of alcohol for one batch of synthetic rubber."
	return "The bakelizer needs at least 5 units of crude petroleum for one batch."

// One batch's feed from the alcohol, when it is making rubber. TRUE if used.
/// Uses up the alcohol for a synthetic rubber batch. Returns FALSE if it is not set for rubber or lacks alcohol.
/obj/structure/bakelizer/proc/bakelizer_use_alcohol()
	var/cost = bakelizer_alcohol_cost()
	if (setting != "synthetic_rubber" || alcohol < cost)
		return FALSE
	alcohol -= cost
	return TRUE

// Ethanol poured into a bakelizer set to make synthetic rubber. TRUE when
// the container was handled.
/// Loads the ethanol from container C into the bakelizer for user. Returns TRUE when handled.
/obj/structure/bakelizer/proc/bakelizer_load_alcohol(obj/item/weapon/reagent_containers/C, mob/user)
	if (QDELETED(C) || !C.reagents || !C.reagents.has_reagent("ethanol") || persistence_admission_blocked())
		return FALSE
	if (setting != "synthetic_rubber")
		to_chat(user, SPAN_NOTICE("The bakelizer only takes alcohol when it is set to make synthetic rubber."))
		return TRUE
	if (!C.is_open_container())
		to_chat(user, SPAN_WARNING("Open \the [C] first."))
		return TRUE
	var/amount = C.reagents.get_reagent_amount("ethanol")
	if (amount < 1 || !C.reagents.remove_reagent("ethanol", amount, TRUE))
		return FALSE
	alcohol += amount
	bakelizer_desc()
	if (user)
		user.visible_message("[user] pours \the [C] into \the [src].", "You pour [amount] units of alcohol from \the [C] into \the [src].")
	return TRUE

// Hand out the synthetic rubber (the Remove verb, modern_items.dm). TRUE if any.
/// Ejects the made synthetic rubber as sheets onto the bakelizer's turf. Returns FALSE if none can be ejected.
/obj/structure/bakelizer/proc/bakelizer_eject_rubber(mob/user)
	if (synthetic_rubber <= 0)
		synthetic_rubber = 0
		return FALSE
	var/turf/site = get_turf(src)
	if (!site || persistence_admission_blocked())
		return FALSE
	var/obj/item/stack/sheet_type = /obj/item/stack/material/rubber
	var/amount = min(initial(sheet_type.max_amount), synthetic_rubber)
	synthetic_rubber -= amount
	new /obj/item/stack/material/rubber(site, amount)
	bakelizer_desc()
	if (user)
		to_chat(user, SPAN_NOTICE("You take [amount] sheet\s of synthetic rubber out of \the [src]."))
	return TRUE

#undef SYNTHETIC_RUBBER_ALCOHOL
