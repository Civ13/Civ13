// ============================================================
// The ship designer (docs/ship-draught.md): drawing a ship's draught
// ------------------------------------------------------------
// Hold a ship's draught and a pen or pencil and choose "Draw on the sheet":
// a browser window shows the sheet as a grid, bow to the top, in the game's
// brown and gold. Floors, decks above and fittings are picked from a palette
// of pictures and painted on it; a box tool and a mirror for port and
// starboard save work. Every change is sent to the server, which reads it as
// a design code and answers with the draught's own figures: tiles against
// the caps, size class, cost, speed and what still stops her being built.
// The figures are always the server's, so the window never disagrees with
// the sheet or the ship.
//
// Save keeps the drawing on the sheet, finished or not. The server checks the
// code like a pasted one, so nothing drawn here goes past the draught's rules.
// ============================================================

#define SHIP_DESIGNER_WINDOW "ship_designer"
#define SHIP_DESIGNER_PART 900 // characters per upload part
#define SHIP_DESIGNER_PREVIEW_GAP 3 // deciseconds between summaries per drawer

// mob -> sheet being drawn. A proc with a static list, not a global: the
// world's global init proc has no room for more.
/// Returns the static list of open ship designer sessions.
/proc/ship_designers()
	var/static/list/open
	if (!open)
		open = list()
	return open

// The window's pictures: every floor and fitting as its own sprite in the
// game, cut from the DMIs by scripts/build_ship_designer_icons.py (rerun it
// when ship_draught_floors() or ship_draught_pieces() change). A turning piece
// has one picture per facing. The window falls back to the letter of a piece
// whose picture is missing.
var/global/list/ship_designer_sprites = ship_designer_sprites_table()
/// Returns the table mapping ship designer sprite file names to icon files.
/proc/ship_designer_sprites_table()
	return list(
	"shipd_floor_w.png" = 'icons/ship_designer/floor_w.png',
	"shipd_floor_s.png" = 'icons/ship_designer/floor_s.png',
	"shipd_piece_O.png" = 'icons/ship_designer/piece_O.png',
	"shipd_piece_T.png" = 'icons/ship_designer/piece_T.png',
	"shipd_piece_M.png" = 'icons/ship_designer/piece_M.png',
	"shipd_piece_R_1.png" = 'icons/ship_designer/piece_R_1.png',
	"shipd_piece_R_2.png" = 'icons/ship_designer/piece_R_2.png',
	"shipd_piece_R_4.png" = 'icons/ship_designer/piece_R_4.png',
	"shipd_piece_R_8.png" = 'icons/ship_designer/piece_R_8.png',
	"shipd_piece_K.png" = 'icons/ship_designer/piece_K.png',
	"shipd_piece_A.png" = 'icons/ship_designer/piece_A.png',
	"shipd_piece_P.png" = 'icons/ship_designer/piece_P.png',
	"shipd_piece_W.png" = 'icons/ship_designer/piece_W.png',
	"shipd_piece_D_1.png" = 'icons/ship_designer/piece_D_1.png',
	"shipd_piece_D_2.png" = 'icons/ship_designer/piece_D_2.png',
	"shipd_piece_D_4.png" = 'icons/ship_designer/piece_D_4.png',
	"shipd_piece_D_8.png" = 'icons/ship_designer/piece_D_8.png',
	"shipd_piece_G.png" = 'icons/ship_designer/piece_G.png',
	"shipd_piece_C.png" = 'icons/ship_designer/piece_C.png',
	"shipd_piece_B.png" = 'icons/ship_designer/piece_B.png',
	"shipd_piece_N.png" = 'icons/ship_designer/piece_N.png',
	"shipd_piece_Q.png" = 'icons/ship_designer/piece_Q.png',
	"shipd_piece_U.png" = 'icons/ship_designer/piece_U.png',
	"shipd_piece_E.png" = 'icons/ship_designer/piece_E.png',
	"shipd_piece_EG.png" = 'icons/ship_designer/piece_EG.png',
	"shipd_piece_ET.png" = 'icons/ship_designer/piece_ET.png',
	"shipd_piece_EA.png" = 'icons/ship_designer/piece_EA.png',
	"shipd_piece_EF.png" = 'icons/ship_designer/piece_EF.png',
	"shipd_piece_ED.png" = 'icons/ship_designer/piece_ED.png',
	"shipd_piece_EB.png" = 'icons/ship_designer/piece_EB.png',
	"shipd_piece_EH.png" = 'icons/ship_designer/piece_EH.png',
	"shipd_piece_EO.png" = 'icons/ship_designer/piece_EO.png',
	"shipd_piece_EU.png" = 'icons/ship_designer/piece_EU.png',
	"shipd_piece_EN.png" = 'icons/ship_designer/piece_EN.png',
	"shipd_piece_H_1.png" = 'icons/ship_designer/piece_H_1.png',
	"shipd_piece_H_2.png" = 'icons/ship_designer/piece_H_2.png',
	"shipd_piece_H_4.png" = 'icons/ship_designer/piece_H_4.png',
	"shipd_piece_H_8.png" = 'icons/ship_designer/piece_H_8.png',
	"shipd_piece_Z_1.png" = 'icons/ship_designer/piece_Z_1.png',
	"shipd_piece_Z_2.png" = 'icons/ship_designer/piece_Z_2.png',
	"shipd_piece_Z_4.png" = 'icons/ship_designer/piece_Z_4.png',
	"shipd_piece_Z_8.png" = 'icons/ship_designer/piece_Z_8.png',
	"shipd_piece_L_1.png" = 'icons/ship_designer/piece_L_1.png',
	"shipd_piece_L_2.png" = 'icons/ship_designer/piece_L_2.png',
	"shipd_piece_L_4.png" = 'icons/ship_designer/piece_L_4.png',
	"shipd_piece_L_8.png" = 'icons/ship_designer/piece_L_8.png',
	"shipd_piece_V.png" = 'icons/ship_designer/piece_V.png',
	"shipd_piece_I_1.png" = 'icons/ship_designer/piece_I_1.png',
	"shipd_piece_I_2.png" = 'icons/ship_designer/piece_I_2.png',
	"shipd_piece_I_4.png" = 'icons/ship_designer/piece_I_4.png',
	"shipd_piece_I_8.png" = 'icons/ship_designer/piece_I_8.png',
	"shipd_piece_WB.png" = 'icons/ship_designer/piece_WB.png',
	"shipd_piece_WT_1.png" = 'icons/ship_designer/piece_WT_1.png',
	"shipd_piece_WT_2.png" = 'icons/ship_designer/piece_WT_2.png',
	"shipd_piece_WT_4.png" = 'icons/ship_designer/piece_WT_4.png',
	"shipd_piece_WT_8.png" = 'icons/ship_designer/piece_WT_8.png',
	"shipd_piece_J.png" = 'icons/ship_designer/piece_J.png',
	"shipd_piece_F_1.png" = 'icons/ship_designer/piece_F_1.png',
	"shipd_piece_F_2.png" = 'icons/ship_designer/piece_F_2.png',
	"shipd_piece_F_4.png" = 'icons/ship_designer/piece_F_4.png',
	"shipd_piece_F_8.png" = 'icons/ship_designer/piece_F_8.png',
	"shipd_piece_Y_1.png" = 'icons/ship_designer/piece_Y_1.png',
	"shipd_piece_Y_2.png" = 'icons/ship_designer/piece_Y_2.png',
	"shipd_piece_Y_4.png" = 'icons/ship_designer/piece_Y_4.png',
	"shipd_piece_Y_8.png" = 'icons/ship_designer/piece_Y_8.png',
	"shipd_piece_GP_1.png" = 'icons/ship_designer/piece_GP_1.png',
	"shipd_piece_GP_2.png" = 'icons/ship_designer/piece_GP_2.png',
	"shipd_piece_GP_4.png" = 'icons/ship_designer/piece_GP_4.png',
	"shipd_piece_GP_8.png" = 'icons/ship_designer/piece_GP_8.png',
	"shipd_piece_GS_1.png" = 'icons/ship_designer/piece_GS_1.png',
	"shipd_piece_GS_2.png" = 'icons/ship_designer/piece_GS_2.png',
	"shipd_piece_GS_4.png" = 'icons/ship_designer/piece_GS_4.png',
	"shipd_piece_GS_8.png" = 'icons/ship_designer/piece_GS_8.png',
	"shipd_piece_CH.png" = 'icons/ship_designer/piece_CH.png',
	"shipd_piece_LD_1.png" = 'icons/ship_designer/piece_LD_1.png',
	"shipd_piece_LD_2.png" = 'icons/ship_designer/piece_LD_2.png',
	"shipd_piece_LD_4.png" = 'icons/ship_designer/piece_LD_4.png',
	"shipd_piece_LD_8.png" = 'icons/ship_designer/piece_LD_8.png',
	"shipd_piece_BT.png" = 'icons/ship_designer/piece_BT.png',
	"shipd_piece_DV_1.png" = 'icons/ship_designer/piece_DV_1.png',
	"shipd_piece_DV_2.png" = 'icons/ship_designer/piece_DV_2.png',
	"shipd_piece_DV_4.png" = 'icons/ship_designer/piece_DV_4.png',
	"shipd_piece_DV_8.png" = 'icons/ship_designer/piece_DV_8.png',
	"shipd_piece_SN_1.png" = 'icons/ship_designer/piece_SN_1.png',
	"shipd_piece_SN_2.png" = 'icons/ship_designer/piece_SN_2.png',
	"shipd_piece_SN_4.png" = 'icons/ship_designer/piece_SN_4.png',
	"shipd_piece_SN_8.png" = 'icons/ship_designer/piece_SN_8.png',
	"shipd_piece_RD_1.png" = 'icons/ship_designer/piece_RD_1.png',
	"shipd_piece_RD_2.png" = 'icons/ship_designer/piece_RD_2.png',
	"shipd_piece_RD_4.png" = 'icons/ship_designer/piece_RD_4.png',
	"shipd_piece_RD_8.png" = 'icons/ship_designer/piece_RD_8.png',
	"shipd_piece_HG_1.png" = 'icons/ship_designer/piece_HG_1.png',
	"shipd_piece_HG_2.png" = 'icons/ship_designer/piece_HG_2.png',
	"shipd_piece_HG_4.png" = 'icons/ship_designer/piece_HG_4.png',
	"shipd_piece_HG_8.png" = 'icons/ship_designer/piece_HG_8.png',
	"shipd_piece_GU_1.png" = 'icons/ship_designer/piece_GU_1.png',
	"shipd_piece_GU_2.png" = 'icons/ship_designer/piece_GU_2.png',
	"shipd_piece_GU_4.png" = 'icons/ship_designer/piece_GU_4.png',
	"shipd_piece_GU_8.png" = 'icons/ship_designer/piece_GU_8.png',
	"shipd_piece_SB.png" = 'icons/ship_designer/piece_SB.png',
	"shipd_piece_MP.png" = 'icons/ship_designer/piece_MP.png',
	"shipd_piece_CR_1.png" = 'icons/ship_designer/piece_CR_1.png',
	"shipd_piece_CR_2.png" = 'icons/ship_designer/piece_CR_2.png',
	"shipd_piece_CR_4.png" = 'icons/ship_designer/piece_CR_4.png',
	"shipd_piece_CR_8.png" = 'icons/ship_designer/piece_CR_8.png',
	"shipd_piece_FY.png" = 'icons/ship_designer/piece_FY.png',
	"shipd_piece_FM.png" = 'icons/ship_designer/piece_FM.png',
	"shipd_piece_FT.png" = 'icons/ship_designer/piece_FT.png',
	"shipd_piece_FX.png" = 'icons/ship_designer/piece_FX.png',
	"shipd_piece_CP.png" = 'icons/ship_designer/piece_CP.png',
	"shipd_piece_SX.png" = 'icons/ship_designer/piece_SX.png',
	"shipd_piece_SL_1.png" = 'icons/ship_designer/piece_SL_1.png',
	"shipd_piece_SL_2.png" = 'icons/ship_designer/piece_SL_2.png',
	"shipd_piece_SL_4.png" = 'icons/ship_designer/piece_SL_4.png',
	"shipd_piece_SL_8.png" = 'icons/ship_designer/piece_SL_8.png',
	"shipd_piece_GT_1.png" = 'icons/ship_designer/piece_GT_1.png',
	"shipd_piece_GT_2.png" = 'icons/ship_designer/piece_GT_2.png',
	"shipd_piece_GT_4.png" = 'icons/ship_designer/piece_GT_4.png',
	"shipd_piece_GT_8.png" = 'icons/ship_designer/piece_GT_8.png',
	"shipd_piece_SR.png" = 'icons/ship_designer/piece_SR.png',
	"shipd_piece_AP.png" = 'icons/ship_designer/piece_AP.png',
	"shipd_piece_DC_1.png" = 'icons/ship_designer/piece_DC_1.png',
	"shipd_piece_DC_2.png" = 'icons/ship_designer/piece_DC_2.png',
	"shipd_piece_DC_4.png" = 'icons/ship_designer/piece_DC_4.png',
	"shipd_piece_DC_8.png" = 'icons/ship_designer/piece_DC_8.png',
	"shipd_piece_HY.png" = 'icons/ship_designer/piece_HY.png',
	"shipd_piece_SO.png" = 'icons/ship_designer/piece_SO.png',
	"shipd_piece_SM.png" = 'icons/ship_designer/piece_SM.png',
	"shipd_piece_DG.png" = 'icons/ship_designer/piece_DG.png',
	"shipd_piece_X.png" = 'icons/ship_designer/piece_X.png',
	"shipd_piece_S.png" = 'icons/ship_designer/piece_S.png',
	"shipd_piece_MD.png" = 'icons/ship_designer/piece_MD.png',
	"shipd_piece_HD.png" = 'icons/ship_designer/piece_HD.png',
	"shipd_piece_MT.png" = 'icons/ship_designer/piece_MT.png',
	"shipd_piece_AZ.png" = 'icons/ship_designer/piece_AZ.png',
	"shipd_piece_WJ.png" = 'icons/ship_designer/piece_WJ.png',
	"shipd_piece_BH_1.png" = 'icons/ship_designer/piece_BH_1.png',
	"shipd_piece_BH_2.png" = 'icons/ship_designer/piece_BH_2.png',
	"shipd_piece_BH_4.png" = 'icons/ship_designer/piece_BH_4.png',
	"shipd_piece_BH_8.png" = 'icons/ship_designer/piece_BH_8.png',
	"shipd_piece_TW_1.png" = 'icons/ship_designer/piece_TW_1.png',
	"shipd_piece_TW_2.png" = 'icons/ship_designer/piece_TW_2.png',
	"shipd_piece_TW_4.png" = 'icons/ship_designer/piece_TW_4.png',
	"shipd_piece_TW_8.png" = 'icons/ship_designer/piece_TW_8.png',
	"shipd_piece_DS.png" = 'icons/ship_designer/piece_DS.png',
)

// The names the window asks for: one picture for a floor or a fixed piece,
// one per facing for a piece that turns.
/// Returns the list of sprite file names the ship designer needs.
/proc/ship_designer_sprite_names()
	. = list()
	for (var/key in ship_draught_floors())
		. += "shipd_floor_[key].png"
	for (var/key in ship_draught_pieces())
		var/list/P = ship_draught_pieces()[key]
		if (P["turns"])
			for (var/d in cardinal)
				. += "shipd_piece_[key]_[d].png"
		else
			. += "shipd_piece_[key].png"

/obj/item/ship_draught
	var/tmp/list/upload_parts = null
	var/tmp/upload_count = 0
	var/tmp/upload_mode = null
	var/tmp/upload_name = null
	var/tmp/last_preview = null

// The pen or pencil (or pigment) H holds in either hand, or null.
/// Returns a pen or pigment held by H, or null.
/proc/ship_designer_pen(mob/living/human/H)
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
		if (istype(I, /obj/item/weapon/pen) || istype(I, /obj/item/pigment))
			return I
	return null

/// Returns TRUE when H may draw on ship sheet S.
/proc/ship_designer_can_draw(mob/living/human/H, obj/item/ship_draught/S)
	return istype(H) && S && !QDELETED(S) && H.client && !H.incapacitated() && (S.sketch_for(H) || ((S in H.get_contents()) && ship_designer_pen(H)))

// Ready-made draughts to start from. Each one can be built as drawn (the
// probe checks).
/// Returns the list of example ship draughts.
/proc/ship_draught_examples()
	. = list()
	// A rowing galley: 27 planks, seven benches a side, steered from the stern,
	// with a pump for her bilge.
	var/datum/ship_draught/galley = new
	galley.name = "rowing galley"
	for (var/x = 0, x < 3, x++)
		for (var/y = 0, y < 9, y++)
			galley.set_floor(x, y, "w")
	for (var/y = 1, y <= 7, y++)
		galley.set_piece(0, y, "R", EAST)
		galley.set_piece(2, y, "R", WEST)
	galley.set_piece(1, 0, "O")
	galley.set_piece(1, 8, "K")
	galley.set_piece(1, 7, "P")
	. += galley
	// A sloop: forty planks, two masts, a hold of crates and a pump.
	var/datum/ship_draught/sloop = new
	sloop.name = "sloop"
	for (var/x = 0, x < 4, x++)
		for (var/y = 0, y < 10, y++)
			sloop.set_floor(x, y, "w")
	sloop.set_piece(1, 0, "T")
	sloop.set_piece(1, 3, "M")
	sloop.set_piece(2, 7, "M")
	sloop.set_piece(0, 2, "C")
	sloop.set_piece(3, 2, "C")
	sloop.set_piece(2, 1, "P")
	sloop.set_piece(1, 9, "K")
	. += sloop
	// A steel cutter: a plated hull with a small cabin aft, one mast, oars and
	// a pump.
	var/datum/ship_draught/cutter = new
	cutter.name = "steel cutter"
	for (var/x = 0, x < 5, x++)
		for (var/y = 0, y < 9, y++)
			cutter.set_floor(x, y, "s")
	cutter.set_piece(2, 0, "T")
	for (var/x = 0, x < 5, x++)
		if (x != 2)
			cutter.set_piece(x, 2, "W")
	cutter.set_piece(2, 2, "D")
	cutter.set_piece(0, 0, "B")
	cutter.set_piece(4, 0, "C")
	cutter.set_piece(2, 5, "M")
	for (var/y = 4, y <= 7, y++)
		cutter.set_piece(0, y, "R", EAST)
		cutter.set_piece(4, y, "R", WEST)
	cutter.set_piece(2, 8, "A")
	cutter.set_piece(2, 7, "P")
	for (var/x = 0, x < 5, x++)
		for (var/y = 0, y < 2, y++)
			cutter.set_upper(x, y, TRUE)
	cutter.set_piece(1, 1, "X")
	cutter.set_piece(3, 1, "S")
	. += cutter
	// A merchantman on three levels: a hold of crates amidships under her
	// masts, and a cabin deck above her stern, each with its ladder.
	var/datum/ship_draught/merchant = new
	merchant.name = "merchantman"
	for (var/x = 0, x < 5, x++)
		for (var/y = 0, y < 12, y++)
			merchant.set_floor(x, y, "w")
	merchant.set_piece(2, 0, "T")
	merchant.set_piece(2, 4, "M")
	merchant.set_piece(2, 8, "M")
	merchant.set_piece(2, 11, "A")
	merchant.set_piece(1, 2, "X")
	merchant.set_piece(3, 1, "S")
	for (var/x = 0, x < 5, x++)
		for (var/y = 0, y < 3, y++)
			merchant.set_deck(1, x, y, TRUE)
	merchant.set_deck_piece(1, 0, 0, "B")
	merchant.set_deck_piece(1, 4, 0, "B")
	merchant.set_deck_piece(1, 4, 2, "C")
	for (var/x = 1, x < 4, x++)
		for (var/y = 4, y < 10, y++)
			merchant.set_deck(-1, x, y, TRUE)
	merchant.set_deck_piece(-1, 1, 6, "X")
	for (var/y = 4, y < 9, y++)
		merchant.set_deck_piece(-1, 3, y, "C")
	merchant.set_deck_piece(-1, 2, 9, "P")
	. += merchant

// A draught for the window, centred on the sheet's middle column, which the
// mirror reflects about: list(cells, decks) where
//   cells: list(list(x, y, floor, piece, dir, upper), ...) for her main deck
//   decks: list(list(level, x, y, piece, dir), ...) for every other deck.
/// Returns the cells and decks laid out for draught D.
/proc/ship_designer_layout(datum/ship_draught/D)
	var/list/cells = list()
	var/list/decks = list()
	. = list(cells, decks)
	var/list/B = D ? D.extent() : null
	if (!B)
		return
	// Her middle column on the mirror line (the middle of the sheet).
	var/ox = round(SHIP_DRAUGHT_SIDE / 2) - (B[1] + round((B[3] - B[1]) / 2))
	var/oy = round((SHIP_DRAUGHT_SIDE - (B[4] - B[2] + 1)) / 2) - B[2]
	for (var/key in D.cells)
		var/list/C = D.cells[key]
		var/list/xy = splittext(key, ",")
		cells += list(list(text2num(xy[1]) + ox, text2num(xy[2]) + oy, C[1], C[2] ? C[2] : "", C[3], C[4] ? 1 : 0))
	for (var/level in D.decks)
		var/list/L = D.decks[level]
		for (var/key in L)
			var/list/T = L[key]
			var/list/xy = splittext(key, ",")
			decks += list(list(text2num(level), text2num(xy[1]) + ox, text2num(xy[2]) + oy, T[1] ? T[1] : "", T[2]))

/// Opens the ship designer window for H on this sheet.
/obj/item/ship_draught/proc/open_designer(mob/living/human/H)
	if (!ship_designer_can_draw(H, src))
		to_chat(H, SPAN_WARNING("Hold the sheet and a pen or pencil to draw on it."))
		return
	var/datum/ship_draught/D = draught()
	if (open_design_planner_tgui(H, "SHIP", D))
		if (D)
			qdel(D)
		return
	var/list/open = ship_designers()
	var/obj/item/ship_draught/previous = open[H]
	if (previous && previous != src)
		previous.upload_parts = null
	open[H] = src
	for (var/sprite in ship_designer_sprites)
		H << browse_rsc(ship_designer_sprites[sprite], sprite)
	show_browse(H, ship_designer_html(src, D), "window=[SHIP_DESIGNER_WINDOW];size=1180x780")
	onclose(H, SHIP_DESIGNER_WINDOW, src)
	var/datum/ship_draught/shown = ship_designer_shown(D)
	ship_designer_stats(H, shown)
	qdel(shown)
	if (D)
		qdel(D)

// The figures are for the drawing as the window holds it (centred on the
// sheet), so the cells a check lights up are the window's own.
/// Returns a new draught holding D (null for a blank sheet) where the window draws it.
/proc/ship_designer_shown(datum/ship_draught/D)
	var/datum/ship_draught/shown = new
	shown.name = D ? D.name : "ship"
	var/list/layout = ship_designer_layout(D)
	for (var/list/C in layout[1])
		shown.set_floor(C[1], C[2], C[3])
		shown.set_piece(C[1], C[2], length(C[4]) ? C[4] : null, C[5])
		shown.set_upper(C[1], C[2], C[6])
	// Lowest deck first, so each tile finds the one it rests on.
	for (var/level in ship_draught_decks)
		for (var/list/T in layout[2])
			if (T[1] == text2num(level))
				shown.set_deck(T[1], T[2], T[3], TRUE)
	for (var/list/T in layout[2])
		shown.set_deck_piece(T[1], T[2], T[3], length(T[4]) ? T[4] : null, T[5])
	return shown

// Which heading of the window's palette each piece is drawn under. A piece
// in none of them goes under "Other", so a new piece still shows.
var/global/list/ship_designer_groups = ship_designer_groups_table()
/// Returns the table grouping ship designer pieces for the palette.
/proc/ship_designer_groups_table()
	return list(
	"Steering and drive" = list("O", "T", "BH", "M", "N", "J", "R"),
	"Engines" = list("E", "ET", "EG", "EA", "EF", "ED", "EB", "EH", "EO", "EU", "MD", "HD", "MT", "AZ", "WJ", "EN", "RD"),
	"Fuel tanks" = list("FY", "FM", "FT", "FX"),
	"Gear" = list("K", "A", "CP", "TW", "P", "Q", "U", "DS", "C", "SX", "B", "SL", "CR"),
	"Arms" = list("H", "Z", "GT", "SR", "L", "AP"),
	"Mines and submarines" = list("DC", "HY", "SO", "SM", "DG"),
	"Cabin" = list("W", "D", "G", "V", "I", "WB", "WT"),
	"Sides" = list("Y", "GP", "GS", "LD", "F"),
	"Between decks" = list("S", "X", "CH"),
	"Diving" = list("BT", "DV", "SN", "SB", "MP", "HG", "GU"),
)

/// Returns the palette group name of the piece key.
/proc/ship_designer_group(key)
	for (var/group in ship_designer_groups)
		if (key in ship_designer_groups[group])
			return group
	return "Other"

// The window is one page (ship_designer_page()) and one block of data: the
// palette is built from PIECES and FLOORS, so the tables in ship_draught.dm
// stay the only list of what a ship can be drawn with.
//   PIECES: list(key, name, turns, palette group, helm, may stand off the
//           main deck, climbs to the deck above, its marker ids)
//   FLOORS: list(key, name)
//   DECKS: list(level, name, floor key) for every deck but the main one
/// Returns the ship designer page HTML for sheet S and draught D.
/proc/ship_designer_html(obj/item/ship_draught/S, datum/ship_draught/D)
	var/list/pieces = list()
	for (var/key in ship_draught_pieces())
		var/list/P = ship_draught_pieces()[key]
		// Engines too new for this era stay off the palette (#7789).
		if (P["drive"] == "engine" && !engine_age_allowed(P["path"]))
			continue
		pieces += list(list(key, P["name"], P["turns"] ? 1 : 0, ship_designer_group(key), P["helm"] ? 1 : 0, P["decks"] ? 1 : 0, P["ladder"] ? 1 : 0, ship_draught_marks(P)))
	var/list/floors = list()
	for (var/key in ship_draught_floors())
		var/list/F = ship_draught_floors()[key]
		floors += list(list(key, F["name"]))
	var/list/decks = list()
	for (var/level in ship_draught_decks)
		var/list/L = ship_draught_decks[level]
		decks += list(list(text2num(level), L["name"], L["floor"]))
	var/list/examples = list()
	for (var/datum/ship_draught/E in ship_draught_examples())
		var/list/layout = ship_designer_layout(E)
		examples += list(list(E.name, layout[1], layout[2]))
		qdel(E)
	var/list/start = ship_designer_layout(D)
	var/list/data = list(
		"N" = SHIP_DRAUGHT_SIDE,
		"SMALL" = HULL_SMALL_MAX_TILES,
		"MID" = round(SHIP_DRAUGHT_SIDE / 2),
		"REF" = "\ref[S]",
		"PART" = SHIP_DESIGNER_PART,
		"PIECES" = pieces,
		"FLOORS" = floors,
		"MARKS" = design_marks_data(),
		"DECKS" = decks,
		"EXAMPLES" = examples,
		"START" = start[1],
		"START_DECKS" = start[2],
		"NAME" = D ? D.name : "ship",
		"HELP" = design_part_help_for("ship"),
	)
	var/list/halves = splittext(ship_designer_page(), "@@DATA@@")
	var/list/head = splittext(halves[1], "@@MARKS@@")
	return head[1] + design_marks_script() + head[2] + json_encode(data) + halves[2]

// Raw string: no DM interpolation inside, and no double quotes. One
// @@MARKS@@ (the shared marker script, craft/design_marks.dm), then one
// @@DATA@@.
// A piece's markers (today that it blocks the way) show in the corner of its
// palette picture, beside its name in the Part panel and in the corner of its
// tile on the sheet, from 16 pixels a tile up; the key is in the Draw panel's
// heading. Walls, windows and the pieces of her sides carry none on the sheet,
// where they plainly close their tile. "Markers" over the sheet turns the
// sheet's own off.
// The sheet is a view onto the 40x40 grid: Z pixels a tile, moved and zoomed
// freely. A click is turned into a tile from the canvas's own rectangle, so
// the drawing lands under the pointer however the window is sized.
// The palette is pictures only, so every piece fits beside the sheet; the
// Part panel under the sheet names the picked (or pointed at) one and says
// what it is, what it is for and how to use it (DATA.HELP). The Checks
// panel lists what the server found (F.checks): pointing at a finding, or
// clicking it to keep it, lights its tiles on the sheet.
/// Returns the HTML template of the ship designer page.
/proc/ship_designer_page()
	return @{"<!doctype html><html><head><meta charset='utf-8'><title>Ship sheet</title><style>
:root{--line:#66513b;--dim:#bfae96;--bg:#211c16;--text:#eee5d3;--panel:#30271e;--accent:#b48c4d;--hi:#ffd985;--soft:#54432f;--chip:#443623;--inset:#262019;--good:#c4e8c0;--goodline:#6caa68;--goodbg:#253b25;--warn:#f3c79a;--warnline:#c77a39;--warnbg:#3a2a1a;--amber:#f2dc8f;--amberline:#c9a52e;--amberbg:#373016}
*{box-sizing:border-box}html,body{height:100%}
body{margin:0;background:var(--bg);color:var(--text);font:13px Verdana,sans-serif;overflow:hidden;display:flex;flex-direction:column;user-select:none}
#top{flex:0 0 auto;display:flex;align-items:center;gap:10px;padding:9px 12px 8px;border-bottom:1px solid var(--line)}
#top h1{font-size:17px;margin:0 6px 0 0;white-space:nowrap}
#top button{flex:none;white-space:nowrap}
input,select{background:var(--inset);color:var(--text);border:1px solid var(--line);border-radius:3px;font:13px Verdana,sans-serif;padding:5px 7px}
button{background:var(--chip);color:var(--text);border:0;border-radius:3px;font:13px Verdana,sans-serif;padding:6px 10px;cursor:pointer}
button:hover{background:#544329}
button.on,button.on:hover{background:var(--accent);color:#2a1d0c;font-weight:bold}
button.primary,button.primary:hover{background:var(--accent);color:#fff;padding:7px 16px}
button:focus-visible,input:focus-visible,select:focus-visible{outline:2px solid var(--hi);outline-offset:1px}
#st{font-size:12px;color:var(--dim);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}
#st.dirty{color:var(--hi)}#st.bad{color:var(--warn)}
.sp{flex:1 1 auto}.dim{color:var(--dim)}
#main{flex:1 1 auto;min-height:0;display:flex;gap:12px;padding:10px 12px}
#sheetcol{flex:1 1 auto;min-width:0;display:flex;flex-direction:column}
#deckbar,#sheetbar{flex:0 0 auto;display:flex;align-items:center;gap:6px;margin-bottom:6px}
#deckbar button,#sheetbar button{white-space:nowrap}
#deckbar,#levels{flex-wrap:wrap}
#deckkey{flex:1 1 auto;min-width:0;text-align:right;font-size:11px;color:var(--dim);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.k{display:inline-block;width:12px;height:12px;vertical-align:-2px;margin:0 4px 0 10px}
.k.g{background:#c3b18c;border:1px dashed #7a6547}.k.r{background:#7d5a35;border:2px solid var(--hi);border-radius:50%}
.k.h{background:repeating-linear-gradient(135deg,#8f633a 0,#8f633a 2px,var(--hi) 2px,var(--hi) 3px)}
#frame{flex:1 1 auto;min-height:0;position:relative;border:2px solid var(--line);background:#1b1611;overflow:hidden}
#c{position:absolute;left:0;top:0;cursor:crosshair}
.edge{position:absolute;font:bold 10px Verdana,sans-serif;letter-spacing:2px;color:#f3e6c4;background:rgba(33,28,22,0.72);padding:2px 6px;border-radius:2px;pointer-events:none}
#hover{flex:0 0 auto;margin-top:6px;color:var(--dim);height:17px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#hover b{color:var(--text);font-weight:normal}
#side{flex:0 0 372px;min-height:0;overflow-y:auto;display:flex;flex-direction:column;gap:10px}
.sec{flex:0 0 auto;border:1px solid var(--line);background:var(--panel)}
.sec h2{font-size:14px;margin:0;padding:7px 9px;border-bottom:2px solid var(--accent)}
.sec .in{padding:8px 9px}
#pal{display:flex;flex-wrap:wrap;gap:6px 12px}
.grp{color:var(--dim);font-size:11px;margin:0 0 2px}
#pal>div{max-width:100%}
.pal{display:flex;flex-wrap:wrap;gap:3px}
button.tile{width:38px;height:38px;padding:1px;border:2px solid transparent;font-weight:normal;flex:0 0 auto}
button.tile{position:relative}
button.tile canvas{width:32px;height:32px;display:block;border-radius:2px;image-rendering:pixelated}
button.tile canvas.mk{position:absolute;bottom:1px;border-radius:0;image-rendering:auto}
canvas.mk{vertical-align:-2px}
#mkey canvas.mk{margin:0 4px 0 10px}
#mkl{color:var(--dim);white-space:nowrap;cursor:pointer;margin-left:6px}
#mkl input{vertical-align:-2px;margin:0 4px 0 0;padding:0}
button.tile.on,button.tile.on:hover{border-color:var(--hi);background:#5a4526;color:var(--text);font-weight:normal}
.row{display:flex;align-items:center;gap:4px;margin-top:6px}.row .lab{color:var(--dim);width:52px}
.row.off .seg{opacity:0.4}
.seg{display:inline-flex}.seg button{border-radius:0;border-right:1px solid var(--bg)}.seg button:first-child{border-radius:3px 0 0 3px}.seg button:last-child{border-radius:0 3px 3px 0;border-right:0}
kbd{background:#17130f;border:1px solid var(--line);border-radius:3px;padding:0 4px;font:11px Verdana,sans-serif;color:var(--dim)}
table{border-collapse:collapse;width:100%}td{padding:4px 0;border-bottom:1px solid var(--soft);vertical-align:top}td:first-child{color:var(--dim);width:64px}tr:last-child td{border-bottom:0}
.bar{height:8px;background:#17130f;border:1px solid var(--line);border-radius:4px;overflow:hidden;margin-top:4px}.bar i{display:block;height:100%;background:var(--accent)}.bar.over i{background:var(--warnline)}
.chip{display:inline-block;background:var(--chip);border-radius:3px;padding:2px 6px;margin:0 3px 3px 0}
.note{margin-top:8px;padding:6px 8px;border-radius:3px;border:1px solid var(--line);color:var(--dim)}
.note.ok{background:var(--goodbg);border-color:var(--goodline);color:var(--good)}
.note.bad{background:var(--warnbg);border-color:var(--warnline);color:var(--warn)}
.note div{margin-top:3px}
.note.ok .also{color:var(--amber)}
#part{flex:0 0 auto;height:122px;margin-top:4px;border:1px solid var(--line);background:var(--panel);padding:7px 10px 6px;overflow-y:auto;font-size:12px;line-height:1.35;user-select:text}
#part canvas{float:left;width:32px;height:32px;margin:1px 10px 0 0;border:1px solid var(--line);border-radius:2px;image-rendering:pixelated}
#part .pn{font-size:14px;font-weight:bold;margin-bottom:3px}
#part .pn span{font-size:11px;font-weight:normal;color:var(--dim);margin-left:8px}
#part .pn span.pm{color:var(--text);margin-left:14px;white-space:nowrap}
#part canvas.mk{float:none;margin:0 4px 0 0;border:0;border-radius:0;image-rendering:auto}
#part .pb{overflow:hidden}
#part .pr{display:flex;margin-top:2px}
#part .pr i{flex:0 0 40px;font-style:normal;color:var(--accent);font-size:11px;padding-top:1px}
#part .pr span{flex:1 1 auto;min-width:0}
.ck{display:flex;gap:7px;align-items:flex-start;width:100%;margin-top:4px;padding:5px 7px 5px 6px;border:1px solid var(--soft);border-left:3px solid var(--dim);border-radius:3px;background:var(--inset);color:var(--text);cursor:default;font-size:12px;line-height:1.3;text-align:left}
.ck.has{cursor:pointer}
.ck .tag{flex:0 0 52px;text-align:center;font-size:10px;font-weight:bold;letter-spacing:0.5px;text-transform:uppercase;border-radius:2px;padding:1px 0;margin-top:1px;border:1px solid var(--dim);color:var(--dim)}
.ck .tx{flex:1 1 auto;min-width:0}
.ck .wh{display:block;color:var(--dim);font-size:11px;margin-top:1px}
.ck.error{border-left-color:var(--warnline);background:var(--warnbg)}.ck.error .tag{background:var(--warnline);border-color:var(--warnline);color:#241405}
.ck.warning{border-left-color:var(--amberline);background:var(--amberbg)}.ck.warning .tag{border-color:var(--amberline);color:var(--amber)}
.ck.note{color:var(--dim)}
.ck.has:hover,.ck.lit{border-color:var(--hi);border-left-color:var(--hi)}
.ck.pin{box-shadow:inset 0 0 0 1px var(--hi)}.ck.pin .wh{color:var(--hi)}
.ck:focus-visible{outline:2px solid var(--hi);outline-offset:1px}
.cnt{color:var(--dim);font-size:11px;font-weight:normal;float:right;margin-top:2px}
</style></head><body>
<div id='top'><h1>Ship sheet</h1><input id='nm' maxlength='40' style='width:210px' title='Her name'><span id='st'></span><span class='sp'></span><span class='dim'>Start from</span><select id='ex' title='Ready-made ships to start from'><option value=''>a ready-made ship...</option></select><button class='primary' id='save'>Save to the sheet</button><button id='b_export' title='Save the drawing on the sheet and show its design code to copy'>Export code</button><button id='b_import' title='Paste a design code; it replaces what is drawn on this sheet'>Import code</button></div>
<div id='main'><div id='sheetcol'>
<div id='deckbar'><span class='dim'>Deck</span><span class='seg' id='levels'></span><span id='deckkey'></span></div>
<div id='sheetbar'><span class='dim'>Zoom</span><span class='seg'><button id='z_sheet'>Whole sheet</button><button id='z_ship'>Fit ship</button><button id='z_in' title='Closer (mouse wheel)'>+</button><button id='z_out' title='Further (mouse wheel)'>-</button></span><label id='mkl' title='Markers on the fittings of the sheet, when it is close enough to show them'><input type='checkbox' id='mk' checked>Markers</label><span class='sp'></span><button id='b_undo' title='Undo'>Undo <kbd>Ctrl Z</kbd></button><button id='b_redo' title='Redo (Ctrl Y)'>Redo</button><button id='b_clear' title='Wipe the sheet (Undo brings it back)'>Clear</button></div>
<div id='frame'><canvas id='c'></canvas><div class='edge' style='left:50%;top:5px;transform:translateX(-50%)'>BOW</div><div class='edge' style='left:50%;bottom:5px;transform:translateX(-50%)'>STERN</div><div class='edge' style='left:5px;top:50%;transform:translateY(-50%)'>PORT</div><div class='edge' style='right:5px;top:50%;transform:translateY(-50%)'>STARBOARD</div></div>
<div id='hover'></div><div id='part'></div></div>
<div id='side'>
<div class='sec'><h2>Draw<span class='cnt' id='mkey'></span></h2><div class='in'><div id='pal'></div>
<div class='row' id='facerow'><span class='lab'>Facing</span><span class='seg'><button id='f_1' title='Facing the bow'>&uarr;</button><button id='f_4' title='Facing starboard'>&rarr;</button><button id='f_2' title='Facing the stern'>&darr;</button><button id='f_8' title='Facing port'>&larr;</button></span><kbd title='R turns the piece'>R</kbd><span class='sp'></span><span class='seg'><button id='m_free' title='Draw tile by tile'>Freehand</button><button id='m_box' title='Drag out a box of tiles'>Box</button></span></div>
<div class='row'><span class='lab'>Mirror</span><span class='seg'><button id='m_on'>On</button><button id='m_off'>Off</button></span><span class='dim' style='font-size:11px;margin-left:4px'>port and starboard match</span></div>
</div></div>
<div class='sec'><h2>Checks<span class='cnt' id='chkn'></span></h2><div class='in' id='chk'><span class='dim'>Reckoning...</span></div></div>
<div class='sec'><h2>Her figures</h2><div class='in' id='fig'><span class='dim'>Reckoning...</span></div></div>
</div></div>
<script>
@@MARKS@@
var DATA=@@DATA@@;
var N=DATA.N,SMALL=DATA.SMALL,MID=DATA.MID,REF=DATA.REF,PART=DATA.PART,PIECES=DATA.PIECES,FLOORS=DATA.FLOORS,EXAMPLES=DATA.EXAMPLES,DECKS=DATA.DECKS,MARKS=DATA.MARKS||[];
function $(i){return document.getElementById(i);}
var cv=$('c'),g=cv.getContext('2d'),frame=$('frame');
var cells={},decks={},lv=0,t=FLOORS[0][0],fd=1,box=false,mirror=false,undos=[],redos=[],down=null,pan=null,hov=null,before=null;
var parts=null,busy=0,timer=null,IMG={},Z=16,vx=0,vy=0,fit='ship',rev=0,savedRev=0,sendRev=0,note='',noteBad=false;
var ZOOMS=[8,12,16,24,32,48],INK='#2a1a0c',GOLD='#ffd985',PAPER='#d8c8a2';
var NAMES={},FNAMES={},ICONS=[],HELP=DATA.HELP||{};
var CHK=[],lit=-1,pin=-1,peek=null;
var LEVEL={error:['Fix','#ff6f3c'],warning:['Warning','#ffd23f'],note:['Note','#fff6dc']};
for(var i=0;i<PIECES.length;i++)NAMES[PIECES[i][0]]=PIECES[i];
for(var i=0;i<FLOORS.length;i++)FNAMES[FLOORS[i][0]]=FLOORS[i][1];
var LV={0:['main deck','']},TOP=0;for(var i=0;i<DECKS.length;i++){LV[DECKS[i][0]]=[DECKS[i][1],DECKS[i][2]];TOP=Math.max(TOP,DECKS[i][0]);}
var FACING={1:'the bow',2:'the stern',4:'starboard',8:'port'};
var WASH={w:'rgba(150,100,56,0.5)',s:'rgba(150,156,164,0.45)'},FLAT={w:'#9a6a3a',s:'#8a9098'};
function esc(s){return (s+'').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');}
function cap(s){return s.charAt(0).toUpperCase()+s.substring(1);}
function key(x,y){return x+','+y;}
function load(list,dl){cells={};decks={};var i,c;for(i=0;i<list.length;i++){c=list[i];cells[key(c[0],c[1])]=[c[2],c[3],c[4],0];if(c[5])deckOf(1)[key(c[0],c[1])]=['',1];}
dl=dl||[];for(i=0;i<dl.length;i++){c=dl[i];deckOf(c[0])[key(c[1],c[2])]=[c[3],c[4]];}}
// ---- Her other decks: decks[level][key] = [piece, dir] ----
function deckOf(l){if(!decks[l])decks[l]={};return decks[l];}
function dk(l,k){return decks[l]?decks[l][k]:null;}
function under(l){return l>1?l-1:(l<-1?l+1:0);}
function tileAt(l,k){return l?dk(l,k):cells[k];}
function pieceOf(l,c){return c?(l?c[0]:c[1]):'';}
function dirOf(l,c){return l?c[1]:c[2];}
function takeUp(l,k){if(decks[l])delete decks[l][k];if(l>0&&LV[l+1])takeUp(l+1,k);if(l<0&&LV[l-1])takeUp(l-1,k);}
function allowed(k,l){var P=NAMES[k];if(!P)return true;if(!l)return true;return P[5]&&!(P[6]&&!LV[l+1]);}
function shown(i){return i&&i.complete&&i.naturalWidth>0;}
function pic(n){if(!IMG[n]){var i=new Image();i.onload=function(){draw();icons();};i.src='shipd_'+n+'.png';IMG[n]=i;}return IMG[n];}
function pieceName(k,d){return 'piece_'+k+(NAMES[k]&&NAMES[k][2]?'_'+d:'');}
function turns(k){return NAMES[k]&&NAMES[k][2];}
// ---- Markers (craft/design_marks.dm): a piece's are the last field of its row ----
// Walls, windows and the gates and ports of her sides plainly close their tile: no marker on the sheet.
var PLAIN={W:1,WB:1,G:1,V:1,Y:1,GP:1,GS:1};
function marksOf(k){var P=NAMES[k],m=P?P[7]:null;return m&&m.join?m:[];}
function markName(id){for(var i=0;i<MARKS.length;i++)if(MARKS[i][0]==id)return MARKS[i][1];return '';}
// The names of a piece's markers, for a tooltip.
function markWords(k){var m=marksOf(k),o=[],i,n;for(i=0;i<m.length;i++){n=markName(m[i]);if(n)o.push(n);}return o.join(', ');}
// On the sheet a piece's markers sit in the bottom right corner of its tile, the first outermost; the corner holds two.
// Under 16 pixels a tile they would hide the piece, so the sheet shows none.
function sheetMarks(c,p,px,py,k){var m,n,i;if(k<16||PLAIN[p]||!$('mk').checked)return;m=marksOf(p);n=Math.min(12,Math.max(8,Math.round(k*0.34)));for(i=0;i<m.length&&i<2;i++)drawMark(c,m[i],px+k-1-(i+1)*n-i,py+k-1-n,n);}
// The key in the Draw panel's heading: every marker a piece of this window carries, in the markers' own order.
function markKey(){var used={},h='',i,j,m;for(i=0;i<PIECES.length;i++){m=marksOf(PIECES[i][0]);for(j=0;j<m.length;j++)used[m[j]]=1;}
for(i=0;i<MARKS.length;i++)if(used[MARKS[i][0]]&&MARKS[i][1])h+=markHtml(MARKS[i][0],11,'')+esc(MARKS[i][1]);$('mkey').innerHTML=h;markPaint($('mkey'));$('mkl').style.display=h?'':'none';}

// ---- The view: Z pixels a tile, (vx, vy) the corner of the frame on the sheet ----
function clampView(){var W=cv.width,H=cv.height,S=N*Z;
vx=S<=W?-Math.floor((W-S)/2):Math.min(Math.max(vx,0),S-W);vy=S<=H?-Math.floor((H-S)/2):Math.min(Math.max(vy,0),S-H);}
function extent(){var b=null;for(var k in cells){var p=k.split(','),x=+p[0],y=+p[1];if(!b)b=[x,y,x,y];else{b[0]=Math.min(b[0],x);b[1]=Math.min(b[1],y);b[2]=Math.max(b[2],x);b[3]=Math.max(b[3],y);}}return b;}
function applyFit(){var W=cv.width,H=cv.height,whole=Math.max(4,Math.floor(Math.min(W,H)/N)),b=fit=='ship'?extent():null;
if(!b){Z=whole;vx=0;vy=0;clampView();return;}
var w=b[2]-b[0]+5,h=b[3]-b[1]+5;Z=Math.max(whole,Math.min(32,Math.floor(Math.min(W/w,H/h))));
vx=Math.round((b[0]+b[2]+1)/2*Z-W/2);vy=Math.round((N-(b[1]+b[3]+1)/2)*Z-H/2);clampView();}
function setFit(f){fit=f;applyFit();mark();draw();}
function zoom(dir,px,py){var i=0;if(dir>0){while(i<ZOOMS.length-1&&ZOOMS[i]<=Z)i++;}else{i=ZOOMS.length-1;while(i>0&&ZOOMS[i]>=Z)i--;}
var nz=ZOOMS[i];if(nz==Z)return;var ux=(px+vx)/Z,uy=(py+vy)/Z;Z=nz;vx=Math.round(ux*Z-px);vy=Math.round(uy*Z-py);fit='';clampView();mark();draw();}
function resize(){var W=frame.clientWidth,H=frame.clientHeight;if(W<8||H<8)return;cv.width=W;cv.height=H;cv.style.width=W+'px';cv.style.height=H+'px';if(fit)applyFit();else clampView();draw();}
function sx(x){return x*Z-vx;}
function sy(y){return (N-1-y)*Z-vy;}

// ---- Drawing the sheet ----
function hatch(c,px,py,k){c.save();c.beginPath();c.rect(px,py,k,k);c.clip();c.strokeStyle='rgba(255,217,133,0.6)';c.lineWidth=Math.max(1,k/16);var st=Math.max(3,k/4);for(var i=-k;i<k;i+=st){c.beginPath();c.moveTo(px+i,py+k);c.lineTo(px+i+k,py);c.stroke();}c.restore();}
function floorAt(c,f,px,py,k){c.fillStyle=FLAT[f]||'#888';c.fillRect(px,py,k,k);var i=pic('floor_'+f);if(shown(i)){c.drawImage(i,px,py,k,k);c.fillStyle=WASH[f]||'rgba(128,128,128,0.4)';c.fillRect(px,py,k,k);}}
function pieceAt(c,p,d,px,py,k){var i=pic(pieceName(p,d));if(shown(i)){c.drawImage(i,px,py,k,k);return;}
c.fillStyle='#fff';c.strokeStyle='#000';c.lineWidth=2;c.font='bold '+Math.max(9,Math.floor(k*0.6))+'px Verdana';c.textAlign='center';c.textBaseline='middle';c.strokeText(p,px+k/2,py+k/2);c.fillText(p,px+k/2,py+k/2);}
function arrowAt(c,d,px,py,k){var a=Math.max(3,k/6),cx=px+k/2,cy=py+k/2,r=k/2-1,ux=d==4?1:(d==8?-1:0),uy=d==2?1:(d==1?-1:0);
var tx=cx+ux*r,ty=cy+uy*r,bx=tx-ux*a,by=ty-uy*a;c.beginPath();c.moveTo(tx,ty);c.lineTo(bx-uy*a*0.8,by+ux*a*0.8);c.lineTo(bx+uy*a*0.8,by-ux*a*0.8);c.closePath();c.fillStyle=GOLD;c.fill();c.strokeStyle='#1a1008';c.lineWidth=1;c.stroke();}
function mirrorDir(d){return d==4?8:(d==8?4:d);}
function mirrorX(x){return 2*MID-x;}
function onSheet(x,y){return x>=0&&y>=0&&x<N&&y<N;}
function ghost(x,y,d){if(!onSheet(x,y))return;var px=sx(x),py=sy(y),c=cells[key(x,y)],ok=true;g.globalAlpha=0.7;
if(lv){c=dk(lv,key(x,y));if(t=='u'){if(tileAt(under(lv),key(x,y)))floorAt(g,LV[lv][1],px,py,Z);else ok=false;}else if(t!='x'){if(c)pieceAt(g,t,d,px,py,Z);else ok=false;}else if(!c)ok=false;}
else if(FNAMES[t])floorAt(g,t,px,py,Z);else if(t=='u'){if(c)hatch(g,px,py,Z);else ok=false;}else if(t!='x'){if(c)pieceAt(g,t,d,px,py,Z);else ok=false;}
g.globalAlpha=1;g.lineWidth=2;g.strokeStyle=ok&&t!='x'?GOLD:'#c0492b';g.strokeRect(px+1,py+1,Z-2,Z-2);
if(t=='x'||!ok){g.beginPath();g.moveTo(px+4,py+4);g.lineTo(px+Z-4,py+Z-4);g.moveTo(px+Z-4,py+4);g.lineTo(px+4,py+Z-4);g.stroke();}}
function outline(set,ink){var k,p,x,y,px,py;g.strokeStyle=ink;g.lineWidth=Z>=16?2:1;g.beginPath();
for(k in set){p=k.split(',');x=+p[0];y=+p[1];px=sx(x);py=sy(y);
if(!set[key(x+1,y)]){g.moveTo(px+Z,py);g.lineTo(px+Z,py+Z);}if(!set[key(x-1,y)]){g.moveTo(px,py);g.lineTo(px,py+Z);}
if(!set[key(x,y+1)]){g.moveTo(px,py);g.lineTo(px+Z,py);}if(!set[key(x,y-1)]){g.moveTo(px,py+Z);g.lineTo(px+Z,py+Z);}}
g.stroke();}
// A deck off her main deck. The rest of her is only a flat wash with a
// dashed line round it, so nothing but the deck in hand is drawn as planks
// or plate. A deck above casts a shadow on what it rests on, her hold is
// sunk under an inner shadow, and the head of every ladder climbing to the
// deck is ringed.
function wash(set,a){var k,p;g.fillStyle='rgba(74,52,28,'+a+')';for(k in set){p=k.split(',');g.fillRect(sx(+p[0]),sy(+p[1]),Z,Z);}}
function drawDeck(){var k,c,p,x,y,px,py,base=under(lv),set=decks[lv]||{},below=lv?lv-1:0,f=LV[lv][1],o=Math.max(2,Math.round(Z/8)),dash=[Math.max(3,Z/4),Math.max(2,Z/6)];
wash(cells,0.16);g.setLineDash(dash);outline(cells,'rgba(42,26,12,0.55)');
if(base){wash(decks[base]||{},0.2);outline(decks[base]||{},'rgba(42,26,12,0.7)');}
g.setLineDash([]);
if(lv>0){g.fillStyle='rgba(26,16,8,0.4)';for(k in set){p=k.split(',');g.fillRect(sx(+p[0])+o,sy(+p[1])+o,Z,Z);}}
for(k in set){c=set[k];p=k.split(',');x=+p[0];y=+p[1];px=sx(x);py=sy(y);floorAt(g,f,px,py,Z);
if(lv<0){g.fillStyle='rgba(16,10,5,0.38)';if(!set[key(x,y+1)])g.fillRect(px,py,Z,o);if(!set[key(x-1,y)])g.fillRect(px,py,o,Z);}
if(c[0]){pieceAt(g,c[0],c[1],px,py,Z);if(turns(c[0]))arrowAt(g,c[1],px,py,Z);}
if(lv&&pieceOf(below,tileAt(below,k))=='X')headAt(g,px,py,Z);if(c[0])sheetMarks(g,c[0],px,py,Z);}
outline(set,INK);}
// The head of a ladder from the deck below: a gold ring, dark under bright.
function headAt(c,px,py,k){var w=Math.max(2,k/10),r=k/2-w-1;c.beginPath();c.arc(px+k/2,py+k/2,r,0,Math.PI*2);c.strokeStyle='rgba(20,12,6,0.85)';c.lineWidth=w+2;c.stroke();c.strokeStyle=GOLD;c.lineWidth=w;c.stroke();}
function boxOutline(x0,y0,x1,y1){g.lineWidth=2;g.strokeStyle=GOLD;g.strokeRect(sx(Math.min(x0,x1))+1,sy(Math.max(y0,y1))+1,(Math.abs(x1-x0)+1)*Z-2,(Math.abs(y1-y0)+1)*Z-2);}
function draw(){var W=cv.width,H=cv.height,S=N*Z,ox=-vx,oy=-vy;g.setLineDash([]);g.globalAlpha=1;
g.fillStyle='#1b1611';g.fillRect(0,0,W,H);g.fillStyle=PAPER;g.fillRect(ox,oy,S,S);g.imageSmoothingEnabled=Z%32!=0;
g.lineWidth=1;for(var i=0;i<=N;i++){g.strokeStyle=(i-MID)%5==0?'rgba(110,86,50,0.5)':'rgba(110,86,50,0.25)';
g.beginPath();g.moveTo(ox+i*Z+0.5,oy);g.lineTo(ox+i*Z+0.5,oy+S);g.stroke();g.beginPath();g.moveTo(ox,oy+i*Z+0.5);g.lineTo(ox+S,oy+i*Z+0.5);g.stroke();}
var k,c,p,x,y,px,py;
if(lv){drawDeck();}else{
for(k in cells){c=cells[k];p=k.split(',');px=sx(+p[0]);py=sy(+p[1]);if(px+Z<0||py+Z<0||px>W||py>H)continue;
floorAt(g,c[0],px,py,Z);if(c[1]){pieceAt(g,c[1],c[2],px,py,Z);if(turns(c[1]))arrowAt(g,c[2],px,py,Z);}if(dk(1,k))hatch(g,px,py,Z);if(pieceOf(-1,dk(-1,k))=='X')headAt(g,px,py,Z);}
outline(cells,INK);}
var nc=0;for(k in cells)nc++;
if(!lv&&nc>SMALL){g.strokeStyle='#e0b25c';g.lineWidth=Math.max(2,Math.round(Z/6));var r=g.lineWidth/2+1;g.beginPath();
for(k in cells){c=cells[k];if('WDGVI'.indexOf(c[1]||'-')>=0)continue;p=k.split(',');x=+p[0];y=+p[1];px=sx(x);py=sy(y);
if(!cells[key(x+1,y)]&&!(c[1]=='Y'&&c[2]==4)){g.moveTo(px+Z-r,py);g.lineTo(px+Z-r,py+Z);}if(!cells[key(x-1,y)]&&!(c[1]=='Y'&&c[2]==8)){g.moveTo(px+r,py);g.lineTo(px+r,py+Z);}
if(!cells[key(x,y+1)]&&!(c[1]=='Y'&&c[2]==1)){g.moveTo(px,py+r);g.lineTo(px+Z,py+r);}if(!cells[key(x,y-1)]&&!(c[1]=='Y'&&c[2]==2)){g.moveTo(px,py+Z-r);g.lineTo(px+Z,py+Z-r);}}
g.stroke();}
// Her main deck's markers go on last, over her gunwales.
if(!lv)for(k in cells){c=cells[k];if(c[1]){p=k.split(',');sheetMarks(g,c[1],sx(+p[0]),sy(+p[1]),Z);}}
g.setLineDash([6,5]);g.strokeStyle='rgba(120,60,30,0.75)';g.lineWidth=1;g.beginPath();g.moveTo(ox+(MID+0.5)*Z,oy);g.lineTo(ox+(MID+0.5)*Z,oy+S);g.stroke();g.setLineDash([]);
lightCells();
if(pan||!hov)return;
if(down&&box){boxOutline(down[0],down[1],hov[0],hov[1]);if(mirror)boxOutline(mirrorX(down[0]),down[1],mirrorX(hov[0]),hov[1]);return;}
ghost(hov[0],hov[1],fd);if(mirror&&mirrorX(hov[0])!=hov[0])ghost(mirrorX(hov[0]),hov[1],mirrorDir(fd));}
// The tiles of the finding pointed at (or kept): a wash of its colour and a
// line round them, dark under bright so it shows on paper, plank and plate.
function litCheck(){var i=lit>=0?lit:pin;return i>=0&&CHK[i]?CHK[i]:null;}
function lightCells(){var f=litCheck();if(!f||!f.cells||!f.cells.length||(f.deck||0)!=lv)return;
var S={},i,p,x,y,px,py,col=(LEVEL[f.level]||LEVEL.note)[1],w=Z>=24?3:2;for(i=0;i<f.cells.length;i++)S[f.cells[i]]=1;
g.globalAlpha=0.3;g.fillStyle=col;for(i in S){p=i.split(',');g.fillRect(sx(+p[0]),sy(+p[1]),Z,Z);}g.globalAlpha=1;
g.beginPath();for(i in S){p=i.split(',');x=+p[0];y=+p[1];px=sx(x);py=sy(y);
if(!S[key(x+1,y)]){g.moveTo(px+Z,py);g.lineTo(px+Z,py+Z);}if(!S[key(x-1,y)]){g.moveTo(px,py);g.lineTo(px,py+Z);}
if(!S[key(x,y+1)]){g.moveTo(px,py);g.lineTo(px+Z,py);}if(!S[key(x,y-1)]){g.moveTo(px,py+Z);g.lineTo(px+Z,py+Z);}}
g.lineCap='square';g.strokeStyle='rgba(20,12,6,0.9)';g.lineWidth=w+3;g.stroke();g.strokeStyle=col;g.lineWidth=w;g.stroke();g.lineCap='butt';}

// ---- The palette ----
function paintIcon(I){var c=I[0].getContext('2d'),k=I[1];c.imageSmoothingEnabled=false;c.clearRect(0,0,32,32);
if(FNAMES[k]){floorAt(c,k,0,0,32);return;}
if(k=='u'){floorAt(c,lv?LV[lv][1]:FLOORS[0][0],0,0,32);if(!lv)hatch(c,0,0,32);return;}
if(k=='x'){c.fillStyle=PAPER;c.fillRect(0,0,32,32);c.strokeStyle='#c0492b';c.lineWidth=4;c.beginPath();c.moveTo(8,8);c.lineTo(24,24);c.moveTo(24,8);c.lineTo(8,24);c.stroke();return;}
c.fillStyle='#1b1611';c.fillRect(0,0,32,32);pieceAt(c,k,turns(k)?fd:1,0,0,32);}
function icons(){for(var i=0;i<ICONS.length;i++)paintIcon(ICONS[i]);var c=$('pp');if(c)paintIcon([c,c.k]);}
function tile(into,k,name,tip){var b=document.createElement('button'),c=document.createElement('canvas');b.className='tile';b.id='t_'+k;b.title=tip;c.width=32;c.height=32;
b.appendChild(c);var m=marksOf(k),w=markWords(k),j;for(j=0;j<m.length&&j<2;j++){b.insertAdjacentHTML('beforeend',markHtml(m[j],11,''));b.lastChild.style.right=(1+j*12)+'px';}if(w)b.title=tip+' - '+w;b.setAttribute('aria-label',name+(w?', '+w:''));b.onclick=function(){tool(k);};b.onmouseenter=b.onfocus=function(){peek=k;part();};b.onmouseleave=b.onblur=function(){if(peek==k){peek=null;part();}};into.appendChild(b);ICONS.push([c,k]);}
function group(name){var w=document.createElement('div'),h=document.createElement('div'),d=document.createElement('div');h.className='grp';h.appendChild(document.createTextNode(name));d.className='pal';w.appendChild(h);w.appendChild(d);$('pal').appendChild(w);return d;}
function palette(){$('pal').innerHTML='';ICONS=[];var hull=group(lv?cap(LV[lv][0]):'Hull'),G={},i;
if(lv){tile(hull,'u',partName('u'),'A tile of '+LV[lv][0]+', over a tile of the '+LV[under(lv)][0]+'. Right-click takes it up.');tile(hull,'x','Erase','Take this tile of '+LV[lv][0]+' up');}
else{for(i=0;i<FLOORS.length;i++)tile(hull,FLOORS[i][0],cap(FLOORS[i][1]),'Lay '+FLOORS[i][1]);
tile(hull,'u','Deck above','A deck on the level above this tile. Right-click takes it off.');tile(hull,'x','Erase','Take the whole tile off the sheet, with every deck on it');}
for(i=0;i<PIECES.length;i++){var P=PIECES[i];if(!allowed(P[0],lv))continue;if(!G[P[3]])G[P[3]]=group(P[3]);tile(G[P[3]],P[0],cap(P[1]),cap(P[1])+(P[2]?' (turn it with R)':'')+(P[6]?': stands under a clear tile of the deck above':''));}
markPaint($('pal'));icons();}
function levels(){var s=$('levels'),order=[],i,l;s.innerHTML='';for(l in LV)order.push(+l);order.sort(function(a,b){return b-a;});
for(i=0;i<order.length;i++){l=order[i];var b=document.createElement('button');b.id='l_'+l;b.title=l==0?'Her main deck: the hull she floats on':(l<0?'Her '+LV[l][0]+', under her main deck':'Her '+LV[l][0]+', resting on her '+LV[under(l)][0]);b.appendChild(document.createTextNode(cap(LV[l][0])));
b.onclick=(function(n){return function(){level(n);};})(l);s.appendChild(b);}}
// What the marks on the sheet mean on the deck in view, beside the switcher.
function deckKey(){var h;if(!lv)h=(LV[1]?'<i class=\'k h\'></i>'+esc(LV[1][0])+' over it':'')+(LV[-1]?'<i class=\'k r\'></i>ladder up from the '+esc(LV[-1][0]):'');
else h='<i class=\'k g\'></i>'+(lv<0?'the rest of her, overhead':'the rest of her, beneath')+(lv>0||LV[lv-1]?'<i class=\'k r\'></i>head of a ladder':'');$('deckkey').innerHTML=h;}
function level(n){if(lv==n)return;lv=n;if(t!='x'&&t!='u'&&(FNAMES[t]?lv:!allowed(t,lv)))t=lv?'u':FLOORS[0][0];palette();deckKey();mark();if(typeof part=='function')part();tell();draw();}
function mark(){var b=document.getElementsByTagName('button'),i,id;for(i=0;i<b.length;i++){id=b[i].id;
if(id.indexOf('t_')==0)b[i].className=id=='t_'+t?'tile on':'tile';if(id.indexOf('f_')==0)b[i].className=id=='f_'+fd?'on':'';if(id.indexOf('l_')==0)b[i].className=id=='l_'+lv?'on':'';}
$('m_box').className=box?'on':'';$('m_free').className=box?'':'on';$('m_on').className=mirror?'on':'';$('m_off').className=mirror?'':'on';
$('z_sheet').className=fit=='sheet'?'on':'';$('z_ship').className=fit=='ship'?'on':'';$('facerow').className=turns(t)?'row':'row off';}
function tool(x){t=x;mark();part();draw();}
// The Part panel: the piece of a lit finding, else the palette picture the
// pointer is on, else the picked tool.
function partName(k){return FNAMES[k]?cap(FNAMES[k]):(k=='u'?(lv?cap(LV[lv][0])+' tile':'Deck above'):(k=='x'?'Erase':(NAMES[k]?cap(NAMES[k][1]):k)));}
function part(){var f=litCheck(),k=f&&f.part?f.part:(peek||t),H=HELP[k],L=[['what','What'],['use','Use'],['how','How']],i;
if(lv&&k=='x')H={what:'The eraser.',use:'Takes up one tile of her '+LV[lv][0]+' and what stands on it'+(LV[lv>0?lv+1:lv-1]?', with any deck resting on that tile':'')+'. Her main deck stays as drawn.',how:'Click or drag over tiles. Undo brings them back.'};
var h='<canvas id=\'pp\' width=\'32\' height=\'32\'></canvas><div class=\'pb\'><div class=\'pn\'>'+esc(partName(k))+'<span>'+(k==t?'picked to draw with'+(turns(k)?' &middot; R turns it':''):(f&&f.part?'named by the check':'click to pick it'))+'</span>'+partMarks(k)+'</div>';
if(H)for(i=0;i<L.length;i++)if(H[L[i][0]])h+='<div class=\'pr\'><i>'+L[i][1]+'</i><span>'+esc(H[L[i][0]])+'</span></div>';
$('part').innerHTML=h+'</div>';var c=$('pp');c.k=k;paintIcon([c,k]);markPaint($('part'));}
// A piece's markers beside its name in the Part panel, each with its name.
function partMarks(k){var m=marksOf(k),h='',i;for(i=0;i<m.length;i++)h+='<span class=\'pm\'>'+markHtml(m[i],12,'')+esc(markName(m[i]))+'</span>';return h;}
function face(d){fd=d;icons();mark();draw();}
function turn(){face({1:4,4:2,2:8,8:1}[fd]);}

// ---- Changing the drawing ----
function apply(x,y,alt,d){if(!onSheet(x,y))return;var k=key(x,y),c=cells[k],l;
if(lv){c=dk(lv,k);if(alt||t=='x'){if(c){if(t=='u'||t=='x')takeUp(lv,k);else c[0]='';}return;}
if(t=='u'){if(!c&&tileAt(under(lv),k))deckOf(lv)[k]=['',1];return;}
if(c&&allowed(t,lv)){c[0]=t;c[1]=d;}return;}
if(alt){if(c){if(t=='u')takeUp(1,k);else c[1]='';}return;}
if(FNAMES[t]){if(c)c[0]=t;else cells[k]=[t,'',1,0];return;}
if(t=='x'){delete cells[k];for(l in decks)delete decks[l][k];return;}
if(!c)return;
if(t=='u'){if(!dk(1,k))deckOf(1)[k]=['',1];return;}
c[1]=t;c[2]=d;}
function at(x,y,alt){apply(x,y,alt,fd);var m=mirrorX(x);if(mirror&&m!=x)apply(m,y,alt,mirrorDir(fd));}
function snap(){return JSON.stringify([cells,decks]);}
function restore(s){var a=JSON.parse(s);cells=a[0];decks=a[1];}
function begin(){before=snap();}
function commit(){if(before===null)return;var b=before;before=null;if(b==snap())return;undos.push(b);if(undos.length>80)undos.shift();redos=[];changed();}
function undo(){if(!undos.length)return;redos.push(snap());restore(undos.pop());draw();changed();}
function redo(){if(!redos.length)return;undos.push(snap());restore(redos.pop());draw();changed();}
function clearAll(){begin();cells={};decks={};commit();draw();}
function loadExample(){var v=$('ex').value;if(v==='')return;begin();var e=EXAMPLES[parseInt(v,10)];load(e[1],e[2]);$('nm').value=e[0];$('ex').value='';commit();setFit('ship');}
function pos(e){var r=cv.getBoundingClientRect(),px=(e.clientX-r.left)*cv.width/r.width,py=(e.clientY-r.top)*cv.height/r.height;return [Math.floor((px+vx)/Z),N-1-Math.floor((py+vy)/Z),px,py];}
function tell(){var h=$('hover');if(!hov||!onSheet(hov[0],hov[1])){h.innerHTML='Click or drag to draw. Right-click takes a fitting off. The wheel zooms; drag with the middle button to move the sheet.';return;}
var hk=key(hov[0],hov[1]),c=cells[hk];
if(lv){var d=dk(lv,hk);if(!d){h.innerHTML=tileAt(under(lv),hk)?'No '+esc(LV[lv][0])+' here: lay deck to draw on it.':'Nothing below to carry '+esc(LV[lv][0])+' here.';return;}
h.innerHTML=(d[0]&&NAMES[d[0]]?'<b>'+esc(cap(NAMES[d[0]][1]))+'</b>'+(turns(d[0])?' facing '+FACING[d[1]]:'')+' on ':'')+'<b>'+esc(LV[lv][0])+'</b>';return;}
if(!c){h.innerHTML=NAMES[t]||t=='u'?'Bare sheet: lay a floor here first.':'Bare sheet.';return;}
var s='';if(c[1]&&NAMES[c[1]]){s='<b>'+esc(cap(NAMES[c[1]][1]))+'</b>'+(turns(c[1])?' facing '+FACING[c[2]]:'')+' on ';}
s+='<b>'+esc(s?FNAMES[c[0]]:cap(FNAMES[c[0]]||'floor'))+'</b>';if(dk(1,hk))s+=' &middot; deck above';if(dk(-1,hk))s+=' &middot; hold below';h.innerHTML=s;}
cv.oncontextmenu=function(){return false;};
cv.onmousedown=function(e){var p=pos(e);if(e.button==1){pan=[e.clientX,e.clientY,vx,vy];e.preventDefault();return;}
begin();down=[p[0],p[1],e.button==2,key(p[0],p[1])];hov=p;if(!box)at(p[0],p[1],down[2]);draw();};
cv.onmousemove=function(e){var p=pos(e);if(pan)return;var moved=!hov||hov[0]!=p[0]||hov[1]!=p[1];hov=p;if(!moved)return;tell();
if(down&&!box){var k=key(p[0],p[1]);if(k!=down[3]&&!(NAMES[t]&&NAMES[t][4]&&!down[2])){down[3]=k;at(p[0],p[1],down[2]);}}draw();};
cv.onmouseleave=function(){if(down)return;hov=null;tell();draw();};
document.onmousemove=function(e){if(!pan)return;vx=pan[2]-(e.clientX-pan[0]);vy=pan[3]-(e.clientY-pan[1]);fit='';clampView();mark();draw();};
document.onmouseup=function(e){if(pan){pan=null;draw();return;}if(!down)return;
if(box){var p=pos(e),x0=Math.min(down[0],p[0]),x1=Math.max(down[0],p[0]),y0=Math.min(down[1],p[1]),y1=Math.max(down[1],p[1]);
for(var y=Math.max(0,y0);y<=Math.min(N-1,y1);y++)for(var x=Math.max(0,x0);x<=Math.min(N-1,x1);x++)at(x,y,down[2]);}
down=null;commit();tell();draw();};
cv.addEventListener('wheel',function(e){e.preventDefault();var p=pos(e);zoom(e.deltaY<0?1:-1,p[2],p[3]);},{passive:false});
document.onkeydown=function(e){var tag=(e.target&&e.target.tagName)||'';if(tag=='INPUT'||tag=='SELECT')return;var k=(e.key||'').toLowerCase();
if(e.ctrlKey&&k=='z'){e.preventDefault();if(e.shiftKey)redo();else undo();}else if(e.ctrlKey&&k=='y'){e.preventDefault();redo();}
else if(k=='r'&&!e.ctrlKey){turn();}};

// ---- Talking to the server: it reckons every figure ----
function status(){var s=$('st');s.title=note;if(note){s.className=noteBad?'bad':'';s.innerHTML=esc(note);}else if(rev!=savedRev){s.className='dirty';s.innerHTML='&#9679; Unsaved changes';}else{s.className='';s.innerHTML='';}}
function say(s,bad){note=s;noteBad=!!bad;status();}
function code(){var out=[],more=[],plain=true,k,l,c;for(k in cells){c=cells[k];out.push(k+','+c[0]+','+(c[1]||'-')+','+c[2]+','+(dk(1,k)?1:0));}
for(l in decks)for(k in decks[l]){c=decks[l][k];more.push(l+','+k+','+(c[0]||'-')+','+c[1]);if(l!='1'||c[0])plain=false;}
return plain?'C13SHIP/1/ship/'+out.join(';'):'C13SHIP/2/ship/'+out.join(';')+'/'+more.join(';');}
function go(q){window.location='byond://?src='+REF+'&'+q;}
function changed(){rev++;note='';status();preview();}
function preview(){if(timer)clearTimeout(timer);timer=setTimeout(function(){timer=null;send('preview');},600);}
function waiting(){return busy&&new Date().getTime()-busy<5000;}
function send(m){if(waiting()){if(m!='preview')say('Wait a moment...');else preview();return;}var p=code();parts=[];for(var j=0;j<p.length;j+=PART)parts.push(p.substring(j,j+PART));if(!parts.length)parts.push('');
busy=new Date().getTime();if(m!='preview'){sendRev=rev;say('Saving...');}go('ship=begin&n='+parts.length+'&mode='+m+'&name='+encodeURIComponent($('nm').value));}
function shipAck(n){n=parseInt(n,10);if(!parts)return;if(n<parts.length){go('ship=part&i='+n+'&d='+encodeURIComponent(parts[n]));return;}parts=null;go('ship=end');}
function txt(s){s=(s+'').replace(/\+/g,' ');try{return decodeURIComponent(s);}catch(e){return s;}}
function row(a,b){return '<tr><td>'+a+'</td><td>'+b+'</td></tr>';}
function figures(F){var h='<table>',i,over=F.tiles>F.max_tiles,decks=F.tiles+F.upper;
h+=row('Size','<b>'+esc(cap(F['class']))+'</b> &middot; '+F.tiles+' of '+F.max_tiles+' hull tiles<div class=\'bar'+(over?' over':'')+'\'><i style=\'width:'+Math.min(100,F.tiles*100/F.max_tiles)+'%\'></i></div>');
var dl=[];for(i=0;i<F.decks.length;i++)dl.push(F.decks[i][1]+' of '+esc(F.decks[i][0]));
h+=row('Decks',F.upper?dl.join(' &middot; ')+' &middot; '+decks+' of '+F.max_deck+' tiles in all':'Main deck only');
if(F.tiles){var c='';for(i=0;i<F.costs.length;i++)c+='<span class=\'chip\'>'+esc(F.costs[i])+'</span>';h+=row('Cost',c||'nothing');
var d=[];for(i=0;i<F.drives.length;i++)d.push(esc(F.drives[i][0])+' <b>'+esc(F.drives[i][1])+'</b>');
h+=row('Speed',d.length?d.join(' &middot; '):'<b>No propulsion</b>: fit masts, rowing benches or an engine to make way');
if(F.ballast)h+=row('Ballast','Wants about '+F.ballast+' more tiles of weight low in her, or she sails crank');
h+=row('Sides',F.gunwales?F.gunwales+' gunwale'+(F.gunwales==1?'':'s')+' along her open edges, in her cost':(F.tiles>SMALL?'Closed all round':'Open: small craft need no gunwales'));}
// What she will do (ship_figures.dm): rows of [label, value, hint], numbers lit.
var P=F.figures||[],v;for(i=0;i<P.length;i++){v=esc(P[i][1]).replace(/(\d[\d.]*)/g,'<b>$1</b>');h+='<tr class=\'pf\' title=\''+esc(P[i][2]||'').replace(/'/g,'&#39;')+'\'><td>'+esc(P[i][0])+'</td><td>'+v+'</td></tr>';}
h+='</table>';
$('fig').innerHTML=h;checks(F);}
// ---- The checks: what stops her being built, what to look at, and advice ----
function several(n,one){return n+' '+one+(n==1?'':'s');}
function where(i){var f=CHK[i],on=f.deck?' of the '+LV[f.deck][0]:' on the sheet';return i==pin?'&#9679; lit'+on:'&#9675; '+several(f.cells.length,'tile')+on;}
function markChecks(){var b=$('chk').getElementsByTagName('button'),j,f,w;for(j=0;j<b.length;j++){f=CHK[j];b[j].className='ck '+f.level+(f.cells.length||f.part?' has':'')+(j==pin?' pin':'')+(j==lit?' lit':'');w=b[j].getElementsByTagName('span')[2];if(w)w.innerHTML=where(j);}}
function light(i){lit=i;markChecks();part();draw();}
function seen(f){for(var i=0;i<f.cells.length;i++){var p=f.cells[i].split(','),px=sx(+p[0]),py=sy(+p[1]);if(px<0||py<0||px+Z>cv.width||py+Z>cv.height)return false;}return true;}
function keep(i){pin=pin==i?-1:i;var f=CHK[pin];if(f&&f.cells.length&&(f.deck||0)!=lv)level(f.deck||0);if(f&&f.cells.length&&!seen(f)){fit='ship';applyFit();if(!seen(f)){fit='sheet';applyFit();}mark();}markChecks();part();draw();}
function showChecks(){var h='',i,f,n=[0,0,0];for(i=0;i<CHK.length;i++)n[CHK[i].level=='error'?0:(CHK[i].level=='warning'?1:2)]++;
if(n[0])h+='<div class=\'note bad\' style=\'margin-top:0\'><b>Not ready to build.</b> '+several(n[0],'thing')+' to fix first.</div>';
else h+='<div class=\'note ok\' style=\'margin-top:0\'><b>Ready to build.</b> As drawn she can be built and commissioned.'+(n[1]?'<div class=\'also\'>'+several(n[1],'warning')+' below will not stop the build, but read '+(n[1]==1?'it':'them')+' first.</div>':'')+'</div>';
for(i=0;i<CHK.length;i++){f=CHK[i];var L=f.level,has=f.cells.length||f.part;
h+='<button class=\'ck '+L+(has?' has':'')+(i==pin?' pin':'')+'\' id=\'ck_'+i+'\''+(has?' title=\'Click to keep it lit on the sheet; click again to let go\'':'')+'><span class=\'tag\'>'+LEVEL[L][0]+'</span><span class=\'tx\'>'+esc(f.text)+(f.cells.length?'<span class=\'wh\'>'+where(i)+'</span>':'')+'</span></button>';}
var c=$('chk');c.innerHTML=h;var p=[];if(n[0])p.push(n[0]+' to fix');if(n[1])p.push(several(n[1],'warning'));if(n[2])p.push(several(n[2],'note'));$('chkn').innerHTML=p.join(' &middot; ');
var b=c.getElementsByTagName('button');for(i=0;i<b.length;i++)(function(i){b[i].onmouseenter=b[i].onfocus=function(){light(i);};b[i].onmouseleave=b[i].onblur=function(){if(lit==i)light(-1);};b[i].onclick=function(){keep(i);};})(i);}
function checks(F){var was=CHK[pin]?CHK[pin].text:null,i,L=F.checks;
if(!L){L=[];for(i=0;i<F.problems.length;i++)L.push({level:'error',text:F.problems[i]});}
CHK=[];lit=-1;pin=-1;for(i=0;i<L.length;i++){CHK.push({level:LEVEL[L[i].level]?L[i].level:'note',text:L[i].text||'',cells:L[i].cells||[],part:L[i].part||'',deck:L[i].deck||0});if(was!==null&&CHK[i].text==was)pin=i;}
if(!F.tiles){CHK=[];pin=-1;$('chkn').innerHTML='';$('chk').innerHTML='<div class=\'note\' style=\'margin-top:0\'>'+esc(F.problems[0]||'Nothing is drawn yet.')+'</div>';}else showChecks();
part();draw();}
function shipStats(s){busy=0;s=txt(s);var F=null;try{F=JSON.parse(s);}catch(e){}if(F)figures(F);else $('fig').innerHTML=s;}
function shipStatus(s){busy=0;s=txt(s);if(s=='Saved on the sheet.')return;if(s)say(s,true);else if(note=='Saving...'||note=='Wait a moment...')say('');}
function shipSaved(){busy=0;savedRev=sendRev;say(rev==savedRev?'Saved on the sheet.':'');}

// ---- Setting up ----
$('f_1').onclick=function(){face(1);};$('f_4').onclick=function(){face(4);};$('f_2').onclick=function(){face(2);};$('f_8').onclick=function(){face(8);};
$('m_free').onclick=function(){box=false;mark();};$('m_box').onclick=function(){box=true;mark();};
$('m_on').onclick=function(){mirror=true;mark();draw();};$('m_off').onclick=function(){mirror=false;mark();draw();};
$('z_sheet').onclick=function(){setFit('sheet');};$('z_ship').onclick=function(){setFit('ship');};
$('z_in').onclick=function(){zoom(1,cv.width/2,cv.height/2);};$('z_out').onclick=function(){zoom(-1,cv.width/2,cv.height/2);};
$('b_undo').onclick=undo;$('b_redo').onclick=redo;$('b_clear').onclick=clearAll;$('save').onclick=function(){send('save');};$('b_export').onclick=function(){send('export');};$('b_import').onclick=function(){go('ship=import');};
$('mk').onclick=function(){draw();};$('ex').onchange=loadExample;$('nm').oninput=function(){changed();};
(function(){var s=$('ex');for(var i=0;i<EXAMPLES.length;i++){var o=document.createElement('option');o.value=i;o.appendChild(document.createTextNode(cap(EXAMPLES[i][0])));s.appendChild(o);}})();
$('nm').value=DATA.NAME;load(DATA.START,DATA.START_DECKS);levels();deckKey();markKey();palette();mark();part();tell();resize();window.onresize=resize;
</script></body></html>
"}

/// Tells the designer window of user that change n was accepted.
/proc/ship_designer_ack(mob/user, n)
	design_window_call(user, SHIP_DESIGNER_WINDOW, "shipAck", "[n]")

/// Shows status text in the designer window of user.
/proc/ship_designer_status(mob/user, text)
	design_window_call(user, SHIP_DESIGNER_WINDOW, "shipStatus", text)

// The figures go as fields (summary_data()); the window lays them out.
/// Sends the summary statistics of draught D to the designer window of user.
/proc/ship_designer_stats(mob/user, datum/ship_draught/D)
	design_window_call(user, SHIP_DESIGNER_WINDOW, "shipStats", json_encode(D.summary_data()))

// Tells the window its drawing is the one on the sheet now.
/// Tells the designer window of user that the draught was saved.
/proc/ship_designer_saved(mob/user)
	design_window_call(user, SHIP_DESIGNER_WINDOW, "shipSaved")

/obj/item/ship_draught/Topic(href, list/href_list)
	var/mob/living/human/H = usr
	var/list/open = ship_designers()
	if (href_list["close"])
		if (H && open[H] == src)
			open -= H
		upload_parts = null
		return
	if (!href_list["ship"])
		return ..()
	if (!istype(H) || open[H] != src)
		return
	if (!ship_designer_can_draw(H, src))
		ship_designer_status(H, "Hold the sheet and a pen or pencil to draw on it.")
		return
	// Import and Export work the same in every designer (naval/draught_kinds.dm).
	if (href_list["ship"] == "import")
		upload_parts = null
		src.draught_import_in_window(H, SHIP_DESIGNER_WINDOW)
		return
	switch (href_list["ship"])
		if ("begin")
			var/n = text2num(href_list["n"])
			var/max_parts = CEILING(DESIGN_CODE_SHIP_MAX / SHIP_DESIGNER_PART, 1)
			if (!isnum(n) || n < 1 || n > max_parts || n != round(n) || !(href_list["mode"] in list("preview", "save", "export")))
				ship_designer_status(H, "The drawing could not be sent.")
				return
			upload_parts = list()
			upload_count = n
			upload_mode = href_list["mode"]
			upload_name = href_list["name"]
			ship_designer_ack(H, 0)
		if ("part")
			var/i = text2num(href_list["i"])
			var/d = href_list["d"]
			if (!upload_parts || !isnum(i) || i != upload_parts.len || i >= upload_count || !istext(d) || length(d) > SHIP_DESIGNER_PART)
				upload_parts = null
				ship_designer_status(H, "The drawing could not be sent.")
				return
			upload_parts += d
			ship_designer_ack(H, i + 1)
		if ("end")
			var/list/got = upload_parts
			upload_parts = null
			if (!got || got.len != upload_count)
				ship_designer_status(H, "The drawing could not be sent.")
				return
			var/export = upload_mode == "export"
			var/result = accept_drawing(H, jointext(got, ""), upload_name, export || upload_mode == "save")
			if (!isnull(result))
				ship_designer_status(H, result)
			if (export && result == "Saved on the sheet.")
				src.draught_export(H, ship_draught_clean_name(upload_name))

// Reads a drawing sent from the window. A preview answers with the summary;
// a save keeps it on the sheet. Returns a status line, or null when the
// summary alone answers.
/// Accepts a drawing code from H's designer window, saving it under new_name or only previewing it.
/obj/item/ship_draught/proc/accept_drawing(mob/living/human/H, code, new_name, save)
	// Too soon after the last summary: the window only needs to know it may
	// send again.
	if (!save)
		if (!isnull(last_preview) && world.time < last_preview + SHIP_DESIGNER_PREVIEW_GAP)
			return ""
		last_preview = world.time
	// An empty sheet sends no tiles: "C13SHIP/1/ship/".
	var/datum/ship_draught/D = ship_draught_from_code(code)
	if (!D)
		return "The drawing could not be read. It may be too big for one sheet."
	D.name = ship_draught_clean_name(new_name)
	ship_designer_stats(H, D)
	if (save)
		take(D)
		on_saved(H)
		qdel(D)
		ship_designer_saved(H)
		return "Saved on the sheet."
	qdel(D)
	return null

#undef SHIP_DESIGNER_WINDOW
#undef SHIP_DESIGNER_PART
#undef SHIP_DESIGNER_PREVIEW_GAP
