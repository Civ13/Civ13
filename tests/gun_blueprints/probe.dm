// Gun blueprint design code probe (tests/gun_blueprints/run.py). A bench, a
// skilled gunsmith and a stocked bench: blueprints export codes,
// and an imported code is worked through the bench's own design steps, so it
// is refused for parts the gunsmith's people do not know, a caliber the
// receiver cannot take or a bare bench, regardless of coins in hand.

/world
	maxx = 5
	maxy = 5
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/gun_code_tester
	civilizations = TRUE
	var/list/probe_nodes = list()

/obj/map_metadata/gun_code_tester/New()
	return

/obj/map_metadata/gun_code_tester/book_research_enabled()
	return FALSE

/obj/map_metadata/gun_code_tester/is_node_done(faction, node_id)
	return (node_id in probe_nodes)

/mob/living/human/gun_code_probe/New()
	return
/mob/living/human/gun_code_probe/update_inv_l_hand(update_icons=1)
	return
/mob/living/human/gun_code_probe/update_inv_r_hand(update_icons=1)
	return

var/global/gun_probe_checks = 0

/proc/gun_assert(condition, message)
	if (!condition)
		throw EXCEPTION(message)
	gun_probe_checks++
	world.log << "GUN PASS: [message]"

/proc/gun_probe_smith(skill = 300)
	var/mob/living/human/gun_code_probe/H = new(locate(2, 2, 1))
	H.stats = list("crafting" = list(skill, skill))
	return H

/proc/gun_probe_bench(steel = 100, wood = 100, springs = 20)
	var/obj/structure/gunbench/B = new(locate(3, 2, 1))
	B.steel_amt = steel
	B.wood_amt = wood
	B.spring_amt = springs
	return B

/proc/gun_probe_blueprints()
	. = 0
	for (var/obj/item/blueprint/gun/G in world)
		.++

/proc/gun_probe_clear()
	for (var/atom/movable/A in world)
		if (!istype(A, /obj/map_metadata))
			qdel(A)

/proc/gun_probe_run()
	var/obj/map_metadata/gun_code_tester/M = map
	M.probe_nodes = list("cartridge_ammo", "selfloading_firearms", "automatic_weapons")

	// A ready-made blueprint exports and reads back.
	var/obj/item/blueprint/gun/arisaka/A = new(locate(1, 1, 1))
	var/code = gun_blueprint_code(A)
	gun_assert(code == "C13GUN/2/Arisaka%20Type%2099/Rifle%20Wooden%20Stock/Bolt-Action/Internal%20Magazine/Long%20Rifle%20Barrel/a77x58/arisaka99", "the Arisaka blueprint exports [code]")
	var/list/G = gun_design_from_code(code)
	gun_assert(G && G["stock"] == "Rifle Wooden Stock" && G["receiver"] == "Bolt-Action" && G["caliber"] == "a77x58" && G["look"] == "arisaka99", "its code reads back")
	gun_assert(!gun_design_from_code("C13GUN/1/a/b/c"), "a short code is refused")
	gun_assert(!gun_design_from_code("C13SHIP/1/a/b/c/d/e/f/g"), "another kind is refused")
	qdel(A)

	// A whole design makes a blueprint and the first gun without coins.
	var/design = "C13GUN/1/Probe_Rifle/Rifle_Wooden_Stock/Bolt-Action/Internal_Magazine/Long_Rifle_Barrel/a792x57/kar98k"
	var/mob/living/human/H = gun_probe_smith()
	var/obj/structure/gunbench/B = gun_probe_bench()
	gun_assert(!H.l_hand && !H.r_hand && B.can_design(H), "the skilled smith can design with empty hands")
	var/obj/item/blueprint/gun/made = B.import_design_code(H, design)
	gun_assert(made && made.receiver_type == "Bolt-Action" && made.caliber == "a792x57" && made.custom_name == "Probe Rifle", "a known design imports as a blueprint")
	gun_assert(B.steel_amt == 100 - 17 && B.wood_amt == 100 - 7, "the bench spends what designing by hand spends ([B.steel_amt] steel, [B.wood_amt] wood)")
	gun_assert(B.spring_amt == 20 - 2, "a bolt-action rifle with an internal magazine takes 2 springs ([B.spring_amt] left)")
	gun_assert(!B.current_gun, "the bench is clear afterwards")
	gun_assert(gun_blueprint_code(made) == design, "the imported blueprint exports the same code")
	var/obj/item/weapon/gun/projectile/custom/first = locate() in get_turf(B)
	gun_assert(first && first.name == "Probe Rifle", "the first gun is still delivered")

	// With a look and a small coin stack, which must stay untouched.
	var/obj/item/stack/money/coins = new /obj/item/stack/money(H)
	coins.value = 1
	coins.amount = 10
	H.r_hand = coins
	made = B.import_design_code(H, "C13GUN/1/Looker/Rifle_Wooden_Stock/Bolt-Action/Internal_Magazine/Rifle_Barrel/a792x57/mosin")
	gun_assert(made && made.override_sprite == "mosin", "a look in the code is kept")
	gun_assert(!QDELETED(coins) && H.r_hand == coins && coins.amount == 10, "held coins are untouched")
	gun_probe_clear()

	// Parts beyond the gunsmith's people are refused, and nothing is spent.
	M.probe_nodes = list("cartridge_ammo")
	H = gun_probe_smith()
	B = gun_probe_bench()
	var/count = gun_probe_blueprints()
	gun_assert(!B.import_design_code(H, "C13GUN/1/Rifle/Steel_Stock/Dual_Selective_Fire/External_Magazine/Carbine_Barrel/a556x45/-"), "a stock from a later age is refused")
	gun_assert(!B.current_gun && B.steel_amt == 100 && gun_probe_blueprints() == count, "a refused import leaves the bench as it was")
	gun_assert(!B.import_design_code(H, "C13GUN/1/Rifle/Rifle_Wooden_Stock/Dual_Selective_Fire/Internal_Magazine/Rifle_Barrel/a556x45/-"), "a receiver from a later age is refused")
	gun_assert(!B.import_design_code(H, "C13GUN/1/Rifle/Rifle_Wooden_Stock/Bolt-Action/Internal_Magazine/Rifle_Barrel/a45/-"), "a caliber the receiver cannot take is refused")
	gun_assert(!B.import_design_code(H, "C13GUN/1/Rifle/Rifle_Wooden_Stock/Bolt-Action/Internal_Magazine/Rifle_Barrel/a792x57/ak47"), "a look the receiver does not have is refused")
	gun_assert(!B.import_design_code(H, "C13GUN/1/Rifle/Rifle_Wooden_Stock/Bolt-Action/Internal_Magazine/Rifle_Barrel/a792x57/kar98k"), "a look from a later age is refused")
	gun_assert(!B.current_gun, "every refusal clears the bench")
	gun_probe_clear()

	// The bench's own limits.
	M.probe_nodes = list("cartridge_ammo")
	design = "C13GUN/1/Probe_Rifle/Rifle_Wooden_Stock/Bolt-Action/Internal_Magazine/Long_Rifle_Barrel/a792x57/mosin"
	H = gun_probe_smith()
	B = gun_probe_bench()
	gun_assert(B.import_design_code(H, design), "the same rifle in an older look imports at the cartridge age")
	gun_probe_clear()
	H = gun_probe_smith()
	B = gun_probe_bench(2, 100)
	gun_assert(!B.import_design_code(H, design), "a bench without the steel refuses")
	gun_probe_clear()
	H = gun_probe_smith()
	B = gun_probe_bench(springs = 1)
	var/before = gun_probe_blueprints()
	gun_assert(!B.import_design_code(H, design), "a bench without the springs refuses")
	gun_assert(B.spring_amt == 1 && B.steel_amt == 100 && gun_probe_blueprints() == before, "a refused finish spends no springs, steel or blueprint")
	if (B.current_gun)
		B.bench_action(H, list("action" = "cancel"))
	var/obj/item/machine_part/spring/wooden = new(H)
	wooden.part_material = "wood"
	H.r_hand = wooden
	B.attackby(wooden, H)
	gun_assert(B.spring_amt == 1 && !QDELETED(wooden), "a wooden spring is not laid on the bench")
	var/obj/item/machine_part/spring/steel = new(H)
	steel.part_material = "steel"
	H.r_hand = steel
	B.attackby(steel, H)
	gun_assert(B.spring_amt == 2 && QDELETED(steel), "a steel spring is laid on the bench")
	H.r_hand = null
	gun_assert(B.import_design_code(H, design), "with 2 springs the bench finishes it")
	gun_assert(B.spring_amt == 0, "the springs are spent")
	H = gun_probe_smith(skill = 100)
	B = gun_probe_bench()
	gun_assert(!B.can_design(H), "an unskilled maker cannot design")

// A gunsmithed pistol still takes its magazine after region travel, which
// cannot carry its list of magazine types.
/proc/gun_probe_travelled_pistol()
	var/obj/item/weapon/gun/projectile/custom/P = new(locate(1, 1, 1))
	P.name = "Probe Pistol"
	P.stock_type = "Pistol Grip"
	P.receiver_type = "Semi-Auto (small)"
	P.feeding_type = "External Magazine"
	P.barrel_type = "Pistol Barrel"
	P.caliber = "a9x19"
	P.ammo_type = /obj/item/ammo_casing/a9x19
	P.step = 4
	P.finish()
	gun_assert(P.load_method == MAGAZINE && P.good_mags.Find(/obj/item/ammo_magazine/emptymagazine/pistol), "a finished pistol takes pistol magazines")
	var/kind = region_travel_generic_kind(P)
	gun_assert(kind, "the pistol can travel")
	var/obj/item/weapon/gun/projectile/custom/arrived = region_travel_make_generic(kind, locate(4, 4, 1))
	gun_assert(istype(arrived) && arrived.name == "Probe Pistol" && arrived.receiver_type == "Semi-Auto (small)", "the pistol arrives as itself")
	gun_assert(arrived.good_mags.Find(/obj/item/ammo_magazine/emptymagazine/pistol) && arrived.magazine_type == /obj/item/ammo_magazine/emptymagazine/pistol, "the arrived pistol still takes pistol magazines")
	var/mob/living/human/H = gun_probe_smith()
	// A smith-made magazine: an empty pistol magazine filled by hand.
	var/obj/item/ammo_magazine/emptymagazine/pistol/M = new(H)
	for (var/i in 1 to 3)
		M.attackby(new /obj/item/ammo_casing/a9x19(H), H)
	H.r_hand = M
	arrived.load_delay = 0
	arrived.load_ammo(M, H)
	gun_assert(arrived.ammo_magazine == M && M.loc == arrived, "the arrived pistol reloads with a filled pistol magazine")

// A gunsmithed rifle keeps its fire modes and the selected one after region
// travel, which cannot carry them, and a travelled pistol can still fire.
/proc/gun_probe_travelled_rifle()
	var/obj/item/weapon/gun/projectile/custom/R = new(locate(1, 1, 1))
	R.name = "Probe Rifle"
	R.stock_type = "Steel Stock"
	R.receiver_type = "Triple Selective Fire"
	R.feeding_type = "External Magazine"
	R.barrel_type = "Carbine Barrel"
	R.caliber = "a556x45"
	R.ammo_type = /obj/item/ammo_casing/a556x45
	R.step = 4
	R.finish()
	gun_assert(R.firemodes.len == 3, "a finished selective-fire rifle has three fire modes")
	R.switch_firemodes()
	R.switch_firemodes()
	gun_assert(R.sel_mode == 3 && R.full_auto, "the rifle is set to automatic")
	var/obj/item/weapon/gun/projectile/custom/arrived = region_travel_make_generic(region_travel_generic_kind(R), locate(4, 4, 1))
	gun_assert(istype(arrived) && arrived.firemodes.len == 3, "the arrived rifle still has its three fire modes")
	var/datum/firemode/F = arrived.firemodes[arrived.sel_mode]
	gun_assert(istype(F) && F.name == "automatic" && F.burst_delay == 1.2 && arrived.full_auto, "the arrived rifle is still set to automatic")
	var/obj/item/weapon/gun/projectile/custom/P = null
	for (var/obj/item/weapon/gun/projectile/custom/G in world)
		if (G.receiver_type == "Semi-Auto (small)" && G.loc != locate(1, 1, 1))
			P = G
	gun_assert(P && P.receiver_type == "Semi-Auto (small)" && P.firemodes.len == 1 && istype(P.firemodes[1], /datum/firemode), "the arrived pistol has a fire mode to fire with")

/world/New()
	OpenPort("none")
	sleep(1)
	var/result = "FAIL"
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.nanomanager = new /datum/nanomanager
		map = new /obj/map_metadata/gun_code_tester
		gun_probe_run()
		gun_probe_clear()
		gun_probe_travelled_pistol()
		gun_probe_travelled_rifle()
		result = "PASS: gun blueprint codes"
	catch (var/exception/E)
		world.log << "GUN FAIL: [E] at [E.file]:[E.line]"
	world.log << "GUN CHECKS: [gun_probe_checks]"
	text2file(result, "result.txt")
	del(world)
