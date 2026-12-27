// ---- the room the character stands in (context_room.dm): ROOM, on the context display
// Names, descriptions, details, exits and fixtures are players' words: always through esc(), never into a script.
var RDIR={north:0,northeast:45,east:90,southeast:135,south:180,southwest:225,west:270,northwest:315};
function rmDir(w){var t=String(w||'');if(t=='here')return '<i class="ra at"></i><span class="rdw amb">HERE</span>';var a=own(RDIR,t);return (a===undefined?'<i class="ra" style="visibility:hidden"></i>':'<i class="ra" style="-ms-transform:rotate('+a+'deg);transform:rotate('+a+'deg)"></i>')+'<span class="rdw">'+up(t)+'</span>';}
function rmDist(n,w){n=Math.round(Number(n)||0);return String(w)=='here'||n<=0?'':n+(n==1?' TILE':' TILES');}
// a row's order carries the row's own key, looked up in the reading the row was drawn from
function rmGo(o,i){var d=R.d||{},l=o=='exit'?d.exits:o=='detail'?d.details:d.fixtures,x=l?l[i]:null;if(x===undefined||x===null)return;var dk=o=='detail'&&d.detail_keys&&d.detail_keys[i]!==undefined?d.detail_keys[i]:x;go(o,o=='exit'?x.key:o=='detail'?dk:x.id);}
function rmKey(o){go(o);flash('rm_'+o);}
function room(d){
var ex=d.exits||[],fx=d.fixtures||[],dt=d.details||[],i,h='',X,in_room=!!(d.size||ex.length||fx.length),named=!!(d.name&&String(d.name).length),txt=String(d.text||''),more=Math.round(Number(d.more)||0),w;
put('rm_hn',!in_room?'':d.described?'DESCRIBED':'NOT DESCRIBED');
$('rm_name').className=!named?'un':String(d.name).length>22?'lg':'';put('rm_name',named?esc(d.name):!in_room?'NO ROOM HERE':'UNNAMED ROOM');
put('rm_meta',in_room?'<span class="s"><span class="k">STOREY</span>'+up(d.storey_word||'')+'</span><span class="s"><span class="k">SIZE</span>'+Math.round(Number(d.size)||0)+(d.size==1?' TILE':' TILES')+'</span>':'<span class="dim">Stand in a closed room to read it.</span>');
$('rm_text').className='scr'+(txt?'':' un');
put('rm_text',!txt&&!in_room?'':'<div>'+(txt?esc(txt):d.described?'Nobody has written what this room looks like. <b>Describe This Room</b> (IC tab) can add it.':'Nobody has described this room. <b>Describe This Room</b> (IC tab) gives it a name, a sentence or two of description and details a visitor can look at.')+'</div>');
$('rm_more').style.display=more>0?'block':'none';put('rm_more','+'+more+' MORE DESCRIPTION'+(more==1?'':'S')+' - KEEP ONE IN DESCRIBE THIS ROOM');
for(i=0;i<dt.length;i++)h+='<button class="rk" onclick="rmGo(\'detail\','+i+')" title=\'Look at this detail: '+esc(dt[i])+'\'>'+esc(dt[i])+'</button>';
put('rm_dn',dt.length?String(dt.length):'');put('rm_det',h||'<div class="rnone" style="padding-top:2px">'+(d.described?'No details to look at.':'None: details come with a description.')+'</div>');
h='';for(i=0;i<ex.length;i++){X=ex[i]||{};w=rmDist(X.dist,X.dir);h+='<div class="rx" onclick="rmGo(\'exit\','+i+')" title=\'Walk to this way out: '+esc(X.name)+'\'>'+rmDir(X.dir)+'<span class="rn">'+esc(X.name)+'</span><span class="rdd">'+w+'</span><span class="rgo">WALK &gt;</span></div>';}
put('rm_xn',ex.length?String(ex.length):'');put('rm_exits',h||'<div class="rnone">'+(in_room?'No way out of this room was found.':'-')+'</div>');
h='';for(i=0;i<fx.length;i++){X=fx[i]||{};w=rmDist(X.dist,X.dir);h+='<div class="rf"><span class="rn" title=\''+esc(X.name)+'\'>'+esc(X.name)+'</span><span class="rc">'+(Number(X.count)>1?'x'+Math.round(Number(X.count)):'')+'</span>'+rmDir(X.dir)+'<span class="rdd">'+w+'</span><button class="rk first" onclick="rmGo(\'walk\','+i+')" title="Walk to it">WALK</button><button class="rk" onclick="rmGo(\'look\','+i+')" title="Look at it, as examining it does">LOOK</button></div>';}
put('rm_fn',fx.length?(fx.length>=20?'NEAREST ':'')+fx.length:'');put('rm_fix',h||'<div class="rnone">'+(in_room?'Nothing stands in this room.':'-')+'</div>');
$('rm_plan').className=d.plan?'last':'last dis';$('rm_plan').title=d.plan?'Open the building plan: B':'No building plan to show from here';
$('rm_home').style.display=d.home?'block':'none';
}
function roomSay(d){
if(!d.size&&!(d.exits||[]).length)return 'You are not standing in a closed room.';
return (d.described?'The room you stand in, as Look Around reads it.':'Nobody has described this room: Describe This Room (IC tab) names it.')+' A way out walks you to it; WALK goes to a fixture and LOOK examines it; a detail key reads it. L opens Look Around, B the building plan'+(d.home?', H your safehouse.':'.');
}

// ---- the character out on foot (context_travel.dm): TRAVEL, on the context display
// Land names, the names on the marks, the places and the finds are players' words: always through esc(), never into a script.
var TVASK=0,TVPASK=null;
// a distance the character can measure (a compass: dist >= 0) in tiles, else the reading's rough word; nothing for what lies here
function tvHas(X){return typeof X.dist=='number'&&X.dist>=0;}
function tvDd(X,w){X=X||{};if(String(w)=='here')return '<span class="rdd"></span>';if(tvHas(X))return '<span class="rdd">'+rmDist(X.dist,w)+'</span>';return '<span class="rdd"'+(X.rough?' title="Roughly: a compass gives the distance"':'')+'>'+up(X.rough||'')+'</span>';}
// A local bearing includes the floor when the destination is above or below the walker.
function tvBearing(X,w){var flat=rmDir(w)+tvDd(X,w);if(!X.floor)return flat;return (w=='here'?'':flat+' ')+'<span class="rdw">'+up(X.floor)+'</span>';}
// in this land (a way and a distance or a rough word to it), or the land it lies in
function tvNear(X){return (tvHas(X)||!!X.rough)&&(X.where=='here'||own(RDIR,String(X.where))!==undefined);}
function tvWhere(X){return tvNear(X)?tvBearing(X,X.where):'<span class="far">'+(X.where&&X.where!='elsewhere'?'IN '+up(X.where):'ELSEWHERE')+'</span>';}
// the remembered places: a row is found by its number in the reading and sends the place's own number
// its FORGET asks first, like the finds': the order goes only on a second press of the same place within three seconds
function tvPlaces(){var ps=(R.d||{}).places||[],i,h='',X,now=new Date().getTime();if(TVPASK&&now-TVPASK.t>=3000)TVPASK=null;
for(i=0;i<ps.length;i++){X=ps[i]||{};var near=tvNear(X),ask=TVPASK&&TVPASK.i==X.i&&TVPASK.n==X.name;
h+='<div class="tvp"><div class="pm'+(near?' go" onclick="tvPlace('+i+')" title="Walk to this place':'" title="Not in this land')+'"><span class="pn">'+esc(X.name)+'</span><span class="w0">'+tvWhere(X)+'</span></div><button class="rk'+(ask?' ask':'')+'" onclick="tvUnrem('+i+')" title="'+(ask?'Press again to forget this place':'Forget this place: press twice')+'">'+(ask?'SURE?':'FORGET')+'</button></div>';}
put('tv_pn',ps.length?String(ps.length):'');put('tv_places',h||'<div class="rnone">NO PLACES REMEMBERED<br><span style="font-size:11px">R remembers this spot under a name, to find the way back.</span></div>');}
function tvPlace(n){var x=((R.d||{}).places||[])[n];if(!x||!tvNear(x))return;go('goplace',x.i);}
function tvUnrem(n){var x=((R.d||{}).places||[])[n],now=new Date().getTime();if(!x)return;if(TVPASK&&TVPASK.i==x.i&&TVPASK.n==x.name&&now-TVPASK.t<3000){TVPASK=null;go('unremember',x.i);}else{TVPASK={i:x.i,n:x.name,t:now};setTimeout(function(){if(SHOWN=='travel/TRAVEL')tvPlaces();},3050);}tvPlaces();}
// REMEMBER sends no name: the game asks for it
function tvRemember(){go('remember');flash('tv_rem');}
function tvTime(s){s=Math.max(0,Math.round(Number(s)||0));var m=Math.floor(s/60),r=s%60;return m+':'+(r<10?'0':'')+r;}
// a walk key carries the mark's own id, looked up in the reading the row was drawn from: only a rally point is walked to
function tvGo(i){var ms=(R.d||{}).marks,x=ms?ms[i]:null;if(!x||x.kind!='rally')return;go('mark',x.id);}
function tvStop(){if(!(R.d||{}).route)return;go('stop');flash('tv_stop');}
// FORGET asks first: the order goes only on a second press within three seconds
function tvAsk(){var b=$('tv_forget'),any=((R.d||{}).finds||[]).length>0,ask=any&&TVASK&&new Date().getTime()-TVASK<3000;if(!ask)TVASK=0;b.className=!any?'dis':ask?'ask':'';put('tv_forget','<small>F</small>'+(ask?'FORGET ALL?':'FORGET'));b.title=!any?'No finds to forget':ask?'Press again to forget every find':'Forget every find: F, then F again';}
function tvForget(){var now=new Date().getTime();if(!((R.d||{}).finds||[]).length)return;if(TVASK&&now-TVASK<3000){TVASK=0;go('forget');flash('tv_forget');}else{TVASK=now;setTimeout(function(){if(SHOWN=='travel/TRAVEL')tvAsk();},3050);}tvAsk();}
function tvRose(d){
var cv=$('tv_rose'),g=cv.getContext('2d'),W=248,H=190,dp=Math.max(1,Math.min(3,Math.round(window.devicePixelRatio||1))),cx=W/2,cy=88,r=66,ri=r*0.55,i,p,q,sky=d.sky||{},ms=d.marks||[],rt=d.route;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
function head(deg,rad,size,inward){var a=deg*Math.PI/180,s=inward?-1:1,x=cx+Math.sin(a)*rad,y=cy-Math.cos(a)*rad,ux=Math.sin(a)*s,uy=-Math.cos(a)*s;
g.beginPath();g.moveTo(x+ux*size,y+uy*size);g.lineTo(x-uy*size*0.6,y+ux*size*0.6);g.lineTo(x+uy*size*0.6,y-ux*size*0.6);g.closePath();g.fill();}
// drawn at the screen's own pixels, so the rose stays sharp on a scaled display
if(cv.width!=W*dp){cv.width=W*dp;cv.height=H*dp;}
g.setTransform(dp,0,0,dp,0,0);g.clearRect(0,0,W,H);g.lineCap='butt';g.lineJoin='miter';if(g.setLineDash)g.setLineDash([]);
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,ri,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0,half=i%45==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?10:half?7:4)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ls=d.relative?['BOW','STBD','AFT','PORT']:['N','E','S','W'];for(i=0;i<4;i++){p=pt(i*90,r+12);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
var hd=own(RDIR,String(d.heading)),wf=sky.wind_from?own(RDIR,String(sky.wind_from)):undefined,rd=rt?own(RDIR,String(rt.dir)):undefined;
// the walk in progress, out to the rim
if(rd!==undefined){g.strokeStyle=C.amber;g.lineWidth=2;if(g.setLineDash)g.setLineDash([4,4]);seg(pt(rd,22),pt(rd,r-12));if(g.setLineDash)g.setLineDash([]);g.fillStyle=C.amber;head(rd,r-9,7,false);}
// the wind, blowing in from where it comes
if(wf!==undefined){g.strokeStyle=C.fg;g.lineWidth=3;p=pt(wf,r+2);q=pt(wf,ri+11);
var off=wf===rd?8:0,ox=Math.cos(wf*Math.PI/180)*off,oy=Math.sin(wf*Math.PI/180)*off;
g.save();g.translate(ox,oy);seg(p,q);g.fillStyle=C.fg;head(wf,ri+12,9,true);g.restore();}
// the marks, each on the inner ring where it lies: a rally point green, an enemy spotted red
for(i=ms.length-1;i>=0;i--){var M=ms[i]||{},md=own(RDIR,String(M.dir)),spot=M.kind!='rally';if(md===undefined&&M.dir!='here')continue;p=md===undefined?[cx,cy+20]:pt(md,ri);
g.fillStyle=C.bg;g.fillRect(p[0]-5,p[1]-5,10,10);g.fillStyle=spot?C.red:C.green;
if(spot){g.beginPath();g.moveTo(p[0],p[1]-5);g.lineTo(p[0]+5,p[1]);g.lineTo(p[0],p[1]+5);g.lineTo(p[0]-5,p[1]);g.closePath();g.fill();}else{g.beginPath();g.arc(p[0],p[1],4,0,Math.PI*2);g.fill();}}
// the character, a dart the way they face
g.save();g.translate(cx,cy);g.rotate((hd||0)*Math.PI/180);g.fillStyle=hd===undefined?C.dim:C.hot;
g.beginPath();g.moveTo(0,-17);g.lineTo(10,11);g.lineTo(0,5);g.lineTo(-10,11);g.closePath();g.fill();g.restore();
// the legends
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=wf!==undefined?C.fg:C.dim;g.fillText(wf!==undefined?'WIND FROM '+BRGS[sky.wind_from]:sky.wind=='calm'?'CALM':'NO WIND TO READ',6,H-5);
if(rd!==undefined){g.textAlign='right';g.fillStyle=C.amber;g.fillText('WALKING '+BRGS[rt.dir],W-6,H-5);}
}
function travel(d){
var sky=d.sky||{},gr=d.ground||[],ms=d.marks||[],ed=d.edges||[],fs=d.finds||[],rt=d.route,G=d.gear,i,h='',X,w,most=1,spots=0;
put('tv_hn',up(d.heading||''));tvRose(d);
put('tv_at','<div><span class="k">LAND</span><span class="n">'+up(d.land||'')+'</span></div><div><span class="k">UNDERFOOT</span><span class="n">'+up(d.here||'')+'</span></div>'
// what is carried of the gear that makes the page exact: lit when carried
+(G?'<div><span class="k">CARRIED</span>'+tvGear(G.compass,'COMPASS','distances in tiles','distances are rough')+tvGear(G.radio,'RADIO','the marks your group shares','only your own marks show')+tvGear(G.thermometer,'THERMO','the air temperature','the air is told by feel')+'</div>':''));
// the sky
put('tv_sn',up(sky.time||'')+(sky.time&&sky.season?' &middot; ':'')+up(sky.season||''));
$('tv_wx').className=sky.sheltered?'un':'';put('tv_wx',sky.sheltered?'UNDER COVER':up(sky.weather||'-'));
// the air: a temperature only when the character can measure it, else how it feels
var hasT=typeof sky.temp=='number',t=hasT?sky.temp:NaN,feel=String(sky.feel||'');
put('tv_skv','<div class="tvs"><span class="k">AIR</span><span class="n'+((hasT?t<=0:feel=='bitter'||feel=='freezing')?' amb':t>=35?' bad':'')+'"'+(!hasT&&feel?' title="How it feels: a thermometer gives the temperature"':'')+'>'+(hasT?Math.round(t)+' &deg;C':feel?up(feel):'-')+'</span></div><div class="tvs"><span class="k">WIND</span><span class="n">'+up(sky.wind||'-')+'</span></div><div class="tvs"><span class="k">FROM</span>'+(sky.wind_from?rmDir(sky.wind_from):'<span class="n dim">-</span>')+'</div>');
$('tv_out').className='scr'+(sky.outlook?'':' un');put('tv_out','<div>'+(sky.outlook?esc(sky.outlook):sky.sheltered?'No sky to read from under cover.':'No outlook to read.')+'</div>');
// the ground in sight
for(i=0;i<gr.length;i++)most=Math.max(most,Number((gr[i]||{}).count)||0);
for(i=0;i<gr.length&&i<4;i++){X=gr[i]||{};h+='<div class="rf"><span class="rn">'+esc(X.name)+'</span><span class="tvb"><i style="width:'+Math.round(100*(Number(X.count)||0)/most)+'%"></i></span><span class="tvc">'+Math.round(Number(X.count)||0)+'</span>'+rmDir(X.dir)+'</div>';}
put('tv_gn',gr.length?'TILES &middot; NEAREST':'');put('tv_ground',h||'<div class="rnone">NOTHING IN SIGHT</div>');
// the edges of this land that lead on
h='';for(i=0;i<ed.length;i++){X=ed[i]||{};h+='<div class="rf">'+rmDir(X.side)+'<span class="rn">'+esc(X.to)+'</span>'+tvDd(X,'')+'</div>';}
put('tv_en',ed.length?String(ed.length):'');put('tv_edges',h||'<div class="rnone">NO EDGE LEADS ON FROM HERE</div>');
// the walk and the marks
$('tv_route').className=rt?'on':'';$('tv_stop').className=rt?'stop':'dis';$('tv_stop').title=rt?'Stop walking: X':'You are not walking anywhere';
put('tv_rt',rt?'<span class="k amb">WALKING</span>'+tvBearing(rt,rt.dir)+'<span class="k">'+Math.round(Number(rt.steps)||0)+(rt.steps==1?' STEP':' STEPS')+' LEFT</span>':'<span class="k">NOT WALKING</span><span class="dim">Click the ground, or WALK to a rally point.</span>');
h='';for(i=0;i<ms.length;i++){X=ms[i]||{};var rally=X.kind=='rally';if(!rally)spots++;
h+='<div class="rf tvm'+(rally?'':' spot')+'"><span class="tvk">'+(rally?'RALLY':'ENEMY')+'</span><span class="rn">'+(X.by?'<small>BY</small>'+esc(X.by):'')+'</span>'+rmDir(X.dir)+tvDd(X,X.dir)+'<span class="tvl" title="Until it fades">'+tvTime(X.left)+'</span>'+(rally?'<button class="rk" onclick="tvGo('+i+')" title="Walk to this rally point">WALK</button>':'<span class="nok"></span>')+'</div>';}
put('tv_mn',ms.length?(spots?'<b style="font-weight:normal;background:#04090c;color:#ff7a66;padding:0 5px">'+spots+(spots==1?' ENEMY':' ENEMIES')+'</b> ':'')+ms.length:'');put('tv_marks',h||(G&&!G.radio?'<div class="rnone">NO MARKS OF YOUR OWN<br><span style="font-size:11px">A radio brings the marks your group shares.</span></div>':'<div class="rnone">NO MARKS</div>'));
// the remembered places
tvPlaces();
// the finds
h='';for(i=0;i<fs.length;i++){X=fs[i]||{};
h+='<div class="tvf"><span class="w0">'+tvWhere(X)+'</span><span class="tx">'+esc(X.text)+'</span></div>';}
put('tv_fn',fs.length?String(fs.length):'');put('tv_finds',h||'<div class="rnone">NO FINDS YET<br><span style="font-size:11px">What a prospector\'s kit, a survey, an oil seep or foraging tells you is kept here.</span></div>');
tvAsk();
}
function tvGear(has,name,gives,without){return '<span class="tvg'+(has?' on':'')+'" title="'+(has?'Carried: gives '+gives:'Not carried: '+without)+'">'+name+'</span>';}
// said in words too, for a reader that cannot see which tags are lit
function travelSay(d){
var G=d.gear,m=[];if(G){if(!G.compass)m.push('compass (distances)');if(!G.radio)m.push('radio (shared marks)');if(!G.thermometer)m.push('thermometer (air)');}
return 'The land as you know it, north up.'+(m.length?' Not carried: '+m.join(', ')+'.':G?' Compass, radio and thermometer carried.':'')+(d.route?' X stops your walk.':'')+' WALK goes to a rally point.'+' R remembers this spot'+((d.places||[]).length?'; click a place to walk there.':'.')+((d.finds||[]).length?' F twice forgets your finds.':'');
}

// ---- the character at work (context_work.dm): WORK, on the context display
// The names of what is worked on and with, the station and its job are the game's and players' words: always through esc(), never into a script.
function wkFrac(p){p=Number(p);return isNaN(p)?0:Math.max(0,Math.min(1,p));}
function wkTime(s){s=Math.max(0,Number(s)||0);return s>=60?tvTime(s)+'<span class="k">LEFT</span>':(s<10&&Math.round(s*10)%10?s.toFixed(1):String(Math.round(s)))+' S<span class="k">LEFT</span>';}
function wkOpen(){var S=(R.d||{}).station;if(!S||!S.menu)return;go('open');flash('wk_open');}
function work(d){
var A=d.action,S=d.station,h,p,t;
$('wk_asec').style.display=A?'':'none';$('wk_ssec').style.display=S?'':'none';$('wk_none').style.display=A||S?'none':'block';
if(A){p=wkFrac(A.progress);
put('wk_an','TIMED ACTION');
put('wk_act','<div id="wk_ahead"><span id="wk_pct">'+Math.round(p*100)+'%<small>DONE</small></span><span id="wk_left">'+wkTime(A.left)+'</span></div><div class="bar"><i style="width:'+Math.round(p*1000)/10+'%"></i></div>'
+'<div class="tvs"><span class="k">ON</span><span class="n'+(A.on?'':' dim')+'">'+(A.on?esc(A.on):'-')+'</span></div><div class="tvs"><span class="k">WITH</span><span class="n'+(A['with']?'':' dim')+'">'+(A['with']?esc(A['with']):'BARE HANDS')+'</span></div>');}
if(S){p=Number(S.progress);t=Number(S.left);
put('wk_sn',S.blocked?'<b style="font-weight:normal;background:#04090c;color:#ffc869;padding:0 5px">BLOCKED</b>':'');
h='<div id="wk_shead"><span id="wk_name" title=\''+esc(S.name)+'\'>'+esc(S.name)+'</span>'+rmDir(S.dir)+'</div>';
h+='<div id="wk_job"><div class="tvs"><span class="k">JOB</span><span class="n'+(S.job?'':' dim')+'">'+(S.job?esc(S.job):'NONE')+'</span></div>';
if(p>=0||t>=0)h+='<div class="wkm">'+(p>=0?'<div class="bar tall"><i style="width:'+Math.round(wkFrac(p)*1000)/10+'%"></i></div><span class="wkt">'+Math.round(wkFrac(p)*100)+'%</span>':'')+(t>=0?'<span class="wkt"'+(p>=0?'':' style="margin-left:0"')+'>'+wkTime(t)+'</span>':'')+'</div>';
h+='</div>';
if(S.blocked)h+='<div id="wk_blk"><b>BLOCKED</b>'+esc(S.blocked)+'</div>';
h+='<div id="wk_gap"></div><div id="wk_foot">'+(S.menu?'<button id="wk_open" onclick="wkOpen()" title="Open this station\'s own menu: O"><small>O</small>OPEN</button><div class="hint">Opens the station\'s own menu.</div>':'<div class="hint lone">WORKED BY HAND</div>')+'</div>';
put('wk_st',h);}
}
function workSay(d){
var A=d.action,S=d.station;
if(!A&&!S)return 'No work in hand.';
return (A?'The action in hand: how far along it is and the time left.':'')+(S?(A?' ':'')+'The station you work, its job'+(S.blocked?' and what stops it':'')+'.'+(S.menu?' O opens its menu.':' It is worked by hand.'):'');
}

// ---- the evidence display (evidence_mfd.dm): PEOPLE, THINGS, RECORDS, CASE
// Names, looks, labels, notes and places are players' words, and some arrive html-encoded
// already: evT() decodes and escapes them again, and they never go into a script. A row's
// order is found by the row's number in the reading. What is selected (EV.p the person,
// EV.cs the pins, at most two, in the order picked) outlasts the readings and is dropped
// when its id is gone; EV.ask is the order that waits for its second press.
var EV={p:null,cs:[],ask:null,sig:''},EVME='#b3a4e8';
function evDec(t){return String(t===null||t===undefined?'':t).replace(/&(amp|lt|gt|quot|apos|#\d{1,6});/g,function(m,w){return w=='amp'?'&':w=='lt'?'<':w=='gt'?'>':w=='quot'?'"':w=='apos'?'\'':String.fromCharCode(Number(w.slice(1))||32);});}
function evT(t){return esc(evDec(t));}
function evOn(p){return R.kind=='evidence'&&R.page==p&&!!R.d;}
// a list keeps its place when it is rewritten
function evPut(id,h){if(PUT[id]===h)return;var e=$(id),s=e.scrollTop;PUT[id]=h;e.innerHTML=h;if(s)e.scrollTop=s;}
function evCls(id,c){var e=$(id);if(e&&e.className!=c&&e.className!=c+' hit')e.className=c;}
// an order that asks first: it goes only on a second press of the same key within three seconds
function evAsking(k){if(EV.ask&&new Date().getTime()-EV.ask.t>=3000)EV.ask=null;return !!EV.ask&&EV.ask.k==k;}
function evAsk(k){if(evAsking(k)){EV.ask=null;return true;}EV.ask={k:k,t:new Date().getTime()};setTimeout(function(){if(SHOWN.indexOf('evidence/')==0)render();},3050);render();return false;}

// PEOPLE: the list on the left, the person picked on the right with the keys
function evPerson(){var ps=(R.d||{}).people||[],i;for(i=0;i<ps.length;i++)if(ps[i]&&ps[i].id===EV.p)return i;return -1;}
function evSel(i){var ps=(R.d||{}).people||[];if(!evOn('PEOPLE')||!ps[i])return;EV.p=ps[i].id;evPeople(R.d);}
function evStep(by){var ps=(R.d||{}).people||[],i,e,b=$('ev_plist');if(!evOn('PEOPLE')||!ps.length)return;i=Math.max(0,Math.min(ps.length-1,evPerson()+by));if(!ps[i])return;EV.p=ps[i].id;evPeople(R.d);
e=$('evp'+i);if(!e)return;if(e.offsetTop<b.scrollTop)b.scrollTop=e.offsetTop-2;else if(e.offsetTop+e.offsetHeight>b.scrollTop+b.clientHeight)b.scrollTop=e.offsetTop+e.offsetHeight-b.clientHeight+2;}
function evPin(){var i=evPerson();if(!evOn('PEOPLE')||i<0||R.d.people[i].pinned)return;go('pin',R.d.people[i].id);flash('ev_ppin');}
function evRec(){var i=evPerson();if(!evOn('PEOPLE')||i<0)return;if(!R.d.paper){mfdSay('Hold a blank sheet of paper to write a record.');return;}go('record',R.d.people[i].id);flash('ev_prec');}
function evForget(){var i=evPerson();if(!evOn('PEOPLE')||i<0)return;if(R.d.people[i].self){mfdSay("You can't forget yourself.");return;}if(evAsk('p'+R.d.people[i].id)){go('forget',R.d.people[i].id);flash('ev_pfor');}}
function evPeople(d){
var ps=d.people||[],i,X,h='',g,sel=evPerson(),nm,ask;
if(sel<0){EV.p=ps.length&&ps[0]?ps[0].id:null;sel=EV.p===null?-1:0;}
for(i=0;i<ps.length;i++){X=ps[i]||{};
g=(X.self?tag('you',EVME):X.name?'':tag('stranger',C.dim))+(X.faded?tag('fading',C.amber):'')+(X.masked?tag('masked',C.fg):'')+(X.pinned?tag('pinned',C.green):'');
h+='<div class="evr" id="evp'+i+'" onclick="evSel('+i+')"><div class="evm"><span class="evn">'+(X.name?evT(X.name)+(X.look?'<em>'+evT(X.look)+'</em>':''):evT(cap(evDec(X.look||(X.self?'yourself':'someone')))))+'</span><span class="evs">'+(X.self?'<span class="k">YOURSELF</span>':X.seen?'<span class="k">SEEN</span>'+evT(X.seen):'<span class="k">NOT SEEN</span>')+(X.where?'<span class="k at">AT</span>'+evT(X.where):'')+'</span></div><div class="evg">'+g+'</div></div>';}
put('ev_pn',ps.length?ps.length+(d.max?' / '+Math.round(Number(d.max)||0):''):'');
evPut('ev_plist',h||'<div class="evnone">NOBODY REMEMBERED<small>The people you take note of and those whose names you learn are kept here.</small></div>');
for(i=0;i<ps.length;i++)evCls('evp'+i,'evr'+(ps[i]&&ps[i].self?' me':ps[i]&&ps[i].name?'':' un')+(i==sel?' sel':''));
X=sel>=0?ps[sel]||{}:null;h='';
if(X){nm=X.names||[];
h='<div id="ev_pname"'+(X.name?'':' class="un"')+'>'+(X.name?evT(X.name):X.self?'YOU':'STRANGER')+'</div>';
if(X.look)h+='<div id="ev_plook">'+evT(cap(evDec(X.look)))+'</div>';
if(X.self)h+='<div class="evb"><div class="evme">This is you.</div></div>';
else h+='<div class="evb"><div class="evk"><span class="k">LAST SEEN</span><span class="v">'+(X.seen?evT(X.seen):'-')+'</span></div><div class="evk"><span class="k">WHERE</span><span class="v">'+(X.where?evT(X.where):'-')+'</span></div></div>';
h+='<div class="evb"><span class="k evh">NAMES YOU KNOW</span>';
for(i=0;i<nm.length;i++)h+='<div class="evk"><span class="k">'+up(evDec((nm[i]||{}).k))+'</span><span class="v">'+evT((nm[i]||{}).v)+'</span>'+(X.self?'':'<span class="t">'+up(evDec((nm[i]||{}).t))+'</span>')+'</div>';
if(!nm.length)h+='<div class="dim">'+(X.name||X.self?'-':'You have not learned their name.')+'</div>';
h+='</div>';
if(X.faded&&!X.self)h+='<div class="evw"><b>FADING</b>Your memory of them is fading: it takes a close look to know them.</div>';
if(X.masked)h+='<div class="evw cy"><b>MASKED</b>You saw them put on a mask.</div>';}
else h='<div class="evnone">NOBODY PICKED</div>';
put('ev_pd',h);put('ev_pk',X?(X.pinned?'ON THE CASE BOARD':''):'');
ask=!!X&&evAsking('p'+X.id);
evCls('ev_ppin',!X||X.pinned?'dis':'');put('ev_ppin','<small>P</small>'+(X&&X.pinned?'PINNED':'PIN TO CASE'));$('ev_ppin').title=X&&X.pinned?'Already on your case board':X&&X.self?'Pin yourself to your case board: P':'Pin them to your case board: P';
evCls('ev_prec','last'+(!X||!d.paper?' dis':''));$('ev_prec').title=d.paper?'Write what you know of '+(X&&X.self?'yourself':'them')+' on the blank sheet you hold: R':'Hold a blank sheet of paper to write a record';
ask=ask&&!X.self;
evCls('ev_pfor','last'+(!X||X.self?' dis':ask?' ask':''));put('ev_pfor','<small>F</small>'+(ask?'SURE? PRESS AGAIN TO FORGET':'FORGET'));$('ev_pfor').title=X&&X.self?'You cannot forget yourself':'Forget them, with every name you know: F, then F again';
put('ev_phint',!X?'':d.paper?'A blank sheet is in your hand: WRITE RECORD sets down what you know of '+(X.self?'yourself':'them')+'.':'Hold a blank sheet of paper to write a record.');
}

// THINGS: a row a thing, with its own keys
function evThing(i){return evOn('THINGS')?(R.d.things||[])[i]:null;}
function evTPin(i){var X=evThing(i);if(X&&!X.pinned)go('pin',X.id);}
function evTForget(i){var X=evThing(i);if(X&&evAsk('t'+X.id))go('forget',X.id);}
function evThings(d){
var ts=d.things||[],i,X,h='',ask;
for(i=0;i<ts.length;i++){X=ts[i]||{};ask=evAsking('t'+X.id);
h+='<div class="evt"><span class="e1" title=\''+evT(X.label)+'\'>'+evT(X.label)+'</span><span class="e2">'+(X.where?evT(X.where):'-')+'</span><span class="e3">'+(X.seen?evT(X.seen):'-')+'</span><button class="rk'+(X.pinned?' dis':'')+'" onclick="evTPin('+i+')" title="'+(X.pinned?'Already on your case board':'Pin it to your case board')+'">'+(X.pinned?'PINNED':'PIN')+'</button><button class="rk'+(ask?' ask':'')+'" onclick="evTForget('+i+')" title="'+(ask?'Press again to forget it':'Forget it: press twice')+'">'+(ask?'SURE?':'FORGET')+'</button></div>';}
put('ev_tn',ts.length?String(ts.length):'');
evPut('ev_tlist',h||'<div class="evnone">NOTHING REMEMBERED<small>The things you choose to remember are kept here.</small></div>');
}

// RECORDS: the person records carried or within reach
function evRecord(i){return evOn('RECORDS')?(R.d.records||[])[i]:null;}
function evRead(i){var X=evRecord(i);if(X)go('read',X.ref);}
function evCopy(i){var X=evRecord(i);if(!X)return;if(!R.d.paper){mfdSay('Hold a blank sheet of paper to copy a record.');return;}go('copy',X.ref);}
function evRecords(d){
var rs=d.records||[],i,X,h='',n;
for(i=0;i<rs.length;i++){X=rs[i]||{};n=Math.round(Number(X.prints)||0);
h+='<div class="evt'+(X.readable?'':' nr')+'"><span class="e1" title=\''+evT(X.name)+'\'>'+(X.readable?'':tag('cannot read',C.amber))+evT(X.name)+'</span><span class="e4">'+(X.written?evT(X.written):'-')+'</span><span class="e5'+(n?'':' dim')+'">'+(n?n+(n==1?' CARD':' CARDS'):'-')+'</span><span class="e6'+(X.notes?'':' dim')+'">'+(X.notes?'YES':'-')+'</span><span class="e7'+(X.carried?'':' dim')+'">'+(X.carried?'CARRIED':'IN REACH')+'</span><span class="e8 '+(X.known?'ok':'dim')+'">'+(X.known?'YES':'NO')+'</span><button class="rk" onclick="evRead('+i+')" title="'+(X.readable?'Take it in hand and read it':'It is written in a language you do not know')+'">READ</button><button class="rk'+(d.paper?'':' dis')+'" onclick="evCopy('+i+')" title="'+(d.paper?'Copy it onto the blank sheet you hold':'Hold a blank sheet of paper to copy a record')+'">COPY</button></div>';}
put('ev_rn',rs.length?String(rs.length):'');
evPut('ev_rlist',h||'<div class="evnone">NO RECORDS AT HAND<small>The person records you carry or that lie within reach are listed here.</small></div>');
put('ev_rfoot','<span class="tvg'+(d.paper?' on':'')+'">'+(d.paper?'BLANK SHEET IN HAND':'NO BLANK SHEET IN HAND')+'</span><div class="hint">'+(d.paper?'COPY writes a record out again on the sheet you hold.':'Hold a blank sheet of paper to copy a record.')+' KNOWN: you remember the person it is about.</div>');
}

// CASE: the board. The pins hang round its edge in the order pinned, clockwise from the
// top left, so the strings cross the open middle; a string between two pins of one side sags inward.
function evPinAt(id){var ps=evOn('CASE')?R.d.pins||[]:[],i;for(i=0;i<ps.length;i++)if(ps[i]&&ps[i].id===id)return i;return -1;}
function evLinkOf(a,b){var ls=(R.d||{}).links||[],i,L;for(i=0;i<ls.length;i++){L=ls[i]||{};if((L.a===a&&L.b===b)||(L.a===b&&L.b===a))return L;}return null;}
function evPick(i){var X=evOn('CASE')?(R.d.pins||[])[i]:null,j;if(!X)return;for(j=0;j<EV.cs.length;j++)if(EV.cs[j]===X.id){EV.cs.splice(j,1);evCase(R.d);return;}EV.cs.push(X.id);if(EV.cs.length>2)EV.cs.shift();evCase(R.d);}
function evNone(){if(!EV.cs.length)return;EV.cs=[];if(evOn('CASE'))evCase(R.d);}
function evLinkSel(i){var L=evOn('CASE')?(R.d.links||[])[i]:null;if(!L||evPinAt(L.a)<0||evPinAt(L.b)<0)return;EV.cs=[L.a,L.b];evCase(R.d);}
function evLink(){var s=EV.cs,v;if(!evOn('CASE')||s.length!=2||evLinkOf(s[0],s[1]))return;v=s[0]+'|'+s[1];if(v.length>60){mfdSay('Those two pins cannot be linked from this display.');return;}go('link',v);flash('ev_klink');}
function evNote(){if(!evOn('CASE')||EV.cs.length!=1)return;go('note',EV.cs[0]);flash('ev_knote');}
function evUnpin(){if(!evOn('CASE')||EV.cs.length!=1)return;go('unpin',EV.cs[0]);flash('ev_kunpin');}
function evCut(i){var L=evOn('CASE')?(R.d.links||[])[i]:null;if(L)go('unlink',L.i);}
function evClear(){if(!evOn('CASE')||!(R.d.pins||[]).length)return;if(evAsk('clear')){EV.cs=[];go('clear');flash('ev_clear');}}
function evLay(n,W,H){
var out=[],pad=12,ch=40,gx=8,gy=10,room=Math.max(0,H-2*pad-2*(ch+gy*2)),maxRow=Math.max(1,Math.floor((W-2*pad+gx)/(104+gx))),maxSide=Math.max(1,Math.floor((room+gy)/(ch+gy))),rows,sides,top,bot,rgt,lft,cw,y0=pad+ch+gy*2,y1=H-pad-ch-gy*2,i,x,y;
if(!n)return out;
rows=n==1||n==3?1:n==2?0:Math.round(n*W/(W+room));rows=Math.min(rows,2*maxRow);sides=n-rows;
if(sides>2*maxSide){sides=2*maxSide;rows=n-sides;}
top=Math.ceil(rows/2);bot=rows-top;rgt=Math.ceil(sides/2);lft=sides-rgt;
cw=Math.max(40,Math.floor(Math.min(172,W*0.3,(W-2*pad-(Math.max(top,1)-1)*gx)/Math.max(top,1))));
for(i=0;i<top;i++){x=Math.round(pad+(i+0.5)*(W-2*pad)/top-cw/2);out.push({x:x,y:pad,w:cw,ax:x+cw/2,ay:pad+ch+7,s:0});}
for(i=0;i<rgt;i++){y=Math.round(y0+(i+0.5)*(y1-y0)/rgt-ch/2);out.push({x:W-pad-cw,y:y,w:cw,ax:W-pad-cw-7,ay:y+ch/2,s:1});}
for(i=0;i<bot;i++){x=Math.round(W-pad-(i+0.5)*(W-2*pad)/bot-cw/2);out.push({x:x,y:H-pad-ch,w:cw,ax:x+cw/2,ay:H-pad-ch-7,s:2});}
for(i=0;i<lft;i++){y=Math.round(y1-(i+0.5)*(y1-y0)/lft-ch/2);out.push({x:pad,y:y,w:cw,ax:pad+cw+7,ay:y+ch/2,s:3});}
return out;
}
function evCase(d){
var ps=d.pins||[],ls=d.links||[],n=ps.length,i,X,L,P,o,th,h='',s=[],box=$('ev_box'),W=box.clientWidth,H=box.clientHeight,lay=evLay(n,W,H),a,b,pair,ask,mp=Math.round(Number(d.max_pins)||0),ml=Math.round(Number(d.max_links)||0);
for(i=0;i<EV.cs.length;i++)if(evPinAt(EV.cs[i])>=0)s.push(EV.cs[i]);EV.cs=s;
for(i=0;i<n;i++){X=ps[i]||{};P=lay[i];o=s[0]===X.id?1:s[1]===X.id?2:0;th=X.kind=='thing';
h+='<div class="evc'+(o?' s':'')+'" style="left:'+P.x+'px;top:'+P.y+'px;width:'+P.w+'px" onclick="evPick('+i+')" title=\''+evT(X.label)+(X.note?': '+evT(X.note):'')+'\'><span class="a"><i class="'+(th?'t':'p')+'"></i>'+evT(X.label)+'</span><span class="b'+(X.note?'':' no')+'">'+(X.note?evT(X.note):th?'THING':'PERSON')+'</span>'+(o&&s.length>1?'<b>'+o+'</b>':'')+'</div>';}
put('ev_pins',h);$('ev_empty').style.display=n?'none':'block';
put('ev_cn',n+(mp?' / '+mp:'')+(n==1?' PIN':' PINS'));
a=s.length?ps[evPinAt(s[0])]:null;b=s.length>1?ps[evPinAt(s[1])]:null;pair=b?evLinkOf(a.id,b.id):null;h='';
if(b){h='<div class="evsl"><span class="n">1</span><span class="l">'+evT(a.label)+'</span></div><div class="evsl"><span class="n">2</span><span class="l">'+evT(b.label)+'</span></div><div id="ev_spair">'+(pair?'<span class="k">TIED BY</span>'+(pair.label?evT(pair.label):'<span class="dim">a string with no label</span>'):'<span class="k">NOT TIED</span><span class="dim">LINK ties a string between them and asks what links them.</span>')+'</div>';}
else if(a){o=0;for(i=0;i<ls.length;i++)if(ls[i]&&(ls[i].a===a.id||ls[i].b===a.id))o++;
h='<div class="evsl"><i class="'+(a.kind=='thing'?'t':'p')+'"></i><span class="l">'+evT(a.label)+'</span><span class="k">'+(a.kind=='thing'?'THING':'PERSON')+'</span></div><div id="ev_snote"'+(a.note?'':' class="no"')+'>'+(a.note?evT(a.note):'No note. NOTE writes a few words under this pin.')+'</div><div id="ev_sfoot">'+(o?o+(o==1?' STRING':' STRINGS')+' TIED TO IT':'NO STRING TIED TO IT')+'</div>';}
else h='<div class="evnone">'+(n?'NO PIN PICKED<small>Click a pin to pick it. Pick two and LINK ties a string between them.</small>':'-')+'</div>';
put('ev_sel',h);put('ev_sn',b?'2 PINS':a?'1 PIN':'');
evCls('ev_klink',b&&!pair&&(!ml||ls.length<ml)?'':'dis');$('ev_klink').title=pair?'These two are tied already':b?'Tie a string between the two pins: L':'Pick two pins to link them';
evCls('ev_knote',a&&!b?'':'dis');$('ev_knote').title='Write a short note under the pin picked: N';
evCls('ev_kunpin','last'+(a&&!b?'':' dis'));$('ev_kunpin').title='Take the pin picked off the board, with its strings: U';
h='';for(i=0;i<ls.length;i++){L=ls[i]||{};o=evPinAt(L.a);th=evPinAt(L.b);P=(s[0]===L.a||s[1]===L.a?1:0)+(s[0]===L.b||s[1]===L.b?1:0);
h+='<div class="evl'+(P==2?' sel':P?' tch':'')+'"><div class="pm" onclick="evLinkSel('+i+')" title="Pick the two pins of this string"><span class="pn">'+evT(o>=0?ps[o].label:'?')+'<u>-</u>'+evT(th>=0?ps[th].label:'?')+'</span><span class="pl'+(L.label?'':' no')+'">'+(L.label?evT(L.label):'NO LABEL')+'</span></div><button class="rk" onclick="evCut('+i+')" title="Cut this string">CUT</button></div>';}
put('ev_ln',ls.length+(ml?' / '+ml:''));
evPut('ev_links',h||'<div class="rnone">NO STRINGS TIED<br><span style="font-size:11px">Pick two pins and press LINK.</span></div>');
ask=n>0&&evAsking('clear');
put('ev_cft',ask?'PRESS AGAIN TO TAKE IT ALL DOWN':ls.length?'A ROW PICKS ITS PINS':'');
evCls('ev_clear',!n?'dis':ask?'ask':'');put('ev_clear',ask?'SURE?':'CLEAR BOARD');$('ev_clear').title='Take every pin and string off the board: press twice';
evBoard(ps,ls,lay,s,W,H,!!pair);
}
function evBoard(ps,ls,lay,s,W,H,tied){
var cv=$('ev_cv'),dp=Math.max(1,Math.min(3,Math.round(window.devicePixelRatio||1))),sig,g,i,j,k,L,a,b,A,B,mx,my,q,geo=[],taken=[],x,y,w,t,T=[0.5,0.42,0.58,0.34,0.66,0.26,0.74,0.2,0.8,0.14,0.86],hit,lv,p,cx=W/2,cy=H/2;
if(W<50||H<50)return;
for(i=0;i<ls.length;i++){L=ls[i]||{};a=evPinAt(L.a);b=evPinAt(L.b);if(a<0||b<0||a==b||!lay[a]||!lay[b])continue;A=lay[a];B=lay[b];
mx=(A.ax+B.ax)/2;my=(A.ay+B.ay)/2;k=A.s==B.s?0.5:0.1;
lv=(s[0]===L.a||s[1]===L.a?1:0)+(s[0]===L.b||s[1]===L.b?1:0);
geo.push({A:A,B:B,qx:mx+(cx-mx)*k,qy:my+(cy-my)*k,lv:lv,t:evDec(L.label||'')});}
sig=JSON.stringify([W,H,dp,lay,geo,s,tied]);if(sig===EV.sig&&cv.width==W*dp)return;EV.sig=sig;
if(cv.width!=W*dp||cv.height!=H*dp){cv.width=W*dp;cv.height=H*dp;}
cv.style.width=W+'px';cv.style.height=H+'px';
g=cv.getContext('2d');g.setTransform(dp,0,0,dp,0,0);g.globalAlpha=1;if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.bg;g.fillRect(0,0,W,H);g.lineCap='round';g.lineJoin='round';g.textBaseline='alphabetic';g.textAlign='center';
g.fillStyle=C.grid;for(y=15;y<H;y+=24)for(x=15;x<W;x+=24)g.fillRect(x,y,1,1);
var col=[s.length?C.ring:C.mid,C.fg,C.hot],wid=[1.25,1.5,2.25];
for(lv=0;lv<3;lv++)for(i=0;i<geo.length;i++){q=geo[i];if(q.lv!=lv)continue;g.strokeStyle=col[lv];g.lineWidth=wid[lv];g.beginPath();g.moveTo(q.A.ax,q.A.ay);g.quadraticCurveTo(q.qx,q.qy,q.B.ax,q.B.ay);g.stroke();}
// the two picked, not tied yet: where the string would run
if(s.length==2&&!tied){A=lay[evPinAt(s[0])];B=lay[evPinAt(s[1])];if(A&&B){g.strokeStyle=C.hot;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([5,5]);g.beginPath();g.moveTo(A.ax,A.ay);g.lineTo(B.ax,B.ay);g.stroke();if(g.setLineDash)g.setLineDash([]);}}
// the labels: the lit strings choose their place first, and each keeps clear of the pins and of the labels set down
g.font='11px '+FONT;
for(i=0;i<lay.length;i++)taken.push([lay[i].x-3,lay[i].y-3,lay[i].x+lay[i].w+3,lay[i].y+43]);
for(lv=2;lv>=0;lv--)for(i=0;i<geo.length;i++){q=geo[i];if(q.lv!=lv||!q.t)continue;t=q.t;
while(t.length>4&&g.measureText(t).width>Math.min(190,W*0.36))t=t.slice(0,-3)+'..';
w=Math.ceil(g.measureText(t).width)+12;p=null;
for(j=0;j<T.length;j++){k=T[j];x=(1-k)*(1-k)*q.A.ax+2*k*(1-k)*q.qx+k*k*q.B.ax;y=(1-k)*(1-k)*q.A.ay+2*k*(1-k)*q.qy+k*k*q.B.ay;
x=Math.max(w/2+3,Math.min(W-w/2-3,x));hit=false;
for(a=0;a<taken.length;a++)if(x-w/2<taken[a][2]&&x+w/2>taken[a][0]&&y-9<taken[a][3]&&y+9>taken[a][1]){hit=true;break;}
if(!p||!hit)p=[x,y];if(!hit)break;}
taken.push([p[0]-w/2-2,p[1]-10,p[0]+w/2+2,p[1]+10]);q.p=p;q.w=w;q.s=t;}
for(lv=0;lv<3;lv++)for(i=0;i<geo.length;i++){q=geo[i];if(q.lv!=lv||!q.p)continue;x=Math.round(q.p[0]-q.w/2)+0.5;y=Math.round(q.p[1]-8)+0.5;
g.fillStyle=lv?'#0d2630':C.bg;g.fillRect(x,y,q.w,16);g.strokeStyle=lv==2?C.hot:lv?C.fg:s.length?C.ring:C.mid;g.lineWidth=1;g.strokeRect(x,y,q.w,16);
g.fillStyle=lv?C.hot:s.length?C.stub:C.fg;g.fillText(q.s,x+q.w/2,y+12);}
// the pin each card hangs by, where its strings are tied
for(i=0;i<lay.length;i++){p=ps[i]&&(s[0]===ps[i].id||s[1]===ps[i].id);g.beginPath();g.arc(lay[i].ax,lay[i].ay,p?4.5:3.5,0,Math.PI*2);g.fillStyle=p?C.hot:C.fg;g.fill();g.lineWidth=1.5;g.strokeStyle=C.bg;g.stroke();}
}
function evSay(d){
if(R.page=='PEOPLE')return (d.masked_world===false?'Names are not hidden in this land. ':'')+'Everyone you remember, the last seen first. Click a row for what you know of them; up and down move along the list. P pins them to the case, R writes a record on a blank sheet in hand, F forgets them.';
if(R.page=='THINGS')return 'The things you chose to remember, the last seen first. PIN puts one on the case board; FORGET asks again before it lets it go.';
if(R.page=='RECORDS')return 'The person records you carry or that lie within reach. READ takes one in hand and opens it; COPY writes it out again on a blank sheet you hold.';
if(R.page=='CASE')return 'Your case board. Click a pin to pick it and a second to pair them: L ties a string between the two and asks what links them, N writes a note under one pin, U takes it down, Esc lets go.';
return '';
}
function evKey(k,rep){
if(SHOWN=='evidence/PEOPLE'){if(k==38||k==40){evStep(k==40?1:-1);return true;}
if(k==80||k==82||k==70){if(!rep){if(k==80)evPin();else if(k==82)evRec();else evForget();}return true;}}
else if(SHOWN=='evidence/CASE'&&(k==76||k==78||k==85||k==27)){if(!rep){if(k==76)evLink();else if(k==78)evNote();else if(k==85)evUnpin();else evNone();}return true;}
return false;
}
mfdMountHtml("<div class='pg' id='p_room_ROOM'><div style='display:flex;height:100%'>\n<div class='col' id='rm_left'>\n<div class='sec secf' style='margin-bottom:6px'><h2>THIS ROOM <span id='rm_hn'></span></h2><div class='in' id='rm_in'><div id='rm_name'></div><div id='rm_meta'></div><div class='scr' id='rm_text'></div><div id='rm_more' style='display:none'></div></div></div>\n<div class='sec' id='rm_dsec'><h2>DETAILS <span id='rm_dn'></span></h2><div class='scr' id='rm_det'></div></div>\n<div class='pkeys' id='rm_keys'><button id='rm_around' onclick=\"rmKey('around')\" title='Open Look Around for this room: L'><small>L</small>LOOK AROUND</button><button class='last' id='rm_plan' onclick=\"rmKey('plan')\" title='Open the building plan: B'><small>B</small>BUILDING PLAN</button></div>\n<button id='rm_home' onclick=\"rmKey('home')\" title='Open the safehouse display: H' style='display:none'><small>H</small>SAFEHOUSE</button>\n</div>\n<div class='col' id='rm_right'>\n<div class='sec'><h2>WAYS OUT <span id='rm_xn'></span></h2><div class='scr' id='rm_exits'></div></div>\n<div class='sec secf'><h2>FIXTURES <span id='rm_fn'></span></h2><div class='in scr' id='rm_fix'></div></div>\n</div></div></div>\n<div class='pg' id='p_travel_TRAVEL'><div style='display:flex;height:100%'>\n<div class='col' id='tv_left'>\n<div class='sec'><h2>HEADING <span id='tv_hn'></span></h2><canvas id='tv_rose' width='248' height='190'></canvas><div id='tv_at'></div></div>\n<div class='sec secf'><h2>SKY <span id='tv_sn'></span></h2><div class='in' id='tv_sky'><div id='tv_wx'></div><div id='tv_skv'></div><div class='scr' id='tv_out'></div></div></div>\n</div>\n<div class='col' id='tv_right'>\n<div id='tv_top'><div class='sec' id='tv_gsec'><h2>GROUND IN SIGHT <span id='tv_gn'></span></h2><div id='tv_ground'></div></div><div class='sec'><h2>WAYS ON <span id='tv_en'></span></h2><div class='scr' id='tv_edges'></div></div></div>\n<div class='sec' id='tv_msec'><h2>MARKS &amp; ROUTE <span id='tv_mn'></span></h2><div id='tv_route'><div id='tv_rt'></div><button id='tv_stop' onclick=\"tvStop()\" title='Stop walking: X'><small>X</small>STOP</button></div><div class='scr' id='tv_marks'></div></div>\n<div id='tv_bot'><div class='sec secf' id='tv_psec'><h2>PLACES <span id='tv_pn'></span></h2><div class='scr' id='tv_places'></div><div id='tv_pfoot'><span>CLICK ONE TO WALK</span><button id='tv_rem' onclick=\"tvRemember()\" title='Remember this spot under a name: R'><small>R</small>REMEMBER</button></div></div>\n<div class='sec secf' id='tv_fsec'><h2>FINDS <span id='tv_fn'></span></h2><div class='scr' id='tv_finds' style='flex:1 1 0;min-height:0'></div><div id='tv_ffoot'><span>YOUR OWN, NEWEST FIRST</span><button id='tv_forget' onclick=\"tvForget()\" title='Forget every find: F, then F again'><small>F</small>FORGET</button></div></div></div>\n</div></div></div>\n<div class='pg' id='p_work_WORK'><div class='col'>\n<div class='sec' id='wk_asec'><h2>IN HAND <span id='wk_an'></span></h2><div id='wk_act'></div></div>\n<div class='sec secf' id='wk_ssec'><h2>STATION <span id='wk_sn'></span></h2><div id='wk_st'></div></div>\n<div id='wk_none'>NO WORK IN HAND</div>\n</div></div>\n<div class='pg' id='p_evidence_PEOPLE'><div style='display:flex;height:100%'>\n<div class='col' id='ev_pl'>\n<div class='sec secf'><h2>PEOPLE YOU REMEMBER <span id='ev_pn'></span></h2><div class='in scr' id='ev_plist'></div></div>\n</div>\n<div class='col' id='ev_pr'>\n<div class='sec secf'><h2>PERSON <span id='ev_pk'></span></h2><div class='in' id='ev_pbody'><div id='ev_pd'></div><div id='ev_pkeys'><div class='pkeys'><button id='ev_ppin' onclick=\"evPin()\"><small>P</small>PIN TO CASE</button><button class='last' id='ev_prec' onclick=\"evRec()\"><small>R</small>WRITE RECORD</button></div><div class='pkeys'><button class='last' id='ev_pfor' onclick=\"evForget()\"><small>F</small>FORGET</button></div><div class='hint' id='ev_phint'></div></div></div></div>\n</div></div></div>\n<div class='pg' id='p_evidence_THINGS'><div class='col'>\n<div class='sec secf'><h2>THINGS YOU REMEMBER <span id='ev_tn'></span></h2><div class='evhd scr'><span class='e1'>THING</span><span class='e2'>WHERE</span><span class='e3'>LAST SEEN</span><span class='e9'></span></div><div class='in scr' id='ev_tlist'></div><div class='evfoot'><div class='hint'>PIN puts a thing on your case board. FORGET asks again as SURE? before it lets it go.</div></div></div>\n</div></div>\n<div class='pg' id='p_evidence_RECORDS'><div class='col'>\n<div class='sec secf'><h2>PERSON RECORDS AT HAND <span id='ev_rn'></span></h2><div class='evhd scr'><span class='e1'>SUBJECT</span><span class='e4'>WRITTEN</span><span class='e5'>PRINTS</span><span class='e6'>NOTES</span><span class='e7'>WHERE</span><span class='e8'>KNOWN</span><span class='e9'></span></div><div class='in scr' id='ev_rlist'></div><div class='evfoot' id='ev_rfoot'></div></div>\n</div></div>\n<div class='pg' id='p_evidence_CASE'><div style='display:flex;height:100%'>\n<div class='col' id='ev_cb'><div class='sec fill secf'><h2>CASE BOARD <span id='ev_cn'></span></h2><div class='cvbox' id='ev_box'><canvas id='ev_cv' width='10' height='10' onclick='evNone()'></canvas><div id='ev_pins'></div><div class='evnone' id='ev_empty'>NOTHING PINNED<small>PIN a person on PEOPLE or a thing on THINGS to start a case.</small></div></div></div></div>\n<div class='col' id='ev_cs'>\n<div class='sec'><h2>SELECTED <span id='ev_sn'></span></h2><div id='ev_sel'></div><div class='pkeys' id='ev_ckeys'><button id='ev_klink' onclick=\"evLink()\"><small>L</small>LINK</button><button id='ev_knote' onclick=\"evNote()\"><small>N</small>NOTE</button><button class='last' id='ev_kunpin' onclick=\"evUnpin()\"><small>U</small>UNPIN</button></div></div>\n<div class='sec secf'><h2>STRINGS <span id='ev_ln'></span></h2><div class='scr' id='ev_links'></div><div id='ev_cfoot'><span id='ev_cft'></span><button id='ev_clear' onclick=\"evClear()\">CLEAR BOARD</button></div></div>\n</div></div></div>");
mfdRegister({'room/ROOM':room,'travel/TRAVEL':travel,'work/WORK':work,'evidence/PEOPLE':evPeople,'evidence/THINGS':evThings,'evidence/RECORDS':evRecords,'evidence/CASE':evCase});
