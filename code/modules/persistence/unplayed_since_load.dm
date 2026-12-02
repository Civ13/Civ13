// Val (2026-12-02): when a world nobody has played since it last started has to
// restart for an update, it may update without a new save, because its last
// save already holds what players made. Any client connecting (the host
// too, who could build while on) or an agent action that is not a read marks
// the world played; nothing clears the mark before the world restarts. Weather, growth and other
// unattended changes since the load are not kept, as Val accepted.
// The host reads the mark as "played_since_load" in the lifecycle status
// (nomads_lifecycle.dm) and asks the handover to skip the save
// (restart_transaction.dm execute(skip_unplayed_save)).

var/global/persistence_played_since_load = FALSE

/// Marks this world as played since it started, so the next update saves first.
/proc/persistence_note_played(reason)
	if (persistence_played_since_load)
		return
	persistence_played_since_load = TRUE
	log_game("Persistence: [reason]; an update now saves this world first.")

