// What the page inside Discord needs to draw a guest of Hotel Delphine: what they wear, cut into limbs, and every
// movement as the game plays it. All of it comes from the game's own clothes, tailoring, dances and limbs, worn and
// posed by one body nobody sees (hotel.model), so whatever is added to those works in the hotel too.

#define HOTEL_LOOKS_MAX 1200

/// Returns TRUE when value is a lower- or upper-case #rrggbb hex colour string.
/proc/hotel_hex_valid(value)
	return tailoring_color_valid(value)

/// The outfits of the wardrobe, each list(what is worn on the body, shoes, whether it is cut for a woman).
/proc/hotel_outfits()
	var/static/list/outfits = null
	if (!outfits)
		outfits = list(
			list(/obj/item/clothing/under/modern1, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/sundress, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/modern2, /obj/item/clothing/shoes/black),
			list(/obj/item/clothing/under/sundress/blue, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/modern3, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/blackdress/short, /obj/item/clothing/shoes/black, TRUE),
			list(/obj/item/clothing/under/modern4, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/sundress/orange, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/tacticool_hawaiian, /obj/item/clothing/shoes/sandal),
			list(/obj/item/clothing/under/sundress/purple, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/modern7, /obj/item/clothing/shoes/black),
			list(/obj/item/clothing/under/sundress/red, /obj/item/clothing/shoes/sandal, TRUE),
			list(/obj/item/clothing/under/tacticool_hawaiian/green, /obj/item/clothing/shoes/sandal),
			list(/obj/item/clothing/under/blackdress, /obj/item/clothing/shoes/black, TRUE),
			list(/obj/item/clothing/under/modern8, /obj/item/clothing/shoes/laceup, TRUE),
			list(/obj/item/clothing/under/tacticool_hawaiian/purple, /obj/item/clothing/shoes/sandal),
			list(/obj/item/clothing/under/cozyoldy, /obj/item/clothing/shoes/laceup/brown),
			list(/obj/item/clothing/under/expensive, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/merchant_suit, /obj/item/clothing/shoes/leather),
			list(/obj/item/clothing/under/artisan, /obj/item/clothing/shoes/leather),
			list(/obj/item/clothing/under/artisan/dark, /obj/item/clothing/shoes/black),
			list(/obj/item/clothing/under/artisan/light, /obj/item/clothing/shoes/laceup/brown),
			list(/obj/item/clothing/under/industrial4, /obj/item/clothing/shoes/laceup),
			list(/obj/item/clothing/under/industrial5, /obj/item/clothing/shoes/black),
			list(/obj/item/clothing/under/ww2/civ1, /obj/item/clothing/shoes/laceup/brown),
			list(/obj/item/clothing/under/civf1, /obj/item/clothing/shoes/black, TRUE),
			list(/obj/item/clothing/under/civf2, /obj/item/clothing/shoes/laceup/brown, TRUE),
			list(/obj/item/clothing/under/civf3, /obj/item/clothing/shoes/black, TRUE))
	return outfits

/// Metadata for each outfit row so the look editor can label, filter and gate unlockable styles.
/proc/hotel_outfit_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list(
			list("id" = 1, "name" = "Charcoal Suit", "woman" = FALSE, "category" = "formal", "unlock" = null),
			list("id" = 2, "name" = "Summer Sundress", "woman" = TRUE, "category" = "resort", "unlock" = null),
			list("id" = 3, "name" = "Evening Jacket", "woman" = FALSE, "category" = "evening", "unlock" = null),
			list("id" = 4, "name" = "Azure Sundress", "woman" = TRUE, "category" = "resort", "unlock" = null),
			list("id" = 5, "name" = "Lounge Blazer", "woman" = FALSE, "category" = "lounge", "unlock" = null),
			list("id" = 6, "name" = "Cocktail Dress", "woman" = TRUE, "category" = "evening", "unlock" = null),
			list("id" = 7, "name" = "Resort Casual", "woman" = FALSE, "category" = "resort", "unlock" = null),
			list("id" = 8, "name" = "Sunset Sundress", "woman" = TRUE, "category" = "resort", "unlock" = null),
			list("id" = 9, "name" = "Tropical Shirt", "woman" = FALSE, "category" = "resort", "unlock" = null),
			list("id" = 10, "name" = "Violet Sundress", "woman" = TRUE, "category" = "resort", "unlock" = null),
			list("id" = 11, "name" = "Midnight Suit", "woman" = FALSE, "category" = "formal", "unlock" = null),
			list("id" = 12, "name" = "Crimson Sundress", "woman" = TRUE, "category" = "evening", "unlock" = null),
			list("id" = 13, "name" = "Emerald Resort", "woman" = FALSE, "category" = "resort", "unlock" = null),
			list("id" = 14, "name" = "Gala Gown", "woman" = TRUE, "category" = "formal", "unlock" = "patron"),
			list("id" = 15, "name" = "Tailored Ensemble", "woman" = TRUE, "category" = "lounge", "unlock" = null),
			list("id" = 16, "name" = "Royal Resort", "woman" = FALSE, "category" = "resort", "unlock" = "veteran"),
			list("id" = 17, "name" = "Knit Cardigan", "woman" = FALSE, "category" = "lounge", "unlock" = null),
			list("id" = 18, "name" = "Diplomat Suit", "woman" = FALSE, "category" = "formal", "unlock" = null),
			list("id" = 19, "name" = "Merchant Waistcoat", "woman" = FALSE, "category" = "classic", "unlock" = null),
			list("id" = 20, "name" = "Linen Tunic", "woman" = FALSE, "category" = "classic", "unlock" = null),
			list("id" = 21, "name" = "Slate Tunic", "woman" = FALSE, "category" = "classic", "unlock" = null),
			list("id" = 22, "name" = "Cream Linen", "woman" = FALSE, "category" = "lounge", "unlock" = null),
			list("id" = 23, "name" = "Town Waistcoat", "woman" = FALSE, "category" = "classic", "unlock" = null),
			list("id" = 24, "name" = "Promenade Suit", "woman" = FALSE, "category" = "formal", "unlock" = null),
			list("id" = 25, "name" = "Boulevard Slack Suit", "woman" = FALSE, "category" = "lounge", "unlock" = null),
			list("id" = 26, "name" = "Parlour Dress", "woman" = TRUE, "category" = "classic", "unlock" = null),
			list("id" = 27, "name" = "Promenade Gown", "woman" = TRUE, "category" = "classic", "unlock" = null),
			list("id" = 28, "name" = "Velvet Salon Dress", "woman" = TRUE, "category" = "evening", "unlock" = null))
	return meta

/// Modular outerwear (slot_wear_suit): id -> list("name", "path", "category").
/proc/hotel_suits()
	var/static/list/suits = null
	if (!suits)
		suits = list(
			"black_suit" = list("name" = "Tailored Black Coat", "path" = /obj/item/clothing/suit/storage/jacket/black_suit, "category" = "formal"),
			"deep_black_suit" = list("name" = "Midnight Dinner Coat", "path" = /obj/item/clothing/suit/storage/jacket/really_black_suit, "category" = "formal"),
			"burgundy_suit" = list("name" = "Burgundy Dinner Jacket", "path" = /obj/item/clothing/suit/storage/jacket/burgundy_suit, "category" = "formal"),
			"black_vest" = list("name" = "Charcoal Waistcoat", "path" = /obj/item/clothing/suit/storage/jacket/blackvest, "category" = "lounge"),
			"blue_vest" = list("name" = "Sapphire Waistcoat", "path" = /obj/item/clothing/suit/storage/jacket/bluevest, "category" = "lounge"),
			"olive_vest" = list("name" = "Olive Waistcoat", "path" = /obj/item/clothing/suit/storage/jacket/olivevest, "category" = "lounge"),
			"cream_jacket" = list("name" = "Cream Lounge Jacket", "path" = /obj/item/clothing/suit/storage/jacket/texan, "category" = "lounge"),
			"leather_overcoat" = list("name" = "Brown Leather Overcoat", "path" = /obj/item/clothing/suit/storage/jacket/leatherovercoat1, "category" = "coats"),
			"black_overcoat" = list("name" = "Black Leather Overcoat", "path" = /obj/item/clothing/suit/storage/jacket/leatherovercoat2, "category" = "coats"),
			"bomber_brown" = list("name" = "Leather Aviator Jacket", "path" = /obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown, "category" = "coats"),
			"bomber_black" = list("name" = "Black Bomber Jacket", "path" = /obj/item/clothing/suit/storage/coat/ww2/bomberjacketblack, "category" = "coats"),
			"velvet_coat" = list("name" = "Plum Velvet Coat", "path" = /obj/item/clothing/suit/pimpsuit, "category" = "evening"),
			"long_navy_coat" = list("name" = "Navy Long Coat", "path" = /obj/item/clothing/suit/storage/coat/bizarre_coat, "category" = "coats"),
			"hawaiian_blue" = list("name" = "Blue Aloha Overshirt", "path" = /obj/item/clothing/suit/hawaiian, "category" = "resort"),
			"hawaiian_orange" = list("name" = "Coral Aloha Overshirt", "path" = /obj/item/clothing/suit/hawaiian/orange, "category" = "resort"),
			"hawaiian_purple" = list("name" = "Orchid Aloha Overshirt", "path" = /obj/item/clothing/suit/hawaiian/purple, "category" = "resort"),
			"hawaiian_green" = list("name" = "Palm Aloha Overshirt", "path" = /obj/item/clothing/suit/hawaiian/green, "category" = "resort"))
	return suits

/proc/hotel_suits_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list()
		var/list/all_suits = hotel_suits()
		for (var/id in all_suits)
			var/list/S = all_suits[id]
			meta += list(list("id" = id, "name" = S["name"], "category" = S["category"]))
	return meta

/// Modular headwear (slot_head): id -> list("name", "path", "metal"?, "tint"?).
/proc/hotel_headwear()
	var/static/list/hats = null
	if (!hats)
		hats = list(
			"hairflower" = list("name" = "Hair Flower Pin", "path" = /obj/item/clothing/head/hairflower, "tint" = null),
			"circlet_gold" = list("name" = "Gold Circlet", "path" = /obj/item/clothing/head/circlet, "metal" = "gold", "tint" = "gem"),
			"circlet_silver" = list("name" = "Silver Circlet", "path" = /obj/item/clothing/head/circlet, "metal" = "silver", "tint" = "gem"),
			"circlet_brass" = list("name" = "Brass Circlet", "path" = /obj/item/clothing/head/circlet, "metal" = "brass", "tint" = "gem"),
			"flat_cap" = list("name" = "Tweed Flat Cap", "path" = /obj/item/clothing/head/peakyblinder, "tint" = null),
			"feather_trilby" = list("name" = "Feather Trilby", "path" = /obj/item/clothing/head/feathertrilby, "tint" = null),
			"top_hat" = list("name" = "Silk Top Hat", "path" = /obj/item/clothing/head/tophat, "tint" = null),
			"beaver_hat" = list("name" = "Felt Beaver Hat", "path" = /obj/item/clothing/head/beaverhat, "tint" = null),
			"fez" = list("name" = "Crimson Fez", "path" = /obj/item/clothing/head/fez, "tint" = null),
			"velvet_hat" = list("name" = "Wide-Brim Velvet Hat", "path" = /obj/item/clothing/head/pimphat, "tint" = null),
			"navy_cap" = list("name" = "Navy Visor Cap", "path" = /obj/item/clothing/head/bizarre_hat, "tint" = null))
	return hats

/proc/hotel_headwear_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list()
		var/list/all_hats = hotel_headwear()
		for (var/id in all_hats)
			var/list/H = all_hats[id]
			meta += list(list("id" = id, "name" = H["name"], "tint" = H["tint"]))
	return meta

/// Modular eyewear (slot_eyes): id -> list("name", "path").
/proc/hotel_eyewear()
	var/static/list/glasses = null
	if (!glasses)
		glasses = list(
			"sunglasses" = list("name" = "Classic Sunglasses", "path" = /obj/item/clothing/glasses/sunglasses),
			"large_sunglasses" = list("name" = "Oversized Shades", "path" = /obj/item/clothing/glasses/sunglasses/large),
			"regular" = list("name" = "Reading Glasses", "path" = /obj/item/clothing/glasses/regular),
			"hipster" = list("name" = "Horn-Rimmed Frames", "path" = /obj/item/clothing/glasses/regular/hipster),
			"circle" = list("name" = "Round Wire Frames", "path" = /obj/item/clothing/glasses/regular/circle),
			"monocle" = list("name" = "Monocle", "path" = /obj/item/clothing/glasses/monocle),
			"eyepatch" = list("name" = "Eyepatch", "path" = /obj/item/clothing/glasses/eyepatch),
			"rose_tint" = list("name" = "Rose Vintage Lenses", "path" = /obj/item/clothing/glasses/redglasses),
			"blue_tint" = list("name" = "Cobalt Vintage Lenses", "path" = /obj/item/clothing/glasses/blueglasses),
			"green_tint" = list("name" = "Emerald Vintage Lenses", "path" = /obj/item/clothing/glasses/greenglasses),
			"amber_tint" = list("name" = "Amber Vintage Lenses", "path" = /obj/item/clothing/glasses/yellowglasses),
			"forest_frames" = list("name" = "Forest Tinted Glasses", "path" = /obj/item/clothing/glasses/gglasses))
	return glasses

/proc/hotel_eyewear_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list()
		var/list/all_glasses = hotel_eyewear()
		for (var/id in all_glasses)
			var/list/G = all_glasses[id]
			meta += list(list("id" = id, "name" = G["name"]))
	return meta

/// Neckwear and clothing jewellery (attached to w_uniform): id -> list("name", "path", "metal"?, "tint"?).
/proc/hotel_neckwear()
	var/static/list/necks = null
	if (!necks)
		necks = list(
			"tie" = list("name" = "Silk Necktie", "path" = /obj/item/clothing/accessory/custom/tie, "tint" = "cloth"),
			"bowtie" = list("name" = "Bowtie", "path" = /obj/item/clothing/accessory/custom/bowtie, "tint" = "cloth"),
			"scarf" = list("name" = "Draped Scarf", "path" = /obj/item/clothing/accessory/custom/scarf, "tint" = "cloth"),
			"sash" = list("name" = "Dress Sash", "path" = /obj/item/clothing/accessory/custom/sash, "tint" = "cloth"),
			"cape" = list("name" = "Shoulder Cape", "path" = /obj/item/clothing/accessory/custom/cape, "tint" = "cloth"),
			"gold_necklace" = list("name" = "Gold Necklace", "path" = /obj/item/clothing/accessory/necklace/gold, "tint" = "gem"),
			"silver_necklace" = list("name" = "Silver Necklace", "path" = /obj/item/clothing/accessory/necklace/silver, "tint" = "gem"),
			"copper_necklace" = list("name" = "Copper Necklace", "path" = /obj/item/clothing/accessory/necklace/copper, "tint" = "gem"),
			"bead_necklace" = list("name" = "Beaded Necklace", "path" = /obj/item/clothing/accessory/necklace/bead, "tint" = null),
			"locket" = list("name" = "Silver Locket", "path" = /obj/item/clothing/accessory/locket, "tint" = null),
			"pendant_gold" = list("name" = "Gold Pendant", "path" = /obj/item/clothing/accessory/jewellery/pendant, "metal" = "gold", "tint" = "gem"),
			"pendant_silver" = list("name" = "Silver Pendant", "path" = /obj/item/clothing/accessory/jewellery/pendant, "metal" = "silver", "tint" = "gem"),
			"brooch_gold" = list("name" = "Gold Brooch", "path" = /obj/item/clothing/accessory/jewellery/brooch, "metal" = "gold", "tint" = "gem"),
			"brooch_silver" = list("name" = "Silver Brooch", "path" = /obj/item/clothing/accessory/jewellery/brooch, "metal" = "silver", "tint" = "gem"))
	return necks

/proc/hotel_neckwear_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list()
		var/list/all_necks = hotel_neckwear()
		for (var/id in all_necks)
			var/list/N = all_necks[id]
			meta += list(list("id" = id, "name" = N["name"], "tint" = N["tint"]))
	return meta

/// Modular gloves (slot_gloves): id -> list("name", "path").
/proc/hotel_gloves()
	var/static/list/gloves = null
	if (!gloves)
		gloves = list(
			"white" = list("name" = "White Evening Gloves", "path" = /obj/item/clothing/gloves/color/white),
			"black_leather" = list("name" = "Black Leather Gloves", "path" = /obj/item/clothing/gloves/thick/leather/black),
			"brown_leather" = list("name" = "Brown Leather Gloves", "path" = /obj/item/clothing/gloves/thick/leather/brown),
			"grey_leather" = list("name" = "Dove Grey Gloves", "path" = /obj/item/clothing/gloves/thick/leather/grey),
			"fingerless" = list("name" = "Fingerless Gloves", "path" = /obj/item/clothing/gloves/fingerless))
	return gloves

/proc/hotel_gloves_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list()
		var/list/all_gloves = hotel_gloves()
		for (var/id in all_gloves)
			var/list/G = all_gloves[id]
			meta += list(list("id" = id, "name" = G["name"]))
	return meta

/// Modular footwear overrides (slot_shoes): id -> list("name", "path").
/proc/hotel_footwear()
	var/static/list/shoes = null
	if (!shoes)
		shoes = list(
			"laceup" = list("name" = "Black Oxford Laceups", "path" = /obj/item/clothing/shoes/laceup),
			"brown_laceup" = list("name" = "Cognac Oxford Laceups", "path" = /obj/item/clothing/shoes/laceup/brown),
			"grey_laceup" = list("name" = "Slate Laceups", "path" = /obj/item/clothing/shoes/laceup/grey),
			"white_laceup" = list("name" = "White Dress Laceups", "path" = /obj/item/clothing/shoes/laceup/white),
			"gator_laceup" = list("name" = "Alligator Scale Laceups", "path" = /obj/item/clothing/shoes/gator_laceup),
			"black" = list("name" = "Black Dress Shoes", "path" = /obj/item/clothing/shoes/black),
			"leather" = list("name" = "Polished Leather Shoes", "path" = /obj/item/clothing/shoes/leather),
			"sandals" = list("name" = "Resort Sandals", "path" = /obj/item/clothing/shoes/sandal),
			"flipflops" = list("name" = "Pool Flip-Flops", "path" = /obj/item/clothing/shoes/flipflops),
			"sneakers" = list("name" = "Casual Sneakers", "path" = /obj/item/clothing/shoes/sneakers/courier),
			"black_boots" = list("name" = "Black Riding Boots", "path" = /obj/item/clothing/shoes/riding1),
			"brown_boots" = list("name" = "Tan Riding Boots", "path" = /obj/item/clothing/shoes/riding2),
			"slippers" = list("name" = "Plush Bunny Slippers", "path" = /obj/item/clothing/shoes/slippers))
	return shoes

/proc/hotel_footwear_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list()
		var/list/all_shoes = hotel_footwear()
		for (var/id in all_shoes)
			var/list/S = all_shoes[id]
			meta += list(list("id" = id, "name" = S["name"]))
	return meta

/// Metadata from dressmaking.dm so guests can tailor multi-panel garments or import C13CLOTH design codes.
/proc/hotel_tailoring_meta()
	var/static/list/meta = null
	if (!meta)
		meta = list()
		var/list/wanted = list(
			// Base clothing (under)
			"made_shirt", "made_gown", "made_tunic", "modern", "modern_baggy", "modern_short",
			"layered_dress", "buttoned_dress", "laced_dress", "pyjamas", "renaissance",
			"colonial", "short_colonial", "victorian_uniform", "haori", "toga", "stola", "long_tunic",
			// Outerwear (suit)
			"made_jacket", "made_coat", "made_cloak", "blazer", "cloth_jacket", "hoodie",
			"tracksuit", "haori_jacket", "poncho", "colonial_jacket", "colonial_coat",
			// Headwear (head)
			"made_round_hat", "made_soft_hat", "made_tall_hat", "made_pointed_hat",
			"beret", "beanie", "bandana", "feathered_cap", "peaked_cap", "field_cap", "noble_hat", "hood", "hijab",
			// Gloves, footwear, and belts
			"made_gloves", "made_long_gloves",
			"made_shoes", "made_boots", "made_tall_boots",
			"made_belt", "made_wide_belt", "made_sash")
		var/list/catalogue = tailoring_bodies()
		for (var/body_id in wanted)
			var/list/B = catalogue[body_id]
			if (!islist(B))
				continue
			var/list/opts_out = list()
			var/list/options = B["options"]
			if (islist(options))
				for (var/opt_label in options)
					var/list/variants = options[opt_label]
					var/list/vnames = list()
					for (var/vname in variants)
						vnames += vname
					opts_out += list(list("label" = opt_label, "variants" = vnames))
			var/list/fabrics = list()
			var/list/raw_fabrics = islist(B["fabrics"]) ? B["fabrics"] : list("cloth", "woolcloth", "silk")
			for (var/fk in raw_fabrics)
				fabrics += "[fk]"
			var/list/plain_labels = list()
			for (var/lbl in tailoring_piece_labels(B))
				plain_labels += "[lbl]"
			meta += list(list(
				"id" = body_id,
				"name" = B["name"],
				"slot" = B["slot"],
				"labels" = plain_labels,
				"options" = opts_out,
				"fabrics" = fabrics))
	return meta

/// Hair styles available in the look editor (every name matches an active style in appearance.dm).
/proc/hotel_hairs_male()
	var/static/list/hairs = null
	if (!hairs)
		hairs = list(
			"Short Hair", "Cut Hair", "Crewcut", "Parted", "Parted Short", "Slick", "Buzzcut", "Buzzcut Alt",
			"Pompadour", "Quiff", "Bedhead", "Bedhead 2", "Bedhead 3", "Fade", "Low Fade", "Medium Fade",
			"High Fade", "Grown Fade", "Undercut", "Side Undercut", "Regulation Cut", "Average Joe",
			"Gelled Back", "Side-Swept", "Short-Swept", "Swept-Back", "Business 1", "Business 2", "Business 3",
			"CIA", "Mulder", "Combover", "Father", "Flat Top", "Bowl", "Chad", "Adam Jensen Hair", "Joestar",
			"Volaju", "Wheeler", "Spiky", "Short Spiked", "Half-banged Hair", "Half-banged Hair Alt",
			"Shoulder-length Hair", "Bun", "Ronin", "Afro", "Afro 2", "Big Afro", "Dreadlocks", "Rows",
			"Rows Dual Tail", "Mohawk", "Mullet Hawk", "Devil Lock", "Jewlocks", "Trimmed", "High Tight",
			"Skinhead", "Balding Hair", "Thinning", "Thinning Front", "Thinning Rear", "Bald")
	return hairs

/proc/hotel_hairs_female()
	var/static/list/hairs = null
	if (!hairs)
		hairs = list(
			"Long Hair", "Long Hair Alt", "Ponytail 1", "Ponytail 2", "Ponytail 3", "Ponytail 4",
			"Side Ponytail", "Bun", "Updo", "Bob", "Bobcurl", "Shoulder-length Hair",
			"Shoulder-length Hair Alt", "Flaired Hair", "Curls", "Gentle", "Feather", "Ombre",
			"Hime Cut", "Pigtails", "Beehive", "Beehive 2", "Scully", "Mia", "Long Emo",
			"Half-banged Hair", "Half-banged Hair Alt", "Side-Swept", "Short-Swept", "Swept-Back",
			"Parted", "Parted Short", "Short Hair", "Cut Hair", "Bedhead", "Bedhead 2", "Bedhead 3",
			"Side Undercut", "Regulation Cut", "Wheeler", "Volaju", "Ronin", "Afro", "Afro 2",
			"Dreadlocks", "Rows", "Rows Dual Tail", "Spiky", "Short Spiked", "Mohawk", "Mullet Hawk",
			"Devil Lock", "Buzzcut Alt", "Trimmed", "High Tight", "Skinhead", "Bald")
	return hairs

/proc/hotel_all_hairs()
	var/static/list/all_hairs = null
	if (!all_hairs)
		all_hairs = list()
		for (var/h in hotel_hairs_male())
			if (!(h in all_hairs))
				all_hairs += h
		for (var/h in hotel_hairs_female())
			if (!(h in all_hairs))
				all_hairs += h
	return all_hairs

/// Facial hair styles available in the look editor (every name matches appearance.dm).
/proc/hotel_facial_hairs()
	var/static/list/fhairs = null
	if (!fhairs)
		fhairs = list(
			"Shaved", "3 O'clock Shadow", "5 O'clock Shadow", "7 O'clock Shadow",
			"3 O'clock Shadow and Mustache", "5 O'clock Shadow and Mustache", "7 O'clock Shadow and Mustache",
			"Short Facial Hair", "Watson Mustache", "Selleck Mustache", "Van Dyke Mustache",
			"Walrus Mustache", "Square Mustache", "Hulk Hogan Mustache", "Goatee", "Chinstrap",
			"Adam Jensen Beard", "Elvis Sideburns", "Mutton Chops", "Mutton Chops and Moustache",
			"Abraham Lincoln Beard", "Medium Beard", "Full Beard", "Long Beard", "Very Long Beard",
			"Sailor Beard", "Lumberjack Beard", "Biker Beard", "Dwarf Beard", "Volaju", "Neckbeard")
	return fhairs

/// Hair colour swatches available in the look editor (custom #rrggbb colours are also accepted).
/proc/hotel_hair_colours()
	var/static/list/colours = null
	if (!colours)
		colours = list(
			"#18181d", "#1e1e24", "#2b1d14", "#3d271a", "#4a3020", "#6e4426",
			"#8b5a2b", "#a3703c", "#c9a063", "#e2c48d", "#8a3a22", "#b54b28",
			"#3a3a40", "#767984", "#d9d9e0", "#b84a62", "#7a3b8f", "#3c6e8f")
	return colours

/// Eye colour swatches available in the look editor (custom #rrggbb colours are also accepted).
/proc/hotel_eye_colours()
	var/static/list/colours = null
	if (!colours)
		colours = list(
			list("hex" = "#362316", "name" = "Espresso"),
			list("hex" = "#5a4028", "name" = "Warm Brown"),
			list("hex" = "#7b5c34", "name" = "Hazel"),
			list("hex" = "#a87628", "name" = "Amber"),
			list("hex" = "#4b6b88", "name" = "Steel Blue"),
			list("hex" = "#6fa3c7", "name" = "Ice Blue"),
			list("hex" = "#3d6e57", "name" = "Emerald"),
			list("hex" = "#5e8266", "name" = "Sage Green"),
			list("hex" = "#555b66", "name" = "Storm Grey"),
			list("hex" = "#7a8594", "name" = "Silver"),
			list("hex" = "#6e528a", "name" = "Violet"),
			list("hex" = "#8f3c4c", "name" = "Garnet"))
	return colours

/// Fabric & gemstone accent colour swatches for ties, scarves, tailoring and jewellery stones.
/proc/hotel_accent_colours()
	var/static/list/colours = null
	if (!colours)
		colours = list(
			"#8b2635", "#c84b31", "#d49a3a", "#e8dec9", "#f4f1ea", "#2b3a4a",
			"#1f4e5f", "#3c6e8f", "#2e5a44", "#6b8e78", "#5a3d7a", "#9a4f78",
			"#4a3525", "#7a583b", "#4a525a", "#1c1e22")
	return colours

/// Skin tones available in the look editor.
/proc/hotel_skins()
	var/static/list/skins = null
	if (!skins)
		skins = list(
			list("tone" = 20, "name" = "Porcelain", "hex" = "#fbe0c9"),
			list("tone" = 10, "name" = "Ivory", "hex" = "#f6d4b8"),
			list("tone" = 0, "name" = "Fair", "hex" = "#f1c7a6"),
			list("tone" = -20, "name" = "Light", "hex" = "#e0af8b"),
			list("tone" = -32, "name" = "Sand", "hex" = "#d49f78"),
			list("tone" = -45, "name" = "Warm", "hex" = "#c78e65"),
			list("tone" = -62, "name" = "Olive", "hex" = "#b37b54"),
			list("tone" = -80, "name" = "Tan", "hex" = "#9e6844"),
			list("tone" = -100, "name" = "Amber", "hex" = "#865436"),
			list("tone" = -120, "name" = "Deep", "hex" = "#6e4229"),
			list("tone" = -135, "name" = "Umber", "hex" = "#5a3520"),
			list("tone" = -150, "name" = "Rich", "hex" = "#472919"))
	return skins

/proc/hotel_skin_tones()
	var/static/list/tones = null
	if (!tones)
		tones = list(20, 10, 0, -20, -32, -45, -62, -80, -100, -120, -135, -150)
	return tones

/// Available drink kinds guests can hold.
/proc/hotel_drinks()
	var/static/list/drinks = null
	if (!drinks)
		drinks = list("water", "coffee", "tea", "cocktail", "soda")
	return drinks

/// The dances of the hotel, in the order the page lists them.
/proc/hotel_dances()
	return list("sway", "two step", "disco", "twist", "shuffle", "moonwalk", "charleston", "robot", "floss", "running man", "hip roll", "arm wave", "raise the roof", "jig", "flamenco", "star jump")

/// The gestures of the hotel, in the order the page lists them.
/proc/hotel_gestures()
	return list("wave", "bow", "laugh", "clap", "shrug", "nod", "high five", "beckon", "yawn", "salute")

/// Validates a C13CLOTH design code for a specific slot ("under", "suit", "head", "gloves", "shoes", "belt").
/proc/hotel_tailored_code_valid(code, expected_slot)
	if (!istext(code) || !findtext(code, "C13CLOTH/"))
		return FALSE
	var/list/D = tailoring_parse_design_code(code)
	if (!islist(D))
		return FALSE
	var/list/B = tailoring_body(D["body"])
	return islist(B) && B["slot"] == expected_slot

/// Builds a tailored clothing item from a validated C13CLOTH code, or null.
/proc/hotel_make_tailored(code, expected_slot, fabric = null)
	if (!hotel_tailored_code_valid(code, expected_slot))
		return null
	var/list/D = tailoring_parse_design_code(code)
	var/list/B = tailoring_body(D["body"])
	var/garment_path = tailoring_garment_type(B)
	var/obj/item/clothing/C = new garment_path(null)
	C.design_body = D["body"]
	C.design_colors = D["colors"]
	C.design_pieces = D["pieces"]
	if (istext(fabric) && length(fabric) && tailoring_body_fits(D["body"], fabric))
		C.design_fabric = fabric
	if (!C.tailoring_refresh())
		qdel(C)
		return null
	return C

/// Default look spec dictionary.
/proc/hotel_default_look_spec()
	return list(
		"woman" = FALSE,
		"outfit" = 1,
		"hair" = "Short Hair",
		"hair_colour" = "#4a3020",
		"hair_design" = null,
		"facial_hair" = "Shaved",
		"facial_colour" = "",
		"eye_colour" = "#5a4028",
		"skin" = 0,
		"custom_under" = "",
		"under_fabric" = "",
		"suit" = "",
		"shoes" = "",
		"head" = "",
		"glasses" = "",
		"neck" = "",
		"neck_colour" = "#8b2635",
		"gloves" = "",
		"belt" = "",
		"badge" = "guest",
		"drink" = "")

/// Builds a randomized starter look spec.
/proc/hotel_random_look_spec()
	var/list/spec = hotel_default_look_spec()
	var/list/meta = hotel_outfit_meta()
	var/list/open_outfits = list()
	for (var/list/M in meta)
		if (!M["unlock"])
			open_outfits += M["id"]
	var/o = pick(open_outfits)
	var/is_woman = length(hotel_outfits()[o]) > 2
	spec["outfit"] = o
	spec["woman"] = is_woman
	spec["hair"] = is_woman ? pick("Long Hair", "Ponytail 1", "Bun", "Bob", "Shoulder-length Hair", "Curls", "Updo") : pick("Short Hair", "Cut Hair", "Crewcut", "Parted", "Slick", "Quiff", "Pompadour")
	spec["hair_colour"] = pick("#2b1d14", "#4a3020", "#6e4426", "#a3703c", "#c9a063", "#8a3a22", "#3a3a40")
	spec["eye_colour"] = pick("#362316", "#5a4028", "#7b5c34", "#4b6b88", "#3d6e57", "#555b66")
	spec["skin"] = pick(10, 0, 0, -20, -45, -80, -120)
	return spec

/// Extracts a look spec dictionary from an active guest.
/datum/hotel_guest/proc/look_spec()
	return list(
		"woman" = !!woman,
		"outfit" = outfit,
		"hair" = hair,
		"hair_colour" = hair_colour,
		"hair_design" = islist(hair_design) && hair_design.len == 3 ? hair_design.Copy() : null,
		"facial_hair" = facial_hair || "Shaved",
		"facial_colour" = facial_colour || "",
		"eye_colour" = hotel_hex_valid(eye_colour) ? lowertext(eye_colour) : "#5a4028",
		"skin" = skin,
		"custom_under" = custom_under || "",
		"under_fabric" = under_fabric || "",
		"suit" = suit || "",
		"shoes" = shoes || "",
		"head" = head || "",
		"glasses" = glasses || "",
		"neck" = neck || "",
		"neck_colour" = neck_colour || "",
		"gloves" = gloves || "",
		"belt" = belt || "",
		"badge" = badge,
		"drink" = sips > 0 && drink ? drink : "")

/// Extracts a look spec dictionary from a saved profile record.
/proc/hotel_profile_look_spec(list/P)
	var/list/spec = hotel_default_look_spec()
	if (!islist(P))
		return spec
	var/list/outfits = hotel_outfits()
	if (isnum(P["outfit"]))
		var/o = round(P["outfit"])
		if (o >= 1 && o <= outfits.len)
			spec["outfit"] = o
	spec["woman"] = !!P["woman"]
	if (istext(P["hair"]) && (P["hair"] in hotel_all_hairs()))
		spec["hair"] = P["hair"]
	if (istext(P["hair_colour"]) && hotel_hex_valid(P["hair_colour"]))
		spec["hair_colour"] = lowertext(P["hair_colour"])
	if (islist(P["hair_design"]) && length(P["hair_design"]) == 3)
		var/list/hd = P["hair_design"]
		if ((hd[1] in hotel_all_hairs()) && (hd[2] in hotel_all_hairs()) && (hd[3] in hotel_all_hairs()))
			spec["hair_design"] = list(hd[1], hd[2], hd[3])
	if (istext(P["facial_hair"]) && (P["facial_hair"] in hotel_facial_hairs()))
		spec["facial_hair"] = P["facial_hair"]
	if (istext(P["facial_colour"]) && (!length(P["facial_colour"]) || hotel_hex_valid(P["facial_colour"])))
		spec["facial_colour"] = lowertext(P["facial_colour"])
	if (istext(P["eye_colour"]) && hotel_hex_valid(P["eye_colour"]))
		spec["eye_colour"] = lowertext(P["eye_colour"])
	if (isnum(P["skin"]) && (round(P["skin"]) in hotel_skin_tones()))
		spec["skin"] = round(P["skin"])
	if (istext(P["custom_under"]) && (!length(P["custom_under"]) || hotel_tailored_code_valid(P["custom_under"], "under")))
		spec["custom_under"] = P["custom_under"]
	if (istext(P["under_fabric"]) && (P["under_fabric"] in list("", "cloth", "woolcloth", "silk", "leather")))
		spec["under_fabric"] = P["under_fabric"]
	if (istext(P["suit"]) && (!length(P["suit"]) || hotel_suits()[P["suit"]] || hotel_tailored_code_valid(P["suit"], "suit")))
		spec["suit"] = P["suit"]
	if (istext(P["shoes"]) && (!length(P["shoes"]) || hotel_footwear()[P["shoes"]] || hotel_tailored_code_valid(P["shoes"], "shoes")))
		spec["shoes"] = P["shoes"]
	if (istext(P["head"]) && (!length(P["head"]) || hotel_headwear()[P["head"]] || hotel_tailored_code_valid(P["head"], "head")))
		spec["head"] = P["head"]
	if (istext(P["glasses"]) && (!length(P["glasses"]) || hotel_eyewear()[P["glasses"]]))
		spec["glasses"] = P["glasses"]
	if (istext(P["neck"]) && (!length(P["neck"]) || hotel_neckwear()[P["neck"]]))
		spec["neck"] = P["neck"]
	if (istext(P["neck_colour"]) && (!length(P["neck_colour"]) || hotel_hex_valid(P["neck_colour"])))
		spec["neck_colour"] = lowertext(P["neck_colour"])
	if (istext(P["gloves"]) && (!length(P["gloves"]) || hotel_gloves()[P["gloves"]] || hotel_tailored_code_valid(P["gloves"], "gloves")))
		spec["gloves"] = P["gloves"]
	if (istext(P["belt"]) && (!length(P["belt"]) || hotel_tailored_code_valid(P["belt"], "belt")))
		spec["belt"] = P["belt"]
	var/list/earned = islist(P["badges_earned"]) ? P["badges_earned"] : list("guest")
	spec["badge"] = (P["badge"] == null || P["badge"] == "") ? null : ((P["badge"] in earned) ? P["badge"] : "guest")
	return spec

/// Validates and merges a look patch `req` onto `base`. Returns list("spec" = spec) or list("error" = msg).
/proc/hotel_clean_look_spec(list/base, list/req, list/earned, allow_locked = FALSE)
	var/list/spec = base ? base.Copy() : hotel_default_look_spec()
	if (!islist(req))
		return list("spec" = spec)
	var/list/outfits = hotel_outfits()
	var/list/meta = hotel_outfit_meta()
	if ("woman" in req)
		spec["woman"] = !!req["woman"]
	if (("outfit" in req) && req["outfit"] != null && req["outfit"] != "")
		var/o = isnum(req["outfit"]) ? round(req["outfit"]) : round(text2num("[req["outfit"]]"))
		if (!isnum(o) || o < 1 || o > outfits.len)
			return list("error" = "That outfit does not exist.")
		var/list/M = meta[o]
		if (!allow_locked && M["unlock"] && !(M["unlock"] in earned))
			return list("error" = "That outfit is locked.")
		spec["outfit"] = o
	if (istext(req["hair"]) && length(req["hair"]))
		if (!(req["hair"] in hotel_all_hairs()))
			return list("error" = "That hairstyle is not available.")
		spec["hair"] = req["hair"]
	if ("hair_design" in req)
		var/hd = req["hair_design"]
		if (!hd || (islist(hd) && !length(hd)) || hd == "")
			spec["hair_design"] = null
		else if (islist(hd) && length(hd) == 3)
			var/list/hd_list = hd
			var/list/allowed_zone = spec["woman"] ? hotel_hairs_female() : hotel_hairs_male()
			for (var/z = 1 to 3)
				if (!istext(hd_list[z]) || !(hd_list[z] in allowed_zone))
					return list("error" = "One of those mixed hair zones does not fit this body style.")
			spec["hair_design"] = list(hd_list[1], hd_list[2], hd_list[3])
		else
			return list("error" = "Custom hair mixing needs three zones.")
	else if (islist(spec["hair_design"]) && length(spec["hair_design"]) == 3)
		// Clear custom 3-zone design if body style changed and made a zone incompatible.
		var/list/allowed_now = spec["woman"] ? hotel_hairs_female() : hotel_hairs_male()
		var/list/cur_hd = spec["hair_design"]
		if (!(cur_hd[1] in allowed_now) || !(cur_hd[2] in allowed_now) || !(cur_hd[3] in allowed_now))
			spec["hair_design"] = null
	if (istext(req["hair_colour"]) && length(req["hair_colour"]))
		var/col = lowertext(req["hair_colour"])
		if (!hotel_hex_valid(col))
			return list("error" = "That hair colour is not valid.")
		spec["hair_colour"] = col
	if (istext(req["facial_hair"]) && length(req["facial_hair"]))
		if (!(req["facial_hair"] in hotel_facial_hairs()))
			return list("error" = "That facial hair style is not available.")
		spec["facial_hair"] = req["facial_hair"]
	if (("facial_colour" in req) && istext(req["facial_colour"]))
		var/fcol = lowertext(req["facial_colour"])
		if (length(fcol) && !hotel_hex_valid(fcol))
			return list("error" = "That facial hair colour is not valid.")
		spec["facial_colour"] = fcol
	if (istext(req["eye_colour"]) && length(req["eye_colour"]))
		var/ecol = lowertext(req["eye_colour"])
		if (!hotel_hex_valid(ecol))
			return list("error" = "That eye colour is not valid.")
		spec["eye_colour"] = ecol
	if (("skin" in req) && req["skin"] != null && req["skin"] != "")
		var/s = isnum(req["skin"]) ? round(req["skin"]) : round(text2num("[req["skin"]]"))
		if (!isnum(s) || !(s in hotel_skin_tones()))
			return list("error" = "That skin tone is not available.")
		spec["skin"] = s
	if (("custom_under" in req) && istext(req["custom_under"]))
		var/cu = trim(req["custom_under"])
		if (length(cu) && !hotel_tailored_code_valid(cu, "under"))
			return list("error" = "That clothing design code is not a valid base garment.")
		spec["custom_under"] = cu
	if (("under_fabric" in req) && istext(req["under_fabric"]))
		var/uf = lowertext(trim(req["under_fabric"]))
		if (!(uf in list("", "cloth", "woolcloth", "silk", "leather")))
			return list("error" = "That fabric is not available.")
		spec["under_fabric"] = uf
	if (("suit" in req) && istext(req["suit"]))
		var/su = trim(req["suit"])
		if (length(su) && !hotel_suits()[su] && !hotel_tailored_code_valid(su, "suit"))
			return list("error" = "That outerwear is not available.")
		spec["suit"] = su
	if (("shoes" in req) && istext(req["shoes"]))
		var/sh = trim(req["shoes"])
		if (length(sh) && !hotel_footwear()[sh] && !hotel_tailored_code_valid(sh, "shoes"))
			return list("error" = "That footwear is not available.")
		spec["shoes"] = sh
	if (("head" in req) && istext(req["head"]))
		var/hdw = trim(req["head"])
		if (length(hdw) && !hotel_headwear()[hdw] && !hotel_tailored_code_valid(hdw, "head"))
			return list("error" = "That headwear is not available.")
		spec["head"] = hdw
	if (("glasses" in req) && istext(req["glasses"]))
		var/gl = trim(req["glasses"])
		if (length(gl) && !hotel_eyewear()[gl])
			return list("error" = "That eyewear is not available.")
		spec["glasses"] = gl
	if (("neck" in req) && istext(req["neck"]))
		var/nk = trim(req["neck"])
		if (length(nk) && !hotel_neckwear()[nk])
			return list("error" = "That neckwear is not available.")
		spec["neck"] = nk
	if (("neck_colour" in req) && istext(req["neck_colour"]))
		var/ncol = lowertext(trim(req["neck_colour"]))
		if (length(ncol) && !hotel_hex_valid(ncol))
			return list("error" = "That accent colour is not valid.")
		spec["neck_colour"] = ncol
	if (("gloves" in req) && istext(req["gloves"]))
		var/gv = trim(req["gloves"])
		if (length(gv) && !hotel_gloves()[gv] && !hotel_tailored_code_valid(gv, "gloves"))
			return list("error" = "Those gloves are not available.")
		spec["gloves"] = gv
	if (("belt" in req) && istext(req["belt"]))
		var/bl = trim(req["belt"])
		if (length(bl) && !hotel_tailored_code_valid(bl, "belt"))
			return list("error" = "That waist design is not available.")
		spec["belt"] = bl
	if (("badge" in req) && istext(req["badge"]))
		if (req["badge"] == "")
			spec["badge"] = null
		else if (!allow_locked && !(req["badge"] in earned))
			return list("error" = "You have not earned that badge yet.")
		else
			spec["badge"] = req["badge"]
	if (allow_locked && istext(req["drink"]))
		spec["drink"] = (req["drink"] in hotel_drinks()) ? req["drink"] : ""
	return list("spec" = spec)

/// Deterministic cache key for everything visible on a dressed body.
/proc/hotel_look_key(list/spec)
	var/hd_key = islist(spec["hair_design"]) && length(spec["hair_design"]) == 3 ? jointext(spec["hair_design"], "+") : "-"
	return "[spec["woman"] ? 1 : 0]|[spec["outfit"]]|[spec["custom_under"]]|[spec["under_fabric"]]|[spec["hair"]]|[hd_key]|[spec["hair_colour"]]|[spec["facial_hair"]]|[spec["facial_colour"]]|[spec["eye_colour"]]|[spec["skin"]]|[spec["suit"]]|[spec["shoes"]]|[spec["head"]]|[spec["glasses"]]|[spec["neck"]]|[spec["neck_colour"]]|[spec["gloves"]]|[spec["belt"]]|[spec["drink"] || 0]"

/// Applies a validated look spec onto an active guest.
/datum/hotel_guest/proc/apply_look_spec(list/spec)
	woman = !!spec["woman"]
	outfit = spec["outfit"]
	hair = spec["hair"]
	hair_colour = spec["hair_colour"]
	hair_design = islist(spec["hair_design"]) && length(spec["hair_design"]) == 3 ? spec["hair_design"].Copy() : null
	facial_hair = spec["facial_hair"] || "Shaved"
	facial_colour = spec["facial_colour"] || ""
	eye_colour = spec["eye_colour"] || "#5a4028"
	skin = spec["skin"]
	custom_under = spec["custom_under"] || ""
	under_fabric = spec["under_fabric"] || ""
	suit = spec["suit"] || ""
	shoes = spec["shoes"] || ""
	head = spec["head"] || ""
	glasses = spec["glasses"] || ""
	neck = spec["neck"] || ""
	neck_colour = spec["neck_colour"] || ""
	gloves = spec["gloves"] || ""
	belt = spec["belt"] || ""

/// Picks clothes, hair and skin.
/datum/hotel_guest/proc/dress_at_random()
	var/list/meta = hotel_outfit_meta()
	var/list/open_outfits = list()
	for (var/list/M in meta)
		if (!M["unlock"])
			open_outfits += M["id"]
	outfit = pick(open_outfits)
	woman = length(hotel_outfits()[outfit]) > 2
	hair = woman ? pick("Long Hair", "Ponytail 1", "Bun", "Bob", "Shoulder-length Hair") : pick("Short Hair", "Cut Hair", "Crewcut", "Parted", "Slick")
	hair_colour = pick("#2b1d14", "#4a3020", "#6e4426", "#a3703c", "#c9a063", "#8a3a22", "#3a3a40")
	hair_design = null
	facial_hair = "Shaved"
	facial_colour = ""
	eye_colour = pick("#362316", "#5a4028", "#7b5c34", "#4b6b88", "#3d6e57", "#555b66")
	skin = pick(0, 0, -20, -45, -80, -120)
	custom_under = ""
	under_fabric = ""
	suit = ""
	shoes = ""
	head = ""
	glasses = ""
	neck = ""
	gloves = ""
	belt = ""

/// Puts on the next unlocked outfit that suits them.
/datum/hotel_guest/proc/change()
	var/list/outfits = hotel_outfits()
	var/list/meta = hotel_outfit_meta()
	var/list/P = hotel.profile_of(player)
	var/list/earned = P["badges_earned"]
	for (var/step = 1 to outfits.len)
		outfit = outfit % outfits.len + 1
		var/list/M = meta[outfit]
		if ((length(outfits[outfit]) > 2) != woman)
			continue
		if (M["unlock"] && !(M["unlock"] in earned))
			continue
		break
	custom_under = ""
	wear()
	hotel.save_guest_profile(src)

/// Updates a guest's look from the look editor. Returns error text or null.
/datum/hotel_guest/proc/set_look(list/req)
	var/list/P = hotel.profile_of(player)
	var/list/earned = P["badges_earned"]
	var/list/res = hotel_clean_look_spec(look_spec(), req, earned, FALSE)
	if (res["error"])
		return res["error"]
	var/list/spec = res["spec"]
	apply_look_spec(spec)
	var/new_badge = spec["badge"]
	var/badge_changed = (badge != new_badge)
	badge = new_badge
	wear()
	if (badge_changed)
		room?.tell("badge", id, badge)
	hotel.save_guest_profile(src)
	return null

/// Takes a drink in the right hand.
/datum/hotel_guest/proc/take_drink(kind = "coffee")
	if (!(kind in hotel_drinks()))
		kind = "coffee"
	drink = kind
	sips = 4
	next_sip = world.time + 15
	wear()
	room?.tell("drink", id, drink)

/// Looks as they are dressed now, and tells the room when that is new.
/datum/hotel_guest/proc/wear()
	var/new_id = hotel.ensure_look(look_spec())
	if (look == new_id)
		return
	look = new_id
	room?.tell("look", id, look)

/// Registers or reuses a look id for `spec` and queues background limb cutting if needed.
/datum/hotel/proc/ensure_look(list/spec)
	var/now = hotel_look_key(spec)
	var/id = looks[now]
	if (!id)
		if (looks.len >= HOTEL_LOOKS_MAX)
			prune_looks()
		id = "[next_look_id++]"
		looks[now] = id
	look_specs[id] = spec.Copy()
	if (!drawn[id])
		want_look_id(id)
	return id

/// Evicts the older half of cached looks not currently worn by any active guest.
/datum/hotel/proc/prune_looks()
	var/list/active = list()
	for (var/gid in guests)
		var/datum/hotel_guest/G = guests[gid]
		if (G?.look)
			active[G.look] = TRUE
	var/removed = 0
	var/target = round(looks.len / 2)
	for (var/key in looks.Copy())
		var/lid = looks[key]
		if (active[lid] || (lid in to_draw))
			continue
		looks -= key
		drawn -= lid
		look_specs -= lid
		if (++removed >= target)
			break

/// Legacy wrapper so callers passing a guest still queue its current look.
/datum/hotel/proc/want_look(datum/hotel_guest/G)
	if (G?.look)
		if (!look_specs[G.look])
			look_specs[G.look] = G.look_spec()
		want_look_id(G.look)

/// Draws a queued look id in the background. One after the other, as there is one model, and never while somebody
/// waits for an answer: cutting an outfit sleeps when the world is busy.
/datum/hotel/proc/want_look_id(look_id)
	set waitfor = FALSE
	if (!look_id || drawn[look_id])
		return
	if (!(look_id in to_draw))
		to_draw += look_id
	if (drawing_looks)
		return
	drawing_looks = TRUE
	sleep(0)
	draw_waiting()

/// Draws the looks that wait, one after the other.
/datum/hotel/proc/draw_waiting()
	while (to_draw.len)
		var/id = to_draw[1]
		to_draw.Cut(1, 2)
		if (!drawn[id] && islist(look_specs[id]))
			try
				drawn[id] = draw_spec(look_specs[id])
			catch (var/exception/E)
				text2file("[E] [E.file]:[E.line]\n", "errors.txt")
	drawing_looks = FALSE

/// Recursively flattens nested sub-overlays of a worn item into single-level plain images so /datum/limb_outfit/cut() can bake multi-layer jewellery and gems.
/proc/hotel_collect_flat_leaves(mutable_appearance/parent, parent_icon, parent_color, parent_px, parent_py, base_layer, list/out)
	for (var/mutable_appearance/N as anything in parent.overlays)
		var/eff_icon = N.icon || parent_icon
		var/eff_color = (N.appearance_flags & RESET_COLOR) ? N.color : (N.color || parent_color)
		var/eff_px = parent_px + N.pixel_x + N.pixel_w
		var/eff_py = parent_py + N.pixel_y + N.pixel_z
		if (eff_icon)
			var/image/leaf = image(icon = eff_icon, icon_state = N.icon_state, layer = base_layer + (out.len + 1) * 0.0001)
			leaf.color = eff_color
			leaf.alpha = N.alpha
			leaf.pixel_x = eff_px
			leaf.pixel_y = eff_py
			out += leaf
		if (length(N.overlays))
			hotel_collect_flat_leaves(N, eff_icon, eff_color, eff_px, eff_py, base_layer, out)

/// Flattens multi-level or tinted parent overlays on H.overlays_standing before dance_rig cuts them into limbs.
/proc/hotel_flatten_mob_overlays(mob/living/human/H)
	if (!islist(H?.overlays_standing))
		return
	for (var/n = 1 to H.overlays_standing.len)
		var/image/I = H.overlays_standing[n]
		if (!istype(I) || !length(I.overlays))
			continue
		var/needs_flatten = !!I.color
		if (!needs_flatten)
			for (var/mutable_appearance/N as anything in I.overlays)
				if (length(N.overlays) || (N.appearance_flags & KEEP_APART))
					needs_flatten = TRUE
					break
		if (!needs_flatten)
			continue
		var/base_layer = I.layer > 0 ? I.layer : 4.0
		var/list/flat_leaves = list()
		hotel_collect_flat_leaves(I, I.icon, I.color, 0, 0, base_layer, flat_leaves)
		if (I.color && I.icon)
			var/st = limb_has_state(I.icon, I.icon_state) ? I.icon_state : ""
			var/icon/baked = limb_four_ways(I.icon, st)
			if (baked)
				baked.Blend(I.color, ICON_MULTIPLY)
				I.icon = baked
				I.icon_state = ""
				I.color = null
		I.overlays = flat_leaves

/// Wears every outfit once while the world starts, so their pictures are read from the disk before the first guest comes.
/// A busy disk would otherwise hold up the whole world then. Stops after half a minute; the rest is read when it is worn.
/datum/hotel/proc/try_on_outfits()
	var/started = world.timeofday
	var/datum/hotel_guest/G = new
	while (drawing_looks)
		sleep(1)
	drawing_looks = TRUE // there is one model: a guest who comes meanwhile waits for it
	for (var/i = 1 to length(hotel_outfits()))
		G.dress_at_random()
		G.outfit = i
		G.woman = length(hotel_outfits()[i]) > 2
		try
			draw_look(G)
		catch (var/exception/E)
			world.log << "Hotel Delphine: outfit [i] could not be drawn: [E] ([E.file]:[E.line])"
		if (world.timeofday - started > 300)
			break
	draw_waiting()
	world.log << "Hotel Delphine: open, with its pictures read in [round((world.timeofday - started) / 10, 0.1)] s."

/// Dresses the model as a guest and cuts that into limbs.
/datum/hotel/proc/draw_look(datum/hotel_guest/G)
	return draw_spec(G.look_spec())

/// Dresses the shared model from a normalized look spec and cuts that into limbs.
/datum/hotel/proc/draw_spec(list/spec)
	var/mob/living/human/H = model
	for (var/obj/item/I in H)
		if (!istype(I, /obj/item/organ))
			if (istype(I, /obj/item/clothing))
				var/obj/item/clothing/C = I
				for (var/obj/item/clothing/accessory/acc in C.accessories.Copy())
					C.accessories -= acc
					acc.has_suit = null
					qdel(acc)
			H.drop_from_inventory(I)
			qdel(I)
	H.gender = spec["woman"] ? FEMALE : MALE
	H.s_tone = isnum(spec["skin"]) ? spec["skin"] : 0
	H.h_growth = 4
	H.f_growth = 4
	var/ecol = hotel_hex_valid(spec["eye_colour"]) ? spec["eye_colour"] : "#5a4028"
	// Not change_eye_color(): that draws the body before its limbs have the new skin tone, and the game keeps that picture.
	H.r_eyes = hex2num(copytext(ecol, 2, 4))
	H.g_eyes = hex2num(copytext(ecol, 4, 6))
	H.b_eyes = hex2num(copytext(ecol, 6, 8))
	H.h_style = (istext(spec["hair"]) && (spec["hair"] in hotel_all_hairs())) ? spec["hair"] : "Short Hair"
	var/hcol = hotel_hex_valid(spec["hair_colour"]) ? spec["hair_colour"] : "#4a3020"
	H.r_hair = hex2num(copytext(hcol, 2, 4))
	H.g_hair = hex2num(copytext(hcol, 4, 6))
	H.b_hair = hex2num(copytext(hcol, 6, 8))
	H.hair_design = null
	if (islist(spec["hair_design"]) && length(spec["hair_design"]) == 3 && H.grooming_can_style(spec["hair_design"]))
		H.hair_design = spec["hair_design"].Copy()
	H.f_style = (istext(spec["facial_hair"]) && (spec["facial_hair"] in hotel_facial_hairs())) ? spec["facial_hair"] : "Shaved"
	var/fcol = hotel_hex_valid(spec["facial_colour"]) ? spec["facial_colour"] : hcol
	H.r_facial = hex2num(copytext(fcol, 2, 4))
	H.g_facial = hex2num(copytext(fcol, 4, 6))
	H.b_facial = hex2num(copytext(fcol, 6, 8))

	var/list/all_outfits = hotel_outfits()
	var/o_idx = (isnum(spec["outfit"]) && spec["outfit"] >= 1 && spec["outfit"] <= all_outfits.len) ? round(spec["outfit"]) : 1
	var/list/outfit_row = all_outfits[o_idx]
	var/fabric = istext(spec["under_fabric"]) ? spec["under_fabric"] : null

	// 1. Base clothing (under)
	var/obj/item/clothing/under_item = null
	if (istext(spec["custom_under"]) && length(spec["custom_under"]))
		under_item = hotel_make_tailored(spec["custom_under"], "under", fabric)
	if (!under_item)
		var/uniform_path = outfit_row[1]
		under_item = new uniform_path(H)
	H.equip_to_slot_or_del(under_item, slot_w_uniform)

	// 2. Neckwear & clothing jewellery attached to uniform
	if (H.w_uniform && istext(spec["neck"]) && length(spec["neck"]))
		var/list/ninfo = hotel_neckwear()[spec["neck"]]
		if (islist(ninfo))
			var/npath = ninfo["path"]
			var/obj/item/clothing/accessory/acc = ninfo["metal"] ? new npath(null, ninfo["metal"]) : new npath(null)
			if (istype(acc, /obj/item/clothing/accessory/custom))
				var/obj/item/clothing/accessory/custom/C_acc = acc
				C_acc.setd = TRUE
				C_acc.uncolored = FALSE
			var/ncol = hotel_hex_valid(spec["neck_colour"]) ? spec["neck_colour"] : null
			if (ninfo["tint"] == "cloth" && ncol)
				acc.color = ncol
			else if (ninfo["tint"] == "gem" && ncol)
				acc.set_gem_colour = ncol
				acc.update_icon()
			var/obj/item/clothing/under/U = H.w_uniform
			acc.has_suit = U
			acc.loc = U
			U.accessories += acc

	// 3. Footwear
	var/obj/item/clothing/shoe_item = null
	if (istext(spec["shoes"]) && length(spec["shoes"]))
		if (findtext(spec["shoes"], "C13CLOTH/"))
			shoe_item = hotel_make_tailored(spec["shoes"], "shoes", "leather")
		else
			var/list/shinfo = hotel_footwear()[spec["shoes"]]
			if (islist(shinfo))
				var/shpath = shinfo["path"]
				shoe_item = new shpath(H)
	if (!shoe_item)
		var/default_shoes = outfit_row[2]
		shoe_item = new default_shoes(H)
	H.equip_to_slot_or_del(shoe_item, slot_shoes)

	// 4. Outerwear (suit)
	if (istext(spec["suit"]) && length(spec["suit"]))
		var/obj/item/clothing/suit_item = null
		if (findtext(spec["suit"], "C13CLOTH/"))
			suit_item = hotel_make_tailored(spec["suit"], "suit", fabric)
		else
			var/list/suinfo = hotel_suits()[spec["suit"]]
			if (islist(suinfo))
				var/supath = suinfo["path"]
				suit_item = new supath(H)
		if (suit_item)
			H.equip_to_slot_or_del(suit_item, slot_wear_suit)

	// 5. Headwear
	if (istext(spec["head"]) && length(spec["head"]))
		var/obj/item/clothing/head_item = null
		if (findtext(spec["head"], "C13CLOTH/"))
			head_item = hotel_make_tailored(spec["head"], "head", fabric)
		else
			var/list/hinfo = hotel_headwear()[spec["head"]]
			if (islist(hinfo))
				var/hpath = hinfo["path"]
				head_item = hinfo["metal"] ? new hpath(H, hinfo["metal"]) : new hpath(H)
				if (hinfo["tint"] == "gem" && hotel_hex_valid(spec["neck_colour"]))
					head_item.set_gem_colour = spec["neck_colour"]
					head_item.update_icon()
		if (head_item)
			H.equip_to_slot_or_del(head_item, slot_head)

	// 6. Eyewear
	if (istext(spec["glasses"]) && length(spec["glasses"]))
		var/list/ginfo = hotel_eyewear()[spec["glasses"]]
		if (islist(ginfo))
			var/gpath = ginfo["path"]
			H.equip_to_slot_or_del(new gpath(H), slot_eyes)

	// 7. Gloves
	if (istext(spec["gloves"]) && length(spec["gloves"]))
		var/obj/item/clothing/glove_item = null
		if (findtext(spec["gloves"], "C13CLOTH/"))
			glove_item = hotel_make_tailored(spec["gloves"], "gloves", null)
		else
			var/list/gvinfo = hotel_gloves()[spec["gloves"]]
			if (islist(gvinfo))
				var/gvpath = gvinfo["path"]
				glove_item = new gvpath(H)
		if (glove_item)
			H.equip_to_slot_or_del(glove_item, slot_gloves)

	// 8. Tailored waist belt / sash
	if (istext(spec["belt"]) && length(spec["belt"]))
		var/obj/item/clothing/belt_item = hotel_make_tailored(spec["belt"], "belt", null)
		if (belt_item)
			H.equip_to_slot_or_del(belt_item, slot_belt)

	// 9. Held drink
	var/held_drink = spec["drink"]
	if (istext(held_drink) && (held_drink in hotel_drinks()))
		var/drink_path = /obj/item/weapon/reagent_containers/food/drinks/coffee
		switch (held_drink)
			if ("tea")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/tea
			if ("cocktail")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/cocktail
			if ("soda")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/can/cola
			if ("water")
				drink_path = /obj/item/weapon/reagent_containers/food/drinks/drinkingglass
		H.equip_to_slot_or_del(new drink_path(H), slot_r_hand)

	H.force_update_limbs()
	H.update_body()
	H.update_hair()
	H.regenerate_icons()
	hotel_flatten_mob_overlays(H)
	var/obj/effect/dance_rig/R = new(null, H)
	var/datum/limb_outfit/O = R.outfit
	if (!O || (!O.icon && !O.cut()))
		qdel(R)
		return null
	. = list("icon" = agent_icon_base64(O.icon), "hem" = R.hem, "wide" = R.wide)
	var/image/held = islist(R.held_images) ? R.held_images["r"] : null
	if (istype(held))
		var/list/holds = list()
		for (var/way in list(NORTH, SOUTH, EAST, WEST))
			holds["[way]"] = limb_picture_hold(held, way, R.joints.hand_x("r", way), R.joints.fist_y)
		.["held"] = list("source" = "[held.icon]", "icon" = "[held.icon]" ? null : agent_icon_base64(held.icon), "state" = held.icon_state, "x" = held.pixel_x, "y" = held.pixel_y, "holds" = holds)
	qdel(R)

/// Returns a movement by name for all four ways it can face, or null when there is none of that name:
/// list(steps = way -> list of list(tenths of a second, easing, way to face or 0, pose), loop, free = nothing stays in the hands,
/// wrist, keys = the ground in pixels that one round of a gait covers).
/datum/hotel/proc/move(name)
	. = list("steps" = list(), "loop" = 1)
	for (var/way in list(NORTH, SOUTH, EAST, WEST))
		var/list/steps = list()
		if (name == "walk")
			// A foot is down for half the round, and stays where it is on the floor.
			var/down = LIMB_KEYS / 2
			.["ground"] = limb_step_size(name)["ground"] * LIMB_KEYS / down
			for (var/i = 0 to LIMB_KEYS - 1)
				steps += list(list(1, "line", way, limb_step_pose(name, i * 360 / LIMB_KEYS, way, down, core_hooks().limb_joints(model))))
		else if (name == "sit")
			steps += list(list(3, "ease", way, limb_seat_pose(name, 0, way)))
		else if (name in list("keys", "drums"))
			for (var/list/P in limb_music_poses(name == "drums" ? "kit" : name, way))
				steps += list(list(4, "ease", way, P))
		else if (name in list("decks", "mic", "arcade"))
			// One movement of the hands after the other, over and over.
			for (var/act in (name == "decks" ? list("turn knob", "press", "turn knob", "look round") : (name == "mic" ? list("talk", "shout", "talk") : list("tap key", "tap key", "press"))))
				for (var/list/step in limb_act_moves(act, way, FALSE))
					steps += list(list(step[1], step[2], way, step[3]))
		else if (findtext(name, "dance:") == 1)
			var/dance = copytext(name, 7)
			if (!(dance in hotel_dances()))
				return null
			var/obj/effect/dance_rig/R = new(null, model)
			R.home = way
			R.facing = way
			R.dance = dance
			for (var/list/step in dance_steps(dance, R))
				steps += list(list(step[1] * 4, step[2], step[3], step[4]))
			qdel(R)
			.["free"] = (dance in dance_free_hands())
			.["wrist"] = 0.3
			.["grip"] = 0.45
		else
			if (!(name in hotel_gestures()) && !(name in list("press", "reach", "open door", "pull on", "browse", "turn knob", "read", "sip", "eat", "wash", "talk", "shout", "breathe", "shift weight", "look round")))
				return null
			.["loop"] = 0
			for (var/list/step in limb_act_moves(name, way, FALSE))
				steps += list(list(step[1], step[2], way, step[3]))
		for (var/list/step in steps)
			step[4] = hotel_short_pose(step[4])
		.["steps"]["[way]"] = steps

/// Returns a pose without the numbers that are 0, rounded for sending.
/proc/hotel_short_pose(list/P)
	if (!P)
		return null
	. = list()
	for (var/k in P)
		if (P[k])
			.[k] = round(P[k], 0.01)
	if (!length(.))
		.["hop"] = 0 // an empty list would arrive as an array

#undef HOTEL_LOOKS_MAX
