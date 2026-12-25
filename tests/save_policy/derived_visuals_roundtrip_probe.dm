// Native DreamDaemon round-trip probe for derived visual exclusions.
// Verifies that every excluded derived visual field is omitted from
// get_saved_vars() AND cleanly rebuilt by after_load() / lazy getters,
// while player-authored art fields remain saved.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/derived_visuals_probe/New()
	return

var/dv_failures = 0
var/dv_runtime = FALSE

/proc/dv_check(condition, label)
	if (!condition)
		dv_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	dv_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/dv_run()
	try
		var/turf/T1 = locate(2, 2, 1)
		var/turf/T2 = locate(3, 2, 1)
		var/turf/T3 = locate(4, 2, 1)
		var/turf/T4 = locate(5, 2, 1)
		var/turf/T5 = locate(6, 2, 1)
		var/turf/T6 = locate(7, 2, 1)

		// 1. /obj/structure/vehicleparts/frame/car/aircraft/nose/center
		var/obj/structure/vehicleparts/frame/car/aircraft/nose/center/AF = new(T1)
		var/list/af_vars = AF.get_saved_vars()
		dv_check(!("overlays" in af_vars) && !("roof" in af_vars) && !("roof_turret" in af_vars) && !("movemento" in af_vars), "aircraft frame excludes overlays/roof/roof_turret/movemento")
		AF.overlays.Cut()
		AF.roof = null
		AF.after_load()
		dv_check(istype(AF.roof, /image) && AF.overlays.len > 0, "aircraft frame rebuilds roof and overlays on after_load")

		// 2. /obj/covers/stone_wall/fortress
		var/obj/covers/stone_wall/fortress/CW = new(T2)
		CW.bullethole_count = list(1, 2)
		var/list/cw_vars = CW.get_saved_vars()
		dv_check(!("overlays" in cw_vars) && !("bullethole_overlays" in cw_vars), "fortress wall excludes overlays and bullethole_overlays")
		dv_check("bullethole_count" in cw_vars, "fortress wall keeps bullethole_count")
		CW.bullethole_overlays.Cut()
		CW.overlays.Cut()
		CW.after_load()
		dv_check(CW.bullethole_overlays.len == 2 && CW.overlays.len >= 2, "fortress wall rebuilds bullethole_overlays and overlays on after_load")

		// 3. /mob/observer/ghost
		var/mob/observer/ghost/G = new(T3)
		var/list/g_vars = G.get_saved_vars()
		dv_check(!("overlays" in g_vars) && !("original_overlays" in g_vars) && !("original_icon" in g_vars) && !("ghost_image" in g_vars) && !("icon" in g_vars), "ghost excludes overlays/original_overlays/original_icon/ghost_image/icon")
		G.icon = null
		G.original_icon = null
		G.after_load()
		dv_check(G.icon == initial(G.icon) && G.original_icon != null && istype(G.ghost_image, /image), "ghost rebuilds default icon/original_icon/ghost_image on after_load")

		// 4. /obj/item/ammo_handful
		var/obj/item/ammo_handful/AH = new(T4)
		new /obj/item/ammo_casing(AH)
		new /obj/item/ammo_casing(AH)
		var/list/ah_vars = AH.get_saved_vars()
		dv_check(!("overlays" in ah_vars), "ammo_handful excludes overlays")
		AH.overlays.Cut()
		AH.after_load()
		dv_check(AH.overlays.len == 1, "ammo_handful rebuilds overlays from contents on after_load")

		// 5. /obj/item/weapon/reagent_containers/glass/barrel/modern
		var/obj/item/weapon/reagent_containers/glass/barrel/modern/BR = new(T5)
		BR.flags &= ~OPENCONTAINER
		var/list/br_vars = BR.get_saved_vars()
		dv_check(!("overlays" in br_vars), "barrel excludes overlays")
		BR.overlays.Cut()
		BR.after_load()
		dv_check(BR.overlays.len == 1, "barrel rebuilds lid overlay on after_load")

		// 6. /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood
		var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood/DG = new(T6)
		DG.reagents.add_reagent("water", 10)
		var/list/dg_vars = DG.get_saved_vars()
		dv_check(!("overlays" in dg_vars) && !("fluid_image" in dg_vars), "drinkingglass excludes overlays and fluid_image")
		DG.fluid_image = null
		DG.overlays.Cut()
		DG.after_load()
		dv_check(istype(DG.fluid_image, /image) && DG.overlays.len >= 1, "drinkingglass rebuilds fluid_image and overlays on after_load")

		// 7. /obj/structure/trains/platform
		var/obj/structure/trains/platform/TP = new(T1)
		var/list/tp_vars = TP.get_saved_vars()
		dv_check(!("overlays" in tp_vars), "train platform excludes overlays")

		// 8. /obj/structure/vending/sales/market_stall + /datum/data/vending_product
		var/obj/structure/vending/sales/market_stall/MS = new(T2)
		var/list/ms_vars = MS.get_saved_vars()
		dv_check(!("overlays" in ms_vars) && !("overlay_primary" in ms_vars) && !("overlay_secondary" in ms_vars), "market_stall excludes overlays/overlay_primary/overlay_secondary")
		MS.overlay_primary = null
		MS.overlay_secondary = null
		MS.after_load()
		dv_check(istype(MS.overlay_primary, /image) && istype(MS.overlay_secondary, /image), "market_stall rebuilds overlay_primary/overlay_secondary on after_load")

		var/datum/data/vending_product/VP = new()
		VP.product_path = /obj/item/weapon/flint
		VP.display_color = "#ffffff"
		var/list/vp_vars = VP.get_saved_vars()
		dv_check(!("product_image" in vp_vars), "vending_product excludes product_image")
		VP.after_load()
		dv_check(istype(VP.product_image, /image), "vending_product rebuilds product_image on after_load")

		// 9. /obj/item/weapon/paper_bundle
		var/obj/item/weapon/paper_bundle/PB = new(T3)
		var/obj/item/weapon/paper/P1 = new(PB)
		var/obj/item/weapon/paper/P2 = new(PB)
		PB.pages = list(P1, P2)
		var/list/pb_vars = PB.get_saved_vars()
		dv_check(!("underlays" in pb_vars) && ("overlays" in pb_vars), "paper_bundle excludes underlays and keeps overlays")
		PB.underlays.Cut()
		PB.after_load()
		dv_check(PB.underlays.len == 2, "paper_bundle rebuilds underlays from contents on after_load")

		// 10. /obj/structure/vehicle/motorcycle
		var/obj/structure/vehicle/motorcycle/MC = new(T4)
		var/list/mc_vars = MC.get_saved_vars()
		dv_check(!("overlays" in mc_vars) && !("cover_overlay" in mc_vars) && !("cover_overlay_base" in mc_vars) && !("cover_overlay_c" in mc_vars), "motorcycle excludes overlays and cover_overlay*")
		MC.overlays.Cut()
		MC.cover_overlay = null
		MC.after_load()
		dv_check(istype(MC.cover_overlay, /image) && MC.overlays.len >= 1, "motorcycle rebuilds cover_overlay and overlays on after_load")

		// 11. /obj/item/clothing/accessory
		var/obj/item/clothing/accessory/AC = new(T5)
		var/list/ac_vars = AC.get_saved_vars()
		dv_check(!("inv_overlay" in ac_vars) && !("mob_overlay" in ac_vars), "accessory excludes inv_overlay and mob_overlay")
		AC.inv_overlay = null
		AC.mob_overlay = null
		dv_check(istype(AC.get_inv_overlay(), /image) && istype(AC.get_mob_overlay(), /image), "accessory lazily rebuilds inv_overlay and mob_overlay")

		// 12. /obj/item blood_overlay + negative controls (player-authored art)
		var/obj/item/IT = new /obj/item/weapon/flint(T6)
		var/list/it_vars = IT.get_saved_vars()
		dv_check(!("blood_overlay" in it_vars), "item excludes blood_overlay")
		IT.was_bloodied = TRUE
		IT.blood_overlay = null
		IT.reveal_blood()
		dv_check(istype(IT.blood_overlay, /image), "item reveal_blood lazily regenerates blood_overlay")

		var/obj/item/clothing/under/tailored/TL = new(T6)
		var/list/tl_vars = TL.get_saved_vars()
		dv_check("overlays" in tl_vars, "tailored clothing keeps overlays saved (player art)")

		var/obj/structure/sign/flag/custom/FC = new(T6)
		var/list/fc_vars = FC.get_saved_vars()
		dv_check("overlays" in fc_vars, "custom flag keeps overlays saved (player art)")

		var/obj/item/weapon/gun/projectile/custom/CG = new(T6)
		CG.override_icon = 'icons/obj/guns/rifles.dmi'
		CG.icon = 'icons/obj/guns/rifles.dmi'
		var/list/cg_vars = CG.get_saved_vars()
		dv_check(!CG.persistence_runtime_var("override_icon") && !CG.persistence_runtime_var("icon"), "custom gun does not exclude override_icon or icon (player art)")
		dv_check(("override_icon" in cg_vars) && ("icon" in cg_vars), "custom gun keeps override_icon and icon saved (player art)")

		// 13. Native savefile before/after size comparison on the probe objects
		var/savefile/SF_with = new("probe_with.sav")
		SF_with["af_overlays"] << AF.overlays
		SF_with["af_roof"] << AF.roof
		SF_with["cw_overlays"] << CW.overlays
		SF_with["cw_holes"] << CW.bullethole_overlays
		SF_with["ah_overlays"] << AH.overlays
		SF_with["br_overlays"] << BR.overlays
		SF_with["dg_overlays"] << DG.overlays
		SF_with["dg_fluid"] << DG.fluid_image
		SF_with["pb_underlays"] << PB.underlays
		SF_with["mc_overlays"] << MC.overlays
		SF_with["mc_cover"] << MC.cover_overlay
		SF_with["g_image"] << G.ghost_image
		SF_with = null
		var/with_bytes = length(file("probe_with.sav"))
		fdel("probe_with.sav")

		var/savefile/SF_without = new("probe_without.sav")
		SF_without["cw_holes"] << CW.bullethole_count
		SF_without = null
		var/without_bytes = length(file("probe_without.sav"))
		fdel("probe_without.sav")

		world.log << "BENCH: sample derived savefile bytes with=[with_bytes] without=[without_bytes]"
		dv_check(without_bytes < with_bytes, "excluding derived visuals shrinks native savefile bytes ([with_bytes] -> [without_bytes])")

		// 14. /mob/living/human
		var/mob/living/human/H = new(T1, "Human")
		H.body_build = new /datum/body_build
		H.w_uniform = new /obj/item/clothing/under/modern4(H)
		var/list/h_vars = H.get_saved_vars()
		dv_check(!("overlays" in h_vars) && !("overlays_standing" in h_vars) && !("hud_list" in h_vars), "human excludes overlays/overlays_standing/hud_list")
		H.overlays.Cut()
		H.after_load()
		dv_check(H.overlays.len > 0, "human rebuilds overlays on after_load")
	catch(var/exception/e)
		dv_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = dv_failures, "runtime_error" = dv_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		all_species = list("Human" = new /datum/species/human)
		hair_styles_list = list("Bald" = new /datum/sprite_accessory/hair/bald)
		facial_hair_styles_list = list("Shaved" = new /datum/sprite_accessory/facial_hair/shaved)
		all_languages = list()
		map = new /obj/map_metadata/derived_visuals_probe
	catch(var/exception/e)
		dv_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		dv_run()
