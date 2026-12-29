// The Rave Hall of Hotel Delphine: the concert hall built for the rave film (tests/rave_venue/build_map.py), with its bars,
// back rooms, two galleries and roof terrace, as one room of the hotel with stairs in it. A person of the hotel can't step
// over a chair, so a few chairs, sofas and tables stand elsewhere than in the film. tests/hotel/test_hotel.py holds the
// two plans against each other.

/// How far apart the rows of the film's map and those of the hotel's room lie: the building there begins at y 6.
#define HALL_LOW 6

/// The hall as text, storey by storey from the ground up and each from north to south. A character is one tile, and the
/// outermost ones are the walls round the room, so the room's own tile 1, 1 is the second character of the last row but one.
/// '#' is wall, '=' window, '+' a door, 'G' the loading door, '~' a parapet, ' ' open air; hotel_hall_legend() has the rest.
/proc/hotel_hall_rows()
	var/static/list/rows = null
	if (!rows)
		rows = list(
			list(
				@"################################",
				@"#nnnnoool#mc7T4..lloo#XXUU..f0f#",
				@"#^^^^...l#...........#........9#",
				@"#......t.#.(TT)(@)...+.........G",
				@"#psSSz.v.#.(TT)(t)...#.........G",
				@"#t.....P.+......@...8#.........#",
				@"#p.123..p#p.123...v.p#dy.....pv#",
				@"######+########+##########+#####",
				@"#......p.uuu......uuu.8.p......#",
				@"#.R.oo.......................R.#",
				@"#l...ooaa.f0...h.....||aa..lll.#",
				@"##+####..................#####+#",
				@"#D.Cb..X,,[YYYYYYYYYY],,XpsSz..#",
				@"#K.Cb.HU*??,,,,,,,,,,,,*UI....T#",
				@"#J.C...U+,,,&,,B_,,$,,,+U.123..#",
				@"#K.Cb.I<Qw,,,w,,,,w,,,wQ<.....p#",
				@"#/.Cb..x------,|,,------xH.sSzp#",
				@"#K.C..Hxxxxxx-,,,,-xxxxxxb....T#",
				@"#K.Cb..::::::x,,,,x::::::I.123p#",
				@"#J.Cb.I::::::x----x::::::..pmcp#",
				@"#D.C..b::::::::::::::::::H.....#",
				@"#/CC.bH::::::::::::::::::b.sSzp#",
				@"#......::::::::::::::::::I....T#",
				@"#sSz@..:::::::8::8:::::::..123p#",
				@"#pt)..I:::::::vttR:::::::p...pv#",
				@"##########++########++##########",
				@"#ZZZZ..N#p..sSz..sSz..p#oooooo.#",
				@"#......N#c............m#.......#",
				@"#8...5..+....V....V....#oooooo.#",
				@"#########m...V....V...c#.......#",
				@"#EA.....+....VCCCCV...v#CCCCC.p#",
				@"#E..n^nl#pt....^^......+......p#",
				@"##==####==#++#=##=#++#==####==##"),
			list(
				@"################################",
				@"#sSSz.KDj#qqq.kkk.qqq#aaaa.aaaa#",
				@"#.TT....8#^^^.....^^^#.........#",
				@"#......WW#...........+..yy.nq..#",
				@"#p1223...#.TTTT..sSz.#..^^.^^..#",
				@"#.....(@.+.^..^..(t).#.........#",
				@"#poo.....#kk........p#kk...d.v.#",
				@"######+########+##########+#####",
				@"#......p..(TT)...sSSz.8.p......#",
				@"#pr...........uu.............rp#",
				@"#t)......!...._L....!........(t#",
				@"#tpsSz.                  p.j..k#",
				@"#pR....                  H...Rp#",
				@"#ttt..H                  .....t#",
				@"#123..b                  b.WW.u#",
				@"#......                  H....t#",
				@"#sSSz.H                  b.....#",
				@"#T....b                  ..sSSz#",
				@"#1223..                  .....T#",
				@"#.....H                  H.1223#",
				@"#KJKD.b                  ......#",
				@"#...C.H                  H.tut.#",
				@"#.CCC..%%%%%%%%%%%%%%%%%%..ttt.#",
				@"#......       .O_.       ......#",
				@"#123.tp       .^.r       p..mcm#",
				@"####+####==============####+####",
				@"#tp.....sSSz..sSSz..sSSz.....pt#",
				@"#K.......tt....tt....tt....mcm.#",
				@"#D.CC..1223..1223..1223..p...).#",
				@"#K..Cb....................eee..#",
				@"#K..Cb.WW..H..WW..H..WW.u......#",
				@"#CCCC..b...b.122223....(@).p.kk#",
				@"##==####====##====##====####==##"),
			list(
				@"################################",
				@"#XU?..?UX#kkkkk.kkkkk#kkk.dd.yy#",
				@"#....&...#...........#.........#",
				@"#P.....v.#kk..ff0.kk.+..yyy...p#",
				@"#....|...#kk..ff9..UU#..^^^....#",
				@"#.13..t..+...........#.......R.#",
				@"#..^^^..p#p..???....p#kk...ll..#",
				@"######+########+##########+#####",
				@"#p.....p..sSSz.....(t)..p....p.#",
				@"#..............................#",
				@"#p..%%%%%%%%%%%%%%%%%%%%%%%%..p#",
				@"#..!                        !..#",
				@"#..r                        r..#",
				@"#..H                        H..#",
				@"#t.b                        b.t#",
				@"#^..                        ..^#",
				@"#...                        ...#",
				@"#j.!                        !.e#",
				@"#..b                        b..#",
				@"#t.H                        H.t#",
				@"#^.b                        b.^#",
				@"#p.H                        H.p#",
				@"#k.!                        !.m#",
				@"#u.b                        b.u#",
				@"#t.H                        H.t#",
				@"##+##======================##+##",
				@"#...sSSz...e...ee..ee...sSSz...#",
				@"#K....tt.p...(t)....p....tt..p.#",
				@"#D.CC...WW..e...WW..@...1223..u#",
				@"#J..Cb........................t#",
				@"#K..Cb...(t)..(t)..(t)...H..H..#",
				@"#CCC......^....^....^...b....R.#",
				@"##==####====##====##====####==##"),
			list(
				@"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
				@"~gg..GG..gg...YY...GG..gg...GG.~",
				@"~..............................~",
				@"~gg..GG..gg...yy...GG..gg...GG.~",
				@"~..............................~",
				@"~..FF..v.........FF..........r.~",
				@"~..............................~",
				@"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"                                ",
				@"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
				@"~p.sSSz.p..sSSz..p..sSSz..p.pp.~",
				@"~...TT......TT.......TT........~",
				@"~KD..C.........................~",
				@"~J...Cb..H..H..p..H..H..p......~",
				@"~K...Cb..b..b.....b..b.......p.~",
				@"~CCC.......1223..p..1223..p..r.~",
				@"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"))
	return rows

/// What stands on a tile, by its character: list(kind, way it faces). Without a way it turns its back to the wall next to it.
/proc/hotel_hall_legend()
	var/static/list/legend = null
	if (!legend)
		legend = list(
			// the stage and its gear
			"X" = list("speaker_tower", SOUTH), "<" = list("line_array", SOUTH), "U" = list("subwoofer", SOUTH), "w" = list("wedge", NORTH), "B" = list("decks", SOUTH),
			"$" = list("stage_keyboard", SOUTH), "&" = list("drum_kit", SOUTH), "|" = list("mic_stand", SOUTH), "?" = list("guitar_amp", SOUTH), "a" = list("amp_rack"),
			"f" = list("flight_case", SOUTH), "0" = list("flight_case_cables", SOUTH), "9" = list("flight_case_lamps", SOUTH), "h" = list("hazer", SOUTH), "Q" = list("confetti", SOUTH),
			"I" = list("truss_leg", SOUTH), "x" = list("crowd_barrier", SOUTH), "*" = list("light_stand", SOUTH), "!" = list("follow_spot", SOUTH),
			"O" = list("sound_desk", SOUTH), "L" = list("light_desk", NORTH),
			// bars
			"K" = list("bottle_shelf"), "J" = list("wine_shelf"), "D" = list("minibar"), "C" = list("bar_counter", EAST), "b" = list("bar_stool"), "H" = list("high_table", SOUTH), "/" = list("keg", SOUTH),
			// lounges
			"s" = list("sofa_left", SOUTH), "S" = list("sofa", SOUTH), "z" = list("sofa_right", SOUTH), "1" = list("sofa_right", NORTH), "2" = list("sofa", NORTH), "3" = list("sofa_left", NORTH),
			"T" = list("wine_table", SOUTH), "t" = list("glass_table", SOUTH), "@" = list("card_table", SOUTH), "^" = list("dining_chair", NORTH), "u" = list("dining_chair", SOUTH), "(" = list("dining_chair", EAST), ")" = list("dining_chair", WEST),
			"p" = list("palm", SOUTH), "V" = list("rope_post", SOUTH), "j" = list("jukebox"), "e" = list("arcade"), "m" = list("drinks_machine"), "c" = list("snack_machine"),
			// back rooms
			"o" = list("clothes_rack"), "l" = list("locker"), "k" = list("stock_shelf"), "n" = list("dressing_table"), "q" = list("desk_computer"), "E" = list("med_bed", SOUTH), "A" = list("first_aid"),
			"Z" = list("toilet"), "N" = list("sink", WEST), "P" = list("piano", NORTH), "y" = list("workbench"), "d" = list("tool_rack"), "v" = list("waste_bin", SOUTH), "5" = list("linen_bin"),
			"7" = list("fridge"), "4" = list("coffee_machine"), "8" = list("water_cooler"),
			// the roof
			"g" = list("air_handler", SOUTH), "G" = list("water_tank", SOUTH), "Y" = list("roof_dish", SOUTH), "F" = list("bench", SOUTH))
	return legend

/// Furniture that only the hall has. It isn't in the catalogue for people's own rooms. As hotel_kinds(), and then how many
/// tiles wide it is: the second lies on its left, so to the east of it when it faces south.
/proc/hotel_hall_kinds()
	var/static/list/kinds = null
	if (!kinds)
		kinds = list(
			"speaker_tower" = list("Speaker tower", null),
			"line_array" = list("Line array", null),
			"subwoofer" = list("Subwoofer", null),
			"wedge" = list("Stage monitor", null),
			"decks" = list("DJ decks", "decks", 1, 2),
			"stage_keyboard" = list("Stage keyboard", "keys"),
			"drum_kit" = list("Drum kit", "drums"),
			"mic_stand" = list("Microphone", "mic"),
			"guitar_amp" = list("Guitar amplifier", null),
			"amp_rack" = list("Amplifier rack", null),
			"flight_case" = list("Flight case", null),
			"flight_case_cables" = list("Case of cables", null),
			"flight_case_lamps" = list("Case of lamps", null),
			"hazer" = list("Haze machine", null),
			"confetti" = list("Confetti blower", null),
			"truss_leg" = list("Truss leg", null),
			"crowd_barrier" = list("Barrier", null),
			"light_stand" = list("Light stand", null),
			"follow_spot" = list("Follow spot", null),
			"sound_desk" = list("Sound desk", "radio", 1, 2),
			"light_desk" = list("Light desk", "lights", 1, 2),
			"bottle_shelf" = list("Bottle shelf", null),
			"wine_shelf" = list("Wine shelf", null),
			"high_table" = list("High table", null),
			"keg" = list("Keg", null),
			"wine_table" = list("Glass table", null),
			"glass_table" = list("Glass table", null),
			"card_table" = list("Card table", "game"),
			"pool_table" = list("Pool table", null, 1, 2),
			"rope_post" = list("Rope post", null),
			"arcade" = list("Arcade cabinet", "arcade"),
			"drinks_machine" = list("Drinks machine", "drink"),
			"snack_machine" = list("Snack machine", "snack"),
			"clothes_rack" = list("Clothes rack", "wardrobe"),
			"locker" = list("Locker", null),
			"stock_shelf" = list("Stock shelf", null),
			"dressing_table" = list("Dressing table", null),
			"desk_computer" = list("Computer", null),
			"med_bed" = list("First aid bed", "bed", 2),
			"first_aid" = list("First aid box", null),
			"toilet" = list("Toilet", "seat"),
			"sink" = list("Sink", "wash"),
			"workbench" = list("Workbench", null),
			"tool_rack" = list("Tool rack", null),
			"waste_bin" = list("Waste bin", null),
			"linen_bin" = list("Linen bin", null),
			"fridge" = list("Fridge", "drink"),
			"coffee_machine" = list("Coffee machine", "drink"),
			"air_handler" = list("Air handler", null),
			"water_tank" = list("Water tank", null),
			"roof_dish" = list("Satellite dish", null),
			"bench" = list("Bench", "seat"))
	return kinds

/// The facts of a kind of furniture, the hall's own included, or null when there is no such kind.
/proc/hotel_kind(kind)
	return hotel_kinds()[kind] || hotel_hall_kinds()[kind]

/// Returns the character of the hall at a tile of the room.
/proc/hotel_hall_at(x, y, z)
	var/list/rows = hotel_hall_rows()
	if (z < 0 || z >= rows.len || y < 0 || y >= length(rows[z + 1]))
		return "#"
	var/list/storey = rows[z + 1]
	return copytext(storey[storey.len - y], x + 1, x + 2) || "#"

/// Returns the way something of the hall faces that has no way of its own.
/proc/hotel_hall_way(ch, x, y, z)
	if (ch == "b") // a stool is turned to the bar or the table it stands at
		for (var/what in list("CH", "TtF", "W"))
			for (var/way in list(NORTH, SOUTH, EAST, WEST))
				if (findtextEx(what, hotel_hall_at(x + hotel_dx(way), y + hotel_dy(way), z)))
					return way
		return SOUTH
	if (ch == "k" && z == 2 && y == 29 || ch == "o" && z == 0 && y == 23)
		return NORTH // back to back with those behind them
	for (var/way in list(NORTH, SOUTH, WEST, EAST))
		if (findtextEx("#=~", hotel_hall_at(x + hotel_dx(way), y + hotel_dy(way), z)))
			return turn(way, 180)
	return SOUTH

/// Returns the finish of the hall's floor at a tile: a letter of the plan's "paint".
/proc/hotel_hall_floor(ch, x, y, z)
	var/row = y + HALL_LOW // of the film's map
	if (ch == "%")
		return "w"
	switch (z)
		if (0)
			if (ch == "-")
				return "l"
			if (findtextEx("\[Y]", ch))
				return "v"
			if (row >= 23 && row <= 26 && x >= 8 && x <= 23 || row >= 20 && row <= 22 && x >= 14 && x <= 17)
				return "s"
			if (row > 31)
				return x < 9 && row >= 33 && row <= 36 ? "a" : (x > 21 ? "c" : "b")
			if (row < 13)
				return x >= 9 && x <= 22 ? "p" : "b"
			return row >= 27 || x >= 7 && x <= 24 || x <= 3 ? "d" : (x >= 27 ? "r" : "b")
		if (1)
			if (row > 31)
				return x < 9 ? "t" : (x > 21 ? "c" : "b")
			if (row < 13)
				return x >= 6 && x <= 24 && row >= 10 ? "t" : "b"
			return row >= 28 || x >= 7 && x <= 24 ? "d" : (x <= 4 ? "p" : (x >= 27 ? "a" : "b"))
		if (2)
			if (row > 31)
				return x < 9 ? "r" : "c"
			if (row < 13)
				return x > 6 && row >= 9 ? "k" : "b"
			return row >= 28 ? "d" : "b"
	return row < 14 ? "b" : "c"

/// Returns the plan of the Rave Hall, as those of hotel_plans(). A room of several storeys has these besides:
/// storeys, how many; flights, each list(x, y, storey, way it climbs) from the tile before it to the one behind it a storey up;
/// solid, by tile, "wall" for what nobody reaches past and "gap" for what nobody walks on;
/// look, rows of characters for the page; paint, the colours of its floors; rig, what hangs over the hall; station, what its
/// sound desk plays. A thing there has its storey as a fifth value.
/proc/hotel_hall_plan()
	var/static/list/plan = null
	if (plan)
		return plan
	var/const/width = 30
	var/const/depth = 31
	var/list/flights = list(list(17, 8, 0, WEST), list(2, 23, 0, EAST), list(29, 23, 0, WEST), list(2, 20, 1, WEST), list(29, 20, 1, EAST), list(29, 1, 2, EAST), list(29, 27, 2, EAST))
	var/list/rows = hotel_hall_rows()
	var/list/legend = hotel_hall_legend()
	var/list/things = list()
	var/list/look = list()
	var/list/solid = new /list(width * depth * rows.len)
	for (var/z = 0 to rows.len - 1)
		var/list/storey = list()
		for (var/y = depth + 1, y >= 0, y--)
			var/row = ""
			for (var/x = 0 to width + 1)
				var/ch = hotel_hall_at(x, y, z)
				var/inside = x >= 1 && x <= width && y >= 1 && y <= depth
				var/cell = x + (y - 1) * width + z * width * depth
				if (findtextEx("#=~ ", ch) || !inside || (ch == "+" && !(z == 0 && y == 18)))
					row += ch
					if (inside && ch != "+")
						solid[cell] = findtextEx("#=", ch) ? "wall" : "gap"
					continue
				row += hotel_hall_floor(ch, x, y, z)
				if (findtextEx("Rr_-\[Y]", ch) && !(ch == "Y" && z))
					solid[cell] = "gap"
					continue
				if (ch == "+") // the lamps in the floor before the band
					continue
				if (ch == "W")
					if (hotel_hall_at(x - 1, y, z) == "W") // its other half
						solid[cell] = "gap"
						continue
					things += list(list("pool_table", x, y, SOUTH, z))
					continue
				if (ch == "E" && hotel_hall_at(x, y + 1, z) == "E")
					things += list(list("med_bed", x, y, SOUTH, z))
					continue
				var/list/what = legend[ch]
				if (!what || (ch == "E" && hotel_hall_at(x, y - 1, z) == "E"))
					continue
				var/kind = what[1]
				var/way = what.len > 1 ? what[2] : hotel_hall_way(ch, x, y, z)
				if (ch == "p" && (x + y) % 2)
					kind = "fern"
				if (ch == "C")
					if (z == 0 && y == 2)
						kind = "counter"
						way = x > 20 ? SOUTH : NORTH
					else if (y == 1 && x < 4 || z && z < 3 && x == 3 && y == 4)
						way = NORTH
					else if (z == 0 && x == 2 && y == 11 || z == 1 && x < 4 && y == 10)
						way = SOUTH
				if (ch == "P" && z == 2)
					way = SOUTH
				if (ch == "x")
					if (x == 7 && y == 16 || x == 13 && y < 15)
						way = EAST
					else if (x == 24 && y == 16 || x == 18 && y < 15)
						way = WEST
				things += list(list(kind, x, y, way, z))
			storey += row
		look += list(storey)
	for (var/list/F in flights) // where a flight ends upstairs is an opening in the floor
		solid[F[1] + (F[2] - 1) * width + F[3] * width * depth] = "gap"
		solid[F[1] + (F[2] - 1) * width + (F[3] + 1) * width * depth] = "gap"
	plan = list(
		"name" = "Rave Hall", "width" = width, "depth" = depth, "floor" = "boards", "wall" = "#3b234a", "arrange" = FALSE, "max_guests" = 40,
		"door" = list(list(11, 2), list(12, 2), list(19, 2), list(20, 2), list(11, 1), list(12, 1), list(19, 1), list(20, 1)),
		"rugs" = list(), "walls" = list(), "things" = things, "storeys" = rows.len, "flights" = flights, "solid" = solid, "look" = look, "station" = "club",
		"paint" = list(
			"a" = "#33436B", "b" = "#4A3A33", "c" = "#6A6A6E", "d" = "#3A3942", "k" = "#3E3E48", "l" = "#1E1E24", "p" = "#4E3A66", "r" = "#63343F", "s" = "#2F2F35",
			"t" = "#2F565C", "v" = "#1E1E24", "w" = "#34343C"),
		// The rig: "truss" from x to x or "truss_side" from y to y, "mover" lamps with the way they throw and their two colours,
		// "laser" lamps, the "ball" of mirrors and the "wash" lamps in the floor before the band. Each: list(what, x, y, storey, ...).
		"rig" = list(
			list("truss", 7, 11, 1, 24), list("truss", 7, 9, 1, 13), list("truss", 18, 9, 1, 24), list("truss", 4, 21, 2, 27), list("truss_side", 4, 11, 2, 20), list("truss_side", 27, 11, 2, 20),
			list("mover", 7, 11, 1, NORTH, "#7A5CFF", "#22A6C8"), list("mover", 9, 11, 1, NORTH, "#C64B9A", "#4A62E0"), list("mover", 11, 11, 1, NORTH, "#7A5CFF", "#22A6C8"), list("mover", 13, 11, 1, NORTH, "#C64B9A", "#4A62E0"),
			list("mover", 18, 11, 1, NORTH, "#7A5CFF", "#22A6C8"), list("mover", 20, 11, 1, NORTH, "#C64B9A", "#4A62E0"), list("mover", 22, 11, 1, NORTH, "#7A5CFF", "#22A6C8"), list("mover", 24, 11, 1, NORTH, "#C64B9A", "#4A62E0"),
			list("mover", 5, 21, 2, SOUTH, "#C64B9A", "#4A62E0"), list("mover", 7, 21, 2, SOUTH, "#7A5CFF", "#22A6C8"), list("mover", 10, 21, 2, SOUTH, "#C64B9A", "#4A62E0"), list("mover", 12, 21, 2, SOUTH, "#7A5CFF", "#22A6C8"),
			list("mover", 19, 21, 2, SOUTH, "#C64B9A", "#4A62E0"), list("mover", 21, 21, 2, SOUTH, "#7A5CFF", "#22A6C8"), list("mover", 24, 21, 2, SOUTH, "#C64B9A", "#4A62E0"), list("mover", 26, 21, 2, SOUTH, "#7A5CFF", "#22A6C8"),
			list("mover", 4, 12, 2, EAST, "#E0934A", "#C64B9A"), list("mover", 4, 15, 2, EAST, "#E0934A", "#C64B9A"), list("mover", 4, 17, 2, EAST, "#E0934A", "#C64B9A"), list("mover", 4, 19, 2, EAST, "#E0934A", "#C64B9A"),
			list("mover", 27, 12, 2, WEST, "#E0934A", "#C64B9A"), list("mover", 27, 15, 2, WEST, "#E0934A", "#C64B9A"), list("mover", 27, 17, 2, WEST, "#E0934A", "#C64B9A"), list("mover", 27, 19, 2, WEST, "#E0934A", "#C64B9A"),
			list("laser", 9, 21, 2, SOUTH), list("laser", 22, 21, 2, SOUTH), list("ball", 15.5, 21, 2),
			list("wash", 14, 14, 0, "#E0934A"), list("wash", 17, 14, 0, "#C64B9A"), list("wash", 13, 17, 0, "#7A5CFF"), list("wash", 18, 17, 0, "#E0934A")))
	return plan

#undef HALL_LOW
