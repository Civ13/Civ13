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

#define RADAR_TRACK_POINTS 24 // sweeps of track kept per contact (two minutes)
#define RADAR_TERRAIN_SWEEPS 120 // sweeps before the ground is sampled again (ten minutes)
#define RADAR_SCOPE_CELLS (RADAR_RANGE * 2 + 1)
#define RADAR_SCOPE_PX 5 // canvas pixels per tile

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
	for (var/obj/structure/vehicleparts/axis/aircraft/A in contacts)
		var/list/at = A.ils_centre()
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
		scope_seen[A] = list(A.dir, A.flight_state == AIRCRAFT_CRUISE ? 1 : 0, A.transponder_reply())

// The ground in the square the array covers, one cartography character per
// tile, rows from the south. Buildings and floors read as open ground.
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
	for (var/y = y0 - RADAR_RANGE to y0 + RADAR_RANGE)
		for (var/x = x0 - RADAR_RANGE to x0 + RADAR_RANGE)
			var/c = cartography_terrain(locate(x, y, z0))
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
	for (var/datum/ils_approach/runway/A in aircraft_runway_approaches())
		if (A.z != here.z)
			continue
		var/list/far_end = A.world_coords(1, 0)
		var/list/threshold = A.world_coords(A.length, 0)
		// Runways lie along the grid, so the strip crosses the square when their spans overlap.
		if (min(far_end[1], threshold[1]) > here.x + RADAR_RANGE || max(far_end[1], threshold[1]) < here.x - RADAR_RANGE)
			continue
		if (min(far_end[2], threshold[2]) > here.y + RADAR_RANGE || max(far_end[2], threshold[2]) < here.y - RADAR_RANGE)
			continue
		. += list(list(far_end[1] - here.x, far_end[2] - here.y, threshold[1] - here.x, threshold[2] - here.y, A.width, aircraft_runway_number(A.landing_dir())))

// Powered localizer beams that cross the square, each as
// list(x1, y1, x2, y2, name): the station and the far end of its beam.
/// Returns the ILS beams the scope draws, in tiles from the mast.
/obj/structure/radar_station/proc/scope_beams()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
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
	return here && abs(x - here.x) <= RADAR_RANGE + margin && abs(y - here.y) <= RADAR_RANGE + margin

// Each contact as list(x, y, heading, high, name, ours, readout, track, tag),
// with x and y in tiles from the mast. tag is the transponder's
// list(type, height, speed); a contact without one has a null tag, no name,
// and is never marked ours. Everything is as the last sweep saw it, so the
// blip and its readout always agree.
/// Returns the contacts the scope draws for a reader of the given party.
/obj/structure/radar_station/proc/scope_contacts(list/contacts, party)
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	for (var/obj/structure/vehicleparts/axis/aircraft/A in contacts)
		var/list/track = scope_tracks ? scope_tracks[A] : null
		var/list/seen = scope_seen ? scope_seen[A] : null
		if (!track || track.len < 2 || !seen)
			continue
		var/dx = track[track.len - 1]
		var/dy = track[track.len]
		var/list/reply = seen[3]
		var/datum/craft/vehicle/C = A.craft
		var/ours = (reply && party && C && !QDELETED(C) && C.register && C.register.party == party) ? 1 : 0
		var/readout = radar_readout(reply ? sea_contact_name(A, party) : "unidentified aircraft", max(abs(dx), abs(dy)), submarine_bearing(here, locate(here.x + dx, here.y + dy, here.z)), seen[1], seen[2], reply)
		. += list(list(dx, dy, seen[1], reply ? seen[2] : 0, reply ? sea_contact_name(A, null) : "", ours, readout, track, reply))

// c = contacts, r = runways, i = ILS beams, a = the alarm lamp is lit.
/// Returns the scope's picture for reader H as a list ready for JSON.
/obj/structure/radar_station/proc/scope_data(mob/living/human/H, list/contacts, list/runways, list/beams)
	if (!contacts)
		contacts = radar_contacts()
	return list("c" = scope_contacts(contacts, radar_party(H)), "r" = runways || scope_runways(), "i" = beams || scope_beams(), "a" = alarm > 0 ? 1 : 0)

// Each station has a window of its own, so one going off never closes another's.
/// Returns the name of this station's scope window.
/obj/structure/radar_station/proc/scope_window()
	var/id = "\ref[src]"
	return "radarscope[copytext(id, 2, length(id))]"

/// Returns TRUE while H can read the scope: beside the running station and able to act.
/obj/structure/radar_station/proc/scope_readable(mob/living/human/H)
	return on && istype(H) && H.client && !H.incapacitated() && H.Adjacent(src)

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
	var/edge = RADAR_SCOPE_CELLS * RADAR_SCOPE_PX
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
		H << output(list2params(list("\ref[src]", json_encode(scope_data(H, contacts, runways, beams)))), "[scope_window()].browser:upd")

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
	var/edge = RADAR_SCOPE_CELLS * RADAR_SCOPE_PX
	var/list/html = list("<html><head><meta charset='utf-8'><title>Radar scope</title><style>")
	html += "body{background:#17181b;color:#c9ced6;font-family:Verdana,sans-serif;font-size:12px;margin:10px}"
	html += "canvas{display:block;outline:1px solid #3a3d44}"
	html += "#key{margin:8px 0 6px;color:#8f96a1}"
	html += ".k{display:inline-block;width:14px;height:4px;margin:0 5px 2px 12px;vertical-align:middle}.k.f{margin-left:0}"
	html += "#list div{padding:2px 0 2px 8px;margin-bottom:2px;border-left:4px solid #e2a63a}#list div.o{border-left-color:#2fd16a}#list div.u{border-left-color:#9aa1ab}"
	html += "</style></head><body>"
	html += "<canvas id='m' width='[edge]' height='[edge]'></canvas>"
	html += "<div id='key'><span class='k f' style='background:#2fd16a'></span>ours<span class='k' style='background:#e2a63a'></span>other aircraft<span class='k' style='background:#9aa1ab'></span>no transponder"
	html += "<span class='k' style='background:#eceef2'></span>runway<span class='k' style='background:#5fb4e6'></span>ILS beam</div>"
	html += "<div id='list'></div><script>"
	html += "var REF='\ref[src]',N=[RADAR_SCOPE_CELLS],K=[RADAR_SCOPE_PX],R=[RADAR_RANGE],SWEEP=[RADAR_SWEEP * 100],"
	html += "T=[json_encode(terrain)],D=[radar_scope_json(scope_data(H))];"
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
/// Returns the browser script of the radar scope page.
/proc/radar_scope_script()
	return @{"
var cv=document.getElementById('m'),g=cv.getContext('2d'),bg=document.createElement('canvas'),E=N*K,
COL={'0':'#131417',g:'#212327',f:'#1e2422',d:'#222327',s:'#26272a',n:'#2a2c31',w:'#3a4656',W:'#334052',i:'#414c58',m:'#2d2d30',l:'#3b2723',r:'#474a52'},
OURS='#2fd16a',OTHER='#e2a63a',HEAD={1:'NORTH',2:'SOUTH',4:'EAST',8:'WEST'},TURN={1:0,4:Math.PI/2,2:Math.PI,8:-Math.PI/2};
bg.width=E;bg.height=E;
// The ground is drawn one pixel a tile and scaled up smoothed, so coasts and roads read as soft shapes.
(function(){var s=document.createElement('canvas'),c,b=bg.getContext('2d'),x,y,i;s.width=N;s.height=N;c=s.getContext('2d');
for(y=0;y<N;y++)for(x=0;x<N;x++){c.fillStyle=COL[T.charAt(y*N+x)]||COL.d;c.fillRect(x,N-1-y,1,1);}
b.imageSmoothingEnabled=true;b.drawImage(s,0,0,E,E);
b.strokeStyle='rgba(255,255,255,0.045)';b.lineWidth=1;
for(i=-R;i<=R;i+=20){b.beginPath();b.moveTo(px(i)+0.5,0);b.lineTo(px(i)+0.5,E);b.moveTo(0,py(i)+0.5);b.lineTo(E,py(i)+0.5);b.stroke();}})();
function px(x){return Math.round((x+R+0.5)*K);}
function py(y){return Math.round((R-y+0.5)*K);}
function el(t,txt){var e=document.createElement(t);if(txt!==undefined)e.textContent=txt;return e;}
function beams(){var i,b;g.save();g.lineWidth=1.5;g.setLineDash([7,6]);g.font='10px Verdana,sans-serif';g.textBaseline='middle';
for(i=0;i<D.i.length;i++){b=D.i[i];g.strokeStyle='rgba(95,180,230,0.6)';g.beginPath();g.moveTo(px(b[0]),py(b[1]));g.lineTo(px(b[2]),py(b[3]));g.stroke();
var mx=Math.max(10,Math.min(E-60,px(b[2]))),my=Math.max(72,Math.min(E-30,py(b[3])));g.fillStyle='rgba(95,180,230,0.9)';g.textAlign='left';g.fillText(b[4],mx+6,my);}
g.restore();}
function runways(){var i,r,dx,dy,n;g.save();g.lineCap='butt';g.font='bold 10px Verdana,sans-serif';g.textAlign='center';g.textBaseline='middle';
for(i=0;i<D.r.length;i++){r=D.r[i];g.strokeStyle='#eceef2';g.lineWidth=Math.max(2,Math.min(4,r[4])*K*0.4);
g.beginPath();g.moveTo(px(r[0]),py(r[1]));g.lineTo(px(r[2]),py(r[3]));g.stroke();
dx=r[2]-r[0];dy=r[3]-r[1];n=Math.sqrt(dx*dx+dy*dy)||1;g.fillStyle='#aeb4bf';g.fillText(r[5],px(r[2]+dx/n*3.2),py(r[3]+dy/n*3.2));}
g.restore();}
function mast(){var x=px(0),y=py(0);g.strokeStyle='rgba(236,238,242,0.75)';g.lineWidth=1;g.beginPath();g.arc(x,y,5,0,7);g.moveTo(x-9,y);g.lineTo(x+9,y);g.moveTo(x,y-9);g.lineTo(x,y+9);g.stroke();}
function track(c){var t=c[7],n=t.length/2,i,rgb=!c[8]?'154,161,171':c[5]?'47,209,106':'226,166,58';if(n<2)return;g.lineWidth=1.5;g.lineCap='round';
for(i=1;i<n;i++){g.strokeStyle='rgba('+rgb+','+(0.15+0.75*i/(n-1))+')';
g.beginPath();g.moveTo(px(t[i*2-2]),py(t[i*2-1]));g.lineTo(px(t[i*2]),py(t[i*2+1]));g.stroke();}}
// Without a transponder the scope shows only a return: a bare blip.
function blip(c){g.save();g.shadowColor='rgba(255,255,255,0.8)';g.shadowBlur=6;g.fillStyle='#eceef2';g.beginPath();g.arc(px(c[0]),py(c[1]),4,0,7);g.fill();g.restore();}
function plane(c){if(!c[8]){blip(c);return;}g.save();g.translate(px(c[0]),py(c[1]));g.rotate(TURN[c[2]]||0);g.shadowColor='rgba(255,255,255,0.9)';g.shadowBlur=7;g.fillStyle='#ffffff';
g.beginPath();g.moveTo(0,-10);g.lineTo(1.6,-7);g.lineTo(1.6,-2.5);g.lineTo(10,2);g.lineTo(10,4);g.lineTo(1.6,1.5);g.lineTo(1.2,7);g.lineTo(4.5,9.5);g.lineTo(4.5,11);g.lineTo(0,9.6);
g.lineTo(-4.5,11);g.lineTo(-4.5,9.5);g.lineTo(-1.2,7);g.lineTo(-1.6,1.5);g.lineTo(-10,4);g.lineTo(-10,2);g.lineTo(-1.6,-2.5);g.lineTo(-1.6,-7);g.closePath();g.fill();g.restore();}
// The data tag: name, then type, then height and ground speed in tiles a second.
function tag(c){if(!c[8])return;var x=px(c[0]),y=py(c[1]),X=c[8],l2=String(X[0]).toUpperCase()+'  '+(HEAD[c[2]]||''),l3='ALT '+X[1]+(c[3]?' HIGH':'')+'  SPD '+X[2],w,h=46,tx,ty;
g.font='bold 12px Verdana,sans-serif';w=g.measureText(c[4]).width;g.font='bold 10px Verdana,sans-serif';w=Math.max(w,g.measureText(l2).width,g.measureText(l3).width)+14;
tx=x+18;if(tx+w>E-4)tx=x-18-w;ty=Math.max(4,Math.min(E-h-4,y-h/2-4));
g.fillStyle=c[5]?OURS:OTHER;g.fillRect(tx,ty,w,h);g.fillStyle='#10161a';g.textAlign='left';g.textBaseline='top';
g.font='bold 12px Verdana,sans-serif';g.fillText(c[4],tx+7,ty+4);g.font='bold 10px Verdana,sans-serif';g.fillText(l2,tx+7,ty+19);g.fillText(l3,tx+7,ty+32);}
function sweep(){var a=(new Date().getTime()%SWEEP)/SWEEP*Math.PI*2,x=px(0),y=py(0),L=E*1.5,i,b;
for(i=0;i<30;i++){b=a-i*0.018;g.fillStyle='rgba(120,230,160,'+(0.13*(1-i/30))+')';g.beginPath();g.moveTo(x,y);g.lineTo(x+Math.sin(b)*L,y-Math.cos(b)*L);g.lineTo(x+Math.sin(b-0.019)*L,y-Math.cos(b-0.019)*L);g.closePath();g.fill();}
g.strokeStyle='rgba(150,240,180,0.35)';g.lineWidth=1.5;g.beginPath();g.moveTo(x,y);g.lineTo(x+Math.sin(a)*L,y-Math.cos(a)*L);g.stroke();}
function hud(){var n=D.c.length,s=n?(n==1?'1 CONTACT':n+' CONTACTS'):'SCOPE CLEAR';
g.fillStyle='rgba(19,20,23,0.82)';g.fillRect(8,8,214,50);g.textAlign='left';g.textBaseline='top';
g.fillStyle='#8f96a1';g.font='bold 10px Verdana,sans-serif';g.fillText('RADAR',16,15);g.fillText('STATUS',16,37);
g.fillStyle='#eceef2';g.font='bold 12px Verdana,sans-serif';g.fillText('Range '+R+' tiles',72,13);
g.fillStyle=D.a?'#ffb53d':'#eceef2';g.fillText(D.a?'NEW CONTACT':s,72,35);
g.fillStyle='#8f96a1';g.font='bold 11px Verdana,sans-serif';g.textAlign='right';g.fillText('N',E-14,24);g.strokeStyle='#8f96a1';g.lineWidth=1.5;g.beginPath();g.moveTo(E-18,20);g.lineTo(E-18,10);g.lineTo(E-21,14);g.moveTo(E-18,10);g.lineTo(E-15,14);g.stroke();
var bx=14,by=E-16,bw=20*K;g.strokeStyle='#c9ced6';g.lineWidth=2;g.beginPath();g.moveTo(bx,by-5);g.lineTo(bx,by);g.lineTo(bx+bw,by);g.lineTo(bx+bw,by-5);g.stroke();
g.fillStyle='#c9ced6';g.font='bold 10px Verdana,sans-serif';g.textAlign='left';g.textBaseline='bottom';g.fillText('20 tiles',bx+6,by-3);}
function draw(){var i;g.drawImage(bg,0,0);beams();runways();mast();sweep();
for(i=0;i<D.c.length;i++)track(D.c[i]);for(i=0;i<D.c.length;i++)plane(D.c[i]);for(i=0;i<D.c.length;i++)tag(D.c[i]);hud();}
function list(){var L=document.getElementById('list'),i,d;while(L.firstChild)L.removeChild(L.firstChild);
if(!D.c.length){L.appendChild(el('span','No aircraft within '+R+' tiles.'));return;}
for(i=0;i<D.c.length;i++){d=el('div',D.c[i][6]);if(!D.c[i][8])d.className='u';else if(D.c[i][5])d.className='o';L.appendChild(d);}}
function upd(ref,s){if(ref!=REF)return;try{D=JSON.parse(s);}catch(e){return;}list();draw();}
list();draw();setInterval(draw,80);
"}

#undef RADAR_TRACK_POINTS
#undef RADAR_TERRAIN_SWEEPS
#undef RADAR_SCOPE_CELLS
#undef RADAR_SCOPE_PX
