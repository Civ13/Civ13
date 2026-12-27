// Radar scope picture (Val, 2026-12-14): the radar station's contacts drawn
// on a dark map of the ground around the mast, as an air traffic controller
// sees them.
//
// Reading the scope of a running station (radar_station.dm) opens a window
// with the ground for RADAR_RANGE tiles around the mast (water, rock and
// roads only: buildings are not drawn), every runway and powered ILS
// localizer beam in that square, and each aircraft in the air with the track
// it has flown while on the scope. An aircraft with a transponder
// (aircraft_transponder.dm) is drawn by its heading with a data tag: its name,
// type, height and ground speed, green when it is ours. One without is a bare
// blip. The picture changes once a sweep.
//
// Cost: nothing runs unless someone has the window open, apart from one short
// track list per contact each sweep. The ground is sampled once when a scope
// is opened and kept for RADAR_TERRAIN_SWEEPS sweeps. The client draws
// everything on a canvas from one small JSON message a sweep. Nothing here
// is saved.
//
// In open space (space_traffic/traffic_contacts.dm) the picture covers
// scope_range() tiles, the ground is the hulls in it, a tag gives a craft's
// range and closing speed, and drifting rocks and satellites are marked.
// Docking corridors (docking_beacon.dm) take the place of runways and beams.

#define RADAR_TRACK_POINTS 24 // sweeps of track kept per contact (two minutes)
#define RADAR_TERRAIN_SWEEPS 120 // sweeps before the ground is sampled again (ten minutes)
#define RADAR_SCOPE_EDGE 640 // the most canvas pixels the picture is wide
#define RADAR_SCOPE_PX 5 // canvas pixels per tile, at most

/obj/structure/radar_station
	var/tmp/list/scope_viewers // humans with the scope window open
	var/tmp/list/scope_tracks // aircraft = flat list of the x, y it was seen at, oldest first
	var/tmp/list/scope_seen // aircraft = list(heading, high, transponder reply or null) as the last sweep saw it
	var/tmp/list/scope_terrain // list(terrain text, sweep it was sampled on, x, y, z of the mast then)
	var/tmp/sweep_count = 0

// Remembers where each contact is on this sweep. A contact that left the
// scope loses its track.
/// Adds this sweep's positions to the tracks of the given contacts.
/obj/structure/radar_station/proc/scope_record(list/contacts)
	sweep_count++
	var/turf/here = get_turf(src)
	var/list/old = scope_tracks
	scope_tracks = list()
	scope_seen = list()
	if (!here)
		return
	for (var/obj/structure/A in contacts)
		var/list/at = A.traffic_at()
		if (!at)
			continue
		var/list/track = old ? old[A] : null
		if (!track)
			track = list()
		track += round(at[1]) - here.x
		track += round(at[2]) - here.y
		if (track.len > RADAR_TRACK_POINTS * 2)
			track.Cut(1, track.len - RADAR_TRACK_POINTS * 2 + 1)
		scope_tracks[A] = track
		scope_seen[A] = list(A.traffic_heading(), A.traffic_high() ? 1 : 0, A.transponder_reply())

/// Returns how many tiles one cell of the picture's ground covers: 1, or more on the wide picture of open space.
/obj/structure/radar_station/proc/scope_step()
	return scope_range() > RADAR_RANGE * 2 ? 2 : 1

/// Returns how many cells of ground the picture has each way.
/obj/structure/radar_station/proc/scope_cells()
	return round(scope_range() * 2 / scope_step()) + 1

/// Returns how many canvas pixels the picture gives a tile.
/obj/structure/radar_station/proc/scope_pixels()
	return min(RADAR_SCOPE_PX, round(RADAR_SCOPE_EDGE / (scope_range() * 2 + 1), 0.5))

// The ground in the square the array covers, one cartography character per
// cell, rows from the south. Buildings and floors read as open ground. In open
// space the hulls are drawn and everything else is black.
/// Returns the terrain text of the scope's square, sampling it when it is stale.
/obj/structure/radar_station/proc/scope_terrain_text()
	var/turf/here = get_turf(src)
	if (!here)
		return ""
	if (scope_terrain && sweep_count - scope_terrain[2] < RADAR_TERRAIN_SWEEPS && scope_terrain[3] == here.x && scope_terrain[4] == here.y && scope_terrain[5] == here.z)
		return scope_terrain[1]
	var/list/chars = list()
	var/x0 = here.x
	var/y0 = here.y
	var/z0 = here.z
	var/reach = scope_range()
	var/step = scope_step()
	var/space = open_space_eva()
	for (var/y = y0 - reach, y <= y0 + reach, y += step)
		for (var/x = x0 - reach, x <= x0 + reach, x += step)
			var/turf/T = (x >= 1 && y >= 1) ? locate(x, y, z0) : null
			var/c = space ? space_terrain_char(T) : cartography_terrain(T)
			chars += c == "b" ? "d" : c
		CHECK_TICK
	scope_terrain = list(jointext(chars, ""), sweep_count, x0, y0, z0)
	return scope_terrain[1]

// Runways in or near the square, each as list(x1, y1, x2, y2, width, number):
// the far end and the threshold on the centreline, from the mast, and the
// number painted at the threshold. A strip gives one entry per landing heading.
/// Returns the runways the scope draws, in tiles from the mast.
/obj/structure/radar_station/proc/scope_runways()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/reach = scope_range()
	for (var/datum/ils_approach/runway/A in aircraft_runway_approaches())
		if (A.z != here.z)
			continue
		var/list/far_end = A.world_coords(1, 0)
		var/list/threshold = A.world_coords(A.length, 0)
		// Runways lie along the grid, so the strip crosses the square when their spans overlap.
		if (min(far_end[1], threshold[1]) > here.x + reach || max(far_end[1], threshold[1]) < here.x - reach)
			continue
		if (min(far_end[2], threshold[2]) > here.y + reach || max(far_end[2], threshold[2]) < here.y - reach)
			continue
		. += list(list(far_end[1] - here.x, far_end[2] - here.y, threshold[1] - here.x, threshold[2] - here.y, A.width, aircraft_runway_number(A.landing_dir())))

// Powered localizer beams that cross the square, each as
// list(x1, y1, x2, y2, name): the station and the far end of its beam.
// In open space, the corridors of the station's lit docking beacons.
/// Returns the ILS beams the scope draws, in tiles from the mast.
/obj/structure/radar_station/proc/scope_beams()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	if (open_space_eva())
		for (var/list/C in space_corridors(src))
			. += list(list(C[1] - here.x, C[2] - here.y, C[3] - here.x, C[4] - here.y, C[5]))
		return
	for (var/obj/structure/ils/localizer/L in ils_stations)
		if (QDELETED(L) || L.z != here.z || !L.ils_powered())
			continue
		if (!scope_near(L.x, L.y, ILS_APPROACH_RANGE))
			continue
		var/list/step = aircraft_dir_steps(L.dir)
		. += list(list(L.x - here.x, L.y - here.y, L.x + step[1] * ILS_APPROACH_RANGE - here.x, L.y + step[2] * ILS_APPROACH_RANGE - here.y, L.approach_name()))

/// Returns TRUE when x, y lies within the scope's square widened by margin tiles.
/obj/structure/radar_station/proc/scope_near(x, y, margin)
	var/turf/here = get_turf(src)
	var/reach = scope_range() + margin
	return here && abs(x - here.x) <= reach && abs(y - here.y) <= reach

// Each contact as list(x, y, heading, high, name, ours, readout, track, tag),
// with x and y in tiles from the mast. tag is the transponder's
// list(type, height, speed); a contact without one has a null tag, no name,
// and is never marked ours. Everything is as the last sweep saw it, so the
// blip and its readout always agree. In open space tag is list(type, range,
// closing speed), as the radar itself measures them.
/// Returns the contacts the scope draws for a reader of the given party.
/obj/structure/radar_station/proc/scope_contacts(list/contacts, party)
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	for (var/obj/structure/A in contacts)
		var/list/track = scope_tracks ? scope_tracks[A] : null
		var/list/seen = scope_seen ? scope_seen[A] : null
		if (!track || track.len < 2 || !seen)
			continue
		var/dx = track[track.len - 1]
		var/dy = track[track.len]
		var/list/reply = seen[3]
		var/ours = (reply && party && A.traffic_side() == party) ? 1 : 0
		var/readout = scope_readout(A, dx, dy, seen, track, party)
		. += list(list(dx, dy, seen[1], reply ? seen[2] : 0, reply ? A.traffic_name(null) : "", ours, readout, track, scope_tag(reply, track)))

/// Returns the scope line for contact A as the last sweep saw it, dx and dy tiles from the mast.
/obj/structure/radar_station/proc/scope_readout(obj/structure/A, dx, dy, list/seen, list/track, party)
	var/turf/here = get_turf(src)
	var/space = open_space_eva()
	var/list/reply = seen[3]
	var/name = reply ? A.traffic_name(party) : "unidentified [space ? "craft" : "aircraft"]"
	var/distance = space ? round(sqrt(dx * dx + dy * dy)) : max(abs(dx), abs(dy))
	return radar_readout(name, distance, submarine_bearing(here, locate(here.x + dx, here.y + dy, here.z)), seen[1], seen[2], reply, space ? space_track_closing(track, RADAR_SWEEP / 10) : null)

/// Returns the data tag of a contact from its transponder reply and track, or null without a reply.
/obj/structure/radar_station/proc/scope_tag(list/reply, list/track)
	if (!reply || !open_space_eva())
		return reply
	var/dx = track[track.len - 1]
	var/dy = track[track.len]
	return list(reply[1], round(sqrt(dx * dx + dy * dy)), space_track_closing(track, RADAR_SWEEP / 10))

/// Returns the drifting rocks and satellites the scope marks, each as list(x, y, radius, kind) from the mast.
/obj/structure/radar_station/proc/scope_debris()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	for (var/list/D in space_traffic_debris(here.x, here.y, here.z, scope_range()))
		. += list(list(D[1] - here.x, D[2] - here.y, D[3], D[4]))

// c = contacts, r = runways, i = ILS beams, a = the alarm lamp is lit, k =
// drifting rocks and satellites (open space only).
/// Returns the scope's picture for reader H as a list ready for JSON.
/obj/structure/radar_station/proc/scope_data(mob/living/human/H, list/contacts, list/runways, list/beams)
	if (!contacts)
		contacts = radar_contacts()
	. = list("c" = scope_contacts(contacts, radar_party(H)), "r" = runways || scope_runways(), "i" = beams || scope_beams(), "a" = alarm > 0 ? 1 : 0)
	if (open_space_eva())
		.["k"] = scope_debris()

// Each station has a window of its own, so one going off never closes another's.
/// Returns the name of this station's scope window.
/obj/structure/radar_station/proc/scope_window()
	var/id = "\ref[src]"
	return "radarscope[copytext(id, 2, length(id))]"

/// Returns TRUE while H can read the scope: beside the running station and able to act.
/obj/structure/radar_station/proc/scope_readable(mob/living/human/H)
	return on && istype(H) && (H.client || discord_play_session(H)) && !H.incapacitated() && H.Adjacent(src)

/// Opens the scope window for H.
/obj/structure/radar_station/proc/scope_open(mob/living/human/H)
	if (!scope_readable(H))
		return FALSE
	var/terrain = scope_terrain_text()
	// A cold terrain sample may yield.
	if (QDELETED(src) || !scope_readable(H))
		return FALSE
	LAZYINITLIST(scope_viewers)
	scope_viewers |= H
	var/edge = round(scope_cells() * scope_step() * scope_pixels())
	show_browse(H, scope_page(H, terrain), "window=[scope_window()];size=[edge + 36]x[edge + 190]")
	onclose(H, scope_window(), src)
	return TRUE

// Sends this sweep's picture to everyone still at the scope and closes it for
// anyone who walked off.
/// Updates the scope window of every reader after a sweep.
/obj/structure/radar_station/proc/scope_push(list/contacts)
	if (!scope_viewers || !scope_viewers.len)
		return
	var/list/runways = scope_runways()
	var/list/beams = scope_beams()
	for (var/mob/living/human/H in scope_viewers.Copy())
		if (!scope_readable(H))
			scope_viewers -= H
			if (H && H.client)
				show_browse(H, null, "window=[scope_window()]")
			continue
		var/payload = json_encode(scope_data(H, contacts, runways, beams))
		if (H.client)
			H << output(list2params(list("\ref[src]", payload)), "[scope_window()].browser:upd")
		else
			var/datum/agent_character/discord/DS = discord_play_session(H)
			if (DS?.watch)
				discord_watch_window_call(DS.watch, scope_window(), "upd", payload)

/// Closes every open scope window and forgets the tracks.
/obj/structure/radar_station/proc/scope_shut()
	scope_tracks = null
	scope_seen = null
	if (scope_viewers)
		for (var/mob/living/human/H in scope_viewers)
			if (H.client)
				show_browse(H, null, "window=[scope_window()]")
	scope_viewers = null

/obj/structure/radar_station/Topic(href, href_list)
	if (href_list["close"])
		if (scope_viewers)
			scope_viewers -= usr
		return
	return ..()

/// Returns the HTML page of the scope for reader H.
/obj/structure/radar_station/proc/scope_page(mob/living/human/H, terrain)
	var/reach = scope_range()
	var/list/view = list("x0" = -reach, "y0" = -reach, "nx" = scope_cells(), "ny" = scope_cells(), "st" = scope_step(), "k" = scope_pixels(), "r" = reach, "t" = 0, "sp" = open_space_eva() ? 1 : 0)
	return radar_scope_page("Radar scope", "\ref[src]", view, terrain, scope_data(H))

// The page of a radar picture: a station's own scope, or the wider picture of
// a control tower console (control_tower.dm).
//
// view tells the script what ground the picture covers: x0, y0 = the tile in
// its south-west corner, nx, ny = how many terrain cells it has each way,
// st = tiles a cell, k = canvas pixels a tile, r = a station's range and
// t = 1 for a tower, sp = 1 in open space. A station's picture counts tiles from its mast; a
// tower's uses the land's own. calls is the tower's list of
// list(id, button label), null on a station.
/// Returns the HTML page of a radar picture.
/proc/radar_scope_page(title, ref, list/view, terrain, list/data, list/calls)
	var/wide = round(view["nx"] * view["st"] * view["k"])
	var/tall = round(view["ny"] * view["st"] * view["k"])
	var/list/html = list("<html><head><meta charset='utf-8'><title>[title]</title><style>")
	html += "body{background:#17181b;color:#c9ced6;font-family:Verdana,sans-serif;font-size:12px;margin:10px}"
	html += "canvas{display:block;outline:1px solid #3a3d44}"
	html += "#key{margin:8px 0 6px;color:#8f96a1}"
	html += ".k{display:inline-block;width:14px;height:4px;margin:0 5px 2px 12px;vertical-align:middle}.k.f{margin-left:0}.k.c{height:0;border-top:2px dashed #78e6a0;background:none}"
	html += "#list div{padding:2px 0 2px 8px;margin-bottom:2px;border-left:4px solid #e2a63a}#list div.o{border-left-color:#2fd16a}#list div.u{border-left-color:#9aa1ab}"
	html += "#list div.p{cursor:pointer}#list div.p:hover{background:#22252b}#list div.s{background:#2a2e36;color:#ffffff}"
	html += "#twr{margin:0 0 8px;padding:7px 9px;background:#1e2025;border:1px solid #3a3d44;min-height:96px}"
	html += "#twr b{color:#eceef2}#twr .d{color:#8f96a1;margin:3px 0}#twr .r{color:#2fd16a}#twr .b{margin-top:6px}"
	html += "#twr button,#twr select{background:#2a2e36;color:#eceef2;border:1px solid #4a4f59;font:bold 11px Verdana,sans-serif;padding:4px 7px;margin:0 4px 4px 0;cursor:pointer}"
	html += "#twr button:hover{background:#3a404b;border-color:#8f96a1}"
	html += "</style></head><body>"
	html += "<canvas id='m' width='[wide]' height='[tall]'></canvas>"
	html += "<div id='key'><span class='k f' style='background:#2fd16a'></span>ours<span class='k' style='background:#e2a63a'></span>other [view["sp"] ? "craft" : "aircraft"]<span class='k' style='background:#9aa1ab'></span>no transponder"
	if (view["sp"])
		html += "<span class='k' style='background:#5fb4e6'></span>docking corridor<span class='k' style='background:#8a7f72'></span>rock or satellite"
	else
		html += "<span class='k' style='background:#eceef2'></span>runway<span class='k' style='background:#5fb4e6'></span>ILS beam"
	if (view["t"])
		html += "<span class='k c'></span>radar cover"
	html += "</div>"
	if (view["t"])
		html += "<div id='twr'></div>"
	html += "<div id='list'></div><script>"
	html += "var REF=[radar_scope_json(ref)],V=[json_encode(view)],SWEEP=[RADAR_SWEEP * 100],CALLS=[radar_scope_json(calls || list())],"
	html += "T=[json_encode(terrain)],D=[radar_scope_json(data)];"
	html += radar_scope_script()
	html += "</script></body></html>"
	return jointext(html, "")

// JSON safe inside a <script> block: a craft name holding "</script>" cannot
// end the block early.
/// Returns value as JSON text made safe to embed in the scope page's script.
/proc/radar_scope_json(value)
	return replacetext(json_encode(value), "</", "<\\/")

// Client-side drawing. Raw string: no DM interpolation inside. Craft names
// are drawn with fillText or set with textContent, never as HTML.
/// Returns the browser script of a radar picture page.
/proc/radar_scope_script()
	return @{"
var cv=document.getElementById('m'),g=cv.getContext('2d'),bg=document.createElement('canvas'),veil=document.createElement('canvas'),
W=cv.width,H=cv.height,K=V.k,R=V.r,TW=!!V.t,SP=!!V.sp,AC=SP?'craft':'aircraft',GS=K>=2.5?20:50,SEL=null,RW='',PSG=null,TAGS=[],
COL={'0':'#131417',g:'#212327',f:'#1e2422',d:'#222327',s:'#26272a',n:'#2a2c31',w:'#3a4656',W:'#334052',i:'#414c58',m:'#2d2d30',l:'#3b2723',r:'#474a52',h:'#7d828c'},
OURS='#2fd16a',OTHER='#e2a63a',HEAD={1:'NORTH',2:'SOUTH',4:'EAST',8:'WEST'},TURN={1:0,4:Math.PI/2,2:Math.PI,8:-Math.PI/2};
bg.width=W;bg.height=H;veil.width=W;veil.height=H;
function px(x){return Math.round((x-V.x0+0.5)*K);}
function py(y){return Math.round(H-(y-V.y0+0.5)*K);}
function masts(){return D.m||[[0,0]];}
// The ground is drawn one pixel a cell and scaled up smoothed, so coasts and roads read as soft shapes.
(function(){var s=document.createElement('canvas'),c,b=bg.getContext('2d'),x,y,i;s.width=V.nx;s.height=V.ny;c=s.getContext('2d');
for(y=0;y<V.ny;y++)for(x=0;x<V.nx;x++){c.fillStyle=COL[T.charAt(y*V.nx+x)]||COL.d;c.fillRect(x,V.ny-1-y,1,1);}
b.imageSmoothingEnabled=true;b.drawImage(s,0,0,W,H);
b.strokeStyle='rgba(255,255,255,0.045)';b.lineWidth=1;
for(i=Math.ceil(V.x0/GS)*GS;i<V.x0+V.nx*V.st;i+=GS){b.beginPath();b.moveTo(px(i)+0.5,0);b.lineTo(px(i)+0.5,H);b.stroke();}
for(i=Math.ceil(V.y0/GS)*GS;i<V.y0+V.ny*V.st;i+=GS){b.beginPath();b.moveTo(0,py(i)+0.5);b.lineTo(W,py(i)+0.5);b.stroke();}})();
function el(t,txt){var e=document.createElement(t);if(txt!==undefined)e.textContent=txt;return e;}
// A tower sees only what its stations cover: the rest of the land is dimmed.
function cover(){if(!TW)return;var v=veil.getContext('2d'),M=masts(),i,x,y,w,h;v.clearRect(0,0,W,H);v.fillStyle='rgba(9,10,12,0.6)';v.fillRect(0,0,W,H);
for(i=0;i<M.length;i++){x=px(M[i][0]-R-0.5);y=py(M[i][1]+R+0.5);w=px(M[i][0]+R+0.5)-x;h=py(M[i][1]-R-0.5)-y;v.clearRect(x,y,w,h);}
g.drawImage(veil,0,0);g.save();g.strokeStyle='rgba(120,230,160,0.4)';g.lineWidth=1;g.setLineDash([5,5]);
for(i=0;i<M.length;i++){x=px(M[i][0]-R-0.5);y=py(M[i][1]+R+0.5);w=px(M[i][0]+R+0.5)-x;h=py(M[i][1]-R-0.5)-y;g.strokeRect(x+0.5,y+0.5,w-1,h-1);}g.restore();}
function beams(){var i,b;g.save();g.lineWidth=1.5;g.setLineDash([7,6]);g.font='10px Verdana,sans-serif';g.textBaseline='middle';
for(i=0;i<D.i.length;i++){b=D.i[i];g.strokeStyle='rgba(95,180,230,0.6)';g.beginPath();g.moveTo(px(b[0]),py(b[1]));g.lineTo(px(b[2]),py(b[3]));g.stroke();
var mx=Math.max(10,Math.min(W-60,px(b[2]))),my=Math.max(72,Math.min(H-30,py(b[3])));g.fillStyle='rgba(95,180,230,0.9)';g.textAlign='left';g.fillText(b[4],mx+6,my);}
g.restore();}
function runways(){var i,r,dx,dy,n,o=3.2*5/K;g.save();g.lineCap='butt';g.font='bold 10px Verdana,sans-serif';g.textAlign='center';g.textBaseline='middle';
for(i=0;i<D.r.length;i++){r=D.r[i];g.strokeStyle='#eceef2';g.lineWidth=Math.max(2,Math.min(4,r[4])*K*0.4);
g.beginPath();g.moveTo(px(r[0]),py(r[1]));g.lineTo(px(r[2]),py(r[3]));g.stroke();
dx=r[2]-r[0];dy=r[3]-r[1];n=Math.sqrt(dx*dx+dy*dy)||1;g.fillStyle='#aeb4bf';g.fillText(r[5],px(r[2]+dx/n*o),py(r[3]+dy/n*o));}
g.restore();}
function mast(){var M=masts(),i,x,y;g.strokeStyle='rgba(236,238,242,0.75)';g.lineWidth=1;
for(i=0;i<M.length;i++){x=px(M[i][0]);y=py(M[i][1]);g.beginPath();g.arc(x,y,5,0,7);g.moveTo(x-9,y);g.lineTo(x+9,y);g.moveTo(x,y-9);g.lineTo(x,y+9);g.stroke();}
// The console itself: a small square.
if(TW&&D.o){x=px(D.o[0]);y=py(D.o[1]);g.fillStyle='rgba(236,238,242,0.9)';g.fillRect(x-3,y-3,7,7);g.font='bold 10px Verdana,sans-serif';g.textAlign='left';g.textBaseline='middle';g.fillStyle='#aeb4bf';g.fillText('TWR',x+8,y);}}
function track(c){var t=c[7],n=t.length/2,i,rgb=!c[8]?'154,161,171':c[5]?'47,209,106':'226,166,58';if(n<2)return;g.lineWidth=1.5;g.lineCap='round';
for(i=1;i<n;i++){g.strokeStyle='rgba('+rgb+','+(0.15+0.75*i/(n-1))+')';
g.beginPath();g.moveTo(px(t[i*2-2]),py(t[i*2-1]));g.lineTo(px(t[i*2]),py(t[i*2+1]));g.stroke();}}
// Without a transponder the scope shows only a return: a bare blip.
function blip(c){g.save();g.shadowColor='rgba(255,255,255,0.8)';g.shadowBlur=6;g.fillStyle='#eceef2';g.beginPath();g.arc(px(c[0]),py(c[1]),4,0,7);g.fill();g.restore();}
function plane(c){if(TW&&SEL&&c[9]==SEL){g.strokeStyle='#ffffff';g.lineWidth=1.5;g.beginPath();g.arc(px(c[0]),py(c[1]),15,0,7);g.stroke();}
if(!c[8]){blip(c);return;}if(SP){ship(c);return;}g.save();g.translate(px(c[0]),py(c[1]));g.rotate(TURN[c[2]]||0);g.shadowColor='rgba(255,255,255,0.9)';g.shadowBlur=7;g.fillStyle='#ffffff';
g.beginPath();g.moveTo(0,-10);g.lineTo(1.6,-7);g.lineTo(1.6,-2.5);g.lineTo(10,2);g.lineTo(10,4);g.lineTo(1.6,1.5);g.lineTo(1.2,7);g.lineTo(4.5,9.5);g.lineTo(4.5,11);g.lineTo(0,9.6);
g.lineTo(-4.5,11);g.lineTo(-4.5,9.5);g.lineTo(-1.2,7);g.lineTo(-1.6,1.5);g.lineTo(-10,4);g.lineTo(-10,2);g.lineTo(-1.6,-2.5);g.lineTo(-1.6,-7);g.closePath();g.fill();g.restore();}
// A craft in open space keeps no heading to draw: a diamond where she is.
function ship(c){var x=px(c[0]),y=py(c[1]);g.save();g.shadowColor='rgba(255,255,255,0.9)';g.shadowBlur=6;g.fillStyle='#ffffff';g.beginPath();g.moveTo(x,y-7);g.lineTo(x+6,y);g.lineTo(x,y+7);g.lineTo(x-6,y);g.closePath();g.fill();g.restore();}
// The station's docking ports: a square on the hull with a stub the way out, green free, amber taken or given away, grey unlit.
function ports(){var p=D.p||[],i,x,y,c;g.save();g.lineWidth=2;g.font='bold 10px Verdana,sans-serif';g.textAlign='center';g.textBaseline='middle';
for(i=0;i<p.length;i++){x=px(p[i][0]);y=py(p[i][1]);c=p[i][4]=='free'?'#2fd16a':p[i][4]=='dark'?'#9aa1ab':'#e2a63a';g.strokeStyle=c;g.fillStyle=c;g.strokeRect(x-3,y-3,7,7);
g.beginPath();g.moveTo(x+p[i][2]*4,y-p[i][3]*4);g.lineTo(x+p[i][2]*10,y-p[i][3]*10);g.stroke();g.fillText(p[i][5],x+p[i][2]*20,y-p[i][3]*18);}g.restore();}
// Rocks are rings, satellites a bar with a body: nobody aboard to call.
function debris(){var k=D.k||[],i,x,y,r;g.save();g.lineWidth=1.5;for(i=0;i<k.length;i++){x=px(k[i][0]);y=py(k[i][1]);r=Math.max(3,k[i][2]*K);g.strokeStyle='#8a7f72';g.fillStyle='#8a7f72';g.beginPath();
if(k[i][3]=='sat'){g.moveTo(x-6,y);g.lineTo(x+6,y);g.stroke();g.fillRect(x-2,y-2,5,5);}else{g.arc(x,y,r,0,7);g.stroke();}}g.restore();}
// The data tag: name, then type, then height and ground speed in tiles a second. A tower adds where she is bound.
// In open space the last line is her range and how fast she closes, in metres.
function tag(c){if(!c[8])return;var x=px(c[0]),y=py(c[1]),X=c[8],l2=String(X[0]).toUpperCase()+(SP?'':'  '+(HEAD[c[2]]||'')),l3=SP?'RNG '+X[1]+'  CLS '+(X[2]>0?'+':'')+X[2]:'ALT '+X[1]+(c[3]?' HIGH':'')+'  SPD '+X[2],l4=TW&&c[10]?'TO '+String(c[10]).toUpperCase():'',w,h=l4?59:46,tx,ty,n,q;
g.font='bold 12px Verdana,sans-serif';w=g.measureText(c[4]).width;g.font='bold 10px Verdana,sans-serif';w=Math.max(w,g.measureText(l2).width,g.measureText(l3).width,l4?g.measureText(l4).width:0)+14;
// Beside her, clear of the other tags, aircraft and docking ports where it can be: right, left, then above and below.
var at=[[x+18,y-h/2-4],[x-18-w,y-h/2-4],[x+18,y-h-14],[x+18,y+14],[x-18-w,y-h-14],[x-18-w,y+14]],k,ok,o;
for(k=0;k<at.length;k++){tx=at[k][0];ty=at[k][1];ok=tx>=4&&tx+w<=W-4&&ty>=4&&ty+h<=H-4;
for(n=0;ok&&n<TAGS.length;n++){q=TAGS[n];if(tx<q[0]+q[2]+3&&tx+w+3>q[0]&&ty<q[1]+q[3]+3&&ty+h+3>q[1])ok=false;}
for(n=0;ok&&SP&&D.p&&n<D.p.length;n++){o=D.p[n];if(px(o[0])>tx-6&&px(o[0])<tx+w+6&&py(o[1])>ty-6&&py(o[1])<ty+h+6)ok=false;}
for(n=0;ok&&n<D.c.length;n++){o=D.c[n];if(o!==c&&px(o[0])>tx-11&&px(o[0])<tx+w+11&&py(o[1])>ty-11&&py(o[1])<ty+h+11)ok=false;}
if(ok)break;}
if(!ok){tx=x+18;if(tx+w>W-4)tx=x-18-w;ty=Math.max(4,Math.min(H-h-4,y-h/2-4));}
TAGS.push([tx,ty,w,h]);
g.fillStyle=c[5]?OURS:OTHER;g.fillRect(tx,ty,w,h);g.fillStyle='#10161a';g.textAlign='left';g.textBaseline='top';
g.font='bold 12px Verdana,sans-serif';g.fillText(c[4],tx+7,ty+4);g.font='bold 10px Verdana,sans-serif';g.fillText(l2,tx+7,ty+19);g.fillText(l3,tx+7,ty+32);if(l4)g.fillText(l4,tx+7,ty+45);}
function sweep(){if(TW)return;var a=(new Date().getTime()%SWEEP)/SWEEP*Math.PI*2,x=px(0),y=py(0),L=W*1.5,i,b;
for(i=0;i<30;i++){b=a-i*0.018;g.fillStyle='rgba(120,230,160,'+(0.13*(1-i/30))+')';g.beginPath();g.moveTo(x,y);g.lineTo(x+Math.sin(b)*L,y-Math.cos(b)*L);g.lineTo(x+Math.sin(b-0.019)*L,y-Math.cos(b-0.019)*L);g.closePath();g.fill();}
g.strokeStyle='rgba(150,240,180,0.35)';g.lineWidth=1.5;g.beginPath();g.moveTo(x,y);g.lineTo(x+Math.sin(a)*L,y-Math.cos(a)*L);g.stroke();}
function hud(){var n=D.c.length,s=n?(n==1?'1 CONTACT':n+' CONTACTS'):'SCOPE CLEAR',m=masts().length;
g.fillStyle='rgba(19,20,23,0.82)';g.fillRect(8,8,214,50);g.textAlign='left';g.textBaseline='top';
g.fillStyle='#8f96a1';g.font='bold 10px Verdana,sans-serif';g.fillText(TW?'TOWER':'RADAR',16,15);g.fillText('STATUS',16,37);
g.fillStyle=TW&&!m?'#ffb53d':'#eceef2';g.font='bold 12px Verdana,sans-serif';g.fillText(TW?(m?(m==1?'1 radar linked':m+' radars linked'):'No radar linked'):'Range '+R+(SP?' m':' tiles'),72,13);
g.fillStyle=D.a?'#ffb53d':'#eceef2';g.fillText(D.a?'NEW CONTACT':s,72,35);
g.fillStyle='#8f96a1';g.font='bold 11px Verdana,sans-serif';g.textAlign='right';g.fillText('N',W-14,24);g.strokeStyle='#8f96a1';g.lineWidth=1.5;g.beginPath();g.moveTo(W-18,20);g.lineTo(W-18,10);g.lineTo(W-21,14);g.moveTo(W-18,10);g.lineTo(W-15,14);g.stroke();
var bx=14,by=H-16,bw=GS*K;g.strokeStyle='#c9ced6';g.lineWidth=2;g.beginPath();g.moveTo(bx,by-5);g.lineTo(bx,by);g.lineTo(bx+bw,by);g.lineTo(bx+bw,by-5);g.stroke();
g.fillStyle='#c9ced6';g.font='bold 10px Verdana,sans-serif';g.textAlign='left';g.textBaseline='bottom';g.fillText(GS+(SP?' m':' tiles'),bx+6,by-3);}
function draw(){var i;TAGS=[];g.drawImage(bg,0,0);cover();beams();runways();debris();ports();mast();sweep();
for(i=0;i<D.c.length;i++)track(D.c[i]);for(i=0;i<D.c.length;i++)tag(D.c[i]);for(i=0;i<D.c.length;i++)plane(D.c[i]);hud();}
function picked(){var i;if(!SEL)return null;for(i=0;i<D.c.length;i++)if(D.c[i][9]==SEL)return D.c[i];return null;}
function pick(k){SEL=k;list();panel();draw();}
function row(c){return function(){pick(c[9]);};}
function list(){var L=document.getElementById('list'),i,d,c;while(L.firstChild)L.removeChild(L.firstChild);
if(!D.c.length){L.appendChild(el('span',TW?(masts().length?'No '+AC+' on any linked radar.':'No running radar station '+(SP?'on this station':'in this land')+' to link.'):'No '+AC+' within '+R+(SP?' m.':' tiles.')));return;}
for(i=0;i<D.c.length;i++){c=D.c[i];d=el('div',c[6]);d.className=(!c[8]?'u':c[5]?'o':'')+(TW?' p':'')+(TW&&SEL&&c[9]==SEL?' s':'');if(TW)d.onclick=row(c);L.appendChild(d);}}
// The tower's own part: the aircraft picked, what she has filed and the calls the tower can make to her.
function send(id){return function(){location.href='byond://?src='+REF+';call='+id+';to='+encodeURIComponent(SEL)+(RW?';rw='+encodeURIComponent(RW):'');};}
function strips(){var n=[],i,k,s;if(SP){k=D.p||[];for(i=0;i<k.length;i++)n.push(k[i][5]);return n;}for(i=0;i<D.i.length;i++)n.push(String(D.i[i][4]));for(i=0;i<D.r.length;i++){s='RWY '+D.r[i][5];for(k=0;k<n.length;k++)if(n[k]==s)break;if(k==n.length)n.push(s);}return n;}
// The station's ports in words, in the colours of the picture.
function berths(I){var p=D.p||[],d,i,s;if(!p.length)return;d=el('div','Docking ports: ');d.className='d';
for(i=0;i<p.length;i++){s=el('span',p[i][5]+' '+(p[i][4]=='dark'?'no lit beacon':p[i][4]=='assigned'?'given to a craft':p[i][4]));s.style.color=p[i][4]=='free'?'#2fd16a':p[i][4]=='dark'?'#c9ced6':'#e2a63a';s.style.marginRight='12px';d.appendChild(s);}I.appendChild(d);}
// Two parts: what the tower knows of her, rewritten each sweep, and the runway list and call buttons, rebuilt only when the
// aircraft picked or the land's runways change, so a sweep or an answer does not close an open list or take a button's focus.
function panel(){if(!TW)return;var P=document.getElementById('twr'),c=picked(),I,B,i,d,b,s,o,n,sg;
if(!P.firstChild){I=el('div');B=el('div');P.appendChild(I);P.appendChild(B);}else{I=P.firstChild;B=P.lastChild;}
while(I.firstChild)I.removeChild(I.firstChild);if(SP)berths(I);n=c&&c[8]?strips():[];sg=c&&c[8]?c[9]+'~'+n.join('|'):'';
if(sg!==PSG){PSG=sg;while(B.firstChild)B.removeChild(B.firstChild);
if(sg){b=el('div');b.className='b';
if(n.length){s=el('select');o=el('option',SP?'no port named':'no runway named');o.value='';s.appendChild(o);for(i=0;i<n.length;i++){o=el('option',SP?'Port '+n[i]:n[i]);o.value=n[i];if(n[i]==RW)o.selected=true;s.appendChild(o);}
s.onchange=function(){RW=this.value;};b.appendChild(s);}
for(i=0;i<CALLS.length;i++){o=el('button',CALLS[i][1]);o.onclick=send(CALLS[i][0]);b.appendChild(o);}
B.appendChild(b);}}
if(!c){SEL=null;I.appendChild(el('div','Click '+(SP?'a craft':'an aircraft')+' on the picture or in the list to see her flight plan and call her.')).className='d';return;}
d=el('div');d.appendChild(el('b',c[8]?c[4]+' - '+String(c[8][0]):'Unidentified '+AC));I.appendChild(d);
if(!c[8]){I.appendChild(el('div','She carries no transponder: the tower has no name to call her by and no flight plan from her.')).className='d';return;}
I.appendChild(el('div','Flight plan: '+(c[10]?c[10]:'none filed')+(c[11]?'. Autopilot: '+c[11]:''))).className='d';
if(SP){for(i=0;i<(D.q||[]).length;i++)if(D.q[i][0]==c[9])I.appendChild(el('div','Your last order: '+D.q[i][1])).className='d';}
if(c[12])I.appendChild(el('div','Her last answer: '+c[12])).className='r';}
if(TW)cv.onclick=function(e){var r=cv.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top,i,b=null,bd=20*20,d;
for(i=0;i<D.c.length;i++){d=Math.pow(px(D.c[i][0])-x,2)+Math.pow(py(D.c[i][1])-y,2);if(d<bd){bd=d;b=D.c[i][9];}}pick(b);};
function upd(ref,s){if(s===undefined){s=ref;}else if(ref!=REF){return;}try{D=typeof s==='string'?JSON.parse(s):s;}catch(e){return;}list();panel();draw();}
list();panel();draw();if(!TW)setInterval(draw,80);
"}

#undef RADAR_TRACK_POINTS
#undef RADAR_TERRAIN_SWEEPS
#undef RADAR_SCOPE_EDGE
#undef RADAR_SCOPE_PX
