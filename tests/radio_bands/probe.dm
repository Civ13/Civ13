// Native probe for radio bands (code/modules/1713/radio_bands.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/radio_bands/probe.dm 240
/world
	hub = ""
	hub_password = ""
	maxx = 120
	maxy = 15
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/rock_radio_failures = 0
var/rock_radio_runtime_error = FALSE
/proc/rock_radio_check(condition, label)
	if (!condition)
		rock_radio_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	rock_radio_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		rock_radio_probe_run()
	catch(var/exception/e)
		rock_radio_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rock_radio_failures, "runtime_error" = rock_radio_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/rock_radio_set(x, y, freq, storey = 0)
	var/obj/structure/radio/R = new(locate(x, y, 1))
	R.freq = freq
	R.storey_fitting = storey
	return R

/proc/rock_radio_probe_run()
	// Bands.
	rock_radio_check(radio_band(150) == "LF" && radio_band(1000) == "MF" && radio_band(7100) == "HF" && radio_band(40000) == "VHF" && radio_band(446000) == "UHF" && isnull(radio_band("Red (private)")), "frequencies fall in their real bands")
	rock_radio_check(radio_freq_text(150) == "150 kHz" && radio_freq_text(7100) == "7.1 MHz", "frequencies read in kHz, then MHz")

	// Longwave and mediumwave.
	var/obj/structure/radio/lw = rock_radio_set(5, 5, 150)
	var/obj/structure/radio/lw_far = rock_radio_set(115, 5, 150)
	rock_radio_check(!radio_band_blocked(lw, lw_far), "longwave reaches across the land")
	var/obj/structure/radio/mw = rock_radio_set(5, 6, 1000)
	var/obj/structure/radio/mw_far = rock_radio_set(115, 6, 1000)
	rock_radio_check(!radio_band_blocked(mw, mw_far), "mediumwave reaches across the land")

	// Underground.
	var/obj/structure/radio/mw_cellar = rock_radio_set(60, 6, 1000, -1)
	rock_radio_check(!radio_band_blocked(mw_cellar, mw_far), "a mediumwave set in a shallow cellar still gets through")
	var/obj/structure/radio/mw_deep = rock_radio_set(10, 6, 1000, -3)
	rock_radio_check(radio_underground(mw_deep) && radio_band_blocked(mw_deep, mw_far) && radio_band_blocked(mw_far, mw_deep), "rock stops mediumwave reaching a far surface set, both ways")
	rock_radio_check(!radio_band_blocked(mw_deep, mw), "it still reaches a set at the mine head 5 tiles away")
	var/obj/structure/radio/mw_gallery = rock_radio_set(24, 6, 1000, -2)
	rock_radio_check(!radio_band_blocked(mw_deep, mw_gallery), "two underground sets 14 tiles apart along the tunnels hear each other")
	mw_gallery.loc = locate(27, 6, 1)
	rock_radio_check(radio_band_blocked(mw_deep, mw_gallery), "underground sets 17 tiles apart do not")
	var/obj/structure/radio/lw_deep = rock_radio_set(10, 5, 150, -3)
	rock_radio_check(!radio_band_blocked(lw_deep, lw_far) && radio_reaches_surface(lw_deep, 150) && !radio_reaches_surface(mw_deep, 1000), "longwave gets out of the rock")
	var/area/caribbean/void/caves/C = new
	var/turf/cave_turf = locate(110, 10, 1)
	C.contents += cave_turf
	var/obj/item/weapon/radio/handheld = new(cave_turf)
	handheld.freq = 7100
	var/obj/structure/radio/hf_near_town = rock_radio_set(20, 10, 7100)
	rock_radio_check(radio_underground(handheld) && radio_band_blocked(handheld, hf_near_town), "a shortwave set in a cave cannot reach the far surface")
	rock_radio_check(!radio_band_blocked(handheld, rock_radio_set(115, 10, 7100)), "a cave set reaches a set near the cave mouth")

	// Shortwave skip zone.
	var/obj/structure/radio/hf = rock_radio_set(5, 8, 7100)
	rock_radio_check(!radio_band_blocked(hf, rock_radio_set(40, 8, 7100)), "shortwave ground wave reaches 35 tiles")
	rock_radio_check(radio_band_blocked(hf, rock_radio_set(65, 8, 7100)), "60 tiles off is in the skip zone")
	rock_radio_check(!radio_band_blocked(hf, rock_radio_set(100, 8, 7100)), "the sky wave comes down 95 tiles off")

	// VHF and UHF: line of sight.
	var/obj/structure/radio/vhf = rock_radio_set(5, 12, 40000)
	rock_radio_check(!radio_band_blocked(vhf, rock_radio_set(60, 12, 40000)), "VHF reaches 55 tiles over open ground")
	rock_radio_check(radio_band_blocked(vhf, rock_radio_set(75, 12, 40000)), "but not 70")
	rock_radio_check(!radio_band_blocked(vhf, rock_radio_set(75, 13, 40000, 1)), "a set one storey up reaches further")
	var/obj/structure/radio/vhf_behind = rock_radio_set(20, 14, 40000)
	var/obj/structure/radio/uhf = rock_radio_set(5, 14, 446000)
	var/obj/structure/radio/uhf_behind = rock_radio_set(20, 14, 446000)
	vhf.loc = locate(5, 14, 1)
	for (var/x in list(8, 10, 12, 14))
		new /turf/wall(locate(x, 14, 1))
	rock_radio_check(radio_band_blocked(vhf, vhf_behind), "four walls eat a 15 tile VHF link")
	rock_radio_check(!radio_band_blocked(uhf, uhf_behind), "UHF gets through the same four walls")
	new /turf/wall/rockwall(locate(16, 14, 1))
	rock_radio_check(radio_band_blocked(uhf, uhf_behind), "natural rock between the sets blocks UHF")
	rock_radio_check(radio_band_blocked(uhf, rock_radio_set(40, 2, 446000)), "UHF does not reach 35 tiles")
	rock_radio_check(!radio_band_blocked(lw, lw), "a set never blocks itself")

	// Tuning ranges by era.
	var/obj/item/weapon/radio/walkietalkie/W = new(locate(1, 1, 1))
	var/obj/item/weapon/radio/walkietalkie/headset/HS = new(locate(1, 1, 1))
	rock_radio_check(radio_band(W.freq) == "VHF" && W.tune_min == 2000 && radio_band(HS.freq) == "UHF" && HS.tune_max == 3000000, "walkie-talkies start on VHF and headsets on UHF")
	rock_radio_check(lw.tune_max == 3000 && new /obj/structure/radio/transmitter_receiver(locate(1, 2, 1)):tune_max == 30000, "early receivers stop at mediumwave, two-way sets reach shortwave")
