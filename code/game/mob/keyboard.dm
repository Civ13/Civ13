/// Verb bound to the spacebar: toggles a controlled drone, or makes a human look into the distance.
/mob/verb/on_press_spacebar()

	set category = null
	if (usr == src && client)
		client.agent_human_input()
	if (ishuman(src) && !src.stat)
		var/mob/living/human/H = src
		if (H.using_drone)
			using_drone.toggle_state()
		else
			H.look_into_distance(src)
		return
	return FALSE

/// Hidden verb that attacks in the direction given by a keybind.
/client/verb/attack_direction()
	set name = "attack-direction"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living))
		return

	var/mob/living/current_mob = mob
	if (!current_mob || current_mob.stat != CONSCIOUS)
		return
	var/turf/T = get_step(mob, mob.dir)
	var/mob/living/target = null
	for(var/mob/living/L in storey_contents(T, mob))
		if(L.stat != DEAD)
			target = L
			break
	if(target)
		mob.ClickOn(target)
	return
