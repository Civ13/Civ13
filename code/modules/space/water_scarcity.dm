// ============================================================
// Water on airless worlds (space settlement)
// ------------------------------------------------------------
// An ordinary sink, well, puddle, shower or bathtub draws on ground water
// that never runs out. Mars and the Moon have none, so there a newly built
// one starts dry and never refills: settlers get water from ice (the ice
// melter, the electrolyser), the habitat water recycler, or a water tap and
// piped shower on a pipe network (factory_plumbing.dm), all of which run out.
// Nothing is changed on a restored fixture; it just stops refilling.
// ============================================================

// TRUE on a barren world (Mars, the Moon and their colonies).
/// Returns TRUE when the current map is the barren world.
/proc/barren_world()
	return istype(map, /obj/map_metadata/nomads/barren)

/obj/structure/sink/on_runtime_spawn()
	..()
	if (barren_world())
		volume = 0

// The parent keeps the refill loop going; here its top-up is taken back.
/obj/structure/sink/refill()
	if (!barren_world())
		return ..()
	var/kept = volume
	..()
	volume = kept

/obj/structure/shower/attack_hand(mob/M as mob)
	if (!on && barren_world() && !istype(src, /obj/structure/shower/piped) && !on_mains())
		to_chat(M, SPAN_WARNING("Nothing comes out of \the [src]. There is no ground water here; use a piped shower."))
		return
	return ..()

// A shower left running from before stops on a barren world.
/obj/structure/shower/process()
	if (on && barren_world() && !istype(src, /obj/structure/shower/piped) && !on_mains())
		on = FALSE
		update_icon()
		return
	return ..()

// Bathtubs check the same in their own fill and process (bathtubs.dm).
