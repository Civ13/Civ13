// ============================================================
// Research Tree - era bills (Val, 2026-11-22)
// ------------------------------------------------------------
// On book-research worlds the late era capstones, and the biggest late
// subjects, also need a bill of materials, delivered to the bench while their book is on it. The bills lean
// on the resources only some continents hold in quantity (continent_resources.dm,
// rubber_tapping.dm), so sourcing them is the hard part. Anyone may deliver:
// there is no faction, membership or signature check, and any faction can do
// every part itself. Cooperation comes from need, not from a rule.
// - Deliveries are written into the book (research_bills), so they travel with
//   it. Copying or printing a book never copies deliveries.
// - A capstone with no demonstration takes its bill in place of the old bench
//   prototype. Since the industrial bridge (docs/1903-to-1943-industrial-bridge.md)
//   every billed capstone has a demonstration, so each needs study, bill and
//   demonstration; the rule stays for any later capstone without one.
// - The chapter is finished once its study, demonstration or prototype and
//   bill are all in. Writing a lost capstone again from memory needs no bill.
// Doc: docs/era-bills.md. Nothing here sleeps.
// ============================================================

// node id => list(material key => amount). Starting sizes, to tune from play.
// Every era capstone from Steam Power on, then the biggest late subjects with
// smaller bills, so finishing an era is hard and not only entering it.
/// Returns the table of material bills needed for each capstone node.
/proc/capstone_bills()
	var/static/list/bills
	if (!bills)
		bills = list(
			// Capstones
			"steam_power" = list("coal" = 60, "iron" = 40, "copper" = 10),
			"electricity" = list("copper" = 80, "zinc" = 30, "lead" = 20, "rubber" = 20),
			"powered_flight" = list("steel" = 120, "rubber" = 40, "brass" = 30, "cloth" = 40),
			"mechanized_war" = list("steel" = 200, "rubber" = 40, "lead" = 40, "sulphur" = 30, "saltpeter" = 30),
			// No demonstration, so its bill stands in for the prototype.
			"aviation_rocketry" = list("steel" = 80, "aluminium" = 30, "rubber" = 20),
			"nuclear_power" = list("uranium" = 15, "lead" = 50, "steel" = 60, "concrete" = 40),
			"digital_computing" = list("copper" = 80, "aluminium" = 40, "gold" = 25, "silver" = 25, "electronics" = 30, "gems" = 8),
			"digital_networks" = list("copper" = 100, "aluminium" = 50, "gold" = 30, "silver" = 30, "electronics" = 40, "gems" = 10),
			// Big late subjects
			"automatic_weapons" = list("steel" = 60, "lead" = 30, "brass" = 20),
			"missiles" = list("steel" = 60, "sulphur" = 40, "saltpeter" = 40),
			"composite_armour" = list("steel" = 100, "aluminium" = 60, "rubber" = 20),
			"rocketry" = list("aluminium" = 100, "steel" = 80, "sulphur" = 40, "copper" = 40),
			"orbital_flight" = list("aluminium" = 200, "gold" = 40, "silver" = 30, "electronics" = 60))
	return bills

// material key => list(what to call it, the stack type it takes)
/// Returns the table of bill materials with their names and item types.
/proc/bill_materials()
	var/static/list/materials
	if (!materials)
		materials = list(
			"coal" = list("coal", /obj/item/stack/ore/coal),
			"iron" = list("iron ingots", /obj/item/stack/material/iron),
			"copper" = list("copper ingots", /obj/item/stack/material/copper),
			"steel" = list("steel sheets", /obj/item/stack/material/steel),
			"rubber" = list("rubber sheets", /obj/item/stack/material/rubber),
			"brass" = list("brass ingots", /obj/item/stack/material/brass),
			"cloth" = list("cloth", /obj/item/stack/material/cloth),
			"lead" = list("lead ingots", /obj/item/stack/material/lead),
			"sulphur" = list("sulphur", /obj/item/stack/ore/sulphur),
			"saltpeter" = list("saltpeter", /obj/item/stack/ore/saltpeter),
			"zinc" = list("zinc ingots", /obj/item/stack/material/zinc),
			"uranium" = list("uranium ore", /obj/item/stack/ore/uranium),
			"concrete" = list("concrete", /obj/item/stack/material/concrete),
			"aluminium" = list("aluminium ingots", /obj/item/stack/material/aluminium),
			"gold" = list("gold ingots", /obj/item/stack/material/gold),
			"silver" = list("silver ingots", /obj/item/stack/material/silver),
			"electronics" = list("electronics", /obj/item/stack/material/electronics),
			"gems" = list("gems", /obj/item/stack/ore/gem))
	return materials

// The bill node_id needs here, or null.
/// Returns the material bill of node_id, or null if it has none.
/proc/node_bill(node_id)
	if (!map || !map.book_research_enabled() || !istext(node_id))
		return null
	var/list/bills = capstone_bills()
	return bills[node_id]

/// Returns TRUE when node_id has a material bill.
/proc/node_has_bill(node_id)
	return node_bill(node_id) ? TRUE : FALSE

// A capstone with no demonstration takes its bill in place of the prototype.
/// Returns TRUE when a bill replaces the prototype requirement of node_id.
/proc/capstone_bill_replaces_prototype(node_id)
	var/datum/research_node/N = get_research_node(node_id)
	return N && N.mode == RESEARCH_MODE_PROTOTYPE && node_has_bill(node_id) && !node_needs_demonstration(node_id)

/// Returns the display name of a bill material key.
/proc/bill_material_name(key)
	var/list/M = bill_materials()[key]
	return M ? M[1] : key

// The bill's material key a stack counts as, or null.
/// Returns the bill material key that item I counts as for the bill, or null.
/proc/bill_material_key(obj/item/I, list/bill)
	if (!istype(I, /obj/item/stack) || !islist(bill))
		return null
	var/list/materials = bill_materials()
	for (var/key in bill)
		var/list/M = materials[key]
		if (M && istype(I, M[2]))
			return key
	return null

/obj/item/weapon/book
	var/research_bills = "" // "node=key:amount,key:amount;node2=..."

// node id => list(key => delivered), damaged entries dropped.
/// Parses the book's stored bill text into a map of node id to a list of delivered materials.
/obj/item/weapon/book/proc/research_bill_map()
	var/list/out = list()
	if (!istext(research_bills) || !length(research_bills))
		return out
	var/list/bills = capstone_bills()
	for (var/entry in splittext(research_bills, ";"))
		var/at = findtext(entry, "=")
		if (!at)
			continue
		var/node_id = copytext(entry, 1, at)
		var/list/bill = bills[node_id]
		if (!islist(bill))
			continue
		var/list/got = list()
		for (var/part in splittext(copytext(entry, at + 1), ","))
			var/list/kv = splittext(part, ":")
			if (kv.len != 2 || !(kv[1] in bill))
				continue
			var/amount = text2num(kv[2])
			if (isnum(amount) && amount > 0)
				got[kv[1]] = min(bill[kv[1]], round(amount))
		if (got.len)
			out[node_id] = got
	return out

/// Stores the delivered-materials map back into the book's bill text.
/obj/item/weapon/book/proc/set_research_bill_map(list/map_in)
	var/list/entries = list()
	for (var/node_id in map_in)
		var/list/got = map_in[node_id]
		var/list/parts = list()
		for (var/key in got)
			if (got[key] > 0)
				parts += "[key]:[got[key]]"
		if (parts.len)
			entries += "[node_id]=[jointext(parts, ",")]"
	research_bills = jointext(entries, ";")

/// Returns how much of material key has been delivered toward node_id's bill in this book.
/obj/item/weapon/book/proc/bill_delivered(node_id, key)
	var/list/got = research_bill_map()[node_id]
	return islist(got) ? (got[key] || 0) : 0

// All of the bill, or less of it for someone whose knowledge has already spread here or is only being recalled.
/// Returns the share of node_id's bill that H has to pay into this book.
/obj/item/weapon/book/proc/bill_share(node_id, mob/living/human/H = null)
	return has_research_recollected(node_id) ? 0.35 : milestone_bill_scale(node_id, H)

// key => amount still to deliver for node_id (empty when paid or no bill).
/// Returns a list of the materials still owed on node_id's bill and their amounts.
/obj/item/weapon/book/proc/bill_left(node_id, mob/living/human/H = null)
	var/list/left = list()
	var/list/bill = node_bill(node_id)
	if (!bill || has_research_chapter(node_id))
		return left
	var/list/got = research_bill_map()[node_id]
	var/share = bill_share(node_id, H)
	if (share <= 0)
		return left
	for (var/key in bill)
		var/target_amt = max(1, round(bill[key] * share))
		var/need = target_amt - (islist(got) ? (got[key] || 0) : 0)
		if (need > 0)
			left[key] = need
	return left

/// Returns TRUE when nothing remains owed on node_id's bill.
/obj/item/weapon/book/proc/bill_complete(node_id, mob/living/human/H = null)
	var/list/left = bill_left(node_id, H)
	return !left.len

/// Removes the recorded bill deliveries for node_id from this book.
/obj/item/weapon/book/proc/clear_research_bill(node_id)
	var/list/M = research_bill_map()
	if (!(node_id in M))
		return
	M -= node_id
	set_research_bill_map(M)

// Puts up to amount of key toward node_id's bill; returns how much it took.
/// Records amount of material key delivered toward node_id's bill, capped at what is still owed. Returns the amount taken.
/obj/item/weapon/book/proc/deliver_bill(node_id, key, amount, mob/living/human/H = null)
	var/list/left = bill_left(node_id, H)
	var/take = min(max(0, round(amount)), left[key] || 0)
	if (take <= 0)
		return 0
	var/list/M = research_bill_map()
	var/list/got = M[node_id]
	if (!islist(got))
		got = list()
		M[node_id] = got
	got[key] = (got[key] || 0) + take
	set_research_bill_map(M)
	return take

// ---------- At the bench ----------

// Takes W toward the bill of the subject on the bench. TRUE when it was used
// (or refused with a message); FALSE when W is no part of this bill.
/// Accepts item W from user as a delivery toward the bill for N in book B. Returns TRUE when handled.
/obj/structure/research_bench/proc/take_bill_delivery(obj/item/W, mob/living/human/user, obj/item/weapon/book/B, datum/research_node/N)
	if (!B || !N)
		return FALSE
	var/list/bill = node_bill(N.id)
	var/key = bill_material_key(W, bill)
	if (!key)
		return FALSE
	var/list/left = B.bill_left(N.id, user)
	if (!left[key])
		if (B.bill_complete(N.id, user))
			return FALSE // nothing left to pay: let the stack feed supplies as usual
		to_chat(user, SPAN_WARNING("[B] already records all the [bill_material_name(key)] that <b>[N.name]</b> needs."))
		return TRUE
	var/obj/item/stack/S = W
	var/taken = B.deliver_bill(N.id, key, S.amount, user)
	if (taken <= 0)
		return FALSE
	S.use(taken)
	var/list/still = B.bill_left(N.id, user)
	if (!still.len)
		var/done = B.add_research_work(N.id, 0, capstone_bill_replaces_prototype(N.id), user)
		to_chat(user, SPAN_NOTICE("You deliver [taken] [bill_material_name(key)]. The bill for <b>[N.name]</b> is paid in full[done ? " and the chapter is finished" : ""]."))
	else
		to_chat(user, SPAN_NOTICE("You deliver [taken] [bill_material_name(key)] toward <b>[N.name]</b>. Still needed: [bill_left_text(still)]."))
	log_game("Era bill: [key_name(user)] delivered [taken] [key] toward [N.id].")
	book_refresh_ui()
	return TRUE

/// Returns the remaining bill materials as readable text.
/proc/bill_left_text(list/left)
	var/list/parts = list()
	for (var/key in left)
		parts += "[left[key]] [bill_material_name(key)]"
	return english_list(parts)

// Rows for the research windows: one per material, ticked when delivered.
/// Returns the display rows of the bill of node_id that H has to pay into book B.
/proc/bill_rows(obj/item/weapon/book/B, node_id, mob/living/human/H = null)
	var/list/rows = list()
	var/list/bill = node_bill(node_id)
	var/share = B ? B.bill_share(node_id, H) : milestone_bill_scale(node_id, H)
	if (!bill || share <= 0)
		return rows
	for (var/key in bill)
		var/due = max(1, round(bill[key] * share))
		var/got = B ? B.bill_delivered(node_id, key) : 0
		rows += list(list("label" = "Bill: [due] [bill_material_name(key)] delivered to the bench ([got]/[due])", "ok" = got >= due ? 1 : 0))
	return rows

// One line for the bench's plain text status.
/// Returns the text describing how much of the bill of node_id H still owes on book B.
/proc/bill_status_text(obj/item/weapon/book/B, node_id, mob/living/human/H = null)
	var/list/bill = node_bill(node_id)
	if (!bill)
		return ""
	var/list/left = B ? B.bill_left(node_id, H) : bill.Copy()
	if (!left.len)
		return " Its bill of materials is paid."
	return " It also needs a bill of materials delivered to the bench with its book: [bill_left_text(left)] still to go."
