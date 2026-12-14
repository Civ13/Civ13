// Mechanical power: prime movers that drive the workshop machines beside them.
//
// A treadwheel, horse gin, mill wheel or windmill turns the fastened workshop
// machines within one tile of it, and a driven machine finishes each step of
// its work sooner. Line shafts, gear boxes, clutches and rope drives
// (transmission.dm) carry a mover's drive further. There is no network object
// and nothing ticks: a machine asks mechanical_drive_factor() when it starts a
// step, and the answer is worked out from what stands around it at that
// moment. Each mover gives the drive torque (N.m) and power (its strength,
// half a kilowatt a unit); each driven machine needs a minimum torque before
// it turns at all, and draws power while it works. Machines take the torque
// nearest a mover first, and any the drive cannot turn stall; when the
// machines that do turn draw more than the movers' strength, they all slow.

#define MECHANICAL_DRIVE_REACH 1
#define MECHANICAL_MIN_TIME 5
#define MECHANICAL_DRIVE_SEARCH_LIMIT 64

/obj/structure/workshop_machine/mover
	name = "prime mover"
	icon = 'icons/obj/mechanical_power.dmi'
	drive_draw = 0
	var/drive_factor = 1 // a driven step takes this share of its hand time
	var/drive_capacity = 1 // how many machines' draw it turns at full speed
	var/drive_torque = 0 // N.m it gives while turning; 0 gives MECHANICAL_TORQUE_PER_STRENGTH a unit of strength
	var/base_state = ""

// Why the mover is standing still, or null when it turns.
/// Returns the reason this power source is not turning. Overridden by subtypes.
/obj/structure/workshop_machine/mover/proc/idle_reason()
	return "It has nothing to turn it."

/// Returns TRUE when the mover is anchored and has nothing stopping it turning.
/obj/structure/workshop_machine/mover/proc/turning()
	return anchored && isturf(loc) && !idle_reason() && !machine_broken_slot(src)

// The share of hand time a step takes right now; 1 when standing still.
/// Returns the speed factor the mover gives, or 1 when it is not turning.
/obj/structure/workshop_machine/mover/proc/current_factor()
	return turning() ? drive_factor : 1

// The draw it turns at full speed right now; 0 when standing still.
/// Returns the drive capacity the mover offers, or 0 when it is not turning.
/obj/structure/workshop_machine/mover/proc/current_capacity()
	return turning() ? drive_capacity : 0

// The torque it gives the drive right now; 0 when standing still.
/// Returns the torque in N.m the mover gives, or 0 when it is not turning.
/obj/structure/workshop_machine/mover/proc/current_torque()
	if (!turning())
		return 0
	return drive_torque || drive_capacity * MECHANICAL_TORQUE_PER_STRENGTH

/obj/structure/workshop_machine/mover/update_icon()
	icon_state = turning() ? "[base_state]_on" : base_state

/obj/structure/workshop_machine/mover/examine(mob/user, distance)
	..(user, distance)
	update_icon()
	if (!anchored)
		to_chat(user, SPAN_WARNING("It is not fastened down."))
	else if (turning())
		to_chat(user, SPAN_NOTICE("On its own it gives [current_torque()] Nm and [mechanical_kw_text(current_capacity())]."))
		mechanical_drive_report(mechanical_drive_load(src), user)
	else
		to_chat(user, SPAN_WARNING(idle_reason() || "A worn-out part stops it turning."))

/obj/structure/workshop_machine/mover/attack_hand(mob/living/human/H)
	if (istype(H))
		examine(H, 1)

/obj/structure/workshop_machine/mover/attackby(obj/item/I, mob/living/human/H)
	if (!istype(H))
		return
	if (handle_machine_tool(I, H))
		update_icon()
		return
	return ..()

// Adds W to the drive search when it is a fastened mover or a transmission
// part that carries drive right now.
/// Adds the workshop machine W to the drive network lists of movers and parts, queuing movers for scanning.
/proc/mechanical_drive_join(obj/structure/workshop_machine/W, list/movers, list/parts, list/queue)
	if (QDELETED(W) || !W.anchored || !isturf(W.loc))
		return
	// A worn-out part stops a mover or a shaft passing drive (machine_slots.dm).
	if (machine_broken_slot(W))
		return
	if (istype(W, /obj/structure/workshop_machine/mover))
		if (!(W in movers))
			movers += W
			queue += W
		return
	if (istype(W, /obj/structure/workshop_machine/transmission))
		var/obj/structure/workshop_machine/transmission/P = W
		if (!(P in parts) && P.carries())
			parts += P
			queue += P

// What drives A right now, as a list indexed by the DRIVE_LOAD_* defines:
// the best share of hand time among the turning movers, their summed strength,
// the draw of the machines that turn, whether a joined line shaft is too long,
// the torque the drive gives and the torque its machines take, whether A
// itself stalls, how many machines stall and the weakest shaft's rating.
// Movers within reach of A count, and so do movers joined to A through
// transmission parts. Machines take torque in order from the movers outwards;
// one the torque left cannot turn stalls and draws nothing.
/// Scans the drive network around A and returns its load figures as a list.
/proc/mechanical_drive_load(atom/A, update_source_icons = TRUE)
	. = list(1, 0, 0, FALSE, 0, 0, FALSE, 0, 0)
	var/turf/T = get_turf(A)
	if (!T)
		return
	var/list/movers = list()
	var/list/parts = list()
	var/list/queue = list()
	if (istype(A, /obj/structure/workshop_machine))
		mechanical_drive_join(A, movers, parts, queue)
	// Drive passes only between things on one storey, but for a pair of gear boxes (transmission.dm).
	var/atom/movable/machine = ismovable(A) ? A : null
	for (var/obj/structure/workshop_machine/W in range(MECHANICAL_DRIVE_REACH, T))
		if (W != A && (machine ? storey_same_actual_floor(W, machine) : storey_of(W) == 0))
			mechanical_drive_join(W, movers, parts, queue)
	var/i = 1
	while (i <= queue.len && queue.len < MECHANICAL_DRIVE_SEARCH_LIMIT)
		var/obj/structure/workshop_machine/N = queue[i++]
		for (var/obj/structure/workshop_machine/W in range(1, N))
			if (storey_same_actual_floor(W, N))
				mechanical_drive_join(W, movers, parts, queue)
		if (istype(N, /obj/structure/workshop_machine/transmission))
			var/obj/structure/workshop_machine/transmission/P = N
			for (var/obj/structure/workshop_machine/W in P.linked_parts())
				mechanical_drive_join(W, movers, parts, queue)
	if (parts.len && transmission_run_too_long(parts, queue.len >= MECHANICAL_DRIVE_SEARCH_LIMIT))
		.[DRIVE_LOAD_TOO_LONG] = TRUE
		// The shaft binds: only the movers right beside A still drive it.
		parts = list()
		var/list/near = list()
		for (var/obj/structure/workshop_machine/mover/M in movers)
			if (M == A || get_dist(M, T) <= MECHANICAL_DRIVE_REACH)
				near += M
		movers = near
	var/best = 1
	var/capacity = 0
	var/torque = 0
	for (var/obj/structure/workshop_machine/mover/M in movers)
		var/factor = M.current_factor()
		if (update_source_icons)
			M.update_icon()
		if (factor < 1)
			best = min(best, factor)
			capacity += M.current_capacity()
			torque += M.current_torque()
	// A run passes no more torque than its weakest part carries; past that it slips.
	var/limit = 0
	for (var/obj/structure/workshop_machine/transmission/P in parts)
		limit = limit ? min(limit, P.max_torque) : P.max_torque
	if (limit && torque > limit)
		torque = limit
	// A real step (not a preview) wears the movers and shafts turning it.
	if (update_source_icons && best < 1)
		mechanical_drive_wear(movers + parts)
		// Sails left turning in a gale wear twice as fast.
		for (var/obj/structure/workshop_machine/mover/windmill/W in movers)
			if (W.turning() && W.wind_speed() >= 4)
				mechanical_drive_wear(list(W))
	var/draw = 0
	var/used = 0
	var/stalls = 0
	var/asker_stalls = FALSE
	var/list/counted = list()
	for (var/obj/structure/workshop_machine/N in mechanical_drive_order(movers, parts))
		for (var/obj/structure/S in range(MECHANICAL_DRIVE_REACH, N))
			if (S.drive_draw > 0 && S.anchored && !(S in counted) && storey_same_actual_floor(S, N))
				counted += S
				if (best >= 1)
					continue
				var/need = S.drive_min_torque()
				if (used + need <= torque)
					used += need
					draw += S.drive_draw
				else
					stalls++
					if (S == A)
						asker_stalls = TRUE
	// Whatever asked is drawing on the drive too: a pump, a lift or a machine
	// that is not a driven workshop machine.
	if (!(A in counted) && !istype(A, /obj/structure/workshop_machine/mover) && !istype(A, /obj/structure/workshop_machine/transmission) && best < 1)
		var/obj/structure/S = A
		var/need = (istype(S) && S.drive_draw > 0) ? S.drive_min_torque() : MECHANICAL_TORQUE_PER_DRAW
		if (used + need <= torque)
			used += need
			draw += (istype(S) && S.drive_draw > 0) ? S.drive_draw : 1
		else
			stalls++
			asker_stalls = TRUE
	// Engines on belt pulleys pay for the work their machines do.
	if (update_source_icons && draw)
		for (var/obj/structure/workshop_machine/mover/belt_pulley/B in movers)
			B.bill_engine(draw, capacity)
	.[DRIVE_LOAD_BEST] = best
	.[DRIVE_LOAD_POWER] = capacity
	.[DRIVE_LOAD_DRAW] = draw
	.[DRIVE_LOAD_TORQUE] = torque
	.[DRIVE_LOAD_TORQUE_USED] = used
	.[DRIVE_LOAD_STALLED] = asker_stalls
	.[DRIVE_LOAD_STALL_COUNT] = stalls
	.[DRIVE_LOAD_SHAFT_LIMIT] = limit

// The movers first, then the transmission parts in the order the drive
// reaches them from the movers, so the machines nearest a mover take their
// torque first. Parts it cannot reach that way come last.
/// Returns the movers and parts of one drive ordered outwards from the movers.
/proc/mechanical_drive_order(list/movers, list/parts)
	var/list/ordered = movers.Copy()
	var/list/left = parts.Copy()
	var/i = 1
	while (i <= ordered.len && left.len)
		var/obj/structure/workshop_machine/N = ordered[i++]
		var/list/next = list()
		for (var/obj/structure/workshop_machine/transmission/P in left)
			if (P.z == N.z && !storey_blocks(P, N) && get_dist(P, N) <= 1)
				next += P
		if (istype(N, /obj/structure/workshop_machine/transmission))
			var/obj/structure/workshop_machine/transmission/L = N
			for (var/obj/structure/workshop_machine/transmission/P in L.linked_parts())
				if ((P in left) && !(P in next))
					next += P
		left -= next
		ordered += next
	ordered += left
	return ordered

// Text for a power in kW from a strength or draw.
/// Returns strength as kilowatts text, such as "1.5 kW".
/proc/mechanical_kw_text(strength)
	return "[round(strength * MECHANICAL_KW_PER_STRENGTH, 0.1)] kW"

// The shaft gauge lines every mover, shaft part and driven machine shows.
/// Tells user the torque, power and stalls of the drive whose load is given.
/proc/mechanical_drive_report(list/load, mob/user)
	if (load[DRIVE_LOAD_BEST] >= 1)
		return
	to_chat(user, SPAN_NOTICE("The drive gives [load[DRIVE_LOAD_TORQUE]] Nm, and the machines turning on it take [load[DRIVE_LOAD_TORQUE_USED]] Nm. It gives [mechanical_kw_text(load[DRIVE_LOAD_POWER])] against a draw of [mechanical_kw_text(load[DRIVE_LOAD_DRAW])], so they work in [round(mechanical_load_factor(load) * 100)]% of the usual time."))
	if (load[DRIVE_LOAD_SHAFT_LIMIT] && load[DRIVE_LOAD_TORQUE] >= load[DRIVE_LOAD_SHAFT_LIMIT])
		to_chat(user, SPAN_WARNING("Its shaft slips: the weakest part carries no more than [load[DRIVE_LOAD_SHAFT_LIMIT]] Nm."))
	if (load[DRIVE_LOAD_STALL_COUNT])
		to_chat(user, SPAN_WARNING("Machines standing stalled on it for want of torque: [load[DRIVE_LOAD_STALL_COUNT]]. Add a mover, or throw out a clutch to shed load."))
	if (load[DRIVE_LOAD_TOO_LONG])
		to_chat(user, SPAN_WARNING("The line shaft joined to it is too long to turn."))

// Examine line for a driven machine: whether it turns, and why not.
/// Tells user how the drive reaching the driven structure S stands.
/proc/mechanical_drive_examine(obj/structure/S, mob/user)
	if (!S.anchored || !isturf(S.loc) || !within_reach(S, user, 2))
		return
	var/list/load = mechanical_drive_load(S, FALSE)
	if (load[DRIVE_LOAD_BEST] >= 1)
		return
	if (load[DRIVE_LOAD_STALLED])
		to_chat(user, SPAN_WARNING("It stands stalled: it needs [S.drive_min_torque()] Nm to turn, and the drive has [max(0, load[DRIVE_LOAD_TORQUE] - load[DRIVE_LOAD_TORQUE_USED])] Nm left for it."))
	mechanical_drive_report(load, user)

// The share of hand time a step takes on a drive with this load: the best
// mover's share while strength covers the draw, closing on hand time as the
// draw outgrows it.
/// Returns the speed factor from a load list, between the worst case and 1 depending on the share of power available.
/proc/mechanical_load_factor(list/load)
	var/best = load[DRIVE_LOAD_BEST]
	if (best >= 1 || load[DRIVE_LOAD_STALLED])
		return 1
	var/share = min(1, load[DRIVE_LOAD_POWER] / max(1, load[DRIVE_LOAD_DRAW]))
	return 1 - (1 - best) * share

// The best drive reaching A: the share of hand time a step takes, or 1 when
// nothing drives it.
/// Returns the speed factor of the drive network that A is connected to.
/proc/mechanical_drive_factor(atom/A, update_source_icons = TRUE)
	return mechanical_load_factor(mechanical_drive_load(A, update_source_icons))

// How long a step of base_time takes at this machine right now.
/// Returns base_time scaled by the machine's mechanical drive, never below the minimum.
/obj/structure/workshop_machine/proc/driven_time(base_time)
	machine_wear(src) // one job on its own parts (machine_slots.dm)
	return max(MECHANICAL_MIN_TIME, round(base_time * mechanical_drive_factor(src)))

//////////////////////////////////////////////////////////////////////////////
// Treadwheel: someone walks inside it.

/obj/structure/workshop_machine/mover/treadwheel
	name = "treadwheel"
	desc = "A great wooden wheel a person walks inside. While someone stands in it and treads, the fastened workshop machines and hoists next to it work in two thirds of the time."
	icon_state = "treadwheel"
	base_state = "treadwheel"
	density = FALSE
	drive_factor = 0.65
	drive_capacity = 1
	drive_torque = 600

/obj/structure/workshop_machine/mover/treadwheel/idle_reason()
	for (var/mob/living/human/H in storey_contents(loc, src))
		if (!H.stat && !H.lying && !H.restrained())
			return null
	return "Nobody is treading it. Someone has to stand inside the wheel."

//////////////////////////////////////////////////////////////////////////////
// Horse gin: a horse or an ox walks round it.

var/global/list/horse_gin_animals = list(
	/mob/living/simple_animal/horse,
	/mob/living/simple_animal/cattle,
)

/obj/structure/workshop_machine/mover/horse_gin
	name = "horse gin"
	desc = "A capstan with a long sweep for a draught animal. While a living horse or head of cattle stands next to it, the fastened workshop machines and hoists next to it work in half the time."
	icon_state = "horse_gin"
	base_state = "horse_gin"
	drive_factor = 0.5
	drive_capacity = 2
	drive_torque = 1600

/obj/structure/workshop_machine/mover/horse_gin/idle_reason()
	for (var/mob/living/simple_animal/A in range(1, src))
		if (A.stat == DEAD || storey_out_of_reach(src, A))
			continue
		for (var/kind in horse_gin_animals)
			if (istype(A, kind))
				return null
	return "No horse or ox is at the sweep. Lead one next to the gin."

//////////////////////////////////////////////////////////////////////////////
// Mill wheel: flowing water beside it.

/obj/structure/workshop_machine/mover/mill_wheel
	name = "mill wheel"
	desc = "An undershot water wheel on a timber frame. Fastened on the bank beside flowing water, it drives the workshop machines and hoists next to it in two fifths of the time."
	icon_state = "mill_wheel"
	base_state = "mill_wheel"
	drive_factor = 0.4
	drive_capacity = 3
	drive_torque = 2000 // at a normal river; water_head() scales it

/obj/structure/workshop_machine/mover/mill_wheel/idle_reason()
	if (race_fed_until > world.time) // a mill race off an aqueduct (aqueducts.dm)
		return null
	for (var/turf/T in range(1, src))
		if (river_current_direction(T))
			return null
	return "There is no flowing water beside it. Still water and ice will not turn the wheel."

// How hard the river turns the wheel: three quarters at low water, all of it
// at a normal river, up to half again in flood (river_current_power_factor).
// A wheel fed only by a mill race turns as on a normal river.
/// Returns the water's share of the wheel's normal strength, from 0.75 to 1.5.
/obj/structure/workshop_machine/mover/mill_wheel/proc/water_head()
	var/best = 0
	for (var/turf/T in range(1, src))
		if (river_current_direction(T))
			best = max(best, river_current_power_factor(T))
	return best ? 0.5 + best / 2 : 1

// A mill race off an aqueduct gives a full head of water: one more machine.
/obj/structure/workshop_machine/mover/mill_wheel/current_capacity()
	if (!turning())
		return 0
	var/strength = max(1, round(drive_capacity * water_head()))
	return race_fed_until > world.time ? strength + 1 : strength

// The river sets its torque too, and a mill race adds 800 Nm.
/obj/structure/workshop_machine/mover/mill_wheel/current_torque()
	if (!turning())
		return 0
	var/torque = round(drive_torque * water_head())
	return race_fed_until > world.time ? torque + 800 : torque

//////////////////////////////////////////////////////////////////////////////
// Windmill: open sky and a wind.

/obj/structure/workshop_machine/mover/windmill
	name = "windmill"
	desc = "A post mill with four cloth sails. Fastened under open sky, it drives the workshop machines and hoists next to it whenever the wind blows: harder in a stronger wind, and not at all in a calm. Use it to set or release its brake; left turning in a gale, its sails wear twice as fast."
	icon_state = "windmill"
	base_state = "windmill"
	drive_factor = 0.5
	var/braked = FALSE

/// Returns the wind speed at the windmill from 0 to 4.
/obj/structure/workshop_machine/mover/windmill/proc/wind_speed()
	return map ? clamp(round(weather_wind_at(src)), 0, 4) : 0

/obj/structure/workshop_machine/mover/windmill/idle_reason()
	if (braked)
		return "Its brake is set. Use it to release the brake."
	// Out of doors, on a rooftop, and not in a cellar or under a floor (storey_sky.dm).
	if (!storey_open_sky(src))
		return "It needs open sky to catch the wind."
	if (!wind_speed())
		return "The air is calm and the sails hang still."
	return null

// Light wind 70%, moderate 50%, strong or gale 40% of hand time.
/obj/structure/workshop_machine/mover/windmill/current_factor()
	if (!turning())
		return 1
	switch (wind_speed())
		if (1)
			return 0.7
		if (2)
			return drive_factor
	return 0.4

// Light wind turns one machine, moderate two, strong or gale three.
/obj/structure/workshop_machine/mover/windmill/current_capacity()
	if (!turning())
		return 0
	return min(3, wind_speed())

// Light wind 500 Nm, moderate 1,000, strong or gale 1,800.
/obj/structure/workshop_machine/mover/windmill/current_torque()
	if (!turning())
		return 0
	switch (wind_speed())
		if (1)
			return 500
		if (2)
			return 1000
	return 1800

/// Sets or releases the brake according to want. Returns TRUE when it changed.
/obj/structure/workshop_machine/mover/windmill/proc/set_braked(want)
	if (want == braked)
		return FALSE
	braked = want
	update_icon()
	playsound(src, 'sound/items/Ratchet.ogg', 40, TRUE)
	return TRUE

/obj/structure/workshop_machine/mover/windmill/attack_hand(mob/living/human/H)
	if (!istype(H) || !anchored)
		return ..()
	set_braked(!braked)
	H.visible_message(SPAN_NOTICE("[H] [braked ? "sets" : "releases"] the brake on \the [src]."), SPAN_NOTICE("You [braked ? "set" : "release"] the brake on \the [src]."))

//////////////////////////////////////////////////////////////////////////////
// Trip hammer: a driven hammer beside an anvil.
//
// It does nothing by hand. Fastened next to an anvil, with a prime mover
// turning next to the hammer, it does the heavy striking: forging at that
// anvil takes half the time. The anvil asks forge_time() when a job starts.

#define TRIP_HAMMER_FACTOR 0.5
#define FORGE_MIN_TIME 10

// Machines that help at an anvil. A "hammer" takes the heavy striking for
// every job; a "fitting" machine (machine_shop.dm) takes one class of work.
// The best hammer and the best fitting machine next to the anvil both count.
/obj/structure/workshop_machine
	var/forge_role = null

// The share of a forging job of this recipe category left to do by hand with
// this machine helping: 1 when it gives no help right now.
/// Returns the factor this machine gives to forge time for category. 1 by default.
/obj/structure/workshop_machine/proc/forge_factor(category, preview = FALSE)
	return 1

// Called when a job this machine helps with starts.
/// Plays the working animation when the forge uses this machine.
/obj/structure/workshop_machine/proc/forge_used()
	flick("[initial(icon_state)]_on", src)

/obj/structure/workshop_machine/trip_hammer
	name = "trip hammer"
	desc = "A heavy iron hammer head on a pivoted beam, lifted and dropped by a cam shaft. Fasten it next to an anvil and next to a turning treadwheel, horse gin, mill wheel or windmill: forging at that anvil then takes half the time."
	icon = 'icons/obj/mechanical_power.dmi'
	icon_state = "trip_hammer"
	forge_role = "hammer"
	var/working_text = "The cam shaft is turning. Forging at an anvil next to it takes half the time."
	var/idle_text = "Nothing is turning its cam shaft. It needs a turning prime mover next to it."

// TRUE while a prime mover next to the fastened hammer is turning.
/// Returns TRUE when the trip hammer is anchored and powered to strike.
/obj/structure/workshop_machine/trip_hammer/proc/striking(preview = FALSE)
	return anchored && isturf(loc) && mechanical_drive_factor(src, !preview) < 1

/obj/structure/workshop_machine/trip_hammer/forge_factor(category, preview = FALSE)
	return striking(preview) ? TRIP_HAMMER_FACTOR : 1

/obj/structure/workshop_machine/trip_hammer/examine(mob/user, distance)
	..(user, distance)
	if (!anchored)
		to_chat(user, SPAN_WARNING("It is not fastened down."))
	else if (striking())
		to_chat(user, SPAN_NOTICE(working_text))
	else
		to_chat(user, SPAN_WARNING(idle_text))

/obj/structure/workshop_machine/trip_hammer/attack_hand(mob/living/human/H)
	if (istype(H))
		examine(H, 1)

/obj/structure/workshop_machine/trip_hammer/attackby(obj/item/I, mob/living/human/H)
	if (!istype(H))
		return
	if (handle_machine_tool(I, H))
		return
	return ..()

// How long a forging job of base_time takes at this anvil right now. category
// is the recipe's anvil category, or null for work that has none.
/// Returns the forging time for base_time at this anvil, reduced by nearby powered machines.
/obj/structure/anvil/proc/forge_time(base_time, category = null, use_assists = TRUE, list/preview_cache = null)
	var/list/assists = islist(preview_cache) ? preview_cache[category] : null
	if (!islist(assists))
		var/list/chosen = list()
		var/list/factors = list()
		for (var/obj/structure/workshop_machine/W in range(1, src))
			if (!W.forge_role || machine_broken_slot(W))
				continue
			var/left = W.forge_factor(category, !use_assists)
			if (left < 1 && (!chosen[W.forge_role] || left < factors[W.forge_role]))
				chosen[W.forge_role] = W
				factors[W.forge_role] = left
		assists = list(chosen, factors)
		if (islist(preview_cache))
			preview_cache[category] = assists
	var/list/best = assists[1]
	var/list/share = assists[2]
	if (!length(best))
		return base_time
	var/time = base_time
	for (var/role in best)
		var/obj/structure/workshop_machine/W = best[role]
		// forge_used() can spend steam-hammer fuel, not just play an animation.
		if (use_assists)
			W.forge_used()
			machine_wear(W) // machine_slots.dm
		time *= share[role]
	return max(FORGE_MIN_TIME, round(time))

#undef TRIP_HAMMER_FACTOR
#undef FORGE_MIN_TIME
