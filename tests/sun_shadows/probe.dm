// Full-source probe for the sun (code/modules/1713/sun_shadows.dm): its path by
// latitude and season, the daylight colour, and tree shadows. Isolated startup.
/world
	hub = ""
	visibility = 0
	maxx = 8
	maxy = 8
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/sun_shadows_probe
	sun_latitude = 45

// Skip the real metadata constructor (schedules, factions); only the map global matters.
/obj/map_metadata/sun_shadows_probe/New()
	map = src

/obj/map_metadata/sun_shadows_probe/sunless
	sun_latitude = null

// A plain caster: no seasons, branches or spawned timers.
/obj/structure/wild/sun_shadows_probe_tree
	icon = 'icons/obj/flora/bigtrees.dmi'
	sun_shadow_shape = "canopy"
	sun_shadow_size = 1.5

/obj/structure/wild/sun_shadows_probe_tree/New()
	sun_shadow_register()

var/sun_shadows_probe_checks = 0

/proc/sun_shadows_probe_assert(ok, label)
	sun_shadows_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/sun_shadows_probe_shadows(atom/movable/A)
	. = 0
	for (var/O in A.overlays)
		if (O:icon == 'icons/effects/sun_shadow.dmi')
			throw EXCEPTION("shadow_is_overlay")
	for (var/atom/movable/O in A.vis_contents)
		if (istype(O, /obj/effect/sun_tree_shadow))
			.++

// The seven continents' latitudes as the maps set them.
var/list/sun_shadows_probe_latitudes = list(35, -20, 45, 50, 25, 2, 40)

// The phase change yields (CHECK_TICK); wait for it like the world would.
/proc/sun_shadows_probe_phase(tod)
	sun_shadows_phase(tod)
	while (sun_shadows_busy)
		sleep(1)

// Sets the cloud over the whole probe world and lets the shadows follow it.
/proc/sun_shadows_probe_cloud(cover)
	for (var/i in 1 to weather_air.cloud.len)
		weather_air.cloud[i] = cover
	cloud_shadows_next = 0
	cloud_shadows_step()
	while (cloud_shadows_busy)
		sleep(1)

/proc/sun_shadows_probe_pool(obj/effect/sun_tree_shadow/S)
	for (var/O in S.overlays)
		if (O:icon_state == "pool")
			return O

// The Moon, Mars and the expedition lands have a sun of their own.
/proc/sun_shadows_probe_other_worlds()
	var/obj/map_metadata/home = map
	var/moon_type = /obj/map_metadata/nomads/barren/moon
	var/mars_type = /obj/map_metadata/nomads/barren
	var/obj/map_metadata/nomads/barren/moon/moon = moon_type
	var/obj/map_metadata/nomads/barren/mars = mars_type
	map = new /obj/map_metadata/sun_shadows_probe
	map.sun_latitude = initial(moon.sun_latitude)
	map.sun_axial_tilt = initial(moon.sun_axial_tilt)
	map.sun_sky = initial(moon.sun_sky)
	sun_shadows_probe_assert(abs(sun_height_at(map.sun_latitude, SEASON_SUMMER, "Midday") - sun_height_at(map.sun_latitude, SEASON_WINTER, "Midday")) < 4, "moon_has_no_seasons")
	for (var/tod in list("Early Morning", "Midday", "Evening"))
		var/list/tint = sun_daylight_tint(tod)
		sun_shadows_probe_assert(sun_angles(tod) && tint[1] == 1 && tint[2] == 1 && tint[3] == 1, "moon_sun_white_[tod]")
	map.sun_latitude = initial(mars.sun_latitude)
	map.sun_axial_tilt = initial(mars.sun_axial_tilt)
	map.sun_sky = initial(mars.sun_sky)
	var/list/noon = sun_elevation_tint(60)
	var/list/dusk = sun_elevation_tint(5)
	sun_shadows_probe_assert(noon[1] > 1 && noon[3] < 1 && dusk[1] < 1 && dusk[3] > 1, "mars_blue_sunset")
	for (var/s in list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL, SEASON_WINTER))
		sun_shadows_probe_assert(sun_strength_at(map.sun_latitude, s, "Midday") > 0.85, "mars_panels_[s]")
	map = home
	sun_shadows_probe_assert(expedition_land_latitude("24,31") == 75 && expedition_land_latitude("24,0") == -75, "chart_poles")
	sun_shadows_probe_assert(abs(expedition_land_latitude("3,16")) < 3 && expedition_land_latitude("3,20") > 15, "chart_equator")
	for (var/bad in list(null, "", "24", "24,99", "24,-1", "a,b", 7))
		sun_shadows_probe_assert(isnull(expedition_land_latitude(bad)), "off_chart_[bad]")

/proc/sun_shadows_probe_run()
	// Equinox at 45 north: due south at noon, 45 degrees up.
	var/list/A = sun_position(45, 0, 0.5)
	sun_shadows_probe_assert(A[1] == 180 && A[2] == 45, "equinox_noon_south")
	// Southern hemisphere: the noon sun stands in the north.
	A = sun_position(-20, sun_declination(-20, SEASON_WINTER), 0.5)
	sun_shadows_probe_assert(A[1] == 0 && A[2] > 40 && A[2] < 50, "south_winter_noon_north")
	// Local summer is higher than local winter in both hemispheres.
	for (var/lat in list(50, -20))
		var/list/summer = sun_position(lat, sun_declination(lat, SEASON_SUMMER), 0.5)
		var/list/winter = sun_position(lat, sun_declination(lat, SEASON_WINTER), 0.5)
		sun_shadows_probe_assert(summer[2] > winter[2] + 30, "summer_higher_[lat]")
	// Tropical seasons: wet is the summer sun, dry the winter one.
	sun_shadows_probe_assert(sun_declination(25, SEASON_WET) > 20 && sun_declination(25, SEASON_DRY) < -20 && sun_declination(25, SEASON_SPRING) == 0, "tropical_seasons")
	// Polar night: no sunrise; midnight sun: up all day.
	sun_shadows_probe_assert(!sun_position(75, sun_declination(75, SEASON_WINTER), 0.5), "polar_night")
	A = sun_position(75, sun_declination(75, SEASON_SUMMER), 0.1)
	sun_shadows_probe_assert(A && A[2] > 5, "midnight_sun")
	// Every continent and season: the sun rises in the east half, sets in the
	// west half, and is highest at Midday.
	for (var/lat in sun_shadows_probe_latitudes)
		for (var/s in list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL, SEASON_WINTER))
			var/dec = sun_declination(lat, s)
			var/list/rise = sun_position(lat, dec, 0.1)
			var/list/noon = sun_position(lat, dec, 0.5)
			var/list/set_sun = sun_position(lat, dec, 0.9)
			sun_shadows_probe_assert(rise[1] > 0 && rise[1] < 180, "rises_east_[lat]_[s]")
			sun_shadows_probe_assert(set_sun[1] > 180 && set_sun[1] < 360, "sets_west_[lat]_[s]")
			sun_shadows_probe_assert(noon[2] > rise[2] && noon[2] > set_sun[2], "noon_highest_[lat]_[s]")

	// A map without a latitude keeps the old daylight: no sun, no colour.
	map = new /obj/map_metadata/sun_shadows_probe/sunless
	time_of_day = "Midday"
	sun_shadows_probe_assert(!sun_angles() && !sun_daylight_tint(), "sunless_map")
	map = new /obj/map_metadata/sun_shadows_probe
	season = SEASON_SPRING
	sun_shadows_probe_assert(sun_angles("Midday") && !sun_angles("Night"), "night_no_sun")
	sun_shadows_probe_assert(islist(sun_daylight_tint()), "tinted_daylight")
	// The colour follows the sun's height: a low sun is warmer than a high one,
	// a high sun is white, night is cool, and the same sun hands out one list.
	var/list/low_tint = sun_elevation_tint(10)
	var/list/mid_tint = sun_elevation_tint(25)
	var/list/high_tint = sun_elevation_tint(60)
	sun_shadows_probe_assert(low_tint[1] > mid_tint[1] && mid_tint[1] > 1 && low_tint[3] < mid_tint[3] && mid_tint[3] < 1, "low_sun_warmer")
	sun_shadows_probe_assert(high_tint[1] == 1 && high_tint[2] == 1 && high_tint[3] == 1, "high_sun_white")
	sun_shadows_probe_assert(low_tint[3] >= 0.78 && low_tint[1] <= 1.18, "warmth_bounded")
	sun_shadows_probe_assert(sun_daylight_tint("Evening") == sun_daylight_tint("Evening") && sun_daylight_tint("Evening") == sun_daylight_tint("Early Morning"), "tint_list_stable")
	var/list/evening_tint = sun_daylight_tint("Evening")
	var/list/night_tint = sun_daylight_tint("Night")
	sun_shadows_probe_assert(evening_tint[1] > 1 && evening_tint[3] < 1 && night_tint[3] > 1 && night_tint[1] < 1, "dusk_warm_night_cool")
	// A winter noon is lower, so a little warmer, than a spring one.
	var/list/spring_tint = sun_daylight_tint("Midday")
	season = SEASON_WINTER
	var/list/winter_tint = sun_daylight_tint("Midday")
	sun_shadows_probe_assert(winter_tint[1] > spring_tint[1] && winter_tint[3] < spring_tint[3], "winter_noon_warmer")
	// Polar night: a daylight phase with no sun gets no warm cast.
	map.sun_latitude = 75
	sun_shadows_probe_assert(!sun_angles("Midday") && sun_daylight_tint("Midday") == sun_night_tint, "sunless_phase_cool")
	// Daylight strength follows the sun's height, not only the phase.
	for (var/tod in list("Early Morning", "Morning", "Midday", "Afternoon", "Evening", "Night"))
		sun_shadows_probe_assert(abs(sun_light_at(45, SEASON_SPRING, tod) - time_of_day2luminosity[tod]) < 0.005, "spring_day_as_the_table_[tod]")
		sun_shadows_probe_assert(sun_light_at(5, SEASON_WINTER, tod) >= time_of_day2luminosity[tod] * 0.9, "tropics_bright_[tod]")
		sun_shadows_probe_assert(sun_light_at(-78, SEASON_WINTER, tod) <= 0.15, "polar_winter_dark_[tod]")
		sun_shadows_probe_assert(sun_light_at(72, SEASON_WINTER, tod) >= time_of_day2luminosity["Night"] - 0.001, "never_darker_than_night_[tod]")
		sun_shadows_probe_assert(sun_light_at(50, SEASON_WINTER, tod) <= sun_light_at(50, SEASON_SUMMER, tod), "winter_dimmer_[tod]")
	sun_shadows_probe_assert(sun_light_at(50, SEASON_WINTER, "Midday") > 0.75 && sun_light_at(50, SEASON_WINTER, "Midday") < 0.9, "winter_noon_dimmer_not_dark")
	sun_shadows_probe_assert(sun_light_at(72, SEASON_WINTER, "Midday") > sun_light_at(72, SEASON_WINTER, "Night"), "polar_noon_twilight")
	sun_shadows_probe_assert(sun_light_at(72, SEASON_SUMMER, "Night") > 0.35 && abs(sun_light_at(45, SEASON_SUMMER, "Night") - time_of_day2luminosity["Night"]) < 0.005, "midnight_sun_lights_the_night")
	// Moonlight: a full moon lifts the night a little, never to dusk, and never touches the day.
	sun_shadows_probe_assert(sun_light_at(45, SEASON_SPRING, "Night", 1) > sun_light_at(45, SEASON_SPRING, "Night", 0) + 0.05 && sun_light_at(45, SEASON_SPRING, "Night", 1) < time_of_day2luminosity["Evening"] / 1.5, "full_moon_lifts_the_night")
	sun_shadows_probe_assert(sun_light_at(45, SEASON_SPRING, "Midday", 1) == sun_light_at(45, SEASON_SPRING, "Midday") && sun_light_at(72, SEASON_SUMMER, "Night", 1) == sun_light_at(72, SEASON_SUMMER, "Night"), "moon_leaves_the_sun_alone")
	sun_shadows_probe_assert(moon_fullness() >= 0 && moon_fullness() <= 1, "moon_fullness_bounded")
	sun_shadows_probe_assert(sun_strength_at(72, SEASON_WINTER, "Midday") == 0 && sun_strength_at(45, SEASON_SPRING, "Midday") > 0.98 && sun_strength_at(45, SEASON_SUMMER, "Night") == 0, "panel_strength")
	sun_shadows_probe_assert(sun_is_down("Midday") && sun_is_down("Night"), "polar_winter_sun_down")
	season = SEASON_SUMMER
	sun_shadows_probe_assert(!sun_is_down("Night") && sun_angles("Night"), "midnight_sun_up")
	var/obj/structure/power_protection/line_switch/daylight_switch/lamp_switch = new(locate(7, 7, 1))
	for (var/tod in list("Early Morning", "Midday", "Evening", "Night"))
		sun_shadows_probe_assert(!lamp_switch.scheduled_on(tod), "midnight_sun_lamps_off_[tod]")
	season = SEASON_WINTER
	sun_shadows_probe_assert(lamp_switch.scheduled_on("Midday") && lamp_switch.scheduled_on("Evening"), "polar_winter_lamps_on")
	map.sun_latitude = 45
	sun_shadows_probe_assert(lamp_switch.scheduled_on("Evening") && lamp_switch.scheduled_on("Early Morning") && !lamp_switch.scheduled_on("Midday"), "ordinary_dusk_and_dawn")
	map.sun_latitude = 75
	season = SEASON_SUMMER
	qdel(lamp_switch)
	time_of_day = "Night"
	sun_shadows_probe_assert(daylight_level() == sun_light_at(75, SEASON_SUMMER, "Night") && daylight_lum(0.5) == daylight_level() * 0.5, "readers_share_the_level")
	time_of_day = "Midday"
	season = SEASON_WINTER
	map.sun_latitude = 45
	season = SEASON_SPRING
	sun_shadows_probe_assert(map.persistence_runtime_var("sun_latitude") && map.persistence_runtime_var("sun_sky") && map.persistence_runtime_var("sun_axial_tilt"), "latitude_not_saved")
	sun_shadows_probe_other_worlds()

	// Trees: one shared image per sun, swapped on phase changes, gone at night.
	var/obj/structure/wild/sun_shadows_probe_tree/T1 = new(locate(2, 2, 1))
	var/obj/structure/wild/sun_shadows_probe_tree/T2 = new(locate(5, 5, 1))
	sun_shadows_probe_assert((T1 in sun_shadow_casters) && (T2 in sun_shadow_casters), "casters_registered")
	sun_shadows_probe_phase("Morning")
	sun_shadows_probe_assert(sun_shadows_probe_shadows(T1) == 1 && T1.sun_shadow_overlay && T1.sun_shadow_overlay == T2.sun_shadow_overlay, "morning_shared_shadow")
	// An overlay is hit-tested as part of its tree whatever its own mouse_opacity,
	// so the shadow is a vis_contents object the mouse skips, never saved.
	sun_shadows_probe_assert(istype(T1.sun_shadow_overlay, /obj/effect/sun_tree_shadow) && T1.sun_shadow_overlay.mouse_opacity == 0 && T1.sun_shadow_overlay.plane == FLOOR_PLANE && !T1.sun_shadow_overlay.should_save && !T1.sun_shadow_overlay.loc, "shadow_not_clickable")
	// The shadow carries the pool of shade at the trunk's foot, which keeps its
	// own shape (no stretch or turn) and darkens as the sun climbs.
	var/obj/effect/sun_tree_shadow/morning = T1.sun_shadow_overlay
	sun_shadows_probe_assert(!(morning.vis_flags & VIS_INHERIT_ID) && (morning.vis_flags & VIS_INHERIT_PLANE) && T1.mouse_opacity, "shadow_uses_own_mouse_mask_and_tree_keeps_its_hitbox")
	sun_shadows_probe_assert(morning.overlays.len == 1, "shadow_has_pool")
	var/image/morning_pool = sun_tree_pool_image("canopy", 1.5, 16, 0, sun_tree_angles)
	sun_shadows_probe_assert(morning_pool.icon_state == "pool" && (morning_pool.appearance_flags & RESET_TRANSFORM) && morning_pool.transform.b == 0 && morning_pool.transform.a == morning_pool.transform.e, "pool_keeps_shape")
	var/image/high_pool = sun_tree_pool_image("canopy", 1.5, 16, 0, list(180, 68))
	var/image/bare_pool = sun_tree_pool_image("bare", 1.5, 16, 0, list(180, 68))
	sun_shadows_probe_assert(high_pool.alpha > morning_pool.alpha && bare_pool.alpha < high_pool.alpha, "pool_follows_sun")
	sun_shadows_probe_assert(("pool" in icon_states('icons/effects/sun_shadow.dmi')), "pool_sprite_present")
	// Ground shadows can extend off a visible tree's tile. Their colour must
	// not reveal a silhouette on the pure-black LOS mask.
	for (var/state in list("canopy", "pine", "bare", "pool"))
		var/icon/shade = icon('icons/effects/sun_shadow.dmi', state)
		var/pixel = shade.GetPixel(state == "pool" ? 43 : 33, state == "pool" ? 32 : 1)
		sun_shadows_probe_assert(pixel && lowertext(copytext(pixel, 1, 8)) == "#000000", "shade_leaves_black_los_black_[state]")
	sun_shadows_probe_phase("Evening")
	sun_shadows_probe_assert(sun_shadows_probe_shadows(T1) == 1 && T1.sun_shadow_overlay != morning, "evening_swaps")
	// A tree placed mid-day takes the current shadow at once.
	var/obj/structure/wild/sun_shadows_probe_tree/T3 = new(locate(7, 7, 1))
	sun_shadows_probe_assert(T3.sun_shadow_overlay == T1.sun_shadow_overlay, "new_tree_current_shadow")
	// Bushes and rocks cast their own outline: the shadow wears the caster's
	// sprite in black, and casters showing the same sprite share one.
	var/obj/structure/wild/bush/B1 = new(locate(1, 4, 1))
	var/obj/structure/wild/bush/B2 = new(locate(3, 4, 1))
	var/obj/structure/wild/bush/big/B3 = new(locate(5, 4, 1))
	sun_shadows_probe_assert((B1 in sun_shadow_casters), "bush_registered")
	sun_shadows_probe_assert(sun_silhouette_fit(B1.icon, B1.icon_state), "bush_sprite_read")
	sun_shadows_probe_assert(sun_shadows_probe_shadows(B1) == 1, "bush_has_shadow")
	sun_shadows_probe_assert(B1.sun_shadow_overlay == B2.sun_shadow_overlay, "bushes_share_shadow")
	var/obj/effect/sun_tree_shadow/bush_shadow = B1.sun_shadow_overlay
	sun_shadows_probe_assert(bush_shadow.icon == B1.icon && bush_shadow.icon_state == B1.icon_state && bush_shadow.color == "#000000" && bush_shadow.alpha < 255, "bush_shadow_is_black_outline")
	sun_shadows_probe_assert(bush_shadow.mouse_opacity == 0 && bush_shadow.plane == FLOOR_PLANE && (bush_shadow.appearance_flags & RESET_COLOR) && bush_shadow.overlays.len == 1 && !bush_shadow.loc, "bush_shadow_not_clickable")
	sun_shadows_probe_assert(B3.sun_shadow_overlay != bush_shadow && B3.sun_shadow_overlay.icon_state == B3.icon_state, "other_sprite_other_shadow")
	// The foot and size are read from the sprite's pixels: the big bush stands
	// on the tile's bottom middle and is taller than it is wide.
	var/list/big_fit = sun_silhouette_fit(B3.icon, B3.icon_state)
	sun_shadows_probe_assert(big_fit && big_fit[1] > 12 && big_fit[1] < 20 && big_fit[2] <= 3 && big_fit[4] > big_fit[3] && big_fit == sun_silhouette_fit(B3.icon, B3.icon_state), "outline_fit_from_pixels")
	sun_shadows_probe_assert(!sun_silhouette_fit("none", "none") && !sun_silhouette_shadow_image("none", "none", sun_tree_angles), "missing_sheet_no_shadow")
	// Burned twigs lie flat: no shadow, and the bush stays a caster for later.
	B2.icon_state = "burnedbush1"
	B2.sun_shadow_update()
	sun_shadows_probe_assert(!sun_shadows_probe_shadows(B2) && !B2.sun_shadow_overlay && (B2 in sun_shadow_casters), "burned_bush_no_shadow")
	// Rocks follow the sprite they picked: pebbles cast nothing, a standing
	// stone its thin outline, a basalt boulder its wide one.
	var/obj/structure/wild/rock/R1 = new(locate(1, 6, 1))
	sun_shadows_probe_assert((R1 in sun_shadow_casters), "rock_registered")
	R1.icon_state = "rock4"
	R1.sun_shadow_update()
	sun_shadows_probe_assert(!sun_shadows_probe_shadows(R1), "pebbles_no_shadow")
	R1.icon_state = "rock3"
	R1.sun_shadow_update()
	var/obj/effect/sun_tree_shadow/stone = R1.sun_shadow_overlay
	sun_shadows_probe_assert(sun_shadows_probe_shadows(R1) == 1 && stone.icon_state == "rock3", "standing_stone_outline")
	var/obj/structure/wild/rock/basalt/R2 = new(locate(3, 6, 1))
	// A rock placed by day picks its sprite after registering and refits.
	R2.sun_shadow_update()
	sun_shadows_probe_assert(findtext(R2.icon_state, "basalt") && sun_shadows_probe_shadows(R2) == 1 && R2.sun_shadow_overlay != stone && R2.sun_shadow_overlay.icon_state == R2.icon_state, "basalt_outline")
	var/list/stone_fit = sun_silhouette_fit(R1.icon, "rock3")
	var/list/basalt_fit = sun_silhouette_fit(R2.icon, R2.icon_state)
	sun_shadows_probe_assert(stone_fit[3] < 10 && basalt_fit[3] > 25 && stone_fit[1] < 15, "rock_fit_follows_sprite")
	// The large jungle type draws ferns or flat rock fields; only ferns cast.
	var/obj/structure/wild/largejungle/J1 = new(locate(5, 6, 1))
	J1.icon_state = "rocks1"
	J1.sun_shadow_update()
	sun_shadows_probe_assert(!sun_shadows_probe_shadows(J1), "rock_field_no_shadow")
	J1.icon_state = "bush1"
	J1.sun_shadow_update()
	sun_shadows_probe_assert(sun_shadows_probe_shadows(J1) == 1 && J1.sun_shadow_overlay.icon_state == "bush1", "fern_shadow")
	// Bamboo is a tall clump on the middle of a 64px sprite that the plant
	// shifts 16px west: every sprite it picks casts its outline from a foot on
	// the tile's centre line, and the shadow rides with the shifted plant.
	var/obj/structure/wild/bamboo/M1 = new(locate(3, 2, 1))
	sun_shadows_probe_assert((M1 in sun_shadow_casters) && M1.pixel_x == -16, "bamboo_registered")
	for (var/bamboo_state in list("bamboowall1", "bamboowall2", "bamboowall3", "bamboowall_single1", "bamboowall_single2", "bamboowall_single3"))
		M1.icon_state = bamboo_state
		M1.sun_shadow_update()
		var/list/bamboo_fit = sun_silhouette_fit(M1.icon, bamboo_state)
		sun_shadows_probe_assert(sun_shadows_probe_shadows(M1) == 1 && M1.sun_shadow_overlay.icon == M1.icon && M1.sun_shadow_overlay.icon_state == bamboo_state && M1.sun_shadow_overlay.color == "#000000", "bamboo_outline_[bamboo_state]")
		sun_shadows_probe_assert(bamboo_fit && abs(bamboo_fit[1] + M1.pixel_x - 16) <= 1 && bamboo_fit[2] == 0 && bamboo_fit[4] > 70 && bamboo_fit[4] > bamboo_fit[3], "bamboo_foot_on_tile_centre_[bamboo_state]")
	sun_shadows_probe_assert((M1.sun_shadow_overlay in M1.vis_contents) && !(M1.sun_shadow_overlay.vis_flags & VIS_INHERIT_ID), "bamboo_shadow_rides_plant")
	// Flat ground cover never registers.
	var/obj/structure/wild/tallgrass/G1 = new(locate(7, 6, 1))
	var/obj/structure/wild/burnedbush/G2 = new(locate(7, 4, 1))
	sun_shadows_probe_assert(!(G1 in sun_shadow_casters) && !(G2 in sun_shadow_casters) && !sun_shadows_probe_shadows(G1), "ground_cover_no_shadow")
	// The outline turns with the sun like a tree's shadow.
	sun_shadows_probe_phase("Morning")
	sun_shadows_probe_assert(sun_shadows_probe_shadows(B1) == 1 && B1.sun_shadow_overlay != bush_shadow && B1.sun_shadow_overlay.icon_state == B1.icon_state, "outline_swaps_with_sun")
	sun_shadows_probe_phase("Night")
	sun_shadows_probe_assert(!sun_shadows_probe_shadows(B1) && !sun_shadows_probe_shadows(R2) && !sun_shadows_probe_shadows(J1), "night_clears_bushes_and_rocks")
	qdel(R2)
	sun_shadows_probe_assert(!(R2 in sun_shadow_casters), "rock_destroy_unregisters")
	sun_shadows_probe_assert(!sun_shadows_probe_shadows(T1) && !T1.sun_shadow_overlay && !sun_tree_angles, "night_clears")
	// Cloud fades the shadows, and they come back when it clears.
	time_of_day = "Midday"
	sun_shadows_probe_phase("Midday")
	weather_air = new
	sun_shadows_probe_cloud(0)
	var/obj/effect/sun_tree_shadow/crisp = T1.sun_shadow_overlay
	sun_shadows_probe_assert(crisp && crisp.sun_cast[1] == "tree", "clear_sky_crisp")
	sun_shadows_probe_cloud(0.2)
	sun_shadows_probe_assert(T1.sun_shadow_overlay == crisp, "broken_cloud_changes_nothing")
	sun_shadows_probe_cloud(0.5)
	var/obj/effect/sun_tree_shadow/half = T1.sun_shadow_overlay
	sun_shadows_probe_assert(half != crisp && half.alpha < crisp.alpha && half.alpha > crisp.alpha * 0.4, "half_cloud_fades_shadow")
	sun_shadows_probe_cloud(1)
	var/obj/effect/sun_tree_shadow/faint = T1.sun_shadow_overlay
	sun_shadows_probe_assert(sun_shadows_probe_shadows(T1) == 1 && faint.alpha > 0 && faint.alpha < half.alpha && faint.alpha <= crisp.alpha * 0.11, "overcast_faint_shadow")
	sun_shadows_probe_assert(faint.icon_state == crisp.icon_state && faint.layer == crisp.layer && faint.plane == crisp.plane && !faint.mouse_opacity && !faint.should_save && faint.overlays.len == crisp.overlays.len, "faint_is_the_same_shadow")
	var/image/crisp_pool = sun_shadows_probe_pool(crisp)
	var/image/faint_pool = sun_shadows_probe_pool(faint)
	sun_shadows_probe_assert(crisp_pool && faint_pool && faint_pool.alpha < crisp_pool.alpha && faint_pool.alpha >= crisp_pool.alpha * 0.45, "shade_under_the_crown_stays")
	sun_shadows_probe_assert(T2.sun_shadow_overlay == faint, "faint_shadow_shared")
	sun_shadows_probe_assert(faint.sun_turned_twin(90) == crisp.sun_turned_twin(90).cloud_softened(4), "turned_view_faint_too")
	// A new sun casts its shadows under the cloud that is there.
	time_of_day = "Morning"
	sun_shadows_probe_phase("Morning")
	sun_shadows_probe_assert(T1.sun_shadow_overlay != faint && T1.sun_shadow_overlay.sun_cast[1] == "cloud", "new_sun_under_cloud")
	time_of_day = "Midday"
	sun_shadows_probe_phase("Midday")
	sun_shadows_probe_cloud(0)
	sun_shadows_probe_assert(T1.sun_shadow_overlay == crisp && T2.sun_shadow_overlay == crisp, "clearing_sharpens")
	weather_air = null
	// The season turning moves the sun on the next phase.
	sun_shadows_probe_phase("Midday")
	var/list/spring_noon = sun_tree_angles
	season = SEASON_WINTER
	sun_shadows_probe_phase("Midday")
	sun_shadows_probe_assert(sun_tree_angles && sun_tree_angles[2] < spring_noon[2], "season_lowers_sun")
	qdel(T3)
	sun_shadows_probe_assert(!(T3 in sun_shadow_casters), "destroy_unregisters")
	sun_shadows_probe_assert(sun_ambient_shadow_x() == 0, "noon_shadow_straight_down")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sun_shadows_probe_run()
	catch (var/exception/probe_error)
		error = probe_error.name
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sun_shadows_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
