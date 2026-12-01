// National flags (continent spawning plan, nations). A nation's head faction
// (or, under a personal government, its ruler) chooses a flag: one of the
// banner charges in one heraldic tincture on a field of another, kept by the
// group coordinator with the nation (tools/transfer_storage/nations.py, op
// "flag"). Any citizen may then turn a standing banner of their own faction
// into the national flag. The flag is plain banner vars, so it saves like a
// house banner and never reads the registry again.
// Nothing here sleeps except the player's own dialogs.

// The nation's flag as list(shape, field colour, charge colour), or null.
/// Returns the flag of nation nid, or null.
/proc/nation_flag_of(nid)
	var/list/N = nid ? nation_registry[nid] : null
	if (!islist(N) || !islist(N["flag"]))
		return null
	var/list/F = N["flag"]
	if (F.len != 3)
		return null
	var/list/arms = list(F[1], F[2], F[3])
	return house_arms_valid(arms) ? arms : null

/// Returns the text describing the flag of nation nid, or null.
/proc/nation_flag_blazon(nid)
	var/list/F = nation_flag_of(nid)
	return F ? house_arms_blazon(list(F[1], F[2], F[3])) : null

// The head faction's leader, or a nation's ruler, chooses the flag.
/// Returns TRUE when this human may choose the flag of nation nid for faction.
/mob/living/human/proc/nation_flag_may_choose(faction, id, nid)
	if (!nid || !nation_home_faction(faction))
		return FALSE
	if (nation_rules(nid))
		return TRUE
	return map.is_faction_leader(src, faction) && nation_registry[nid]["head"] == id

/// Lets this human choose a new flag for nation nid.
/mob/living/human/proc/nation_flag_menu(faction, id, nid)
	var/current = nation_flag_blazon(nid)
	if (WWinput(src, current ? "The flag of [nation_registry[nid]["name"]] is [current]. Choose a new one?" : "[nation_registry[nid]["name"]] has no flag yet. Choose one?", "National Flag", "No", list("Yes", "No")) != "Yes")
		return
	var/shape = WWinput(src, "Which charge does the flag bear?", "National Flag", "Cancel", faction_symbol_shapes + "Cancel")
	if (!(shape in faction_symbol_shapes))
		return
	var/list/tinctures = house_arms_tinctures()
	var/field = WWinput(src, "Which tincture is the field?", "National Flag", "Cancel", tinctures + "Cancel")
	if (!(field in tinctures))
		return
	var/list/charges = tinctures.Copy()
	charges -= field
	var/charge = WWinput(src, "Which tincture is the [shape]?", "National Flag", "Cancel", charges + "Cancel")
	if (!(charge in charges))
		return
	// The dialogs block; the faction and the right to choose must still hold.
	if (stat || civilization != faction || nation_of_id(id) != nid || !nation_flag_may_choose(faction, id, nid))
		return
	nation_ask(list("op" = "flag", "faction" = id, "shape" = shape, "field" = tinctures[field], "charge" = tinctures[charge]), faction)

// A citizen turns a banner of their own faction beside them into the flag.
/// Lets this human raise the flag of nation nid.
/mob/living/human/proc/nation_raise_flag(faction, nid)
	var/list/F = nation_flag_of(nid)
	if (!F)
		to_chat(src, SPAN_WARNING("[nation_registry[nid]["name"]] has no flag yet. The leaders of its head faction choose one."))
		return
	var/obj/structure/banner/faction/old = null
	for (var/obj/structure/banner/faction/B in range(1, src))
		if (B.faction == faction && !B.house_arms && !B.banner_mount_dir && !istype(B, /obj/structure/banner/faction/team))
			old = B
			break
	if (!old)
		to_chat(src, SPAN_WARNING("Stand beside a free-standing banner of [faction] to raise the national flag on it."))
		return
	if (!do_after(src, 50, old) || QDELETED(old) || old.faction != faction || civilization != faction || nation_of_id(nation_faction_id(faction)) != nid)
		return
	F = nation_flag_of(nid)
	if (!F)
		return
	var/obj/structure/banner/faction/flag = new old.type(old.loc)
	flag.dir = old.dir
	flag.anchored = old.anchored
	flag.pixel_x = old.pixel_x
	flag.pixel_y = old.pixel_y
	flag.faction = nation_registry[nid]["name"]
	flag.house_arms = TRUE
	flag.nation_flag = TRUE
	flag.symbol = F[1]
	flag.color2 = F[2]
	flag.color1 = F[3]
	qdel(old)
	visible_message(SPAN_NOTICE("[src] raises the flag of [flag.faction] in place of the [faction] banner."))
	log_game("[key_name(src)] raised the national flag of [flag.faction] at [flag.x],[flag.y],[flag.z].")
