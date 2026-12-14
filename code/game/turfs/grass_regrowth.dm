// Cut grass grows back (Val 2026-12-13). Cutting grass for grass cuttings
// leaves cut ground, plain dirt that grows grass again in spring unless
// something is built over it: a floor, road or wall (any cover), a roof, or a
// standing structure. Jungle, savanna and semi-arid dirt already regrow by
// their own season passes.

#define GRASS_REGROWTH_CHANCE 60

/turf/floor/dirt/cut_grass
	name = "dirt"
	desc = "Bare earth where grass was cut. It grows back in spring unless something is built over it."

/// Turns grass cut for cuttings into bare ground: cut ground that regrows where plain dirt would form.
/turf/floor/grass/proc/cut_to_ground()
	var/area/A = get_area(src)
	if (map.ID == MAP_NOMADS_DESERT || A.climate == "jungle" || A.climate == "savanna")
		change_the_turf()
		return
	ChangeTurf(/turf/floor/dirt/cut_grass)
	is_mineable = FALSE

/// TRUE when something built over this cut ground stops the grass growing back.
/turf/floor/dirt/cut_grass/proc/regrowth_blocked()
	if ((locate(/obj/covers) in src) || (locate(/obj/roof) in src))
		return TRUE
	for (var/obj/structure/S in src)
		if (S.anchored && S.density)
			return TRUE
	return FALSE

/// Spring regrowth of cut ground, from the spring season pass. Returns TRUE when it grew back.
/turf/floor/dirt/cut_grass/proc/spring_regrow()
	if (regrowth_blocked() || !prob(GRASS_REGROWTH_CHANCE))
		return FALSE
	ChangeTurf(/turf/floor/grass)
	return TRUE

#undef GRASS_REGROWTH_CHANCE
