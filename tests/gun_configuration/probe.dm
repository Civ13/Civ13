// Production configuration and persistence; bounded startup/wait/inventory adapters.
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 3
	maxz = 1
	turf = /turf
	area = /area
/mob/living/human/configuration_ci
	var/test_incapacitated = FALSE
	New()
		return
	incapacitated(incapacitation_flags = INCAPACITATION_DEFAULT)
		return test_incapacitated
	update_icons()
		return
	unEquip(obj/item/I, force = FALSE)
		if (r_hand == I) r_hand = null
		if (l_hand == I) l_hand = null
		I.loc = loc
		return TRUE

/obj/item/weapon/gun/projectile/configuration_ci
	weight = 4
	attachment_slots = ATTACH_IRONSIGHTS|ATTACH_SCOPE|ATTACH_BARREL|ATTACH_UNDER
	scope_mounts = list("dovetail")
	under_mounts = list("picatinny")
	caliber = "7.62x54"
	var/test_action = "complete"
	wait_for_configuration(mob/living/human/H, delay)
		if (test_action == "real wait") return ..()
		if (test_action == "real move")
			spawn(1) H.loc = locate(3,1,1)
			return ..()
		sleep(1)
		switch(test_action)
			if ("cancel") return FALSE
			if ("drop part") H.r_hand.loc = H.loc
			if ("drop gun") loc = H.loc
			if ("tool lost")
				for (var/obj/item/weapon/screwdriver/S in H.contents) S.loc = H.loc
			if ("incapacitated") H:test_incapacitated = TRUE
			if ("load") ammo_magazine = new /obj/item/ammo_magazine(src)
			if ("damage") health--
			if ("delete part") qdel(H.r_hand)
			if ("bench lost")
				for (var/obj/structure/repair/gun/B in range(1,H)) B.loc = locate(5,3,1)
			if ("shared") configuration_concurrent = install_configuration(H.r_hand,H)
		return TRUE

var/configuration_checks = 0
var/configuration_runtime = FALSE
var/configuration_concurrent
/world/Error(exception/E)
	configuration_runtime = TRUE
	world.log << "GUN_CONFIGURATION RUNTIME: [E] at [E.file]:[E.line]"
	text2file("FAIL: runtime [E]","gun_configuration-result.txt")
/proc/configuration_check(condition,label)
	if (!condition) throw EXCEPTION(label)
	configuration_checks++
	world.log << "GUN_CONFIGURATION PASS: [label]"
/proc/configuration_hold(mob/living/human/configuration_ci/H,obj/item/P,obj/item/weapon/gun/G)
	H.hand = FALSE
	H.r_hand = P
	H.l_hand = G
	P.loc = H
	G.loc = H
/proc/configuration_roundtrip(obj/item/I)
	var/savefile/F = new("configuration-[configuration_checks].sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F,I,1)
	configuration_check(ref > 0,"production serializer accepts [I.type]")
	map_storage.clear_bookkeeping()
	var/obj/item/result = map_storage.Load_Entry(F,ref,starting_loc=locate(2,1,1))
	for (var/datum/D in map_storage.all_loaded.Copy()) D.after_load()
	return result
/world/New()
	world.OpenPort(0)
	try
		run_configuration_checks()
		configuration_check(!configuration_runtime,"no runtime errors")
		text2file("PASS: [configuration_checks] production hardware/configuration/ammo/maintenance/save assertions","gun_configuration-result.txt")
	catch(var/exception/E)
		text2file("FAIL: [E] at [E.file]:[E.line]","gun_configuration-result.txt")
	del(world)
/proc/run_configuration_checks()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.moved_event = new /decl/observ/moved
	GLOB.destroyed_event = new /decl/observ/destroyed
	var/turf/T = locate(1,1,1)
	var/mob/living/human/configuration_ci/H = new(T)
	var/obj/item/weapon/screwdriver/S = new(H)
	var/obj/item/weapon/gun/projectile/configuration_ci/G = new(T)
	var/obj/item/weapon/attachment/scope/adjustable/advanced/reddot/O = new(H)
	configuration_hold(H,O,G)
	configuration_check(!G.install_configuration(O,H),"Picatinny optic rejects native dovetail without hardware")
	var/obj/item/weapon/gun_mount/R = new(H)
	configuration_hold(H,R,G)
	S.loc = T
	configuration_check(!G.install_configuration(R,H),"rail requires screwdriver")
	S.loc = H
	configuration_check(G.install_configuration(R,H) && R.loc == G && G.optic_rail == R,"real dovetail rail installs")
	configuration_check(G.weight == 4.15 && G.ergonomics < 1,"hardware mass costs native handling")
	var/rail_ergonomics = G.ergonomics
	G.last_shot_time = world.time
	var/rail_spread = G.get_dispersion_range(H)
	configuration_hold(H,O,G)
	configuration_check(G.install_configuration(O,H) && O.loc == R && G.scope == O,"hardware physically hosts compatible optic")
	configuration_check(G.ergonomics > rail_ergonomics && G.caliber == "7.62x54","optic affects native dispersion ergonomics without changing ammunition")
	G.last_shot_time = world.time
	configuration_check(G.get_dispersion_range(H) < rail_spread,"production firing dispersion responds to configured ergonomics")
	configuration_check(!G.remove_configuration(R,H),"occupied rail cannot be removed underneath optic")
	var/obj/item/weapon/gun_mount/R2 = new(H)
	configuration_hold(H,R2,G)
	configuration_check(!G.install_configuration(R2,H),"duplicate rail rejected")
	configuration_check(!G.install_configuration(S,H),"non-module tool rejected without runtime")
	G.gun_work_busy = TRUE
	R.mount_busy = TRUE
	O.configuration_busy = TRUE
	var/obj/item/weapon/gun/projectile/configuration_ci/saved = configuration_roundtrip(G)
	configuration_check(saved && saved.optic_rail && saved.scope && saved.scope.loc == saved.optic_rail && saved.optic_rail.loc == saved,"nested hardware and optic survive native save")
	configuration_check(!saved.gun_work_busy && !saved.optic_rail.mount_busy && !saved.scope.configuration_busy,"runtime reservations reset after load")
	configuration_check(saved.weight == G.weight && abs(saved.ergonomics-G.ergonomics) < 0.001 && saved.caliber == G.caliber,"configuration stats recompute identically after load")
	G.gun_work_busy = FALSE
	R.mount_busy = FALSE
	O.configuration_busy = FALSE
	configuration_hold(H,S,G)
	configuration_check(G.remove_configuration(O,H) && !O.A_attached && O.loc == T,"optic reversibly removes")
	for (var/datum/action/action in O.actions)
		configuration_check(!action.owner && !(action in H.actions),"removed optic actions release actor references")
	configuration_check(G.remove_configuration(R,H) && G.weight == 4 && G.ergonomics == 1 && !G.scope,"rail removal restores exact base stats")
	configuration_check(!G.remove_configuration(R,H) && (G.attachment_slots & ATTACH_SCOPE),"repeated removal cannot mint extra slot bits")
	configuration_hold(H,R,G)
	G.test_action = "real move"
	configuration_check(!G.install_configuration(R,H) && !G.optic_rail && !G.gun_work_busy,"production do_after cancels actor movement")
	H.loc = T
	G.test_action = "real wait"
	configuration_check(G.install_configuration(R,H),"production do_after completes valid work")
	G.test_action = "load"
	configuration_check(!G.remove_configuration(R,H) && G.optic_rail == R,"removal refuses ammunition introduced during wait")
	qdel(G.ammo_magazine)
	G.ammo_magazine = null
	G.test_action = "complete"
	configuration_check(G.remove_configuration(R,H),"removal succeeds after clearing ammunition")
	for (var/i in 1 to 12)
		configuration_hold(H,R,G)
		configuration_check(G.install_configuration(R,H),"cycle [i] rail install")
		configuration_hold(H,O,G)
		configuration_check(G.install_configuration(O,H),"cycle [i] optic install")
		configuration_hold(H,S,G)
		configuration_check(G.remove_configuration(O,H) && G.remove_configuration(R,H) && G.weight == 4 && G.ergonomics == 1 && G.attachments.len == 1,"cycle [i] no accumulated effects or retained modules")
	// The intended negative control omits completion ownership validation here.
	configuration_hold(H,R,G)
	G.test_action = "drop part"
	configuration_check(!G.install_configuration(R,H) && !G.optic_rail && R.loc == T,"post-wait dropped part remains uninstalled")
	var/obj/item/weapon/gun_mount/deleted_part = new(H)
	configuration_hold(H,deleted_part,G)
	G.test_action = "delete part"
	configuration_check(!G.install_configuration(deleted_part,H) && !G.optic_rail && !G.gun_work_busy,"deleted part cannot complete installation")
	for (var/action in list("cancel","drop gun","tool lost","incapacitated","load","shared"))
		G.loc = H
		H.test_incapacitated = FALSE
		S.loc = H
		configuration_hold(H,R,G)
		G.test_action = action
		var/result = G.install_configuration(R,H)
		configuration_check(action == "shared" ? (result && !configuration_concurrent) : (!result && !G.optic_rail && !G.gun_work_busy && !R.mount_busy),"safe interrupted/shared installation [action]")
		if (G.ammo_magazine) qdel(G.ammo_magazine)
		G.ammo_magazine = null
		G.test_action = "complete"
		H.test_incapacitated = FALSE
		S.loc = H
		if (G.optic_rail) G.remove_configuration(R,H)
	configuration_hold(H,R,G)
	G.chambered = new /obj/item/ammo_casing(G)
	configuration_check(!G.install_configuration(R,H),"loaded chamber rejects work")
	qdel(G.chambered)
	G.chambered = null
	var/obj/item/ammo_casing/C = new(G)
	G.loaded += C
	configuration_check(!G.install_configuration(R,H),"internal ammunition rejects work")
	G.loaded.Cut()
	qdel(C)
	G.ammo_magazine = new /obj/item/ammo_magazine(G)
	configuration_check(!G.install_configuration(R,H),"even empty inserted magazine rejects work")
	qdel(G.ammo_magazine)
	G.ammo_magazine = null
	var/obj/item/weapon/attachment/silencer/pistol/P = new(H)
	configuration_hold(H,P,G)
	configuration_check(!G.install_configuration(P,H),"wrong suppressor caliber/category rejected")
	var/obj/item/weapon/attachment/under/foregrip/U = new(H)
	configuration_hold(H,U,G)
	configuration_check(!G.install_configuration(U,H),"underbarrel needs firearm bench")
	var/obj/structure/repair/gun/B = new(locate(2,1,1))
	configuration_check(G.install_configuration(U,H) && G.under == U,"compatible underbarrel installs at bench")
	configuration_check(G.remove_configuration(U,H) && !G.under,"underbarrel removes at bench")
	new /obj/item/weapon/gun_mount(R)
	configuration_hold(H,R,G)
	configuration_check(!G.install_configuration(R,H),"hardware nesting/chains rejected")
	for (var/obj/item/I in R.contents.Copy()) qdel(I)
	var/obj/item/weapon/gun_cleaning_kit/K = new(H)
	configuration_hold(H,K,G)
	G.health = 30
	G.maxhealth = 100
	configuration_check(!G.service_firearm(H,K,null) && G.health == 30,"field kit rejects damage below fifty percent")
	G.health = 90
	configuration_check(!G.service_firearm(H,K,null) && G.health == 90,"field kit never lowers healthy condition")
	G.health = 50
	configuration_check(G.service_firearm(H,K,null) && G.health == 80,"field kit restores fifty-to-eighty range")
	G.health = 60
	G.test_action = "damage"
	configuration_check(!G.service_firearm(H,K,null) && G.health == 59 && !G.gun_work_busy,"damage during maintenance cancels repair")
	G.test_action = "complete"
	configuration_check(G.service_firearm(H,null,B) && G.maxhealth == 99 && G.health == 84,"bench retains native twenty-five repair and one max-condition cost")
	configuration_check(!B.firearm_service_busy && !G.gun_work_busy,"bench and gun locks released")
	G.test_action = "tool lost"
	K.loc = T
	configuration_check(!G.service_firearm(H,K,null),"lost cleaning kit refuses maintenance")
	G.test_action = "bench lost"
	configuration_check(!G.service_firearm(H,null,B) && !B.firearm_service_busy && !G.gun_work_busy,"bench relocation cancels service and releases locks")
	G.test_action = "complete"
	G.gun_work_busy = TRUE
	configuration_check(!G.special_check(H),"gun cannot fire during work")
	configuration_check(!G.load_ammo(C,H),"gun cannot reload during work")
	G.gun_work_busy = FALSE
	// Real production SVD spawns its native dovetail scope; migration is idempotent.
	var/obj/item/weapon/gun/projectile/semiautomatic/svd/V = new(T)
	configuration_check(V.scope && V.scope.loc == V,"native SVD constructor retains optic")
	V.configuration_base_ergonomics = null
	V.configuration_base_weight = null
	V.ergonomics = V.scope.ergonomics
	var/obj/item/weapon/gun/projectile/semiautomatic/svd/loaded_svd = configuration_roundtrip(V)
	configuration_check(loaded_svd.scope && loaded_svd.scope.loc == loaded_svd && loaded_svd.attachments.len == V.attachments.len,"legacy SVD attachments migrate without duplicate constructor parts")
	var/effect = loaded_svd.ergonomics
	loaded_svd.after_load()
	configuration_check(loaded_svd.ergonomics == effect,"repeated migration does not accumulate effects")
	var/obj/item/weapon/gun/projectile/semiautomatic/svd/acog/AV = new(T)
	configuration_check(istype(AV.scope,/obj/item/weapon/attachment/scope/adjustable/sniper_scope/acog) && AV.scope.loc == AV,"native ACOG replacement constructor remains valid")
	configuration_inspect_checks(T)
	configuration_recipe_checks()
	configuration_feedback_checks()

/obj/map_metadata/configuration_ci
	New()
		return
/proc/configuration_rail_recipe()
	var/material/steel/M = new
	M.generate_recipes_civs(list(200,200,200),"global","configuration_ci")
	for (var/datum/stack_recipe_list/L in M.recipes)
		for (var/datum/stack_recipe/R in L.recipes)
			if (R.result_type == /obj/item/weapon/gun_mount) return R
	return null
/proc/configuration_recipe_checks()
	populate_material_list()
	map = new /obj/map_metadata/configuration_ci
	map.resourceresearch = TRUE
	build_research_tree()
	craftlist_lists["global"] = list()
	for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"),"\n"))
		if (!findtext(line,"RECIPE: ") || findtext(line,"//")) continue
		var/list/row = splittext(replacetext(line,"RECIPE: ",""),",")
		row[row.len] = replacetext(row[row.len],ascii2text(13),"")
		craftlist_lists["global"] += list(row)
	map.ensure_node_entry("configuration_ci","gunsmithing")[RNODE_ENTRY_STATUS] = RNODE_DONE
	for (var/age in list(0,3,5,6,7,8,9))
		map.ordinal_age = age
		configuration_check(!!configuration_rail_recipe() == (age >= 6 && age <= 8),"production rail crafting era [age]")
	map.ordinal_age = 6
	var/datum/stack_recipe/R = configuration_rail_recipe()
	configuration_check(R && R.req_amount == 2 && R.time == 120,"production steel rail cost and crafting time")
	map.ensure_node_entry("configuration_ci","gunsmithing")[RNODE_ENTRY_STATUS] = RNODE_LOCKED
	configuration_check(!configuration_rail_recipe(),"high legacy research cannot bypass Gunsmithing")

// Inspect Weapon window rules: named refusals, carried parts, removal to a hand,
// and a stat preview that matches the real recompute.
/proc/configuration_inspect_checks(turf/T)
	var/mob/living/human/configuration_ci/H = new(T)
	var/obj/item/weapon/gun/projectile/configuration_ci/G = new(H)
	var/obj/item/weapon/screwdriver/S = new(H)
	var/obj/item/weapon/attachment/scope/adjustable/advanced/reddot/O = new(H)
	var/obj/item/weapon/gun_mount/R = new(H)
	var/obj/item/weapon/attachment/under/foregrip/U = new(H)
	var/obj/item/weapon/attachment/silencer/pistol/P = new(H)
	H.hand = FALSE
	H.l_hand = G
	H.r_hand = null
	configuration_check(G.configuration_block_reason(O,H) == "needs a picatinny mount","optic on a dovetail gun names the missing mount")
	configuration_check(G.configuration_block_reason(P,H),"wrong suppressor gives a reason ([G.configuration_block_reason(P,H)])")
	configuration_check(G.configuration_block_reason(U,H) == "needs a firearm bench next to you","underbarrel names the missing bench")
	S.loc = T
	configuration_check(G.configuration_block_reason(R,H) == "needs a screwdriver","rail names the missing screwdriver")
	S.loc = H
	var/obj/item/weapon/storage/bag = new(H)
	R.loc = bag
	configuration_check(G.configuration_part_carried(R,H) && !G.configuration_block_reason(R,H),"a part in a carried bag can be fitted")
	var/list/preview = G.weapon_inspect_fit_stats(R)
	configuration_check(G.install_configuration(R,H) && R.loc == G && G.optic_rail == R,"fitting takes the part out of the bag")
	configuration_check(abs(preview["ergonomics"] - G.ergonomics) < 0.0001 && abs(preview["weight"] - G.weight) < 0.0001,"fit preview matches the real stats")
	configuration_check(G.configuration_block_reason(O,H) == null,"optic fits once the rail is on")
	configuration_check(G.install_configuration(O,H) && O.loc == R,"optic from a worn slot fits on the rail")
	configuration_check(G.weapon_inspect_remove_reason("rail",H) == "remove the optic first","rail removal names the optic")
	var/list/removed = G.weapon_inspect_remove_stats(O)
	configuration_check(G.weapon_inspect_act(H,"remove","optic") && H.r_hand == O && O.loc == H,"removed optic goes to the free hand")
	configuration_check(abs(removed["ergonomics"] - G.ergonomics) < 0.0001,"removal preview matches the real stats")
	configuration_check(!G.weapon_inspect_act(H,"remove","magic"),"unknown socket refused")
	var/obj/item/weapon/gun_mount/stranger = new(T)
	configuration_check(!G.weapon_inspect_act(H,"fit","\ref[stranger]"),"a part on the floor is refused")
	configuration_check(G.weapon_inspect_act(H,"remove","rail") && R.loc == bag,"with both hands full the rail goes back into the bag")
	G.ammo_magazine = new /obj/item/ammo_magazine(G)
	configuration_check(G.configuration_block_reason(R,H) == "unload it first","a loaded gun names unloading")
	qdel(G.ammo_magazine)
	G.ammo_magazine = null
	// Phase 3: the bayonet has its own lug beside the muzzle, pistols have none, and old saves migrate.
	H.r_hand = null
	var/obj/item/weapon/attachment/silencer/rifle/M = new(H)
	M.caliber = G.caliber
	var/obj/item/weapon/attachment/bayonet/B = new(H)
	configuration_check(("muzzle" in G.weapon_inspect_sockets()) && ("bayonet" in G.weapon_inspect_sockets()),"a rifle shows separate muzzle and bayonet sockets")
	configuration_check(G.install_configuration(B,H) && G.bayonet == B,"bayonet fits on its lug")
	configuration_check(!G.configuration_block_reason(M,H) && G.install_configuration(M,H) && G.silencer == M && G.bayonet == B,"a suppressor fits beside the bayonet")
	var/obj/item/weapon/attachment/bayonet/B2 = new(H)
	configuration_check(G.configuration_block_reason(B2,H) == "the bayonet slot holds [B.name]","a second bayonet names the taken lug")
	var/obj/item/weapon/gun/projectile/configuration_ci/old = new(T)
	old.attachment_slots = ATTACH_IRONSIGHTS|ATTACH_SCOPE|ATTACH_UNDER
	B2.attachment_type = ATTACH_BARREL
	B2.loc = old
	B2.A_attached = TRUE
	old.attachments = list(B2)
	old.recompute_configuration()
	configuration_check(old.bayonet == B2 && (old.attachment_slots & ATTACH_BARREL) && !(old.attachment_slots & ATTACH_BAYONET),"an old save with a bayonet in the muzzle frees the muzzle")
	var/obj/item/weapon/gun/projectile/configuration_ci/pistol = new(T)
	pistol.stat = "pistol"
	pistol.attachment_slots = initial(pistol.attachment_slots)
	pistol.recompute_configuration()
	configuration_check(!("bayonet" in pistol.weapon_inspect_sockets()),"a pistol has no bayonet socket")
	var/list/look = G.weapon_inspect_data(H)
	configuration_check(!look["readonly"],"the holder gets an editable window")
	var/mob/living/human/configuration_ci/other = new(T)
	look = G.weapon_inspect_data(other)
	configuration_check(look["readonly"] && findtext(look["where"],"Held by") && !length(look["carried"]),"someone else gets a read-only view")
	configuration_check(!G.weapon_inspect_act(other,"remove","bayonet") && G.bayonet == B,"a read-only viewer cannot remove parts")
	configuration_check(G.weapon_inspect_act(H,"remove","bayonet") && G.bayonet != B && G.silencer == M,"removing the bayonet leaves the suppressor")
	configuration_check(G.weapon_inspect_act(H,"remove","muzzle") && !G.silencer,"the suppressor comes off its own socket")
