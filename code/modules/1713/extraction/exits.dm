// Extraction points with a condition: a hired driver who wants money, a guard who
// wants a particular item, and a crossing that only opens to a PMC and a Scav
// together. What is handed over is loot carried in the raid, so it is taken on
// the spot and nothing in the account changes until the raider gets out.

/// Returns the list of every extraction point in the world.
/proc/extraction_exits()
	var/static/list/exits = list()
	return exits

/// Returns the reason H can't use this extraction point now, or null when they can.
/obj/effect/extraction_exit/proc/refusal(mob/living/human/H)
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(M) || !M.owned(H) || H.extraction_session.profile["state"] != "raid") return "You are not on a raid."
	if (allowed_faction != "all" && H.extraction_session.profile["raid_faction"] != allowed_faction) return "Only [allowed_faction] raiders can leave here."
	if (!available())
		var/left = opens_in()
		return left > 0 ? "This way out opens in [max(1, round(left / 600))] minute\s." : "This way out is closed."
	if (eligible(H)) return null
	return forbid_backpack ? "You can't get through with a backpack. Take it off and leave it behind." : "You can't leave this way right now."

/// Returns how long until this extraction point opens, 0 when it is open.
/obj/effect/extraction_exit/proc/opens_in()
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(M) || !M.round_id) return 0
	return max(0, M.round_deadline - M.round_duration + opens_after - world.time)

/// Returns what this extraction point asks for, or an empty text.
/obj/effect/extraction_exit/proc/condition()
	return forbid_backpack ? "No backpacks." : ""

/// Called after H has left through this extraction point.
/obj/effect/extraction_exit/proc/used_by(mob/living/human/H)
	return

/// Takes amount units of stack I, or all of an item, from the raider holding it.
/obj/effect/extraction_exit/proc/take_from(mob/living/human/H, obj/item/I, amount = 0)
	var/obj/map_metadata/extraction_survival/M = map
	var/obj/item/stack/stack = I
	if (istype(stack) && amount && amount < stack.amount)
		stack.amount -= amount
		stack.update_icon()
		return
	H.unEquip(I, TRUE)
	M.raid_items -= I
	qdel(I)

/obj/effect/extraction_exit/hired_driver
	name = "hired driver"
	desc = "Pay to leave by car. The driver waits a minute after being paid, takes up to four people and doesn't come back."
	icon_state = "parking"
	players_only = TRUE
	/// What the driver asks for the whole car.
	var/price = 100
	var/currency = "EUR"
	/// How long the driver waits after being paid.
	var/patience = 1 MINUTE
	var/seats = 4
	var/tmp/paid = 0
	var/tmp/leaves_at = 0
	var/tmp/taken = 0
	var/tmp/for_round
	/// Forgets payments made in an earlier raid round.
	proc/refresh()
		var/obj/map_metadata/extraction_survival/M = map
		if (!istype(M) || for_round == M.round_id) return
		for_round = M.round_id
		paid = 0
		leaves_at = 0
		taken = 0
	available()
		refresh()
		return ..() && (!leaves_at || (world.time < leaves_at && taken < seats))
	eligible(mob/living/human/H)
		return ..() && leaves_at
	condition()
		return "Costs [currency_text(currency, price)] for up to four people."
	refusal(mob/living/human/H)
		refresh()
		if (leaves_at && !available()) return "The driver has left."
		. = ..()
		if (. && available() && !leaves_at) return "The driver wants [currency_text(currency, price - paid)]. Hold the money and click the driver."
	used_by(mob/living/human/H)
		taken++
	attackby(obj/item/I, mob/user)
		var/mob/living/human/H = user
		var/obj/map_metadata/extraction_survival/M = map
		if (!istype(H) || !istype(M) || !Adjacent(H) || !M.owned(H) || H.extraction_session.profile["state"] != "raid" || H.extraction_session.transitioning || !available()) return
		if (leaves_at)
			to_chat(H, "The driver has been paid. Get in.")
			return
		var/list/spec = extraction_currency_notes()[I.type]
		if (!spec || spec["currency"] != currency)
			to_chat(H, "The driver only takes [currency_text(currency, price - paid)].")
			return
		var/obj/item/stack/note = I
		var/face = spec["face"]
		var/count = min(note.amount, -round(-(price - paid) / face))
		take_from(H, note, count)
		paid += count * face
		if (paid < price)
			to_chat(H, "The driver wants [currency_text(currency, price - paid)] more.")
			return
		for (var/obj/item/change in extraction_make_notes(currency, paid - price))
			change.forceMove(get_turf(H))
			M.codec.set_raid_provenance(change, TRUE)
			M.track_loot(change)
		leaves_at = world.time + patience
		visible_message("<b>[src]</b> says, \"[H] has paid. I leave in a minute, and I have [seats] seats.\"")

/obj/effect/extraction_exit/gate_guard
	name = "gate guard"
	desc = "The guard lets people through for a gift."
	icon_state = "stop"
	players_only = TRUE
	/// What the guard wants, and what to call it.
	var/wanted = /obj/item/extraction_valuable
	var/wanted_name = "something worth selling, such as a phone or jewellery"
	/// Accounts let through, each with the raid it was for.
	var/tmp/list/let_through
	eligible(mob/living/human/H)
		if (!..()) return FALSE
		var/datum/extraction_session/S = H.extraction_session
		return let_through?[S.owner] == S.profile["raid_sequence"]
	condition()
		return "The guard wants [wanted_name]."
	refusal(mob/living/human/H)
		. = ..()
		if (. && available() && H.extraction_session?.profile["state"] == "raid" && !eligible(H)) return "The guard wants [wanted_name]. Hold it and click the guard."
	attackby(obj/item/I, mob/user)
		var/mob/living/human/H = user
		var/obj/map_metadata/extraction_survival/M = map
		if (!istype(H) || !istype(M) || !Adjacent(H) || !M.owned(H) || H.extraction_session.profile["state"] != "raid" || H.extraction_session.transitioning || !available()) return
		if (eligible(H))
			to_chat(H, "The guard has already let you through.")
			return
		if (!istype(I, wanted) || I.contents.len)
			to_chat(H, "The guard wants [wanted_name].")
			return
		take_from(H, I, 1)
		LAZYINITLIST(let_through)
		let_through[H.extraction_session.owner] = H.extraction_session.profile["raid_sequence"]
		to_chat(H, "The guard takes it and lets you through.")

/obj/effect/extraction_exit/truce
	name = "truce crossing"
	desc = "The people who hold this crossing let a PMC and a Scav out if they come together."
	icon_state = "humansign"
	players_only = TRUE
	/// Raiders whose partner has already left, each with the raid it was for.
	var/tmp/list/may_follow
	/// Returns a conscious raider of the other side standing at this crossing with H, or null.
	proc/partner(mob/living/human/H)
		var/obj/map_metadata/extraction_survival/M = map
		var/side = H.extraction_session.profile["raid_faction"]
		for (var/mob/living/human/other in range(1, src))
			if (other == H || other.stat != CONSCIOUS || !same_storey(other, src) || !M.owned(other)) continue
			var/list/P = other.extraction_session.profile
			if (P["state"] == "raid" && P["raid_faction"] != side) return other
	eligible(mob/living/human/H)
		if (!..()) return FALSE
		var/datum/extraction_session/S = H.extraction_session
		return may_follow?[S.owner] == S.profile["raid_sequence"] || partner(H)
	condition()
		return "Opens to a PMC and a Scav together."
	refusal(mob/living/human/H)
		. = ..()
		if (. && available() && H.extraction_session?.profile["state"] == "raid" && !eligible(H)) return "A PMC and a Scav must stand here together. Once one of you is out, the other can follow."

/// Notes that both raiders at a truce crossing kept their word, before H leaves.
/obj/effect/extraction_exit/proc/leaving(mob/living/human/H)
	return

/obj/effect/extraction_exit/truce/leaving(mob/living/human/H)
	var/mob/living/human/other = partner(H)
	if (!other) return
	LAZYINITLIST(may_follow)
	may_follow[other.extraction_session.owner] = other.extraction_session.profile["raid_sequence"]
	var/obj/map_metadata/extraction_survival/M = map
	M.change_scav_standing(H.extraction_session, 3)
	M.change_scav_standing(other.extraction_session, 3)
	to_chat(other, "[H] is out. You can leave here too, alone if you have to.")

/// Lists the ways out of this raid for the raider, with where they are and what they ask for.
/mob/living/human/proc/extraction_ways_out()
	set category = "IC"
	set name = "Ways Out"
	set desc = "List the extraction points you can use on this raid."
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(M) || !M.owned(src) || extraction_session.profile["state"] != "raid")
		to_chat(src, "You are not on a raid.")
		return
	var/turf/here = get_turf(src)
	var/list/lines = list()
	for (var/obj/effect/extraction_exit/E in extraction_exits())
		if (!M.mission_z(E.z) || (E.allowed_faction != "all" && E.allowed_faction != extraction_session.profile["raid_faction"])) continue
		var/where = E.z == here.z ? "[dir2text(get_dir(here, E))], [get_dist(here, E)] metres" : "on another floor"
		var/state = E.available() ? "" : (E.opens_in() ? " Opens in [max(1, round(E.opens_in() / 600))] min." : " Closed.")
		var/condition = E.condition()
		lines += "<b>[E.name]</b>: [where].[condition ? " [condition]" : ""][state]"
	to_chat(src, lines.len ? jointext(lines, "<br>") : "There is no way out for you here.")
