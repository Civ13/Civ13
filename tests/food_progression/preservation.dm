/obj/map_metadata/food_fixture/New()
	return
/mob/living/human/food_fixture/New()
	return
/mob/living/human/food_fixture/adaptStat(stat, amount)
	return
/proc/food_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "food_result.txt")
		del(world)
		sleep(1) // Stop this caller while world shutdown completes.
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 3
	maxz = 1
	fps = 20
	turf = /turf
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Food fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e]"
	text2file("FAIL: runtime [e]", "food_result.txt")
	del(world)
	sleep(1)
/proc/check_drying_spoilage(obj/structure/dehydrator/rack)
	var/turf/T = get_turf(rack)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/input = new(T)
	food_check(rack.hang_on(input), "rack accepts fresh threshold probe")
	input.decaytimer = 4499
	food_check(rack.drying_input_is_safe(input), "unsalted meat below rot threshold remains eligible")
	input.decaytimer = 4500
	food_check(!rack.drying_input_is_safe(input), "unsalted meat at rot threshold is refused")
	input.decaytimer = 9000
	food_check(!rack.drying_input_is_safe(input), "unsalted meat at expiry is refused")
	input.decaytimer = 0
	input.rotten = TRUE
	food_check(!rack.drying_input_is_safe(input), "explicit spoiled flag is authoritative even at zero age")
	input.rotten = FALSE
	rack.before_save()
	qdel(input)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/salted = new(T)
	salted.mark_salted_meat()
	food_check(rack.hang_on(salted), "rack accepts salted threshold probe")
	salted.decaytimer = 8999
	food_check(rack.drying_input_is_safe(salted), "salted meat below rot threshold remains eligible")
	salted.decaytimer = 9000
	food_check(!rack.drying_input_is_safe(salted), "salted meat at rot threshold is refused")
	salted.decaytimer = 18000
	food_check(!rack.drying_input_is_safe(salted), "salted meat at expiry is refused")
	rack.before_save()
	qdel(salted)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/spoiled = new(T)
	food_check(rack.hang_on(spoiled), "rack accepts fresh input before saved spoilage")
	rack.set_dry_timer(spoiled, TIME_TO_DRY - 150)
	spoiled.rotten = TRUE
	var/paid_protein = spoiled.reagents.get_reagent_amount("protein")
	rack.before_save()
	var/savefile/F = new("spoiled-rack-input.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, spoiled, 1)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/restored = map_storage.Load_Entry(F, ref, starting_loc = T)
	food_check(restored && restored.rotten, "saved input restores its spoiled flag")
	qdel(spoiled)
	rack.refill()
	food_check(restored.loc == rack.storage, "encoded spoiled input returns through production refill")
	var/drying_progress = rack.get_dry_timer(restored)
	rack.current_process_id = "spoiled-refill"
	rack.dry_process("spoiled-refill")
	sleep(4)
	food_check(restored.loc == rack.storage && restored.rotten && rack.get_dry_timer(restored) == drying_progress, "spoiled input remains owned without conversion or progress")
	food_check(restored.reagents.get_reagent_amount("protein") == paid_protein, "refusal preserves paid input")
	var/products = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/driedmeat/candidate in rack.storage.contents)
		products++
	food_check(products == 0, "refusal does not create a dried product")
	rack.current_process_id = ""
	rack.before_save()
	qdel(restored)
	// Default-valued fields are omitted by the custom saver, as in old entries.
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/legacy = new(T)
	food_check(rack.hang_on(legacy), "rack accepts default-valued legacy probe")
	var/list/legacy_fields = legacy.get_saved_vars()
	food_check(!("rotten" in legacy_fields) && !("decaytimer" in legacy_fields) && !("salted_meat" in legacy_fields), "legacy probe omits default spoilage and salt fields")
	rack.before_save()
	var/savefile/legacy_save = new("legacy-rack-input.sav")
	legacy_save["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/legacy_ref = map_storage.BuildVarDirectory(legacy_save, legacy, 1)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/restored_legacy = map_storage.Load_Entry(legacy_save, legacy_ref, starting_loc = T)
	food_check(restored_legacy && !restored_legacy.rotten && !restored_legacy.salted_meat && restored_legacy.decaytimer == 0, "missing legacy fields restore constructor defaults")
	qdel(legacy)
	rack.refill()
	food_check(restored_legacy.loc == rack.storage && rack.drying_input_is_safe(restored_legacy), "valid legacy rack input remains eligible")
	rack.before_save()
	qdel(restored_legacy)

/proc/check_salted_meat(obj/structure/dehydrator/rack, mob/living/human/user)
	var/turf/T = get_turf(rack)
	var/obj/item/weapon/reagent_containers/food/condiment/saltshaker/shaker = new(T)
	shaker.reagents.remove_reagent("sodiumchloride", 19)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/input = new(T)
	input.decaytimer = 1200
	input.reagents.remove_reagent("protein", 1)
	shaker.afterattack(input, user, TRUE)
	food_check(input.salted_meat && input.decay == 18000 && input.decaytimer == 2400, "salting consumes salt and preserves relative age")
	food_check(shaker.reagents.get_reagent_amount("sodiumchloride") == 0, "last unit of salt consumed")
	shaker.afterattack(input, user, TRUE)
	food_check(input.decay == 18000 && input.decaytimer == 2400, "repeat salting cannot renew food")
	var/savefile/F = new("salted-meat.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/input_ref = map_storage.BuildVarDirectory(F, input, 1)
	var/shaker_ref = map_storage.BuildVarDirectory(F, shaker, 1)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/restored = map_storage.Load_Entry(F, input_ref, starting_loc = T)
	var/obj/item/weapon/reagent_containers/food/condiment/saltshaker/restored_shaker = map_storage.Load_Entry(F, shaker_ref, starting_loc = T)
	food_check(restored.salted_meat && restored.decay == 18000 && restored.decaytimer == 2400, "save restores salt and accumulated age")
	food_check(restored.reagents.get_reagent_amount("protein") == 0 && restored_shaker.reagents.get_reagent_amount("sodiumchloride") == 0, "save preserves depleted food and salt")
	qdel(input)
	food_check(rack.hang_on(restored), "rack accepts salted cutlet")
	rack.set_dry_timer(restored, TIME_TO_DRY - 150)
	rack.current_process_id = "salted-meat"
	rack.dry_process("salted-meat")
	sleep(4)
	var/obj/item/weapon/reagent_containers/food/snacks/driedmeat/product
	for (var/obj/item/weapon/reagent_containers/food/snacks/driedmeat/candidate in rack.storage.contents)
		product = candidate
	food_check(product && product.salted_meat, "drying retains paid salt state")
	var/offset = findtext(product.name, "DECAY_") + 6
	var/limit = text2num(copytext(product.name, offset, offset + 8))
	food_check(limit == 600000 && abs(product.decaytimer / limit - 2400 / 18000) < 0.0001, "salted dried meat lasts four times longer and retains age")
	rack.before_save()
	// before_save drops rack contents but leaves their encoded limit and paused decay.
	food_check(product.decay == 0 && product.salted_meat && abs(product.decaytimer - 80000) < 0.01, "dried input remains paused with paid salt and age during save")
	var/saved_name = product.name
	var/list/dried_fields = product.get_saved_vars()
	food_check(("decay" in dried_fields) && ("decaytimer" in dried_fields) && ("salted_meat" in dried_fields) && ("name" in dried_fields), "dried save includes paused decay, age, salt and rack metadata")
	var/savefile/dried_save = new("salted-dried-meat.sav")
	dried_save["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/dried_ref = map_storage.BuildVarDirectory(dried_save, product, 1)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/reagent_containers/food/snacks/driedmeat/restored_dried = map_storage.Load_Entry(dried_save, dried_ref, starting_loc = T)
	food_check(restored_dried && restored_dried.name == saved_name && restored_dried.decay == 0 && restored_dried.salted_meat && abs(restored_dried.decaytimer - 80000) < 0.01, "dried save retains encoded rack state and age")
	var/position_offset = findtext(restored_dried.name, "POS_") + 4
	var/list/position = rack.split_size(text2num(copytext(restored_dried.name, position_offset, position_offset + 1), 16))
	qdel(product) // Only the saved copy is available for refill.
	rack.refill()
	food_check(restored_dried.loc == rack.storage && rack.slots[position[1]][position[2]] == restored_dried, "saved dried product returns to its rack slot")
	var/obj/item/weapon/reagent_containers/food/snacks/driedmeat/released = rack.take_product_by_x_y(9 + (position[2] - 1) * 5, 4 + (4 - position[1]) * 6, T)
	food_check(released == restored_dried && released.loc == T, "rack removal returns the saved dried product")
	food_check(restored_dried.salted_meat && restored_dried.decay == 600000 && abs(restored_dried.decaytimer - 80000) < 0.01, "dried save retains salt, lifetime and age")
	food_check(restored_dried.nutriments_value() == 0, "dried save does not restore depleted nutrition")
	qdel(restored_dried)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/spoiled = new(T)
	spoiled.rotten = TRUE
	var/obj/item/weapon/reagent_containers/food/condiment/saltshaker/full_shaker = new(T)
	full_shaker.afterattack(spoiled, user, TRUE)
	food_check(!spoiled.salted_meat && full_shaker.reagents.get_reagent_amount("sodiumchloride") == 20, "spoiled meat cannot be revived or consume salt")
	var/obj/item/weapon/reagent_containers/food/snacks/driedmeat/direct = new(T)
	direct.decaytimer = 30000
	full_shaker.afterattack(direct, user, TRUE)
	food_check(direct.salted_meat && direct.decay == 600000 && direct.decaytimer == 120000 && full_shaker.reagents.get_reagent_amount("sodiumchloride") == 19, "direct dried salting costs one unit and retains age")
	full_shaker.afterattack(direct, user, TRUE)
	food_check(direct.decay == 600000 && direct.decaytimer == 120000 && full_shaker.reagents.get_reagent_amount("sodiumchloride") == 19, "repeat with available salt neither consumes nor renews")
	var/obj/item/weapon/reagent_containers/food/snacks/driedmeat/empty_attempt = new(T)
	restored_shaker.afterattack(empty_attempt, user, TRUE)
	food_check(!empty_attempt.salted_meat && empty_attempt.decay == 150000, "depleted shaker cannot preserve")
	qdel(direct)
	qdel(empty_attempt)
	qdel(spoiled)
	qdel(full_shaker)
	qdel(shaker)
	qdel(restored_shaker)
/proc/check_drying_route(obj/structure/dehydrator/rack, input_type, remaining_fraction)
	var/turf/T = get_turf(rack)
	var/obj/item/weapon/reagent_containers/food/snacks/input = new input_type(T)
	var/obj/item/weapon/reagent_containers/food/snacks/default_output = new input.dried_type(T)
	var/default_nutrition = default_output.nutriments_value()
	var/default_decay = default_output.decay
	qdel(default_output)
	for (var/datum/reagent/nutrient in input.reagents.reagent_list.Copy())
		if (istype(nutrient, /datum/reagent/nutriment))
			input.reagents.remove_reagent(nutrient.id, nutrient.volume * (1 - remaining_fraction))
	var/paid_nutrition = input.nutriments_value()
	var/original_decay = input.decay
	input.decaytimer = 1200
	var/product_type = input.dried_type
	food_check(rack.hang_on(input), "recipe input fits production rack")
	rack.set_dry_timer(input, TIME_TO_DRY - 150)
	rack.current_process_id = "route-[input_type]-[remaining_fraction]"
	rack.dry_process(rack.current_process_id)
	sleep(4)
	var/obj/item/weapon/reagent_containers/food/snacks/product
	for (var/obj/item/weapon/reagent_containers/food/snacks/candidate in rack.storage.contents)
		if (candidate.type == product_type)
			product = candidate
	food_check(product, "recipe creates expected dried product")
	food_check(!(input in rack.storage.contents), "recipe consumes one paid input")
	var/output_nutrition = product.nutriments_value()
	food_check(output_nutrition <= paid_nutrition + 0.001, "drying does not replenish consumed nutrition")
	food_check(abs(output_nutrition - min(paid_nutrition, default_nutrition)) < 0.001, "drying retains available nutrition across reagent conversion")
	// The rack suspends decay by setting decay to zero and encoding its limit in the name.
	var/decay_offset = findtext(product.name, "DECAY_") + 6
	var/encoded_decay = text2num(copytext(product.name, decay_offset, decay_offset + 8))
	food_check(encoded_decay == default_decay && default_decay > 0, "recipe retains dried lifetime while on rack")
	food_check(abs(product.decaytimer / default_decay - 1200 / original_decay) < 0.0001, "drying does not erase accumulated age")
	world.log << "ROUTE [input_type] remaining=[remaining_fraction] paid=[paid_nutrition] output=[output_nutrition] age_fraction=[product.decaytimer / default_decay]"
	rack.before_save()
	qdel(product)
// Fresh tobacco is a stack: each hung leaf keeps its own slot, progress and sprite (#6269).
/proc/tobacco_slot_owner(obj/structure/dehydrator/rack, obj/item/leaf)
	for (var/row = 1, row <= 4, row++)
		for (var/column = 1, column <= 3, column++)
			if (rack.slots[row][column] == leaf)
				return TRUE
	return FALSE
/proc/check_tobacco_drying(obj/structure/dehydrator/rack)
	var/turf/T = get_turf(rack)
	var/obj/item/stack/material/tobacco_green/bundle = new(T, 3)
	food_check(rack.hang_on(bundle) && bundle.amount == 2, "rack hangs one leaf from a fresh tobacco bundle")
	food_check(rack.hang_on(bundle) && bundle.amount == 1, "rack hangs a second separate fresh leaf")
	var/list/fresh = list()
	for (var/obj/item/stack/material/tobacco_green/leaf in rack.storage.contents)
		fresh += leaf
	food_check(fresh.len == 2, "fresh tobacco leaves stay separate on the rack")
	for (var/obj/item/stack/material/tobacco_green/leaf in fresh)
		food_check(leaf.amount == 1 && findtext(leaf.name, "TIMER_") && tobacco_slot_owner(rack, leaf), "each fresh leaf owns its slot and drying progress")
	food_check(rack.overlays.len == 2, "rack draws one sprite per hung leaf")
	var/obj/item/stack/material/tobacco_green/first = fresh[1]
	var/obj/item/stack/material/tobacco_green/second = fresh[2]
	rack.set_dry_timer(first, TIME_TO_DRY - 150)
	rack.set_dry_timer(second, 300)
	rack.current_process_id = "tobacco-first"
	rack.dry_process("tobacco-first")
	sleep(4)
	rack.current_process_id = ""
	var/list/dried = list()
	for (var/obj/item/stack/material/tobacco/leaf in rack.storage.contents)
		dried += leaf
	food_check(dried.len == 1 && QDELETED(first), "first leaf dries into one dried leaf")
	food_check(second.loc == rack.storage && rack.get_dry_timer(second) >= 450 && rack.get_dry_timer(second) < TIME_TO_DRY, "fresh leaf beside dried output keeps its progress")
	rack.set_dry_timer(second, TIME_TO_DRY - 150)
	rack.current_process_id = "tobacco-second"
	rack.dry_process("tobacco-second")
	sleep(4)
	rack.current_process_id = ""
	dried = list()
	for (var/obj/item/stack/material/tobacco/leaf in rack.storage.contents)
		dried += leaf
	food_check(dried.len == 2 && QDELETED(second), "second leaf dries into its own dried leaf")
	for (var/obj/item/stack/material/tobacco/leaf in dried)
		food_check(leaf.amount == 1 && tobacco_slot_owner(rack, leaf), "each dried leaf stays in its own slot")
	food_check(rack.overlays.len == 2, "rack draws one sprite per dried leaf")
	var/list/states = icon_states('icons/obj/food/dryer.dmi')
	food_check(("tobacco" in states) && ("tobacco_green" in states), "rack sprites exist for tobacco")
	rack.before_save()
	for (var/obj/item/stack/material/tobacco/leaf in T)
		qdel(leaf)
	qdel(bundle)

/proc/check_rack_retrieval_hands(obj/structure/dehydrator/rack, mob/living/human/user)
	var/turf/feet = get_turf(user)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/input = new(feet)
	food_check(rack.hang_on(input), "retrieval fixture can hang a cutlet")
	var/offset = findtext(input.name, "POS_") + 4
	var/list/position = rack.split_size(text2num(copytext(input.name, offset, offset + 1), 16))
	var/obj/item/tool = new /obj/item/weapon/hammer(user)
	user.species = new /datum/species/human
	user.r_hand = tool
	user.hand = TRUE
	food_check(!user.get_active_hand() && !user.has_organ_for_slot(slot_l_hand), "selected hand is missing and the other hand holds the tool")
	rack.attack_hand(user, 9 + (position[2] - 1) * 5, 4 + (4 - position[1]) * 6)
	food_check(user.r_hand == tool && tool.loc == user, "retrieving a cutlet does not move the held tool")
	food_check(input.loc == feet && !findtext(input.name, "ON_DEHYDRATOR"), "with no usable free hand the cutlet lands at the player's feet")
	food_check(!rack.storage.contents.len, "removed cutlet clears the rack")
	user.r_hand = null
	qdel(tool)

/world/New()
	OpenPort("none")
	food_check(!world.port, "preservation fixture closes listener")
	if (config)
		config.webhook_can_fire = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	initialize_chemical_reagents()
	var/turf/T = locate(2,2,1)
	var/obj/structure/dehydrator/rack = new(T)
	sleep(35) // Allow production constructor/refill startup to finish.
	var/mob/living/human/food_fixture/user = new(T)
	check_salted_meat(rack, user)
	check_drying_spoilage(rack)
	check_tobacco_drying(rack)
	check_rack_retrieval_hands(rack, user)
	var/obj/item/weapon/reagent_containers/food/snacks/octopus/input = new(T)
	input.reagents.remove_reagent("nutriment", 3)
	input.reagents.remove_reagent("protein", 0.5)
	input.decaytimer = 1200
	var/nutrition_before = input.reagents.get_reagent_amount("nutriment")
	var/protein_before = input.reagents.get_reagent_amount("protein")
	food_check(rack.hang_on(input), "production rack accepts paid partial food")
	food_check(input.loc == rack.storage, "production storage owns drying input")
	rack.set_dry_timer(input, 150)
	rack.before_save()
	food_check(input.loc == T && !rack.storage.contents.len, "production before_save drops input out of runtime storage")
	food_check(rack.slots[1][1] == null, "production before_save clears runtime slot")
	var/savefile/F = new("preservation.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, input)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/reagent_containers/food/snacks/octopus/restored = map_storage.Load_Entry(F, ref, starting_loc = T)
	food_check(restored && restored != input, "native disk entry creates restored input")
	food_check(restored.decaytimer == 1200, "native disk entry retains accumulated food age")
	food_check(restored.reagents.get_reagent_amount("nutriment") == nutrition_before && restored.reagents.get_reagent_amount("protein") == protein_before, "native disk entry retains partial nutrition")
	var/paid_nutrition = restored.nutriments_value()
	food_check(rack.get_dry_timer(restored) == 150, "native disk entry retains encoded drying progress")
	qdel(input) // Only the restored paid input proceeds.
	rack.refill()
	food_check(restored.loc == rack.storage, "production refill recognizes restored drying input")
	rack.set_dry_timer(restored, TIME_TO_DRY - 150)
	rack.current_process_id = "preservation-probe"
	rack.dry_process("preservation-probe")
	sleep(4)
	var/obj/item/weapon/reagent_containers/food/snacks/octopus/dried/product
	for (var/obj/item/weapon/reagent_containers/food/snacks/octopus/dried/candidate in rack.storage.contents)
		product = candidate
	food_check(product, "production drying creates actual dried output")
	food_check(!(restored in rack.storage.contents), "production drying retires original input")
	food_check(product.nutriments_value() <= paid_nutrition + 0.001, "drying does not replenish consumed nutrition")
	food_check(product.decaytimer >= 1200, "drying does not erase accumulated age")
	rack.before_save()
	qdel(product)
	for (var/input_type in list(/obj/item/weapon/reagent_containers/food/snacks/fishfillet, /obj/item/weapon/reagent_containers/food/snacks/salmonfillet, /obj/item/weapon/reagent_containers/food/snacks/pink_squid, /obj/item/weapon/reagent_containers/food/snacks/rawcutlet, /obj/item/weapon/reagent_containers/food/snacks/octopus))
		for (var/remaining_fraction in list(1, 0.5, 0))
			check_drying_route(rack, input_type, remaining_fraction)
	text2file("PASS: five drying routes, paid nutrition, relative age and native restoration", "food_result.txt")
	del(world)
