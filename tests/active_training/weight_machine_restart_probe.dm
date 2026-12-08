// Exercise the real busy flag and production save/load serializer.
/proc/weight_machine_restore_checks()
	var/turf/start = locate(21, 22, 1)
	var/obj/structure/fitness/weightlifter/M = new(start)
	var/mob/living/human/H = training_probe_actor(21, 22)
	H.calories = CALORIE_LOW + 100
	H.water = 100
	var/obj/item/weapon/wrench/W = new(start)
	M.attackby(W, H)
	training_probe_assert(M.weight == 2, "a wrench selects the second weight when the machine is idle")
	spawn(0)
		M.attack_hand(H)
	sleep(3)
	training_probe_assert(M.being_used && !H.may_do_after, "a real lift is under way")
	M.attackby(W, H)
	training_probe_assert(M.weight == 2, "the wrench cannot adjust the weight of a machine in active use")

	var/savefile/F = new("weight-machine.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, M, 1)
	F.cd = map_storage.entry_path(F, ref)
	training_probe_assert(!("being_used" in F.dir) && M.being_used, "saving omits the transient busy flag without interrupting the live lift")
	map_storage.clear_bookkeeping()
	var/obj/structure/fitness/weightlifter/restored = map_storage.Load_Entry(F, ref, starting_loc = locate(22, 22, 1))
	restored.after_load()
	training_probe_assert(restored.weight == 2 && !restored.being_used, "a restored machine retains its weight and is ready to use")

	// Old saves may have stored being_used = 1 during a lift.
	F.cd = map_storage.entry_path(F, ref)
	F["being_used"] << 1
	map_storage.clear_bookkeeping()
	var/obj/structure/fitness/weightlifter/legacy = map_storage.Load_Entry(F, ref, starting_loc = locate(23, 22, 1))
	legacy.after_load()
	training_probe_assert(legacy.weight == 2 && !legacy.being_used, "a stale busy flag does not lock an old save")
	var/mob/living/human/lifter = training_probe_actor(23, 22)
	var/obj/item/weapon/wrench/after_restart = new(get_turf(legacy))
	legacy.attackby(after_restart, lifter)
	training_probe_assert(legacy.weight == 3, "a player can adjust the old machine after restart")
