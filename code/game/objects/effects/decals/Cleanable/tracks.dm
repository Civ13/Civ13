// Stolen en masse from N3X15 of /vg/station with much gratitude.

// The idea is to have 4 bits for coming and 4 for going.
#define TRACKS_COMING_NORTH TRUE
#define TRACKS_COMING_SOUTH 2
#define TRACKS_COMING_EAST  4
#define TRACKS_COMING_WEST  8
#define TRACKS_GOING_NORTH  16
#define TRACKS_GOING_SOUTH  32
#define TRACKS_GOING_EAST   64
#define TRACKS_GOING_WEST   128

// 5 seconds
#define TRACKS_CRUSTIFY_TIME   50

// color-dir-dry

/datum/fluidtrack
	var/direction=0
	var/basecolor="#A10808"
	var/wet=0
	var/fresh=1
	var/crusty=0
	var/image/overlay

	New(_direction,_color,_wet)
		direction=_direction
		basecolor=_color
		wet=_wet

/obj/effect/decal/cleanable/blood/tracks/reveal_blood()
	if (!fluorescent)
		if (stack && stack.len)
			for (var/datum/fluidtrack/track in stack)
				track.basecolor = COLOR_LUMINOL
		..()

// Footprints, tire trails...
/obj/effect/decal/cleanable/blood/tracks
	amount = FALSE
	random_icon_states = null
	icon = 'icons/effects/fluidtracks.dmi'
	icon_state = ""
	var/coming_state="blood1"
	var/going_state="blood2"

	// List of laid tracks and their colors.
	var/list/datum/fluidtrack/stack=list()

	/**
	* Add tracks to an existing trail.
	*
	* @param DNA bloodDNA to add to collection.
	* @param comingdir Direction tracks come from, or 0.
	* @param goingdir Direction tracks are going to (or FALSE).
	* @param bloodcolor Color of the blood when wet.
	*/
	proc/AddTracks(var/list/DNA, var/comingdir, var/goingdir, var/bloodcolor="#A10808")
		var/updated = FALSE
		var/wet_until = world.time + TRACKS_CRUSTIFY_TIME
		for (var/i = 0; i < 4; i++)
			var/coming_bit = 1 << i
			var/going_bit = coming_bit << 4
			if ((comingdir & coming_bit) && set_track(coming_bit, bloodcolor, wet_until))
				updated = TRUE
			if ((goingdir & coming_bit) && set_track(going_bit, bloodcolor, wet_until))
				updated = TRUE

		if (islist(blood_DNA))
			blood_DNA |= DNA.Copy()
		if (updated)
			update_icon()

	proc/set_track(direction, bloodcolor, wet_until)
		for (var/datum/fluidtrack/track in stack)
			if (track.direction != direction)
				continue
			if (track.wet == wet_until && track.basecolor == bloodcolor)
				return FALSE
			stack.Remove(track)
			break
		// Draw the refreshed segment above older ones.
		stack.Add(new /datum/fluidtrack(direction, bloodcolor, wet_until))
		return TRUE

	update_icon()
		overlays.Cut()
		color = "#FFFFFF"
		var/truedir=0

		for (var/datum/fluidtrack/track in stack)
			var/state=coming_state
			truedir=track.direction
			if (truedir&240) // Check if we're in the GOING block
				state=going_state
				truedir=truedir>>4

			if (track.overlay)
				track.overlay=null
			var/image/I = image(icon, icon_state=state, dir=num2dir(truedir))
			I.color = track.basecolor

			track.fresh=0
			track.overlay=I
			overlays += I

/obj/effect/decal/cleanable/blood/tracks/footprints
	name = "wet footprints"
	dryname = "dried footprints"
	desc = "Whoops..."
	drydesc = "Whoops..."
	coming_state = "human1"
	going_state  = "human2"
	amount = FALSE

/obj/effect/decal/cleanable/blood/tracks/wheels
	name = "wet tracks"
	dryname = "dried tracks"
	desc = "Whoops..."
	drydesc = "Whoops..."
	coming_state = "wheels"
	going_state  = ""
	desc = "They look like tracks left by wheels."
	gender = PLURAL
	random_icon_states = null
	amount = FALSE