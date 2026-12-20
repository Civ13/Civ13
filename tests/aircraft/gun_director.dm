// Gun director cases (code/modules/1713/gun_director.dm), run by probe.dm
// after the air defence cases. Targets are bare axes on the airborne list at
// the open-air level (z2) over the ground (z1), as in radar.dm.

/proc/gun_director_probe_revolver(atom/where)
	var/obj/item/weapon/gun/projectile/revolver/nagant_revolver/G = new(where)
	G.chamber_offset = 0
	G.loaded = list()
	for (var/i in 1 to 7)
		G.loaded += new /obj/item/ammo_casing/a45(G)
	return G

/proc/aircraft_gun_director_checks()
	var/obj/structure/gun_director/D = new(locate(10, 5, 1))
	var/obj/structure/spring_gun/S = new(locate(11, 5, 1))
	S.held_gun = gun_director_probe_revolver(S)
	S.dir = SOUTH
	var/shots = projectile_list.len
	aircraft_check(D.director_guns().len == 1 && (S in D.director_guns()), "the director finds the gun rest beside it")
	aircraft_check(!D.director_target() && D.director_fire() == 0, "with no radar it has nothing to fire at")

	var/obj/structure/radar_station/R = new(locate(12, 8, 1))
	R.switch_on(null)
	aircraft_check(R.on && D.director_radar() == R, "a running radar station within ten tiles feeds it")
	aircraft_check(!D.director_target(), "an empty sky gives it no target")

	var/obj/structure/vehicleparts/axis/aircraft/far = radar_probe_contact(10, 40)
	aircraft_check(!D.director_target(), "an aircraft beyond its reach is no target")
	var/obj/structure/vehicleparts/axis/aircraft/near = radar_probe_contact(11, 15)
	aircraft_check(D.director_target() == locate(11, 15, 1), "the nearest aircraft in reach is aimed at by its shadow")
	aircraft_check(D.director_fire() == 1 && projectile_list.len == shots + 1, "it fires the gun rest at the aircraft")
	aircraft_check(S.dir == NORTH, "the rest is laid on the aircraft")
	var/obj/item/projectile/P = projectile_list[projectile_list.len]
	aircraft_check(P && P.xo == 0 && P.yo == 10 && isnull(P.firer), "the round flies at the shadow with no firer")

	// Friend or foe: a matching transponder code holds fire.
	var/obj/structure/vehicleparts/frame/car/aircraft/F = radar_probe_transponder(near)
	var/obj/item/aircraft_transponder/X = locate() in F
	X.iff_code = 42
	D.iff_code = 42
	aircraft_check(D.is_friend(near) && !D.director_target(), "an aircraft answering with the director's code is held fire on")
	X.iff_code = 7
	aircraft_check(!D.is_friend(near) && D.director_target() == locate(11, 15, 1), "a different code is a target")
	D.iff_code = 0
	X.iff_code = 42
	aircraft_check(!D.is_friend(near), "a director with no code set holds fire on nobody")

	// Switching on keeps a setter for the shot log.
	aircraft_check(D.switch_on("probe") && D.on && D.setter == "probe", "switched on, it keeps who set it")
	D.switch_off()
	aircraft_check(!D.on && !D.director_timer, "switched off, it stops")

	airborne_aircraft -= near
	airborne_aircraft -= far
	for (var/atom/movable/AM in list(near, far, F, D, S, R))
		AM.loc = null
		qdel(AM)
