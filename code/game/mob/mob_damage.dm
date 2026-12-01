
/// Stuns this mob for at least amount, if it can be stunned. Never lowers the current stun.
/mob/proc/Stun(amount)
	if (status_flags & CANSTUN)
		stunned = max(max(stunned,amount),0) //can't go below 0, getting a low amount of stun doesn't lower your current stun
	return

/// Sets this mob's stun to exactly amount, if it can be stunned.
/mob/proc/SetStunned(amount) //if you REALLY need to set stun to a set amount without the whole "can't go below current stunned"
	if (status_flags & CANSTUN)
		stunned = max(amount,0)
	return

/// Adds amount (may be negative) to this mob's stun, never going below zero.
/mob/proc/AdjustStunned(amount)
	if (status_flags & CANSTUN)
		stunned = max(stunned + amount,0)
	return

/// Knocks this mob down for at least amount, if it can be weakened. Never lowers the current value.
/mob/proc/Weaken(amount)
	if (status_flags & CANWEAKEN)
		weakened = max(max(weakened,amount),0)
		update_canmove()	//updates lying, canmove and icons
	return

/// Sets this mob's weakness to exactly amount, if it can be weakened.
/mob/proc/SetWeakened(amount)
	if (status_flags & CANWEAKEN)
		weakened = max(amount,0)
		update_canmove()	//updates lying, canmove and icons
	return

/// Adds amount (may be negative) to this mob's weakness, never going below zero.
/mob/proc/AdjustWeakened(amount)
	if (status_flags & CANWEAKEN)
		weakened = max(weakened + amount,0)
		update_canmove()	//updates lying, canmove and icons
	return

/// Paralyses this mob for at least amount, if it can be paralysed. Never lowers the current value.
/mob/proc/Paralyse(amount)
	if (status_flags & CANPARALYSE)
		paralysis = max(max(paralysis,amount),0)
	return

/// Sets this mob's paralysis to exactly amount, if it can be paralysed.
/mob/proc/SetParalysis(amount)
	if (status_flags & CANPARALYSE)
		paralysis = max(amount,0)
	return

/// Adds amount (may be negative) to this mob's paralysis, never going below zero.
/mob/proc/AdjustParalysis(amount)
	if (status_flags & CANPARALYSE)
		paralysis = max(paralysis + amount,0)
	return

/// Puts this mob to sleep for at least amount and clears its locked facing.
/mob/proc/Sleeping(amount)
	facing_dir = null
	sleeping = max(max(sleeping,amount),0)
	return

/// Sets this mob's sleep time to exactly amount.
/mob/proc/SetSleeping(amount)
	sleeping = max(amount,0)
	return

/// Adds amount (may be negative) to this mob's sleep time, never going below zero.
/mob/proc/AdjustSleeping(amount)
	sleeping = max(sleeping + amount,0)
	return

/// Makes this mob rest for at least amount and clears its locked facing.
/mob/proc/Resting(amount)
	facing_dir = null
	resting = max(max(resting,amount),0)
	return

/// Sets this mob's rest time to exactly amount.
/mob/proc/SetResting(amount)
	resting = max(amount,0)
	return

/// Adds amount (may be negative) to this mob's rest time, never going below zero.
/mob/proc/AdjustResting(amount)
	resting = max(resting + amount,0)
	return
