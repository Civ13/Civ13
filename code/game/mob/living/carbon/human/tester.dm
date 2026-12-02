/// Tester verb that fully heals this mob after a short delay.
/mob/living/human/proc/selfheal()
	set category = "Tester"
	set name = "Heal Self"
	to_chat(src, "<span class = 'good'>Please wait <b>5</b> seconds.</span>")
	if (do_after(src, 50, get_turf(src)))
		to_chat(src, "<span class = 'good'>You've been fully healed.</span>")
		revive(TRUE)

/// Tester verb that revives and heals this mob after a delay.
/mob/living/human/proc/selfrevive()
	set category = "Tester"
	set name = "Revive Self"
	to_chat(src, "<span class = 'good'>Please wait <b>30</b> seconds.</span>")
	spawn (300)
		if (src)
			to_chat(src, "<span class = 'good'>You've been fully healed/revived.</span>")
			revive(TRUE)