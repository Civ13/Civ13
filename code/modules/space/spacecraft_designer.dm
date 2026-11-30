// The spacecraft designer window (spacecraft_plan.dm). Placeholder until the
// window lands: shows the plan's summary.
/obj/item/ship_draught/proc/open_spacecraft_designer(mob/living/human/H)
	var/datum/spacecraft_plan/D = spacecraft_plan()
	if (!D)
		D = spacecraft_plan_from_decks("spacecraft", list(list("HA")))
	to_chat(H, D.summary_text())
	qdel(D)
