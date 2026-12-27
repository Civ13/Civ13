// The infection of an Outbreak world. A bite always carries it, a cut
// sometimes, a scratch seldom. Nothing tells the person, and nothing cures it:
// they sicken over about three game days and die, and everyone who dies with
// it gets up again within the minute.

/mob/living/human
	/// ground_minute() this person was infected at, or null.
	var/outbreak_infected = null
	/// How far the sickness has come: the last stage they were told of.
	var/tmp/outbreak_stage = 0

/// Lets a wound of kind ("bite", "cut", "scratch") infect this person.
/mob/living/human/proc/outbreak_infect(kind)
	var/datum/outbreak/O = outbreak()
	if (!O || !isnull(outbreak_infected) || O.settings.infection == "nothing")
		return
	var/chance = kind == "bite" ? 100 : (O.settings.infection == "bites only" ? 0 : (kind == "cut" ? 25 : 7))
	if (prob(chance))
		// Between two and three days, when the host says three.
		outbreak_infected = ground_minute() + rand(0, 20)

/datum/outbreak
	/// People who died a moment ago -> world.time they get up.
	var/list/rising = list()

/// Lets the infection of everyone here run its course. Called every few seconds.
/datum/outbreak/proc/work_infection()
	for (var/mob/living/human/H as anything in dead.people)
		if (!isnull(H.outbreak_infected))
			sicken(H)
	for (var/mob/living/human/H as anything in rising)
		if (world.time < rising[H])
			continue
		rising -= H
		if (!QDELETED(H) && H.stat == DEAD)
			rise(H)

/// Moves H's sickness on.
/datum/outbreak/proc/sicken(mob/living/human/H)
	if (!settings.infection_days)
		return
	var/share = (ground_minute() - H.outbreak_infected) / (settings.infection_days * GROUND_DAY_MINUTES)
	var/stage = share < 0.15 ? 0 : (share < 0.4 ? 1 : (share < 0.7 ? 2 : (share < 0.9 ? 3 : 4)))
	if (stage > H.outbreak_stage)
		H.outbreak_stage = stage
		switch (stage)
			if (1)
				to_chat(H, SPAN_WARNING("You feel on edge, and you can't say why."))
				H.adjust_mood(-10, "a bad feeling")
			if (2)
				to_chat(H, SPAN_WARNING("You feel sick, and hot."))
				H.adjust_mood(-10, "feeling sick")
			if (3)
				to_chat(H, SPAN_DANGER("You are burning with fever."))
			if (4)
				to_chat(H, SPAN_DANGER("You can hardly stand. You are dying."))
	if (stage >= 2 && prob(4))
		H.emote(pick("cough", "shiver"))
	if (stage >= 3)
		H.bodytemperature = max(H.bodytemperature, 312.5)
		if (prob(5))
			H.adjustToxLoss(1)
	if (stage >= 4 && prob(25))
		H.adjustToxLoss(3)
	if (share >= 1)
		H.visible_message(SPAN_DANGER("[H] shudders and stops breathing."), SPAN_DANGER("<b>Everything goes quiet.</b>"))
		H.death()
		fell(H)

/// Somebody died: with the infection in them, or where everyone has it, they get up soon.
/datum/outbreak/proc/fell(mob/living/human/H)
	if (QDELETED(H) || !isnull(rising[H]) || (isnull(H.outbreak_infected) && settings.infection != "everyone"))
		return
	rising[H] = world.time + rand(20, 60) * 10

/// Makes the body H get up as one of the dead, with everything it carried.
/datum/outbreak/proc/rise(mob/living/human/H)
	var/turf/T = get_turf(H)
	if (!T || !H.get_organ("head"))
		return
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = new(T)
	Z.once = TRUE
	Z.name = H.real_name
	Z.desc = "You can still tell who it was."
	Z.build = 1
	Z.face = outbreak_face_of(H)
	Z.bodyparts = outbreak_body_parts()
	Z.pose = WALKER_STANDING
	Z.set_pose(WALKER_DOWN, 30)
	if (storey_of(H))
		Z.npc_loft_wake_on(storey_of(H))
	var/list/worn = list()
	for (var/obj/item/I in list(H.w_uniform, H.shoes, H.wear_suit, H.head, H.back))
		worn += I.type
	Z.dress(worn)
	for (var/obj/item/I in H.contents)
		if (istype(I, /obj/item/organ) || I.nodrop)
			continue
		H.drop_from_inventory(I, Z)
		if (I.loc != Z)
			I.forceMove(Z)
	T.visible_message(SPAN_DANGER("<b>[H] gets up again.</b>"))
	if (H.key)
		H.ghostize(FALSE)
	qdel(H)
