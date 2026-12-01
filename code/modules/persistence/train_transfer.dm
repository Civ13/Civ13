// Runtime flags shared by train transfers. Trains cross between lands over
// linked borders (train_edge_crossing.dm); the Rail Yard hub departures of
// the earlier draft are not built (docs/interregion-trains-plan.md).
/obj/structure/trains/var/tmp/train_transfer_busy = FALSE

/obj/structure/trains/persistence_runtime_var(key)
	if(key == "train_transfer_busy" || key == "train_glide_was" || key == "train_arc_posed" || key == "train_edge_asking" || key == "train_edge_asked_at" || key == "edge_throttle_operator") return TRUE
	return ..()
