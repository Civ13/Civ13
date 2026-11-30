/proc/assert_footprint_overlays(obj/effect/decal/cleanable/blood/tracks/footprints/prints, list/expected, label)
	var/list/actual = list()
	for (var/footprint_appearance in prints.overlays)
		actual += "[footprint_appearance:icon_state]/[footprint_appearance:dir]/[footprint_appearance:color]"
	world.log << "[label]: [jointext(actual, ", ")]"
	decal_assert(length(actual) == length(expected), "[label] overlay count")
	for (var/index in 1 to expected.len)
		decal_assert(actual[index] == expected[index], "[label] overlay [index]: expected [expected[index]], got [actual[index]]")

/proc/probe_blood_footprints(turf/tile)
	var/footprint_type = /obj/effect/decal/cleanable/blood/tracks/footprints
	var/list/first_dna = list("first-print" = "A+")
	var/list/second_dna = list("second-print" = "O+")
	tile.AddTracks(footprint_type, first_dna, EAST, 0, "#aa0000")
	tile.AddTracks(footprint_type, first_dna, 0, EAST, "#aa0000")
	var/obj/effect/decal/cleanable/blood/tracks/footprints/prints = locate(footprint_type) in tile
	assert_footprint_overlays(prints, list("human1/[EAST]/#aa0000", "human2/[EAST]/#aa0000"), "first eastward pass")

	tile.AddTracks(footprint_type, second_dna, EAST, 0, "#0055aa")
	assert_footprint_overlays(prints, list("human2/[EAST]/#aa0000", "human1/[EAST]/#0055aa"), "second arrival preserves the previous departure")
	tile.AddTracks(footprint_type, second_dna, 0, EAST, "#0055aa")
	assert_footprint_overlays(prints, list("human1/[EAST]/#0055aa", "human2/[EAST]/#0055aa"), "second eastward pass")
	decal_assert(prints.blood_DNA["first-print"] == "A+" && prints.blood_DNA["second-print"] == "O+", "both footsteps contribute DNA")

	tile.AddTracks(footprint_type, second_dna, EAST, EAST | NORTH, "#0055aa")
	assert_footprint_overlays(prints, list("human1/[EAST]/#0055aa", "human2/[EAST]/#0055aa", "human2/[NORTH]/#0055aa"), "unchanged eastward segments retain their stack order")
	prints.reveal_blood()
	var/reveal_color = lowertext(COLOR_LUMINOL)
	assert_footprint_overlays(prints, list("human1/[EAST]/[reveal_color]", "human2/[EAST]/[reveal_color]", "human2/[NORTH]/[reveal_color]"), "luminol reveals each segment")
	qdel(prints)

	tile.AddTracks(footprint_type, first_dna, EAST, 0, "#aa0000")
	var/obj/effect/decal/cleanable/blood/tracks/footprints/split = locate(footprint_type) in tile
	tile.AddTracks(footprint_type, first_dna, EAST, EAST, "#aa0000")
	assert_footprint_overlays(split, list("human1/[EAST]/#aa0000", "human2/[EAST]/#aa0000"), "same-tick arrival does not suppress an unrecorded departure")
	qdel(split)
