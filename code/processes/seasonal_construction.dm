// Lifetimes count game years: four counted seasons per year. Fibre lasts 16
// years, earth 32 and timber 64, so a 60-minute season cycle gives straw
// buildings about 64 hours rather than 16.
#define CONSTRUCTION_FIBRE_SEASONS 64
#define CONSTRUCTION_EARTH_SEASONS 128
#define CONSTRUCTION_TIMBER_SEASONS 256
/// Players are warned once a building has a year (four seasons) left.
#define CONSTRUCTION_WARNING_SEASONS 4
/// A wall at the end of its life stands as a ruin for a year before it is gone.
#define CONSTRUCTION_RUIN_SEASONS 4
#define CONSTRUCTION_DECAY_BATCH 64

// Process-local clock. before_save folds unserviced transitions into each
// candidate's durable debt; after_load rebases its runtime observation clock.
var/global/construction_season_changes = 0
var/global/list/seasonal_construction = list()
var/global/seasonal_construction_cursor = 1

/obj/map_metadata
	var/tmp/construction_last_season = null

/// Records a season change for seasonal construction, advancing decay when asked.
/obj/map_metadata/proc/record_construction_season_change(advance_decay)
	if (src != map || construction_last_season == season)
		return
	// Remember age-preserving forced changes too. Repeated phase callbacks
	// for the same season cannot manufacture another counted transition.
	construction_last_season = season
	if (advance_decay && persistence && !persistence_save_in_progress)
		construction_season_changes++

/obj
	var/seasonal_construction_due = 0 // Counted seasons not yet applied to health.
	var/tmp/seasonal_construction_last = 0
	var/tmp/seasonal_construction_index = 0

/// Returns how many seasons this construction lasts, or 0 when it does not decay.
/obj/proc/seasonal_construction_lifetime()
	// Exact designs only, never an inherited Wood/material or world-year rule.
	// Automatic paired slabs use generic wood roofs even under modern floors.
	if (istype(src, /obj/roof))
		var/obj/roof/R = src
		if (R.building_pair_id)
			return 0
	switch (type)
		if (/obj/covers/straw_wall, /obj/roof/thatch, /obj/roof/palm)
			return CONSTRUCTION_FIBRE_SEASONS
		if (/obj/covers/dirt_wall)
			return CONSTRUCTION_EARTH_SEASONS
		if (/obj/covers/wood_wall, /obj/covers/wood_wall/bamboo, /obj/covers/wood_wall/log, /obj/roof/wood)
			return CONSTRUCTION_TIMBER_SEASONS
	return 0

/// Adds the construction to the seasonal decay list if it can decay.
/obj/proc/register_seasonal_construction()
	if (gc_destroyed || gcDestroyed || seasonal_construction_index || !seasonal_construction_lifetime())
		return
	seasonal_construction += src
	seasonal_construction_index = seasonal_construction.len
	seasonal_construction_last = construction_season_changes

/// Removes the construction from the seasonal decay list.
/obj/proc/unregister_seasonal_construction()
	var/index = seasonal_construction_index
	if (!index)
		return
	var/obj/last = seasonal_construction[seasonal_construction.len]
	seasonal_construction[index] = last
	last.seasonal_construction_index = index
	seasonal_construction.Cut(seasonal_construction.len, seasonal_construction.len + 1)
	seasonal_construction_index = 0

/// Returns TRUE when the construction is anchored on a turf and so exposed to the weather.
/obj/proc/seasonal_construction_exposed()
	return anchored && isturf(loc) && !gc_destroyed && !gcDestroyed

/obj/covers/seasonal_construction_exposed()
	return wall && !incomplete && ..()

/// Adds the season changes since the last check to the construction's decay if it is exposed.
/obj/proc/accrue_seasonal_construction()
	// Only this mode's transitions increment the clock. No hourly fallback.
	var/elapsed = max(0, construction_season_changes - seasonal_construction_last)
	seasonal_construction_last = construction_season_changes
	if (map && seasonal_construction_lifetime() && seasonal_construction_exposed())
		seasonal_construction_due += elapsed

/// Returns the construction's current health for seasonal decay. Returns 0 by default.
/obj/proc/seasonal_construction_health()
	return 0

/obj/covers/seasonal_construction_health()
	return health

/obj/roof/seasonal_construction_health()
	return health

/// Returns the construction's design health for seasonal decay. Returns 0 by default.
/obj/proc/seasonal_construction_design_health()
	return 0

/obj/covers/seasonal_construction_design_health()
	return initial(health)

/obj/roof/seasonal_construction_design_health()
	return initial(health)

/// Applies damage from seasonal decay. Does nothing by default.
/obj/proc/damage_seasonal_construction(damage)
	return

/obj/covers/damage_seasonal_construction(damage)
	health -= damage
	if (health <= 0)
		if (seasonal_construction_ruin())
			return
		visible_message(SPAN_WARNING("The [name] falls apart from seasonal weathering!"))
		qdel(src)
	else
		seasonal_construction_warn(damage)

/obj/roof/damage_seasonal_construction(damage)
	health -= damage
	if (health <= 0)
		visible_message(SPAN_WARNING("The [name] falls apart from seasonal weathering!"))
		qdel(src)
	else
		seasonal_construction_warn(damage)

/// Counted seasons this building can still take, after its unpaid debt.
/obj/proc/seasonal_construction_seasons_left()
	var/lifetime = seasonal_construction_lifetime()
	var/design = seasonal_construction_design_health()
	if (!lifetime || design <= 0)
		return null
	var/left = ceil(seasonal_construction_health() * seasonal_construction_span() / design - 0.001)
	// Debt is charged one warning band at a time, so a standing building
	// always has at least the season it is in.
	return max(left > 0 ? 1 : 0, left - seasonal_construction_due)

/// Returns the warning text that the construction will fall apart within left seasons.
/obj/proc/seasonal_construction_warning(left)
	return "\The [src] is badly weathered and will fall apart within [left] season[left == 1 ? "" : "s"] unless it is repaired."

/// Warn nearby players when a building enters its last year, and again on its last season.
/obj/proc/seasonal_construction_warn(damage)
	var/left = seasonal_construction_seasons_left()
	if (isnull(left))
		return
	var/span = seasonal_construction_span()
	var/design = seasonal_construction_design_health()
	var/before = ceil((seasonal_construction_health() + damage) * span / design - 0.001)
	var/now = ceil(seasonal_construction_health() * span / design - 0.001)
	if ((before > CONSTRUCTION_WARNING_SEASONS && now <= CONSTRUCTION_WARNING_SEASONS) || (before > 1 && now <= 1))
		visible_message(SPAN_WARNING(seasonal_construction_warning(left)))
	else if (damage > 0 && now <= CONSTRUCTION_WARNING_SEASONS)
		visible_message("<span class='notice'>\The [src] creaks, and a little dust drifts down from it.</span>")

/// Returns a hint on how to repair the construction. Returns null by default.
/obj/proc/seasonal_construction_repair_hint()
	return null

/obj/covers/seasonal_construction_repair_hint()
	var/obj/item/I = buildstack
	return ispath(I) ? "Repair it with [initial(I.name)]." : null

/obj/roof/seasonal_construction_repair_hint()
	return "Repair it by using matching roofing while facing it."

/// Examine text for weathering buildings; null when weathering does not apply.
/obj/proc/seasonal_construction_condition()
	if (!map || !map.persistence || !seasonal_construction_index)
		return null
	var/left = seasonal_construction_seasons_left()
	if (isnull(left))
		return null
	var/hint = seasonal_construction_repair_hint()
	if (seasonal_construction_ruined())
		return SPAN_WARNING("It is a ruin. It holds nothing up and will crumble away unless it is repaired.[hint ? " [hint]" : ""]")
	if (left <= CONSTRUCTION_WARNING_SEASONS)
		return SPAN_WARNING("[seasonal_construction_warning(left)][hint ? " [hint]" : ""]")
	var/years = round(left / 4, 0.25)
	return "<span class='notice'>Weathering: it should stand about [left] more seasons ([years] year[years == 1 ? "" : "s"]) unless it is repaired.</span>"

/// Checks the construction's seasonal decay, warning, damaging or removing it as due.
/obj/proc/check_seasonal_construction()
	if (persistence_save_in_progress)
		return
	if (gc_destroyed || gcDestroyed)
		unregister_seasonal_construction()
		return
	accrue_seasonal_construction()
	if (!map || !map.persistence || !seasonal_construction_exposed())
		return
	var/lifetime = seasonal_construction_lifetime()
	if (!lifetime)
		unregister_seasonal_construction()
		return
	if (seasonal_construction_due <= 0)
		return
	var/damage = seasonal_construction_design_health() * seasonal_construction_due / lifetime
	// Occupants/items do not postpone seasonal collapse. Dispatch existing
	// destruction/support hooks without special content handling here.
	// Debit debt before normal qdel hooks; no sleep or direct Destroy call.
	seasonal_construction_due = 0
	damage = seasonal_construction_paced(damage)
	damage_seasonal_construction(damage)

/obj/persistence_runtime_var(key)
	if (key == "seasonal_construction_last" || key == "seasonal_construction_index")
		return TRUE
	return ..()

/obj/covers/before_save()
	if (seasonal_construction_index)
		accrue_seasonal_construction()
	return ..()

/obj/roof/before_save()
	if (seasonal_construction_index)
		accrue_seasonal_construction()
	return ..()

/obj/covers/after_load()
	..()
	unregister_seasonal_construction()
	register_seasonal_construction()
	seasonal_construction_stage()

/obj/roof/after_load()
	..()
	unregister_seasonal_construction()
	register_seasonal_construction()

/process/seasonal_construction/setup()
	name = "seasonal construction deterioration"
	schedule_interval = 10 SECONDS
	start_delay = 10 SECONDS
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	processes.seasonal_construction = src

/process/seasonal_construction/fire()
	if (persistence_save_in_progress || !map || !map.persistence)
		return
	var/checks = min(CONSTRUCTION_DECAY_BATCH, seasonal_construction.len)
	while (checks-- > 0 && seasonal_construction.len)
		if (seasonal_construction_cursor > seasonal_construction.len)
			seasonal_construction_cursor = 1
		var/obj/O = seasonal_construction[seasonal_construction_cursor]
		var/index = seasonal_construction_cursor
		O.check_seasonal_construction()
		if (O && O.seasonal_construction_index == index)
			seasonal_construction_cursor++
		if (world.tick_usage >= 20)
			return

/process/seasonal_construction/reset_current_list()
	return // Registry cursor only; no world scans, snapshots or object timers.
