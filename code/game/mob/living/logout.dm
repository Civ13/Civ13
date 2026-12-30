/mob/living/Logout()
	..()
	if (mind)
		//Per BYOND docs key remains set if the player DCs, becomes null if switching bodies.
		if (!key)	//key and mind have become separated.
			mind.active = FALSE	//This is to stop say, a mind.transfer_to call on a corpse causing a ghost to re-enter its body.

/mob/living/human/Logout()
	place_landmark_last_seen = null
	var/datum/subtile_pull_pair/paired_move = subtile_pull_ownership.owners[src]
	if (paired_move)
		paired_move.lifecycle_stop("controller_left", TRUE)
	// The engine may already have detached client/key during body handoff.
	if (human_subtile_visual_owner && human_subtile_visual_owner.human_subtile_visual_actor == src)
		human_subtile_visual_owner.human_subtile_release_visuals()
	human_subtile_release_glide()
	retire_train_designer()
	retire_designer_sessions()
	human_clients_mob_list -= src
	note_played_now() // sleeper_suspend.dm: when this body's player was last here
	note_leaving() // agent_discord_rest.dm
	. = ..()
	// A sleeper who logged off properly lets go of every hold (offline_sleep_protection.dm).
	addtimer(CALLBACK(src, PROC_REF(offline_sleep_release_holds)), 1)
