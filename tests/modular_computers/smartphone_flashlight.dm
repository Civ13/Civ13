// Exercise the player's flashlight action and the fixture's real world save/load.
/proc/mc_prepare_smartphone_flashlight(obj/item/weapon/telephone/mobile/smartphone/phone)
	var/turf/phone_turf = get_turf(phone)
	var/mob/living/human/mc_fixture/user = new(phone_turf)
	phone.forceMove(user)
	phone.torch_charge = 3
	phone.secondary_attack_self(user)
	phone.forceMove(phone_turf)
	mc_check(phone.torch_on && phone.light_range == 4 && (phone in processing_objects), "the flashlight is switched on before saving")

/proc/mc_check_restored_smartphone_flashlight(obj/item/weapon/telephone/mobile/smartphone/phone)
	mc_check(phone && phone.torch_on && phone.light && (phone in processing_objects), "the restored flashlight emits light and resumes processing")
	mc_check(phone && phone.torch_charge == 3 && phone.process_interval(2) != PROCESS_KILL && phone.torch_charge == 1, "the restored flashlight drains its saved charge")
	mc_check(phone && phone.process_interval(2) == PROCESS_KILL && !phone.torch_on && !phone.light && !phone.torch_charge, "the restored flashlight goes out when its battery runs flat")
