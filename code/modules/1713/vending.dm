/*
Vending Apparel/Weapon racks, used for maps, put your structures defines here.
*/
///
/*
///// General - Vendor - Pirates.
* Naval [1713]
* Skullisland [1713]
* robusta_pir [maps\special]
/////
*/

/obj/structure/vending/piratesapparel
	name = "Pirate clothes rack"
	desc = "Basic wear for pirates soldiers."
	icon_state = "apparel_pirates"
	products = list(
		/obj/item/clothing/suit/storage/jacket/piratejacket1 = 15,
		/obj/item/clothing/suit/storage/jacket/piratejacket3 = 15,
		/obj/item/clothing/suit/storage/jacket/piratejacket4 = 15,
		/obj/item/clothing/under/pirate1 = 15,
		/obj/item/clothing/under/pirate2 = 15,
		/obj/item/clothing/under/pirate3 = 15,
		/obj/item/clothing/under/pirate4 = 15,
		/obj/item/clothing/under/pirate5 = 15,
		/obj/item/clothing/head/piratebandana1 = 25,
	)

/*
///// Musket vendors [racks] - General
MAPS (including, but not up to);
[1713 maps.]
* Bridge 
* Fields 
* Colony 
* Naval 
* Robusta

*/

/obj/structure/vending/muskets
	name = "Musket rack"
	desc = "A rack of war muskets."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/musket = 15,
	)

/obj/structure/vending/muskets/small
	name = "musket rack"
	desc = "A rack of war muskets."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/musket = 5,
	)

/obj/structure/vending/muskets/english
	name = "English musket rack"
	desc = "A rack of war muskets."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/brownbess = 15,
	)

/obj/structure/vending/muskets/french
	name = "French musket rack"
	desc = "A rack of smoothbore charleville muskets."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/charleville = 15,
	)

/obj/structure/vending/muskets/spanish
	name = "Spanish musket rack"
	desc = "A rack of smoothbore M1752 muskets."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/m1752 = 15,
	)

/obj/structure/vending/muskets/portuguese
	name = "Portuguese musket rack"
	desc = "A rack of smoothbore Portuguese muskets."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/m1752 = 15,
	)

/obj/structure/vending/flintlock
	name = "Flintlock weapon rack"
	desc = "An assorted rack of flintlock weapons."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/musketoon = 5,
		/obj/item/weapon/gun/projectile/flintlock/pistol = 5,
		/obj/item/weapon/gun/projectile/flintlock/blunderbuss = 5,

	)

/*
///// general vendor [Cap-n-Ball].
* Missionary Ridge [1873]
*/

/obj/structure/vending/capnball
	name = "Cap-n-Ball weapon rack"
	desc = "An assorted rack of Cap-n-Ball weapons."
	icon_state = "apparel_rifles"
	products = list(
		/obj/item/weapon/gun/projectile/flintlock/springfield = 15,
		/obj/item/weapon/gun/projectile/flintlock/springfield1795 = 5,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/weapon/material/shovel/trench = 15,
	)

/*
///// Confederate & Union apparel - vendors.
* Missionary Ridge [Confederate /v.s/ Union]
*/

/obj/structure/vending/confederate_apparel
	name = "confederate apparel rack"
	desc = "An assorted rack of confederate apparel."
	icon_state = "apparel_confed"
	products = list(
		/obj/item/clothing/head/confederatecap = 15,
		/obj/item/clothing/under/confederate_uniform/grey = 15,
		/obj/item/clothing/under/confederate_uniform/grey_blue = 15,
		/obj/item/clothing/head/confederatehat = 5,
		/obj/item/clothing/accessory/storage/webbing/civil_war = 15,
	)

/obj/structure/vending/union_apparel
	name = "union apparel rack"
	desc = "An assorted rack of union apparel."
	icon_state = "apparel_japan"
	products = list(
		/obj/item/clothing/head/unioncap = 15,
		/obj/item/clothing/under/union_uniform = 15,
		/obj/item/clothing/head/unionhat = 5,
		/obj/item/clothing/head/unionhatlight = 5,
		/obj/item/clothing/accessory/storage/webbing/civil_war = 15,
	)

/*
///// British apparel - Royal Navy sailor - vendor.
MAPS:
* Skull Island [1713]
* Supply_raid [1713]
* robusta_pir [maps\special]

*/


/obj/structure/vending/britishapparel
	name = "Royal Navy sailor clothes rack"
	desc = "Basic wear for sailors of the Royal Navy."
	icon_state = "apparel_british"
	products = list(
		/obj/item/clothing/under/british_sailor1 = 15,
		/obj/item/clothing/under/british_sailor2 = 15,
		/obj/item/clothing/under/british_sailor3 = 15,
		/obj/item/clothing/under/british_sailor4 = 15,
		/obj/item/clothing/head/tarred_hat = 25,
		/obj/item/clothing/accessory/armband/british_scarf = 25,
	)

//	idle_power_usage = 0

/*
///// Russian Weapon Vendor
*/

/obj/structure/vending/rusweapons
	name = "Russian Weapon rack"
	desc = "A rack of war equipment."
	icon_state = "equipment_russia"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/mosin = 15,
		/obj/item/ammo_magazine/mosin = 50,
		/obj/item/ammo_magazine/mosinbox = 10,
		/obj/item/weapon/attachment/bayonet = 25,
	)

/*
///////// Rednikov [NOT AOTD], Drug_Bust.
** Weapons
* Apparel
*/

/obj/structure/vending/rednikovweapons
	name = "Rednikov Weapon rack"
	desc = "A rack of Mafia equipment."
	icon_state = "weapons_sof"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/ak47/akms = 8,
		/obj/item/weapon/gun/projectile/submachinegun/uzi = 12,
		/obj/item/weapon/gun/projectile/submachinegun/tec9 = 10,
		/obj/item/ammo_magazine/ak47 = 35,
		/obj/item/ammo_magazine/ak74 = 15,
		/obj/item/ammo_magazine/uzi = 40,
		/obj/item/ammo_magazine/tec9 = 40,
		/obj/item/weapon/material/kitchen/utensil/knife/military = 10,
	)

/obj/structure/vending/rednikovapparel
	name = "Rednikov apparel rack"
	desc = "Basic wear for the Rednikov Mafia."
	icon_state = "apparel_sof"
	products = list(
		/obj/item/clothing/under/expensive/red = 40,
		/obj/item/clothing/head/helmet/ww2/soviet = 20,
		/obj/item/clothing/head/helmet/modern/pasgt = 10,
		/obj/item/clothing/accessory/armor/modern/plate = 10,
		/obj/item/clothing/accessory/armor/coldwar/plates/interceptor = 15,
		/obj/item/weapon/armorplates = 30,
		/obj/item/clothing/accessory/armband = 40,
	)

/*
///////// WW1 [french, germany, britain.] - Vendors
** Weapons
* Apparel

*/

/obj/structure/vending/ww1gerweapons
	name = "German rifle rack"
	desc = "A rack of rifles and ammunition."
	icon_state = "modern_german"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/gewehr98 = 15,
		/obj/item/ammo_magazine/gewehr98 = 50,
		/obj/item/ammo_magazine/mauser = 20,
		/obj/item/weapon/attachment/bayonet = 25,
	)

/obj/structure/vending/ww1britweapons
	name = "British rifle rack"
	desc = "A rack of rifles and ammunition."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/enfield = 15,
		/obj/item/ammo_magazine/enfield = 50,
		/obj/item/ammo_magazine/c455 = 20,
		/obj/item/weapon/attachment/bayonet = 25,
	)

/obj/structure/vending/ww1frenchweapons
	name = "French rifle rack"
	desc = "A rack of rifles and ammunition."
	icon_state = "modern_france"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/lebel = 15,
		/obj/item/ammo_magazine/c8x50 = 20,
		/obj/item/ammo_magazine/c8x50_3clip = 30,
		/obj/item/ammo_magazine/c8x27 = 20,
		/obj/item/weapon/attachment/bayonet = 25,
	)

/obj/structure/vending/ww1frenchapparel
	name = "French Army apparel rack"
	desc = "Basic wear for soldiers of the French Army."
	icon_state = "apparel_france"
	products = list(
		/obj/item/clothing/shoes/leatherboots = 15,
		/obj/item/clothing/under/ww1/french = 15,
		/obj/item/clothing/suit/storage/coat/frenchcoat = 15,
		/obj/item/clothing/head/ww/frenchcap = 15,
		/obj/item/clothing/accessory/storage/webbing/ww1/french = 15,
		/obj/item/clothing/head/helmet/ww/adrian = 15,
		/obj/item/clothing/mask/gas/french = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/french = 50,
	)

/obj/structure/vending/ww1britapparel
	name = "British Army apparel rack"
	desc = "Basic wear for soldiers of the Royal Army."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/leatherboots = 15,
		/obj/item/clothing/under/ww1/british = 15,
		/obj/item/clothing/suit/storage/coat/britishcoat = 15,
		/obj/item/clothing/head/ww/britishcap = 15,
		/obj/item/clothing/accessory/storage/webbing/ww1/british = 15,
		/obj/item/clothing/head/helmet/ww/mk1brodieag = 15,
		/obj/item/clothing/head/helmet/ww/mk1brodiedeb = 15,
		/obj/item/clothing/mask/gas/british = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/german = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/british = 50,
	)

/obj/structure/vending/ww1gerapparel
	name = "German Army apparel rack"
	desc = "Basic wear for soldiers of the Imperial German Army."
	icon_state = "apparel_german2"
	products = list(
		/obj/item/clothing/shoes/blackboots = 15,
		/obj/item/clothing/under/ww1/german = 15,
		/obj/item/clothing/suit/storage/coat/germcoat = 15,
		/obj/item/clothing/head/ww/germcap = 15,
		/obj/item/clothing/accessory/storage/webbing/ww1/german = 15,
		/obj/item/clothing/head/helmet/ww/stahlhelm = 15,
		/obj/item/clothing/head/helmet/modern/pickelhaube = 15,
		/obj/item/clothing/mask/gas/german = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/german = 50,
	)

/*
///////// Japanese -/- General weapons and apparel vendors. Imperial Japanese Army (IJA)
*/

/obj/structure/vending/japweapons
	name = "Japanese Weapon rack"
	desc = "A rack of war equipment."
	icon_state = "equipment_japan"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/arisaka30 = 15,
		/obj/item/ammo_magazine/arisakabox = 10,
		/obj/item/ammo_magazine/arisaka = 50,
		/obj/item/weapon/attachment/bayonet = 15,

	)

/obj/structure/vending/japaneseapparel
	name = "Imperial Japanese Army apparel rack"
	desc = "Basic wear for soldiers of the Imperial Japanese Army."
	icon_state = "apparel_japan"
	products = list(
		/obj/item/clothing/shoes/japboots = 15,
		/obj/item/clothing/under/japuni = 15,
		/obj/item/clothing/suit/storage/coat/japcoat = 15,
		/obj/item/clothing/suit/storage/coat/japcoat2 = 15,
		/obj/item/clothing/suit/armor/japmisc/japvest = 5,
		/obj/item/clothing/head/japcap = 15,
		/obj/item/clothing/head/japcap2 = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/japanese = 50,
	)

/*
///////// Chinese -/- Equipment, apparel. --- KOREAN WAR, GENERAL.
// Korean War (Korean War, 1950-1953 war between North and South Korea).
*/

/obj/structure/vending/chineseweapons
	name = "Chinese Weapon rack"
	desc = "A rack of war equipment."
	icon_state = "equipment_japan"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/gewehr98/karabiner98k/chinese = 15,
		/obj/item/ammo_magazine/gewehr98box = 10,
		/obj/item/ammo_magazine/gewehr98 = 50,
		/obj/item/weapon/attachment/bayonet = 15,
	)

/obj/structure/vending/chineseweapons_korean_war
	name = "Chinese Weapon rack"
	desc = "A rack of war equipment."
	icon_state = "equipment_japan"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/gewehr98/karabiner98k/chinese = 15,
		/obj/item/ammo_magazine/gewehr98box = 10,
		/obj/item/ammo_magazine/gewehr98 = 50,
		/obj/item/ammo_magazine/c762x25_ppsh = 15,
		/obj/item/ammo_magazine/dp = 15,
		/obj/item/ammo_magazine/mauser = 10,
		/obj/item/weapon/attachment/bayonet = 15,
	)
/obj/structure/vending/chineseapparel_korean_war
	name = "Chinese apparel rack"
	desc = "Basic wear for soldiers of the People's Liberation Army."
	icon_state = "apparel_china"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots = 15,
		/obj/item/clothing/under/chinese_winter = 15,
		/obj/item/clothing/suit/storage/coat/chinese = 15,
		/obj/item/clothing/head/chinese_ushanka = 15,
		/obj/item/clothing/head/ww2/chicap = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/clothing/accessory/storage/webbing/ww1/leather = 30,
	)

/obj/structure/vending/chineseapparel
	name = "Chinese apparel rack"
	desc = "Basic wear for soldiers of the Chinese Army."
	icon_state = "apparel_china"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots = 15,
		/obj/item/clothing/under/ww2/chiuni = 15,
		/obj/item/clothing/under/ww2/chiuni2 = 15,
		/obj/item/clothing/under/ww2/german = 15,
		/obj/item/clothing/head/ww2/chicap = 15,
		/obj/item/clothing/head/ww2/chicap2 = 15,
		/obj/item/clothing/head/ww2/german_fieldcap = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/clothing/accessory/storage/webbing/ww1/leather = 30,
	)

/obj/structure/vending/chineseapparel/early
	name = "Chinese apparel rack"
	desc = "Basic wear for soldiers of the Chinese Army."
	icon_state = "apparel_china"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots = 15,
		/obj/item/clothing/under/ww2/chiuni = 15,
		/obj/item/clothing/under/ww2/chiuni2 = 15,
		/obj/item/clothing/head/ww2/chicap = 15,
		/obj/item/clothing/head/ww2/chicap2 = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/clothing/accessory/storage/webbing/ww1/leather = 30,
	)

/*
///////// General US, Japanese apparel and weapons/equipment vendors.
*//**/
// WW2, (WW2, 1939, 1945) 
// Korean War (Korean War, 1950-1953 war between North and South Korea).
//**/

/obj/structure/vending/usa_apparel_ww2
	name = "US Army apparel rack"
	desc = "Basic wear for soldiers of the US Army."
	icon_state = "apparel_usa"
	products = list(
		/obj/item/clothing/shoes/jackboots = 15,
		/obj/item/clothing/under/ww2/us = 15,
		/obj/item/clothing/under/ww2/us_shirtless = 15,
		/obj/item/clothing/head/helmet/ww2/usm1camogreen = 5,
		/obj/item/clothing/head/helmet/ww2/usgreennet = 5,
		/obj/item/clothing/head/helmet/ww2/ustannet = 5,
		/obj/item/clothing/head/helmet/ww2/usm1 = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/us = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american = 50,
		/obj/item/clothing/accessory/storage/webbing/us_ww2 = 20,
	)

/obj/structure/vending/usa_apparel_korean_war
	name = "US Army apparel rack"
	desc = "Basic wear for soldiers of the US Army."
	icon_state = "apparel_usa"
	products = list(
		/obj/item/clothing/shoes/jackboots = 15,
		/obj/item/clothing/under/us_uni_korean = 15,
		/obj/item/clothing/head/helmet/korean/usgreennet = 5,
		/obj/item/clothing/head/helmet/korean/ustannet = 5,
		/obj/item/clothing/head/helmet/korean/usm1 = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american = 50,
		/obj/item/clothing/accessory/storage/webbing/us_ww2 = 20,
	)

/obj/structure/vending/usa_equipment_ww2
	name = "US Army equipment rack"
	desc = "Basic gear for soldiers of the US Army."
	icon_state = "equipment_usa"
	products = list(
		/obj/item/weapon/gun/projectile/semiautomatic/m1garand = 15,
		/obj/item/weapon/attachment/bayonet = 20,
		/obj/item/ammo_magazine/garand = 50,
		/obj/item/ammo_magazine/springfield = 40,
		/obj/item/ammo_magazine/bar = 15,
		/obj/item/ammo_magazine/browning = 2,
		/obj/item/ammo_magazine/m3006box = 10,
		/obj/item/ammo_magazine/thompson = 15,
		/obj/item/ammo_magazine/m1911 = 10,
		/obj/item/ammo_magazine/a45acpbox = 10,
		/obj/item/ammo_magazine/m1carbine/box = 10,
	)

/obj/structure/vending/japaneseapparel_ww2
	name = "Imperial Japanese Army apparel rack"
	desc = "Basic wear for soldiers of the Imperial Japanese Army."
	icon_state = "apparel_japan_ww2"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots/jap_ww2 = 15,
		/obj/item/clothing/under/ww2/japuni = 15,
		/obj/item/clothing/suit/storage/coat/ww2/japcoat = 15,
		/obj/item/clothing/head/ww2/japcap = 15,
		/obj/item/havelock = 40,
		/obj/item/puttees = 40,
		/obj/item/clothing/head/helmet/ww2/japhelm = 15,
		/obj/item/clothing/head/ww2/jap_headband = 10,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/japflashlight = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/jap = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/japanese = 50,
	)

/obj/structure/vending/japaneseapparel_ww2_snlf
	name = "Imperial Japanese Army apparel rack"
	desc = "Basic wear for soldiers of the Imperial Japanese Special Navy Landing Force."
	icon_state = "apparel_japan_ww2"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots/jap_ww2/navy = 15,
		/obj/item/clothing/under/ww2/japuni_snlf = 15,
		/obj/item/clothing/head/ww2/japcap_snlf = 15,
		/obj/item/clothing/head/helmet/ww2/japhelm_snlf = 15,
		/obj/item/clothing/head/ww2/jap_headband = 10,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/flashlight/japflashlight = 15,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/jap = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/japanese = 50,
		/obj/item/havelock = 40,
		/obj/item/puttees = 40,
	)

/obj/structure/vending/japaneseapparel_ww2_navy
	name = "Imperial Japanese Navy apparel rack"
	desc = "Basic wear for soldiers of the Imperial Japanese Navy."
	icon_state = "apparel_japan_ww2"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots/jap_ww2/navy = 15,
		/obj/item/clothing/under/ww2/japuni_snlf = 15,
		/obj/item/clothing/head/ww2/japcap_snlf = 15,
		/obj/item/clothing/under/ww2/japuni_navy = 15,
		/obj/item/clothing/head/ww2/japcap_navy_cap = 15,
		/obj/item/clothing/head/helmet/ww2/japhelm_snlf = 15,
		/obj/item/clothing/head/ww2/jap_headband = 10,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/flashlight/japflashlight = 15,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/jap = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/japanese = 50,
	)

/obj/structure/vending/japweapons_ww2
	name = "Japanese Weapon rack"
	desc = "A rack of war equipment."
	icon_state = "equipment_japan"

/obj/structure/vending/japweapons_ww2/New() // Different products for different maps.
	..()
	if (map && (map.ID == MAP_NANKOU || map.ID == MAP_NANJING))
		products = list(
			/obj/item/weapon/gun/projectile/boltaction/arisaka38 = 15,
			/obj/item/ammo_magazine/arisakabox = 5,
			/obj/item/ammo_magazine/arisaka = 50,
			/obj/item/weapon/attachment/bayonet = 15,
		)
	else
		products = list(
			/obj/item/weapon/gun/projectile/boltaction/arisaka38 = 15,
			/obj/item/weapon/gun/projectile/boltaction/arisaka99 = 5,
			/obj/item/ammo_magazine/arisakabox = 5,
			/obj/item/ammo_magazine/arisaka = 50,
			/obj/item/ammo_magazine/arisaka99 = 40,
			/obj/item/weapon/attachment/bayonet = 15,
		)

/*
///////// Yakuza -/- Alleyway apparel and equipment vendors.
*/

/obj/structure/vending/yakuza
	name = "Yakuza apparel rack"
	desc = "Basic clothing for the Yakuza."
	icon_state = "apparel_german2"
	products = list(
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/clothing/shoes/laceup = 15,
		/obj/item/clothing/under/modern2 = 15,
		/obj/item/clothing/head/fedora = 15,
		/obj/item/clothing/mask/balaclava = 15,
		/obj/item/clothing/suit/storage/jacket/charcoal_suit = 15,
		/obj/item/clothing/suit/storage/jacket/black_suit = 10,
		/obj/item/clothing/suit/storage/jacket/blackvest = 10,
	)

/obj/structure/vending/yakuza/equipment
	name = "Yakuza equipment rack"
	desc = "Basic gear for the Yakuza."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/m1911 = 14,
		/obj/item/ammo_magazine/luger = 10,
		/obj/item/ammo_magazine/walther = 10,
		/obj/item/ammo_magazine/makarov = 10,
		/obj/item/ammo_magazine/c8mmnambu = 10,
		/obj/item/ammo_magazine/type100 = 4,
		/obj/item/ammo_magazine/mosin = 4,
		/obj/item/ammo_magazine/shellbox/slug = 2,
		/obj/item/ammo_magazine/shellbox = 2,
		/obj/item/ammo_magazine/c32 = 5,
		/obj/item/ammo_magazine/c762x38mmR = 5,
		/obj/item/ammo_magazine/c9mm_jap_revolver = 5,
		/obj/item/ammo_magazine/c44magnum = 2,
		/obj/item/ammo_magazine/p220 = 4,
		/obj/item/weapon/material/kitchen/utensil/knife/tanto = 15,
		/obj/item/ammo_magazine/emptyspeedloader = 20,
	)

/*
///////// General - Russian Army vendor
*/

/obj/structure/vending/russianapparel
	name = "Russian Army apparel rack"
	desc = "Basic wear for russian soldiers."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots = 15,
		/obj/item/clothing/under/rusuni = 15,
		/obj/item/clothing/suit/storage/coat/ruscoat = 15,
		/obj/item/clothing/head/ruscap = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian = 50,
	)

/*
///////// SOF vendors - / MAPS; hostages, arab_town. / -
*/

/obj/structure/vending/sofapparel
	name = "SOF apparel rack"
	desc = "Basic wear for U.S. Special Operations Forces."
	icon_state = "apparel_sof"
	products = list(
		/obj/item/clothing/shoes/jackboots = 15,
		/obj/item/clothing/head/jungle_hat/khaki = 15,
		/obj/item/clothing/gloves/fingerless = 15,
		/obj/item/weapon/storage/belt/largepouches = 15,
		/obj/item/weapon/storage/belt/smallpouches = 15,
		/obj/item/flashlight/flashlight = 15,
		/obj/item/clothing/under/us_uni/us_camo_woodland = 15,
		/obj/item/clothing/under/us_uni/us_camo_dcu = 15,
		/obj/item/clothing/under/us_uni/us_camo_ucp = 15,
		/obj/item/clothing/under/us_uni/us_camo_ocp = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american = 30,
		/obj/item/clothing/accessory/armor/coldwar/plates/interceptor = 10,
		/obj/item/clothing/accessory/armor/coldwar/plates/interceptor/ucp = 10,
		/obj/item/clothing/accessory/armor/coldwar/plates/interceptor/ocp = 10,
		/obj/item/weapon/armorplates = 15,
		/obj/item/clothing/accessory/armor/knee_protections = 15,
		/obj/item/clothing/accessory/armor/elbow_protections = 15,
		/obj/item/clothing/head/helmet/modern/lwh = 15,
		/obj/item/clothing/head/helmet/modern/lwh/black = 15,
		/obj/item/clothing/head/jungle_hat/khaki = 15,
		/obj/item/clothing/mask/balaclava = 15,
		/obj/item/clothing/glasses/nvg = 15,
		/obj/item/clothing/glasses/thermal = 10,
	)

/obj/structure/vending/sofweapons
	name = "SOF weapons rack"
	desc = "Weapons for U.S. Special Operations Forces."
	icon_state = "weapons_sof"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/m16/m16a4 = 15,
		/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4mws = 15,
		/obj/item/weapon/gun/projectile/submachinegun/m14 = 15,
		/obj/item/weapon/gun/projectile/submachinegun/scarl = 15,
		/obj/item/weapon/gun/projectile/submachinegun/scarh = 15,
		/obj/item/weapon/gun/projectile/submachinegun/hk417 = 15,
		/obj/item/weapon/gun/projectile/pistol/m1911 = 15,
		/obj/item/weapon/gun/projectile/pistol/m9beretta = 15,
		/obj/item/weapon/grenade/smokebomb/m18smoke = 15,
		/obj/item/weapon/grenade/coldwar/m67 = 15,
		/obj/item/weapon/grenade/coldwar/nonfrag/m26 = 15,
		/obj/item/weapon/grenade/flashbang/m84 = 15,
		/obj/item/weapon/grenade/incendiary/anm14 = 15,
		/obj/item/weapon/plastique/c4 = 6,
		/obj/item/weapon/attachment/bayonet = 15,
	)

obj/structure/vending/sofammo
	name = "SOF ammunition crates"
	desc = "ammunition and attachments for U.S. Special Operations Forces."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/m16 = 50,
		/obj/item/ammo_magazine/m14 = 50,
		/obj/item/ammo_magazine/hk = 20,
		/obj/item/ammo_magazine/scarh = 20,
		/obj/item/ammo_magazine/m1911 = 50,
		/obj/item/ammo_magazine/m9beretta = 50,
		/obj/item/weapon/attachment/scope/adjustable/sniper_scope = 15,
		/obj/item/weapon/attachment/scope/adjustable/sniper_scope/acog = 15,
		/obj/item/weapon/attachment/scope/adjustable/advanced/reddot = 15,
		/obj/item/weapon/attachment/scope/adjustable/advanced/holographic = 15,
		/obj/item/weapon/attachment/under/laser = 15,
		/obj/item/weapon/attachment/under/foregrip = 15,
	)

/*
///////// general apparel vendors - / Red Army, Wehrmacht, SS(German), SS_officer rack / -
*/


/obj/structure/vending/sovietapparel
	name = "Red Army apparel rack"
	desc = "Basic wear for russian soldiers."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots = 15,
		/obj/item/clothing/under/ww2/soviet = 15,
		/obj/item/clothing/suit/storage/coat/ww2/soviet = 15,
		/obj/item/clothing/head/ww2/sov_pilotka = 15,
		/obj/item/clothing/head/ww2/sov_ushanka = 10,
		/obj/item/clothing/head/helmet/ww2/soviet = 15,
		/obj/item/clothing/accessory/storage/webbing/ww1/leather = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/rus = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian = 50,
		/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars = 1,
		/obj/item/weapon/compass = 1,
	)

/obj/structure/vending/wehrmachtapparel
	name = "Wehrmacht apparel rack"
	desc = "Basic wear for german soldiers."
	icon_state = "apparel_german"
	products = list(
		/obj/item/clothing/shoes/jackboots = 15,
		/obj/item/clothing/under/ww2/german = 15,
		/obj/item/clothing/suit/storage/coat/ww2/german = 15,
		/obj/item/clothing/head/ww2/german_fieldcap = 15,
		/obj/item/clothing/head/helmet/ww2/gerhelm = 15,
		/obj/item/clothing/accessory/storage/webbing/ww1/german = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/german = 50,
		/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars = 1,
		/obj/item/weapon/compass = 1,
	)

/obj/structure/vending/ssapparel
	name = "SS apparel rack"
	desc = "Basic wear for SS soldiers."
	icon_state = "apparel_german"
	products = list(
		/obj/item/clothing/shoes/jackboots = 15,
		/obj/item/clothing/under/ww2/german_ss = 15,
		/obj/item/clothing/suit/storage/coat/ww2/ss_parka = 15,
		/obj/item/clothing/head/ww2/german_fieldcap = 15,
		/obj/item/clothing/head/helmet/ww2/ss/dark = 15,
		/obj/item/clothing/accessory/storage/webbing/ww1/german = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/german = 50,
		/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars = 2,
		/obj/item/weapon/compass = 1,
	)

/obj/structure/vending/ss_officerapparel
	name = "SS Officer apparel rack"
	desc = "Basic wear for SS Officers."
	icon_state = "apparel_german"
	products = list(
		/obj/item/clothing/shoes/jackboots = 10,
		/obj/item/clothing/under/ww2/german_ss_officer = 10,
		/obj/item/clothing/suit/storage/coat/ww2/german_officer = 10,
		/obj/item/clothing/head/ww2/ss_cap = 10,
		/obj/item/clothing/head/helmet/ww2/ss/dark = 10,
		/obj/item/clothing/accessory/storage/webbing/ww1/german = 10,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 10,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/german = 20,
		/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars = 2,
		/obj/item/weapon/compass = 2,
	)

/*
///////// general rifle vendors - / Wehrmacht, SS(German), Soviet(Russian) / -
*/

/obj/structure/vending/wehrmachtweapons
	name = "Wehrmacht rifle rack"
	desc = "A rack of war equipment."
	icon_state = "modern_german"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/gewehr98/karabiner98k = 15,
		/obj/item/weapon/attachment/bayonet = 25,
	)

/obj/structure/vending/ss_weaponsassault
	name = "SS Attack Weapons rack"
	desc = "A rack of war equipment."
	icon_state = "modern_german"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/gewehr98/karabiner98k = 15,
		/obj/item/weapon/gun/projectile/automatic/manual/mg34 = 5,
		/obj/item/weapon/gun/projectile/semiautomatic/g41 = 15,
		/obj/item/weapon/gun/projectile/semiautomatic/g43 = 5,
		/obj/item/weapon/gun/projectile/submachinegun/mp40 = 2,
		/obj/item/weapon/gun/launcher/rocket/single_shot/panzerfaust = 3,
		/obj/item/weapon/grenade/smokebomb = 2,
		/obj/item/weapon/grenade/ww2/stg1924 = 5,
		/obj/item/weapon/grenade/antitank/stg24_bundle = 3,
		/obj/item/weapon/attachment/bayonet = 25,
	)

/obj/structure/vending/ss_weaponsassaultlatewar
	name = "SS Attack Weapons rack"
	desc = "A rack of Deadly war equipment."
	icon_state = "modern_german"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/gewehr98/karabiner98k = 15,
		/obj/item/weapon/gun/projectile/automatic/manual/mg34 = 2,
		/obj/item/weapon/gun/projectile/semiautomatic/g41 = 5,
		/obj/item/weapon/gun/projectile/semiautomatic/g43 = 5,
		/obj/item/weapon/gun/projectile/submachinegun/mp40 = 5,
		/obj/item/weapon/gun/projectile/submachinegun/stg = 5,
		/obj/item/weapon/grenade/smokebomb = 1,
		/obj/item/weapon/grenade/ww2/stg1924 = 3,
		/obj/item/weapon/grenade/antitank/stg24_bundle = 2,
		/obj/item/weapon/gun/launcher/rocket/single_shot/panzerfaust = 2,
		/obj/item/weapon/flamethrower/eins = 2,
		/obj/item/weapon/reagent_containers/glass/flamethrower/eins/filled = 2,
		/obj/item/weapon/attachment/bayonet = 15,
	)

/obj/structure/vending/sovietweapons
	name = "Soviet rifle rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/mosin/m30 = 15,
		/obj/item/weapon/attachment/bayonet = 15,
	)

/obj/structure/vending/sovietweaponsassault
	name = "Soviet Attack Weapons rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/ppsh = 1,
		/obj/item/weapon/gun/projectile/submachinegun/ppd = 2,
		/obj/item/weapon/gun/projectile/semiautomatic/svt = 10,
		/obj/item/weapon/gun/projectile/pistol/tt30 = 15,
		/obj/item/weapon/gun/projectile/automatic/dp28 = 2,
		/obj/item/weapon/grenade/antitank/rpg40 = 2,
		/obj/item/weapon/grenade/smokebomb = 2,
		/obj/item/weapon/grenade/ww2/rgd33 = 5,
	)

/obj/structure/vending/oldrussianweapons
	name = "Russian rifle rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/mosin = 15,
		/obj/item/weapon/attachment/bayonet = 15,
	)

/*
///////// general ammunition vendors - / Wehrmacht, Soviets, IDF, HEZ_bollah / -
*/

/obj/structure/vending/wehrmachtammo
	name = "Wehrmacht ammo crate"
	desc = "A large crate of Wehrmacht ammunition."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/gewehr98box = 10,
		/obj/item/ammo_magazine/gewehr98 = 50,
		/obj/item/ammo_magazine/mp40 = 15,
		/obj/item/ammo_magazine/stg = 15,
		/obj/item/ammo_magazine/g43 = 15,
		/obj/item/ammo_magazine/mg34 = 10,
		/obj/item/ammo_magazine/luger = 10,
		/obj/item/ammo_magazine/walther = 10,
		/obj/item/ammo_magazine/mauser = 10,
		/obj/item/ammo_magazine/c9mm = 10,
		/obj/item/weapon/storage/ammo_can = 1,
	)

/obj/structure/vending/sovietammo
	name = "Soviet ammo crate"
	desc = "A large crate of Red Army ammunition."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/mosinbox = 10,
		/obj/item/ammo_magazine/mosin = 50,
		/obj/item/ammo_magazine/svt = 15,
		/obj/item/ammo_magazine/c762x25_pps = 15,
		/obj/item/ammo_magazine/c762x25_ppsh = 15,
		/obj/item/ammo_magazine/dp = 10,
		/obj/item/ammo_magazine/c762x38mmR = 10,
		/obj/item/ammo_magazine/tt30 = 10,
		/obj/item/weapon/storage/ammo_can = 1,
	)

obj/structure/vending/idfammo
	name = "IDF ammo pile"
	desc = "ammunition and attachments for the Israeli Defense Forces."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/m16 = 50,
		/obj/item/ammo_magazine/negev = 10,
		/obj/item/ammo_magazine/jericho = 50,
		/obj/item/ammo_magazine/m24 = 50,
		/obj/item/weapon/grenade/coldwar/m67= 20,
		/obj/item/weapon/grenade/smokebomb/m18smoke = 20,
		/obj/item/weapon/grenade/flashbang/m84 = 20,
		/obj/item/weapon/attachment/bayonet = 30,
//		/obj/item/weapon/grenade/incendiary = 20,
	)

/obj/structure/vending/hezammo
	name = "Hezbollah ammo pile"
	desc = "ammunition and attachments for the Hezbollah armed forces."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/ak47 = 50,
		/obj/item/ammo_magazine/ak74 = 50,
		/obj/item/ammo_magazine/tt30 = 50,
		/obj/item/ammo_magazine/mosin = 50,
		/obj/item/ammo_magazine/mosinbox = 20,
		/obj/item/ammo_magazine/pkm/c100 = 15,
		/obj/item/weapon/grenade/coldwar/m26= 20,
		/obj/item/weapon/grenade/smokebomb/m18smoke = 20,
		/obj/item/weapon/material/kitchen/utensil/knife/military = 30,
	)

/*
///////// general Apparel vendors - / HEZ_bollah, IDF, USA / -
*/

/obj/structure/vending/usa_apparel_modern
	name = "USMC apparel rack"
	desc = "Basic wear for soldiers of the USMC."
	icon_state = "apparel_usa"
	products = list(
		/obj/item/clothing/shoes/usmc = 15,
		/obj/item/clothing/under/us_uni/us_camo_dcu = 15,
		/obj/item/clothing/head/helmet/modern/pasgt/desert = 15,
		/obj/item/clothing/glasses/tactical_goggles = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/us = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american = 50,
	)

/obj/structure/vending/hez_apparel_modern
	name = "Hezbollah apparel rack"
	desc = "Basic wear for soldiers of Hezbollah."
	icon_state = "apparel_usa"
	products = list(
		/obj/item/clothing/shoes/jackboots = 15,
		/obj/item/clothing/under/us_uni/us_camo_woodland/hezbollah = 15,
		/obj/item/clothing/accessory/armor/coldwar/pasgt = 15,
		/obj/item/clothing/glasses/tactical_goggles = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/rus = 30,
		/obj/item/weapon/reagent_containers/food/snacks/flatbread = 50,
	)

/obj/structure/vending/idf_apparel_modern
	name = "IDF apparel rack"
	desc = "Basic wear for soldiers of the IDF."
	icon_state = "apparel_usa"
	products = list(
		/obj/item/clothing/shoes/jackboots = 15,
		/obj/item/clothing/under/idf = 15,
		/obj/item/clothing/accessory/armor/coldwar/idf = 15,
		/obj/item/clothing/glasses/tactical_goggles = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight = 10,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/ww2/us = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/idf = 50,
	)

/*
///////// general USA vendors. - America - Modern/Coldwar
*/

/obj/structure/vending/usa_equipment_modern
	name = "USMC ammunition"
	desc = "Ammunition and explosives for USMC forces."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/weapon/grenade/smokebomb/m18smoke = 15,
		/obj/item/weapon/grenade/coldwar/m67 = 15,
		/obj/item/weapon/grenade/coldwar/nonfrag/m26 = 15,
		/obj/item/weapon/grenade/flashbang/m84 = 15,
		/obj/item/weapon/grenade/incendiary/anm14 = 15,
		/obj/item/weapon/plastique/c4 = 6,
		/obj/item/ammo_magazine/m16 = 50,
		/obj/item/ammo_magazine/m14 = 50,
		/obj/item/ammo_magazine/m249 = 15,
		/obj/item/ammo_magazine/m9beretta = 50,
		/obj/item/weapon/attachment/bayonet = 20,
	)

/obj/structure/vending/usa_apparel_coldwar
	name = "US Army apparel rack"
	desc = "Basic wear for the soldiers of the US Army."
	icon_state = "apparel_usa"
	products = list(
		/obj/item/clothing/shoes/blackboots = 30,
		/obj/item/clothing/under/us_uni = 20,
		/obj/item/clothing/under/us_uni/us_greentrousers = 10,
		/obj/item/clothing/under/us_uni/us_lightuni = 10,
		/obj/item/clothing/under/us_uni/us_lightuni2 = 10,
		/obj/item/clothing/under/us_uni/us_lightuni3 = 10,
		/obj/item/clothing/accessory/armor/coldwar/flakjacket = 30,
		/obj/item/clothing/accessory/armor/coldwar/flakjacket/m1969 = 5,
		/obj/item/clothing/head/helmet/modern/ushelmet/camo/accessory = 20,
		/obj/item/weapon/storage/belt/smallpouches/olive = 25,
		/obj/item/weapon/storage/belt/largepouches/olive = 5,
		/obj/item/clothing/accessory/storage/webbing/us_bandolier = 30,
		/obj/item/weapon/storage/backpack/buttpack = 20,
		/obj/item/stack/medical/bruise_pack/gauze = 30,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight = 20,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american = 50,
		/obj/item/clothing/mask/facecamo = 20,
		/obj/item/weapon/storage/fancy/cigarettes/marlboro = 10,
		/obj/item/weapon/storage/fancy/cigarettes/luckystrike = 10,
		/obj/item/weapon/flame/lighter = 10,
	)

/obj/structure/vending/usa_equipment_coldwar
	name = "US Army weapons and ammunition"
	desc = "Weapons, ammunition, equipment and explosives issued by the US Army."
	icon_state = "equipment_usa"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/m16 = 40,
		/obj/item/weapon/gun/projectile/submachinegun/greasegun = 20,
		/obj/item/weapon/gun/projectile/automatic/m60 = 10,
		/obj/item/ammo_magazine/m16 = 80,
		/obj/item/ammo_magazine/greasegun = 40,
		/obj/item/ammo_magazine/m14 = 30,
		/obj/item/ammo_magazine/b762 = 15,
		/obj/item/ammo_magazine/m1911 = 50,
		/obj/item/weapon/attachment/bayonet = 30,
		/obj/item/weapon/grenade/smokebomb/m18smoke = 20,
		/obj/item/weapon/grenade/coldwar/m67 = 15,
		/obj/item/weapon/grenade/coldwar/nonfrag/m26 = 15,
		/obj/item/weapon/grenade/incendiary/anm14 = 10,
	)

/*
///////// Craftable rifle rack code. -/= Nomads =/-
*/

/obj/structure/vending/craftable
	var/max_products = 5

/obj/structure/vending/craftable/update_icon()
	overlays.Cut()
	var/ct1 = 0
	for(var/datum/data/vending_product/VP in product_records)
		if (VP.product_image)
			var/image/NI = VP.product_image
			NI.layer = layer+0.01
			var/matrix/M = matrix()
			NI.pixel_x = -5+ct1
			NI.pixel_y = 3
			M.Scale(0.7)
			M.Turn(315)
			NI.transform = M
			overlays += NI
			ct1+=4

/obj/structure/vending/craftable/stock(obj/item/W, var/datum/data/vending_product/R, var/mob/user)
	if (product_records.len >= max_products)
		to_chat(user, SPAN_NOTICE("\The [src] is full!"))
		return FALSE
	var/mob/living/L = user
	if (!istype(L) || !L.canUnEquip(W) || !L.transfer_held_item_to(W, src) || !stock_auto(W))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] inserts \the [W] into \the [src]."), SPAN_NOTICE("You insert \the [W] into \the [src]."), "You hear something thudding and slotting into place.")
	return TRUE

/// Adds the item W to the stock of the vending machine as a new product. Returns FALSE when it is full.
/obj/structure/vending/craftable/proc/stock_auto(obj/item/W)
	if (QDELETED(W) || product_records.len >= max_products)
		return FALSE
	if (W.loc != src)
		W.forceMove(src)
	if (W.loc != src)
		return FALSE
	var/datum/data/vending_product/R = new(src, W.type, W.name, _icon = W.icon, _icon_state = W.icon_state)
	R.product_item += W
	product_records.Add(R)
	GLOB.nanomanager.update_uis(src)
	update_icon()
	return TRUE

/obj/structure/vending/craftable/rifles
	name = "rifle rack"
	desc = "A rack that can store up to 5 rifles."
	icon_state = "rack_base"
	products = list(
	)

/obj/structure/vending/craftable/rifles/wood
	name = "rifle rack"
	icon_state = "rack_base_wood"
	flammable = TRUE

/*
///////// Shortened New() procs; with for [i] loops.
*/

/obj/structure/vending/craftable/rifles/wood/filled_blunderbuss/New()
	..()
	for(var/i=1, i<=5, i++)
		var/obj/item/weapon/gun/projectile/flintlock/blunderbuss/B = new/obj/item/weapon/gun/projectile/flintlock/blunderbuss(src.loc)
		src.stock_auto(B)

/obj/structure/vending/craftable/rifles/wood/filled_musket/New()
	..()
	for(var/i=1, i<=5, i++)
		var/obj/item/weapon/gun/projectile/flintlock/musket/B = new/obj/item/weapon/gun/projectile/flintlock/musket(src.loc)
		src.stock_auto(B)

/obj/structure/vending/craftable/rifles/wood/filled_musket_spanish/New()
	..()
	for(var/i=1, i<=5, i++)
		var/obj/item/weapon/gun/projectile/flintlock/m1752/B = new/obj/item/weapon/gun/projectile/flintlock/m1752(src.loc)
		src.stock_auto(B)

/obj/structure/vending/craftable/rifles/wood/filled_musket_french/New()
	..()
	for(var/i=1, i<=5, i++)
		var/obj/item/weapon/gun/projectile/flintlock/charleville/B = new/obj/item/weapon/gun/projectile/flintlock/charleville(src.loc)
		src.stock_auto(B)

/obj/structure/vending/craftable/rifles/wood/filled_musket_british/New()
	..()
	for(var/i=1, i<=5, i++)
		var/obj/item/weapon/gun/projectile/flintlock/brownbess/B = new/obj/item/weapon/gun/projectile/flintlock/brownbess(src.loc)
		src.stock_auto(B)

/obj/structure/vending/craftable/rifles/wood/filled_musketoon/New()
	..()
	for(var/i=1, i<=5, i++)
		var/obj/item/weapon/gun/projectile/flintlock/musketoon/B = new/obj/item/weapon/gun/projectile/flintlock/musketoon(src.loc)
		src.stock_auto(B)

/obj/structure/vending/craftable/rifles/wood/filled_lebel/New()
	..()
	for(var/i=1, i<=5, i++)
		var/obj/item/weapon/gun/projectile/boltaction/lebel/B = new/obj/item/weapon/gun/projectile/boltaction/lebel(src.loc)
		src.stock_auto(B)

/*
///////// -Yeltsin- vendors - Russian Army [Black October] -
*/

/obj/structure/vending/yeltsinapparel
	name = "Russian Army apparel rack"
	desc = "A rack of clothing and gear."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/soldiershoes = 15,
		/obj/item/clothing/under/rus_vsr93 = 5,
		/obj/item/clothing/under/afghanka = 15,
		/obj/item/clothing/under/omon = 10,
		/obj/item/clothing/suit/storage/jacket/rus_winter_vsr93 = 5,
		/obj/item/clothing/suit/storage/jacket/afghanka = 15,
		/obj/item/clothing/head/ww2/sov_ushanka = 10,
		/obj/item/clothing/mask/sovietbala = 15,
		/obj/item/clothing/mask/gas/russia = 15,
		/obj/item/clothing/head/helmet/modern/ssh_68 = 15,
		/obj/item/clothing/gloves/thick/combat = 15,
		/obj/item/clothing/glasses/nvg = 10,
		/obj/item/clothing/glasses/thermal = 10,
		/obj/item/clothing/accessory/armor/legguards = 15,
		/obj/item/clothing/accessory/armor/armguards = 15,
		/obj/item/clothing/accessory/storage/webbing/russian = 15,
		/obj/item/clothing/accessory/holster/armpit = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian = 50,
	)

/obj/structure/vending/yeltsinweapons
	name = "Russian Army weapon rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/ak74 = 15,
		/obj/item/weapon/gun/projectile/submachinegun/ak74/aks74/aks74u/aks74uso = 8,
		/obj/item/weapon/gun/projectile/automatic/pkm = 8,
		/obj/item/weapon/gun/projectile/semiautomatic/svd = 4,
		/obj/item/weapon/gun/launcher/grenade/standalone/m79 = 4,
		/obj/item/weapon/gun/projectile/pistol/makarov  = 15,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/weapon/grenade/smokebomb = 15,
		/obj/item/weapon/grenade/flashbang = 15,
		/obj/item/weapon/grenade/coldwar/rgd5 = 15,
		/obj/item/weapon/grenade/antitank/rpg40 = 15,
		/obj/item/weapon/plastique/c4 = 6,
		/obj/item/weapon/shield/metal_riot = 15,
		/obj/item/weapon/material/machete = 15,
		/obj/item/weapon/melee/nightbaton = 15,
	)

/obj/structure/vending/yeltsinammo
	name = "Russian Army ammo crate"
	desc = "A large crate of ammunition."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/ak74 = 50,
		/obj/item/ammo_magazine/pkm/c100 = 25,
		/obj/item/ammo_magazine/rpk74 = 12,
		/obj/item/ammo_magazine/rpk74/drum = 8,
		/obj/item/ammo_magazine/svd = 16,
		/obj/item/weapon/grenade/chemical/ugl/teargas = 16,
		/obj/item/ammo_magazine/makarov = 15,
		/obj/item/ammo_magazine/pkm = 8,
		/obj/item/ammo_magazine/maxim = 8,
		/obj/item/weapon/attachment/scope/adjustable/sniper_scope/acog = 15,
		/obj/item/weapon/attachment/scope/adjustable/advanced/reddot = 15,
		/obj/item/weapon/attachment/under/foregrip = 15,
	)

/*
///////// =-SOV-AFGHAN-= (KANDAHAR) - general vendors - Soviet Armed Forces. DRA. (Russia)
* Hill_3234 [1969]
* Kandahar [maps\WIP]
*/

/obj/structure/vending/sovafghan/soviet/apparel
	name = "Soviet Army apparel and gear rack"
	desc = "A rack of clothing and gear."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/combat = 15,
		/obj/item/clothing/shoes/soldiershoes = 10,
		/obj/item/clothing/under/afghanka = 20,
		/obj/item/clothing/accessory/armor/coldwar/plates/b2 = 20,
		/obj/item/clothing/accessory/armor/coldwar/plates/b3 = 15,
		/obj/item/clothing/suit/storage/jacket/afghanka = 15,
		/obj/item/clothing/mask/gas/russia = 15,
		/obj/item/clothing/head/helmet/modern/ssh_68 = 20,
		/obj/item/clothing/accessory/storage/webbing/russian = 10,
		/obj/item/weapon/storage/belt/smallpouches/green = 10,
		/obj/item/weapon/storage/belt/smallpouches = 10,
		/obj/item/weapon/storage/belt/largepouches = 10,
		/obj/item/weapon/storage/belt/largepouches/green = 10,
		/obj/item/weapon/storage/backpack/sovpack = 20,
		/obj/item/clothing/accessory/holster/armpit = 5,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/map_tdm/kandahar = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian = 50,
	)

/obj/structure/vending/sovafghan/soviet/weapons
	name = "Soviet Army weapon rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/ak74 = 15,
		/obj/item/weapon/gun/projectile/submachinegun/ak74/aks74 = 10,
		/obj/item/weapon/gun/projectile/submachinegun/ak74/aks74/aks74u = 5,
		/obj/item/weapon/gun/projectile/automatic/rpk74 = 5,
		/obj/item/weapon/gun/projectile/pistol/makarov = 10,
	)

/obj/structure/vending/sovafghan/soviet/ammo
	name = "Soviet Army ammo crate"
	desc = "A large crate of ammunition."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/ak74 = 50,
		/obj/item/ammo_magazine/pkm/c100 = 10,
		/obj/item/ammo_magazine/pkm/c100 = 10,
		/obj/item/ammo_magazine/svd = 10,
		/obj/item/ammo_magazine/makarov = 20,
		/obj/item/ammo_magazine/rpk74 = 12,
		/obj/item/ammo_magazine/rpk74/drum = 6,
	)

/obj/structure/vending/sovafghan/dra/apparel
	name = "DRA apparel and gear rack"
	desc = "A rack of clothing and gear."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/soldiershoes = 20,
		/obj/item/clothing/under/coldwar/dra/soldier = 20,
		/obj/item/clothing/head/custom/fieldcap/dra = 20,
		/obj/item/clothing/head/helmet/modern/ssh_68 = 10,
		/obj/item/clothing/accessory/armor/coldwar/plates/b2 = 5,
		/obj/item/clothing/accessory/armband = 20,
		/obj/item/clothing/accessory/storage/webbing/russian = 10,
		/obj/item/weapon/storage/belt/smallpouches/green = 10,
		/obj/item/weapon/storage/belt/smallpouches = 10,
		/obj/item/weapon/storage/belt/largepouches = 10,
		/obj/item/weapon/storage/belt/largepouches/green = 10,
		/obj/item/clothing/accessory/holster/armpit = 5,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/map_tdm/kandahar = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian = 50,
	)

/obj/structure/vending/sovafghan/dra/weapons
	name = "DRA weapon rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/semiautomatic/sks = 30,
		/obj/item/weapon/gun/projectile/submachinegun/ak47 = 10,
		/obj/item/weapon/gun/projectile/submachinegun/ak47/akms = 10,
		/obj/item/weapon/gun/projectile/submachinegun/ak74 = 4,
		/obj/item/weapon/gun/projectile/submachinegun/ak74/aks74 = 4,
		/obj/item/weapon/gun/projectile/automatic/manual/rpd = 3,
		/obj/item/weapon/gun/projectile/pistol/makarov = 5,
	)

/obj/structure/vending/sovafghan/dra/ammo
	name = "DRA ammo crate"
	desc = "A large crate of ammunition."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/ak47 = 40,
		/obj/item/ammo_magazine/sks = 80,
		/obj/item/ammo_magazine/ak74 = 12,
		/obj/item/ammo_magazine/ak74/rubber = 15,
		/obj/item/ammo_magazine/pkm = 5,
		/obj/item/ammo_magazine/rpd = 6,
		/obj/item/ammo_magazine/makarov = 10,
	)

/obj/structure/vending/coldwar/soviet/apparel
	name = "Soviet Armed Forces apparel and gear rack"
	desc = "A rack of clothing and gear."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/jackboots/soviet = 20,
		/obj/item/clothing/under/afghanka = 20,
		/obj/item/clothing/accessory/armor/coldwar/plates/b3 = 20,
		/obj/item/clothing/suit/storage/jacket/afghanka = 15,
		/obj/item/clothing/mask/gas/russia = 15,
		/obj/item/clothing/head/helmet/modern/ssh_68 = 20,
		/obj/item/clothing/accessory/storage/webbing/russian = 10,
		/obj/item/weapon/storage/belt/smallpouches/green = 10,
		/obj/item/weapon/storage/belt/smallpouches = 10,
		/obj/item/weapon/storage/belt/largepouches = 10,
		/obj/item/weapon/storage/belt/largepouches/green = 10,
		/obj/item/weapon/storage/backpack/sovpack = 20,
		/obj/item/clothing/accessory/holster/armpit = 5,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian = 50,
	)

/*
///////// -Soviet_sino_border- vendors - Chinese -
*/

/obj/structure/vending/sixties/china/apparel
	name = "Chinese apparel rack"
	desc = "Basic wear for soldiers of the People's Liberation Army."
	icon_state = "apparel_china"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots = 15,
		/obj/item/clothing/under/chinese_winter = 15,
		/obj/item/clothing/under/chinaguard = 15,
		/obj/item/clothing/under/ww2/cra_uni = 15,
		/obj/item/clothing/suit/storage/coat/chinese = 15,
		/obj/item/clothing/head/chinese_ushanka = 15,
		/obj/item/clothing/head/helmet/modern/chi_korea_helmet/modernized/winter = 15,
		/obj/item/clothing/head/ww2/cra_cap = 15,
		/obj/item/clothing/head/chinaguardcap = 15,
		/obj/item/clothing/head/ww2/chicap = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/clothing/accessory/storage/webbing/ww1/leather = 30,
	)

/obj/structure/vending/sixties/china/apparelnotwinter
	name = "Chinese apparel rack"
	desc = "Basic wear for soldiers of the People's Liberation Army."
	icon_state = "apparel_china"
	products = list(
		/obj/item/clothing/shoes/heavyboots/wrappedboots = 15,
		/obj/item/clothing/under/chinaguard = 15,
		/obj/item/clothing/under/ww2/cra_uni = 15,
		/obj/item/clothing/suit/storage/coat/chinese = 15,
		/obj/item/clothing/head/chinese_ushanka = 15,
		/obj/item/clothing/head/helmet/modern/chi_korea_helmet/modernized = 15,
		/obj/item/clothing/head/ww2/cra_cap = 15,
		/obj/item/clothing/head/chinaguardcap = 15,
		/obj/item/clothing/head/ww2/chicap = 15,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/clothing/accessory/storage/webbing/ww1/leather = 30,
	)

/obj/structure/vending/sixties/china/weapons
	name = "Chinese Weapon rack"
	desc = "A rack of war equipment."
	icon_state = "equipment_japan"
	products = list(
		/obj/item/weapon/gun/projectile/boltaction/gewehr98/karabiner98k/chinese = 15,
		/obj/item/ammo_magazine/gewehr98box = 10,
		/obj/item/ammo_magazine/gewehr98 = 50,
		/obj/item/weapon/gun/projectile/submachinegun/ak47/chinese = 5,
		/obj/item/ammo_magazine/ak47 = 20,
		/obj/item/weapon/gun/projectile/semiautomatic/sks/chinese = 5,
		/obj/item/ammo_magazine/sks = 25,
		/obj/item/weapon/gun/projectile/submachinegun/ppsh/chinese = 5,
		/obj/item/ammo_magazine/c762x25_ppsh = 15,
		/obj/item/weapon/gun/projectile/automatic/dp28 = 2,
		/obj/item/ammo_magazine/dp = 15,
		/obj/item/ammo_magazine/mauser = 10,
		/obj/item/weapon/attachment/bayonet = 15,
	)

/*
///////// -Soviet Army- vendors - sixties -
*/

/obj/structure/vending/sixties/soviet/apparel
	name = "Soviet Army apparel and gear rack"
	desc = "A rack of clothing and gear."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/combat = 15,
		/obj/item/clothing/under/ww2/soviet_amoeba/winter = 5,
		/obj/item/clothing/under/ww2/soviet_berezka = 5,
		/obj/item/clothing/accessory/armor/modern/plate = 2,
		/obj/item/clothing/accessory/armor/coldwar/flakjacket/b1 = 2,
		/obj/item/clothing/suit/storage/coat/ww2/soviet = 5,
		/obj/item/clothing/mask/gas/soviet/gp5 = 15,
		/obj/item/clothing/head/helmet/modern/ssh_68/winter = 10,
		/obj/item/clothing/head/sov_ushanka_new = 10,
		/obj/item/clothing/head/ww2/sov_ushanka/down = 10,
		/obj/item/clothing/accessory/storage/webbing/russian = 10,
		/obj/item/weapon/storage/backpack/sovpack = 5,
		/obj/item/clothing/accessory/holster/armpit = 5,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/material/shovel/trench = 10,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian = 50,
	)

/obj/structure/vending/sixties/soviet/weapons
	name = "Soviet Army weapons and ammo rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/ak47 = 5,
		/obj/item/weapon/gun/projectile/submachinegun/ak47/akms = 5,
		/obj/item/ammo_magazine/ak47 = 25,
		/obj/item/weapon/gun/projectile/automatic/manual/rpd = 2,
		/obj/item/ammo_magazine/rpd = 10,
		/obj/item/weapon/gun/projectile/pistol/makarov = 5,
		/obj/item/ammo_magazine/makarov = 25,
		/obj/item/weapon/gun/projectile/semiautomatic/sks = 2,
		/obj/item/ammo_magazine/sks = 25,
		/obj/item/weapon/gun/projectile/semiautomatic/svd = 2,
		/obj/item/ammo_magazine/svd = 15,
		/obj/item/weapon/gun/projectile/automatic/rpk47 = 1,
		/obj/item/ammo_magazine/rpk47/drum = 2,
		/obj/item/ammo_magazine/rpk47 = 2,
	)

/*
///////// -Star- Wars; vendors; [fiction]
*/

/obj/structure/vending/starwars/imperial/apparel
	name = "Imperial uniform rack"
	desc = "Basic wear for imperial stormtroopers."
	icon_state = "apparel_german_old"
	products = list(
		/obj/item/clothing/under/bodyglove = 25,
		/obj/item/clothing/suit/armor/stormtrooper = 25,
		/obj/item/clothing/shoes/replicantshoes = 25,
		/obj/item/clothing/gloves/replicantgloves = 25,
		/obj/item/clothing/head/helmet/replicant/stormtrooper = 25,
	)

/obj/structure/vending/starwars/imperial/weapons
	name = "Imperial weapon and ammo rack"
	desc = "A rack of imperial blaster equipment."
	icon_state = "blaster_munitions"
	products = list(
		/obj/item/weapon/gun/projectile/semiautomatic/laser/e11 = 30,
		/obj/item/weapon/gun/projectile/pistol/laser/dh17 = 10,
		/obj/item/ammo_magazine/tibannagas/dh17 = 20,
		/obj/item/ammo_magazine/tibannagas/e11 = 60,
		/obj/item/weapon/grenade/modern/thermaldetonator = 4,
		/obj/item/weapon/grenade/flashbang/galaxywars = 5,
	)

/obj/structure/vending/starwars/rebel/apparel
	name = "Rebel uniform rack"
	desc = "Basic wear for rebel soldiers."
	icon_state = "apparel_german_old"
	products = list(
		/obj/item/clothing/under/rebel = 25,
		/obj/item/clothing/suit/storage/jacket/rebel_vest = 25,
		/obj/item/clothing/head/helmet/rebel = 25,
		/obj/item/clothing/shoes/jackboots = 25,
	)

/obj/structure/vending/starwars/rebel/weapons
	name = "Rebel weapon and ammo rack"
	desc = "A rack of rebel blaster equipment."
	icon_state = "blaster_munitions"
	products = list(
		/obj/item/weapon/gun/projectile/semiautomatic/laser/a280 = 20,
		/obj/item/weapon/gun/projectile/pistol/laser/dh17 = 40,
		/obj/item/weapon/gun/projectile/pistol/laser/dl44 = 5,
		/obj/item/ammo_magazine/tibannagas/dl44 = 15,
		/obj/item/ammo_magazine/tibannagas/dh17 = 60,
		/obj/item/ammo_magazine/tibannagas/a280 = 60,
		/obj/item/weapon/grenade/modern/thermaldetonator = 5,
	)

/obj/structure/vending/starwars/republic/apparel
	name = "Republic uniform rack"
	desc = "Basic wear for republic soldiers."
	icon_state = "apparel_german_old"
	products = list(
		/obj/item/clothing/under/bodyglove = 50,
		/obj/item/clothing/suit/armor/replicant = 50,
		/obj/item/clothing/suit/armor/replicant/pilot = 25,
		/obj/item/clothing/shoes/replicantshoes = 75,
		/obj/item/clothing/gloves/replicantgloves = 75,
		/obj/item/clothing/head/helmet/replicant/ARF = 25,
		/obj/item/clothing/head/helmet/replicant/airborne = 25,
		/obj/item/clothing/head/helmet/replicant = 25,
		/obj/item/clothing/head/helmet/replicant/pilot = 25,
	)

/obj/structure/vending/starwars/republic/weapons
	name = "Republic weapon and ammo rack"
	desc = "A rack of republic blaster equipment."
	icon_state = "blaster_munitions"
	products = list(
		/obj/item/weapon/gun/projectile/semiautomatic/laser/dc15a = 10,
		/obj/item/weapon/gun/projectile/semiautomatic/laser/dc15 = 45,
		/obj/item/weapon/gun/projectile/pistol/laser/dc17 = 10,
		/obj/item/ammo_magazine/tibannagas/dc17 =20,
		/obj/item/ammo_magazine/tibannagas/dc15 = 50,
		/obj/item/ammo_magazine/tibannagas/dc15a = 25,
	)

/obj/structure/vending/starwars/gonk/gcw
	name = "A munitions gonk droid"
	desc = "A gonk droid that supplies tibanna magizines."
	icon_state = "gonk"
	products = list(
		/obj/item/weapon/gun/projectile/semiautomatic/laser/e11 = 60,
		/obj/item/ammo_magazine/tibannagas/dl44 = 60,
		/obj/item/ammo_magazine/tibannagas/dh17 = 60,
		/obj/item/ammo_magazine/tibannagas/a280 = 60,
	)

/obj/structure/vending/grenade_crate
	name = "grenade crate"
	desc = "A crate full of grenades."
	icon_state = "grenade_crate"
	products = list()

/obj/structure/vending/grenade_crate/alt
	icon_state = "grenade_crate_alt"

/*
///////// Syrian Army; vendors
*/

/obj/structure/vending/syria/gungov
	name = "Syrian Army weapon rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/ak74 = 15,
		/obj/item/weapon/gun/projectile/submachinegun/ak74m = 4,
		/obj/item/weapon/gun/projectile/automatic/pkm = 2,
		/obj/item/weapon/gun/projectile/automatic/nsv_utes = 1,
		/obj/item/weapon/gun/projectile/semiautomatic/svd = 2,
		/obj/item/weapon/gun/projectile/pistol/makarov = 15,
		/obj/item/weapon/gun/projectile/pistol/mp443 = 15,
		/obj/item/weapon/gun/projectile/submachinegun/srm = 2,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/weapon/grenade/smokebomb = 15,
		/obj/item/weapon/grenade/coldwar/rgd5 = 15,
		/obj/item/weapon/grenade/antitank/custom = 5,
		/obj/item/weapon/plastique/c4 = 3,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/weapon/gun/launcher/rocket/single_shot/rpg22 = 2,
		/obj/item/weapon/gun/projectile/semiautomatic/vintorez = 2,
	)

/obj/structure/vending/syria/ammogov
	name = "Syrian Army ammo crate"
	desc = "A large crate of ammunition."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/ak74 = 10,
		/obj/item/ammo_magazine/ak74/box = 10,
		/obj/item/ammo_magazine/ammo127 = 5,
		/obj/item/ammo_magazine/ammo127/box = 5,
		/obj/item/ammo_magazine/pkm/c100 = 25,
		/obj/item/ammo_magazine/rpk74 = 12,
		/obj/item/ammo_magazine/rpk74/drum = 8,
		/obj/item/ammo_magazine/svd = 16,
		/obj/item/ammo_magazine/makarov = 25,
		/obj/item/ammo_magazine/mp443 = 25,
		/obj/item/ammo_magazine/mp40/box = 25,
		/obj/item/ammo_magazine/pkm = 8,
		/obj/item/ammo_magazine/srm = 8,
		/obj/item/ammo_magazine/srm/box = 8,
		/obj/item/ammo_magazine/vintorez = 8,
	)

/obj/structure/vending/syria/armorgov
	name = "Syrian Equipment Crate"
	desc = "A rack of clothing and gear."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/combat = 15,
		/obj/item/clothing/shoes/soldiershoes = 10,
		/obj/item/clothing/accessory/armor/coldwar/plates/b45 = 20,
		/obj/item/clothing/accessory/armor/coldwar/plates/b5 = 10,
		/obj/item/clothing/accessory/armor/coldwar/plates/tatba/green = 15,
		/obj/item/clothing/mask/gas/russia = 15,
		/obj/item/clothing/head/helmet/modern/ssh_68 = 5,
		/obj/item/clothing/head/olivebandana = 5,
		/obj/item/clothing/gloves/fingerless/army = 5,
		/obj/item/clothing/head/helmet/modern/a6b47 = 15,
		/obj/item/clothing/head/helmet/modern/a6b47/emr/desert = 15,
		/obj/item/clothing/accessory/storage/webbing/russian = 10,
		/obj/item/weapon/storage/belt/tacpouches = 10,
		/obj/item/weapon/storage/belt/tacpouches/green = 10,
		/obj/item/weapon/storage/belt/largepouches = 10,
		/obj/item/weapon/storage/belt/largepouches/green = 10,
		/obj/item/weapon/storage/backpack/sovpack = 10,
		/obj/item/clothing/accessory/holster/armpit = 5,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/foldable_shovel/trench/etool = 10,
		/obj/item/weapon/attachment/bayonet = 25,
		/obj/item/flashlight/militarylight/alt = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian/modern = 50,
	)

/*
///////// -=Free=- Syrian Army; vendors
*/

/obj/structure/vending/syria/fsa/gunreb
	name = "Free Syrian Army weapon rack"
	desc = "A rack of war equipment."
	icon_state = "modern_british"
	products = list(
		/obj/item/weapon/gun/projectile/submachinegun/m16 = 15,
		/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4mws/att = 4,
		/obj/item/weapon/gun/projectile/submachinegun/m14 = 2,
		/obj/item/weapon/gun/projectile/semiautomatic/barrett = 1,
		/obj/item/weapon/gun/projectile/submachinegun/fal = 4,
		/obj/item/weapon/gun/projectile/pistol/m1911 = 7,
		/obj/item/weapon/gun/projectile/submachinegun/greasegun  = 10,
		/obj/item/weapon/gun/projectile/submachinegun/sten  = 5,
		/obj/item/weapon/gun/projectile/automatic/manual/m249  = 3,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/weapon/grenade/smokebomb = 15,
		/obj/item/weapon/grenade/coldwar/m67 = 15,
		/obj/item/weapon/grenade/antitank/n73 = 5,
		/obj/item/weapon/plastique/c4 = 3,
		/obj/item/weapon/attachment/bayonet = 15,
		/obj/item/weapon/gun/launcher/rocket/single_shot/m72law = 2,
	)

/obj/structure/vending/syria/fsa/ammoreb
	name = "Free Syrian Army ammo crate"
	desc = "A large crate of ammunition."
	icon_state = "ammo_crates"
	products = list(
		/obj/item/ammo_magazine/m16 = 20,
		/obj/item/ammo_magazine/m16/box = 10,
		/obj/item/ammo_magazine/m14 = 5,
		/obj/item/ammo_magazine/box_762x51 = 5,
		/obj/item/ammo_magazine/barrett = 4,
		/obj/item/ammo_magazine/fal = 12,
		/obj/item/ammo_magazine/m1911 = 25,
		/obj/item/ammo_magazine/greasegun = 25,
		/obj/item/ammo_magazine/mp40/box = 25,
		/obj/item/ammo_magazine/greasegun/box = 8,
		/obj/item/ammo_magazine/m249 = 12,
		/obj/item/ammo_magazine/sten2 = 15,
	)

/obj/structure/vending/syria/fsa/armorreb
	name = "Free Syrian Army Equipment Crate"
	desc = "A rack of clothing and gear."
	icon_state = "apparel_russia"
	products = list(
		/obj/item/clothing/shoes/combat = 15,
		/obj/item/clothing/shoes/soldiershoes = 10,
		/obj/item/clothing/under/syria_fsa = 5,
		/obj/item/clothing/accessory/armor/coldwar/pasgt/khaki = 20,
		/obj/item/clothing/accessory/armor/coldwar/flakjacket/m1969 = 10,
		/obj/item/clothing/accessory/armor/coldwar/plates/platecarrier = 15,
		/obj/item/clothing/mask/gas/russia = 15,
		/obj/item/clothing/head/helmet/modern/lwh = 5,
		/obj/item/clothing/head/commando_bandana = 5,
		/obj/item/clothing/gloves/fingerless/army = 5,
		/obj/item/clothing/head/helmet/modern/pasgt = 15,
		/obj/item/clothing/head/helmet/modern/pasgt/desert = 15,
		/obj/item/clothing/accessory/storage/webbing/us_vest = 10,
		/obj/item/weapon/storage/belt/tacpouches = 10,
		/obj/item/weapon/storage/belt/tacpouches/green = 10,
		/obj/item/weapon/storage/belt/largepouches = 10,
		/obj/item/weapon/storage/belt/largepouches/green = 10,
		/obj/item/weapon/storage/backpack/buttpack = 10,
		/obj/item/clothing/accessory/holster/armpit = 5,
		/obj/item/stack/medical/bruise_pack/bint = 10,
		/obj/item/weapon/foldable_shovel/trench/etool = 10,
		/obj/item/weapon/attachment/bayonet = 25,
		/obj/item/flashlight/militarylight = 15,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen/full = 30,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american = 50,
	)

/obj/structure/vending/submarine_emergency
	name = "Emergency Equipment Locker"
	desc = "A wall-mounted locker containing emergency firefighting and repair equipment. Push button to dispense."
	icon = 'icons/obj/closet.dmi'
	icon_state = "firecloset"
	products = list(
		/obj/item/clothing/mask/gas/military = 3,
		/obj/item/clothing/suit/lifejacket = 2,
		/obj/item/weapon/weldingtool = 2,
		/obj/item/weapon/reagent_containers/glass/fire_extinguisher = 2,
		/obj/item/weapon/screwdriver = 2,
		/obj/item/weapon/wrench = 2,
	)