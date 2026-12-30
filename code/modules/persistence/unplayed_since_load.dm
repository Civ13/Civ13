// A world whose last save already holds everything need not save again. Val
// (2026-12-29): "Servers that haven't been running or have made no progress
// since the previous save should skip saving"; before that (2026-12-02) only an
// update of a world nobody had played since it started went without one.
//
// Progress is what people do, or what is done for them: a client connected (the
// host too, who could build while on) or left, an agent action that is not a
// read, a piece of work by an away worker (faction_away_work.dm), and anything
// that comes or goes between lands. Weather, growth, decay and animals are not:
// an empty world where only those go on makes no automatic saves. It does save
// when it stops or moves to an update, once it has run longer than one usual
// interval since its save, so that crops do not fall back a day at every update.
//
// Saves somebody asks for (admin, vote) always run. The host reads the answers
// as "played_since_load" and "unsaved_progress" in the lifecycle status
// (nomads_lifecycle.dm); the first keeps its old name for hosts not yet updated.

/// Counts up with every piece of progress; compared with persistence_progress_saved.
var/global/persistence_progress = 0
/// persistence_progress when the last completed save began. A loaded world starts equal to its save.
var/global/persistence_progress_saved = 0

/// Marks that something happened here which the last save does not hold.
/proc/persistence_note_progress()
	persistence_progress = (persistence_progress + 1) % 16000000

/// Marks this world as played, so its next automatic save and update save it.
/proc/persistence_note_played(reason)
	if (persistence_progress == persistence_progress_saved)
		log_game("Persistence: [reason]; the world saves again.")
	persistence_note_progress()

/// TRUE when the last completed save lacks something people did, or there is none yet.
/proc/persistence_save_due()
	if (persistence_progress != persistence_progress_saved || persistence_played_since_save)
		return TRUE
	if (!fexists("map_saves/save_complete.txt"))
		return TRUE
	// Goods and travellers taken in or sent off are confirmed to the other land by a save.
	if (transfer_bridge && length(transfer_bridge.applied))
		return TRUE
	return persistence_ship_landfall_waiting()

/// TRUE when this world must save before it stops or moves: also when it ran on by itself for longer than a usual interval.
/proc/persistence_stop_save_due()
	return persistence_save_due() || world.time - last_persistence_save_time > persistence_idle_save_interval()
