// Bounded physical train wire codec. No arbitrary vars or type construction.
// Capture never deletes objects. The caller owns freezing and ledger custody.
#define TRAIN_TRANSFER_SEGMENTS 64
#define TRAIN_TRANSFER_ENTITIES 256
#define TRAIN_TRANSFER_TEXT 200000
#define TRAIN_TRANSFER_CRATE_ITEMS 60
#define TRAIN_TRANSFER_BIN_ITEMS 60
#define TRAIN_TRANSFER_ROUTE_STOPS 32

/atom/movable/var/train_transfer_id = null
// Stable train identity is distinct from a particular trip. A stale replay may
// only remove roots still carrying its exact journey tag.
/atom/movable/var/train_transfer_journey = null
/atom/movable/var/train_transfer_digest = null
/obj/structure/trains/var/train_transfer_built = FALSE

/proc/train_transfer_path(text)
	var/static/list/paths
	if(!paths)
		paths = list(/obj/structure/trains, /obj/structure/trains/storage, /obj/structure/trains/storage/miningcart, /obj/structure/trains/storage/tender, /obj/structure/trains/storage/closed, /obj/structure/trains/transport, /obj/structure/trains/transport/flatbed, /obj/structure/trains/transport/cabin, /obj/structure/trains/locomotive, /obj/structure/trains/locomotive/coal, /obj/structure/trains/platform, /obj/structure/trains/locomotive/coal/heavy, /obj/structure/trains/locomotive/coal/mainline, /obj/structure/trains/locomotive/coal/armored/heavy, /obj/structure/trains/locomotive/heavy_diesel, /obj/structure/trains/locomotive/heavy_diesel/mainline, /obj/structure/trains/locomotive/electric, /obj/structure/trains/locomotive/electric/tram, /obj/structure/trains/locomotive/coal/armored, /obj/structure/trains/transport/handcar, /obj/structure/trains/storage/chaldron)
	for(var/path in paths)
		if(text == "[path]") return path
	return null

/proc/train_transfer_fitting_path(text)
	var/static/list/paths
	if(!paths)
		paths = list(/obj/structure/bed, /obj/structure/bed/chair/comfy/blue, /obj/structure/bed/chair/comfy/diner_booth, /obj/structure/table/modern/table, /obj/structure/train_brake_wheel, /obj/structure/train_hopper_lever, /obj/structure/train_tank_valve)
	for(var/path in paths)
		if(text == "[path]") return path
	return null

// A closet or crate that rides on a car with what is inside it. Any standing
// closet subtype; wall-mounted ones are part of a wall. Custom subtype vars
// still refuse through train_transfer_structure_state.
/proc/train_transfer_closet_path(text)
	if(!istext(text) || length(text) > 100) return null
	var/path = text2path(text)
	if(!ispath(path, /obj/structure/closet)) return null
	var/obj/structure/closet/C = path
	return initial(C.wall_mounted) ? null : path

/proc/train_transfer_number(value, lo, hi)
	return isnum(value) && value >= lo && value <= hi && value == round(value)

/proc/train_transfer_string(value, limit = 100)
	return istext(value) && length(value) > 0 && length(value) <= limit

// The car kind of a heavy locomotive's body ("loco_steam"), or null for
// anything else. The engine is the first section of that car.
/proc/train_transfer_body_kind(path)
	if(!ispath(path, /obj/structure/trains/locomotive)) return null
	var/obj/structure/trains/locomotive/L = path
	var/kind = initial(L.body_kind)
	return kind ? "loco_[kind]" : null

/proc/train_transfer_wide(path)
	return path == /obj/structure/trains/platform || !!train_transfer_body_kind(path)

/proc/train_transfer_health_limit(path)
	var/obj/structure/trains/T = path
	return max(1500, initial(T.health))

/proc/train_transfer_fuel_limit(path)
	if(!ispath(path, /obj/structure/trains/locomotive)) return 0
	var/obj/structure/trains/locomotive/L = path
	return max(100, initial(L.max_fuel))

// The working state a section keeps over a journey: field -> list(lowest,
// highest) for a whole number, "flag", "bulk" (an ore stack type as text, or
// null) or "liquid" (a reagent id, or null). Nothing else is read from a car
// or written to one. The limits are the ones of train_couplings.dm,
// train_servicing.dm, train_water.dm and train_adhesion.dm
// (tests/train_transfer_codec checks them against those files).
/proc/train_transfer_state_fields(path)
	if(!train_transfer_path("[path]")) return null
	var/list/fields = list("handbrake" = "flag", "front_coupling" = list(-1, 100), "rear_coupling" = list(-1, 100), "front_auto" = "flag", "rear_auto" = "flag", "front_plough" = "flag", "rear_plough" = "flag", "axle_oil" = list(-150, 600), "axle_seized" = "flag", "brake_shoes" = list(0, 300), "tender_water" = list(0, 2400))
	if(ispath(path, /obj/structure/trains/platform))
		fields += list("locked_doors" = list(0, 65535), "bulk_path" = "bulk", "bulk_amount" = list(0, 100000), "bulk_fill" = list(0, 2), "tank_reagent" = "liquid", "tank_amount" = list(0, 100000), "tender_fuel" = list(0, 1500))
	if(ispath(path, /obj/structure/trains/locomotive))
		fields += list("sand" = list(0, 20), "mileage" = list(0, 1000000))
	if(ispath(path, /obj/structure/trains/locomotive/coal))
		var/obj/structure/trains/locomotive/coal/C = path
		fields += list("water" = list(0, initial(C.max_water)), "boiler_water" = list(0, initial(C.max_boiler)), "pressure" = list(0, 100), "injector" = "flag", "plug_dropped" = "flag", "clinker" = list(0, 100), "scale" = list(0, 100))
	return fields

/proc/train_transfer_state_valid(path, list/state)
	var/list/fields = train_transfer_state_fields(path)
	if(!fields || !islist(state) || state.len != fields.len) return FALSE
	for(var/key in fields)
		if(!(key in state)) return FALSE
		var/value = state[key]
		var/rule = fields[key]
		if(islist(rule))
			if(!train_transfer_number(value, rule[1], rule[2])) return FALSE
		else if(rule == "flag")
			if(!(value in list(FALSE, TRUE))) return FALSE
		else if(rule == "bulk")
			if(!isnull(value) && (!train_transfer_string(value) || !ispath(text2path(value), /obj/item/stack/ore))) return FALSE
		else if(rule == "liquid")
			if(!isnull(value) && (!train_transfer_string(value) || !islist(chemical_reagents_list) || !chemical_reagents_list[value])) return FALSE
		else
			return FALSE
	return TRUE

// Reads the whitelisted state off a car. Amounts travel as whole numbers.
/proc/train_transfer_car_state(obj/structure/trains/car)
	var/list/fields = train_transfer_state_fields(car.type)
	if(!fields) return null
	var/list/state = list()
	for(var/key in fields)
		var/value = car.vars[key]
		var/rule = fields[key]
		if(islist(rule))
			if(!isnum(value)) return null
			state[key] = clamp(round(value, 1), rule[1], rule[2])
		else if(rule == "flag")
			state[key] = !!value
		else
			state[key] = value ? "[value]" : null
	return train_transfer_state_valid(car.type, state) ? state : null

// Optional per-segment fields added after manifest version 2 (segment key
// "extra"). Records without them still load. "reversed": the car is coupled
// back to front. "reverser": an engine's reverser (1 or -1). "route": the
// engine's set train_route (train_routes.dm). "bin": the items in a storage
// wagon's bin, as party freight entries.
/proc/train_transfer_extra_valid(path, list/extra)
	if(isnull(extra)) return TRUE
	if(!islist(extra) || extra.len > 4) return FALSE
	for(var/key in extra)
		var/value = extra[key]
		switch(key)
			if("reversed")
				if(!(value in list(FALSE, TRUE))) return FALSE
			if("reverser")
				if(!ispath(path, /obj/structure/trains/locomotive) || !(value in list(-1, 1))) return FALSE
			if("route")
				if(!ispath(path, /obj/structure/trains/locomotive) || !islist(value) || length(value) > TRAIN_TRANSFER_ROUTE_STOPS) return FALSE
				for(var/stop in value)
					if(!train_transfer_string(stop, 64)) return FALSE
			if("bin")
				if(!ispath(path, /obj/structure/trains/storage) || !islist(value) || length(value) > TRAIN_TRANSFER_BIN_ITEMS) return FALSE
				var/obj/structure/trains/storage/W = path
				if(length(value) > initial(W.max_storage)) return FALSE
				var/list/item_ids = list()
				for(var/entry in value)
					if(!party_freight_entry_valid(entry)) return FALSE
					var/list/L = entry
					var/source_id = L["edge_source_id"]
					if(!isnull(source_id))
						if(!train_edge_source_id_valid(source_id) || item_ids[source_id]) return FALSE
						item_ids[source_id] = TRUE
			else
				return FALSE
	return TRUE

/proc/train_transfer_apply_car_state(obj/structure/trains/car, list/state)
	if(!car || !train_transfer_state_valid(car.type, state)) return FALSE
	for(var/key in train_transfer_state_fields(car.type))
		car.vars[key] = state[key]
	return TRUE

// Explicit projection for bounded fittings. Unknown durable fields refuse,
// instead of silently resetting a customized structure to its type defaults.
/proc/train_transfer_structure_fields(path)
	var/list/fields = list("name", "desc", "dir", "color", "icon_state", "anchored", "density", "opacity", "pixel_x", "pixel_y", "layer", "flammable")
	if(train_transfer_closet_path("[path]"))
		fields |= list("opened", "welded", "health", "storage_capacity", "custom_code", "locked", "icon_closed", "icon_opened", "store_misc", "store_items", "store_mobs", "wall_mounted")
		if(ispath(path, /obj/structure/closet/crate))
			fields |= list("rigged", "storagecap")
	else if(ispath(path, /obj/structure/bed) && train_transfer_fitting_path("[path]"))
		fields |= list("material", "padding_material", "base_icon", "applies_material_colour", "can_buckle", "buckle_dir", "buckle_lying", "persistence_bed_owner_ckey")
	else if(!train_transfer_fitting_path("[path]"))
		return null
	return fields

/proc/train_transfer_structure_state_valid(path, list/state)
	var/list/fields = train_transfer_structure_fields(path)
	if(!fields || !islist(state)) return FALSE
	// Older berth manifests have no placer. The optional field preserves the
	// original shape when there is no evidence to transfer.
	if(path == /obj/structure/bed && ("persistence_bed_placed_by" in state))
		fields += "persistence_bed_placed_by"
	if(state.len != fields.len) return FALSE
	for(var/key in fields)
		if(!(key in state)) return FALSE
		var/value = state[key]
		if(key in list("material", "padding_material"))
			if(isnull(value) && key == "padding_material") continue
			if(!istext(value) || !istype(get_material_by_name(value), /material)) return FALSE
		else if(key in list("persistence_bed_owner_ckey", "persistence_bed_placed_by"))
			if(!isnull(value) && !persistence_owner_valid(value)) return FALSE
		else if(key in list("name", "desc", "color", "icon_state", "base_icon", "icon_closed", "icon_opened"))
			if(!isnull(value) && (!istext(value) || length(value) > 2048)) return FALSE
		else if(!isnum(value) || abs(value) > 1000000)
			return FALSE
	return TRUE

// Re-created constructor defaults are not transferable custom state. Admit
// only exact inert values; unknown fields and any active relationship refuse.
/proc/train_transfer_structure_baseline(obj/structure/A, key)
	var/value = A.vars[key]
	switch(key)
		if("paths", "climbers", "vis_contents", "vis_locs", "underlays")
			return islist(value) && !length(value)
		if("animate_movement")
			// /obj declares animate_movement = 2 (objects/objs.dm). Native
			// initial() does not report that effective inherited value here.
			// Exact supported structures reconstruct with 2; other modes refuse.
			return isnum(value) && value == 2
		if("override")
			return isnum(value) && value == 0
		if("transform")
			var/matrix/M = value
			return istype(M) && M.a == 1 && M.b == 0 && M.c == 0 && M.d == 0 && M.e == 1 && M.f == 0
		if("filters")
			return !length(A.filters)
		if("overlays")
			var/standard_tram_seat = A.type == /obj/structure/bed/chair/comfy/blue
			if(A.type != /obj/structure/bed && !standard_tram_seat) return !length(A.overlays)
			// Exact generated overlays only; arbitrary furniture profiles still refuse.
			var/obj/structure/bed/B = A
			if(!istype(B.material, /material) || B.modular_furniture_shape) return FALSE
			var/list/expected = list()
			var/image/base = image('icons/obj/bed_chair.dmi', B.base_icon)
			if(B.applies_material_colour) base.color = B.material.icon_colour
			expected += base.appearance
			if(B.padding_material)
				if(!istype(B.padding_material, /material)) return FALSE
				var/image/padding = image(B.icon, "[B.base_icon]_padding")
				padding.color = standard_tram_seat ? B.padding_shade() : B.padding_material.icon_colour
				expected += padding.appearance
				if(standard_tram_seat)
					var/image/over = image(B.icon, "[B.base_icon]_padding_over")
					over.color = B.padding_material.icon_colour
					over.layer = FLY_LAYER
					expected += over.appearance
					if(B.buckled_mob)
						var/image/armrest = image(B.icon, "[B.base_icon]_armrest")
						armrest.color = B.padding_shade()
						armrest.layer = MOB_LAYER + 0.1
						expected += armrest.appearance
			if(B.overlays.len != expected.len) return FALSE
			for(var/i = 1, i <= expected.len, i++)
				if(B.overlays[i] != expected[i]) return FALSE
			return TRUE
	return FALSE

/proc/train_transfer_structure_state(obj/structure/A, seated_ok = FALSE)
	// seated_ok: someone sitting on it does not count (they travel on their own).
	if(!A || QDELETED(A) || (A.buckled_mob && !seated_ok)) return null
	var/list/fields = train_transfer_structure_fields(A.type)
	if(!fields) return null
	if(A.type == /obj/structure/bed && A.vars["persistence_bed_placed_by"])
		fields += "persistence_bed_placed_by"
	if(istype(A, /obj/structure/closet))
		var/obj/structure/closet/C = A
		if(C.breakout) return null
	var/list/ignored = list("train_transfer_id", "train_transfer_journey", "train_transfer_digest", "train_edge_source_id", "loc", "locs", "pixloc", "contents", "x", "y", "z")
	for(var/key in A.get_saved_vars())
		if(!(key in fields) && !(key in ignored) && !train_transfer_structure_baseline(A, key)) return null
	var/list/state = list()
	for(var/key in fields)
		if(!(key in A.vars)) return null
		var/value = A.vars[key]
		if(key in list("material", "padding_material"))
			var/material/M = value
			if(istype(M) && get_material_by_name(M.name) != M) return null
			state[key] = istype(M) ? M.name : null
		else
			state[key] = value
	return train_transfer_structure_state_valid(A.type, state) ? state : null

/proc/train_transfer_apply_structure_state(obj/structure/A, list/state)
	if(!A || !train_transfer_structure_state_valid(A.type, state)) return FALSE
	for(var/key in train_transfer_structure_fields(A.type))
		var/value = state[key]
		A.vars[key] = (key in list("material", "padding_material")) ? (isnull(value) ? null : get_material_by_name(value)) : value
	if(istype(A, /obj/structure/bed))
		var/obj/structure/bed/B = A
		if(B.type == /obj/structure/bed)
			B.persistence_bed_placed_by = state["persistence_bed_placed_by"]
		B.update_icon()
		// update_icon regenerates labels; custom saved labels remain authoritative.
		B.name = state["name"]
		B.desc = state["desc"]
		B.icon_state = state["icon_state"]
	return TRUE

// The constructor-owned bin is rebuilt when its wagon is constructed at the
// destination; what it holds travels in the segment's "bin" extra.
/// Returns the canonical internal container of a legacy storage wagon.
/proc/train_transfer_wagon_storage(obj/structure/trains/storage/W)
	if(!istype(W) || length(W.contents) != 1)
		return null
	var/obj/item/weapon/storage/internal/bin = W.storage
	return bin?.type == /obj/item/weapon/storage/internal && bin.loc == W ? bin : null

// API result: error, or manifest plus live cars/loads for a caller-owned freeze.
// riders: a list to collect the people aboard into, as list(mob, segment,
// slot), instead of encoding them; a train driven over a map edge
// (train_edge_crossing.dm) sends them as ordinary travellers.
/proc/train_transfer_capture(obj/structure/trains/head, party, source, destination, station, journey = null, list/riders = null)
	// Final recapture must retain the journey already bound by the prelease.
	if(!isnull(journey) && !train_transfer_string(journey)) return list("error" = "Invalid train journey identity.")
	if(!isnull(journey))
		for(var/i = 1, i <= length(journey), i++)
			if(!findtext("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.:@-", copytext(journey, i, i + 1))) return list("error" = "Invalid train journey identity.")
	if(!istype(head) || !party_train_valid_party(party)) return list("error" = "No valid train owner.")
	var/list/cars = list()
	var/obj/structure/trains/car = head
	while(car)
		if((car in cars) || cars.len >= TRAIN_TRANSFER_SEGMENTS) return list("error" = "The consist is cyclic or too long.")
		if(!train_transfer_path("[car.type]") || !isturf(car.loc)) return list("error" = "This car or its contained load cannot travel yet.")
		if(length(car.contents) || istype(car, /obj/structure/trains/storage))
			var/obj/item/weapon/storage/internal/bin = train_transfer_wagon_storage(car)
			if(!bin)
				return list("error" = "This car or its contained load cannot travel yet.")
			if(length(bin.contents) > TRAIN_TRANSFER_BIN_ITEMS)
				return list("error" = "[car.name] holds too much to travel. Unload some of it first.")
		if(car.health <= 0) return list("error" = "Repair the train before travelling.")
		// A car coupled back to front faces the other way and travels as such.
		if(car.reversed && car == head) return list("error" = "The front car is coupled back to front. Turn the train round to travel between regions.")
		if(car.derailed) return list("error" = "Put the whole train back on the rails first.")
		if(istype(car, /obj/structure/trains/platform))
			var/obj/structure/trains/platform/P = car
			if(P.braced || P.wrecked) return list("error" = "Unbrace and repair the train first.")
		if(istype(car, /obj/structure/trains/locomotive))
			var/obj/structure/trains/locomotive/E = car
			if(E.engine_disabled()) return list("error" = "Repair the locomotive before travelling.")
		if(cars.len)
			var/obj/structure/trains/previous = cars[cars.len]
			if(car.train_heading() != head.dir || car.loc != get_step(previous, turn(head.dir, 180))) return list("error" = "Stage the whole train on straight track before travelling.")
		cars += car
		car = car.connected
	if(!head.train_transfer_id)
		head.train_transfer_id = md5("[source]-[world.realtime]-[rand(1, 1000000000)]-\ref[head]")
	var/id = head.train_transfer_id
	if(isnull(journey))
		journey = md5("[id]-[source]-[destination]-[world.realtime]-[rand(1, 1000000000)]")
	var/list/M = list("kind" = "train", "version" = 2, "id" = id, "journey" = journey, "party" = party, "source" = source, "destination" = destination, "station" = station, "segments" = list(), "entities" = list(), "accounts" = list())
	var/list/segments = M["segments"]
	var/list/entities = M["entities"]
	var/list/accounts = M["accounts"]
	var/list/loads = list()
	var/list/claimed = list()
	for(var/i = 1, i <= cars.len, i++)
		car = cars[i]
		var/list/S = list("id" = "[id]:s[i]", "type" = "[car.type]", "dir" = car.dir, "health" = max(1, round(car.health, 1)), "on" = !!car.on, "fuel" = 0, "car_kind" = "", "car_id" = "", "seg_index" = 0, "open_doors" = 0, "state" = train_transfer_car_state(car))
		if(islist(riders)) S["id"] = car.ensure_train_edge_source_id()
		if(!S["state"]) return list("error" = "[car.name] is in a state that cannot travel yet.")
		var/list/extra = list()
		if(car.reversed) extra["reversed"] = TRUE
		if(istype(car, /obj/structure/trains/locomotive))
			var/obj/structure/trains/locomotive/RL = car
			if(RL.reverser in list(-1, 1)) extra["reverser"] = RL.reverser
			if(islist(car.train_route) && length(car.train_route))
				var/list/route = list()
				for(var/stop in car.train_route)
					if(!train_transfer_string(stop, 64) || route.len >= TRAIN_TRANSFER_ROUTE_STOPS) return list("error" = "[car.name]'s set route cannot travel. Clear it first.")
					route += stop
				extra["route"] = route
		if(istype(car, /obj/structure/trains/storage))
			var/obj/structure/trains/storage/SW = car
			var/list/bin_items = list()
			for(var/atom/movable/inside in SW.storage)
				var/list/entry = istype(inside, /obj/item) ? party_freight_encode_item(inside) : null
				if(!entry) return list("error" = "[inside.name] in [car.name] cannot be carried over the border. Take it out first.")
				if(islist(riders))
					var/obj/item/BI = inside
					entry["edge_source_id"] = BI.ensure_train_edge_source_id()
				bin_items += list(entry)
			if(bin_items.len) extra["bin"] = bin_items
		if(extra.len) S["extra"] = extra
		var/list/tiles = list(null, car.loc, null)
		if(istype(car, /obj/structure/trains/locomotive))
			var/obj/structure/trains/locomotive/L = car
			S["fuel"] = clamp(round(L.fuel, 1), 0, train_transfer_fuel_limit(L.type))
			// A heavy locomotive is the first section of its own body.
			if(L.body_kind)
				S["car_kind"] = "loco_[L.body_kind]"
				S["car_id"] = L.car_id
				S["seg_index"] = 1
				tiles = train_platform_tiles(car.loc, car.dir)
		if(istype(car, /obj/structure/trains/platform))
			var/obj/structure/trains/platform/P = car
			S["car_kind"] = P.car_kind
			S["car_id"] = P.car_id
			S["seg_index"] = P.seg_index
			S["open_doors"] = P.open_doors
			tiles = train_platform_tiles(car.loc, car.dir)
		segments += list(S)
		for(var/slot in list(2, 1, 3))
			var/turf/T = tiles[slot]
			if(!T) continue
			if(slot != 2 && train_centre_of_other(T, car)) continue
			for(var/atom/movable/A in storey_contents(T, car))
				if((A in cars) || istype(A, /obj/structure/train_part) || claimed[A] || !train_platform_carries(A)) continue
				if(islist(riders) && istype(A, /mob/living/human))
					riders += list(list(A, i, slot))
					claimed[A] = TRUE
					continue
				if(entities.len >= TRAIN_TRANSFER_ENTITIES) return list("error" = "Too many objects aboard.")
				var/list/E = list("id" = "[id]:e[entities.len + 1]", "segment" = i, "slot" = slot, "dir" = A.dir, "anchored" = !!A.anchored)
				if(istype(A, /mob/living/human))
					var/mob/living/human/H = A
					if(H.client) H.record_persistence_owner()
					if(!persistence_owner_valid(H.persistence_owner_ckey) || H.stat != CONSCIOUS || H.health < H.maxHealth || H.restrained() || H.buckled || H.pulling) return list("error" = "All riders must be healthy, unrestrained and unbuckled account-owned characters.")
					if(H.persistence_owner_ckey in accounts) return list("error" = "Duplicate account aboard.")
					var/items = H.region_travel_items()
					if(istext(items)) return list("error" = items)
					E["kind"] = "character"
					E["payload"] = H.region_travel_payload(items, party)
					accounts += H.persistence_owner_ckey
				else if(istype(A, /obj/item))
					E["kind"] = "item"
					E["payload"] = party_freight_encode_item(A)
					if(!E["payload"]) return list("error" = "[A.name] aboard cannot be carried over the border. Take it off the train first.")
				else if(istype(A, /obj/structure/closet))
					var/obj/structure/closet/C = A
					if(!train_transfer_closet_path("[C.type]")) return list("error" = "[C.name] is fixed to a wall and cannot travel in a physical train.")
					if(C.opened) return list("error" = "Close [C.name] before travelling.")
					var/list/entries = list()
					for(var/atom/movable/inside in C)
						if(ismob(inside)) return list("error" = "Someone is inside [C.name]. They must come out before the train travels.")
						if(!istype(inside, /obj/item)) return list("error" = "[inside.name] in [C.name] cannot travel. Take it out first.")
						if(entries.len >= TRAIN_TRANSFER_CRATE_ITEMS) return list("error" = "[C.name] holds too many things to travel. Unload some first.")
						var/list/entry = party_freight_encode_item(inside)
						if(!entry) return list("error" = "[inside.name] in [C.name] cannot be carried over the border. Take it out first.")
						if(islist(riders))
							var/obj/item/I = inside
							entry["edge_source_id"] = I.ensure_train_edge_source_id()
						entries += list(entry)
					E["kind"] = "crate"
					var/list/state = train_transfer_structure_state(C)
					if(!state) return list("error" = "[C.name] has custom state that cannot travel yet.")
					E["payload"] = list("type" = "[C.type]", "items" = entries, "state" = state)
				else if(train_transfer_fitting_path("[A.type]") && !length(A.contents))
					var/list/state = train_transfer_structure_state(A, islist(riders))
					if(!state) return list("error" = "A fitting has unsupported custom state or is occupied.")
					E["kind"] = "fitting"
					E["payload"] = list("type" = "[A.type]", "state" = state)
				else
					return list("error" = "[A.name] cannot travel in a physical train yet.")
				if(islist(riders))
					var/obj/O = A
					E["id"] = O.ensure_train_edge_source_id()
				claimed[A] = TRUE
				loads += A
				entities += list(E)
	if(!train_transfer_decode(json_encode(M))) return list("error" = "The train manifest is unsupported or too large.")
	var/digest = md5(json_encode(M))
	for(var/atom/movable/A in cars + loads)
		A.train_transfer_id = id
		A.train_transfer_journey = journey
		A.train_transfer_digest = digest
	for(var/obj/structure/trains/C in cars) C.train_transfer_built = FALSE
	return list("manifest" = M, "cars" = cars, "loads" = loads, "riders" = riders)

/proc/train_transfer_decode(text)
	if(!istext(text) || length(text) > TRAIN_TRANSFER_TEXT) return null
	var/list/M
	try
		M = json_decode(text)
	catch
		return null
	if(!islist(M) || M["kind"] != "train" || M["version"] != 2 || !train_transfer_string(M["id"]) || !party_train_valid_party(M["party"])) return null
	for(var/key in list("journey", "source", "destination", "station"))
		if(!train_transfer_string(M[key])) return null
	var/list/segments = M["segments"]
	var/list/entities = M["entities"]
	var/list/accounts = M["accounts"]
	if(!islist(segments) || !segments.len || segments.len > TRAIN_TRANSFER_SEGMENTS || !islist(entities) || entities.len > TRAIN_TRANSFER_ENTITIES || !islist(accounts)) return null
	// A typed loop skips what is not a list: refuse those entries outright.
	for(var/entry in segments + entities)
		if(!islist(entry)) return null
	var/list/ids = list()
	for(var/list/S in segments)
		if(!islist(S) || !train_transfer_string(S["id"]) || (S["id"] in ids)) return null
		ids += S["id"]
		var/path = train_transfer_path(S["type"])
		if(!path || (S.len != 11 && !(S.len == 12 && ("extra" in S))) || !train_transfer_extra_valid(path, S["extra"]) || !(S["dir"] in cardinal) || !train_transfer_number(S["health"], 1, train_transfer_health_limit(path)) || !(S["on"] in list(FALSE, TRUE)) || !train_transfer_number(S["fuel"], 0, train_transfer_fuel_limit(path))) return null
		var/body = train_transfer_body_kind(path)
		if(path == /obj/structure/trains/platform)
			if(!train_car_layout(S["car_kind"]) || !train_transfer_string(S["car_id"]) || !train_transfer_number(S["seg_index"], 1, train_car_length(S["car_kind"])) || !train_transfer_number(S["open_doors"], 0, 65535)) return null
		else if(body)
			if(S["car_kind"] != body || !train_transfer_string(S["car_id"]) || S["seg_index"] != 1 || S["open_doors"] != 0) return null
		else if(S["car_kind"] != "" || S["car_id"] != "" || S["seg_index"] != 0 || S["open_doors"] != 0)
			return null
		if(!train_transfer_state_valid(path, S["state"])) return null
	// A platform car or a heavy locomotive is complete, of its kind's
	// length, never a truncated prefix; a locomotive body only ever
	// follows its own engine, and no two vehicles share a car id.
	var/list/car_ids = list()
	for(var/i = 1, i <= segments.len, i++)
		var/list/S = segments[i]
		var/body = train_transfer_body_kind(train_transfer_path(S["type"]))
		if(S["type"] != "/obj/structure/trains/platform" && !body) continue
		var/car_len = train_car_length(S["car_kind"])
		if(S["seg_index"] != 1 || i + car_len - 1 > segments.len || (S["car_id"] in car_ids)) return null
		var/list/layout = train_car_layout(S["car_kind"])
		if(!body && layout["engine"]) return null
		car_ids += S["car_id"]
		for(var/j = 2, j <= car_len, j++)
			var/list/part = segments[i + j - 1]
			if(part["type"] != "/obj/structure/trains/platform" || part["seg_index"] != j || part["car_id"] != S["car_id"] || part["car_kind"] != S["car_kind"]) return null
		// A load of bulk or liquid fits the car that carries it.
		if(!body)
			var/list/first = S["state"]
			if(first["bulk_amount"] > layout["bulk"] || first["tank_amount"] > (isnum(layout["tank"]) ? layout["tank"] : 0)) return null
		i += car_len - 1
	var/list/owners = list()
	for(var/list/E in entities)
		if(!islist(E) || !train_transfer_string(E["id"]) || (E["id"] in ids) || !train_transfer_number(E["segment"], 1, segments.len) || !train_transfer_number(E["slot"], 1, 3) || !(E["dir"] in cardinal) || !(E["anchored"] in list(FALSE, TRUE))) return null
		ids += E["id"]
		var/list/S = segments[E["segment"]]
		if(!train_transfer_wide(train_transfer_path(S["type"])) && E["slot"] != 2) return null
		switch(E["kind"])
			if("character")
				var/list/P = region_travel_decode(E["payload"])
				if(!P || (P["owner"] in owners) || P["party"] != M["party"]) return null
				owners += P["owner"]
			if("item")
				if(!party_freight_entry_valid(E["payload"])) return null
			if("crate")
				var/list/P = E["payload"]
				if(!islist(P) || !train_transfer_closet_path(P["type"]) || !islist(P["items"]) || length(P["items"]) > TRAIN_TRANSFER_CRATE_ITEMS || !train_transfer_structure_state_valid(train_transfer_closet_path(P["type"]), P["state"])) return null
				var/list/item_ids = list()
				for(var/list/entry in P["items"])
					if(!party_freight_entry_valid(entry)) return null
					var/source_id = entry["edge_source_id"]
					if(!isnull(source_id))
						if(!train_edge_source_id_valid(source_id) || item_ids[source_id]) return null
						item_ids[source_id] = TRUE
			if("fitting")
				var/list/P = E["payload"]
				if(!islist(P) || !train_transfer_fitting_path(P["type"]) || !train_transfer_structure_state_valid(train_transfer_fitting_path(P["type"]), P["state"])) return null
			else
				return null
	if(accounts.len != owners.len) return null
	var/list/checked_accounts = list()
	for(var/account in accounts)
		if(!(account in owners) || (account in checked_accounts)) return null
		checked_accounts += account
	return M

// Build only after the caller has reserved all arrival deck tiles. Repeated
// delivery returns the existing consist, never constructs another train.
// fresh: the caller keeps its own record of what it built (train_edge_crossing.dm),
// so the search of the whole world for an earlier delivery is skipped.
/proc/train_transfer_build(list/M, list/centres, heading = null, fresh = FALSE, list/headings = null)
	M = train_transfer_decode(json_encode(M))
	if(!M || !islist(centres) || centres.len != length(M["segments"])) return null
	// Digest is a local idempotency witness, not a network authentication proof.
	var/digest = md5(json_encode(M))
	var/found_partial = FALSE
	var/obj/structure/trains/completed_head = null
	if(!fresh)
		for(var/atom/movable/existing in world)
			if(existing.train_transfer_id != M["id"]) continue
			if(existing.train_transfer_journey != M["journey"] || existing.train_transfer_digest != digest) return null
			found_partial = TRUE
			if(istype(existing, /obj/structure/trains))
				var/obj/structure/trains/car = existing
				if(car.train_transfer_built)
					if(completed_head) return null
					completed_head = car
	if(completed_head) return completed_head
	if(found_partial) return null
	// region_travel_build can clear another body's account ownership. Refuse
	// that conflict before constructing anything, rather than trying to undo it.
	for(var/mob/living/human/existing_body in human_mob_list)
		if(!QDELETED(existing_body) && (existing_body.persistence_owner_ckey in M["accounts"])) return null
	var/list/first_segment = M["segments"][1]
	if(isnull(heading)) heading = first_segment["dir"]
	if(!(heading in cardinal)) return null
	var/list/angles = list("1" = 0, "2" = 180, "4" = -90, "8" = 90)
	var/rotation = angles["[heading]"] - angles["[first_segment["dir"]]"]
	var/list/cars = list()
	var/list/built = list()
	var/list/segments = M["segments"]
	if(headings && headings.len != segments.len) return null
	// Validate the complete footprint before constructing even the first car.
	for(var/i = 1, i <= segments.len, i++)
		var/turf/T = centres[i]
		if(!isturf(T)) return null
		var/list/S = segments[i]
		var/face = headings ? headings[i] : heading
		if(!(face in cardinal)) return null
		var/list/tiles = train_platform_tiles(T, face)
		if(train_transfer_wide(train_transfer_path(S["type"])) && (!tiles[1] || !tiles[3])) return null
	for(var/i = 1, i <= segments.len, i++)
		var/list/S = segments[i]
		var/path = train_transfer_path(S["type"])
		var/turf/T = centres[i]
		if(!isturf(T)) return null
		var/obj/structure/trains/car = new path(T)
		built += car
		car.train_transfer_id = M["id"]
		car.train_transfer_journey = M["journey"]
		car.train_transfer_digest = digest
		car.dir = headings ? headings[i] : heading
		car.health = S["health"]
		car.on = FALSE
		car.automovement = FALSE
		train_transfer_apply_car_state(car, S["state"])
		var/list/extra = S["extra"]
		if(islist(extra))
			if(extra["reversed"])
				car.reversed = TRUE
				car.dir = turn(car.dir, 180)
			if(islist(extra["route"]))
				var/list/route = extra["route"]
				car.train_route = route.Copy()
			if(istype(car, /obj/structure/trains/locomotive) && extra["reverser"])
				var/obj/structure/trains/locomotive/RL = car
				RL.reverser = extra["reverser"]
			if(islist(extra["bin"]))
				var/obj/structure/trains/storage/SW = car
				var/obj/item/weapon/storage/internal/bin = train_transfer_wagon_storage(SW)
				if(!bin)
					for(var/atom/movable/B in built) qdel(B)
					return null
				for(var/list/entry in extra["bin"])
					if(!party_freight_build_item(entry, bin))
						for(var/atom/movable/B in built) qdel(B)
						return null
		if(istype(car, /obj/structure/trains/locomotive))
			var/obj/structure/trains/locomotive/L = car
			L.fuel = S["fuel"]
			if(L.body_kind)
				L.car_id = S["car_id"]
				L.build_body()
			if(headings) train_arc_pose(L, L.body_parts, L.dir)
			// The engine keeps running when it still could be started here.
			if(S["on"] && !L.engine_disabled() && (L.fuel > 0 || !L.max_fuel) && !L.start_problem())
				L.on = TRUE
				L.update_icon()
		else if(istype(car, /obj/structure/trains/platform))
			var/obj/structure/trains/platform/P = car
			P.car_kind = S["car_kind"]
			P.car_id = S["car_id"]
			P.seg_index = S["seg_index"]
			P.open_doors = S["open_doors"]
			P.apply_layout()
			if(headings) train_arc_pose(P, P.deck_parts, P.dir)
		else if(headings)
			train_arc_pose(car, null, car.dir)
		if(cars.len)
			var/obj/structure/trains/previous = cars[cars.len]
			SET_LAZY_ON(previous, connected, car)
		cars += car
	for(var/obj/structure/trains/car in cars) car.update_couplers()
	for(var/list/E in M["entities"])
		var/obj/structure/trains/car = cars[E["segment"]]
		var/list/tiles = train_platform_tiles(car.loc, car.dir)
		var/turf/T = tiles[E["slot"]]
		var/atom/movable/A
		var/list/P = E["payload"]
		switch(E["kind"])
			if("character")
				A = region_travel_build(region_travel_decode(E["payload"]), T)
			if("item")
				A = party_freight_build_item(P, T)
			if("crate")
				var/path = train_transfer_closet_path(P["type"])
				A = new path(T)
				// A closet subtype may stock itself when made: only what travelled goes in.
				for(var/atom/movable/stocked in A.contents.Copy())
					if(!ismob(stocked)) qdel(stocked)
				train_transfer_apply_structure_state(A, P["state"])
				for(var/list/entry in P["items"])
					if(!party_freight_build_item(entry, A))
						qdel(A)
						for(var/atom/movable/B in built) qdel(B)
						return null
			if("fitting")
				var/path = train_transfer_fitting_path(P["type"])
				A = new path(T)
				train_transfer_apply_structure_state(A, P["state"])
		if(!A)
			for(var/atom/movable/B in built) qdel(B)
			return null
		built += A
		A.train_transfer_id = M["id"]
		A.train_transfer_journey = M["journey"]
		A.train_transfer_digest = digest
		var/car_rotation = rotation
		if(headings)
			var/list/S = segments[E["segment"]]
			car_rotation = angles["[car.dir]"] - angles["[S["dir"]]"]
		A.dir = turn(E["dir"], car_rotation)
		A.anchored = E["anchored"]
		// A secured load rides with a legacy transport car (trains.dm Move).
		if(A.anchored && isobj(A) && istype(car, /obj/structure/trains/transport))
			car.transporting |= A
	var/obj/structure/trains/head = cars[1]
	head.train_transfer_built = TRUE
	return head

// Caller may invoke only after ledger grants source deletion/replay custody.
/proc/train_transfer_remove(id, journey)
	if(!train_transfer_string(id) || !train_transfer_string(journey)) return FALSE
	for(var/atom/movable/A in world)
		if(A.train_transfer_id == id && A.train_transfer_journey == journey) qdel(A)
	return TRUE

#undef TRAIN_TRANSFER_BIN_ITEMS
#undef TRAIN_TRANSFER_ROUTE_STOPS
