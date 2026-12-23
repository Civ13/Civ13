// Fixed-art sofa dispatch; real stock, padding and generic recovery procedures.
/proc/recipe_ci_sofa_materials()
	map.ordinal_age = 2
	// Parent construction calculates material force, but prison stools retain
	// their subtype's zero-force setting. Ordinary stools still use material.
	var/obj/item/weapon/stool/prison/prison_stool = new(locate(2,1,1))
	var/obj/item/weapon/stool/wood/wood_stool = new(locate(2,1,1))
	joinery_ci_expect(prison_stool.material && prison_stool.force == 0, "prison stool retains zero force after construction")
	joinery_ci_expect(wood_stool.material && wood_stool.force == round(wood_stool.material.get_blunt_damage() * 0.4) && wood_stool.force > 0, "ordinary wood stool retains material-based force")
	qdel(prison_stool)
	qdel(wood_stool)
	var/mob/living/human/handle_ci/H = new(locate(2,1,1))
	H.civilization = "recipe_ci"
	for (var/path in list(/obj/structure/bed/sofa, /obj/structure/bed/sofa/left, /obj/structure/bed/sofa/right, /obj/structure/bed/chair/sofa, /obj/structure/bed/chair/sofa/left, /obj/structure/bed/chair/sofa/right))
		var/obj/structure/bed/B
		if (ispath(path, /obj/structure/bed/sofa))
			var/datum/stack_recipe/R = recipe_ci_food_recipe(/material/cloth, path, H.civilization)
			joinery_ci_expect(R && R.req_amount == 8, "existing eight-cloth sofa route: [path]")
			if (!R)
				continue
			R.time = 0 // Bound delay only; production construction and debit remain.
			var/obj/item/stack/material/cloth/stock = new(H, 16, FALSE)
			H.r_hand = stock
			stock.produce_recipe(R, 1, H)
			B = locate(path) in locate(2,1,1)
			joinery_ci_expect(B && stock.amount == 8, "sofa pays eight cloth units: [path]")
			H.remove_from_mob(stock)
			qdel(stock)
		else
			B = new path(locate(2,1,1)) // Existing map chair variant; no recipe invented.
		if (!B)
			continue
		for (var/stock_path in list(/obj/item/stack/material/cloth, /obj/item/stack/material/leather))
			var/obj/item/stack/material/S = new stock_path(H, 3, FALSE)
			joinery_ci_expect(H.put_in_active_hand(S), "padding stock occupies legal hand")
			B.attackby(S, H)
			joinery_ci_expect(S.amount == 3 && !B.padding_material, "fixed sofa refuses padding without debit: [path], [stock_path]")
			H.remove_from_mob(S)
			qdel(S)
		var/obj/item/weapon/hammer/hammer = new /obj/item/weapon/hammer/tribalhammer(H)
		joinery_ci_expect(H.put_in_active_hand(hammer), "sofa hammer occupies legal hand")
		B.attackby(hammer, H)
		joinery_ci_expect(!QDELETED(B) && !shelf_ci_count(/obj/item/stack/material/wood), "fixed sofa refuses generic wood recovery: [path]")
		H.remove_from_mob(hammer)
		qdel(hammer)
		shelf_ci_clear()
	// The leather comfy-chair route constructs a steel frame, never wood.
	var/obj/structure/bed/chair/comfy/brown/comfy = new(locate(2,1,1))
	var/obj/item/weapon/hammer/comfy_hammer = new /obj/item/weapon/hammer/tribalhammer(H)
	joinery_ci_expect(H.put_in_active_hand(comfy_hammer), "comfy-chair hammer occupies legal hand")
	comfy.attackby(comfy_hammer, H)
	joinery_ci_expect(comfy.material && comfy.material.name == "steel" && !QDELETED(comfy) && !shelf_ci_count(/obj/item/stack/material/wood), "steel comfy chair cannot recover wood")
	H.remove_from_mob(comfy_hammer)
	qdel(comfy_hammer)
	shelf_ci_clear()
	// Supported removable upholstery pays once and returns its exact material.
	for (var/furniture_path in list(/obj/structure/bed/wood, /obj/item/weapon/stool/wood))
		for (var/stock_path in list(/obj/item/stack/material/cloth, /obj/item/stack/material/leather))
			var/obj/furniture = new furniture_path(locate(2,1,1))
			var/obj/item/stack/material/stock = new stock_path(H, 3, FALSE)
			joinery_ci_expect(H.put_in_active_hand(stock), "supported padding occupies legal hand")
			furniture.attackby(stock, H)
			joinery_ci_expect(stock.amount == 2 && furniture:padding_material && furniture:padding_material.name == stock.material.name, "supported padding pays exact cloth/leather: [furniture_path], [stock_path]")
			H.remove_from_mob(stock)
			qdel(stock)
			var/obj/item/weapon/wirecutters/cutters = new(H)
			joinery_ci_expect(H.put_in_active_hand(cutters), "padding removal tool occupies legal hand")
			furniture.attackby(cutters, H)
			joinery_ci_expect(!furniture:padding_material && shelf_ci_count(stock_path) == 1, "padding returns exactly one matching unit: [furniture_path], [stock_path]")
			furniture.attackby(cutters, H)
			joinery_ci_expect(shelf_ci_count(stock_path) == 1, "repeated removal cannot mint padding")
			H.remove_from_mob(cutters)
			qdel(cutters)
			shelf_ci_clear()
	// Actual hammer paths: preserve unrecoverable upholstery before frame output.
	for (var/furniture_path in list(/obj/structure/bed/wood, /obj/item/weapon/stool/wood))
		for (var/padding_name in list("cloth", "leather", "darkleather"))
			var/obj/furniture = new furniture_path(locate(2,1,1))
			var/stock_path = padding_name == "cloth" ? /obj/item/stack/material/cloth : /obj/item/stack/material/leather
			if (padding_name == "darkleather")
				furniture:add_padding(padding_name) // Unmapped-material control, no stock type invented.
			else
				var/obj/item/stack/material/stock = new stock_path(H, 3, FALSE)
				joinery_ci_expect(H.put_in_active_hand(stock), "hammer padding control legal hand")
				furniture.attackby(stock, H)
				joinery_ci_expect(stock.amount == 2 && furniture:padding_material, "hammer control first pays for padding")
				H.remove_from_mob(stock)
				qdel(stock)
			var/material/original_padding = furniture:padding_material
			var/obj/item/weapon/hammer/hammer = new /obj/item/weapon/hammer/tribalhammer(H)
			joinery_ci_expect(H.put_in_active_hand(hammer), "padded furniture hammer legal hand")
			furniture.attackby(hammer, H)
			if (padding_name == "darkleather")
				joinery_ci_expect(!QDELETED(furniture) && furniture:padding_material == original_padding && !shelf_ci_count(/obj/item/stack/material/wood) && !shelf_ci_count(/obj/item/stack/material/leather), "unmapped hammer refuses output/deletion: [furniture_path]")
			else
				// One unit of what it was built from: a bed can be made of planks.
				var/frame_stack = furniture_path == /obj/structure/bed/wood ? /obj/item/stack/material/woodplank : /obj/item/stack/material/wood
				joinery_ci_expect(QDELETED(furniture) && shelf_ci_count(frame_stack) == 1 && shelf_ci_count(stock_path) == 1, "hammer returns frame and exact paid padding: [furniture_path], [padding_name]")
			H.remove_from_mob(hammer)
			qdel(hammer)
			shelf_ci_clear()
	// Cancellation and a padding change during the real bed wait leave no outputs.
	for (var/change in list("cancelled", "late dark leather"))
		var/obj/structure/bed/wood/B = new(locate(2,1,1))
		var/obj/item/stack/material/cloth/stock = new(H, 3, FALSE)
		joinery_ci_expect(H.put_in_active_hand(stock), "bed wait control stock legal hand")
		B.attackby(stock, H)
		joinery_ci_expect(stock.amount == 2 && B.padding_material, "bed wait control pays padding")
		H.remove_from_mob(stock)
		qdel(stock)
		var/obj/item/weapon/hammer/hammer = new /obj/item/weapon/hammer/tribalhammer(H)
		joinery_ci_expect(H.put_in_active_hand(hammer), "bed wait control hammer legal hand")
		spawn(1)
			if (change == "cancelled")
				H.stat = UNCONSCIOUS
			else
				B.add_padding("darkleather")
		B.attackby(hammer, H)
		joinery_ci_expect(!QDELETED(B) && B.padding_material && B.padding_material.name == (change == "cancelled" ? "cloth" : "darkleather") && !shelf_ci_count(/obj/item/stack/material/wood) && !shelf_ci_count(/obj/item/stack/material/cloth), "bed wait rejects without recovery/deletion: [change]")
		H.stat = 0
		H.remove_from_mob(hammer)
		qdel(hammer)
		shelf_ci_clear()
	// Dark leather has no matching stack: retain it rather than converting to hide.
	var/obj/structure/bed/wood/bed = new(locate(2,1,1))
	bed.add_padding("darkleather")
	var/obj/item/weapon/wirecutters/cutters = new(H)
	joinery_ci_expect(H.put_in_active_hand(cutters), "unrecoverable padding control legal hand")
	bed.attackby(cutters, H)
	joinery_ci_expect(bed.padding_material && bed.padding_material.name == "darkleather" && !shelf_ci_count(/obj/item/stack/material/leather), "unrecoverable padding retains identity without conversion")
	H.remove_from_mob(cutters)
	qdel(cutters)
	shelf_ci_clear()
	// Existing wooden-bed hammer behavior remains outside the new refusal.
	bed = new(locate(2,1,1))
	var/obj/item/weapon/hammer/wood_hammer = new /obj/item/weapon/hammer/tribalhammer(H)
	joinery_ci_expect(H.put_in_active_hand(wood_hammer), "wooden-bed recovery control legal hand")
	bed.attackby(wood_hammer, H)
	joinery_ci_expect(QDELETED(bed) && shelf_ci_count(/obj/item/stack/material/woodplank) == 1, "ordinary wooden bed retains its existing wood recovery")
	H.remove_from_mob(wood_hammer)
	qdel(wood_hammer)
	shelf_ci_clear()
	qdel(H)
