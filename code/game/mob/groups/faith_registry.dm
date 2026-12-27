// The faiths of the world, kept by name. Each faith is one record:
//   id, name, focus, style (the clergy tradition), symbol, color1, color2,
//   founded (realtime), head and head_name (the founder or current head).
// On persistent worlds the registry is one file shared by every region of a
// shard group (beside the divine customs, account_files.dm), so a faith
// founded on one land is known on every land. Round maps keep their faiths in
// memory only. This replaces the old positional map.custom_religions rows and
// their faith points; a saved world's old rows are absorbed once.

#define FAITH_REGISTRY_FILE "data/faiths.json"
#define FAITH_NAME_MAX 64

// name -> record. Loaded on first use; null until then.
var/global/list/faith_registry_cache = null

/proc/faith_focuses()
	return list("Combat", "Knowledge", "Production")

/proc/faith_styles()
	return list("Shamans", "Priests", "Cultists", "Monks", "Clerics")

/proc/faith_symbols()
	return list("Star", "Sun", "Moon", "Skull", "Hammer", "Scales", "Cross", "Tree")

// Whether the registry lives in a file (persistent worlds) or only in memory.
/proc/faith_registry_saved()
	return map && map.persistence

/proc/faith_registry_path()
	return account_shared_whole_file("faiths.json", FAITH_REGISTRY_FILE)

/proc/faith_colour_ok(colour)
	return istext(colour) && findtext(colour, regex(@"^#[0-9a-fA-F]{6}$"))

// A clean copy of one record, or null when it cannot be used.
/proc/faith_clean(list/F, name)
	if (!islist(F))
		return null
	name = istext(name) ? name : F["name"]
	if (!istext(name) || !length(name) || length(name) > FAITH_NAME_MAX || name == "none")
		return null
	var/list/clean = list("name" = name)
	clean["id"] = istext(F["id"]) && length(F["id"]) <= 32 ? F["id"] : faith_new_id(name)
	clean["faith_id"] = istext(F["faith_id"]) && length(F["faith_id"]) == 10 && copytext(F["faith_id"], 1, 3) == "f_" ? F["faith_id"] : faith_immutable_id(name)
	clean["creed"] = (F["creed"] in list("monotheistic", "pantheistic")) ? F["creed"] : "monotheistic"
	clean["focus"] = (F["focus"] in faith_focuses()) ? F["focus"] : "Knowledge"
	clean["style"] = (F["style"] in faith_styles()) ? F["style"] : "Priests"
	clean["symbol"] = (F["symbol"] in faith_symbols()) ? F["symbol"] : "Star"
	clean["color1"] = faith_colour_ok(F["color1"]) ? F["color1"] : "#000000"
	clean["color2"] = faith_colour_ok(F["color2"]) ? F["color2"] : "#FFFFFF"
	clean["founded"] = isnum(F["founded"]) ? F["founded"] : world.realtime
	if (account_file_account_valid(F["head"]))
		clean["head"] = F["head"]
		if (istext(F["head_name"]))
			clean["head_name"] = copytext(F["head_name"], 1, 65)
	if (islist(F["canon"]))
		var/list/canon = list()
		for (var/page in F["canon"])
			if (istext(page) && length(trim(page)) && canon.len < 8)
				canon += copytext(trim(page), 1, 601)
		if (canon.len)
			clean["canon"] = canon
	if (istext(F["parent_faith"]) && length(F["parent_faith"]) && length(F["parent_faith"]) <= FAITH_NAME_MAX)
		clean["parent_faith"] = F["parent_faith"]
	if (isnum(F["schism_at"]) && F["schism_at"] > 0)
		clean["schism_at"] = F["schism_at"]
	if (islist(F["orders"]))
		var/list/orders = list()
		for (var/oname in F["orders"])
			var/list/O = F["orders"][oname]
			if (istext(oname) && length(oname) && length(oname) <= 48 && islist(O) && orders.len < 12)
				orders[oname] = list("prior" = istext(O["prior"]) ? copytext(O["prior"], 1, 65) : "", "region" = istext(O["region"]) ? copytext(O["region"], 1, 48) : "here")
		if (orders.len)
			clean["orders"] = orders
	faith_clean_ranks(F, clean) // faith_ranks.dm
	faith_clean_houses(F, clean) // faith_houses.dm
	faith_clean_god(F, clean) // faith_gods.dm (hidden)
	return clean

/proc/faith_new_id(name)
	return copytext(md5("[name]:[world.realtime]:[rand(1, 1000000)]"), 1, 13)

/proc/faith_immutable_id(name)
	return "f_[copytext(md5("faith:[name]"), 1, 9)]"

/proc/faith_creed_mult(name)
	var/list/F = faith_get(name)
	if (!islist(F))
		return 1
	return F["creed"] == "pantheistic" ? 0.85 : 1.15

// The shared file read whole, or null when it is half-written or damaged, so
// that a torn read is read again later and never saved back over the file.
/proc/faith_registry_read(path)
	. = list()
	if (!fexists(path))
		return
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	if (!islist(raw))
		return null
	for (var/name in raw)
		var/list/F = faith_clean(raw[name], name)
		if (F)
			.[name] = F

// The registry, read again when another region has changed the shared file.
/proc/faith_registry(fresh = FALSE)
	if (!faith_registry_saved())
		if (!islist(faith_registry_cache))
			faith_registry_cache = list()
		faith_absorb_legacy()
		return faith_registry_cache
	var/path = faith_registry_path()
	if (!islist(faith_registry_cache) || account_whole_file_stale(path, fresh))
		var/list/read = faith_registry_read(path)
		if (read)
			faith_registry_cache = read
		else if (!islist(faith_registry_cache))
			return list() // nothing good read yet; try again next time
	faith_absorb_legacy() // retried until it has run outside a world load
	return faith_registry_cache

/proc/faith_registry_save()
	if (!faith_registry_saved() || !islist(faith_registry_cache))
		return FALSE
	return account_whole_file_save(faith_registry_path(), json_encode(faith_registry_cache))

// Old saved worlds kept faiths as positional rows on the map:
// list(founder mob, focus, points, symbol, colour 1, colour 2, style).
// They move into the registry once; a faith another land already holds keeps
// that land's record. The points are dropped with the rest of faith points.
/proc/faith_absorb_legacy()
	if (!map || !islist(map.custom_religions) || !map.custom_religions.len || persistence_active_operation)
		return FALSE
	var/list/R = faith_registry_cache
	var/changed = FALSE
	for (var/name in map.custom_religions)
		if (!istext(name) || R[name])
			continue
		var/list/F = faith_legacy_record(name)
		if (F)
			R[name] = F
			changed = TRUE
	map.custom_religions = list()
	map.custom_religion_nr = list()
	if (changed)
		faith_registry_save()
	return changed

// One old positional row as a record, or null.
/proc/faith_legacy_record(name)
	if (!map || !islist(map.custom_religions))
		return null
	var/list/row = map.custom_religions[name]
	if (!islist(row) || row.len < 7)
		return null
	var/list/F = list("focus" = row[2], "symbol" = row[4], "color1" = row[5], "color2" = row[6], "style" = row[7])
	var/mob/living/human/head = row[1]
	if (istype(head) && head.ckey)
		F["head"] = head.ckey
		F["head_name"] = head.real_name
	return faith_clean(F, name)

/proc/faith_get(name)
	if (!istext(name) || name == "none")
		return null
	var/list/R = faith_registry()
	var/list/F = R[name]
	if (islist(F))
		return F
	return faith_legacy_record(name) // old rows still waiting for the world load to end

/proc/faith_style(name)
	var/list/F = faith_get(name)
	return F ? F["style"] : null

// Adds a faith. Returns its record, or null when the name is taken or bad.
/proc/faith_register(name, focus, style, symbol, color1, color2, mob/living/human/head = null)
	if (!istext(name) || !length(name) || length(name) > FAITH_NAME_MAX || name == "none")
		return null
	var/list/R
	if (faith_registry_saved())
		// Register only on a whole read of the shared file, never on a torn one.
		R = faith_registry_read(faith_registry_path())
		if (!R)
			return null
		faith_registry_cache = R
		faith_absorb_legacy()
	else
		R = faith_registry()
	if (faith_get(name))
		return null
	var/list/F = list("focus" = focus, "style" = style, "symbol" = symbol, "color1" = color1, "color2" = color2, "founded" = world.realtime)
	if (istype(head) && head.ckey)
		F["head"] = head.ckey
		F["head_name"] = head.real_name
	F = faith_clean(F, name)
	if (!F)
		return null
	R[name] = F
	faith_registry_save()
	return F

// The preset faiths of round maps with fantasy races; memory only there.
/proc/faith_register_presets()
	if (faith_get("Order of the Great Tree"))
		return
	faith_register("Order of the Great Tree", "Knowledge", "Shamans", "Tree", "#098518", "#9A9A9A") // gorillas
	faith_register("The Great Serpent", "Combat", "Shamans", "Skull", "#654321", "#014421") // lizards
	faith_register("Father in the Sky", "Production", "Priests", "Cross", "#FFD700", "#FFFFFF") // humans
	faith_register("Followers of Morgoth", "Combat", "Cultists", "Skull", "#000000", "#9A1313") // orcs
	faith_register("Followers of the Hive Mother", "Knowledge", "Monks", "Star", "#67A7CE", "#0C1EA7") // ants
	faith_register("Moon Worshippers", "Combat", "Priests", "Moon", "#848484", "#FFFFFF") // wolves
	faith_register("Cthulhu", "Production", "Cultists", "Sun", "#ADFF2F", "#000000") // crustaceans

// The faith's look once it can be read. A restored object asks before the
// world load has finished, so wait for that load instead of reading too early.
/proc/faith_look(name)
	if (!istext(name) || name == "none")
		return null
	var/until = world.time + 18000
	while (persistence_active_operation && world.time < until)
		sleep(50)
	return faith_get(name)

// Living members of a faith in this world now.
/proc/faith_members_here(name)
	. = 0
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat != DEAD && H.religion == name)
			.++

#undef FAITH_NAME_MAX
#undef FAITH_REGISTRY_FILE
