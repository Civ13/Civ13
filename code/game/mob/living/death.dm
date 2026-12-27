/mob/living/maim()

	Weaken(5)
	adjustBruteLoss(50)

	var/appendages = 0
	var/list/arms = list()
	var/list/legs = list()

	if (ishuman(src))
		var/mob/living/human/H = src
		for (var/obj/item/organ/external/arm/A in H.organs)
			++appendages
			arms += A

		for (var/obj/item/organ/external/leg/L in H.organs)
			++appendages
			legs += L

	// combine and shuffle arms and legs so we don't bias either
	for (var/obj/item/organ/external/E in shuffle(arms|legs))
		if (prob(85) && prob(round(100/(arms.len+legs.len))))
			E.droplimb()
			--appendages

	if (!appendages)
		crush()

	for(var/mob/living/human/NB in view(6,src))
		if (!NB.orc)
			NB.adjust_mood(-(10), "seeing a death")

var/global/datum/deadline_queue/animal_corpse_queue = null

/proc/process_animal_corpse_decay()
	if (!animal_corpse_queue || !animal_corpse_queue.count)
		return
	var/list/due = animal_corpse_queue.pop_due(world.time, 64)
	for (var/mob/living/L in due)
		if (!QDELETED(L) && L.stat == DEAD)
			dead_mob_list -= L
			qdel(L)
	if (animal_corpse_queue.count > 0)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(process_animal_corpse_decay)), 50, TIMER_UNIQUE)

/proc/delayed_decay(var/mob/living/L, var/timer = 3000)
	if (QDELETED(L))
		return
	if (!animal_corpse_queue)
		animal_corpse_queue = new /datum/deadline_queue(50)
	animal_corpse_queue.schedule(L, world.time + max(10, timer))
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(process_animal_corpse_decay)), 50, TIMER_UNIQUE)
