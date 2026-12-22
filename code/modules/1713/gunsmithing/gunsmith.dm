/obj/structure/gunbench
	name = "gunsmithing bench"
	desc = "A large wooden workbench. The gunsmith's main work tool. It has 0 steel and 0 wood on it."
	icon = 'icons/obj/structures.dmi'
	icon_state = "gunbench1"
	density = TRUE
	anchored = TRUE
	var/wood_amt = 0
	var/steel_amt = 0
	var/spring_amt = 0 // metal springs laid on the bench for gun actions (gun_spring_count())
	var/using_wood = 0
	var/using_steel = 0
	not_movable = FALSE
	not_disassemblable = TRUE
	var/obj/item/weapon/gun/projectile/custom/current_gun = null // carried
	var/tmp/obj/item/weapon/gun/projectile/rechambering_gun = null
	var/tmp/obj/item/blueprint/gun/last_blueprint = null // the last one the bench drew (gun_design_code.dm)
	var/tmp/importing = FALSE // working through a design code: no window between steps

/obj/structure/gunbench/examine(mob/user)
	..()
	desc = "A large wooden workbench. The gunsmith's main work tool. It has [steel_amt] steel, [wood_amt] wood and [spring_amt] spring\s on it."

/obj/structure/gunbench/attackby(obj/item/P as obj, mob/living/human/user as mob)
	if (istype(P, /obj/item/stack/material/wood))
		to_chat(user, "You begin cutting the wood...")
		playsound(loc, 'sound/effects/woodfile.ogg', 100, TRUE)
		if (do_after(user,15*P.amount,src))
			to_chat(user, "<span class='notice'>You cut the wood.</span>")
			wood_amt += P.amount
			qdel(P)
		return

	else if (istype(P, /obj/item/stack/material/steel))
		to_chat(user, "You begin smithing the steel...")
		playsound(loc, 'sound/effects/clang.ogg', 100, TRUE)
		if (do_after(user,15*P.amount,src))
			to_chat(user, "<span class='notice'>You finish smithing the steel.</span>")
			steel_amt += P.amount
			qdel(P)
		return

	else if (istype(P, /obj/item/machine_part/spring))
		var/obj/item/machine_part/spring/SP = P
		if (!SP.part_is_metal())
			to_chat(user, "<span class='warning'>A gun's action needs a metal spring.</span>")
			return
		user.drop_from_inventory(SP)
		qdel(SP)
		spring_amt++
		to_chat(user, "<span class='notice'>You lay the spring on the bench. It now has [spring_amt] spring\s.</span>")
		return

	else if (istype(P, /obj/item/weapon/gun/projectile))
		if (!istype(P, /obj/item/weapon/gun/projectile/ancient) && !istype(P, /obj/item/weapon/gun/projectile/bow) && !istype(P, /obj/item/weapon/gun/projectile/capnball) && !istype(P, /obj/item/weapon/gun/projectile/flintlock))
			SET_WEAK(rechambering_gun, P)
			show_rechamber_ui(user)
			return
	else if (istype(P, /obj/item/blueprint/gun) && user.getStatCoeff("crafting") >= 1.5)
		assemble_from_blueprint(user,P)
		return
	else if (user.getStatCoeff("crafting") < 1.5)
		to_chat(user, "<span class='warning'>You are not skilled enough to do this.</span>")
		return
/obj/item/weapon/gun/projectile
	var/rechambered = FALSE



/obj/structure/gunbench/attack_hand(var/mob/user as mob)
	desc = "A large wooden workbench. The gunsmith's main work tool. It has [steel_amt] steel, [wood_amt] wood and [spring_amt] spring\s on it."
	show_gunsmith_ui(user)

// Effective gunsmithing tech band: 5 = cartridge basics (bolt-action,
// revolver, pump, small semi-auto), 6 = self-loading arms, 7 = full-auto.
// Below 5 the bench offers no parts (pre-cartridge eras). Driven by the
// user's faction research nodes; is_node_done() falls back to the era
// baseline for factionless users, so TDM maps keep the old ordinal_age
// behavior (cartridge_ammo era5 / selfloading era6 / automatic era7).
/// Returns the gunsmithing tech band (4 to 7) for human H based on the research they know.
/proc/gunsmith_tech_band(mob/living/human/H)
	if (!map)
		return 4
	var/faction = istype(H) ? H.civilization : null
	if (research_node_known(H, "automatic_weapons", faction))
		return 7
	if (research_node_known(H, "selfloading_firearms", faction))
		return 6
	if (research_node_known(H, "cartridge_ammo", faction))
		return 5
	return 4

/// Opens the gunsmith design interface for user if they are allowed to design.
/// Returns how many metal springs a gun with this receiver and feeding system takes: its mainspring, a recoil spring on self-loading actions, a trigger group spring on selective fire, and a follower spring in an internal or tubular magazine.
/proc/gun_spring_count(receiver_type, feeding_type)
	. = 1
	switch (receiver_type)
		if ("Semi-Auto (small)", "Semi-Auto (large)", "Open-Bolt (small)", "Open-Bolt (large)")
			. = 2
		if ("Dual Selective Fire", "Triple Selective Fire")
			. = 3
	if (feeding_type in list("Internal Magazine", "Internal Magazine (Removable)", "Tubular"))
		.++

/obj/structure/gunbench/proc/show_gunsmith_ui(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || importing)
		return
	if (!can_design(H))
		return
	ui_interact(H)

// The skill the bench asks before a new gun is designed, by hand or
// from a design code.
/// Returns TRUE when H has the crafting skill needed to design a new gun.
/obj/structure/gunbench/proc/can_design(mob/living/human/H)
	if (H.getStatCoeff("crafting") < 2.5 && map.civilizations)
		to_chat(H, "You don't have the skills to design a new gun! Use an existing blueprint.")
		return FALSE
	return TRUE

// What the design asks for next: 1 to 4 are the part steps, then "caliber",
// "appearance", "look" and "name". null when no gun is being designed.
/// Returns the current design stage number of the gun on the bench, or null with no gun.
/obj/structure/gunbench/proc/design_stage()
	if (!current_gun)
		return null
	if (current_gun.step < 4)
		return max(current_gun.step, 0) + 1
	if (current_gun.caliber == "caliber")
		return "caliber"
	if (!current_gun.finished_appearance_locked && !current_gun.override_icon)
		return "appearance"
	if (!current_gun.finished_appearance_locked && !current_gun.override_sprite)
		return "look"
	return "name"

// The choices a stage offers at this tech band, as choice = label shown.
/// Returns the list of part choices offered at the given design stage for the technology band.
/obj/structure/gunbench/proc/design_options(stage, band)
	. = list()
	switch (stage)
		if (1)
			if (band >= 5)
				. = list("Rifle Wooden Stock" = "Rifle Wooden Stock (7 wood)", "Carbine Wooden Stock" = "Carbine Wooden Stock (5 wood)", "Pistol Grip" = "Pistol Grip (3 steel)")
			if (band >= 6)
				.["Steel Stock"] = "Steel Stock (5 steel)"
			if (band >= 7)
				.["Folding Stock"] = "Folding Stock (7 steel)"
		if (2)
			var/list/receivers = list()
			if (band == 5)
				receivers = list("Bolt-Action","Revolver","Semi-Auto (small)","Pump-Action")
			else if (band == 6)
				receivers = list("Bolt-Action","Revolver","Semi-Auto (small)","Semi-Auto (large)","Open-Bolt (small)","Open-Bolt (large)","Pump-Action")
			else if (band >= 7)
				receivers = list("Bolt-Action","Revolver","Semi-Auto (small)","Semi-Auto (large)","Open-Bolt (small)","Open-Bolt (large)","Pump-Action","Dual Selective Fire","Triple Selective Fire")
			for (var/r in receivers)
				.[r] = r
		if (3)
			var/receiver_type = current_gun.receiver_type
			var/list/feeding_opts = list()
			if (band == 5)
				feeding_opts = list("Internal Magazine","Tubular")
			else if (band >= 6)
				feeding_opts = list("Internal Magazine", "Tubular", "External Magazine","Large External Magazine","Open (Belt-Fed)")
			if (receiver_type == "Pump-Action")
				feeding_opts = list("Tubular")
			if (receiver_type == "Revolver")
				feeding_opts = list("Revolving")
			if (receiver_type == "Semi-Auto (small)")
				feeding_opts = list("Internal Magazine (Removable)")
			if (receiver_type == "Open-Bolt (large)" && band >= 6)
				feeding_opts = list("Internal Magazine", "External Magazine","Large External Magazine","Open (Belt-Fed)")
			if ((receiver_type == "Bolt-Action" || receiver_type == "Semi-Auto (large)") && band >= 6)
				feeding_opts = list("Internal Magazine", "Tubular", "External Magazine","Large External Magazine")
			for (var/f in feeding_opts)
				.[f] = f
		if (4)
			if (current_gun.feeding_type == "Internal Magazine (Removable)")
				. = list("Pistol Barrel" = "Pistol Barrel (4 steel)")
			else if (current_gun.feeding_type == "Open (Belt-Fed)")
				. = list("Air-Cooled Barrel" = "Air-Cooled Barrel (10 steel)")
			else if (band == 5)
				. = list("Pistol Barrel" = "Pistol Barrel (4 steel)", "Rifle Barrel" = "Rifle Barrel (3 steel)", "Long Rifle Barrel" = "Long Rifle Barrel (8 steel)")
			else if (band >= 6)
				. = list("Pistol Barrel" = "Pistol Barrel (4 steel)", "Carbine Barrel" = "Carbine Barrel (5 steel)", "Rifle Barrel" = "Rifle Barrel (3 steel)", "Long Rifle Barrel" = "Long Rifle Barrel (8 steel)", "Air-Cooled Barrel" = "Air-Cooled Barrel (10 steel)")
		if ("caliber")
			for (var/c in custom_gun_calibers(current_gun.receiver_type, current_gun.feeding_type))
				.[c] = c
		if ("appearance")
			. = list("Keep" = "Keep Default Look", "Change" = "Change Look")
		if ("look")
			var/list/look_opts = list()
			switch (current_gun.receiver_type)
				if ("Pump-Action")
					look_opts = list("shotgun", "remington870", "remington11", "winchester1873", "winchester1876_musketcarbine", "winchester1894_carbine", "winchester1895_repeater", "winchester1895_russian", "marlin1888_carbine", "spencer_repeater")
				if ("Bolt-Action")
					if (band >= 6)
						look_opts = list("gewehr71", "gewehr98", "kar98k", "lebel", "mosin", "mosin30", "murata", "enfield", "p14enfield", "carcano", "springfieldww2", "arisaka30", "arisaka35", "arisaka38", "arisaka99", "berdan_no1", "berdan_no2", "berdan_no2_dragoonrifle", "berdan_no2_cossackrifle", "berdan_no2_carbine", "krnka1867_infantryrifle", "krnka1867_strelkovayarifle", "krnka1867_dragooncarbine")
					else
						look_opts = list("gewehr71", "gewehr98", "lebel", "mosin", "murata", "enfield", "p14enfield", "carcano", "arisaka30", "arisaka35", "berdan_no1", "berdan_no2", "berdan_no2_dragoonrifle", "berdan_no2_cossackrifle", "berdan_no2_carbine", "krnka1867_infantryrifle", "krnka1867_strelkovayarifle", "krnka1867_dragooncarbine")
				if ("Semi-Auto (large)")
					look_opts = list("svt", "g41", "g43", "m1garand", "m14", "sks")
				if ("Open-Bolt (small)")
					look_opts = list("pps", "ppsh", "mp40", "greasegun", "tommygun", "thompson", "avtomat", "victor", "p90")
				if ("Open-Bolt (large)")
					look_opts = list("madsen", "mg34", "type99lmg", "bar", "dp", "pkmp", "negev", "m60")
				if ("Revolver")
					look_opts = list("revolver", "t26revolver", "nagant", "panther", "detective", "detective_leopard", "detective_gold", "goldrevolver", "mateba", "peacemaker", "colt1877", "dragoon", "coltnewpolice", "enfield02", "smithwesson32", "graysonfito", "magnum58", "webley4", "m1892", "lemat_44", "lemat_36", "lemat_42", "lemat_42_cavalryman", "coltsaa_cavalry", "coltfrontier", "coltnewline", "colt_opentop72", "colt_sidehammer1855", "grayson_no1", "sixgun", "bigrevolver")
				if ("Semi-Auto (small)")
					look_opts = list("p220", "nambu", "mauser", "luger", "borchardt", "colt", "m9beretta", "tanm9", "black1911","tt30","makarov", "waltherp38", "jericho941", "glock17", "coltpockethammerles", "tarusg3", "mp443", "chinese_ms14", "chinese_plastic", "pl14", "sig250")
				if ("Dual Selective Fire")
					look_opts = list("stg", "g3", "ar12", "ak47", "ak74", "aks74", "akms", "ak74m", "vz58", "whitevz58", "blackvz58", "chinese_assault_rifle", "c7")
				if ("Triple Selective Fire")
					look_opts = list("m16","m16a2","m16a4","m4", "m4mws", "hk417", "scarl", "scarh", "ar15", "mk18", "mk18tan", "sigsauer")
			for (var/l in look_opts)
				.[l] = l

// Calibers a bench-made gun of this receiver and feed can take on this map.
/// Returns the list of caliber labels available for a custom gun with this receiver and feeding type on the current map.
/proc/custom_gun_calibers(receiver_type, feeding_type)
	. = list()
	if (map.ID == MAP_NOMADS_KARAFUTO)
		switch (receiver_type)
			if ("Pump-Action")
				. = list("shotgun")
			if ("Bolt-Action","Semi-Auto (large)")
				. = list("7.7x58mm arisaka","6.5x50mm arisaka","7.62x54mmR","8x53mm murata")
			if ("Open-Bolt (small)","Revolver","Semi-Auto (small)")
				. = list("9x19 Parabellum","9x18 Makarov","8x22mmB nambu","9x22mm nambu","7.62x38mmR",".45 Colt")
			if ("Open-Bolt (large)")
				. = list("7.7x58mm arisaka","6.5x50mm arisaka","7.62x54mmR")
			if ("Dual Selective Fire", "Triple Selective Fire")
				. = list("7.7x58mm arisaka","6.5x50mm arisaka","7.62x54mmR")
		if (feeding_type == "Internal Magazine (Removable)")
			. = list("9x19 Parabellum","9x18 Makarov","8x22mmB nambu","9x22mm nambu","7.62x38mmR",".45 Colt")
	else
		switch (receiver_type)
			if ("Pump-Action")
				. = list("shotgun")
			if ("Bolt-Action","Semi-Auto (large)")
				. = list("7.92x57mm Mauser","6.5x50mm small rifle","7.62x39mm intermediate rifle","5.56x45mm intermediate rifle")
			if ("Open-Bolt (small)","Revolver","Semi-Auto (small)")
				. = list("9x19 Parabellum","9x18 Makarov",".45 Colt")
			if ("Open-Bolt (large)")
				. = list("7.62x39mm intermediate rifle","5.56x45mm intermediate rifle")
			if ("Dual Selective Fire", "Triple Selective Fire")
				. = list("7.62x39mm intermediate rifle","5.56x45mm intermediate rifle")
		if (feeding_type == "Internal Magazine (Removable)")
			. = list("9x19 Parabellum","9x18 Makarov",".45 Colt")

// A caliber's name on the bench -> list(caliber id, casing path), or null.
/// Returns the caliber id and casing type for a caliber label, used by custom guns.
/proc/custom_gun_caliber(label)
	switch (label)
		if ("shotgun")
			return list("12gauge", /obj/item/ammo_casing/shotgun)
		if ("7.92x57mm Mauser")
			return list("a792x57", /obj/item/ammo_casing/a792x57)
		if ("6.5x50mm small rifle", "6.5x50mm arisaka")
			return list("a65x50", /obj/item/ammo_casing/a65x50)
		if (".45 Colt")
			return list("a45", /obj/item/ammo_casing/a45)
		if ("9x19 Parabellum")
			return list("a9x19", /obj/item/ammo_casing/a9x19)
		if ("9x18 Makarov")
			return list("a9x18", /obj/item/ammo_casing/a9x18)
		if ("7.62x39mm intermediate rifle")
			return list("a762x39", /obj/item/ammo_casing/a762x39)
		if ("5.56x45mm intermediate rifle")
			return list("a556x45", /obj/item/ammo_casing/a556x45)
		if ("7.7x58mm arisaka")
			return list("a77x58", /obj/item/ammo_casing/a77x58)
		if ("7.62x54mmR")
			return list("a762x54", /obj/item/ammo_casing/a762x54)
		if ("8x53mm murata")
			return list("a8x53", /obj/item/ammo_casing/a8x53)
		if ("8x22mmB nambu")
			return list("c8mmnambu", /obj/item/ammo_casing/c8mmnambu)
		if ("9x22mm nambu")
			return list("c9mm_jap_revolver", /obj/item/ammo_casing/c9mm_jap_revolver)
		if ("7.62x38mmR")
			return list("a762x38", /obj/item/ammo_casing/a762x38)
	return null

/obj/structure/gunbench/ui_actions(ui_key)
	if (ui_key == "rechamber")
		return list("do_rechamber", "cancel_rechamber")
	return list("start", "cancel", "step1", "step2", "step3", "step4", "caliber", "appearance", "name", "import_code")

/obj/structure/gunbench/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (ui_key == "rechamber")
		var/obj/item/weapon/gun/projectile/P = rechambering_gun
		if (!P)
			GLOB.nanomanager.close_user_uis(user, src, ui_key)
			return
		var/list/calibers = list()
		for (var/c in rechamber_options(P))
			calibers += list(panel_button(c, "do_rechamber", c))
		open_panel(user, "Rechamber: [P.name]", 400, 400, list(
			panel_section("Caliber", notes = list("Which caliber do you want to convert this gun into? Be aware that this will permanently reduce accuracy by around 10%!"),
				buttons = calibers, empty = "No caliber is available for this gun."),
			panel_section(null, buttons = list(panel_button("Cancel", "cancel_rechamber")))), ui_key = ui_key, ui = ui, force_open = force_open)
		return

	var/list/sections = list(panel_section("Resources", rows = list(panel_row("Steel", steel_amt), panel_row("Wood", wood_amt), panel_row("Springs", spring_amt))))
	if (!current_gun)
		sections += list(panel_section("New gun", notes = list("Have a blueprint's design code? Paste it and the bench works it through the same steps. It needs the same parts, steel, wood and springs as designing by hand. Lay metal springs on the bench by using them on it."),
			buttons = list(panel_button("Start New Gun", "start"), panel_button("Import a design code", "import_code"))))
	else
		var/list/parts = list()
		var/list/chosen = list("Stock" = current_gun.stock_type, "Receiver" = current_gun.receiver_type, "Feeding System" = current_gun.feeding_type, "Barrel" = current_gun.barrel_type, "Caliber" = current_gun.caliber)
		for (var/part in chosen)
			var/unset = (chosen[part] == "none" || chosen[part] == "caliber")
			parts += list(panel_row(part, unset ? "Not set" : chosen[part], unset ? "warn" : null))
		sections += list(panel_section("Current project: [current_gun.name]", rows = parts))

		var/stage = design_stage()
		var/list/titles = list("Step 1: Choose Stock", "Step 2: Choose Receiver", "Step 3: Choose Feeding System", "Step 4: Choose Barrel")
		if (stage == "name")
			sections += list(panel_section("Name Your Gun", notes = list("Its action takes [gun_spring_count(current_gun.receiver_type, current_gun.feeding_type)] metal spring\s from the bench."), forms = list(
				panel_form("Name", "name", 1, list(panel_field("value", "Max 15 chars", "", "text")), "Finish"))))
		else
			var/list/options = design_options(stage, gunsmith_tech_band(user))
			var/list/choices = list()
			for (var/option in options)
				choices += list(panel_button(options[option], isnum(stage) ? "step[stage]" : (stage == "look" ? "appearance" : stage), option))
			var/title = isnum(stage) ? titles[stage] : (stage == "caliber" ? "Step 5: Choose Caliber" : (stage == "look" ? "Choose Look" : "Appearance"))
			sections += list(panel_section(title, notes = stage == "appearance" ? list("Do you want to give this gun a different appearance?") : null,
				buttons = choices, empty = "Your people cannot make these parts yet."))
		sections += list(panel_section(null, buttons = list(panel_button("Cancel", "cancel"))))
	open_panel(user, "Gunsmithing Bench", 500, 600, sections, ui_key = ui_key, ui = ui, force_open = force_open)

// A press in either window, turned into the request the bench has always handled.
/obj/structure/gunbench/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat || !within_reach(src, H, 2))
		return TRUE
	var/value = "[params["value"]]"
	var/list/href_list
	switch (action)
		if ("step1", "step2", "step3", "step4")
			href_list = list("step" = copytext(action, 5), "choice" = value)
		if ("caliber", "do_rechamber")
			href_list = list("action" = action, "cal" = value)
		if ("appearance")
			href_list = list("action" = action, "look" = value)
		if ("name")
			href_list = list("action" = action, "name" = value)
		else
			href_list = list("action" = action)
	bench_action(H, href_list)
	return TRUE

/// Opens the rechambering interface for user when a gun is loaded for rechambering.
/obj/structure/gunbench/proc/show_rechamber_ui(mob/user)
	if (!rechambering_gun)
		return
	ui_interact(user, "rechamber")

// Calibers the bench can convert this gun into.
/// Returns the caliber choices a gun P can be rechambered to.
/obj/structure/gunbench/proc/rechamber_options(obj/item/weapon/gun/projectile/P)
	var/list/caliber_options = list()
	if (istype(P, /obj/item/weapon/gun/projectile/custom))
		var/obj/item/weapon/gun/projectile/custom/PC = P
		caliber_options = custom_gun_calibers(PC.receiver_type, PC.feeding_type)
	else
		if (map.ID == MAP_NOMADS_KARAFUTO)
			if (istype(P, /obj/item/weapon/gun/projectile/automatic))
				caliber_options = list("7.7x58mm arisaka","6.5x50mm arisaka","7.62x54mmR")
			else if (istype(P, /obj/item/weapon/gun/projectile/boltaction))
				caliber_options = list("7.7x58mm arisaka","6.5x50mm arisaka","7.62x54mmR","8x53mm murata")
			else if (istype(P, /obj/item/weapon/gun/projectile/leveraction))
				caliber_options = list("6.5x50mm arisaka","7.62x54mmR")
			else if (istype(P, /obj/item/weapon/gun/projectile/pistol) || istype(P, /obj/item/weapon/gun/projectile/revolver) || istype(P, /obj/item/weapon/gun/projectile/revolving))
				caliber_options = list("9x19 Parabellum","9x18 Makarov","8x22mmB nambu","9x22mm nambu","7.62x38mmR",".45 Colt")
			else if (istype(P, /obj/item/weapon/gun/projectile/semiautomatic))
				caliber_options = list("7.7x58mm arisaka","6.5x50mm arisaka","7.62x54mmR")
			else if (istype(P, /obj/item/weapon/gun/projectile/special) || istype(P, /obj/item/weapon/gun/projectile/submachinegun))
				caliber_options = list("9x19 Parabellum","9x18 Makarov","8x22mmB nambu","9x22mm nambu","7.62x38mmR",".45 Colt")
		else
			if (istype(P, /obj/item/weapon/gun/projectile/automatic))
				caliber_options = list("7.62x39mm intermediate rifle","5.56x45mm intermediate rifle")
			else if (istype(P, /obj/item/weapon/gun/projectile/boltaction))
				caliber_options = list("7.92x57mm Mauser","6.5x50mm small rifle","7.62x39mm intermediate rifle","5.56x45mm intermediate rifle")
			else if (istype(P, /obj/item/weapon/gun/projectile/leveraction))
				caliber_options = list("6.5x50mm small rifle","5.56x45mm intermediate rifle")
			else if (istype(P, /obj/item/weapon/gun/projectile/pistol) || istype(P, /obj/item/weapon/gun/projectile/revolver) || istype(P, /obj/item/weapon/gun/projectile/revolving))
				caliber_options = list("9x19 Parabellum","9x18 Makarov",".45 Colt")
			else if (istype(P, /obj/item/weapon/gun/projectile/semiautomatic))
				caliber_options = list("7.92x57mm Mauser","6.5x50mm small rifle","7.62x39mm intermediate rifle","5.56x45mm intermediate rifle")
			else if (istype(P, /obj/item/weapon/gun/projectile/special) || istype(P, /obj/item/weapon/gun/projectile/submachinegun))
				caliber_options = list("7.62x39mm intermediate rifle","5.56x45mm intermediate rifle")
	return caliber_options

/// Converts gun P to the chosen caliber after a timed action by H.
/obj/structure/gunbench/proc/do_rechamber(var/obj/item/weapon/gun/projectile/P, var/choice, var/mob/living/human/H)
	to_chat(H, "You start converting \the [P] into [choice]...")
	playsound(loc, 'sound/effects/gunbench.ogg', 100, TRUE)
	if (do_after(H, trade_time(H, 100, "gunsmith"), src))
		var/list/cal = custom_gun_caliber(choice)
		if (cal)
			P.caliber = cal[1]
			P.ammo_type = cal[2]
		to_chat(H, "You successfully convert \the [P].")
		if (!findtext(P.name,"(rechambered)"))
			P.name = "[P.name] (rechambered)"
		if (!findtext(P.desc,". Rechambered into"))
			P.desc = "[P.desc]. Rechambered into [choice]."
		else
			var/list/split_desc = splittext(P.desc, ". Rechambered into")
			P.desc = "[split_desc[1]]. Rechambered into [choice]."
	SET_WEAK(rechambering_gun, null)

/// Handles a bench interface action sent by H in href_list, such as starting, choosing parts or rechambering.
/obj/structure/gunbench/proc/bench_action(mob/living/human/H, list/href_list)
	var/band = gunsmith_tech_band(H)

	// Rechambering flow
	if (href_list["action"] == "do_rechamber")
		if (!rechambering_gun)
			to_chat(H, "No gun selected for rechambering.")
			return
		var/choice = href_list["cal"]
		if (!choice || !(choice in rechamber_options(rechambering_gun)))
			return
		GLOB.nanomanager.close_user_uis(H, src, "rechamber")
		spawn (0)
			do_rechamber(rechambering_gun, choice, H)
		return

	if (href_list["action"] == "cancel_rechamber")
		SET_WEAK(rechambering_gun, null)
		GLOB.nanomanager.close_user_uis(H, src, "rechamber")
		return

	// Gun creation flow
	if (href_list["action"] == "cancel")
		if (current_gun)
			qdel(current_gun)
			current_gun = null
		using_wood = 0
		using_steel = 0
		GLOB.nanomanager.close_user_uis(H, src, "main")
		to_chat(H, "Canceled gun crafting.")
		return

	// A pasted blueprint code, worked through the steps below (gun_design_code.dm).
	if (href_list["action"] == "import_code")
		import_design(H)
		return

	if (href_list["action"] == "start")
		if (current_gun)
			to_chat(H, "You already have a gun in progress!")
			return
		current_gun = new /obj/item/weapon/gun/projectile/custom(src)
		show_gunsmith_ui(H)
		return

	// Step handling
	if (href_list["step"])
		var/step = text2num(href_list["step"])
		var/choice = href_list["choice"]
		if (!choice)
			return
		// A stale window can still send later steps after the gun was cancelled.
		if (step > 1 && !current_gun)
			to_chat(H, "Start a new gun first.")
			return
		// Only the step the design is on, and only a choice it offers.
		if (current_gun && design_stage() != step)
			return
		if (current_gun && !(choice in design_options(step, band)))
			return

		// Step 1: Stock
		if (step == 1)
			if (!current_gun)
				current_gun = new /obj/item/weapon/gun/projectile/custom(src)
			switch (choice)
				if ("Rifle Wooden Stock")
					using_wood = 7
				if ("Carbine Wooden Stock")
					using_wood = 5
				if ("Pistol Grip")
					using_steel = 3
				if ("Steel Stock")
					using_steel = 5
				if ("Folding Stock")
					using_steel = 7
				else
					return
			if (using_wood > wood_amt || using_steel > steel_amt)
				to_chat(H, "Not enough resources!")
				qdel(current_gun)
				current_gun = null
				using_wood = 0
				using_steel = 0
				return
			current_gun.stock_type = choice
			current_gun.step = 1

		// Step 2: Receiver
		else if (step == 2)
			switch (choice)
				if ("Bolt-Action")
					using_steel += 5
				if ("Pump-Action")
					using_steel += 5
				if ("Revolver")
					using_steel += 4
				if ("Semi-Auto (small)")
					using_steel += 6
				if ("Semi-Auto (large)")
					using_steel += 8
				if ("Open-Bolt (small)")
					using_steel += 8
				if ("Open-Bolt (large)")
					using_steel += 11
				if ("Dual Selective Fire")
					using_steel += 13
				if ("Triple Selective Fire")
					using_steel += 14
				else
					return
			if (using_wood > wood_amt || using_steel > steel_amt)
				to_chat(H, "Not enough resources!")
				qdel(current_gun)
				current_gun = null
				using_wood = 0
				using_steel = 0
				return
			current_gun.receiver_type = choice
			current_gun.step = 2

		// Step 3: Feeding
		else if (step == 3)
			switch (choice)
				if ("Internal Magazine")
					using_steel += 4
				if ("Internal Magazine (Removable)")
					using_steel += 6
				if ("Tubular")
					using_steel += 5
				if ("Revolving")
					using_steel += 3
				if ("External Magazine")
					using_steel += 8
				if ("Large External Magazine")
					using_steel += 10
				if ("Open (Belt-Fed)")
					using_steel += 6
				else
					return
			if (using_wood > wood_amt || using_steel > steel_amt)
				to_chat(H, "Not enough resources!")
				qdel(current_gun)
				current_gun = null
				using_wood = 0
				using_steel = 0
				return
			current_gun.feeding_type = choice
			current_gun.step = 3

		// Step 4: Barrel
		else if (step == 4)
			switch (choice)
				if ("Pistol Barrel")
					using_steel += 4
				if ("Carbine Barrel")
					using_steel += 5
				if ("Rifle Barrel")
					using_steel += 3
				if ("Long Rifle Barrel")
					using_steel += 8
				if ("Air-Cooled Barrel")
					using_steel += 10
				else
					return
			if (using_wood > wood_amt || using_steel > steel_amt)
				to_chat(H, "Not enough resources!")
				qdel(current_gun)
				current_gun = null
				using_wood = 0
				using_steel = 0
				return
			current_gun.barrel_type = choice
			current_gun.step = 4

		show_gunsmith_ui(H)
		return

	// Caliber choice
	if (href_list["action"] == "caliber")
		var/choice_caliber = href_list["cal"]
		if (!choice_caliber || design_stage() != "caliber" || !(choice_caliber in design_options("caliber", band)))
			return
		var/list/cal = custom_gun_caliber(choice_caliber)
		if (!cal)
			return
		current_gun.caliber = cal[1]
		current_gun.ammo_type = cal[2]
		show_gunsmith_ui(H)
		return

	// Appearance choice
	if (href_list["action"] == "appearance")
		if (!current_gun)
			return
		var/look = href_list["look"]
		var/stage = design_stage()
		if (!look || (stage != "appearance" && stage != "look") || !(look in design_options(stage, band)))
			return
		if (look == "Keep")
			current_gun.finished_appearance_locked = TRUE
		else if (look == "Change")
			switch (current_gun.receiver_type)
				if ("Pump-Action")
					current_gun.override_icon = 'icons/obj/guns/rifles.dmi'
				if ("Bolt-Action")
					current_gun.override_icon = 'icons/obj/guns/rifles.dmi'
				if ("Semi-Auto (large)")
					current_gun.override_icon = 'icons/obj/guns/rifles.dmi'
				if ("Open-Bolt (small)")
					current_gun.override_icon = 'icons/obj/guns/automatic.dmi'
				if ("Open-Bolt (large)")
					current_gun.override_icon = 'icons/obj/guns/mgs.dmi'
				if ("Revolver")
					current_gun.override_icon = 'icons/obj/guns/pistols.dmi'
				if ("Semi-Auto (small)")
					current_gun.override_icon = 'icons/obj/guns/pistols.dmi'
				if ("Dual Selective Fire")
					current_gun.override_icon = 'icons/obj/guns/assault_rifles.dmi'
				if ("Triple Selective Fire")
					current_gun.override_icon = 'icons/obj/guns/assault_rifles.dmi'
		else
			switch (current_gun.receiver_type)
				if ("Pump-Action")
					current_gun.override_icon = 'icons/obj/guns/rifles.dmi'
				if ("Bolt-Action")
					current_gun.override_icon = 'icons/obj/guns/rifles.dmi'
				if ("Semi-Auto (large)")
					current_gun.override_icon = 'icons/obj/guns/rifles.dmi'
				if ("Open-Bolt (small)")
					current_gun.override_icon = 'icons/obj/guns/automatic.dmi'
				if ("Open-Bolt (large)")
					current_gun.override_icon = 'icons/obj/guns/mgs.dmi'
				if ("Revolver")
					current_gun.override_icon = 'icons/obj/guns/pistols.dmi'
				if ("Semi-Auto (small)")
					current_gun.override_icon = 'icons/obj/guns/pistols.dmi'
				if ("Dual Selective Fire")
					current_gun.override_icon = 'icons/obj/guns/assault_rifles.dmi'
				if ("Triple Selective Fire")
					current_gun.override_icon = 'icons/obj/guns/assault_rifles.dmi'
			current_gun.override_sprite = look
			current_gun.base_icon = look
			current_gun.finished_appearance_locked = TRUE
		show_gunsmith_ui(H)
		return

	// Name choice
	if (href_list["action"] == "name")
		if (design_stage() != "name")
			return
		var/named = href_list["name"]
		var/springs = gun_spring_count(current_gun.receiver_type, current_gun.feeding_type)
		if (springs > spring_amt)
			to_chat(H, "<span class='warning'>This gun's action needs more metal springs on the bench: [springs] in all, and it has [spring_amt]. Lay more springs on it and finish again.</span>")
			return
		if (named && named != "")
			named = sanitize(named, 15)
			current_gun.name = named
		else
			current_gun.name = "gun"

		// Create blueprint
		var/obj/item/blueprint/gun/newgunbp = new/obj/item/blueprint/gun(loc)
		newgunbp.name = "[current_gun.name] blueprint"
		newgunbp.caliber = current_gun.caliber
		newgunbp.ammo_type = current_gun.ammo_type
		newgunbp.custom_name = current_gun.name
		newgunbp.custom_name = replacetext(newgunbp.name, " blueprint", "")
		var/cal_display = ""
		switch (current_gun.caliber)
			if ("12gauge")
				cal_display = "12 gauge"
			if ("a792x57")
				cal_display = "7.92x57mm Mauser"
			if ("a65x50")
				cal_display = "6.5x50mm small rifle"
			if ("a45")
				cal_display = ".45 Colt"
			if ("a9x19")
				cal_display = "9x19 Parabellum"
			if ("a9x18")
				cal_display = "9x18 Makarov"
			if ("a762x39")
				cal_display = "7.62x39mm intermediate rifle"
			if ("a556x45")
				cal_display = "5.56x45mm intermediate rifle"
			if ("a77x58")
				cal_display = "7.7x58mm arisaka"
			if ("a762x54")
				cal_display = "7.62x54mmR"
			if ("a8x53")
				cal_display = "8x53mm murata"
			if ("c8mmnambu")
				cal_display = "8x22mmB nambu"
			if ("c9mm_jap_revolver")
				cal_display = "9x22mm nambu"
			if ("a762x38")
				cal_display = "7.62x38mmR"
		if (current_gun.caliber == "12gauge")
			newgunbp.desc = "A blueprint for a gun chambered in 12 gauge. The feed system is [lowertext(current_gun.feeding_type)]. It has a [lowertext(current_gun.stock_type)] and a [lowertext(current_gun.barrel_type)]."
		else
			newgunbp.desc = "A blueprint for a gun chambered in [cal_display]. The feed system is [lowertext(current_gun.feeding_type)]. It has a [lowertext(current_gun.stock_type)] and a [lowertext(current_gun.barrel_type)]."
		newgunbp.receiver_type = current_gun.receiver_type
		newgunbp.stock_type = current_gun.stock_type
		newgunbp.barrel_type = current_gun.barrel_type
		newgunbp.feeding_type = current_gun.feeding_type
		newgunbp.override_sprite = current_gun.override_sprite
		newgunbp.base_icon = current_gun.override_sprite
		newgunbp.override_icon = current_gun.override_icon
		newgunbp.cost_wood = using_wood
		newgunbp.cost_steel = using_steel
		SET_WEAK(last_blueprint, newgunbp)

		// Finish the gun
		if (current_gun)
			current_gun.finish()
			wood_amt -= using_wood
			steel_amt -= using_steel
			spring_amt -= springs
			using_wood = 0
			using_steel = 0
			var/obj/item/weapon/gun/projectile/custom/NEWGUN = current_gun
			NEWGUN.loc = get_turf(src)
			current_gun = null
			GLOB.nanomanager.close_user_uis(H, src, "main")
			to_chat(H, "You finish crafting the [NEWGUN.name]!")
			return
		return

	show_gunsmith_ui(H)
	return

/// Builds a gun from the blueprint bpsource using the materials on the bench, if there are enough.
/obj/structure/gunbench/proc/assemble_from_blueprint(var/mob/living/user = null, var/obj/item/blueprint/gun/bpsource = null)
	if (!bpsource)
		return
	if (wood_amt < bpsource.cost_wood)
		if (user)
			to_chat(user, "Not enough wood!")
		return
	if (steel_amt < bpsource.cost_steel)
		if (user)
			to_chat(user, "Not enough steel!")
		return
	var/springs = gun_spring_count(bpsource.receiver_type, bpsource.feeding_type)
	if (spring_amt < springs)
		if (user)
			to_chat(user, "Not enough springs! This gun needs [springs] metal spring\s on the bench.")
		return

	using_wood = bpsource.cost_wood
	using_steel = bpsource.cost_steel
	to_chat(user, "You begin crafting the [bpsource.custom_name]...")
	playsound(loc, 'sound/effects/gunbench.ogg', 100, TRUE)
	if (do_after(user,trade_time(user, 200, "gunsmith"),src))
		if (!bpsource)
			return
		if (wood_amt < bpsource.cost_wood)
			if (user)
				to_chat(user, "Not enough wood!")
			return
		if (steel_amt < bpsource.cost_steel)
			if (user)
				to_chat(user, "Not enough steel!")
			return
		if (spring_amt < springs)
			if (user)
				to_chat(user, "Not enough springs!")
			return
		wood_amt -= using_wood
		steel_amt -= using_steel
		spring_amt -= springs
		using_wood = 0
		using_steel = 0
		var/obj/item/weapon/gun/projectile/custom/NEWGUN = new/obj/item/weapon/gun/projectile/custom(src.loc)
		NEWGUN.name = bpsource.custom_name
		NEWGUN.caliber = bpsource.caliber
		NEWGUN.ammo_type = bpsource.ammo_type
		NEWGUN.receiver_type = bpsource.receiver_type
		NEWGUN.stock_type = bpsource.stock_type
		NEWGUN.barrel_type = bpsource.barrel_type
		NEWGUN.feeding_type = bpsource.feeding_type
		NEWGUN.base_icon = bpsource.base_icon
		NEWGUN.override_sprite = bpsource.override_sprite
		NEWGUN.override_icon = bpsource.override_icon
		NEWGUN.step = 4
		NEWGUN.finish()

		if (user)
			to_chat(user, "You assemble a new [NEWGUN.name].")
		return

/obj/item/weapon/gun/projectile/custom
	name = "unfinished gun"
	desc = "an unfinished gun"
	icon = 'icons/obj/gunsmithing.dmi'
	icon_state = "none"

	var/stock_type = "none"
	var/image/stock_img = null

	var/receiver_type = "none"
	var/image/receiver_img = null

	var/feeding_type = "none"
	var/image/feeding_img = null
	var/barrel_type = "none"
	var/image/barrel_img = null

	var/override_sprite = null
	var/override_icon = 'icons/obj/guns/gun.dmi'

	gun_safety = TRUE
	caliber = "caliber"
	ammo_type = /obj/item/ammo_casing
	magazine_type = /obj/item/ammo_magazine/emptypouch
	good_mags = list()

	//bolt action
	var/step = 0
	var/bolt_open = FALSE
	var/check_bolt = FALSE //Keeps the bolt from being interfered with
	var/check_bolt_lock = FALSE //For locking the bolt. Didn't put this in with check_bolt to avoid issues
	var/bolt_safety = FALSE //If true, locks the bolt when gun is empty
	var/jammed_until = -1
	var/jamcheck = 0
	var/last_fire = -1

	//revolver
	var/chamber_offset = FALSE //how many empty chambers in the cylinder until you hit a round
	var/single_action = FALSE
	var/cocked = FALSE
	base_icon = null

	//shotgun
	var/recentpump = FALSE // to prevent spammage

	var/finished_appearance_locked = FALSE

/obj/item/weapon/gun/projectile/custom/New()
	..()
	loaded = list()
	chambered = null

/// Completes the custom gun once all four design steps are done, setting its final stats.
/obj/item/weapon/gun/projectile/custom/proc/finish()
	if (step != 4)
		qdel(src)
		return

	if (stock_type == "none" || receiver_type == "none" || feeding_type == "none" || barrel_type == "none")
		qdel(src)
		return
	if (!override_sprite)
		set_part_images()
		overlays += stock_img
		overlays += barrel_img
		overlays += receiver_img
		if (feeding_type == "Open (Belt-Fed)" || feeding_type == "External Magazine" || feeding_type == "Large External Magazine")
			feeding_img = image("icon" = src.icon, "icon_state" = "[src.feeding_type]_unloaded")
			overlays += feeding_img
	else
		icon = override_icon
		icon_state = override_sprite
	switch (stock_type)
		if ("Rifle Wooden Stock")
			equiptimer = 15
			recoil *= 0.75
		if ("Carbine Wooden Stock")
			equiptimer = 12
			recoil *= 0.85
		if ("Pistol Grip")
			equiptimer = 7
			recoil *= 0.90
		if ("Steel Stock")
			equiptimer = 11
			recoil *= 0.85
		if ("Folding Stock")
			equiptimer = 12
			recoil *= 0.90


	switch (receiver_type)
		if ("Bolt-Action")
			item_state = "mosin"
			gtype = "rifle"
			w_class = ITEM_SIZE_LARGE
			force = 10
			throwforce = 20
			max_shells = 5
			slot_flags = SLOT_SHOULDER
			recoil = 2 //extra kickback
			handle_casings = HOLD_CASINGS
			load_method = SINGLE_CASING | SPEEDLOADER
			load_shell_sound = 'sound/weapons/guns/interact/clip_reload.ogg'
			gun_type = GUN_TYPE_RIFLE
			attachment_slots = ATTACH_IRONSIGHTS|ATTACH_SCOPE|ATTACH_BARREL
			KD_chance = KD_CHANCE_HIGH
			stat = "rifle"
			move_delay = 2
			fire_delay = 2

			load_delay = 4
		if ("Revolver")
			item_state = "revolver"
			gtype = "revolver"
			stat = "pistol"
			w_class = ITEM_SIZE_SMALL
			slot_flags = SLOT_BELT|SLOT_POCKET|SLOT_HOLSTER
			handle_casings = CYCLE_CASINGS
			max_shells = 7
			unload_sound 	= 'sound/weapons/guns/interact/rev_magout.ogg'
			reload_sound 	= 'sound/weapons/guns/interact/rev_magin.ogg'
			cocked_sound 	= 'sound/weapons/guns/interact/rev_cock.ogg'
			fire_sound 		= 'sound/weapons/guns/fire/revolver.ogg'
			magazine_based = FALSE
			gun_type = GUN_TYPE_PISTOL
			single_action = FALSE
			equiptimer -= 1
			slot_flags = SLOT_HOLSTER

			KD_chance = KD_CHANCE_LOW
			load_delay = 6

		if ("Semi-Auto (small)")
			item_state = "pistol"
			stat = "pistol"
			gtype = "pistol"
			move_delay = 1
			fire_delay = 3
			equiptimer -= 1
			gun_type = GUN_TYPE_PISTOL
			slot_flags = SLOT_BELT | SLOT_HOLSTER

			w_class = ITEM_SIZE_SMALL
			slot_flags = SLOT_BELT|SLOT_POCKET|SLOT_HOLSTER
			KD_chance = KD_CHANCE_LOW
		if ("Semi-Auto (large)")
			item_state = "g41"
			stat = "rifle"
			gtype = "rifle"
			w_class = ITEM_SIZE_LARGE
			slot_flags = SLOT_SHOULDER

			KD_chance = KD_CHANCE_MEDIUM
			load_delay = 5
			load_method = SINGLE_CASING|SPEEDLOADER|MAGAZINE
			max_shells = 10
			weight = 3.85
			load_delay = 8
		if ("Open-Bolt (small)")
			item_state = "pps"
			stat = "machinegun"
			gtype = "smg"
			w_class = ITEM_SIZE_NORMAL
			slot_flags = SLOT_SHOULDER|SLOT_BELT
			sel_mode = 1
			full_auto = TRUE
			attachment_slots = ATTACH_BARREL|ATTACH_IRONSIGHTS
			load_method = MAGAZINE
			load_delay = 8
			equiptimer -= 1
			gun_type = GUN_TYPE_RIFLE

			KD_chance = KD_CHANCE_MEDIUM
		if ("Open-Bolt (large)")
			item_state = "negev"
			stat = "machinegun"
			gtype = "mg"
			w_class = ITEM_SIZE_HUGE
			heavy = TRUE
			attachment_slots = ATTACH_BARREL|ATTACH_IRONSIGHTS
			weight = 10
			slot_flags = 0
			force = 20
			nothrow = TRUE
			throwforce = 30
			equiptimer += 12
			load_delay = 50
			slowdown = 1
			load_delay = 12

			KD_chance = KD_CHANCE_MEDIUM
			load_method = MAGAZINE
			sel_mode = 1
			full_auto = TRUE
		if ("Dual Selective Fire")
			item_state = "ak47"
			gtype = "rifle"
			stat = "rifle"
			w_class = ITEM_SIZE_NORMAL
			sel_mode = 1
			full_auto = TRUE
			fire_sound = 'sound/weapons/guns/fire/rifle.ogg'
			weight = 3.47
			slot_flags = SLOT_SHOULDER
			sel_mode = 1
			attachment_slots = ATTACH_IRONSIGHTS|ATTACH_BARREL
			load_delay = 8
			gun_type = GUN_TYPE_RIFLE

			KD_chance = KD_CHANCE_MEDIUM
		if ("Triple Selective Fire")
			item_state = "m16"
			gtype = "rifle"
			stat = "rifle"
			w_class = ITEM_SIZE_NORMAL
			sel_mode = 1
			full_auto = TRUE
			fire_sound = 'sound/weapons/guns/fire/rifle.ogg'
			weight = 3.47
			slot_flags = SLOT_SHOULDER
			sel_mode = 1
			attachment_slots =ATTACH_IRONSIGHTS|ATTACH_BARREL
			load_delay = 8
			gun_type = GUN_TYPE_RIFLE

			KD_chance = KD_CHANCE_MEDIUM
		if ("Pump-Action")
			item_state = "shotgun"
			stat = "rifle"
			gtype = "shotgun"
			gun_type = GUN_TYPE_SHOTGUN
			fire_sound = 'sound/weapons/guns/fire/shotgun.ogg'

			KD_chance = KD_CHANCE_HIGH
			max_shells = 6
			w_class = ITEM_SIZE_LARGE
			force = 10
			flags =  CONDUCT
			slot_flags = SLOT_SHOULDER
			caliber = "12gauge"
			load_method = SINGLE_CASING
			ammo_type = /obj/item/ammo_casing/shotgun
			handle_casings = HOLD_CASINGS
			move_delay = 4
			load_delay = 5

	switch (feeding_type)
		if ("Internal Magazine")
			handle_casings = EJECT_CASINGS
			load_method = SINGLE_CASING | SPEEDLOADER
			load_shell_sound = 'sound/weapons/guns/interact/clip_reload.ogg'
			max_shells = 5
		if ("Internal Magazine (Removable)")
			handle_casings = EJECT_CASINGS
			load_method = MAGAZINE
		if ("Tubular")
			handle_casings = EJECT_CASINGS
			load_method = SINGLE_CASING
			load_shell_sound = 'sound/weapons/guns/interact/clip_reload.ogg'
			max_shells = 8
			slot_flags &= ~SLOT_HOLSTER
		if ("Revolving")
			handle_casings = CYCLE_CASINGS
			max_shells = 6
		if ("External Magazine")
			handle_casings = EJECT_CASINGS
			load_method = MAGAZINE
			slot_flags &= ~SLOT_HOLSTER
		if ("Large External Magazine")
			load_method = MAGAZINE
			slot_flags &= ~SLOT_HOLSTER
		if ("Open (Belt-Fed)")
			load_method = MAGAZINE
	set_magazine_compatibility()

	switch (barrel_type)
		if ("Pistol Barrel")
			equiptimer -= 1
			accuracy = 4
		if ("Carbine Barrel")
			slot_flags &= ~SLOT_HOLSTER
			accuracy = 3
		if ("Rifle Barrel")
			slot_flags &= ~SLOT_HOLSTER
			slot_flags &= ~SLOT_BELT
			equiptimer += 1
			accuracy = 2
		if ("Long Rifle Barrel")
			slot_flags &= ~SLOT_HOLSTER
			slot_flags &= ~SLOT_BELT
			equiptimer += 3
			accuracy = 1
		if ("Air-Cooled Barrel")
			slot_flags &= ~SLOT_HOLSTER
			slot_flags &= ~SLOT_BELT
			equiptimer += 5
			accuracy = 3

	var/tempdesc = ""
	switch (caliber)
		if ("12gauge")
			tempdesc = "12 gauge"
		if ("a792x57")
			tempdesc = "7.92x57mm Mauser rifle rounds"
		if ("a65x50")
			tempdesc = "6.5x50mm small rifle rounds"
		if ("a45")
			tempdesc = ".45 Colt rounds"
		if ("a9x19")
			tempdesc = "9x19 Parabellum rounds"
		if ("a9x18")
			tempdesc = "9x18 Makarov rounds"
		if ("a762x39")
			tempdesc = "7.62x39mm intermediate rifle rounds"
		if ("a556x45")
			tempdesc = "5.56x45mm intermediate rifle rounds"
		if ("a762x38")
			tempdesc = "7.62x38mmR rifle rounds"

		if ("a77x58")
			tempdesc = "7.7x58mm arisaka rifle rounds"
		if ("a762x54")
			tempdesc = "7.62x54mmR rifle rounds"
		if ("a8x53")
			tempdesc = "8x53mm murata rifle rounds"
		if ("c8mmnambu")
			tempdesc = "8x22mmB nambu rounds"
		if ("c9mm_jap_revolver")
			tempdesc = "9x22mm nambu rounds"

	desc = "A gun chambered in [tempdesc] with a [lowertext(feeding_type)]. It has a [lowertext(stock_type)] and a [lowertext(barrel_type)]."
	set_firemodes()
	// The receiver set the gun's own weight after New() took it as the
	// configuration baseline; take it again so fitting or removing an
	// attachment, a world load or region travel keeps it.
	configuration_base_weight = weight
	recompute_configuration()
	update_icon()

// The drawn parts of a gun without its own sprite. Images are not saved and
// cannot travel, so a rebuilt gun draws them again.
/// Builds the stock, barrel and receiver overlay images from the chosen part types.
/obj/item/weapon/gun/projectile/custom/proc/set_part_images()
	stock_img = image("icon" = src.icon, "icon_state" = src.stock_type)
	barrel_img = image("icon" = src.icon, "icon_state" = src.barrel_type)
	receiver_img = image("icon" = src.icon, "icon_state" = src.receiver_type)

// The fire modes a receiver gives, as /datum/firemode properties; an empty
// list means the one default mode.
/// Returns the fire mode specs for this gun's receiver type.
/obj/item/weapon/gun/projectile/custom/proc/custom_firemode_specs()
	switch (receiver_type)
		if ("Semi-Auto (large)")
			return list(
				list(name = "semiauto", burst=1, move_delay=2, fire_delay=6)
				)
		if ("Open-Bolt (small)")
			return list(
				list(name = "automatic", burst=1, burst_delay=1, recoil=1, move_delay=5)
			)
		if ("Open-Bolt (large)")
			return list(
				list(name = "automatic", burst=1, burst_delay=1.3, recoil = 1.6, move_delay=8),
			)
		if ("Dual Selective Fire")
			return list(
				list(name = "semiauto",	burst=1, burst_delay=1.3, recoil=0.7, move_delay=2),
				list(name = "automatic", burst=1, burst_delay=1.2, recoil=1.3, move_delay=4),
				)
		if ("Triple Selective Fire")
			return list(
				list(name = "semiauto",	burst=1, burst_delay=1.3, recoil=0.7, move_delay=2),
				list(name = "3-round-burst", burst=3, burst_delay=1.3, recoil=0.9, move_delay=3),
				list(name = "automatic", burst=1, burst_delay=1.2, recoil=1.3, move_delay=4),
				)
	return list()

// Fire modes are datums, which region travel cannot carry either: a gun
// rebuilt after a trip came back with none and could not fire. They are made
// again from the receiver, keeping the selected mode when it still exists.
/// Rebuilds the gun's fire modes from its receiver and resets the selected mode if it is out of range.
/obj/item/weapon/gun/projectile/custom/proc/set_firemodes()
	firemodes = list()
	for (var/list/spec in custom_firemode_specs())
		firemodes += new firemode_type(spec)
	if (!firemodes.len)
		firemodes += new firemode_type
	for (var/datum/firemode/FM in firemodes)
		if (FM.fire_delay == -1)
			FM.fire_delay = fire_delay
	if (!isnum(sel_mode) || sel_mode < 1 || sel_mode > firemodes.len)
		sel_mode = 1

// Which magazines the gun takes follows from its receiver and feeding system
// alone. good_mags is a list of types, which region travel cannot carry, so a
// gun rebuilt after a trip or a load sets it again here; otherwise it keeps
// the empty list a new gun starts with and no magazine fits.
/// Sets which magazine types fit this gun based on its receiver type.
/obj/item/weapon/gun/projectile/custom/proc/set_magazine_compatibility()
	good_mags = list()
	switch (receiver_type)
		if ("Bolt-Action")
			good_mags = list(/obj/item/ammo_magazine/emptyclip)
		if ("Revolver")
			good_mags = list(/obj/item/ammo_magazine/emptyspeedloader)
		if ("Semi-Auto (small)")
			good_mags = list(/obj/item/ammo_magazine/emptymagazine/pistol)
		if ("Semi-Auto (large)")
			good_mags = list(/obj/item/ammo_magazine/emptymagazine/rifle)
		if ("Open-Bolt (small)", "Dual Selective Fire", "Triple Selective Fire")
			good_mags = list(/obj/item/ammo_magazine/emptymagazine,/obj/item/ammo_magazine/emptymagazine/rifle)
		if ("Open-Bolt (large)")
			good_mags = list(/obj/item/ammo_magazine/emptybelt)
		if ("Pump-Action")
			magazine_type = /obj/item/ammo_magazine/shellbox
	switch (feeding_type)
		if ("Internal Magazine")
			magazine_type = /obj/item/ammo_magazine/emptyclip
		if ("Internal Magazine (Removable)")
			if (receiver_type == "Semi-Auto (small)")
				magazine_type = /obj/item/ammo_magazine/emptymagazine/pistol
				good_mags = list(/obj/item/ammo_magazine/emptymagazine/pistol)
			else
				magazine_type = /obj/item/ammo_magazine/emptymagazine/pistol/a45
				good_mags = list(/obj/item/ammo_magazine/emptymagazine/pistol/a45)
		if ("External Magazine")
			if (receiver_type == "Semi-Auto (small)")
				magazine_type = /obj/item/ammo_magazine/emptymagazine/pistol
				good_mags = list(/obj/item/ammo_magazine/emptymagazine/pistol)
			else
				magazine_type = /obj/item/ammo_magazine/emptymagazine/rifle
				good_mags = list(/obj/item/ammo_magazine/emptymagazine/rifle)
				if (map && (map.ID == MAP_NOMADS_PERSISTENCE_BETA || map.ID == MAP_NATIONSRP_COLDWAR_CMP))
					if (caliber == "a556x45")
						good_mags += /obj/item/ammo_magazine/emptymagazine/rifle/m16/filled
					else if (caliber == "a762x39")
						good_mags += /obj/item/ammo_magazine/emptymagazine/rifle/ak47/filled
		if ("Large External Magazine")
			magazine_type = /obj/item/ammo_magazine/emptymagazine
			good_mags = list(/obj/item/ammo_magazine/emptymagazine,/obj/item/ammo_magazine/emptymagazine/rifle)
		if ("Open (Belt-Fed)")
			magazine_type = /obj/item/ammo_magazine/emptybelt
			good_mags = list(/obj/item/ammo_magazine/emptybelt)

// A gun rebuilt by a world load or region travel gets its magazines and fire
// modes back.
/obj/item/weapon/gun/projectile/custom/after_load()
	..()
	if (receiver_type != "none" && feeding_type != "none")
		set_magazine_compatibility()
	if (receiver_type != "none")
		set_firemodes()
		if (!override_sprite)
			set_part_images()
		update_icon()

/obj/item/weapon/gun/projectile/custom/update_icon()
	if (!override_sprite)
		if (stock_type == "Folding Stock")
			if (!folded)
				stock_img = image("icon" = src.icon, "icon_state" = "[src.stock_type]")
			else
				stock_img = image("icon" = src.icon, "icon_state" = "none")

		if (!bolt_open)
			receiver_img = image("icon" = src.icon, "icon_state" = "[src.receiver_type]")
		else
			receiver_img = image("icon" = src.icon, "icon_state" = "[src.receiver_type]_open")

		if (ammo_magazine)
			feeding_img = image("icon" = src.icon, "icon_state" = "[src.feeding_type]_loaded")
		else
			feeding_img = image("icon" = src.icon, "icon_state" = "[src.feeding_type]_unloaded")
		overlays.Cut()
		overlays += stock_img
		overlays += barrel_img
		overlays += receiver_img
		overlays += feeding_img
		update_held_icon()
	else if (override_sprite)
		if (receiver_type == "Pump-Action" || receiver_type == "Revolver")
			return

		if (receiver_type == "Bolt-Action")
			if (!bolt_open)
				icon_state = "[base_icon]"
			else
				icon_state = "[base_icon]_open"

		if (receiver_type == "Semi-Auto (large)" || receiver_type == "Semi-Auto (small)")
			if (!ammo_magazine)
				icon_state = "[base_icon]_open"
			else
				icon_state = "[base_icon]"

		if (receiver_type == "Dual Selective Fire" || receiver_type == "Triple Selective Fire")
			if (!ammo_magazine)
				icon_state = "[base_icon]_open"
			else
				icon_state = "[base_icon]"

		if (receiver_type == "Open-Bolt (large)" || receiver_type == "Open-Bolt (small)")
			if (!ammo_magazine)
				icon_state = "[base_icon]_open"
			else
				icon_state = "[base_icon]"
	..()


/obj/item/weapon/gun/projectile/custom/special_check(mob/user)
	if (gun_safety && safetyon)
		to_chat(user, "<span class='warning'>You can't fire \the [src] while the safety is on!</span>")
		return FALSE
	if (!user.has_empty_hand(both = FALSE) && (receiver_type != "Revolver" && receiver_type != "Semi-Auto (small)"))
		to_chat(user, "<span class='warning'>You need both hands to fire \the [src]!</span>")
		return FALSE
	if (bolt_open && receiver_type == "Bolt-Action")
		to_chat(user, "<span class='warning'>You can't fire [src] while the bolt is open!</span>")
		return FALSE
	if (jammed_until > world.time)
		to_chat(user, "<span class = 'danger'>\The [src] has jammed! You can't fire it until it has unjammed.</span>")
		return FALSE
	update_icon()
	return TRUE


/obj/item/weapon/gun/projectile/custom/handle_post_fire()
	..()
	var/reverse_health_percentage = (1-(health/maxhealth)+0.25)*100
	if (receiver_type == "Semi-Auto (large)" || receiver_type == "Semi-Auto (small)" )
		if (world.time - last_fire > 50)
			jamcheck = 0
		else
			if (barrel_type == "Air-Cooled Barrel")
				jamcheck += 0.2
			else
				jamcheck += 0.6

		if (prob(jamcheck*reverse_health_percentage))
			jammed_until = world.time + max(jamcheck * 4, 40)
			jamcheck = 0

		last_fire = world.time

	else if (receiver_type == "Bolt-Action")
		if (last_fire != -1)
			if (world.time - last_fire <= 7)
				jamcheck += 4
			else if (world.time - last_fire <= 10)
				jamcheck += 3
			else if (world.time - last_fire <= 20)
				jamcheck += 2
			else if (world.time - last_fire <= 30)
				++jamcheck
			else if (world.time - last_fire <= 40)
				++jamcheck
			else if (world.time - last_fire <= 50)
				++jamcheck
			else
				jamcheck = 0
		else
			++jamcheck

		if (prob(jamcheck*reverse_health_percentage))
			jammed_until = world.time + max(jamcheck * 5, 50)
			jamcheck = 0
		if (blackpowder)
			spawn (1)
				new/obj/effect/effect/smoke/chem(get_step(src, dir))
		last_fire = world.time

	else if (receiver_type == "Revolver")
		cocked = TRUE
	else if (receiver_type == "Open-Bolt (small)" || receiver_type == "Dual Selective Fire" || receiver_type == "Triple Selective Fire")
		if (world.time - last_fire > 50)
			jamcheck = 0
		else
			if (barrel_type == "Air-Cooled Barrel")
				jamcheck += 0.1
			else
				jamcheck += 0.3

		if (prob(jamcheck*reverse_health_percentage))
			jammed_until = world.time + max(jamcheck * 4, 45)
			jamcheck = 0

		last_fire = world.time
	else if (receiver_type == "Open-Bolt (large)")
		if (world.time - last_fire > 50)
			jamcheck = 0
		else
			if (barrel_type =="Air-Cooled Barrel")
				jamcheck += 0.1
			else
				jamcheck += 0.6

		if (prob(jamcheck*reverse_health_percentage))
			jammed_until = world.time + max(jamcheck * 5, 50)
			jamcheck = 0

		last_fire = world.time
	update_icon()


/obj/item/weapon/gun/projectile/custom/attack_self(mob/user)
	if (receiver_type == "Pump-Action")
		if (world.time >= recentpump + 10)
			pump(user)
			recentpump = world.time
	else if (receiver_type == "Bolt-Action")
		if (!check_bolt)//Keeps people from spamming the bolt
			check_bolt++
			if (!do_after(user, 2, src, FALSE, TRUE, INCAPACITATION_DEFAULT, TRUE))//Delays the bolt
				check_bolt--
				return
		else return
		if (check_bolt_lock)
			to_chat(user, "<span class='notice'>The bolt won't move, the gun is empty!</span>")
			check_bolt--
			return
		bolt_open = !bolt_open
		if (ishuman(user))
			var/mob/living/human/H = user
			H.limb_work_gun("bolt", src)
		if (bolt_open)
			if (chambered)
				playsound(loc, 'sound/weapons/guns/interact/bolt_open.ogg', 50, TRUE)
				to_chat(user, "<span class='notice'>You work the bolt open, ejecting [chambered]!</span>")
				chambered.loc = get_turf(src)
				chambered.randomrotation()
				loaded -= chambered
				chambered = null
				if (bolt_safety)
					if (!loaded.len)
						check_bolt_lock++
						to_chat(user, "<span class='notice'>The bolt is locked!</span>")
			else
				playsound(loc, 'sound/weapons/guns/interact/bolt_open.ogg', 50, TRUE)
				to_chat(user, "<span class='notice'>You work the bolt open.</span>")
		else
			playsound(loc, 'sound/weapons/guns/interact/bolt_close.ogg', 50, TRUE)
			to_chat(user, "<span class='notice'>You work the bolt closed.</span>")
			bolt_open = FALSE
		add_fingerprint(user)
		update_icon()
		check_bolt--
	else
		..()

/obj/item/weapon/gun/projectile/custom/load_ammo(var/obj/item/A, mob/user)
	if (receiver_type == "Bolt-Action")
		if (!bolt_open)
			return
		if (check_bolt_lock)
			--check_bolt_lock // preincrement is superior
	if (receiver_type == "Revolver")
		chamber_offset = 0
	update_icon()
	if (istype(A, /obj/item/ammo_magazine))
		var/obj/item/ammo_magazine/AM = A
		if (caliber != AM.caliber && !(AM in src.good_mags))
			return // incompatible
	..()

/obj/item/weapon/gun/projectile/custom/unload_ammo(mob/user, var/allow_dump=1)
	if (receiver_type == "Bolt-Action")
		if (!bolt_open)
			return
	if (receiver_type == "Revolver")
		if (loaded.len)
			//presumably, if it can be speed-loaded, it can be speed-unloaded.
			if (allow_dump && (load_method & SPEEDLOADER))
				var/count = FALSE
				var/turf/T = get_turf(user)
				if (T)
					for (var/obj/item/ammo_casing/C in loaded)
						C.loc = T
						count++
					loaded.Cut()
				if (count)
					visible_message("[user] unloads [src].", "<span class='notice'>You unload [count] round\s from [src].</span>")
					if (bulletinsert_sound) playsound(loc, bulletinsert_sound, 75, TRUE)
			else if (load_method & SINGLE_CASING)
				var/obj/item/ammo_casing/C = loaded[loaded.len]
				loaded.len--
				user.put_in_hands(C)
				visible_message("[user] removes \a [C] from [src].", "<span class='notice'>You remove \a [C] from [src].</span>")
				if (istype(src, /obj/item/weapon/gun/projectile/boltaction))
					var/obj/item/weapon/gun/projectile/boltaction/B = src
					if (B.bolt_safety && !B.loaded.len)
						B.check_bolt_lock++
				if (bulletinsert_sound) playsound(loc, bulletinsert_sound, 75, TRUE)
		else
			to_chat(user, "<span class='warning'>[src] is empty.</span>")
	update_icon()
	..()

/obj/item/weapon/gun/projectile/custom/consume_next_projectile(var/check = FALSE)
	if (receiver_type == "Revolver")
		if (chamber_offset)
			chamber_offset--
			return
		return ..()
	if (receiver_type == "Pump-Action")
		if (chambered)
			return chambered.BB
		return null
	//get the next casing
	if (loaded.len)
		chambered = loaded[1] //load next casing.
		if (handle_casings != HOLD_CASINGS)
			loaded -= chambered
			if (infinite_ammo)
				loaded += new chambered.type

	else if (ammo_magazine && ammo_magazine.stored_ammo.len)
		chambered = ammo_magazine.stored_ammo[1]
		if (handle_casings != HOLD_CASINGS)
			ammo_magazine.stored_ammo -= chambered
			if (infinite_ammo)
				ammo_magazine.stored_ammo += new chambered.type

	if (chambered)
		if (gibs)
			chambered.BB.gibs = TRUE
		if (crushes)
			chambered.BB.crushes = TRUE
		return chambered.BB
	return null

/obj/item/weapon/gun/projectile/custom/attack_hand(mob/user as mob)
	if (receiver_type == "Revolver")
		if (user.get_inactive_hand() == src)
			unload_ammo(user, allow_dump=0)
			update_icon()
			return
		else
			return ..()
	return ..()


/// Works the pump on a pump-action custom gun, ejecting the chambered shell.
/obj/item/weapon/gun/projectile/custom/proc/pump(mob/M as mob)
	if (receiver_type == "Pump-Action")
		if (ishuman(M))
			var/mob/living/human/H = M
			H.limb_work_gun("pump", src)
		playsound(M, 'sound/weapons/guns/interact/shotgun_pump.ogg', 60, TRUE)

		if (chambered)//We have a shell in the chamber
			chambered.loc = get_turf(src)//Eject casing
			chambered.randomrotation()
			chambered = null

		if (loaded.len)
			var/obj/item/ammo_casing/AC = loaded[1] //load next casing.
			loaded -= AC //Remove casing from loaded list.
			chambered = AC

/obj/item/weapon/gun/projectile/custom/attackby(obj/W as obj, mob/user as mob)
	if (receiver_type == "Revolver" || receiver_type == "Semi-Auto (small)")
		if (istype(W, /obj/item/weapon/attachment/bayonet))
			to_chat(user, "<span class = 'danger'>That won't fit on there.</span>")
			return FALSE
		else
			return ..()
	if (istype(W, /obj/item/ammo_magazine) || istype(W, /obj/item/ammo_casing))
		if (istype(W, /obj/item/ammo_magazine) && !magazine_type)
			return
		else
			load_ammo(W, user)

/obj/item/weapon/gun/projectile/custom/verb/fold()
	set name = "Toggle Stock"
	set category = null
	set src in usr

	if (stock_type == "Folding Stock")
		if (folded)
			folded = FALSE
			to_chat(usr, "You extend the stock on \the [src].")
			equiptimer +=5
			set_stock()
			update_icon()
		else
			folded = TRUE
			base_icon = "akms_folded"
			to_chat(usr, "You collapse the stock on \the [src].")
			equiptimer -= 5
			set_stock()
			update_icon()
	else
		to_chat(usr, "\The [src] has no stock to toggle.")
	update_icon()

