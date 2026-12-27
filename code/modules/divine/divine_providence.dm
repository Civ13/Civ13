// ============================================================
// Hybrid Autonomous Divine Providence, Named Pantheons & Resonance Auras
// (Track 2 Phase 2). Hidden mechanic: keep out of changelog lines, the wiki
// and the public Crafting Atlas.
// ------------------------------------------------------------
// Event-driven, zero-idle-tick provider (/datum/divine_providence) subscribing
// to narrow COMSIG_* Faith/Providence signals on the world bus. Every god
// stays responsive across "autonomous", "hybrid" and "operator_active" modes.
// ============================================================

#define PROVIDENCE_DAY 864000
#define PROVIDENCE_ADOPT_WAIT 2592000     // 72 hours
#define PROVIDENCE_PROBATION_DS 6048000   // 7 days Aspirant probation
#define PROVIDENCE_STRICT_FLOOR_DS 6048000 // 7 days membership before strictness counts
#define PROVIDENCE_DORMANCY_DAYS 30
#define PROVIDENCE_BOONS_DAILY 2
#define PROVIDENCE_BOON_RESERVE_SHARE 0.15
#define PROVIDENCE_BOON_SPACING 20
#define PROVIDENCE_WRATH_CD 6000          // 10 minutes
#define PROVIDENCE_CORE_EMBER 0.30
#define PROVIDENCE_SURPLUS_DECAY 0.05
#define PROVIDENCE_MIN_PANTHEON 2
#define PROVIDENCE_MAX_PANTHEON 6

// Named Pantheon primordial spheres (intra-pantheon exclusivity).
/proc/pantheon_primordial_spheres()
	var/static/list/spheres
	if (!spheres)
		spheres = list("Tempest", "Hearth", "Vitality", "Umbra", "Artifice", "Sovereignty")
	return spheres

// Lazy signal bus datum (zero edits to core/ submodule).
/datum/divine_signal_bus
	should_save = FALSE

var/global/datum/divine_signal_bus/divine_bus = null

/proc/divine_signal_bus_get()
	if (!divine_bus)
		divine_bus = new /datum/divine_signal_bus()
	return divine_bus

// Lazy runtime store: god key -> /datum/divine_providence. Never eager.
var/global/list/divine_providence_map = null
var/global/list/named_pantheons_data = null

/datum/divine_providence
	should_save = FALSE
	var/god_key = null
	var/mode = "hybrid"             // "autonomous", "hybrid", "operator_active"
	var/auto_adopt = FALSE          // opt-in only for hybrid/operator_active
	var/boons_day = 0
	var/boons_today = 0
	var/boon_reserve_spent = 0
	var/list/boon_spots = null      // list(list(x, y, z))
	var/list/wrath_next = null      // culprit ckey -> world.time
	var/last_activity_rt = 0

/datum/divine_providence/New(god)
	..()
	god_key = divine_book_key(god)
	last_activity_rt = world.realtime
	if (god_key)
		var/datum/divine_signal_bus/bus = divine_signal_bus_get()
		RegisterSignal(bus, COMSIG_FAITH_SERVICE_DONE, PROC_REF(on_service_done))
		RegisterSignal(bus, COMSIG_ALTAR_OFFERED, PROC_REF(on_altar_offered))
		RegisterSignal(bus, COMSIG_ALTAR_BROKEN, PROC_REF(on_altar_broken))
		RegisterSignal(bus, COMSIG_FAITH_SEEKING_GOD, PROC_REF(on_faith_seeking))

/proc/divine_providence_of(god)
	var/key = divine_book_key(god)
	if (!key)
		return null
	LAZYINITLIST(divine_providence_map)
	if (!divine_providence_map[key])
		divine_providence_map[key] = new /datum/divine_providence(key)
	return divine_providence_map[key]

// God fades to dormant only on 30 days with 0 active followers AND 0 tended sanctuaries.
/proc/providence_is_dormant(god)
	var/key = divine_book_key(god)
	if (!key)
		return TRUE
	var/list/M = god_might_of(key)
	if (islist(M) && M["followers"] > 0)
		return FALSE
	for (var/fname in faith_god_faiths(key))
		var/list/F = faith_get(fname)
		if (islist(F) && islist(F["houses"]))
			for (var/hkey in F["houses"])
				var/list/H = F["houses"][hkey]
				if (islist(H) && isnum(H["tended"]) && world.realtime - H["tended"] < PROVIDENCE_DORMANCY_DAYS * PROVIDENCE_DAY)
					return FALSE
	var/datum/divine_providence/P = divine_providence_of(key)
	return !P || (world.realtime - P.last_activity_rt >= PROVIDENCE_DORMANCY_DAYS * PROVIDENCE_DAY)

// Lazy soft reserve decay: 30% Core Ember floor never decays; surplus decays 5%/day.
/proc/divine_reserve_soft_decay(amount, cap, elapsed_ds)
	if (!isnum(amount) || !isnum(cap) || amount <= 0 || cap <= 0 || !isnum(elapsed_ds) || elapsed_ds <= 0)
		return amount
	var/floor = cap * PROVIDENCE_CORE_EMBER
	if (amount <= floor)
		return amount
	var/days = elapsed_ds / PROVIDENCE_DAY
	var/surplus = amount - floor
	var/decayed = surplus * ((1 - PROVIDENCE_SURPLUS_DECAY) ** days)
	return round(floor + max(0, decayed), 0.01)

// Minor god reserve cap scales smoothly with might: round(800 * magic_god_might(god)).
/proc/divine_minor_reserve_cap(god)
	return round(800 * magic_god_might(god))

// 7-day Aspirant probation gate before a newly adopted faith receives full boons/palettes.
/proc/faith_probation_complete(faith_name)
	var/list/F = faith_get(faith_name)
	if (!islist(F) || !isnum(F["god_since"]))
		return FALSE
	if (world.realtime - F["god_since"] < PROVIDENCE_PROBATION_DS)
		return FALSE
	if (faith_house_grade(faith_name) < 1)
		return FALSE
	return faith_members_here(faith_name) >= 5

// Bounded autonomous boon check (max 2/god/24h, <=15% reserve/day, >=20t separation).
/datum/divine_providence/proc/try_autonomous_boon(turf/T, reserve_cost)
	if (!istype(T) || !isnum(reserve_cost) || reserve_cost <= 0)
		return FALSE
	if (mode == "operator_active")
		return FALSE
	var/day = round(world.realtime / PROVIDENCE_DAY)
	if (boons_day != day)
		boons_day = day
		boons_today = 0
		boon_reserve_spent = 0
		boon_spots = list()
	if (boons_today >= PROVIDENCE_BOONS_DAILY)
		return FALSE
	var/cap = divine_reserve_capacity(god_key)
	if (cap > 0 && boon_reserve_spent + reserve_cost > cap * PROVIDENCE_BOON_RESERVE_SHARE)
		return FALSE
	if (islist(boon_spots))
		for (var/list/S in boon_spots)
			if (S[3] == T.z && get_dist(T, locate(S[1], S[2], S[3])) < PROVIDENCE_BOON_SPACING)
				return FALSE
	if (!divine_reserve_spend(god_key, reserve_cost, "providence", "autonomous boon", "[T.x],[T.y],[T.z]"))
		return FALSE
	boons_today++
	boon_reserve_spent += reserve_cost
	LAZYINITLIST(boon_spots)
	boon_spots += list(list(T.x, T.y, T.z))
	last_activity_rt = world.realtime
	return TRUE

/datum/divine_providence/proc/on_service_done(datum/source, mob/living/human/leader, obj/structure/altar/A, list/attendees, weight, fervor)
	SIGNAL_HANDLER
	if (!istype(A) || faith_god_of(A.religion) != god_key)
		return
	last_activity_rt = world.realtime
	if (attendees && attendees.len >= 3 && faith_probation_complete(A.religion))
		if (try_autonomous_boon(get_turf(A), 25))
			for (var/mob/living/human/M in attendees)
				M.adjust_mood(2, "a quiet blessing")
				to_chat(M, SPAN_NOTICE("<i>A gentle warmth lingers after the service.</i>"))

/datum/divine_providence/proc/on_altar_offered(datum/source, mob/living/human/offerer, obj/structure/altar/A, value)
	SIGNAL_HANDLER
	if (!istype(A) || faith_god_of(A.religion) != god_key)
		return
	last_activity_rt = world.realtime

// Single-target culprit-only non-combat sacrilege omen/wrath (0 reserve, 10m CD, no AoE/arson).
/datum/divine_providence/proc/on_altar_broken(datum/source, obj/structure/altar/A, mob/living/human/breaker)
	SIGNAL_HANDLER
	if (!istype(A) || !istype(breaker) || faith_god_of(A.religion) != god_key)
		return
	if (A.arcane_altar_standing() < 1)
		return
	var/who = breaker.ckey || breaker.real_name
	LAZYINITLIST(wrath_next)
	if (isnum(wrath_next[who]) && world.time < wrath_next[who])
		return
	wrath_next[who] = world.time + PROVIDENCE_WRATH_CD
	breaker.divine_mark(god_key, god_balance_num("defiler_mark_days", 14))
	to_chat(breaker, SPAN_WARNING("<i>A cold weight settles on your shoulders as \the [A] splinters.</i>"))

/datum/divine_providence/proc/on_faith_seeking(datum/source, mob/living/human/seeker, faith_name)
	SIGNAL_HANDLER
	if (!auto_adopt || mode == "operator_active")
		return
	var/list/F = faith_get(faith_name)
	if (!islist(F) || F["god"] || !isnum(F["seeking_at"]))
		return
	if (world.realtime - F["seeking_at"] < PROVIDENCE_ADOPT_WAIT)
		return
	last_activity_rt = world.realtime

// Tier 2+ temple non-combat resonance aura helper (mild sanctuary QoL only).
/proc/temple_resonance_bonus(turf/T, god, kind)
	if (!istype(T) || !god)
		return 0
	var/key = divine_book_key(god)
	var/list/row = pantheon_god(key, FALSE)
	if (!islist(row) || !islist(row["domains"]))
		return 0
	var/list/D = row["domains"]
	switch (kind)
		if ("warmth")
			return ("sun" in D) ? 4 : 0
		if ("rest_clot")
			return ("healing" in D) ? 0.15 : 0
		if ("study")
			return ("wisdom" in D) ? 0.10 : 0
		if ("decay")
			return ("death" in D) ? 0.50 : 0
		if ("craft_floor")
			return ("craft" in D) ? 0.05 : 0
	return 0

// Named Pantheons (2-6 gods, exclusive primordial spheres, Domain Supremacy 0.85x).
/proc/named_pantheon_register(pid, name, list/member_spheres)
	if (!istext(pid) || !istext(name) || !islist(member_spheres))
		return FALSE
	if (member_spheres.len < PROVIDENCE_MIN_PANTHEON || member_spheres.len > PROVIDENCE_MAX_PANTHEON)
		return FALSE
	var/list/valid_spheres = pantheon_primordial_spheres()
	var/list/used = list()
	for (var/gkey in member_spheres)
		var/sp = member_spheres[gkey]
		if (!(sp in valid_spheres) || (sp in used))
			return FALSE
		used += sp
	LAZYINITLIST(named_pantheons_data)
	named_pantheons_data[pid] = list("id" = pid, "name" = copytext(name, 1, 49), "members" = member_spheres.Copy())
	return TRUE

/proc/god_domain_supremacy_mult(god, sphere)
	var/key = divine_book_key(god)
	if (!key || !islist(named_pantheons_data))
		return 1
	for (var/pid in named_pantheons_data)
		var/list/P = named_pantheons_data[pid]
		if (islist(P["members"]) && P["members"][key] == sphere)
			return 0.85
	return 1

#undef PROVIDENCE_DAY
#undef PROVIDENCE_ADOPT_WAIT
#undef PROVIDENCE_PROBATION_DS
#undef PROVIDENCE_STRICT_FLOOR_DS
#undef PROVIDENCE_DORMANCY_DAYS
#undef PROVIDENCE_BOONS_DAILY
#undef PROVIDENCE_BOON_RESERVE_SHARE
#undef PROVIDENCE_BOON_SPACING
#undef PROVIDENCE_WRATH_CD
#undef PROVIDENCE_CORE_EMBER
#undef PROVIDENCE_SURPLUS_DECAY
#undef PROVIDENCE_MIN_PANTHEON
#undef PROVIDENCE_MAX_PANTHEON
