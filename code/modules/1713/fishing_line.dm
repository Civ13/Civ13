// Playing a fish on the line. On maps that ask for it (fish_fights) a fish
// that takes the hook has to be brought in: click the water to reel, use the
// line in your hand to let some out. The bar over the fisher is how tight the
// line is. At its end the line snaps, and on a slack line the fish shakes the
// hook. Nets and spears land their fish as they always do.

/obj/map_metadata
	/// Whether a fish on the line fights before it is landed.
	var/fish_fights = FALSE

/// Deciseconds between looks at a fish on the line.
#define FIGHT_BEAT 5
/// How far out the fish is when it bites, and where it is gone.
#define FIGHT_START 60
#define FIGHT_GONE 140
#define FIGHT_SNAP 100

/mob/living/human
	/// The fish on this person's line.
	var/tmp/datum/fish_fight/fish_fight = null // owned

/// Returns TRUE when a fish H hooks fights.
/proc/fish_plays_on(mob/living/human/H)
	return map?.fish_fights && istype(H) && H.client && istype(H.get_active_hand(), /obj/item/weapon/fishing)

/datum/fish_fight
	should_save = FALSE
	var/mob/living/human/fisher // holder
	var/obj/item/weapon/fishing/line // holder
	var/turf/water
	var/datum/fishing_ground/ground // holder
	/// TRUE when hooking this fish debited one from ground.stock.
	var/took_ground = FALSE
	/// The fish, until it is landed or lost.
	var/obj/item/fish = null // owned
	/// How strong it is, 1 for an ordinary one.
	var/strength = 1
	/// How far out it is, 0 when it is at the bank.
	var/away = FIGHT_START
	/// How tight the line is, 0 to 100.
	var/tension = 35
	/// What the fisher does: "hold", "reel" or "give".
	var/doing = "reel"
	/// world.time until which the fish runs.
	var/runs_until = 0
	/// Beats in a row the line has hung slack.
	var/slack = 0
	var/datum/progressbar/bar // owned
	var/beat_timer

/// Hooks a fish for H. Returns the fight, or null when there was no fish after all.
/proc/fish_play(mob/living/human/H, turf/water, datum/fishing_ground/G, kind, baited)
	var/list/debit = list()
	var/obj/item/fish = fish_land_one(H, water, G, kind, baited, FALSE, fish_shoal_at(water), debit)
	if (!fish)
		to_chat(H, "Whatever was there got away.")
		return null
	return new /datum/fish_fight(H, water, G, fish, !!debit["took_ground"])

/datum/fish_fight/New(mob/living/human/H, turf/T, datum/fishing_ground/G, obj/item/caught, debited_ground = FALSE)
	fisher = H
	line = H.get_active_hand()
	water = T
	ground = G
	took_ground = !!debited_ground
	fish = caught
	fish.loc = null
	strength = fish.w_class >= ITEM_SIZE_LARGE ? 1.5 : 1
	strength *= rand(80, 130) / 100
	H.fish_fight = src
	H.ocean_fishing = TRUE
	bar = new(H, FIGHT_SNAP, H)
	beat_timer = addtimer(CALLBACK(src, PROC_REF(beat)), FIGHT_BEAT, TIMER_STOPPABLE | TIMER_LOOP)
	playsound(water, 'sound/effects/watersplash.ogg', 40, TRUE)
	to_chat(H, SPAN_NOTICE("<b>Something is on the line!</b> You reel. Click the water to stop reeling or start again. Use \the [line] in your hand to let line out."))
	to_chat(H, "The bar shows how tight the line is. If it fills up, the line snaps.")

/datum/fish_fight/Destroy()
	if (beat_timer)
		deltimer(beat_timer)
		beat_timer = null
	if (fisher)
		fisher.fish_fight = null
		fisher.ocean_fishing = FALSE
	fisher = null
	line = null
	ground = null
	water = null
	QDEL_NULL(bar)
	QDEL_NULL(fish)
	return ..()

/// The fisher starts reeling, or stops.
/datum/fish_fight/proc/reel()
	doing = doing == "reel" ? "hold" : "reel"
	to_chat(fisher, doing == "reel" ? "You reel." : "You hold the line.")

/// The fisher lets line out, or stops.
/datum/fish_fight/proc/give()
	doing = doing == "give" ? "hold" : "give"
	to_chat(fisher, doing == "give" ? "You let line out." : "You hold the line.")

/// Returns TRUE while the fisher still stands there with the line in hand.
/datum/fish_fight/proc/goes_on()
	return !QDELETED(fisher) && !fisher.incapacitated() && !QDELETED(line) && fisher.get_active_hand() == line && fisher.Adjacent(water) && fisher.fishing_footing()

/// Half a second of the fight.
/datum/fish_fight/proc/beat()
	if (!goes_on())
		lose("You let go of the line, and the fish is gone.")
		return
	if (world.time > runs_until && prob(12))
		runs_until = world.time + rand(15, 35)
		to_chat(fisher, SPAN_WARNING("The fish runs!"))
		playsound(water, 'sound/effects/watersplash.ogg', 30, TRUE)
	step_fight(world.time < runs_until, fisher.getStatCoeff("dexterity"))
	bar?.update(tension)
	if (tension >= FIGHT_SNAP)
		line.bait_uses = 0
		playsound(fisher, 'sound/weapons/whipcrack.ogg', 40, TRUE)
		lose("The line snaps! The fish is gone, and the bait with it.")
	else if (slack >= 4)
		lose("The line goes slack. The fish has shaken off the hook.")
	else if (away >= FIGHT_GONE)
		lose("The fish has taken all your line and is gone.")
	else if (away <= 0)
		land()

/// Moves the fish and tightens or loosens the line. runs: the fish is running. hand: how deft the fisher is, 1 for anybody.
/datum/fish_fight/proc/step_fight(runs, hand)
	var/pull = strength * (runs ? 11 : 3)
	switch (doing)
		if ("reel")
			tension += pull + 3 / max(0.5, hand)
			away -= runs ? 1 : 5
		if ("give")
			tension -= 14 - pull / 2
			away += runs ? 6 : 2
		else
			tension += pull - 5
			away += runs ? 2 : 0
	tension = clamp(tension, 0, FIGHT_SNAP)
	slack = tension <= 4 ? slack + 1 : 0

/// The fish is gone.
/datum/fish_fight/proc/lose(words)
	if (fisher)
		to_chat(fisher, SPAN_WARNING(words))
	if (ground && took_ground)
		ground.stock = min(ground.capacity, ground.stock + 1)
	qdel(src)

/// The fish is out of the water.
/datum/fish_fight/proc/land()
	var/obj/item/caught = fish
	var/mob/living/human/H = fisher
	fish = null
	caught.forceMove(get_turf(H))
	if (!H.put_in_inactive_hand(caught) && storey_of(H))
		storey_put_new(caught, storey_of(H))
	to_chat(H, SPAN_NOTICE("You land \a [caught]!"))
	H.adaptStat("dexterity", 1)
	ruin_map_found_fishing(H)
	qdel(src)

/obj/item/weapon/fishing/attack_self(mob/user)
	var/mob/living/human/H = user
	if (istype(H) && H.fish_fight)
		H.fish_fight.give()
		return
	return ..()

#undef FIGHT_BEAT
#undef FIGHT_START
#undef FIGHT_GONE
#undef FIGHT_SNAP
