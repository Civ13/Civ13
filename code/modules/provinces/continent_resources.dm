// Each continent's own resources (docs/provinces.md, "Continent resources").
// Val (2026-11-18): each continent is rich in a critical resource that can only
// be had in reasonable quality and quantity there; Gaia is great for new people
// and staying alive but not for reaching the endgame. Reviewed by Fable.
//
// Mining finds follow the continent:
// - Its own resources come twice as often.
// - Other bulk ores (copper, tin, coal, zinc) and precious finds (silver, gold,
//   diamonds, gems) come at half, strategic ores (saltpeter, sulphur, lead,
//   bauxite) at a third. Iron stays normal everywhere.
// - Gaia keeps tin and iron at the normal rate so a new player reaches bronze
//   and iron alone, has copper at twice, and no bauxite or uranium at all.
// - Lands that are not continents (expedition islands, battle maps) mine as
//   before.
// Lowered rates phase in: normal for CONTINENT_PHASE_DAYS days after this world
// first used them, then three quarters, then final after twice that. Raised
// rates apply at once. State: map.faction_recruitment["continent_resources_from"].
// Nothing here sleeps.

#define CONTINENT_HOME 2
#define CONTINENT_RICH 3 // in the resource's rich provinces (province_rich.dm)
#define CONTINENT_BULK 0.5
#define CONTINENT_STRATEGIC 0.33
#define CONTINENT_PHASE_DAYS 7
#define CONTINENT_GAIA_CROPS 25 // percent: Gaia's crops grow about a quarter faster

// Map id -> the resources it is rich in.
/// Returns the table of home resources for each continent map.
/proc/continent_home_resources()
	var/static/list/homes = continent_resources_homes_table()
	return homes

/// Builds the table of home resources for each continent map.
/proc/continent_resources_homes_table()
	return list(
		MAP_NOMADS_GAIA = list("copper"),
		MAP_NOMADS_JUNGLE = list("tin"),
		MAP_NOMADS_AMERICAS_NORTH = list("iron", "lead"),
		MAP_NOMADS_EUROPE = list("coal", "zinc"),
		MAP_NOMADS_ASIA = list("saltpeter", "silver", "gems", "diamond"),
		MAP_NOMADS_DESERT = list("sulphur"),
		MAP_NOMADS_AMERICAS_SOUTH = list("gold", "silver", "bauxite"),
		MAP_NOMADS_EARTH_EUROPE = list("coal", "zinc"),
		MAP_NOMADS_EARTH_MEDITERRANEAN = list("copper", "silver", "lead"), // the old mines of the inner sea
		MAP_NOMADS_EARTH_AFRICA = list("sulphur", "tin"), // Africa replaces the Desert and the Jungle
		MAP_NOMADS_EARTH_ASIA = list("saltpeter", "silver", "gems", "diamond"),
		MAP_NOMADS_EARTH_OCEANIA = list("bauxite", "uranium", "gems"), // reached only by sea and air
		MAP_NOMADS_EARTH_GREENLAND = list("zinc", "lead", "gold"),
		MAP_NOMADS_EARTH_ANTARCTICA = list("coal"), // a hard-won frontier seam
	)

// Resource -> its rate on a continent that is not its home.
/// Returns the table of resource rates for lands away from a home continent.
/proc/continent_away_rates()
	var/static/list/rates = continent_resources_rates_table()
	return rates

/// Builds the table of resource rates away from home.
/proc/continent_resources_rates_table()
	return list(
		"iron" = 1, "uranium" = 1,
		"copper" = CONTINENT_BULK, "tin" = CONTINENT_BULK, "coal" = CONTINENT_BULK, "zinc" = CONTINENT_BULK,
		"silver" = CONTINENT_BULK, "gold" = CONTINENT_BULK, "diamond" = CONTINENT_BULK, "gems" = CONTINENT_BULK,
		"saltpeter" = CONTINENT_STRATEGIC, "sulphur" = CONTINENT_STRATEGIC, "lead" = CONTINENT_STRATEGIC, "bauxite" = CONTINENT_STRATEGIC,
	)

// Gaia, the start continent, differs from the away rates here.
/// Returns the table of resource rates for the Gaia continent.
/proc/continent_gaia_rates()
	var/static/list/rates
	if(!rates)
		rates = list("tin" = 1, "bauxite" = 0.25, "uranium" = 0.20)
	return rates

// The settled, province-neutral rate of resource on land origin (a map id),
// as stone found there carries it (stone_origin.dm). Stone of unknown origin
// takes Gaia's rates; lands that are not continents give the normal rate.
/// Returns the base availability rate of resource on the land with map id origin.
/proc/continent_land_rate(origin, resource)
	if (!origin)
		origin = MAP_NOMADS_GAIA
	var/list/homes = continent_home_resources()
	if (!(origin in homes))
		return 1
	if (resource in homes[origin])
		return CONTINENT_HOME
	if (origin == MAP_NOMADS_GAIA)
		var/list/gaia = continent_gaia_rates()
		if (!isnull(gaia[resource]))
			return gaia[resource]
	var/list/away = continent_away_rates()
	return isnull(away[resource]) ? 1 : away[resource]

// The map whose continent rates apply here: this one, or for a mine the land
// it hangs from (mine_world.dm).
/// Returns the map's continent identifier.
/obj/map_metadata/proc/continent_map_id()
	return ID

// The resources this land is rich in, or null when it is not a continent.
/// Returns the home resources of the current continent, or null if there is none.
/proc/continent_home()
	if (!map)
		return null
	var/list/homes = continent_home_resources()
	return homes[map.continent_map_id()]

// The realtime the lowered rates started phasing in; set on first use.
/// Returns the real time from which continent resources count, setting it to now on first use.
/obj/map_metadata/proc/continent_resources_from()
	var/list/S = recruitment_state()
	if (!isnum(S["continent_resources_from"]))
		S["continent_resources_from"] = world.realtime
	return S["continent_resources_from"]

// The rate a lowered resource has reached in its phase-in.
/// Returns rate scaled by how many days have passed since the continent resource rules began.
/proc/continent_phased(rate)
	if (rate >= 1)
		return rate
	var/days = (world.realtime - map.continent_resources_from()) / 864000
	if (days < CONTINENT_PHASE_DAYS)
		return 1
	if (days < 2 * CONTINENT_PHASE_DAYS)
		return max(rate, 0.75)
	return rate

// The final rate of resource here (at turf T when given), before any phase-in.
/// Returns the availability rate of resource on this continent, optionally at turf T.
/proc/continent_rate(resource, turf/T = null)
	var/list/home = continent_home()
	if (!home)
		return 1
	if (resource in home)
		return T && province_rich_at(T) == resource ? CONTINENT_RICH : CONTINENT_HOME
	if (map.continent_map_id() == MAP_NOMADS_GAIA)
		var/list/gaia = continent_gaia_rates()
		if (!isnull(gaia[resource]))
			return gaia[resource]
	var/list/away = continent_away_rates()
	return isnull(away[resource]) ? 1 : away[resource]

// What a chance or an amount of resource is multiplied by when mined here now.
/// Returns the combined continent and underground ore factor for resource, optionally at turf T (depth: an underground depth to use in place of T's own).
/proc/continent_ore_factor(resource, turf/T = null, depth = null)
	return continent_phased(continent_rate(resource, T)) * underground_ore_factor(resource, T, depth) // underground_ores.dm

// The resource an ore type counts as, or null for one the continents leave alone.
/// Returns the resource name an ore type counts as, or null.
/proc/continent_ore_resource(ore_type)
	var/static/list/kinds = continent_resources_kinds_table()
	return kinds[ore_type]

/// Builds the table mapping ore types to resource names.
/proc/continent_resources_kinds_table()
	return list(
		/obj/item/stack/ore/copper = "copper", /obj/item/stack/ore/tin = "tin",
		/obj/item/stack/ore/iron = "iron", /obj/item/stack/ore/zinc = "zinc",
		/obj/item/stack/ore/coal = "coal", /obj/item/stack/ore/saltpeter = "saltpeter",
		/obj/item/stack/ore/sulphur = "sulphur", /obj/item/stack/ore/lead = "lead",
		/obj/item/stack/ore/silver = "silver", /obj/item/stack/ore/gold = "gold",
		/obj/item/stack/ore/gold_quartz = "gold", /obj/item/stack/ore/silver_lode = "silver",
		/obj/item/stack/ore/bauxite = "bauxite", /obj/item/stack/ore/diamond = "diamond",
		/obj/item/stack/ore/uranium = "uranium",
	)

// A mountain seam's load (mountain_seams.dm): the amount to give, 0 when the
// continent's lower rate leaves only stone this time.
/// Returns how much of an ore seam amount to yield after the continent resource rate is applied.
/proc/continent_seam_amount(ore_type, amount, turf/T = null)
	var/resource = continent_ore_resource(ore_type)
	if (!resource)
		return amount
	var/factor = continent_ore_factor(resource, T)
	if (factor < 1)
		return prob(factor * 100) ? amount : 0
	return round(amount * factor)

// Land oil (Val, 2026-11-18, reworked 2026-12-06): oil lies in hidden fields
// under the land (land_oil_fields.dm). Desert ground holds the most and
// richest, the oil lands most of all. A field pumped dry moves on: a new one
// forms elsewhere and spent ground fills again with time. Offshore wells work
// everywhere and fracking in the Americas (province_fracking.dm).
/// Returns the list of lands where desert oil fields are richest.
/proc/continent_oil_lands()
	var/static/list/lands
	if(!lands)
		lands = list(MAP_NOMADS_DESERT, MAP_NOMADS_EARTH_AFRICA)
	return lands

/// Returns TRUE when turf T is desert sand or dust.
/proc/continent_desert_ground(turf/T)
	return istype(T, /turf/floor/beach/sand/desert) || istype(T, /turf/floor/dirt/dust)

// TRUE when a land petroleum spring at T gives oil.
/// Returns TRUE when land oil can flow at turf T on this continent.
/proc/continent_land_oil_at(turf/T)
	if (!continent_home())
		return TRUE
	return land_oil_richness_at(T) > 0 // land_oil_fields.dm

/// Returns the text that says where land oil is found on this continent.
/proc/continent_land_oil_text()
	if (map.ID in continent_oil_lands())
		return "Oil fields lie under the land here, the richest of them under its desert ground. A field pumped dry moves on: a new one forms elsewhere, and spent ground fills again after a few days."
	return "Oil fields lie under the land, mostly under desert ground; the richest are in the deserts of [english_list(continent_oil_land_names())]. A field pumped dry moves on: a new one forms elsewhere, and spent ground fills again after a few days. Offshore wells work too[(map.ID in fracking_lands()) ? ", and so does fracking" : ""]."

/// Returns the list of display names of the lands where land oil flows.
/proc/continent_oil_land_names()
	var/list/names = list()
	for (var/id in continent_oil_lands())
		names += id == MAP_NOMADS_EARTH_AFRICA ? "Africa" : "the Desert"
	return names

// Gaia's crop bonus (Val, 2026-11-18): the start continent is the best place
// for food. A crop that grows a stage there sometimes grows a second, short of
// its harvest so the harvest window stays whole. Only crops on Gaia.
/obj/structure/farming/plant/advance_stage_if_allowed(allow_stage)
	var/before = stage
	. = ..(allow_stage)
	if (stage > before && stage < readyStageMin && map && map.ID == MAP_NOMADS_GAIA && prob(CONTINENT_GAIA_CROPS))
		stageGrowth()

// One line for Faction > Province Holdings and Admin > Land Status.
/// Returns the text describing this continent's resources, or empty text if none.
/proc/continent_resources_text()
	var/list/home = continent_home()
	if (!home)
		return ""
	var/list/names = list()
	for (var/resource in home)
		if (resource == "diamond")
			continue
		names += resource
	var/text = "This continent is rich in [english_list(names)]: they are found twice as often here. Other ores are scarcer than elsewhere, except iron."
	if (map.ID == MAP_NOMADS_GAIA)
		text += " Tin stays plentiful, while bauxite and uranium are scarce. Crops grow about a quarter faster here."
	text += " [continent_land_oil_text()]"
	text += " [rubber_text()]" // rubber_tapping.dm
	var/frack = fracking_text() // province_fracking.dm
	if (frack)
		text += " [frack]"
	var/days = round((map.continent_resources_from() + 2 * CONTINENT_PHASE_DAYS * 864000 - world.realtime) / 864000, 0.1)
	if (days > 0)
		text += " The scarcer rates are phasing in over the next [days] days."
	var/rich = province_rich_text() // province_rich.dm
	if (rich)
		text += " [rich]"
	return text

#undef CONTINENT_HOME
#undef CONTINENT_RICH
#undef CONTINENT_BULK
#undef CONTINENT_STRATEGIC
#undef CONTINENT_PHASE_DAYS
#undef CONTINENT_GAIA_CROPS
