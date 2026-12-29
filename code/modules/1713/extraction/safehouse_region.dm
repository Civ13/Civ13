// Persistent EFT Safehouse region controller and Shooting Range.
// Activates instances.dm (safehouse_draft_v1, 40x48x2) for party-owned
// safehouses, enforces permanent-structure protection and passive sustenance
// recovery in rest/treatment/mess rooms, and provides interactive shooting
// range targets and telemetry.

/// Returns the static template descriptor matching maps/WIP/extraction_safehouse.template.json.
/proc/extraction_safehouse_template()
	var/static/list/template
	if (!template)
		template = list(
			"schema" = 1,
			"template_id" = "safehouse_draft_v1",
			"revision" = 1,
			"width" = 40,
			"height" = 48,
			"decks" = list(
				list("layer" = 1, "id" = "ground"),
				list("layer" = 2, "id" = "upper")),
			"berths" = list())
	return template

/// Returns the lazy singleton persistent safehouse region manager.
/proc/extraction_safehouse_region()
	var/static/datum/extraction_safehouse_region/region
	if (!region)
		region = new
	return region

/datum/extraction_safehouse_region
	var/tmp/datum/extraction_instance_ledger/ledger
	var/tmp/datum/extraction_instance_registry/registry
	var/tmp/list/active_tokens
	var/tmp/list/active_origins
	var/tmp/list/party_instances
	var/tmp/map_id = "safehouse_region"
	var/tmp/generation = "gen_1"

/datum/extraction_safehouse_region/New()
	..()
	ledger = new
	registry = new(map_id, generation)

/// Configures the runtime map incarnation scope for the safehouse region registry.
/datum/extraction_safehouse_region/proc/configure_scope(scope_map, scope_generation)
	if (!extraction_instance_id(scope_map) || !extraction_instance_id(scope_generation))
		return FALSE
	map_id = scope_map
	generation = scope_generation
	registry = new(map_id, generation)
	active_tokens = null
	active_origins = null
	party_instances = null
	return TRUE

/// Reserves a persistent 2-deck safehouse z-interval for party_id at origin within world bounds.
/datum/extraction_safehouse_region/proc/allocate_safehouse(instance_id, party_id, list/origin, list/bounds)
	var/list/record = list(
		"schema" = 1,
		"instance_id" = instance_id,
		"party_id" = party_id,
		"kind" = "safehouse",
		"template_id" = "safehouse_draft_v1",
		"template_revision" = 1)
	if (!ledger.register(record))
		return null
	var/datum/extraction_instance_token/token = registry.reserve_home(record, extraction_safehouse_template(), origin, bounds, map_id, generation)
	if (!token)
		return null
	LAZYINITLIST(active_tokens)
	LAZYINITLIST(active_origins)
	LAZYINITLIST(party_instances)
	active_tokens[instance_id] = token
	active_origins[instance_id] = origin.Copy()
	party_instances[party_id] = instance_id
	return token

/// Releases the runtime z-interval lease for instance_id while keeping its logical ledger record.
/datum/extraction_safehouse_region/proc/release_safehouse(instance_id)
	if (!active_tokens || !active_tokens[instance_id])
		return FALSE
	var/datum/extraction_instance_token/token = active_tokens[instance_id]
	if (!registry.release_home(instance_id, token, map_id, generation))
		return FALSE
	active_tokens -= instance_id
	if (active_origins) active_origins -= instance_id
	return TRUE

/// Returns TRUE when atom A sits inside the allocated safehouse footprint of instance_id.
/datum/extraction_safehouse_region/proc/contains_atom(instance_id, atom/A)
	if (!A || !active_origins || !active_origins[instance_id])
		return FALSE
	var/list/origin = active_origins[instance_id]
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	return T.x >= origin[1] && T.x <= origin[1] + 39 && T.y >= origin[2] && T.y <= origin[2] + 47 && T.z >= origin[3] && T.z <= origin[3] + 1

/// Applies one passive sustenance tick to an authorized human resting in a safehouse recovery zone.
/datum/extraction_safehouse_region/proc/apply_sustenance(mob/living/human/H)
	if (!istype(H) || H.stat == DEAD)
		return FALSE
	var/applied = FALSE
	if (H.nutrition < 400)
		H.nutrition = min(400, H.nutrition + 4)
		applied = TRUE
	if (H.water < 400)
		H.water = min(400, H.water + 4)
		applied = TRUE
	return applied

// ---------------------------------------------------------------------------
// Shooting Range: interactive targets and range control console
// ---------------------------------------------------------------------------

/obj/structure/extraction_shooting_range_target
	name = "shooting range target"
	desc = "A heavy steel silhouette target wired to the range console. Fire at it to test weapon handling and damage."
	icon = 'icons/obj/objects.dmi'
	icon_state = "target_dummy_target"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/range_id = "default"
	var/range_meters = 15
	var/tmp/hits = 0
	var/tmp/total_damage = 0
	var/tmp/last_damage = 0
	var/tmp/last_shooter = ""
	var/tmp/last_weapon = ""

/obj/structure/extraction_shooting_range_target/ex_act(severity)
	return

/obj/structure/extraction_shooting_range_target/bullet_act(obj/item/projectile/P)
	if (!istype(P))
		return ..()
	var/dmg = max(0, round(P.damage))
	hits++
	total_damage += dmg
	last_damage = dmg
	last_shooter = P.firer ? "[P.firer.name]" : "Unknown"
	last_weapon = P.name ? "[P.name]" : "projectile"
	visible_message(SPAN_NOTICE("\The [src] ([range_meters]m) rings! Hit #[hits]: [dmg] damage (total [total_damage])."))
	return TRUE

/obj/structure/extraction_shooting_range_target/attackby(obj/item/W, mob/user)
	if (!istype(W) || !istype(user))
		return
	var/dmg = max(0, round(W.force))
	hits++
	total_damage += dmg
	last_damage = dmg
	last_shooter = "[user.name]"
	last_weapon = "[W.name]"
	visible_message(SPAN_NOTICE("\The [src] ([range_meters]m) takes a melee strike! Hit #[hits]: [dmg] damage (total [total_damage])."))

/obj/structure/extraction_shooting_range_target/examine(mob/user)
	..()
	to_chat(user, "Distance: [range_meters]m. Hits: [hits], total damage: [total_damage], last hit: [last_damage].")

/// Resets this target's recorded hits and damage counters.
/obj/structure/extraction_shooting_range_target/proc/reset_stats()
	hits = 0
	total_damage = 0
	last_damage = 0
	last_shooter = ""
	last_weapon = ""

/// Returns a TGUI-safe telemetry summary list for this target.
/obj/structure/extraction_shooting_range_target/proc/telemetry()
	return list(
		"name" = name,
		"meters" = range_meters,
		"hits" = hits,
		"total_damage" = total_damage,
		"last_damage" = last_damage,
		"last_shooter" = last_shooter,
		"last_weapon" = last_weapon)

/obj/effect/extraction_shooting_range_console
	name = "shooting range console"
	desc = "Displays hit telemetry from the safehouse shooting range targets and resets the lanes."
	icon = 'icons/obj/metallurgy.dmi'
	icon_state = "anvil"
	anchored = TRUE
	var/range_id = "default"

/// Collects nearby shooting range targets sharing this console's range_id.
/obj/effect/extraction_shooting_range_console/proc/linked_targets()
	var/list/found = list()
	for (var/obj/structure/extraction_shooting_range_target/T in range(16, src))
		if (T.range_id == range_id)
			found += T
	return found

/// Resets every target linked to this shooting range console.
/obj/effect/extraction_shooting_range_console/proc/reset_range()
	var/count = 0
	for (var/obj/structure/extraction_shooting_range_target/T in linked_targets())
		T.reset_stats()
		count++
	return count

/obj/effect/extraction_shooting_range_console/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	var/list/targets = linked_targets()
	if (!targets.len)
		to_chat(H, "No shooting range targets are wired to this console.")
		return
	var/list/lines = list()
	for (var/obj/structure/extraction_shooting_range_target/T in targets)
		lines += "[T.name] ([T.range_meters]m): [T.hits] hits, [T.total_damage] total damage, last [T.last_damage]"
	var/choice = WWinput(H, jointext(lines, "\n"), "Shooting range", "Close", list("Reset targets", "Close"))
	if (choice == "Reset targets" && Adjacent(H) && H.stat == CONSCIOUS)
		var/cleared = reset_range()
		to_chat(H, "Reset [cleared] shooting range target\s.")

// Physical hideout upgrade furnishings spawned on the safehouse floor according to room levels.
/obj/structure/extraction_hideout_prop
	name = "hideout station"
	desc = "Upgraded safehouse installation."
	icon = 'icons/obj/metallurgy.dmi'
	icon_state = "anvil"
	anchored = TRUE
	density = TRUE
	var/room_id = ""
	var/room_level = 1

/// Synchronizes physical hideout room furnishings around marker M according to profile P.
/proc/extraction_sync_hideout_props(obj/effect/extraction_house_marker/M, list/P)
	if (!istype(M) || !islist(P))
		return 0
	var/turf/origin = get_turf(M)
	if (!origin)
		return 0
	var/static/list/offsets = list(
		"racks" = list(-2, 2, "Storage Racks"),
		"workbench" = list(2, 2, "Hideout Workbench"),
		"medstation" = list(-2, -2, "Medical Station"),
		"contacts" = list(2, -2, "Contacts Radio Desk"),
		"pouch" = list(0, 3, "Secure Case Locker"))
	var/spawned = 0
	for (var/room_id in offsets)
		var/lvl = extraction_room_level(P, room_id)
		if (lvl <= 0)
			continue
		var/list/spec = offsets[room_id]
		var/turf/T = locate(clamp(origin.x + spec[1], 1, world.maxx), clamp(origin.y + spec[2], 1, world.maxy), origin.z)
		if (!T || T.density)
			continue
		var/obj/structure/extraction_hideout_prop/existing = locate() in T // any storey
		if (!existing)
			existing = new(T)
			existing.should_save = FALSE
			existing.room_id = room_id
		existing.room_level = lvl
		existing.name = "[spec[3]] (Lv.[lvl])"
		existing.desc = "Upgraded safehouse [lowertext(spec[3])] at level [lvl]."
		spawned++
	return spawned
