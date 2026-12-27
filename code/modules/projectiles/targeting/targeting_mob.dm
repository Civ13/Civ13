// Not saved: a save keeps no owner for the overlay, so a restored one could never aim again.
/mob/living/var/tmp/obj/aiming_overlay/aiming // owned
/mob/living/var/tmp/list/aimed = list()

/// Verb that begins or stops aiming with the held gun.
/mob/verb/toggle_gun_mode()
	set name = "Toggle Gun Mode"
	set desc = "Begin or stop aiming."
	set category = "IC"
	if (usr == src && client)
		client.agent_human_input()

	if (isliving(src))
		var/mob/living/M = src
		if (!M.aiming)
			M.aiming = new(src)
		M.aiming.toggle_active()
	else
		to_chat(src, "<span class='warning'>This verb may only be used by living mobs, sorry.</span>")
	return

/// Stops this mob aiming, optionally only for the given thing, and suppresses the message when no_message is set.
/mob/living/proc/stop_aiming(var/obj/item/thing, var/no_message = FALSE)
	if (!aiming)
		aiming = new(src)
	if (thing && aiming.aiming_with != thing)
		return
	aiming.cancel_aiming(no_message)

/mob/living/death(gibbed,deathmessage="seizes up and falls limp...")
	if (..())
		stop_aiming(no_message=1)

/mob/living/update_canmove()
	..()
	if (lying)
		stop_aiming(no_message=1)

/mob/living/Weaken(amount)
	stop_aiming(no_message=1)
	..()

/mob/living/Destroy()
	npc_spatial_unindex_mob(src)
	if (aiming)
		qdel(aiming)
		aiming = null
	aimed.Cut()
	return ..()

