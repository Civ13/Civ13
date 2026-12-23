// Headless region travel round-trip probe (tests/travel_roundtrip/run.py).
// Test-only: run.py appends it to a temporary copy of civ13.dme.
//
// Every item type that the generic travel record ("item:" kind,
// region_travel_generic.dm) accepts is made, sent through
// region_travel_generic_kind() and region_travel_make_generic(), and each of
// its saved fields is compared before and after. A field that differs is state
// the trip loses: a list of types or of datums the record cannot carry, or a
// field New() sets that a restore never sets again. Gunsmithed guns are also
// finished in every receiver and feeding system and sent the same way, since
// their state is set after they are made.
//
// result.json lists every difference as "type field: before -> after".
// run.py compares that list with known_losses.txt.
var/global/datum/travel_roundtrip_probe/travel_roundtrip_probe = new

/datum/travel_roundtrip_probe
	var/phase = "startup"
	var/started_tod = 0
	var/list/losses = list()
	var/list/skipped = list()
	var/tried = 0
	var/travelled = 0
	// run.py --only: check only labels containing this text, and keep their records.
	var/only = null
	var/list/records = list()

/datum/travel_roundtrip_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/travel_roundtrip_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/travel_roundtrip_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/travel_roundtrip_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(src, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

// A comparable text for a field's value. Things the item holds are compared
// by type, since a rebuilt item holds new ones; datums by type and fields.
/datum/travel_roundtrip_probe/proc/sig(value, depth = 0)
	if (isnull(value))
		return "null"
	if (isnum(value) || istext(value))
		return json_encode(list(value))
	if (ispath(value))
		return "path:[value]"
	if (istype(value, /atom))
		var/atom/A = value
		return "atom:[A.type]"
	if (istype(value, /icon) || istype(value, /image) || istype(value, /matrix) || istype(value, /sound))
		return "resource"
	if (islist(value))
		if (depth > 3)
			return "list"
		var/list/L = value
		var/list/parts = list()
		for (var/k in L)
			var/part = sig(k, depth + 1)
			if (!isnum(k) && !isnull(L[k]))
				part += "=" + sig(L[k], depth + 1)
			parts += part
		return "\[[jointext(parts, ",")]]"
	if (istype(value, /datum/lazy_ref))
		var/datum/lazy_ref/link = value
		var/atom/A = link.resolve()
		return A ? "link:[A.type]" : "link:lost"
	if (istype(value, /datum))
		var/datum/D = value
		if (depth > 2)
			return "datum:[D.type]"
		var/list/parts = list()
		for (var/key in D.vars)
			if (key == "vars" || key == "type" || key == "parent_type" || key == "weak_reference" || key == "active_timers" || key == "gc_destroyed" || key == "gcDestroyed")
				continue
			if (!issaved(D.vars[key]) || D.vars[key] == initial(D.vars[key]))
				continue
			parts += "[key]=[sig(D.vars[key], depth + 1)]"
		return "datum:[D.type]{[jointext(parts, ",")]}"
	return "other"

// Fields the comparison leaves out: those travel deliberately rebuilds
// (identity, appearance, runtime caches) rather than carries.
/datum/travel_roundtrip_probe/proc/compared(atom/movable/I, key)
	if (I.persistence_runtime_var(key))
		return FALSE
	if (key in list("name_set_event", "dir_set_event", "destroyed_event", "moved_event", "serial", "fingerprintslast", "last_move", "pixel_x", "pixel_y"))
		return FALSE
	return TRUE

// A field pointing at something the item does not hold (the floor under
// it, a holder) is a link travel leaves behind by design.
/datum/travel_roundtrip_probe/proc/outside_link(atom/movable/I, value)
	if (!istype(value, /atom))
		return FALSE
	var/atom/A = value
	while (A)
		if (A == I)
			return FALSE
		A = A.loc
	return TRUE

/datum/travel_roundtrip_probe/proc/compare(list/before, list/saved, atom/movable/A, label)
	var/list/found = list()
	for (var/key in before)
		var/after = sig(A.vars[key])
		if (before[key] == after || saved[key] == after)
			continue
		found += "[label] [key]: [copytext(before[key], 1, 120)] -> [copytext(after, 1, 120)]"
	return found

/datum/travel_roundtrip_probe/proc/round_trip(atom/movable/I, label, turf/there)
	if (only && !findtext(label, only))
		return
	// Taken before the record is made: making it runs before_save(), which
	// may write down runtime state that the rebuilt item then uses up.
	var/list/before = list()
	// An arriving gun writes down the slots its fitted parts leave free, as every fitting check works them out.
	if (istype(I, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/shot = I
		shot.attachment_slots = shot.configuration_free_slots()
	for (var/key in region_travel_generic_fields_of(I))
		if (compared(I, key) && !outside_link(I, I.vars[key]))
			before[key] = sig(I.vars[key])
	var/kind = region_travel_generic_kind(I)
	if (only)
		records += "[label] [kind]"
	// What before_save() wrote down (a casing's saved-bullet marker) may
	// arrive as written rather than as it was before.
	var/list/saved = list()
	for (var/key in before)
		saved[key] = sig(I.vars[key])
	if (!kind)
		skipped += label
		return
	var/atom/movable/A = region_travel_make_generic(kind, there)
	if (!A)
		losses += "[label]: did not rebuild"
		return
	travelled++
	if (A.type != I.type)
		losses += "[label]: arrived as [A.type]"
	else
		losses += compare(before, saved, A, label)
	qdel(A)

/datum/travel_roundtrip_probe/proc/every_item(turf/here, turf/there)
	for (var/path in typesof(/obj/item))
		if (!region_travel_generic_type_ok(path) || (only && !findtext("[path]", only)))
			continue
		tried++
		var/obj/item/I = null
		try
			I = new path(here)
		catch
			I = null
		if (!I || QDELETED(I))
			skipped += "[path]"
			continue
		try
			round_trip(I, "[path]", there)
		catch (var/exception/e)
			losses += "[path]: [e.name]"
		qdel(I)
		if (tried % 200 == 0)
			sleep(world.tick_lag)
			for (var/atom/movable/M in here)
				qdel(M)
			for (var/atom/movable/M in there)
				qdel(M)

/datum/travel_roundtrip_probe/proc/every_gunsmithed_gun(turf/here, turf/there)
	for (var/receiver in list("Bolt-Action", "Revolver", "Semi-Auto (small)", "Semi-Auto (large)", "Open-Bolt (small)", "Open-Bolt (large)", "Dual Selective Fire", "Triple Selective Fire", "Pump-Action"))
		for (var/feeding in list("Internal Magazine", "Internal Magazine (Removable)", "Tubular", "Revolving", "External Magazine", "Large External Magazine", "Open (Belt-Fed)"))
			var/obj/item/weapon/gun/projectile/custom/G = new(here)
			G.name = "Probe [receiver] [feeding]"
			G.stock_type = "Steel Stock"
			G.receiver_type = receiver
			G.feeding_type = feeding
			G.barrel_type = "Carbine Barrel"
			G.caliber = "a556x45"
			G.ammo_type = /obj/item/ammo_casing/a556x45
			G.step = 4
			G.finish()
			if (G.firemodes.len > 1)
				G.switch_firemodes()
			round_trip(G, "gunsmithed [receiver] / [feeding]", there)
			qdel(G)

// Hidden magic state on carried items (code/modules/divine/): a worn
// repository with keepers, ties and the day's counters, enchantments, a
// blessing, an attuned material and a paired stone. Each must arrive with every
// saved field and rejoin this world's indexes, as a world load does.
/datum/travel_roundtrip_probe/proc/every_magic_item(turf/here, turf/there)
	var/obj/item/weapon/branch/repo = new(here)
	repo.name = "probe keepsake stick"
	repo.magic_repo_id = magic_repo_new_id()
	repo.magic_repo_deity = "the ember"
	repo.magic_repo_tier = 1
	repo.magic_repo_charge = 42
	repo.magic_repo_capacity = 100
	repo.magic_repo_maker = "probekeeper"
	repo.magic_repo_skill = 31
	repo.magic_repo_keepers = list("probekeeper", "secondkeeper")
	repo.magic_repo_registrants = list("probekeeper", "resident")
	repo.magic_repo_barred = list("turnedaway")
	repo.magic_repo_day = 20000
	repo.magic_repo_today = list("worship" = 5, "offering:resident" = 2)
	repo.magic_repo_targets = list("t:5,5,1" = "probekeeper|1000|a place")
	repo.magic_repo_target_lands = list("t:5,5,1" = "gaia")
	repo.magic_tie_id = "probe-tie-1"
	repo.magic_repo_full_since = 12345
	repo.magic_repo_stolen = list("the frost" = 10)
	magic_repo_index[repo.magic_repo_id] = repo
	var/obj/item/A = magic_round_trip(repo, "magic repository", there)
	if (A && magic_repo_find(repo.magic_repo_id) != A)
		losses += "magic repository: not found by its id after arrival"
	qdel(A)
	qdel(repo)
	for (var/kind in list("keepsake", "cleansing", "veil", "paired"))
		var/obj/item/I = kind == "veil" ? new /obj/item/weapon/storage/backpack(here) : new /obj/item/weapon/branch(here)
		I.arcane_enchant = kind
		I.arcane_charges = 3
		I.arcane_enchanter = "probekeeper"
		I.arcane_enchanted_at = 54321
		if (kind == "paired")
			I.arcane_pair = "probe-pair-1"
		arcane_enchanted |= I
		var/obj/item/E = magic_round_trip(I, "magic [kind]", there)
		if (E && !(E in arcane_enchanted))
			losses += "magic [kind]: not listed as enchanted after arrival"
		qdel(E)
		qdel(I)
	var/obj/item/weapon/material/sword/S = new(here)
	S.arcane_bless_stat = "force"
	S.arcane_bless_tier = 2
	S.arcane_bless_base = S.force
	S.force += 4
	S.arcane_blesser = "probekeeper"
	qdel(magic_round_trip(S, "magic blessing", there))
	qdel(S)
	var/obj/item/weapon/branch/W = new(here)
	W.arcane_aspect = "mercy"
	W.arcane_strength = 2
	W.arcane_gathered_at = 33333
	W.arcane_gatherer = "probekeeper"
	qdel(magic_round_trip(W, "magic material", there))
	qdel(W)

// round_trip() for one magic item, returning what arrived (or null).
/datum/travel_roundtrip_probe/proc/magic_round_trip(atom/movable/I, label, turf/there)
	tried++
	var/list/before = list()
	for (var/key in region_travel_generic_fields_of(I))
		if (compared(I, key) && !outside_link(I, I.vars[key]))
			before[key] = sig(I.vars[key])
	var/kind = region_travel_generic_kind(I)
	var/list/saved = list()
	for (var/key in before)
		saved[key] = sig(I.vars[key])
	if (!kind)
		losses += "[label]: cannot travel"
		return null
	var/atom/movable/A = region_travel_make_generic(kind, there)
	if (!A)
		losses += "[label]: did not rebuild"
		return null
	travelled++
	if (A.type != I.type)
		losses += "[label]: arrived as [A.type]"
	else
		losses += compare(before, saved, A, label)
	return A

/datum/travel_roundtrip_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		phase = "startup"
		wait_for("scheduler_ready", 9000, "Scheduler/ticker never became ready")
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for("game_playing", 3000, "Round did not reach PLAYING")
		only = world.params["only"]
		var/turf/here = locate(10, 10, 1)
		var/turf/there = locate(12, 10, 1)
		if (!only || findtext("magic", only))
			phase = "magic"
			every_magic_item(here, there)
		phase = "gunsmithed"
		every_gunsmithed_gun(here, there)
		phase = "items"
		every_item(here, there)
	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line])"
		failed_phase = phase
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase,
		"tried" = tried, "travelled" = travelled, "skipped" = skipped.len, "losses" = losses, "records" = records, "wall_ds" = world.timeofday - started_tod)
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: travel round trip: [failure]" : "DONE: travel round trip")
	sleep(5)
	del(world)
