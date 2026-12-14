// Free diving: down to the seabed on one breath (docs/river-flow.md, "Free diving").
//
// A swimmer in the open sea may Dive down the water storeys under them
// (storey_sea_diving.dm), holding the breath their swimming skill gives them
// (swimming.dm: 10 seconds at 100, 60 at 250). Down there they swim about,
// may pick up what has sunk to the seabed, and Surface again before the
// breath runs out. Anyone can reach the shelf near the coast; open
// water needs a swimming skill of 200. The deep and the abyss stay for sealed
// suits. When the breath runs out the diver kicks for the surface and arrives
// half drowned, or drowns where they are if a hull is overhead; anyone who
// passes out down there drowns. Breath refills at the surface three seconds a
// second, so a long dive needs a rest between. A dive mask and a scuba set
// breathe for the diver instead (scuba.dm).

#define FREE_DIVE_OPEN_SKILL 200
#define FREE_DIVE_WARN_AT 5 // seconds of breath left

// The deepest zone this diver may reach on a breath.
/// Returns the deepest sea zone this human can free dive to.
/mob/living/human/proc/free_dive_zone_limit()
	if (scuba_ready())
		var/obj/item/pressure_tank/A = back
		return dive_mix_scuba_zone(A.gas_mix) // breathing from a scuba set (scuba.dm, dive_gas_mixes.dm)
	if (diving_bell_near(get_turf(src)))
		return SEA_ZONE_OPEN // working from a diving bell (diving_bell.dm)
	return swimming_skill() >= FREE_DIVE_OPEN_SKILL ? SEA_ZONE_OPEN : SEA_ZONE_SHELF

// Breathing down here is the held breath (handle_drowning), not the open air.
/mob/living/human/outside_exposure_step(turf/T)
	if ((submerged_built_hull_deck(T) || (free_diving && sea_storey_under(src))) && !pressure_suit_sealed())
		return FALSE
	return ..()

// Dives from the surface down the water storeys (storey_sea_diving.dm).
/// Has this human dive from the open sea down the water storeys. Returns FALSE if they cannot.
/mob/living/human/proc/free_dive()
	if (stat || restrained() || buckled)
		return FALSE
	if (sea_storey_under(src) || sea_storey_diving_on())
		return sea_storey_dive()
	if (free_diving)
		to_chat(src, SPAN_WARNING("You are already under the water."))
		return FALSE
	to_chat(src, SPAN_WARNING("The water here is too shallow to dive."))
	return FALSE

// Swims back up to the open sea above. forced: the breath has run out.
/// Has this human swim up to the surface. Forced ascents skip the hull check.
/mob/living/human/proc/free_dive_surface(forced = FALSE)
	return swim_to_surface(forced)

// Both ascent paths commit breathing and decompression only after moving.
/mob/living/human/proc/swim_to_surface(forced, after_safety_stop = FALSE)
	if (sea_storey_under(src))
		return sea_storey_surface(forced, after_safety_stop)
	var/turf/T = get_turf(src)
	if (free_diving && submerged_built_hull_deck(T))
		if (!forced)
			to_chat(src, SPAN_WARNING("The deck over the hold blocks a direct ascent. Get clear of the hull first."))
		return FALSE
	free_diving = FALSE
	return FALSE

// One life tick of a free dive (from handle_drowning).
/// Per tick update for a free diving human at turf T.
/mob/living/human/proc/free_dive_tick(turf/T)
	drowning = FALSE
	if (water_overlay)
		water_overlay = FALSE
		if (plane == FLOOR_PLANE)
			plane = GAME_PLANE
		if (!on_fire)
			overlays_standing[25] = null
	if (stat)
		// Passed out down here: no breath, no way up.
		drowning = TRUE
		adjustOxyLoss(10)
		return
	if (scuba_ready())
		// Breathing from the set (scuba.dm): the held breath stays full.
		scuba_breathe(T)
		swim_refill_breath()
		swim_train(T)
		return
	if (nitrogen_load > 0 || helium_load > 0)
		scuba_nitrogen_step(T, FALSE)
	// Standing in a diving bell: breathe its air (diving_bell.dm).
	var/obj/structure/diving_bell/bell = diving_bell_at(T, sea_storey_under(src) ? storey_of(src) : null)
	if (bell && bell.breathe())
		swim_refill_breath()
		swim_train(T)
		return
	if (swim_breath < 0)
		swim_breath = swim_breath_max()
	swim_breath = max(0, swim_breath - 1)
	if (swim_breath <= 0)
		if (!free_dive_surface(TRUE))
			drowning = TRUE
			to_chat(src, SPAN_DANGER(persistence_save_active() ? "You are out of breath and cannot surface during the save!" : "You are out of breath and can't reach the surface! You are drowning!"))
			adjustOxyLoss(10)
		return
	if (swim_breath <= FREE_DIVE_WARN_AT && swim_breath > FREE_DIVE_WARN_AT - 1)
		to_chat(src, SPAN_DANGER("Your chest is burning. Surface now!"))
	swim_train(T)

/// Verb that dives from the open sea to the seabed on one breath.
/mob/living/human/verb/dive_verb()
	set name = "Dive"
	set desc = "Dive from the open sea to the seabed below on one breath."
	set category = "IC"
	free_dive()

/// Verb that swims back up from the seabed to the open sea.
/mob/living/human/verb/surface_verb()
	set name = "Surface"
	set desc = "Swim back up from the seabed to the open sea."
	set category = "IC"
	surface_from_seabed()

// Surface on a held breath or scuba, or drop a suit's weights. Shared by the
// Surface verb and the HUD up button (multiz/floor_buttons.dm).
/// Swims this human up from the seabed, unless a hull deck blocks the way.
/mob/living/human/proc/surface_from_seabed()
	if (sea_storey_under(src))
		return sea_storey_surface()
	if (!free_diving)
		if (submerged_built_hull_deck(get_turf(src)))
			to_chat(src, SPAN_WARNING("The deck over the hold blocks a direct ascent. Get clear of the hull first."))
			return FALSE
		to_chat(src, SPAN_WARNING("You are not under the water."))
		return FALSE
	return free_dive_surface()

// What the HUD up and down buttons do in the sea: "Surface" on the seabed,
// "Dive" swimming over the seabed, else null. Looks at the water only, so a
// tired swimmer still sees Dive lit and pressing it says why not.
/// Returns the up or down action text offered to this human for the given direction.
/mob/living/human/proc/sea_updown_offer(direction)
	var/storey_offer = sea_storey_updown_offer(direction)
	if (storey_offer)
		return storey_offer
	if (direction == UP && (free_diving || (submerged_built_hull_deck(get_turf(src)) && seabed_diving_rating())))
		return "Surface"
	return null

#undef FREE_DIVE_OPEN_SKILL
#undef FREE_DIVE_WARN_AT
