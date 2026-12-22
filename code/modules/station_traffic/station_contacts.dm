// Contacts without a transponder on the traffic control console (station_traffic.dm).
//
// The station's radar sees a craft close to the hull whether she answers or
// not. One without a transponder, such as the raiders' boat
// (station_operatives/raider_boat.dm), shows as a bare blip with no name on a
// small scope of the whole station, with a line on how far off she is. The
// scope is on the console only while there is such a contact, and nothing else
// tells the crew.
//
// Cost: the station's outline is read off the map when a picture is opened and
// kept for CONTACT_OUTLINE_KEPT; a turn of the picture adds one lookup.

#define CONTACT_SCOPE_PX 3 // canvas pixels a tile
#define CONTACT_OUTLINE_KEPT (5 MINUTES)

/// Returns the contact without a transponder near the station as list(x, y, tiles off), or null.
/proc/station_contact()
	var/datum/raider_boat/B = raider_boat()
	var/off = B?.tiles_off()
	if (isnull(off))
		return null
	var/turf/T = B.cabin()
	return list(T.x, T.y, off)

/// Returns what the console says about that contact, or null.
/proc/station_contact_line()
	var/list/C = station_contact()
	if (!C)
		return null
	return "Radar shows a craft with no transponder, [C[3] ? "[C[3]] tile\s off the station" : "touching the station's hull"]."

// One character a tile, rows from the south: "w" a wall, "f" a floor, "." open space.
/// Returns the outline of the ground deck for the contact scope.
/proc/station_contact_outline()
	var/static/outline = null
	var/static/read_at = 0
	if (outline && world.time - read_at < CONTACT_OUTLINE_KEPT)
		return outline
	var/datum/raider_boat/B = raider_boat()
	var/z = station_event_z() // station_events.dm
	var/list/chars = list()
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		if (istype(T, /turf/floor/space) || (B && B.body.contains(T)))
			chars += "."
		else
			chars += T.density ? "w" : "f"
	outline = jointext(chars, "")
	read_at = world.time
	return outline

/// Returns the contact scope's part of the traffic picture's page, hidden until there is a contact.
/obj/structure/traffic_console/proc/contact_html()
	return "<div class='p' id='cw' style='display:none;border-left:4px solid #e2a63a'><h4>CONTACT</h4><div id='cl' style='color:#eceef2;margin-bottom:6px'></div><canvas id='cc' width='[world.maxx * CONTACT_SCOPE_PX]' height='[world.maxy * CONTACT_SCOPE_PX]'></canvas></div>"

/// Returns the browser script of the contact scope.
/obj/structure/traffic_console/proc/contact_script()
	return "var CX=[world.maxx],CY=[world.maxy],CK=[CONTACT_SCOPE_PX],CT='[station_contact_outline()]';" + @{"
var cc=document.getElementById('cc'),cg=cc.getContext('2d'),cb=null;
function outline(){var b,x,y,c;cb=document.createElement('canvas');cb.width=cc.width;cb.height=cc.height;b=cb.getContext('2d');b.fillStyle='#0f1013';b.fillRect(0,0,cb.width,cb.height);
for(y=0;y<CY;y++)for(x=0;x<CX;x++){c=CT.charAt(y*CX+x);if(c=='.')continue;b.fillStyle=c=='w'?'#4a4f59':'#26292f';b.fillRect(x*CK,cb.height-(y+1)*CK,CK,CK);}}
// A bare blip: her radar echo and nothing else.
function contact(){document.getElementById('cw').style.display=D.c?'block':'none';if(!D.c)return;if(!cb)outline();
var x=(D.c[0]-0.5)*CK,y=cc.height-(D.c[1]-0.5)*CK,p=(new Date().getTime()%1600)/1600;
document.getElementById('cl').textContent='A craft with no transponder, '+(D.c[2]?D.c[2]+(D.c[2]==1?' tile':' tiles')+' off the station.':'touching the station\'s hull.');
cg.drawImage(cb,0,0);cg.save();cg.strokeStyle='rgba(255,255,255,'+(0.7*(1-p))+')';cg.lineWidth=1.5;cg.beginPath();cg.arc(x,y,4+p*14,0,7);cg.stroke();
cg.shadowColor='rgba(255,255,255,0.9)';cg.shadowBlur=7;cg.fillStyle='#ffffff';cg.beginPath();cg.arc(x,y,4,0,7);cg.fill();cg.restore();}
contact();setInterval(contact,100);
"}

#undef CONTACT_SCOPE_PX
#undef CONTACT_OUTLINE_KEPT
