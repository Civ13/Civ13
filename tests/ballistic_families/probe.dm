// Ballistic armour families (ballistic_families.dm) on a synthetic 6x4x1 world.
/obj/map_metadata/ballistic_fixture/New()
	return
/proc/ballistic_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "ballistic_result.txt")
		del(world)
		sleep(1)
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf
/world/Topic(T, addr, master, key)
	return "Ballistic fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "ballistic_result.txt")
	del(world)
	sleep(1)
/world/New()
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	makeDatumRefLists()
	map = new /obj/map_metadata/ballistic_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	// Craft needs: leather lamellar from leather lames, metal from any metal lames, both laced.

	// The bullet key.
	ballistic_check(gun_armor_key(BULLET_RIFLE) == "gun:rifle" && gun_armor_kind("gun:rifle") == BULLET_RIFLE && !gun_armor_kind("gun"), "bullets check gun:<kind>")

	// Soft armour: strong against pistols, shot and fragments, weak against rifles.
	var/turf/T = locate(3,2,1)
	var/obj/item/clothing/accessory/armor/coldwar/pasgt/vest = new(T)
	ballistic_check(vest.armor_value("gun") == 52, "the plain gun rating is unchanged ([vest.armor_value("gun")])")
	ballistic_check(vest.armor_value(gun_armor_key(BULLET_PISTOL)) == 62 && vest.armor_value(gun_armor_key(BULLET_RIFLE)) == 21 && vest.armor_value(gun_armor_key(BULLET_FRAGMENT)) == 78, "a kevlar vest stops pistols and fragments, not rifles ([vest.armor_value(gun_armor_key(BULLET_PISTOL))]/[vest.armor_value(gun_armor_key(BULLET_RIFLE))]/[vest.armor_value(gun_armor_key(BULLET_FRAGMENT))])")

	// Ceramic: best against rifles, weaker against fragments.
	var/obj/item/clothing/accessory/armor/nomads/pcarriertan/carrier = new(T)
	ballistic_check(carrier.armor_value(gun_armor_key(BULLET_RIFLE)) == 87 && carrier.armor_value(gun_armor_key(BULLET_FRAGMENT)) == 61, "a plate carrier stops rifles best ([carrier.armor_value(gun_armor_key(BULLET_RIFLE))]/[carrier.armor_value(gun_armor_key(BULLET_FRAGMENT))])")
	var/obj/item/weapon/armorplates/plate = new(T)
	plate.protection = 40
	ballistic_check(plate.plate_protection(gun_armor_key(BULLET_RIFLE)) == 46 && plate.plate_protection("melee") == 40 && plate.plate_protection("bomb") == 0, "a loose plate is ceramic")

	// Steel: plate armour is hard metal.
	var/obj/item/clothing/suit/armor/proof_cuirass/cuirass = new(T)
	ballistic_check(cuirass.get_ballistic_family() == BALLISTIC_HARD && cuirass.armor_value(gun_armor_key(BULLET_BALL)) == 36 && cuirass.armor_value(gun_armor_key(BULLET_RIFLE)) == 24, "a proof cuirass is steel: proofed against balls, weaker against rifles")

	// Pre-modern armour turns some shot and fragments, from its tier; not balls.
	var/obj/item/clothing/suit/armor/medieval/chainmail/mail = new(T)
	ballistic_check(mail.armor_value(gun_armor_key(BULLET_SHOT)) == 22 && mail.armor_value(gun_armor_key(BULLET_FRAGMENT)) == 28 && mail.armor_value(gun_armor_key(BULLET_BALL)) == 7, "mail turns shot and fragments but not a musket ball ([mail.armor_value(gun_armor_key(BULLET_SHOT))]/[mail.armor_value(gun_armor_key(BULLET_FRAGMENT))]/[mail.armor_value(gun_armor_key(BULLET_BALL))])")

	// On a body: the impact reads the kind, ceramic cracks, stopped rounds bruise.
	var/mob/living/human/H = new(T)
	var/obj/item/clothing/suit/police/soft = new(T)
	H.equip_to_slot_or_del(soft, slot_wear_suit)
	ballistic_check(H.wear_suit == soft, "the soft vest is worn")
	var/obj/item/projectile/bullet/pistol/a9x19/pistol = new(T)
	var/obj/item/projectile/bullet/rifle/a762x54/rifle = new(T)
	var/datum/projectile_impact/pistol_hit = H.resolve_projectile_impact(pistol, "chest")
	var/datum/projectile_impact/rifle_hit = H.resolve_projectile_impact(rifle, "chest")
	ballistic_check(pistol_hit.armor > rifle_hit.armor, "a soft vest counts for more against a pistol than a rifle ([pistol_hit.armor] vs [rifle_hit.armor])")
	ballistic_check(H.zone_ballistic_family(H.get_organ("chest"), BULLET_RIFLE) == BALLISTIC_SOFT, "the chest is covered by soft armour")
	ballistic_check(H.ballistic_crack_wear(rifle, "chest", 1) == 1, "soft armour does not crack")
	soft.ballistic_family = BALLISTIC_CERAMIC
	ballistic_check(H.ballistic_crack_wear(rifle, "chest", 1) == 4 && H.ballistic_crack_wear(pistol, "chest", 1) == 1, "ceramic cracks under rifle rounds only")
	soft.ballistic_family = BALLISTIC_SOFT
	var/before = H.getBruteLoss()
	ballistic_check(H.ballistic_bruise(rifle, "chest", 60) && H.getBruteLoss() > before, "a stopped round bruises through soft armour")

	text2file("PASS: ballistic armour counts by bullet kind", "ballistic_result.txt")
	del(world)
