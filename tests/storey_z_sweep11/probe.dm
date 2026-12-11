/world/New()
	..()
	spawn(5)
		world.maxx = 20
		world.maxy = 20
		world.maxz = 1
		var/turf/T = locate(10,10,1)
		var/obj/structure/reaction_bench/B = new(T)
		B.collector = new /obj/item/weapon/reagent_containers/glass/beaker(B)
		var/obj/item/weapon/laboratory_burner/U = new(locate(11,10,1))
		U.reagents.add_reagent("pethanol", 5)
		world.log << "[U.heat_bench(B) ? "PASS" : "FAIL"] same storey heats"
		var/obj/structure/loft/L = new(locate(11,10,1))
		B.storey_fitting = 1
		var/obj/structure/loft/L2 = new(T)
		loft_pieces |= L
		loft_pieces |= L2
		world.log << "[!U.heat_bench(B) ? "PASS" : "FAIL"] burner below cannot heat loft bench over solid boards"
		text2file("done", "result.txt")
		del(world)
