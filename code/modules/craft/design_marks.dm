// ============================================================
// Markers on planner parts (docs/house-plans.md)
// ------------------------------------------------------------
// A planner window can show, on a part's button and on the sheet, small
// markers for what matters about the part besides its name: today that it
// blocks the way. A kind of marker is a subtype of /datum/design_mark, found
// on first use. A planner lists the marker ids each of its parts carries and
// sends them with the part; the window looks them up in design_marks_data()
// and draws them with design_marks_script(), so every planner that uses a
// marker shows the same symbol.
//
// To add one: a subtype here, its symbol in design_marks_script(), and its id
// on the parts that carry it (house_plan_marks() for house plans).
// ============================================================

/datum/design_mark
	/// Sent to the windows and used by the parts.
	var/id = null
	/// A few words, as the window's key and tooltips show it.
	var/name = null
	/// Markers are listed lowest first.
	var/order = 50

/datum/design_mark/blocks
	id = "blocks"
	name = "blocks the way"
	order = 10

/// Every kind of marker, lowest order first: list(list(id, name), ...).
/proc/design_marks_data()
	var/static/list/data
	if (!data)
		data = list()
		var/list/orders = list()
		for (var/path in subtypesof(/datum/design_mark))
			var/datum/design_mark/M = path
			if (!initial(M.id))
				continue
			var/at = 1
			while (at <= orders.len && orders[at] <= initial(M.order))
				at++
			orders.Insert(at, initial(M.order))
			data.Insert(at, null)
			data[at] = list(initial(M.id), initial(M.name))
	return data

/// The script every planner window draws its markers with: plain ES5, spliced
/// into the page ahead of the window's own script. Raw string: never a double
/// quote followed by a closing brace.
///   drawMark(g, id, x, y, size)   draws marker id size pixels a side at x,y on canvas context g
///   markHtml(id, size, title)     a small canvas for a marker in a button or a line of text
///   markPaint(root)               draws every markHtml() canvas under root (the whole page if none)
/// A marker is a coloured disc with a light rim, so it reads on the pale sheet
/// and on a dark button alike, with its own sign in the middle: one line of
/// MARK_DRAW per id. "blocks" is a red disc with a light bar across it, the
/// road sign for no way through. An id with no line there is drawn as a dark
/// disc with a dot.
/proc/design_marks_script()
	return @{"
var MARK_INK='#2a1c0e',MARK_LIGHT='#fff6dc';
// The disc: a light rim one pixel wide around the colour.
function markDisc(g,x,y,s,colour){g.fillStyle=MARK_LIGHT;g.beginPath();g.arc(x+s/2,y+s/2,s/2,0,Math.PI*2);g.fill();g.fillStyle=colour;g.beginPath();g.arc(x+s/2,y+s/2,s/2-1,0,Math.PI*2);g.fill();}
// A light bar w by h in the middle of the disc, kept on whole pixels.
function markBar(g,x,y,s,w,h){if((s-w)%2)w++;if((s-h)%2)h++;g.fillStyle=MARK_LIGHT;g.fillRect(x+(s-w)/2,y+(s-h)/2,w,h);}
// One line per marker id: its disc and the sign on it. s is the size in pixels.
var MARK_DRAW={
blocks:function(g,x,y,s){markDisc(g,x,y,s,'#b3261e');markBar(g,x,y,s,Math.round(s*0.6),Math.max(2,Math.round(s/5)));}
};
function drawMark(g,id,x,y,size){var f=MARK_DRAW.hasOwnProperty(id)?MARK_DRAW[id]:null;g.save();if(f)f(g,x,y,size);else{markDisc(g,x,y,size,MARK_INK);markBar(g,x,y,size,2,2);}g.restore();}
function markHtml(id,size,title){var r=Math.ceil(window.devicePixelRatio||1);return '<canvas class=\'mk\' data-mark=\''+(id+'').replace(/\W/g,'')+'\' data-size=\''+size+'\' width=\''+size*r+'\' height=\''+size*r+'\' style=\'width:'+size+'px;height:'+size+'px\''+(title?' title=\''+title+'\'':'')+'></canvas>';}
function markPaint(root){var c=(root||document).getElementsByTagName('canvas'),i,g,s,r;for(i=0;i<c.length;i++){if(c[i].className!='mk')continue;s=+c[i].getAttribute('data-size');r=c[i].width/s;g=c[i].getContext('2d');g.setTransform(r,0,0,r,0,0);g.clearRect(0,0,s,s);drawMark(g,c[i].getAttribute('data-mark'),0,0,s);}}
"}
