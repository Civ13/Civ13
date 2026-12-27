// ============================================================
// The underwater base designer (underwater bases step 3)
// ------------------------------------------------------------
// Hold a blank ship's draught (or a base plan) and a pen or pencil and
// choose to draw an underwater base: a window shows the plan's grid of
// slots, north to the top. A module is picked from the palette and clicked
// or dragged onto a slot; the eraser (or a right-click) clears a slot to
// open seabed. Docked modules show the hatch they share, each airlock's
// outer hatch is ringed on the wall that faces the sea with the slot beyond
// it marked as open sea, and the hull rating - the deepest sea zone she is
// built for (habitat_water.dm) - is picked beside the palette.
//
// It is the station designer (station_designer.dm) with no keel: every
// change goes to the server, which reads it as a design code and answers
// with the plan's own figures, outer hatches and checks, so the window never
// disagrees with the sheet. Save keeps the drawing on the sheet. The Module
// panel says what the picked (or pointed at) module is, what it is for and
// how to get it (DATA.HELP); the Checks panel lists the findings and rings
// their slots.
//
// A slot is drawn in layers: a rim of hull, the floor inside it and the
// module's own furniture standing on that. A base's modules are a station's
// habitat modules, so the pictures are the station designer's
// (icons/station_designer/), with the moon pool's own cut from the game's
// DMIs by scripts/build_seabase_designer_icons.py. They are sent with
// browse_rsc. A key with no picture shows as its letter.
//
// The page is seabase_designer_page() with one block of data at @@DATA@@:
//   REF       this designer's ref, for the window's links
//   SIDE      the slots of the grid each way
//   MAX       the most modules a plan may hold
//   PIECES    list(key, name)
//   ZONES     the hull ratings: list(zone, name), shallowest first
//   START     the plan: list(name, rating, list(list(col, row, key), ...))
//   EXAMPLES  ready-made plans in the same form
//   PICS      the pictures the server sends: "hull", "mod_C", "mod_M" ...
//             each as "sead_<name>.png" (seabase_designer_sprites())
//   HELP      the part book: key -> list(what, use, how)
// The window sends ?src=REF;seabase=preview|save|export|import;code=<C13SEABASE code>;name=<name>
// and the server answers with seabasePlan(json of seabase_designer_answer())
// and seabaseStatus(text).
// ============================================================

#define SEABASE_DESIGNER_WINDOW "seabase_designer"
#define SEABASE_DESIGNER_PREVIEW_GAP 3 // deciseconds between answers per drawer
#define SEABASE_DESIGNER_BUNKS 2 // bunks in a quarters module (habitat_furnish)

// mob -> /datum/seabase_designer. A proc with a static list, not a global:
// the world's global init proc has no room for more.
/// Returns the static list of open seabase designer sessions.
/proc/seabase_designers()
	var/static/list/open
	if (!open)
		open = list()
	return open

// Picture name -> its picture, sent in-game under the shared "stad_<name>.png"
// cache prefix (or "sead_<name>.png" outside the game). The hull, floor, hatch
// and shared modules are the station designer's; the moon pool is cut by
// scripts/build_seabase_designer_icons.py.
/// Returns the static table of sprites used by the seabase designer pieces.
/proc/seabase_designer_sprites()
	var/static/list/table
	if (!table)
		table = list(
		"hull" = 'icons/station_designer/hull.png',
		"floor" = 'icons/station_designer/floor.png',
		"hatch" = 'icons/station_designer/hatch.png',
		"mod_C" = 'icons/station_designer/mod_C.png',
		"mod_Q" = 'icons/station_designer/mod_Q.png',
		"mod_G" = 'icons/station_designer/mod_G.png',
		"mod_W" = 'icons/station_designer/mod_W.png',
		"mod_S" = 'icons/station_designer/mod_S.png',
		"mod_M" = 'icons/seabase_designer/mod_M.png',
		"mod_A" = 'icons/station_designer/mod_A.png',
		)
	return table

/datum/seabase_designer
	var/mob/living/human/drawer = null
	var/obj/item/ship_draught/sheet = null
	var/last_preview = null

/datum/seabase_designer/Destroy()
	var/list/open = seabase_designers()
	if (drawer && open[drawer] == src)
		open -= drawer
	drawer = null
	sheet = null
	return ..()

/// Opens the seabase designer on this sheet for H, if they can draw on it.
/obj/item/ship_draught/proc/open_seabase_designer(mob/living/human/H)
	if (!ship_designer_can_draw(H, src))
		to_chat(H, SPAN_WARNING("Hold the sheet and a pen or pencil to draw on it."))
		return
	if (draught_code && !seabase_plan_kind())
		to_chat(H, SPAN_WARNING("The sheet already holds another drawing."))
		return
	var/datum/seabase_plan/D = seabase_plan()
	if (open_design_planner_tgui(H, "SEABASE", D))
		if (D)
			qdel(D)
		return
	var/list/open = seabase_designers()
	var/datum/seabase_designer/old = open[H]
	if (old)
		qdel(old)
	var/datum/seabase_designer/A = new
	A.drawer = H
	A.sheet = src
	open[H] = A
	if (!D)
		var/list/examples = seabase_plan_examples()
		D = examples[1]
		examples -= D
		for (var/datum/E in examples)
			qdel(E)
		D.name = "underwater base"
	habitat_designer_send_sprites(H, seabase_designer_sprites())
	show_browse(H, seabase_designer_html(A, D), "window=[SEABASE_DESIGNER_WINDOW];size=1120x720")
	onclose(H, SEABASE_DESIGNER_WINDOW, A)
	seabase_designer_stats(H, D)
	qdel(D)

// A plan for the window: list(name, rating, list(list(col, row, key), ...)),
// the slots north row first.
/// Returns the grid sheet of piece slots for seabase plan D.
/proc/seabase_designer_sheet(datum/seabase_plan/D)
	var/list/slots = list()
	for (var/row = 1, row <= STATION_PLAN_SIDE, row++)
		for (var/col = 1, col <= STATION_PLAN_SIDE, col++)
			var/key = D.piece(col, row)
			if (key)
				slots += list(list(col, row, key))
	return list(D.name, D.hull_rating, slots)

/// Returns the data object sent to the seabase designer page for session A and plan D, including the piece table.
/proc/seabase_designer_data(datum/seabase_designer/A, datum/seabase_plan/D)
	var/list/pieces = list()
	var/list/piece_table = seabase_plan_pieces()
	for (var/key in piece_table)
		pieces += list(list(key, piece_table[key]["name"]))
	var/list/zones = list()
	for (var/zone = SEA_ZONE_SHELF, zone <= SEA_ZONE_ABYSS, zone++)
		zones += list(list(zone, sea_zone_name(zone)))
	var/list/examples = list()
	for (var/datum/seabase_plan/E in seabase_plan_examples())
		examples += list(seabase_designer_sheet(E))
		qdel(E)
	var/list/pics = list()
	for (var/key in seabase_designer_sprites())
		pics += key
	return list(
		"REF" = A ? "\ref[A]" : "",
		"SIDE" = STATION_PLAN_SIDE,
		"MAX" = STATION_PLAN_MAX_MODULES,
		"PIECES" = pieces,
		"ZONES" = zones,
		"START" = seabase_designer_sheet(D),
		"EXAMPLES" = examples,
		"PICS" = pics,
		"PREFIX" = A ? "stad_" : "sead_",
		"HELP" = design_part_help_for("seabase_plan"),
	)

/// Returns the designer page HTML with the data for session A and plan D filled in.
/proc/seabase_designer_html(datum/seabase_designer/A, datum/seabase_plan/D)
	var/list/halves = splittext(seabase_designer_page(), "@@DATA@@")
	return halves[1] + json_encode(seabase_designer_data(A, D)) + halves[2]

// The airlocks' outer hatches for the window: list(list(col, row, east,
// south), ...) for each airlock docked to exactly one module, east and south
// being the step (-1, 0 or 1) from the airlock to the sea its outer hatch
// faces. An airlock docked to none or to several has no outer hatch to draw
// (the checks say so).
/// Returns the list of outer docking locks and their facing for seabase plan D.
/proc/seabase_designer_locks(datum/seabase_plan/D)
	. = list()
	for (var/at in D.piece_cells("A"))
		var/facing = D.outer_dir(at)
		if (!facing)
			continue
		var/list/xy = splittext(at, ",")
		. += list(list(text2num(xy[1]), text2num(xy[2]), facing == EAST ? 1 : (facing == WEST ? -1 : 0), facing == SOUTH ? 1 : (facing == NORTH ? -1 : 0)))

// What the window is told of a plan: its figures, its airlocks' outer
// hatches and its findings.
/// Returns the summary for plan D shown in the designer: costs, design report and quarters.
/proc/seabase_designer_answer(datum/seabase_plan/D)
	var/list/C = D.costs()
	var/datum/design_report/R = D.check_design()
	var/list/quarters = D.piece_cells("Q")
	. = list(
		"count" = D.module_count(),
		"max" = STATION_PLAN_MAX_MODULES,
		"bunks" = quarters.len * SEABASE_DESIGNER_BUNKS,
		"rating" = D.hull_rating,
		"zone" = sea_zone_name(D.hull_rating),
		"steel" = C["steel"],
		"cost" = D.costs_text(),
		"locks" = seabase_designer_locks(D),
		"checks" = R.data(),
	)
	qdel(R)

/// Sends a status message text to the seabase designer window of user.
/proc/seabase_designer_status(mob/user, text)
	design_window_call(user, SEABASE_DESIGNER_WINDOW, "seabaseStatus", text)

/// Sends the stats of seabase plan D to the seabase designer window of user.
/proc/seabase_designer_stats(mob/user, datum/seabase_plan/D)
	design_window_call(user, SEABASE_DESIGNER_WINDOW, "seabasePlan", json_encode(seabase_designer_answer(D)))

/datum/seabase_designer/Topic(href, list/href_list)
	var/mob/living/human/H = usr
	if (href_list["close"])
		if (H == drawer)
			qdel(src)
		return
	if (!href_list["seabase"] || H != drawer || seabase_designers()[H] != src)
		return
	if (!ship_designer_can_draw(H, sheet))
		seabase_designer_status(H, "Hold the sheet and a pen or pencil to draw on it.")
		return
	// Import and Export work the same in every designer (naval/draught_kinds.dm).
	if (href_list["seabase"] == "import")
		sheet.draught_import_in_window(H, SEABASE_DESIGNER_WINDOW)
		return
	if (sheet.draught_code && !sheet.seabase_plan_kind())
		seabase_designer_status(H, "The sheet already holds another drawing.")
		return
	var/export = href_list["seabase"] == "export"
	var/save = export || href_list["seabase"] == "save"
	if (!save)
		if (!isnull(last_preview) && world.time < last_preview + SEABASE_DESIGNER_PREVIEW_GAP)
			return
		last_preview = world.time
	// seabase_plan_from_code() refuses a hull rating that is no sea zone, a
	// slot off the grid, a key that is no module, a slot written twice and
	// more modules than a plan holds.
	var/code = href_list["code"]
	if (!istext(code) || length(code) > DESIGN_CODE_SEABASE_MAX)
		seabase_designer_status(H, "The drawing could not be read.")
		return
	var/datum/seabase_plan/D = seabase_plan_from_code(code)
	if (!D)
		seabase_designer_status(H, "The drawing could not be read.")
		return
	D.name = seabase_plan_clean_name(href_list["name"])
	seabase_designer_stats(H, D)
	if (save)
		sheet.take_seabase(D)
		sheet.on_saved(H)
		seabase_designer_status(H, "Saved on the sheet.")
		if (export)
			sheet.draught_export(H, D.name)
	qdel(D)

// Plain ES5 for the embedded browser. One @@DATA@@ (via habitat_designer_page()).
/// Returns the HTML page source of the seabase designer.
/proc/seabase_designer_page()
	var/extra_css = @{"#g{background:#08161f}
.t.none{border:1px dashed #1c3442}
.t.sea{background:#0d1c26;border:1px dashed #7fb0d0}
.t.sea i{position:absolute;left:0;right:0;bottom:1px;text-align:center;font-style:normal;font-size:9px;letter-spacing:1px;text-transform:uppercase;color:#7fb0d0}
.t.sea .ar{position:absolute;left:0;right:0;top:9px;text-align:center;font-size:26px;line-height:30px;font-weight:normal;color:#7fb0d0;opacity:0.9}
.rt{display:flex;margin-bottom:2px}
.rt button{flex:1 1 0;padding:4px 0;margin-right:3px;white-space:nowrap}
.rt button:last-child{margin-right:0}
.pal button .ic.x{background:#08161f}
#part{height:164px}
"}
	var/side_top = "<div class='ph'>Hull rating <span class='hint'>- the deepest water she is built for</span></div><div class='rt' id='rt'></div>\n"
	var/hints = @{"<div class='hint' style='margin-top:7px'>Click or drag over slots to draw with the picked module. Right-click clears a slot. A base has one command module: drawing it again moves it.</div>
<div class='hint' style='margin-top:6px'>Divers need a way in: a moon pool, or an airlock docked to exactly one module, so its outer hatch (ringed in blue) faces the open sea.</div>
<div class='hint' style='margin-top:6px'>On seabed deeper than her hull rating she leaks until she floods. Every zone past the shelf costs more steel for each module.</div>
"}
	var/script_body = @{"var TOPIC='seabase',SINGLE='C',ERASER_HINT='open seabed',ZONES=DATA.ZONES||[],T=64,OUT=[],RATING=1;
var VERDICT=['Not ready to build.','Ready to build.','As drawn she can be built on the seabed.','her being built'];
var HAS={C:'air, pump, supplies',Q:'two bunks',G:'two trays',W:'a workbench',S:'two crates',M:'a well to the sea',A:'a lock-out'};
var light=light2d,where=where2d,keep=keep2d;
function key(c,r){return c+','+r;}
function inGrid(c,r){return whole(c,SIDE)&&whole(r,SIDE);}
function zone(z){return row(ZONES,z);}
function load(sheet){var i,t;$('nm').value=sheet[0];RATING=zone(+sheet[1])?+sheet[1]:1;cells={};for(i=0;i<sheet[2].length;i++){t=sheet[2][i];if(inGrid(+t[0],+t[1])&&row(PIECES,t[2]))cells[key(t[0],t[1])]=t[2];}}
function snap(){var o={},k;for(k in cells)o[k]=cells[k];return {c:o,r:RATING};}
function back(s){cells=s.c;RATING=s.r;}
function undo(){if(!hist.length){status('Nothing to undo.');return;}fut.push(snap());back(hist.pop());status('');OUT=[];rating();draw();changed();}
function redo(){if(!fut.length){status('Nothing to redo.');return;}hist.push(snap());back(fut.pop());status('');OUT=[];rating();draw();changed();}
function count(){var n=0,k;for(k in cells)n++;return n;}
function apply(c,r,right,drag){var at=key(c,r),was=cells[at]||'',k=right?'x':cur,before,o;if(!inGrid(c,r))return;if(!drag)status('');
if(k=='x'){if(!was)return;before=snap();delete cells[at];}
else{if(was==k||!row(PIECES,k))return;
if(!was&&count()>=MAX){status('A base is founded with '+MAX+' modules at most. Add more on the seabed with module kits.');return;}
before=snap();
if(k=='C')for(o in cells)if(cells[o]==k)delete cells[o];
cells[at]=k;}
if(!(drag&&stroked))push(before);stroked=true;
OUT=[];draw();changed();}
function loadExample(){var i=$('ex').value;if(i==='')return;push();load(EXAMPLES[+i]);status('');OUT=[];rating();draw();changed();}
function rate(z){if(z==RATING||!zone(z))return;push();RATING=z;status('');rating();changed();}
function rating(){var h='',i;for(i=0;i<ZONES.length;i++)h+='<button'+(ZONES[i][0]==RATING?' class="on"':'')+' onclick="rate('+(+ZONES[i][0])+')" title="Build her hull for '+esc(ZONES[i][1])+'">'+esc(cap(ZONES[i][1]))+'</button>';$('rt').innerHTML=h;}
function seaAt(c,r){for(var i=0;i<OUT.length;i++)if(OUT[i][0]+OUT[i][2]==c&&OUT[i][1]+OUT[i][3]==r)return OUT[i];return null;}
function outAt(c,r){for(var i=0;i<OUT.length;i++)if(OUT[i][0]==c&&OUT[i][1]==r)return OUT[i];return null;}
function arrow(o){return o[2]>0?'&#8594;':(o[2]<0?'&#8592;':(o[3]>0?'&#8595;':'&#8593;'));}
function facing(o){return o[2]>0?'east':(o[2]<0?'west':(o[3]>0?'south':'north'));}
function tile(c,r){var k=cells[key(c,r)],sw=seaAt(c,r),ow,x=(c-1)*T,y=(r-1)*T,st='left:'+x+'px;top:'+y+'px;width:'+T+'px;height:'+T+'px;',h='',s,cls='t',what;
if(k){s=src('hull');if(s)st+='background-image:url('+s+');';
h+='<span class="fl" style="'+floorCss()+'"></span>';s=src('mod_'+k);
h+=s?'<img class="pic p" src="'+s+'" alt="'+esc(k)+'" data-c="chip pl" onerror="noPic(this)">':'<span class="chip pl">'+esc(k)+'</span>';
h+='<span class="k">'+esc(k)+'</span>';ow=outAt(c,r);what=nameOf(k)+(ow?', its outer hatch facing '+facing(ow):'');}
else if(sw){cls+=' sea';h+='<b class="ar">'+arrow(sw)+'</b><i>sea</i>';what='open sea beyond an airlock\'s outer hatch: divers come and go this way';}
else{cls+=' none';what='open seabed';}
h+='<span class="ring"></span>';
return '<div class="'+cls+'" id="c_'+c+'_'+r+'" style="'+st+'" title="'+esc(cap(what))+'" onmousedown="down('+c+','+r+',event)" onmouseover="over('+c+','+r+',event)" oncontextmenu="apply('+c+','+r+',1,0);return false;">'+h+'</div>';}
function hatches(){var h='',r,c,s=src('hatch'),st=s?'background-image:url('+s+');':'';
for(r=1;r<=SIDE;r++)for(c=1;c<=SIDE;c++){if(!cells[key(c,r)])continue;
if(cells[key(c+1,r)])h+='<span class="hx" style="left:'+(c*T)+'px;top:'+((r-0.5)*T)+'px;'+st+'"></span>';
if(cells[key(c,r+1)])h+='<span class="hx" style="left:'+((c-0.5)*T)+'px;top:'+(r*T)+'px;'+st+'"></span>';}
for(r=0;r<OUT.length;r++){c=OUT[r];if(cells[key(c[0],c[1])]!='A')continue;h+='<span class="hx out" style="left:'+((c[0]-0.5+c[2]*0.5)*T-c[2]*10)+'px;top:'+((c[1]-0.5+c[3]*0.5)*T-c[3]*10)+'px;'+st+'"></span>';}
return h;}
function draw(){var g=$('g'),h='',r,c;
g.style.width=(SIDE*T)+'px';g.style.height=(SIDE*T)+'px';
for(r=1;r<=SIDE;r++)for(c=1;c<=SIDE;c++)h+=tile(c,r);g.innerHTML=h+hatches();
$('dims').innerHTML=several(count(),'module')+', '+MAX+' at most';light();}
function code(){var nm=$('nm').value.replace(/[\/;,]/g,' ').replace(/^\s+|\s+$/g,'').replace(/ /g,'_'),t=[],r,c,k;if(!nm)nm='underwater_base';
for(r=1;r<=SIDE;r++)for(c=1;c<=SIDE;c++){k=cells[key(c,r)];if(k)t.push(c+','+r+','+k);}
return 'C13SEABASE/1/'+nm+'/'+RATING+'/'+t.join(';');}
function seabaseStatus(t){status(t);}
function seabasePlan(s){var A=parse(s),o,i,k,z;if(!A)return;
OUT=[];if(A.locks)for(i=0;i<A.locks.length;i++){k=A.locks[i];if(inGrid(+k[0],+k[1])&&Math.abs(+k[2])+Math.abs(+k[3])==1)OUT.push([+k[0],+k[1],+k[2],+k[3]]);}
z=zone(+A.rating);
o='<div class="fg"><div><b'+(A.count>A.max?' class="bad"':'')+'>'+(+A.count)+'</b><span>modules of '+(+A.max)+'</span></div><div><b>'+(+A.bunks)+'</b><span>bunks</span></div><div><b>'+(+A.rating)+' of '+ZONES.length+'</b><span>hull rating</span></div><div><b>'+(+A.steel)+'</b><span>steel</span></div></div>';
o+='<div><span class="hint">Cost</span> &nbsp;Building her takes <b>'+esc(A.cost)+'</b>.</div>';
$('stats').innerHTML=o;$('figk').innerHTML='hull built for '+esc(z?z[1]:A.zone);
draw();checks(A.checks||[]);}
function peekWhy(tag){return tag=='o'?'its outer hatch opens on this slot':'on the plan';}
function peekCell(c,r){var v=cells[key(c,r)];return v?'c'+v:(seaAt(c,r)?'oA':null);}
boot(rating);
"}
	return habitat_designer_page("Base plan", extra_css, "Base plan", "", side_top, hints, script_body)

#undef SEABASE_DESIGNER_WINDOW
#undef SEABASE_DESIGNER_PREVIEW_GAP
#undef SEABASE_DESIGNER_BUNKS
