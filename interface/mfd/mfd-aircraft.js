// ---- the aircraft's pages: FLIGHT, ILS and AUTO
var FKEYS=[[87,'throttle_up'],[38,'throttle_up'],[83,'throttle_down'],[40,'throttle_down'],[65,'left'],[37,'left'],[68,'right'],[39,'right'],[81,'climb'],[33,'climb'],[69,'descend'],[34,'descend']];
function dirv(w){w=String(w||'').toUpperCase();return w=='NORTH'?[0,1]:w=='SOUTH'?[0,-1]:w=='EAST'?[1,0]:w=='WEST'?[-1,0]:null;}
function clock(s){s=Math.max(0,Math.round(Number(s)||0));if(s>=6000)return '<small>OVER</small> 99 <small>min</small>';var m=Math.floor(s/60),r=s%60;return m+':'+(r<10?'0':'')+r+' <small>min</small>';}
function fig(n){n=Number(n)||0;return num(n,n%1?1:0);}
function key(id,label,k,act,on,cls){return '<button id="'+id+'" class="'+(cls||'')+(on?'':' dis')+'"'+(on?' onclick="'+act+'"':'')+'>'+(k?'<u>'+k+'</u>':'')+label+'</button>';}
function watching(d){return d.pilot?'':'<div class="watch">WATCHING - only the pilot works the controls</div>';}
function canvasIn(box,cv){
var W=box.clientWidth,H=box.clientHeight;if(W<50||H<50)return null;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.globalAlpha=1;if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.bg;g.fillRect(0,0,W,H);g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';return g;
}
function dart(g,x,y,v,s,col){
var fx=v[0],fy=-v[1],qx=-fy,qy=fx;
g.fillStyle=col;g.strokeStyle=C.bg;g.lineWidth=2;g.beginPath();g.moveTo(x+fx*s*1.5,y+fy*s*1.5);g.lineTo(x-fx*s+qx*s,y-fy*s+qy*s);g.lineTo(x-fx*s*0.4,y-fy*s*0.4);g.lineTo(x-fx*s-qx*s,y-fy*s-qy*s);g.closePath();g.stroke();g.fill();
}
function warnsH(ws){
var i,h='';
for(i=0;i<ws.length;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w" style="color:'+wc+';border-left-color:'+wc+'" title="'+esc(ws[i][0])+'">'+esc(ws[i][0])+'</div>';}
return h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
}

// ---- FLIGHT
function fly(name){if(R.kind=='aircraft'&&R.page=='FLIGHT'&&R.d&&R.d.pilot)go('control',name);}
function flight(d){
var h='',i,up=!!d.airborne,heli=!!d.heli,p=!!d.pilot,gear=Number(d.gear)||0,top=Math.max(1,Number(d.top)||0,gear),stall=Number(d.stall)||0,land=Number(d.land)||0;
var st=String(d.state||''),alt=Number(d.alt)||0,clr=Number(d.clear)||0,ter=d.terrain===undefined||d.terrain===null?null:Number(d.terrain);
tape(d);
put('f_clr',up?'CLEAR '+num(clr):'ON THE GROUND')
h=cell('HEIGHT',num(alt),'','odd')+cell('TARGET',num(d.target),up&&Number(d.target)!=alt?'amb':'','even');
h+=cell('GROUND',num(d.ground),'','odd')+cell('CLEAR',up?num(clr):'<small>- -</small>',up&&clr<=1?'bad':up&&clr<=2?'amb':'','even');
h+=cell('AHEAD',ter===null?'<small>- -</small>':num(ter),ter!==null&&ter>=alt?'bad':'','odd')+cell('CEILING',num(d.ceiling),up&&alt>=Number(d.ceiling)?'amb':'','even');
put('f_hts',h)
// the state she flies in, and who flies her
$('f_state').className='an '+(st=='HIGH'||st=='LOW'?'cyan':st=='TAKEOFF'?'amber':st=='TAXI'?'':'off');
put('f_state','FLIGHT STATE<b>'+(esc(st)||'- -')+'</b>')
$('f_auto').className='an r '+(d.auto?'green':'off');
put('f_auto','AUTOPILOT<b>'+(d.auto?esc(d.auto):'OFF')+'</b>')
// heading
arose(d.heading);
put('f_rwy','RUNWAY NUMBER '+esc(d.hdg_rwy||'- -'))
put('f_hw',esc(d.heading||'- -'))
put('f_hc',cell('AS A RUNWAY',esc(d.hdg_rwy||'- -'),'','wide')+cell('THRUST',d.reverse?'REVERSE':'FORWARD',d.reverse?'amb':'','wide'))
// throttle against the stall and the landing gears
put('f_gear',gear?'GEAR '+gear+' OF '+top:'IDLE')
var low=up&&gear<stall;h='';
for(i=0;i<=top;i++)h+='<div class="nt'+(i==0?' zero':'')+(i==top?' last':'')+(i<stall?' fst':'')+(i>0&&i<=land?' fld':'')+(low?' low':'')+(i<=gear&&(i>0||gear==0)?' lit':'')+'">'+(i==0?'IDLE':i)+'</div>';
put('f_notches',h)
put('f_marks','<span class="bad">'+(stall>0?'STALLS UNDER '+stall:'')+'</span><span class="ok">LANDS AT '+land+' OR UNDER</span>')
put('f_spd','<div class="ft"><span class="k">THROTTLE</span><b'+(low?' class="bad"':up&&gear>land?'':up?' class="ok"':'')+'>'+gear+' <small>OF '+top+(d.reverse?' REVERSE':'')+'</small></b></div><div class="ft r"><span class="k">GROUND SPEED</span><b>'+num(d.tps,1)+' <small>tiles/s</small></b></div>')
// engine and fuel
var tank=Number(d.tank)||0,fuel=Number(d.fuel)||0,share=tank>0?fuel/tank:0,en=d.endurance;
put('f_eng',tank>0?pct(share)+' %':'')
h=bar('FUEL',share,num(fuel,fuel<100&&fuel%1?1:0)+' <small>/ '+fig(tank)+' units</small>',[[0.2,0]],0.2);
h+='<div class="fts" style="margin-top:0"><div class="ft"><span class="k">ENDURANCE</span><b'+(en!==null&&en!==undefined&&en<60?' class="bad"':'')+'>'+(en===null||en===undefined?'<small>'+(up?'ENGINE OFF':'ON THE GROUND')+'</small>':clock(en))+'</b></div>';
h+='<div class="ft r"><span class="k">ENGINE</span><b class="'+(d.engine?'ok':up?'bad':'dim')+'">'+(d.engine?'RUNNING':'OFF')+'</b></div></div>';
if(d.aero){var ar=d.aero,wd=Number(ar.wind)||0;
h+='<div class="fts"><div class="ft"><span class="k">GLIDES</span><b'+(ar.gliding?' class="bad"':'')+'>'+(ar.reach!==null&&ar.reach!==undefined?num(ar.reach)+' <small>tiles</small>':num(ar.glide)+' <small>tiles a level</small>')+'</b></div>';
h+='<div class="ft r"><span class="k">'+(wd<0?'TAILWIND':'HEADWIND')+'</span><b>'+(wd?num(Math.abs(wd))+' <small>m/s</small>':'<small>NONE</small>')+'</b></div></div>';}
put('f_fuel',h)
// every warning
var ws=d.warn||[];put('f_wn',ws.length?String(ws.length):'')
vList('f_warns',warnsH(ws))
// the pilot's keys
h=key('fk_throttle_up','THROTTLE UP','W','fly(\'throttle_up\')',p,'wide');
h+=key('fk_left','TURN LEFT','A','fly(\'left\')',p)+key('fk_right','TURN RIGHT','D','fly(\'right\')',p);
h+=key('fk_throttle_down','THROTTLE DOWN','S','fly(\'throttle_down\')',p,'wide');
h+=key('fk_climb',up||heli?'CLIMB':'TAKEOFF','Q','fly(\'climb\')',p,!up&&st=='TAKEOFF'?'on':'')+key('fk_descend','DESCEND','E','fly(\'descend\')',p);
var ae=d.aero;if(ae&&ae.flaps!==null&&ae.flaps!==undefined)h+=key('fk_flaps',ae.flaps?'FLAPS DOWN':'FLAPS UP','','fly(\'flaps\')',p,'wide'+(ae.flaps?' on':''));
if(d.jump)h+=key('fk_jump',(d.jump[1]?'STOP JUMP':'JUMP')+' ('+num(d.jump[0])+')','','fly(\'jump\')',p,'wide'+(d.jump[1]?' on':''));
put('f_ctl',h);put('f_who',p?'PILOT':'WATCHING');put('f_note',watching(d))
put('f_help',p?'Keys work while this window has the focus. W S or up down: throttle. A D or left right: turn. Q E or PageUp PageDown: '+(up||heli?'climb':'takeoff')+' and descend.':'')
}
function arose(word){
var cv=$('f_rose'),g=cv.getContext('2d'),W=cv.width,cx=W/2,cy=W/2,r=36,v=dirv(word),i,names=[['N',0,1],['E',1,0],['S',0,-1],['W',-1,0]];
g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,W);
g.strokeStyle=C.ring;g.lineWidth=2;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';
for(i=0;i<8;i++){var a=i*Math.PI/4,m=i%2==0;g.strokeStyle=m?C.fg:C.dim;g.lineWidth=m?2:1;g.beginPath();g.moveTo(cx+Math.sin(a)*(r-1),cy-Math.cos(a)*(r-1));g.lineTo(cx+Math.sin(a)*(r-(m?7:4)),cy-Math.cos(a)*(r-(m?7:4)));g.stroke();}
for(i=0;i<4;i++){var on=v&&v[0]==names[i][1]&&v[1]==names[i][2];g.fillStyle=on?C.amber:C.dim;g.font=(on?'bold ':'')+'11px '+FONT;g.fillText(names[i][0],cx+names[i][1]*(r+10),cy-names[i][2]*(r+10));}
if(v)dart(g,cx,cy,v,13,C.hot);else{g.fillStyle=C.dim;g.fillText('?',cx,cy);}
}
function tape(d){
var box=$('f_tapebox'),cv=$('f_tape'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,up=!!d.airborne,alt=Number(d.alt)||0,tgt=Number(d.target)||0,gnd=Number(d.ground)||0,ceil=Number(d.ceiling)||0,ter=d.terrain===undefined||d.terrain===null?null:Number(d.terrain),v;
var top=Math.max(20,ceil,alt,tgt,ter||0),pt=22,pb=22,ax=40,x1=W-8,S=(H-pt-pb)/top,hw=58;
function Y(n){return Math.round(H-pb-n*S)+0.5;}
// over her ceiling
if(ceil>0&&ceil<top){g.fillStyle='rgba(255,93,74,0.10)';g.fillRect(ax+1,pt,x1-ax-1,Y(ceil)-pt);}
// the ground under her, and the highest ground ahead beside it
g.fillStyle=C.bed;g.fillRect(ax+1,Y(gnd),x1-ax-1,Y(0)-Y(gnd)+4);
if(ter!==null&&ter>gnd){var tc=ter>=alt?C.red:C.amber;g.fillStyle=ter>=alt?'rgba(255,93,74,0.22)':'rgba(255,181,61,0.14)';g.fillRect(x1-hw,Y(ter),hw,Y(gnd)-Y(ter));
g.strokeStyle=tc;g.lineWidth=2;g.beginPath();g.moveTo(x1-hw,Y(gnd));g.lineTo(x1-hw,Y(ter));g.lineTo(x1,Y(ter));g.stroke();
g.font='bold 10px '+FONT;g.textAlign='right';g.fillStyle=tc;g.fillText('AHEAD '+num(ter),x1-3,Y(ter)-5);}
g.strokeStyle=C.mid;g.lineWidth=2;g.beginPath();g.moveTo(ax+1,Y(gnd));g.lineTo(ter!==null&&ter>gnd?x1-hw:x1,Y(gnd));g.stroke();
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;
if(Y(0)-Y(gnd)>=15)g.fillText('GROUND '+num(gnd),ax+8,Y(0)-2);
// the ceiling
if(ceil>0){g.strokeStyle=C.red;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([6,4]);g.beginPath();g.moveTo(ax+1,Y(ceil));g.lineTo(x1,Y(ceil));g.stroke();if(g.setLineDash)g.setLineDash([]);
g.textAlign='right';g.fillStyle=C.red;g.fillText('CEILING '+num(ceil),x1-3,Y(ceil)-5);}
// the scale
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.moveTo(ax+0.5,pt-8);g.lineTo(ax+0.5,H-pb+8);g.stroke();
g.textAlign='right';
for(v=0;v<=top;v++){var major=v%5==0,ty=Y(v);g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;g.beginPath();g.moveTo(ax-(major?9:5),ty);g.lineTo(ax,ty);g.stroke();
if(major){g.fillStyle=C.dim;g.fillText(String(v),ax-13,ty+3.5);}}
g.textAlign='left';g.fillStyle=C.dim;g.fillText('LEVELS',4,11);
if(!up){g.textAlign='center';g.fillStyle=C.dim;g.font='11px '+FONT;g.fillText('ON THE GROUND',ax+(x1-ax)/2,pt+(H-pt-pb)/2);}
// how far she clears the ground
var ya=Y(alt),bx=ax+104;
if(up&&alt>gnd&&Y(gnd)-ya>10){g.strokeStyle=C.dim;g.lineWidth=1;g.beginPath();g.moveTo(bx,ya);g.lineTo(bx,Y(gnd)-2);g.moveTo(bx-4,ya);g.lineTo(bx+4,ya);g.moveTo(bx-4,Y(gnd)-2);g.lineTo(bx+4,Y(gnd)-2);g.stroke();}
// the height she is set to hold
if(up){var yt=Y(tgt);g.strokeStyle=C.fg;g.fillStyle=C.bg;g.lineWidth=2;g.beginPath();g.moveTo(ax+2,yt);g.lineTo(ax+11,yt-6);g.lineTo(ax+11,yt+6);g.closePath();g.fill();g.stroke();
if(Math.abs(yt-ya)>=24&&tgt>gnd){g.font='bold 10px '+FONT;g.fillStyle=C.fg;g.textAlign='left';g.fillText('TARGET '+num(tgt),ax+16,yt+3.5);}}
// her own height
var col=up?C.hot:C.dim;g.fillStyle=col;g.beginPath();g.moveTo(ax+2,ya);g.lineTo(ax+14,ya-15);g.lineTo(ax+86,ya-15);g.lineTo(ax+86,ya+15);g.lineTo(ax+14,ya+15);g.closePath();g.fill();
g.fillStyle=C.bg;g.font='bold 24px '+FONT;g.textAlign='center';g.fillText(num(alt),ax+50,ya+8.5);
}

// ---- ILS
function atune(i){var as=(R.d&&R.d.approaches)||[];if(R.kind=='aircraft'&&R.page=='ILS'&&R.d.pilot&&i>=0&&i<as.length&&as[i].key!=R.d.tuned)go('tune',as[i].key);}
function acall(i){var cs=(R.d&&R.d.calls)||[];if(R.kind=='aircraft'&&R.page=='ILS'&&R.d.pilot&&i>=0&&i<cs.length)go('call',cs[i][1]);}
function ils(d){
var i,h='',p=!!d.pilot,tuned=d.tuned!==undefined&&d.tuned!==null,sig=tuned&&!!d.signal,gs=sig&&!!d.gs,as=d.approaches||[],cs=d.calls||[],cur=-1;
for(i=0;i<as.length;i++)if(tuned&&as[i].key==d.tuned)cur=i;
var name=tuned?String(d.name||(cur>=0?as[cur].name:'')||''):'',ld=Number(d.loc_dev)||0,gd=Number(d.gs_dev)||0;
put('i_sig',!tuned?'RECEIVER OFF':!sig?'NO SIGNAL':gs?'COURSE AND GLIDE PATH':'COURSE ONLY')
xpointer(d,tuned,sig,gs,ld,gd);
// approach mode's lamps and the markers
put('i_ga',d.go_arounds?num(d.go_arounds)+(d.go_arounds==1?' GO-AROUND':' GO-AROUNDS'):'')
put('i_mode',lampH('ARMED',d.coupled?'lit':'')+lampH('LOC',d.captured?'green':'')+lampH('GS',d.gs_captured?'green':'')+lampH('FLARE',d.flare?'amber':'')+lampH('SLOW',d.slow?'green':''))
put('i_mk',lampH('OM OUTER',d.marker>=1?'lit':'')+lampH('MM MIDDLE',d.marker==2?'amber':''))
h=cell('GO-AROUNDS',num(d.go_arounds||0),d.go_arounds?'amb':'','wide')+cell('LANDING THROTTLE','GEAR '+num(d.land_gear)+' <small>OR UNDER</small>',d.slow?'ok':'amb','wide');
h+=cell('FLIGHT PLAN',d.plan?'SET':'<small>NONE</small>',d.plan?'ok':'','wide');
put('i_slow',h)
// the tuned approach
put('i_land',tuned?'LAND HEADING '+esc(d.land||'- -'):'')
put('i_name',tuned?esc(name):'<span class="dim">NONE TUNED</span>')
h=cell(tuned&&!d.has_gs?'ALONG THE BEAM':'TO TOUCHDOWN',sig?num(d.dist)+' <small>tiles</small>':'<small>- -</small>','','wide');
h+=cell('GLIDE PATH',gs?num(d.gs_path):'<small>'+(tuned&&!d.has_gs?'NONE HERE':'- -')+'</small>','','wide');
h+=cell('HEIGHT',d.airborne?num(d.alt):'<small>ON THE GROUND</small>',gs&&gd!=0?'amb':gs?'ok':'','wide');
h+=cell('HEADING',esc(d.heading||'- -'),sig&&!d.heading_ok?'amb':sig?'ok':'','wide');
put('i_figs',h)
var b=$('i_band'),bc='off',bt='NOT TUNED',bs=as.length?'Click an approach to tune it.':'No approach to be had here.';
if(tuned&&!sig){bc='amber';bt='NO SIGNAL';bs=cur>=0&&!as[cur].lit?'Its localizer is dark.':'Fly into the beam over the approach.';}
else if(sig&&!d.heading_ok){bc='amber';bt='TURN TO RUNWAY';bs='Land heading '+String(d.land||'').toLowerCase()+'.';}
else if(sig&&d.flare){bc='green';bt='FLARE';bs='Landing.';}
else if(sig){bc='green';bt='ON COURSE';bs=!gs?(d.has_gs?'No glide path yet.':'Course only: no glide path here.'):gd>0?fig(gd)+' above the glide path: descend.':gd<0?fig(-gd)+' below the glide path: climb.':'On the glide path.';}
b.className='an '+bc;b.innerHTML='<b>'+bt+'</b>'+esc(bs);
// the receiver's keys
h='';
if(d.fixed)h+=key('ik_appr',d.coupled?'DISC':'APPR','','go(\'approach\')',p,d.coupled?'on':'');
h+=key('ik_off','ILS OFF','','go(\'ils_off\')',p&&(tuned||!!d.plan),d.fixed?'':'wide');
for(i=0;i<cs.length&&i<4;i++)h+='<button id="ic'+i+'" class="wide tall'+(p?'':' dis')+'"'+(p?' onclick="acall('+i+')"':'')+' title="'+esc(cs[i][0])+'">SEND WORD<small>'+esc(cs[i][0])+'</small></button>';
put('i_ctl',h);put('i_who',p?'PILOT':'WATCHING');put('i_note',watching(d))
var e=d.edge;
$('i_edge').style.display=e?'block':'none';
put('i_edge',e?'<span class="k">EDGE AHEAD &middot; '+num(e.tiles)+' TILES</span><span class="v '+(e.state=='READY'?'ok':e.state=='CLOSED'?'bad':'amb')+'" title="'+esc(e.place)+'">'+esc(e.place).toUpperCase()+' &middot; '+esc(borderWord(e))+'</span>':'')
// what she can tune, nearest first
var room=Math.max(2,Math.floor(($('i_list').clientHeight-8)/32)),show=[];
for(i=0;i<as.length;i++)show.push(i);
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(cur>=room-1)show[room-2]=cur;}
h='';for(i=0;i<show.length;i++){var a=as[show[i]];h+='<div class="tg'+(show[i]==cur?' on':'')+(a.lit?'':' dark')+(p?'':' ro')+'"'+(p?' onclick="atune('+show[i]+')"':'')+' title="'+esc(a.name)+'"><span class="tk">'+esc(a.land||'')+'</span><span class="tn">'+esc(a.name)+'</span><span class="tw">'+(a.lit?(a.gs?'GS':'LOC'):'DARK')+'</span><span class="ta">'+num(a.dist)+'</span></div>';}
if(more>0)h+='<div class="tg more"><span class="tn">'+(more+1)+' more beyond</span></div>';
vList('i_list',h||'<div class="dim" style="padding:4px 2px;line-height:16px">No approach is to be had in this land.</div>')
}
function xpointer(d,tuned,sig,gs,ld,gd){
var box=$('i_xpbox'),cv=$('i_xp'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.min(W,H)/2-10,f=r*0.76,i;
function flag(t,x,y){g.font='bold 12px '+FONT;var w=g.measureText(t).width+12;g.fillStyle=C.red;g.fillRect(x-w/2,y-9,w,18);g.fillStyle=C.bg;g.textAlign='center';g.fillText(t,x,y+4);}
// the face: a dot a tile off the centreline, a dot a level off the path
g.fillStyle='#050d12';g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.fill();
g.strokeStyle=C.ring;g.lineWidth=2;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();g.moveTo(cx-f,cy+0.5);g.lineTo(cx+f,cy+0.5);g.moveTo(cx+0.5,cy-f);g.lineTo(cx+0.5,cy+f);g.stroke();
g.strokeStyle=C.dim;g.lineWidth=1.5;
for(i=-5;i<=5;i++){if(!i)continue;g.beginPath();g.arc(cx+i*f/5,cy,3,0,Math.PI*2);g.stroke();}
for(i=-4;i<=4;i++){if(!i)continue;g.beginPath();g.arc(cx,cy+i*f/4,3,0,Math.PI*2);g.stroke();}
// the needles: where the path and the beam lie from her
if(gs){var ys=cy+Math.max(-1,Math.min(1,gd/4))*f;g.strokeStyle=Math.abs(gd)>=4?C.amber:C.hot;g.lineWidth=3;g.beginPath();g.moveTo(cx-f-8,ys);g.lineTo(cx+f+8,ys);g.stroke();}
if(sig){var xs=cx-Math.max(-1,Math.min(1,ld/5))*f;g.strokeStyle=Math.abs(ld)>=5?C.amber:C.hot;g.lineWidth=3;g.beginPath();g.moveTo(xs,cy-f-8);g.lineTo(xs,cy+f+8);g.stroke();}
// her own mark
g.strokeStyle=C.amber;g.lineWidth=3;g.beginPath();g.moveTo(cx-26,cy);g.lineTo(cx-9,cy);g.moveTo(cx+9,cy);g.lineTo(cx+26,cy);g.moveTo(cx,cy-9);g.lineTo(cx,cy-16);g.stroke();
g.lineWidth=2;g.beginPath();g.arc(cx,cy,6,0,Math.PI*2);g.stroke();
if(!sig)flag('LOC',cx,cy-f*0.62);
if(!gs)flag('GS',cx+f*0.62,cy);
if(!tuned){g.font='12px '+FONT;g.fillStyle='#050d12';g.fillRect(cx-70,cy+f*0.62-12,140,17);g.fillStyle=C.amber;g.textAlign='center';g.fillText('NO APPROACH TUNED',cx,cy+f*0.62);}
// what the needles say, in the corners
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='left';g.fillText('LOCALIZER',6,13);g.textAlign='right';g.fillText('GLIDE PATH',W-6,13);
g.font='bold 11px '+FONT;
g.textAlign='left';g.fillStyle=sig?(ld?C.amber:C.green):C.dim;g.fillText(sig?(ld?fig(Math.abs(ld))+(ld>0?' RIGHT':' LEFT'):'CENTRE'):'- -',6,27);
g.textAlign='right';g.fillStyle=gs?(gd?C.amber:C.green):C.dim;g.fillText(gs?(gd?fig(Math.abs(gd))+(gd>0?' HIGH':' LOW'):'ON PATH'):'- -',W-6,27);
g.fillStyle=C.amber;
if(sig&&ld){g.textAlign='left';g.fillText(ld>0?'FLY LEFT':'FLY RIGHT',6,H-8);}
if(gs&&gd){g.textAlign='right';g.fillText(gd>0?'DESCEND':'CLIMB',W-6,H-8);}
}

// ---- AUTO
function apick(i){var ds=(R.d&&R.d.dests)||[];if(R.kind=='aircraft'&&R.page=='AUTO'&&R.d.pilot&&i>=0&&i<ds.length&&!(R.d.pick&&R.d.pick.key==ds[i].key))go('pick',ds[i].key);}
function auto(d){
var i,h='',p=!!d.pilot,plan=d.plan||null,pk=d.pick||null,ds=d.dests||[],st=String(d.status||'OFF'),cut=st.indexOf(':');
var head=cut>0?st.slice(0,cut):st,tail=cut>0?st.slice(cut+1).replace(/^\s+/,''):st=='OFF'?'No flight plan, no approach: flown by hand.':'';
$('a_stat').className='an '+(st=='OFF'?'off':d.flare?'amber':'green');
put('a_stat','<b>'+esc(head)+'</b>'+esc(tail))
put('a_fuel','<b>'+fig(d.fuel)+' <small>units</small></b>FUEL IN THE TANK')
put('a_size',num(d.w)+' x '+num(d.h)+' tiles &middot; HEADING '+esc(d.heading||'- -'))
aplot(d,plan);
// the plan's legs, the runway last
h='';
if(plan){var legs=plan.legs||[],cur=-1,n=4;for(i=0;i<legs.length;i++)if(legs[i].now)cur=i;
var from=Math.max(0,Math.min(cur<0?0:cur,legs.length-n)),to=Math.min(legs.length,from+n);
put('a_pl',legs.length?(cur>=0?'LEG '+(cur+1)+' OF '+legs.length:legs.length+(legs.length==1?' LEG':' LEGS')):'IN THIS LAND')
if(from>0)h+='<div class="it dim"><span class="n dim">..</span><span class="t">'+from+(from==1?' leg':' legs')+' before</span></div>';
for(i=from;i<to;i++)h+='<div class="it'+(i==cur?' now':'')+'"><span class="n">'+(i+1)+'</span><span class="t" title="'+esc(legs[i].place)+'">'+esc(legs[i].place).toUpperCase()+' &middot; '+esc(legs[i].side)+' EDGE</span></div>';
if(to<legs.length)h+='<div class="it dim"><span class="n dim">..</span><span class="t">'+(legs.length-to)+(legs.length-to==1?' leg':' legs')+' more</span></div>';
h+='<div class="it'+(cur<0&&plan.here?' now':'')+'" style="border-bottom:0"><span class="n">END</span><span class="t" title="'+esc(plan.runway)+'">'+esc(plan.runway)+' &middot; LAND '+esc(plan.land)+(plan.here?'':' &middot; '+esc(plan.place).toUpperCase())+'</span></div>';}
else{put('a_pl','');h='<div class="it dim" style="border-bottom:0"><span class="t">'+(d.coupled?'No flight plan: approach mode flies her.':'No flight plan is set.')+'</span></div>';}
if(d.coupled)h+='<div class="lamps" style="margin-top:5px;margin-bottom:-4px">'+lampH('ARMED','lit')+lampH('LOC',d.captured?'green':'')+lampH('GS',d.gs_captured?'green':'')+lampH('FLARE',d.flare?'amber':'')+(d.go_arounds?lampH(num(d.go_arounds)+' ROUND','amber'):'')+'</div>';
put('a_legs',h)
// the trip to the runway picked, before it is set
if(pk){var need=Number(pk.need)||0,held=Number(pk.held)||0,full=Math.max(need,held,1)*1.08,x=Number(pk.crossings)||0;
put('a_trip',num(pk.tiles)+' tiles'+(x?' &middot; '+x+(x==1?' crossing':' crossings'):''))
h='<div class="gr"><span class="k">FUEL NEEDED</span><span class="v'+(pk.short?' bad':'')+'">'+fig(need)+' <small>/ '+fig(held)+' held'+(pk.short?' - SHORT':'')+'</small></span></div>';
h+='<div class="bar" style="margin-bottom:6px"><i style="width:'+(need/full*100)+'%;background:'+(pk.short?C.red:C.fg)+'"></i><b class="g2" style="left:'+(held/full*100)+'%"></b></div>';
h+='<div id="a_sum" title="'+esc(pk.summary||'')+'">'+esc(pk.summary||'')+'</div>';}
else{put('a_trip','');h='<div class="dim" style="font-size:11px;line-height:14px;padding-bottom:2px">'+(ds.length?'Click a runway above to reckon the trip and its fuel before the plan is set.':'No runway to fly to is known. REFRESH looks again.')+'</div>';}
put('a_pick',h)
// the keys
h=key('ak_set','SET PLAN','','go(\'set\')',p&&!!pk)+key('ak_force','SET ANYWAY','','go(\'force\')',p&&!!pk&&!!pk.short,'stop');
h+=key('ak_cancel','CANCEL','','go(\'cancel\')',p&&(!!plan||!!d.coupled))+key('ak_refresh','REFRESH','','go(\'refresh\')',p);
put('a_ctl',h);put('a_who',p?'PILOT':'WATCHING');put('a_note',watching(d))
// the runways a plan can end on
var room=Math.max(2,Math.floor(($('a_dests').clientHeight-8)/27)),show=[],sel=-1;
for(i=0;i<ds.length;i++){show.push(i);if(pk&&ds[i].key==pk.key)sel=i;}
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(sel>=room-1)show[room-2]=sel;}
h='';for(i=0;i<show.length;i++){var t=ds[show[i]],tx=Number(t.crossings)||0;h+='<div class="tg sm'+(show[i]==sel?' on':'')+(p?'':' ro')+'"'+(p?' onclick="apick('+show[i]+')"':'')+' title="'+esc(t.place)+': '+esc(t.runway)+'"><span class="tk">'+(tx?'AWAY':'HERE')+'</span><span class="tn">'+esc(t.runway)+(tx?' &middot; '+esc(t.place).toUpperCase():'')+'</span><span class="ta">'+tx+'</span></div>';}
if(more>0)h+='<div class="tg sm more"><span class="tn">'+(more+1)+' more beyond</span></div>';
vList('a_dests',h||'<div class="dim" style="padding:4px 2px;line-height:16px">No runway is known in this land or the lands she can reach.</div>')
}
function aplot(d,plan){
var box=$('a_plotbox'),cv=$('a_plot'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,w=Math.max(1,Number(d.w)||1),hh=Math.max(1,Number(d.h)||1),pad=24,S=Math.min((W-pad*2)/w,(H-pad*2)/hh),x0=Math.round((W-w*S)/2),y0=Math.round((H+hh*S)/2),x1=x0+w*S,yt=y0-hh*S,i,v;
function P(x,y){return [x0+(Math.max(0.5,Math.min(w+0.5,x))-0.5)*S,y0-(Math.max(0.5,Math.min(hh+0.5,y))-0.5)*S];}
var taken=[];
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var tw=g.measureText(text).width+6,lx=x,k,m,hit;
if(lx+tw>x1-2)lx=x-tw-24;if(lx<x0+2)lx=x0+2;
if(y<yt+12)y=yt+12;if(y>y0-4)y=y0-4;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+tw>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,tw]);
g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,tw,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
// the land, north up
var step=w>320?100:w>130?50:w>60?20:10;
g.fillStyle='#050d12';g.fillRect(x0,yt,w*S,hh*S);
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();
for(v=step;v<w;v+=step){g.moveTo(Math.round(x0+v*S)+0.5,yt);g.lineTo(Math.round(x0+v*S)+0.5,y0);}
for(v=step;v<hh;v+=step){g.moveTo(x0,Math.round(y0-v*S)+0.5);g.lineTo(x1,Math.round(y0-v*S)+0.5);}
g.stroke();
g.strokeStyle=C.mid;g.lineWidth=1.5;g.strokeRect(x0+0.5,yt+0.5,w*S-1,hh*S-1);
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='center';
g.fillText('N',(x0+x1)/2,yt-7);g.fillText('S',(x0+x1)/2,y0+14);g.fillText('W',x0-11,(yt+y0)/2+3);g.fillText('E',x1+11,(yt+y0)/2+3);
g.textAlign='left';g.fillText('GRID '+step+' TILES',x0,y0+14);
var here=Number(d.x)>0&&Number(d.y)>0?P(Number(d.x),Number(d.y)):null,goal=d.goal&&d.goal.length>1?P(Number(d.goal[0]),Number(d.goal[1])):null;
var td=plan&&plan.here&&plan.tx?P(Number(plan.tx),Number(plan.ty)):null,aim=goal||td;
// the way the plan flies from here
if(here&&aim){g.strokeStyle=C.amber;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([6,5]);g.beginPath();g.moveTo(here[0],here[1]);g.lineTo(aim[0],aim[1]);g.stroke();if(g.setLineDash)g.setLineDash([]);}
// the runways, each with the way it is landed on
var ss=d.strips||[];
for(i=0;i<ss.length;i++){var s=ss[i],sp=P(Number(s.x),Number(s.y)),sv=dirv(s.land),mine=!!td&&plan.runway==s.name,sc=mine?C.amber:C.fg;
g.strokeStyle=sc;g.fillStyle=sc;
if(sv){var fx=sv[0],fy=-sv[1],qx=-fy,qy=fx;
g.lineWidth=3;g.beginPath();g.moveTo(sp[0]+qx*7,sp[1]+qy*7);g.lineTo(sp[0]-qx*7,sp[1]-qy*7);g.stroke();
g.lineWidth=2;g.beginPath();g.moveTo(sp[0],sp[1]);g.lineTo(sp[0]+fx*15,sp[1]+fy*15);g.stroke();
g.beginPath();g.moveTo(sp[0]+fx*21,sp[1]+fy*21);g.lineTo(sp[0]+fx*13+qx*4.5,sp[1]+fy*13+qy*4.5);g.lineTo(sp[0]+fx*13-qx*4.5,sp[1]+fy*13-qy*4.5);g.closePath();g.fill();}
else g.fillRect(sp[0]-4,sp[1]-4,8,8);
label(String(s.name||''),sp[0]+(sv&&sv[0]>0?-10-g.measureText(String(s.name||'')).width-6:12),sp[1]+(sv&&sv[0]?-8:4),sc,mine);}
// where the plan lands, or the edge this leg flies for
if(td){g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.arc(td[0],td[1],10,0,Math.PI*2);g.stroke();
var known=false;for(i=0;i<ss.length;i++)if(ss[i].name==plan.runway)known=true;
if(!known)label(String(plan.runway||'LAND'),td[0]+14,td[1]+4,C.amber,1);}
if(goal){g.fillStyle=C.bg;g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.moveTo(goal[0],goal[1]-8);g.lineTo(goal[0]+8,goal[1]);g.lineTo(goal[0],goal[1]+8);g.lineTo(goal[0]-8,goal[1]);g.closePath();g.fill();g.stroke();
var side='';if(plan&&plan.legs)for(i=0;i<plan.legs.length;i++)if(plan.legs[i].now)side=String(plan.legs[i].side||'')+' ';
label(side+'EDGE',goal[0]+13,goal[1]+4,C.amber,1);}
// her
if(here){var hv=dirv(d.heading);if(hv)dart(g,here[0],here[1],hv,8,C.hot);else{g.fillStyle=C.hot;g.beginPath();g.arc(here[0],here[1],5,0,Math.PI*2);g.fill();}
label(d.airborne?'HER':'HER, ON THE GROUND',here[0]+14,here[1]+16,C.hot);}
else{g.fillStyle=C.dim;g.textAlign='center';g.font='11px '+FONT;g.fillText('HER PLACE IS NOT KNOWN',(x0+x1)/2,(yt+y0)/2);}
}
// ---- TRAFFIC
function tfAnswer(v){if(R.kind=='aircraft'&&R.page=='TRAFFIC'&&R.d&&R.d.pilot)go('answer',v);}
function tfRel(c){if(c.bare)return '- -';var r=Number(c.rel)||0;return r>0?'+'+fig(r):r<0?'-'+fig(-r):'LEVEL';}
function tfCol(c){return c.level>1?C.red:c.level?C.amber:c.bare?C.dim:C.fg;}
function traffic(d){
var i,h='',p=!!d.pilot,cs=d.contacts||[],al=Number(d.alert)||0,x=!!d.xpdr,worst=null,st=$('tf_stat');
for(i=0;i<cs.length;i++)if(!worst||(Number(cs[i].level)||0)>(Number(worst.level)||0))worst=cs[i];
var line=worst?(worst.bare?'Unidentified':String(worst.name||''))+': '+num(worst.dist)+' tiles'+(worst.bare?'':', '+(Number(worst.rel)>0?fig(worst.rel)+' above':Number(worst.rel)<0?fig(-worst.rel)+' below':'at her height')):'';
if(!x){st.className='an amber';st.innerHTML='<b>NO TRANSPONDER</b>Fit one to see the aircraft near her.';}
else if(al>1){st.className='an red';st.innerHTML='<b>TRAFFIC CLOSE</b>'+esc(line);}
else if(al){st.className='an amber';st.innerHTML='<b>TRAFFIC NEAR</b>'+esc(line);}
else if(cs.length){st.className='an green';st.innerHTML='<b>'+cs.length+' IN RANGE</b>Nearest: '+esc(line);}
else{st.className='an off';st.innerHTML='<b>CLEAR</b>No aircraft within '+num(d.range)+' tiles.';}
put('tf_own','<b>'+(d.airborne?fig(d.alt):'<small>GROUND</small>')+'</b>'+(d.airborne?'HER HEIGHT':'NOT FLYING'))
put('tf_rng',num(d.range)+' TILES &middot; '+(!x?'RECEIVER DARK':d.radar?'WITH GROUND RADAR':'TRANSPONDERS ONLY'))
tfPlot(d,cs);
// the aircraft near her, nearest first
var room=Math.max(2,Math.floor(($('tf_list').clientHeight-8)/27)),more=cs.length-room,n=more>0?room-1:cs.length;
for(i=0;i<n;i++){var c=cs[i],col=tfCol(c);h+='<div class="tg sm ro" style="border-color:'+(c.level?col:'#0e2a33')+'" title="'+esc(c.bare?'Unidentified aircraft':c.name+', '+c.type)+'"><span class="tk" style="color:'+col+'">'+tfRel(c)+'</span><span class="tn">'+(c.bare?'UNIDENTIFIED':up(c.name)+' &middot; '+up(c.type))+'</span><span class="tw">'+up(c.heading||'')+'</span><span class="ta">'+num(c.dist)+'</span></div>';}
if(more>0)h+='<div class="tg sm more"><span class="tn">'+(more+1)+' more beyond</span></div>';
vList('tf_list',h||'<div class="dim" style="padding:4px 2px;line-height:16px">'+(x?'No aircraft in range.':'Nothing shows without a transponder.')+'</div>')
// the tower's last call and the pilot's answers
h=d.call?'<div class="lk">THE TOWER CALLED</div><div id="tf_words" title="'+esc(d.call)+'">'+esc(d.call)+'</div>':'<div class="dim" style="font-size:11px;line-height:14px;padding-bottom:4px">'+(d.tower?'A tower has her on its picture. No call yet.':'No tower has her on its picture.')+'</div>';
if(d.answer)h+='<div class="lk" style="margin-top:4px">ANSWERED: <span style="color:'+C.green+'">'+up(d.answer)+'</span></div>';
put('tf_call',h)
var on=p&&x&&!!d.tower;
h=key('tfk_wilco','WILCO','','tfAnswer(\'wilco\')',on&&!!d.call)+key('tfk_unable','UNABLE','','tfAnswer(\'unable\')',on&&!!d.call);
h+=key('tfk_again','SAY AGAIN','','tfAnswer(\'again\')',on&&!!d.call)+key('tfk_land','REQ LAND','','tfAnswer(\'land\')',on);
put('tf_ctl',h);put('tf_who',p?'PILOT':'WATCHING');put('tf_note',watching(d))
}
// ---- WEAPONS
function wp(order,v){if(R.kind=='aircraft'&&R.page=='WEAPONS'&&R.d&&R.d.pilot)go(order,v);}
function wpDrop(v){wp('weapon',v);}
function wpKind(i){var ks=(R.d&&R.d.kinds)||[];if(i<0)wp('bomb_kind','any');else if(i<ks.length)wp('bomb_kind',ks[i].key);}
function wpMode(v){wp('bomb_mode',v);}
function weapons(d){
var i,j,h='',p=!!d.pilot,air=!!d.airborne,rs=d.racks||[],ks=d.kinds||[],any=!d.choice;
for(i=0;i<rs.length;i++){var r=rs[i],hs=r.held||[],t='';for(j=0;j<hs.length;j++)t+=(j?', ':'')+(hs[j][1]>1?hs[j][1]+' x ':'')+esc(hs[j][0]);
h+='<div class="tg sm ro" title="'+t+'"><span class="tk">'+esc(r.side)+'</span><span class="tn"'+(t?'':' style="color:'+C.dim+'"')+'>'+(t||'Empty')+'</span><span class="ta">'+num(r.used)+'<small>/'+num(r.room)+'</small></span></div>';}
vList('wp_racks',h||'<div class="dim" style="padding:4px 2px">She has no racks.</div>')
h='';
for(i=-1;i<ks.length;i++){var on=i<0?any:ks[i].key==d.choice;if(i<0&&ks.length<2)continue;
h+='<div class="tg sm'+(on?' on':'')+(p?'':' ro')+'"'+(p?' onclick="wpKind('+i+')"':'')+'><span class="tn">'+(i<0?'Whatever hangs first':esc(ks[i].name))+'</span>'+(i<0?'':'<span class="ta">'+num(ks[i].count)+'</span>')+'</div>';}
vList('wp_kinds',h||'<div class="dim" style="padding:2px 2px 6px">No bombs aboard.</div>')
put('wp_next',d.train>0?num(d.train)+' TO GO':'')
var ms=[['single','ONE'],['pair','TWO'],['train','TRAIN'],['salvo','ALL']];h='';
for(i=0;i<ms.length;i++)h+=key('wpm_'+ms[i][0],ms[i][1],'','wpMode(\''+ms[i][0]+'\')',p,d.mode==ms[i][0]?'on':'');
put('wp_modes',h)
put('wp_sight',d.sight?'BOMBSIGHT':'BY EYE')
var none='<small>- -</small>',f=d.fall!==undefined&&d.fall!==null;
h=cell('AHEAD',f?num(d.ahead)+' <small>tiles</small>':none,'','odd')+cell('FALL',f?num(d.fall,1)+' <small>s</small>':none,'','even');
h+=cell('SCATTER',f?(Number(d.scatter)>0?'+/- '+num(d.scatter):'NONE'):none,f&&Number(d.scatter)>1?'amb':'','odd');
var m=d.mark,far=m&&m[2]!==null&&m[2]!==undefined;
h+=cell('MARK',m?(far?num(m[2])+' <small>off</small>':'SET'):none,far?(m[2]<=m[3]?'ok':'amb'):'','even');
put('wp_aim',h)
h=cell('GUN',d.guns===null||d.guns===undefined?none:num(d.guns)+' <small>rounds</small>',d.guns===0?'bad':'','odd')+cell('ROCKETS',d.rockets?num(d.rockets):none,'','even');
h+=cell('MISSILES',d.missiles?num(d.missiles):none,'','odd')+cell('FLARES',d.flares===null||d.flares===undefined?none:num(d.flares),d.flares===0?'bad':'','even');
put('wp_left_g',h)
h=key('wpk_bomb',d.train>0?'STOP THE TRAIN':'DROP BOMBS','','wpDrop(\'bomb\')',p&&air&&ks.length>0,'wide'+(d.train>0?' on':''));
h+=key('wpk_guns','FIRE GUN','','wpDrop(\'guns\')',p&&d.guns>0&&!d.high)+key('wpk_rockets','ROCKETS','','wpDrop(\'rockets\')',p&&air&&d.rockets>0&&!d.high);
h+=key('wpk_flares','FLARES','','wpDrop(\'flares\')',p&&air&&d.flares>0)+key('wpk_unmark','CLEAR MARK','','wpDrop(\'unmark\')',p&&!!m);
put('wp_ctl',h);put('wp_who',p?'PILOT':'WATCHING');put('wp_note',watching(d))
}
function tfPlot(d,cs){
var box=$('tf_plotbox'),cv=$('tf_plot'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),rg=Math.max(1,Number(d.range)||40),S=(Math.min(W,H)/2-20)/rg,i,r,taken=[];
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var tw=g.measureText(text).width+6,lx=x,k,m,hit;
if(lx+tw>W-2)lx=x-tw-22;if(lx<2)lx=2;if(y<12)y=12;if(y>H-4)y=H-4;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+tw>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,tw]);g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,tw,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
// the air round her, north up: a square as far as she sees, a ring where the warning starts
g.fillStyle='#050d12';g.fillRect(cx-rg*S,cy-rg*S,rg*S*2,rg*S*2);
g.strokeStyle=C.grid;g.lineWidth=1;
for(r=10;r<rg;r+=10){g.strokeRect(Math.round(cx-r*S)+0.5,Math.round(cy-r*S)+0.5,Math.round(r*S*2),Math.round(r*S*2));}
g.beginPath();g.moveTo(cx+0.5,cy-rg*S);g.lineTo(cx+0.5,cy+rg*S);g.moveTo(cx-rg*S,cy+0.5);g.lineTo(cx+rg*S,cy+0.5);g.stroke();
g.strokeStyle=C.mid;g.lineWidth=1.5;g.strokeRect(Math.round(cx-rg*S)+0.5,Math.round(cy-rg*S)+0.5,Math.round(rg*S*2),Math.round(rg*S*2));
var nr=Number(d.near)||0;if(nr){g.strokeStyle=C.amber;g.globalAlpha=0.55;g.lineWidth=1;if(g.setLineDash)g.setLineDash([4,4]);g.strokeRect(Math.round(cx-nr*S)+0.5,Math.round(cy-nr*S)+0.5,Math.round(nr*S*2),Math.round(nr*S*2));if(g.setLineDash)g.setLineDash([]);g.globalAlpha=1;}
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='center';g.fillText('N',cx,cy-rg*S-6);g.fillText('S',cx,cy+rg*S+13);
g.textAlign='left';for(r=10;r<=rg;r+=10)g.fillText(String(r),cx+r*S-(r==rg?16:14),cy+11);
// the others: a diamond that answers, a ring that does not
for(i=0;i<cs.length;i++){var c=cs[i],x=cx+Math.max(-rg,Math.min(rg,Number(c.dx)||0))*S,y=cy-Math.max(-rg,Math.min(rg,Number(c.dy)||0))*S,col=tfCol(c),v=dirv(c.heading);
if(v){g.strokeStyle=col;g.lineWidth=1.5;g.beginPath();g.moveTo(x,y);g.lineTo(x+v[0]*16,y-v[1]*16);g.stroke();}
if(c.bare){g.strokeStyle=col;g.lineWidth=2;g.fillStyle=C.bg;g.beginPath();g.arc(x,y,5,0,Math.PI*2);g.fill();g.stroke();label('UNIDENTIFIED',x+10,y+4,col);}
else{g.fillStyle=c.level?col:C.bg;g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.moveTo(x,y-7);g.lineTo(x+7,y);g.lineTo(x,y+7);g.lineTo(x-7,y);g.closePath();g.fill();g.stroke();
label(String(c.name||'').toUpperCase()+' '+tfRel(c),x+11,y+4,col,c.level>0);}}
// her
var hv=dirv(d.heading);if(hv)dart(g,cx,cy,hv,8,C.hot);else{g.fillStyle=C.hot;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();}
if(!d.xpdr){g.font='12px '+FONT;g.fillStyle='#050d12';g.fillRect(cx-78,cy+rg*S*0.5-12,156,17);g.fillStyle=C.amber;g.textAlign='center';g.fillText('NO TRANSPONDER FITTED',cx,cy+rg*S*0.5);}
}

// ---- an airship (kind airship): HELM and GAS
function asOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='airship'&&R.page=='HELM'&&i>=0&&i<cs.length)go('control',cs[i]);}
function asTel(n){asOrd(hasCtl(TEL[n]));}
// the order a key gives at her helm: the telegraph and the turns of a ship's helm, nothing else
function asKey(k){return k==65?null:helmOrder(k);}
function asKeyOf(text){var ks=[[87,'W'],[83,'S'],[81,'Q'],[69,'E']],i;for(i=0;i<ks.length;i++)if(helmOrder(ks[i][0])==text)return ks[i][1];return '';}
function asN(n){n=Number(n)||0;return num(n,n%1?1:0);}
// a narrow window sets tighter words (the ass rules in the style sheet)
function asSlim(page){var e=$('p_airship_'+page),slim=e.clientWidth<720;e.className='pg'+(slim?' ass':'');return slim;}
// lift as a bar against the mark of her load: green with lift to spare, red under her load, flashing when she falls
function asLift(id,cnt,lift,load,landed,more){
var full=Math.max(lift,load)*1.15||1,low=lift<load,fall=!landed&&lift*2<load,m=lift-load,lp=Math.max(0,Math.min(100,lift/full*100)),mp=Math.max(0,Math.min(100,load/full*100));
var h='<div class="bar aslb'+(low?' low':'')+(fall?' fall':'')+'"><i style="width:'+lp+'%"></i><b style="left:'+mp+'%"></b></div>';
h+='<div class="sx"><span class="dim" style="'+(mp>30?'right:'+(100-mp)+'%;margin-right:-12px':'left:'+mp+'%')+'">LOAD</span></div>';
h+='<div class="g">'+cell('LIFT',asN(lift),low?'bad':'','odd')+cell('LOAD',asN(load),'','even');
h+=cell(m<0?'SHORT BY':'TO SPARE',asN(Math.abs(m))+(load>0?' <small>'+Math.round(Math.abs(m)/load*100)+' %</small>':''),m<0?'bad':m<load*0.1?'amb':'ok','wide')+(more||'')+'</div>';
put(id,h);
put(cnt,fall?'FALLING':low&&!landed?'SINKING':low?'SHORT':'');
}
// the first n of the warnings, the rest counted; a third entry sets one in strong red, tight keeps each to one line, in the short words of a fourth entry when it has them
function asWarns(id,cnt,ws,n,tight){
var i,h='',show=ws.length>n?Math.max(1,n-1):ws.length;
$(cnt).innerHTML=ws.length?String(ws.length):'';
for(i=0;i<show;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w'+(tight?'':' wr')+(ws[i][2]?' asf':'')+'" style="color:'+wc+';border-left-color:'+wc+'" title="'+esc(ws[i][0])+'">'+esc(tight&&ws[i][3]?ws[i][3]:ws[i][0])+'</div>';}
if(show<ws.length)h+='<div class="w dim" style="border-left-color:#1c4a55">+ '+(ws.length-show)+' MORE</div>';
$(id).innerHTML=h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
}
// as many warnings as leave the section sec inside its column: wrapped, else a line each, else the first of them
function asFit(id,cnt,ws,sec){var n=ws.length,over=function(){return sec.scrollHeight>sec.clientHeight+1;};asWarns(id,cnt,ws,n);if(!over())return;asWarns(id,cnt,ws,n,1);while(n>1&&over()){n--;asWarns(id,cnt,ws,n,1);}}
// her engines: each with its fuel bar while they fit, then without the bar, then a line each
function asDrives(ds,box,slim){
var i,h='',room=box.clientHeight-10,need=0,tier=0,ready=0,D,eng,shown=0,used=0;
for(i=0;i<ds.length;i++){if(ds[i].ready)ready++;need+=known(ds[i].fuel)?52:40;}
if(need>room)tier=ds.length*40<=room?1:2;
for(i=0;i<ds.length;i++){D=ds[i];eng=known(D.fuel);var one=tier==2?21:tier==1||!eng?40:52,lowf=eng&&D.fuel<0.15;
if(used+one>room-(i<ds.length-1?21:0))break;used+=one;shown++;
if(tier==2){h+='<div class="vw"><span class="vd '+(D.ready?'g':'r')+'"></span><span class="t" title="'+esc(D.name)+'">'+up(D.name)+'</span>'+(eng?'<span class="s'+(lowf?' bad':' dim')+'">'+(slim?'':'FUEL ')+pct(D.fuel)+' %</span>':'')+'<span class="p'+(D.ready?'':' dim')+'">'+num(D.push)+'</span></div>';continue;}
h+='<div class="dv"><div class="gr"><span class="dn" title="'+esc(D.name)+'">'+up(D.name)+'</span><span class="'+(D.ready?'ok':'bad')+'">'+(D.ready?'READY':'NOT READY')+'</span></div>';
h+='<div class="gr"><span class="k">'+(eng?'FUEL <span class="'+(lowf?'bad':'')+'">'+pct(D.fuel)+' %</span>':up(D.kind))+'</span><span class="k">PUSH <span class="v'+(D.ready?'':' dim')+'">'+num(D.push)+'</span></span></div>';
if(eng&&tier==0)h+='<div class="bar thin"><i style="width:'+pct(D.fuel)+'%;background:'+(lowf?C.red:C.fg)+'"></i><b style="left:15%"></b></div>';
h+='</div>';}
if(shown<ds.length)h+='<div class="vw"><span class="t dim">'+(ds.length-shown)+' more not shown</span></div>';
if(!ds.length)h='<div class="txt dim" style="padding:2px">No engine is fitted. With none to drive her she drifts at slow ahead.</div>';
vList(box.id,h);
return ready;
}
// the compass: the airship on her heading, the heading she comes round to and the wind blowing in
function asRose(d){
var cv=$('ash_rose'),g=canvasIn($('ash_rosebox'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round((H-12)/2),r=Math.max(26,Math.min(W/2-22,(H-12)/2-19)),k=r/76,i,p,q;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
function head(deg,rad,size,inward){var a=deg*Math.PI/180,s=inward?-1:1,x=cx+Math.sin(a)*rad,y=cy-Math.cos(a)*rad,ux=Math.sin(a)*s,uy=-Math.cos(a)*s;
g.beginPath();g.moveTo(x+ux*size,y+uy*size);g.lineTo(x-uy*size*0.6,y+ux*size*0.6);g.lineTo(x+uy*size*0.6,y-ux*size*0.6);g.closePath();g.fill();}
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r*0.55,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0,half=i%45==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?10:half?7:4)*Math.max(0.6,k)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ls=['N','E','S','W'];for(i=0;i<4;i++){p=pt(i*90,r+11);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
var hd=BRG[d.heading],tn=d.turning?BRG[d.turning]:undefined,wf=d.wind_from?BRG[d.wind_from]:undefined,blows=wf!==undefined&&Number(d.wind)>0;
if(tn!==undefined&&hd!==undefined&&tn!=hd){var way=((tn-hd+540)%360)-180,a0=(hd-90)*Math.PI/180,a1=(tn-90)*Math.PI/180;
g.strokeStyle=C.amber;g.lineWidth=2;if(g.setLineDash)g.setLineDash([4,4]);g.beginPath();g.arc(cx,cy,r*0.55,a0,a1,way<0);g.stroke();seg(pt(tn,r*0.55),pt(tn,r-12*k));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.amber;head(tn,r-3,Math.max(6,9*k),true);}
if(hd!==undefined){g.strokeStyle=C.hot;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,4]);seg(pt(hd,36*k),pt(hd,r-12*k));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.hot;head(hd,r-11*k,Math.max(5,7*k),false);}
if(blows){g.strokeStyle=C.fg;g.lineWidth=3;p=pt(wf,r+2);q=pt(wf,r*0.55+11*k);
var off=(hd!==undefined&&(wf==hd||wf==tn))?7:0,ox=Math.cos(wf*Math.PI/180)*off,oy=Math.sin(wf*Math.PI/180)*off;
g.save();g.translate(ox,oy);seg(p,q);g.fillStyle=C.fg;head(wf,r*0.55+12*k,Math.max(6,9*k),true);g.restore();}
// the airship: her envelope nose first, the fins at her tail
g.save();g.translate(cx,cy);g.rotate((hd||0)*Math.PI/180);g.scale(k,k);g.fillStyle=hd===undefined?C.dim:C.hot;
g.beginPath();g.moveTo(0,-33);g.bezierCurveTo(14,-24,14,12,0,30);g.bezierCurveTo(-14,12,-14,-24,0,-33);g.closePath();g.fill();
g.beginPath();g.moveTo(3,18);g.lineTo(15,24);g.lineTo(15,33);g.lineTo(2,29);g.closePath();g.fill();
g.beginPath();g.moveTo(-3,18);g.lineTo(-15,24);g.lineTo(-15,33);g.lineTo(-2,29);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(-3,-12,6,13);g.restore();
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=blows?C.fg:C.dim;g.fillText(blows?'WIND':'NO WIND',4,H-4);
if(tn!==undefined&&tn!=hd){g.textAlign='right';g.fillStyle=C.amber;g.fillText((W<210?'TO ':'COMING TO ')+String(d.turning).toUpperCase(),W-4,H-4);}
}
function asHelm(d){
var i,j,h='',t=Number(d.telegraph)||0,best=Number(d.best)||0,cs=d.controls||[],slim=asSlim('HELM'),landed=!!d.landed,chg=!!d.changing_level,hold=!!d.holding;
var lift=Number(d.lift)||0,load=Number(d.load)||0,sink=!landed&&lift<load,fall=!landed&&lift*2<load;
// the telegraph, full ahead at the top
for(i=3;i>=0;i--){var can=hasCtl(TEL[i])>=0,lit=i==t,no=i>best,key=asKeyOf(TEL[i]);
h+='<div id="ast'+i+'" class="tl'+(i==0?' zero last':'')+(lit?' lit':no?' no':can?'':' off')+'"'+(can&&!lit?' onclick="asTel('+i+')" title="'+esc(TEL[i])+'"':'')+'><span>'+TELW[i]+'</span><small>'+(lit?'ORDERED':no?(slim?'NONE':'NOT TO BE HAD'):key)+'</small></div>';}
put('ash_tel',h)
put('ash_best',best>0?'UP TO '+(slim?['STOP','SLOW','HALF','FULL']:TELW)[Math.min(3,best)]:'NO WAY')
// aloft or on the ground, and whether she holds her position
var iu=hasCtl('Lift off'),il=hasCtl('Land'),ih=hasCtl('Hold position'),now=chg?'CHANGING HEIGHT':'NOW';
h='<div class="tl'+(!landed?' lit'+(fall?' asr asf':sink?' asr':chg?'':' zero'):iu>=0?'':' off')+'"'+(landed&&iu>=0?' onclick="asOrd('+iu+')" title="Lift off"':'')+'><span>ALOFT</span><small>'+(!landed?(fall?'FALLING':sink?'SINKING':now):iu>=0?'LIFT OFF':'')+'</small></div>';
h+='<div class="tl'+(landed?' lit'+(chg?'':' asc'):il>=0?'':' off')+'"'+(!landed&&il>=0?' onclick="asOrd('+il+')" title="Land"':'')+'><span>LANDED</span><small>'+(landed?now:il>=0?'LAND':'')+'</small></div>';
h+='<div class="tl last'+(hold?' lit':ih>=0?'':' off')+'"'+(!hold&&ih>=0?' onclick="asOrd('+ih+')" title="Hold position"':'')+'><span>HOLDING</span><small>'+(hold?'POSITION HELD':ih>=0?'HOLD POSITION':'')+'</small></div>';
put('ash_state',h)
put('ash_hs',d.voyage?'SETTING OUT':chg?'CHANGING':landed?'ON THE GROUND':hold?'HOLDING':'')
// lift against load, the wind
asLift('ash_lift','ash_lw',lift,load,landed,'');
put('ash_hd',up(d.heading)+(d.turning&&d.turning!=d.heading?' &rarr; '+up(d.turning):''))
var blows=d.wind_from&&Number(d.wind)>0;
put('ash_wind',cell('WIND',d.wind_word?up(d.wind_word):'<small>- -</small>','','wide')+cell('FROM',blows?up(d.wind_from)+' <small>FORCE '+num(d.wind)+'</small>':'<small>- -</small>','','wide'))
// a key for every order of the helm's menu that the telegraph and the height block do not show as words
var pad=$('ash_ctl'),one=pad.clientWidth<236,hdg=d.turning||d.heading;h='';
for(i=0;i<cs.length;i++){var c=String(cs[i]),step=false;for(j=0;j<4;j++)if(TEL[j]==c)step=true;if(step)continue;
var m=/^Head (north|east|south|west)$/.exec(c),k2=asKeyOf(c),on=c=='Head '+hdg,stop=/^(Cast off|Hold position|Lift off|Land)$/.test(c),q4=m&&one;
h+='<button id="ask'+i+'" class="'+(on?'on':stop?'stop':'')+(q4?' q4':one||c.length>20?' wide':'')+'" onclick="asOrd('+i+')" title="'+esc(c)+'">'+(k2&&!q4?'<u>'+k2+'</u>':'')+esc(q4?m[1].charAt(0).toUpperCase():c)+'</button>';}
put('ash_os',cs.length?'AT THE HELM':'')
put(pad.id,h||(cs.length?'':'<div class="watch">No order can be given from here just now.</div>'));
put('ash_khelp',cs.length?(slim?'W S: the telegraph. Q E: port, starboard.':'Keys work while this window has the focus. W S or up down: the telegraph, a step at a time. Q E or left right: bring her round to port or starboard.'):'')
// what the helm has to say, as much of it as leaves the orders in sight
var ds=d.drives||[],ready=0;for(i=0;i<ds.length;i++)if(ds[i].ready)ready++;
var ws=[];
if(fall)ws.push(['FALLING: her lift is under half her load.',C.red,1,'FALLING']);
else if(sink)ws.push(['SINKING: her lift is under her load.',C.red,0,'SINKING']);
else if(landed&&lift<load)ws.push(['Her lift is under her load.',C.amber,0,'LIFT UNDER LOAD']);
if(d.voyage)ws.push(['Setting out on a voyage: nobody steers her.',C.red,0,'SETTING OUT']);
if(d.refusal)ws.push(['Refused: '+d.refusal,C.amber]);
if(!ready)ws.push([ds.length?'No engine is ready: she drifts at slow ahead.':'No engine is fitted: she drifts at slow ahead.',C.amber,0,'NO ENGINE: DRIFTS']);
if(chg)ws.push(['She is changing height.',C.fg,0,'CHANGING HEIGHT']);
var sec=$('ash_osec');
asWarns('ash_warns','ash_wn',ws,ws.length);
if(sec.scrollHeight>sec.clientHeight+1)put('ash_khelp','')
asFit('ash_warns','ash_wn',ws,sec);
// her engines, and the rose once its box has its size
var box=$('ash_drives');ready=asDrives(ds,box,slim);
put('ash_dn',ds.length?ready+' OF '+ds.length+' READY':'NONE')
asRose(d);
}
// ---- GAS
function asRank(c){return c.burnt?3:Number(c.holes)>0?2:(!c.gas||(Number(c.fill)||0)<0.35)?1:0;}
function asWhere(c){var a=Number(c.along)||0,x=Number(c.across)||0,t=[];if(a)t.push(Math.abs(a)+(a>0?' FWD':' AFT'));if(x)t.push(Math.abs(x)+(x>0?' STBD':' PORT'));return t.length?t.join(' '):'AT THE HELM';}
// her gas cells from above, bow up, each where it hangs from the helm: list holds {c: the cell, n: its number}
function asPlan(list){
var cv=$('asg_plan'),g=canvasIn($('asg_planbox'),cv);if(!g)return;
var W=cv.width,H=cv.height,i,j,c,x0=0,x1=0,y0=0,y1=0,a0=null,a1=0,b0=0,b1=0;
for(i=0;i<list.length;i++){c=list[i].c;var ax=Number(c.across)||0,al=Number(c.along)||0;if(ax<x0)x0=ax;if(ax>x1)x1=ax;if(al<y0)y0=al;if(al>y1)y1=al;
if(a0===null){a0=a1=ax;b0=b1=al;}else{if(ax<a0)a0=ax;if(ax>a1)a1=ax;if(al<b0)b0=al;if(al>b1)b1=al;}}
var cols=x1-x0+1,rows=y1-y0+1,pt=22,S=Math.max(4,Math.min(64,Math.floor(Math.min((W-30)/cols,(H-pt-22)/rows)))),ox=Math.round((W-cols*S)/2),oy=pt+6+Math.round((H-pt-22-rows*S)/2),gap=S>=14?2:1;
function X(a){return ox+(a-x0)*S;}
function Y(a){return oy+(y1-a)*S;}
function dash(on){if(g.setLineDash)g.setLineDash(on?[3,3]:[]);}
if(!list.length){g.fillStyle=C.dim;g.textAlign='center';g.font='11px '+FONT;g.fillText('NO GAS CELL IS FITTED',W/2,H/2-S);}
else{
// her envelope around them, and which end is the bow
var ex=X(a0)-5.5,ey=Y(b1)-5.5,ew=(a1-a0+1)*S+11,eh=(b1-b0+1)*S+11,er=Math.min(ew,eh)*0.3;
g.strokeStyle=C.ring;g.lineWidth=1;dash(1);g.beginPath();g.moveTo(ex+er,ey);g.lineTo(ex+ew-er,ey);g.quadraticCurveTo(ex+ew,ey,ex+ew,ey+er);g.lineTo(ex+ew,ey+eh-er);g.quadraticCurveTo(ex+ew,ey+eh,ex+ew-er,ey+eh);g.lineTo(ex+er,ey+eh);g.quadraticCurveTo(ex,ey+eh,ex,ey+eh-er);g.lineTo(ex,ey+er);g.quadraticCurveTo(ex,ey,ex+er,ey);g.stroke();dash(0);
var bx=ex+ew/2,by=Math.max(15,ey-7);g.fillStyle=C.dim;g.font='10px '+FONT;g.textAlign='left';g.fillText('BOW',bx+1,by);g.beginPath();g.moveTo(bx-12,by-9);g.lineTo(bx-7,by);g.lineTo(bx-17,by);g.closePath();g.fill();
}
for(i=0;i<list.length;i++){c=list[i].c;
var x=X(Number(c.across)||0)+gap,y=Y(Number(c.along)||0)+gap,s=S-2*gap,f=Math.max(0,Math.min(1,Number(c.fill)||0)),hyd=c.gas=='hydrogen',hl=Number(c.holes)||0;
if(c.burnt){g.fillStyle='#1d0b09';g.fillRect(x,y,s,s);g.strokeStyle=C.red;g.lineWidth=1;dash(1);g.strokeRect(x+0.5,y+0.5,s-1,s-1);dash(0);
g.beginPath();g.moveTo(x+2,y+2);g.lineTo(x+s-2,y+s-2);g.moveTo(x+s-2,y+2);g.lineTo(x+2,y+s-2);g.stroke();}
else{g.fillStyle='#07121a';g.fillRect(x,y,s,s);
// the gas stands in it from the foot: amber for hydrogen, which burns
if(c.gas&&f>0){var fh=Math.max(1,Math.round((s-2)*f));g.globalAlpha=0.85;g.fillStyle=hyd?C.amber:C.fg;g.fillRect(x+1,y+s-1-fh,s-2,fh);g.globalAlpha=1;}
var lw=hl>0?2:1;g.strokeStyle=hl>0?C.red:!c.gas?C.dim:hyd?C.amber:C.mid;g.lineWidth=lw;dash(!c.gas&&!hl);g.strokeRect(x+lw/2,y+lw/2,s-lw,s-lw);dash(0);
if(hyd&&s>=12){var fl=Math.max(4,Math.round(s*0.3));g.fillStyle=C.amber;g.beginPath();g.moveTo(x,y);g.lineTo(x+fl,y);g.lineTo(x,y+fl);g.closePath();g.fill();}
// a red mark for each hole, up to three
var hs=Math.max(2,Math.round(s*0.14));for(j=0;j<hl&&j<3&&s>=8;j++){var px=x+s-3-(j+1)*hs-j*2;g.fillStyle=C.bg;g.fillRect(px-1,y+2,hs+2,hs+2);g.fillStyle=C.red;g.fillRect(px,y+3,hs,hs);}}
if(S>=18){g.font='bold '+(S>=30?12:10)+'px '+FONT;g.textAlign='center';g.textBaseline='middle';g.lineJoin='round';g.lineWidth=3;g.strokeStyle=C.bg;g.strokeText(String(list[i].n),x+s/2,y+s/2+1);g.fillStyle=c.burnt?C.red:C.hot;g.fillText(String(list[i].n),x+s/2,y+s/2+1);g.textBaseline='alphabetic';g.lineJoin='miter';}}
// the helm
var hx=X(0)+S/2,hy=Y(0)+S/2,hr=Math.max(4,Math.min(9,S*0.3));
g.fillStyle=C.bg;g.strokeStyle=C.hot;g.lineWidth=2;g.beginPath();g.moveTo(hx,hy-hr);g.lineTo(hx+hr,hy);g.lineTo(hx,hy+hr);g.lineTo(hx-hr,hy);g.closePath();g.fill();g.stroke();
}
function asGas(d){
var i,h='',src=d.cells||[],list=[],slim=asSlim('GAS'),read=known(d.landed),landed=!!d.landed,lift=Number(d.lift)||0,load=Number(d.load)||0,sink=!!d.sinking,fall=!!d.falling,hyd=Number(d.hydrogen)||0,burnt=0,holed=0,holes=0,c;
// numbered from the bow aft and from port to starboard, then listed worst first
for(i=0;i<src.length;i++)list.push({c:src[i],n:0});
list.sort(function(a,b){return ((Number(b.c.along)||0)-(Number(a.c.along)||0))||((Number(a.c.across)||0)-(Number(b.c.across)||0));});
for(i=0;i<list.length;i++){c=list[i].c;list[i].n=i+1;if(c.burnt)burnt++;else if(Number(c.holes)>0){holed++;holes+=Number(c.holes);}}
var worst=list.slice(0);
worst.sort(function(a,b){return (asRank(b.c)-asRank(a.c))||((Number(a.c.fill)||0)-(Number(b.c.fill)||0))||(a.n-b.n);});
var box=$('asg_cells'),room=Math.max(2,Math.floor((box.clientHeight-8)/21)),show=worst.length>room?room-1:worst.length;
for(i=0;i<show;i++){c=worst[i].c;var f=Number(c.fill)||0,hl=Number(c.holes)||0,gt=c.gas=='hydrogen'?['H2','amb']:c.gas=='helium'?['HE','']:c.gas?[String(c.gas).slice(0,2).toUpperCase(),'']:['--','dim'];
var st=c.burnt?'BURNT':hl>0?hl+(hl==1?' HOLE':' HOLES'):!c.gas?'EMPTY':'',fc=c.burnt||f<0.35?'bad':f<0.75?'amb':'ok';
h+='<div class="vw'+(c.burnt?' asd':'')+'"><span class="q asq">'+worst[i].n+'</span><span class="s asgt '+gt[1]+'">'+gt[0]+'</span><span class="t" title="'+esc(c.name)+', '+asWhere(c).toLowerCase()+(c.gas?', '+esc(c.gas):'')+', lifts '+asN(c.lift)+' of '+asN(c.max_lift)+'">'+(slim&&st?'<span class="'+(st=='EMPTY'?'dim':'bad')+'">'+st+'</span>':asWhere(c)+(slim?'':'<small>'+up(c.name)+'</small>'))+'</span>'+(st&&!slim?'<span class="s '+(st=='EMPTY'?'dim':'bad')+'">'+st+'</span>':'')+'<span class="p '+fc+'">'+pct(f)+' %</span></div>';}
if(show<worst.length)h+='<div class="vw"><span class="t dim">'+(worst.length-show)+(slim?' more, none worse':' more, none of them worse')+'</span></div>';
vList(box.id,h||'<div class="line dim"><span>No gas cell is fitted.</span></div>');
put('asg_cn',list.length?'WORST FIRST':'')
// the worst of it
var a=$('asg_alert'),ac='green',al2='ALOFT',ar=slim?(lift>=load?'+':'-')+asN(Math.abs(lift-load)):lift>=load?asN(lift-load)+' to spare':'short by '+asN(load-lift);
if(!read){ac='';al2='NO READING';ar='';}
else if(fall){ac='red asf';al2='FALLING';if(!slim)ar='she will crash';}
else if(sink){ac='red';al2='SINKING';}
else if(landed){ac=lift<load?'amber':'lit';al2='LANDED';}
a.className='band '+ac;a.innerHTML='<b>'+al2+'</b><span>'+esc(ar)+'</span>';
asLift('asg_lift','asg_lw',lift,load,landed||!read,cell('CELLS',String(list.length),'','odd')+cell('TILES',num(d.tiles),'','even'));
var ws=[];
if(fall)ws.push(['FALLING: her lift is under half her load. She will crash.',C.red,1,'SHE WILL CRASH']);
else if(sink)ws.push(['SINKING: her lift is under her load.',C.red,0,'SINKING']);
else if(read&&landed&&lift<load)ws.push(['Her lift is under her load.',C.amber,0,'LIFT UNDER LOAD']);
if(burnt)ws.push([burnt+(burnt==1?' cell is':' cells are')+' burnt out.',C.red,0,burnt+(burnt==1?' CELL':' CELLS')+' BURNT']);
if(holes)ws.push([holes+(holes==1?' hole':' holes')+' open in '+holed+(holed==1?' cell.':' cells.'),C.amber,0,holes+(holes==1?' HOLE':' HOLES')+' IN '+holed+(holed==1?' CELL':' CELLS')]);
if(hyd)ws.push(['HYDROGEN in '+hyd+(hyd==1?' cell':' cells')+': it can burn.',C.amber,0,'HYDROGEN: '+hyd+(hyd==1?' CELL':' CELLS')]);
if(read&&!list.length)ws.push(['No gas cell is fitted.',C.amber]);
asFit('asg_warns','asg_wn',ws,$('asg_wsec'));
put('asg_leg','<span><i class="he"></i>HELIUM</span><span><i class="h2"></i>HYDROGEN, BURNS</span><span><i class="ho"></i>HOLED</span><span><i class="bu"></i>BURNT</span><span><i class="hm"></i>HELM</span>')
asPlan(list);
}
mfdMountHtml("<div class='pg' id='p_aircraft_FLIGHT'><div style='display:flex;height:100%'>\n<div class='col' id='f_left'>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>ALTITUDE <span id='f_clr'></span></h2><div class='cvbox' id='f_tapebox'><canvas id='f_tape' width='10' height='10'></canvas></div></div>\n<div class='sec' style='margin-bottom:0'><h2>HEIGHTS</h2><div class='in' style='padding-bottom:1px'><div class='g' id='f_hts'></div></div></div>\n</div>\n<div class='col' id='f_mid'>\n<div class='anrow'><div class='an' id='f_state'></div><div class='an r' id='f_auto'></div></div>\n<div class='sec'><h2>HEADING <span id='f_rwy'></span></h2><div class='in'><div id='f_hd'><canvas id='f_rose' width='108' height='108'></canvas><div id='f_hside'><div id='f_hw'></div><div id='f_hc'></div></div></div></div></div>\n<div class='sec'><h2>THROTTLE <span id='f_gear'></span></h2><div class='in'><div id='f_notches'></div><div class='fm' id='f_marks'></div><div class='fts' id='f_spd'></div></div></div>\n<div class='sec fill'><h2>ENGINE AND FUEL <span id='f_eng'></span></h2><div class='in' id='f_fuel'></div></div>\n</div>\n<div class='col' id='f_right'>\n<div class='sec'><h2>WARNINGS <span id='f_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='f_warns'></div></div></div>\n<div class='sec fill'><h2>CONTROLS <span id='f_who'></span></h2><div class='in'><div class='pad fk' id='f_ctl'></div><div id='f_note'></div><div class='khelp' id='f_help'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_aircraft_ILS'><div style='display:flex;height:100%'>\n<div class='col' id='i_left'>\n<div class='sec secf' style='flex:0 0 310px;height:310px;box-sizing:border-box'><h2>CROSS-POINTER <span id='i_sig'></span></h2><div class='cvbox' id='i_xpbox'><canvas id='i_xp' width='10' height='10'></canvas></div></div>\n<div class='sec fill'><h2>APPROACH MODE <span id='i_ga'></span></h2><div class='in' style='padding-bottom:0'><div class='lamps' id='i_mode'></div><div class='lk'>MARKERS</div><div class='lamps' id='i_mk'></div><div class='g' id='i_slow'></div><div id='i_edge'></div></div></div>\n</div>\n<div class='col' id='i_mid'>\n<div class='sec'><h2>TUNED <span id='i_land'></span></h2><div class='in'><div id='i_name'></div><div class='g' id='i_figs'></div></div></div>\n<div class='anrow'><div class='an' id='i_band'></div></div>\n<div class='sec fill'><h2>RECEIVER <span id='i_who'></span></h2><div class='in'><div class='pad' id='i_ctl'></div><div id='i_note'></div></div></div>\n</div>\n<div class='col' id='i_right'>\n<div class='sec fill secf'><h2>APPROACHES <span>tiles</span></h2><div class='in' id='i_list' style='flex:1 1 0;min-height:0'></div></div>\n</div></div></div>\n<div class='pg' id='p_aircraft_AUTO'><div style='display:flex;height:100%'>\n<div class='col' id='a_left'>\n<div class='anrow'><div class='an' id='a_stat'></div><div class='an fix r' id='a_fuel'></div></div>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>THE LAND <span id='a_size'></span></h2><div class='cvbox' id='a_plotbox'><canvas id='a_plot' width='10' height='10'></canvas></div></div>\n<div class='sec' style='margin-bottom:0'><h2>AUTOPILOT <span id='a_who'></span></h2><div class='in' style='padding-bottom:1px'><div class='pad four' id='a_ctl'></div><div id='a_note'></div></div></div>\n</div>\n<div class='col' id='a_right'>\n<div class='sec'><h2>FLIGHT PLAN <span id='a_pl'></span></h2><div class='in' id='a_legs'></div></div>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>RUNWAYS TO FLY TO <span>crossings</span></h2><div class='in' id='a_dests' style='flex:1 1 0;min-height:0'></div></div>\n<div class='sec' style='margin-bottom:0'><h2>THE TRIP <span id='a_trip'></span></h2><div class='in' id='a_pick' style='padding-bottom:3px'></div></div>\n</div></div></div>\n<div class='pg' id='p_aircraft_TRAFFIC'><div style='display:flex;height:100%'>\n<div class='col' id='tf_left'>\n<div class='anrow'><div class='an' id='tf_stat'></div><div class='an fix r' id='tf_own'></div></div>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>TRAFFIC <span id='tf_rng'></span></h2><div class='cvbox' id='tf_plotbox'><canvas id='tf_plot' width='10' height='10'></canvas></div></div>\n</div>\n<div class='col' id='tf_right'>\n<div class='sec secf' style='flex:1 1 0;min-height:0;margin-bottom:6px'><h2>AIRCRAFT NEAR <span>tiles</span></h2><div class='in' id='tf_list' style='flex:1 1 0;min-height:0'></div></div>\n<div class='sec' style='margin-bottom:0'><h2>TOWER <span id='tf_who'></span></h2><div class='in' style='padding-bottom:1px'><div id='tf_call'></div><div class='pad four' id='tf_ctl'></div><div id='tf_note'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_aircraft_WEAPONS'><div style='display:flex;height:100%'>\n<div class='col' id='wp_left' style='flex:1 1 0;min-width:0'>\n<div class='sec fill secf' style='margin-bottom:0'><h2>RACKS <span>places taken</span></h2><div class='in lst' id='wp_racks'></div></div>\n</div>\n<div class='col' id='wp_mid' style='flex:1 1 0;min-width:0'>\n<div class='sec'><h2>DROP <span id='wp_next'></span></h2><div class='in' style='padding-bottom:1px'><div id='wp_kinds'></div></div></div>\n<div class='sec'><h2>ONE PRESS DROPS</h2><div class='in' style='padding-bottom:1px'><div class='pad four' id='wp_modes'></div></div></div>\n<div class='sec fill' style='margin-bottom:0'><h2>NEXT BOMB <span id='wp_sight'></span></h2><div class='in'><div class='g' id='wp_aim'></div></div></div>\n</div>\n<div class='col' id='wp_right' style='flex:1 1 0;min-width:0'>\n<div class='sec'><h2>LEFT TO FIRE</h2><div class='in' style='padding-bottom:1px'><div class='g' id='wp_left_g'></div></div></div>\n<div class='sec fill' style='margin-bottom:0'><h2>CONTROLS <span id='wp_who'></span></h2><div class='in'><div class='pad fk' id='wp_ctl'></div><div id='wp_note'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_airship_HELM'><div style='display:flex;height:100%'>\n<div class='col vc first'>\n<div class='sec'><h2>TELEGRAPH <span id='ash_best'></span></h2><div class='in'><div id='ash_tel'></div></div></div>\n<div class='sec fill secf'><h2>ENGINES <span id='ash_dn'></span></h2><div class='in' id='ash_drives' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>\n</div>\n<div class='col vc wide'>\n<div class='sec'><h2>HEIGHT <span id='ash_hs'></span></h2><div class='in'><div id='ash_state'></div></div></div>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>HEADING <span id='ash_hd'></span></h2><div class='cvbox' id='ash_rosebox'><canvas id='ash_rose' width='10' height='10'></canvas></div></div>\n<div class='sec' style='margin-bottom:0'><h2>WIND</h2><div class='in' style='padding-bottom:1px'><div class='g' id='ash_wind'></div></div></div>\n</div>\n<div class='col vc'>\n<div class='sec'><h2>LIFT AND LOAD <span id='ash_lw'></span></h2><div class='in' style='padding-bottom:1px' id='ash_lift'></div></div>\n<div class='sec'><h2>NOTICES <span id='ash_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='ash_warns'></div></div></div>\n<div class='sec fill' id='ash_osec'><h2>ORDERS <span id='ash_os'></span></h2><div class='in'><div class='pad' id='ash_ctl'></div><div class='khelp' id='ash_khelp'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_airship_GAS'><div style='display:flex;height:100%'>\n<div class='col vc first wide'><div class='sec fill secf'><h2>FROM ABOVE <span>BOW UP</span></h2><div class='cvbox' id='asg_planbox'><canvas id='asg_plan' width='10' height='10'></canvas></div><div class='aslg' id='asg_leg'></div></div></div>\n<div class='col vc'><div class='sec fill secf'><h2>GAS CELLS <span id='asg_cn'></span></h2><div class='in' id='asg_cells' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div></div>\n<div class='col vc'>\n<div class='band' id='asg_alert'></div>\n<div class='sec'><h2>LIFT AND LOAD <span id='asg_lw'></span></h2><div class='in' style='padding-bottom:1px' id='asg_lift'></div></div>\n<div class='sec fill' id='asg_wsec'><h2>WARNINGS <span id='asg_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='asg_warns'></div></div></div>\n</div></div></div>");
mfdRegister({'aircraft/FLIGHT':flight,'aircraft/ILS':ils,'aircraft/AUTO':auto,'aircraft/TRAFFIC':traffic,'aircraft/WEAPONS':weapons,'airship/HELM':asHelm,'airship/GAS':asGas});
