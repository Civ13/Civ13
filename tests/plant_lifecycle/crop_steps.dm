// What a growing crop asks of the rest of the game (code/modules/1713/crop_*.dm),
// for the small builds that compile only its growth and water procs. There is no
// frost, hail, flood, blight, breeding or well here; a dry minute takes 15 water
// and a wilted crop never grows. The area's icon_state is what falls from the sky.
// tests/crop_watering has the real drain and wilting.
#ifndef BASELINE
/obj/structure/farming/plant/proc/crop_wilting_holds_growth()
	return water <= 0
/obj/structure/farming/plant/proc/crop_gene_nutrition(soil)
	return soil
/obj/structure/farming/plant/proc/crop_gene_water_saved(lost)
	return 0
/obj/structure/farming/plant/proc/frost_plant_step()
	return FALSE
/obj/structure/farming/plant/proc/hail_plant_step()
	return FALSE
/obj/structure/farming/plant/proc/flood_plant_step()
	return FALSE
/obj/structure/farming/plant/proc/crop_blight_step()
	return FALSE
/obj/structure/farming/plant/proc/crop_well_step(climate)
	return FALSE
/obj/structure/farming/plant/proc/crop_water_drain(climate)
	return 15
/obj/structure/farming/plant/var/thirsty_minutes = 0
/obj/structure/farming/plant/proc/crop_thirst_step()
	water = 0
	thirsty_minutes++
/proc/crop_well_waters(turf/plot)
	return FALSE
/proc/weather_look_at(atom/A)
	var/area/place = get_area(A)
	return place.icon_state
/turf/floor/beach/water/coastwater
/turf/floor/beach/water/ice
/proc/is_liquid_water(turf/T)
	return istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/beach/water/ice)
#endif
