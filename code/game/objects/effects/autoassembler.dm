//automatically assembles a vehicle in a certain range.
//requirements: 1 engine, 1 fueltank, 1 axis, 1 driving seat. All must have frames in their respective tiles.

/obj/effect/autoassembler
	name = "auto assembler"
	desc = "automatically assembles a vehicle in range."
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "AA"
	invisibility = 101
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	var/rangef = 2

/obj/effect/autoassembler/New()
	..()
	spawn(10)
		if (QDELETED(src) || !loc)
			return
		var/rangeto = range(rangef,loc)
		//first we assign the axis
		var/done1 = FALSE
		var/obj/structure/vehicleparts/frame/central = null
		var/obj/structure/vehicleparts/axis/assembled_axis = null
		for (var/obj/structure/vehicleparts/axis/A in rangeto)
			if (!done1)
				for (var/obj/structure/vehicleparts/frame/F in A.loc)
					if (!done1)
						SET_LAZY_ON(F, axis, A)
						A.components |= F
						F.anchored = TRUE
						F.dir = A.dir
						F.name = A.name
						if (A.doorcode != 0)
							F.doorcode = A.doorcode
						done1 = TRUE
						central = F
						assembled_axis = A
		if (!central)
			world.log << "<b>Axis error! ([x],[y])</b>"
			qdel(src)
			return
		//now connect all the frames
		for (var/obj/structure/vehicleparts/frame/A in rangeto)
			if (!A.axis)
				SET_LAZY_ON(A, axis, central.axis)
				var/found = FALSE
				for (var/obj/structure/vehicleparts/frame/F in central.axis.components)
					if (F == A)
						found = TRUE
				if (!found)
					central.axis.components += A
				A.anchored = TRUE
				A.dir = central.axis.dir
				A.name = central.axis.name
				if (central.axis.doorcode != 0)
					A.doorcode = central.axis.doorcode
		for (var/obj/structure/vehicleparts/frame/AA in loc)
			if (!AA.axis)
				SET_LAZY_ON(AA, axis, central.axis)
				var/found = FALSE
				for (var/obj/structure/vehicleparts/frame/F in central.axis.components)
					if (F == AA)
						found = TRUE
				if (!found)
					central.axis.components += AA
				AA.anchored = TRUE
				AA.dir = central.axis.dir
				AA.name = central.axis.name
				if (central.axis.doorcode != 0)
					AA.doorcode = central.axis.doorcode
		//then the engine
		var/done2 = FALSE
		for (var/obj/structure/engine/E in rangeto)
			if (!done2)
				for (var/obj/structure/vehicleparts/frame/F in E.loc)
					if (!done2)
						SET_LAZY_ON(central.axis, engine, E)
						E.anchored = TRUE
						if (istype(E, /obj/structure/engine/internal))
							if (istype(central.axis,/obj/structure/vehicleparts/axis/car))
								E.icon = 'icons/obj/vehicles/vehicleparts.dmi'
								E.engineclass = "carengine"
								E.density = TRUE
								E.update_icon()

							else
								E.icon = 'icons/obj/vehicles/vehicleparts.dmi'
								E.engineclass = "engine"
								E.update_icon()
						done2 = TRUE
		for (var/obj/structure/vehicleparts/movement/sail/S in rangeto)
			for (var/obj/structure/vehicleparts/frame/ship/F in S.loc)
				central.axis.masts += S
				S.anchored = TRUE
				S.dir = central.axis.dir
				S.update_icon()
//		if (!done2)
//			world.log << "<b>Engine error! ([x],[y])</b>"
//			return FALSE
		//then the fueltank
		var/done3 = FALSE
		for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/E in rangeto)
			if (!done3)
				if (istype(central.axis,/obj/structure/vehicleparts/axis/car))
					E.icon_state = "fueltank_incar"
				if (central.axis.engine)
					SET_LAZY_ON(central.axis.engine, fueltank, E)
				E.anchored = TRUE
				done3 = TRUE
//		if (!done3)
//			world.log << "<b>Fueltank error! ([x],[y])</b>"
//			return FALSE
		//finally, the drivers seat
		var/done4 = FALSE
		for (var/obj/structure/bed/chair/drivers/D in rangeto)
			if (!done4)
				for (var/obj/structure/vehicleparts/frame/F in D.loc)
					if (!done4)
						D.anchored = TRUE
						D.dir = central.axis.dir
						SET_LAZY_ON(D, axis, central.axis)
						SET_LAZY_ON(central.axis, wheel, D.wheel)
						SET_LAZY_ON(central.axis.wheel, control, F)
						done4 = TRUE
		for (var/obj/structure/vehicleparts/shipwheel/D in rangeto)
			if (!done4)
				for (var/obj/structure/vehicleparts/frame/ship/F in D.loc)
					if (!done4)
						D.anchored = TRUE
						D.dir = central.axis.dir
						SET_LAZY_ON(D, ship, central.axis)
						done4 = TRUE
//		if (!done4)
//			world.log << "<b>Driver's Seat error! ([x],[y])</b>"
//			return FALSE
		sleep(2)
		if (isemptylist(assembled_axis.corners) || !assembled_axis.corners[1])
			assembled_axis.check_corners()
		if (assembled_axis.corners.len >= 2 && assembled_axis.corners[2])
			var/turf/front_left = get_turf(assembled_axis.corners[2])
			if (front_left && assembled_axis.loc != front_left)
				assembled_axis.loc = front_left
		var/list/square = assembled_axis.assembly_square()
		if (!square.len)
			// Fallback for irregular frames: compute turning square from actual assembled frame bounds.
			var/min_x = INFINITY
			var/max_x = 0
			var/min_y = INFINITY
			var/max_y = 0
			for (var/obj/structure/vehicleparts/frame/F in assembled_axis.components)
				var/turf/FT = get_turf(F)
				if (!FT)
					continue
				min_x = min(min_x, FT.x)
				max_x = max(max_x, FT.x)
				min_y = min(min_y, FT.y)
				max_y = max(max_y, FT.y)
			if (max_x >= min_x && max_y >= min_y)
				var/side = max(max_x - min_x + 1, max_y - min_y + 1, assembled_axis.maxdist)
				for (var/sx = min_x, sx < min_x + side, sx++)
					for (var/sy = min_y, sy < min_y + side, sy++)
						var/turf/ST = locate(sx, sy, z)
						if (ST)
							square += ST
		for (var/turf/T in square)
			var/doneps = FALSE
			for (var/obj/structure/vehicleparts/frame/FRE in T)
				if (FRE.axis == assembled_axis)
					doneps = TRUE
			if (!doneps)
				var/obj/effect/pseudovehicle/PV = new/obj/effect/pseudovehicle(T)
				SET_LAZY_ON(PV, link, assembled_axis)
				PV.dir = assembled_axis.dir
				assembled_axis.components += PV
		//and the tracks
		for (var/obj/structure/vehicleparts/movement/M in rangeto)
			if (!istype(M, /obj/structure/vehicleparts/movement/sail))
				for (var/obj/structure/vehicleparts/frame/F in M.loc)
					M.MouseDrop(F)
		for (var/obj/structure/vehicleparts/VP in range(3,src))
			if (istype(VP, /obj/structure/vehicleparts/frame) && VP:axis && VP:axis != assembled_axis)
				continue
			VP.dir = assembled_axis.dir
		if (central.axis.reg_number == "000")
			central.axis.new_number()
		for (var/obj/structure/vehicleparts/license_plate/LP in rangeto)
			if (!LP.axis || LP.axis != central.axis)
				SET_LAZY_ON(LP, axis, central.axis)
				LP.reg_number = central.axis.reg_number
				LP.name = "[LP.reg_number]"
				LP.desc = "A vehicle registration plate reading <b>[LP.reg_number]</b>."
		assembled_axis.core_origin_tag = assembled_axis.hand_built ? "hand" : "premade"
		assembled_axis.vehicle_finalize_assembled()
//		world.log << "[assembled_axis] assembly complete."
		qdel(src)
		return