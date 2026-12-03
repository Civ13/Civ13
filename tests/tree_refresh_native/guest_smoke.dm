// Uses the existing isolated Guest login and production movement callbacks.
// No scripted actor or benchmark movement is started during this observation.
/proc/tree_native_guest_smoke()
	while(!tree_native_clients.len)
		sleep(1)
	var/client/C = tree_native_clients[1]
	while(!C.mob || !isturf(C.mob.loc))
		sleep(1)
	var/turf/start = get_turf(C.mob)
	text2file(json_encode(list("binding"=tree_native_binding, "x"=start.x, "y"=start.y, "z"=start.z)), "guest-joined.json")
	while(C && C.mob)
		var/turf/T = get_turf(C.mob)
		if(T && T.x > start.x && T.y == start.y && T.z == start.z)
			text2file(json_encode(list("binding"=tree_native_binding, "x"=T.x, "y"=T.y, "z"=T.z)), "guest-moved.json")
			return
		sleep(1)
