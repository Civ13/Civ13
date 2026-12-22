// ============================================================
// The docking view's window (docking_view.dm, docs/docking-view.md)
// ------------------------------------------------------------
// A phosphor scope on the left, north to the top, centred on the pod or on
// the spacecraft's chosen hatch: hull as the server last read it, the pods
// and satellites floating near, the craft herself, the box she must come to
// rest in, a dotted lead to it and a line showing where her drift carries her
// in the next four seconds. A target off the scope is an arrow on its rim.
//
// On the right: what can be docked with, the readouts (range, closing speed,
// offset east and north, drift, heading, propellant), a lamp for each thing a
// dock asks for with the fault of the first dark one written under them, and
// the thruster pad. The arrow keys or WASD push, Q and E turn, the space bar
// brakes and F switches fine pushes. On a spacecraft F changes the pace of
// her thrusters and P hands her to her docking autopilot or takes her back.
//
// At a port with a lit docking beacon the scope draws the corridor out from
// the port, a needle for how far she is off its centre line and a gauge of
// how fast she closes, with the safe speed marked. Over the limit or outside
// the corridor an alert stands at the top of the scope.
//
// One block of data at @@DATA@@: REF, this view's ref for the links, and
// FIRST, the first reading (docking_view.dm reading()). The server calls
// dvData(json) with each later reading and dvSay(text) with a refusal.
// Raw string: no DM interpolation inside, and never a double quote followed
// by a closing brace. Plain ES5 for the embedded browser.
// ============================================================

/// Returns the HTML page source of the docking view.
/proc/docking_view_page()
	return @{"<!DOCTYPE html>
<html><head><meta charset='utf-8'><meta http-equiv='X-UA-Compatible' content='IE=edge'><title>Docking view</title><style>
html,body{height:100%}
body{background:#060d09;color:#8fe9ad;font-family:Consolas,'Lucida Console','Courier New',monospace;font-size:12px;margin:0;overflow:hidden;-ms-user-select:none;user-select:none}
#wrap{display:flex;height:100%;box-sizing:border-box;padding:8px}
#scopebox{flex:0 0 648px;width:648px;height:648px;border:1px solid #1f5a3a;background:#040806;position:relative}
#scope{display:block;width:648px;height:648px}
#side{flex:1 1 0;min-width:0;margin-left:8px;display:flex;flex-direction:column}
.sec{border:1px solid #1f5a3a;margin-bottom:6px;background:#07120c}
.sec h2{font-size:11px;font-weight:normal;letter-spacing:2px;margin:0;padding:3px 6px;color:#060d09;background:#2f8f5b}
.sec h2 span{float:right;letter-spacing:0}
.in{padding:5px 6px}
#name{font-size:14px;color:#d8ffe4;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding:1px 2px 5px 2px}
#targets,#hatches{max-height:88px;overflow-y:auto}
.row{display:flex;justify-content:space-between;padding:2px 4px;cursor:pointer;border:1px solid transparent;white-space:nowrap}
.row span:first-child{overflow:hidden;text-overflow:ellipsis;margin-right:6px}
.row:hover{border-color:#2f8f5b}
.row.on{background:#123222;border-color:#ffb53d;color:#ffd58a}
.row .no{color:#ff7a66}
.none{color:#4c8b66;padding:2px 4px}
.g{display:flex;flex-wrap:wrap}
.c{flex:0 0 50%;width:50%;box-sizing:border-box;padding:1px 4px 3px 4px;white-space:nowrap;display:flex;justify-content:space-between;align-items:baseline}
.c.w{flex:0 0 100%;width:100%}
.k{color:#4fae78;letter-spacing:1px;font-size:10px}
.v{color:#d8ffe4;font-size:14px}
.v small{color:#4fae78;font-size:11px}
.bad{color:#ff7a66!important}
.amb{color:#ffd58a!important}
#bar{height:8px;border:1px solid #2f8f5b;margin-top:3px}
#barin{height:8px;background:#8fe9ad;width:0}
#lamps{display:flex;flex-wrap:wrap}
.lamp{flex:0 0 auto;margin:0 4px 4px 0;padding:2px 5px;border:1px solid #5a2a22;color:#b0574a;font-size:11px;letter-spacing:1px}
.lamp.lit{border-color:#8fe9ad;color:#060d09;background:#8fe9ad}
#fault{min-height:42px;color:#ffd58a;font-size:11px;line-height:14px}
#pad{display:flex;flex-wrap:wrap;width:204px;margin:0 auto}
button{background:#0c2116;color:#8fe9ad;border:1px solid #2f8f5b;font-family:inherit;font-size:12px;cursor:pointer;margin:2px;padding:0;height:28px;flex:0 0 64px;width:64px}
button:hover{border-color:#d8ffe4;color:#d8ffe4}
button:active,button.hit{background:#8fe9ad;color:#060d09}
button.stop{border-color:#ffb53d;color:#ffd58a}
button.on{background:#2f8f5b;color:#060d09}
#extra{display:flex;flex-wrap:wrap;width:204px;margin:2px auto 0 auto}
#extra input{background:#040806;color:#d8ffe4;border:1px solid #2f8f5b;font-family:inherit;font-size:12px;flex:0 0 64px;width:64px;height:28px;margin:2px;box-sizing:border-box;text-align:center}
#extra i{flex:0 0 64px;width:64px;margin:2px;font-style:normal;font-size:10px;color:#4c8b66;line-height:28px;text-align:right}
#say{min-height:28px;font-size:11px;line-height:14px;color:#ff7a66;padding:0 2px}
#keys{color:#4c8b66;font-size:10px;text-align:center;margin-top:2px}
</style></head><body><div id='wrap'>
<div id='scopebox'><canvas id='scope' width='648' height='648'></canvas></div>
<div id='side'>
<div id='name'></div>
<div class='sec' id='hsec'><h2>HER HATCH</h2><div class='in' id='hatches'></div></div>
<div class='sec'><h2><b id='th' style='font-weight:normal'>DOCK AT</b> <span id='zoom' style='cursor:pointer' title='Click to change the scope range' onclick='zoom()'></span></h2><div class='in' id='targets'></div></div>
<div class='sec'><h2>READINGS</h2><div class='in'><div class='g'>
<div class='c'><span class='k'>RANGE</span><span class='v' id='r_range'></span></div><div class='c'><span class='k'>CLOSING</span><span class='v' id='r_close'></span></div>
<div class='c'><span class='k'>EAST</span><span class='v' id='r_dx'></span></div><div class='c'><span class='k'>NORTH</span><span class='v' id='r_dy'></span></div>
<div class='c'><span class='k' id='k_speed'>DRIFT</span><span class='v' id='r_speed'></span></div><div class='c'><span class='k'>HEADING</span><span class='v' id='r_head'></span></div>
<div class='c w'><span class='k'>PROPELLANT</span><span class='v' id='r_prop'></span></div>
</div><div id='bar'><div id='barin'></div></div></div></div>
<div class='sec'><h2>DOCKING LAMPS</h2><div class='in'><div id='lamps'></div><div id='fault'></div></div></div>
<div class='sec' style='flex:1 1 auto;margin-bottom:0'><h2>THRUSTERS <span id='cost'></span></h2><div class='in'><div id='pad'></div><div id='extra'></div><div id='say'></div><div id='keys'></div></div></div>
</div></div>
<script>
var DATA=@@DATA@@;var REF=DATA.REF;var R=DATA.FIRST;var SCAN=null,BODIES=[],RAD=16,SC=[0,0];var ZOOM=0,FINE=false,lastSay=0;
var C={bg:'#040806',grid:'#12301f',ring:'#1f5a3a',hull:'#2f8f5b',deck:'#0f2a1b',own:'#8fe9ad',ownfill:'#1d5c3c',amber:'#ffb53d',vec:'#e8fff0',red:'#ff5d4a',dim:'#4fae78'};
function $(i){return document.getElementById(i);}
function esc(t){return String(t).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');}
function go(order,v){location.href='byond://?src='+REF+';dv='+order+(v===undefined?'':';v='+encodeURIComponent(v));}
function fix(n,d){var s=Number(n).toFixed(d);return s;}
function take(d){if(d.scan){SCAN=d.scan;BODIES=d.bodies||[];RAD=d.radius;SC=d.sc;}R=d;}
function dvData(j){take(JSON.parse(j));panel();draw();}
function dvSay(t){$('say').innerHTML=esc(t);lastSay=new Date().getTime();}
function zoom(){ZOOM=ZOOM==0?4:ZOOM==4?8:ZOOM==8?16:0;draw();}
function viewR(){if(ZOOM)return ZOOM;var t=R.target;var r=t?t.range*1.3+(R.kind=='pod'?3:1):8;return r<=4?4:r<=8?8:16;}
function sign(n){return n>0.004?'+':n<-0.004?'&minus;':'';}
function panel(){
var pod=R.kind=='pod',t=R.target,i,h='';
$('name').innerHTML='DOCKING VIEW &middot; '+esc(R.name).toUpperCase();
$('hsec').style.display=pod?'none':'';
$('th').innerHTML=pod?'DOCK AT':'PORT';
if(!pod){var hs=R.hatches||[];for(i=0;i<hs.length;i++)h+="<div class='row"+(R.hatch&&R.hatch.id==hs[i].id?' on':'')+"' onclick='go(\"hatch\",\""+hs[i].id+"\")'><span>"+esc(hs[i].name)+"</span></div>";
$('hatches').innerHTML=h||"<div class='none'>She has no hatch that opens on space. Dock an airlock module to her.</div>";h='';}
var ts=R.targets||[];for(i=0;i<ts.length;i++)h+="<div class='row"+(t&&t.id==ts[i].id?' on':'')+"' onclick='go(\"site\",\""+ts[i].id+"\")'><span>"+esc(ts[i].name)+(ts[i].welcome===0?" <i class='no'>shut to you</i>":'')+"</span><span>"+fix(ts[i].range,1)+" m</span></div>";
$('targets').innerHTML=h||"<div class='none'>"+(pod?'No module within reach has a free side.':'No docking port lies near her.')+"</div>";
if(t){$('r_range').innerHTML=fix(t.range,1)+' <small>m</small>';
var c=t.closing;$('r_close').innerHTML=sign(c)+fix(Math.abs(c),2)+' <small>m/s</small>';$('r_close').className='v'+(R.ram&&c>R.ram?' bad':'');
$('r_dx').innerHTML=sign(t.dx)+fix(Math.abs(t.dx),pod?2:0)+' <small>m</small>';
$('r_dy').innerHTML=sign(t.dy)+fix(Math.abs(t.dy),pod?2:0)+' <small>m</small>';}
else{$('r_range').innerHTML=$('r_close').innerHTML=$('r_dx').innerHTML=$('r_dy').innerHTML="<small>- -</small>";}
$('k_speed').innerHTML=pod?'DRIFT':'PACE';$('r_speed').innerHTML=fix(R.speed,2)+' <small>m/s</small>';
$('r_head').innerHTML=pod?(('00'+R.heading).slice(-3)+'&deg;'+(R.square?" <small class='amb'>"+(R.square>0?'+':'&minus;')+Math.abs(R.square)+'</small>':'')):"<small>fixed</small>";
$('r_prop').innerHTML=fix(R.propellant,1)+' <small>/ '+R.tank+'</small>';$('r_prop').className='v'+(R.propellant<R.tank*0.15?' bad':'');
$('barin').style.width=Math.max(0,Math.min(100,R.propellant/R.tank*100))+'%';$('barin').style.background=R.propellant<R.tank*0.15?C.red:'#8fe9ad';
var ls=R.lamps||[],fault='',all=ls.length>0;h='';for(i=0;i<ls.length;i++){h+="<div class='lamp"+(ls[i][1]?' lit':'')+"'>"+ls[i][0]+"</div>";if(!ls[i][1]){all=false;if(!fault)fault=ls[i][2];}}
$('lamps').innerHTML=h||"<div class='none'>Nothing to dock with.</div>";
var w=(R.warn||[]).join('. ');
$('fault').innerHTML=all?"<span style='color:#8fe9ad'>"+(pod?'Ready. Let go of the hull and hard dock it with a wrench.':(R.docked?'Hard docked. Open both hatches to walk across.':'Hatch to hatch. Hard dock her.'))+"</span>":esc(fault)+(w?"<br><span class='bad'>"+esc(w)+".</span>":'');
if(all&&w)$('fault').innerHTML+="<br><span class='bad'>"+esc(w)+".</span>";
$('cost').innerHTML=pod?(FINE?'fine':'full')+' push':(R.burn+' a tile');
if($('b_dk')){$('b_dk').innerHTML=R.docked?'UNDOCK':'HARD DOCK';$('b_dk').className=R.docked?'on':'';}
if($('b_au')){$('b_au').innerHTML=R.auto?'TAKE OVER':R.docked?'FLY OUT':'AUTODOCK';$('b_au').className=R.auto?'stop':'';}
if($('b_pc')&&R.pace)$('b_pc').innerHTML=R.pace[0].toUpperCase();
if(!pod&&R.auto)$('fault').innerHTML="<span style='color:#8fe9ad'>Autopilot: "+esc(R.auto)+".</span>"+(w?"<br><span class='bad'>"+esc(w)+".</span>":'');
else if(!pod&&R.auto_why)$('fault').innerHTML+="<br>Autopilot off: "+esc(R.auto_why)+'.';
if(R.dead)$('say').innerHTML=esc(R.dead);else if(new Date().getTime()-lastSay>4000)$('say').innerHTML='';
}
function b(id,label,call,cls){return "<button id='"+id+"' class='"+(cls||'')+"' onclick='"+call+"'>"+label+"</button>";}
function sp(){return "<button disabled style='visibility:hidden'></button>";}
function push(w){go(R.kind=='pod'&&FINE?'nudge':'push',w);}
function fine(){FINE=!FINE;$('b_f').className=FINE?'on':'';panel();}
function face(){var v=parseInt($('deg').value,10);if(!isNaN(v))go('face',v);}
function pad(){
var pod=R.kind=='pod';
$('pad').innerHTML=(pod?b('b_q','&#8634; 15&deg;','go(\"turn\",-15)'):sp())+b('b_n','&#9650; N','push(\"n\")')+(pod?b('b_e2','15&deg; &#8635;','go(\"turn\",15)'):sp())
+b('b_w','&#9664; W','push(\"w\")')+(pod?b('b_b','BRAKE','go(\"brake\")','stop'):sp())+b('b_e','E &#9654;','push(\"e\")')
+(pod?b('b_q1','&#8634; 1&deg;','go(\"turn\",-1)'):sp())+b('b_s','&#9660; S','push(\"s\")')+(pod?b('b_e1','1&deg; &#8635;','go(\"turn\",1)'):sp());
$('extra').innerHTML=pod?b('b_a','AHEAD','push(\"f\")')+b('b_sq','SQUARE','go(\"square\")')+b('b_f','FINE','fine()')+"<i>turn to</i><input id='deg' maxlength='3' placeholder='0-359'>"+b('b_fc','FACE','face()'):b('b_dk',R.docked?'UNDOCK':'HARD DOCK','go(\"dock\")',R.docked?'on':'')+b('b_pc','FULL','go(\"pace\")')+b('b_au','AUTODOCK','go(\"auto\")');
$('keys').innerHTML=pod?'arrows or WASD push &middot; Q E turn &middot; space brakes &middot; F fine':'arrows or WASD: one tile &middot; F pace &middot; P autodock';
}
function flash(id){var e=$(id);if(!e)return;e.className+=' hit';setTimeout(function(){e.className=e.className.replace(' hit','');},120);}
document.onkeydown=function(e){e=e||window.event;var t=e.target||e.srcElement;if(t&&t.tagName=='INPUT'){if(e.keyCode==13)face();return;}
var k=e.keyCode,pod=R.kind=='pod';
if(k==38||k==87){push('n');flash('b_n');}else if(k==40||k==83){push('s');flash('b_s');}else if(k==37||k==65){push('w');flash('b_w');}else if(k==39||k==68){push('e');flash('b_e');}
else if(pod&&k==81){go('turn',FINE?-1:-15);flash(FINE?'b_q1':'b_q');}else if(pod&&k==69){go('turn',FINE?1:15);flash(FINE?'b_e1':'b_e2');}
else if(pod&&k==32){go('brake');flash('b_b');}else if(pod&&k==70){fine();}
else if(!pod&&k==70){go('pace');flash('b_pc');}else if(!pod&&k==80){go('auto');flash('b_au');}else return;
if(e.preventDefault)e.preventDefault();return false;};
function needles(g,G,W,H){
var bw=220,bx=W/2-bw/2,by=H-74,k,x,lim=G.width,hw=bw/2-10;
g.fillStyle='rgba(4,8,6,0.82)';g.fillRect(bx,by,bw,40);g.strokeStyle=C.ring;g.lineWidth=1;g.strokeRect(bx+0.5,by+0.5,bw,40);
g.strokeStyle=C.dim;for(k=-2;k<=2;k++){x=W/2+k*hw/2;g.beginPath();g.moveTo(x,by+(k?14:8));g.lineTo(x,by+(k?22:28));g.stroke();}
x=W/2-Math.max(-1,Math.min(1,G.cross/(lim||1)))*hw;g.fillStyle=G.off?C.red:C.amber;g.fillRect(x-2,by+5,4,26);
g.fillStyle=C.dim;g.font='10px Consolas,monospace';g.textAlign='left';g.fillText('PORT '+G.label,bx+5,by+37);g.textAlign='right';
g.fillText(G.cross==0?'ON CENTRE':(Math.abs(G.cross)+' m '+(G.cross>0?'RIGHT':'LEFT')),bx+bw-5,by+37);
var gx=W-74,gy=H/2-110,gh=220,top=3,y;g.fillStyle='rgba(4,8,6,0.82)';g.fillRect(gx-8,gy-22,66,gh+46);g.strokeStyle=C.ring;g.strokeRect(gx-7.5,gy-21.5,66,gh+46);
y=gy+gh-Math.min(1,G.limit/top)*gh;g.fillStyle='rgba(255,93,74,0.28)';g.fillRect(gx,gy,16,y-gy);g.strokeStyle=C.dim;g.strokeRect(gx+0.5,gy+0.5,16,gh);
k=Math.max(0,Math.min(1,G.closing/top))*gh;g.fillStyle=G.fast?C.red:C.own;g.fillRect(gx+1,gy+gh-k,15,k);
g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.moveTo(gx-4,y);g.lineTo(gx+22,y);g.stroke();
g.textAlign='left';g.fillStyle=C.amber;g.fillText('MAX '+G.limit,gx+18,y-4);g.fillStyle=C.dim;g.fillText('CLOSING',gx-3,gy-9);g.fillStyle=G.fast?C.red:C.vec;g.fillText(fix(G.closing,1)+' m/s',gx-3,gy+gh+15);
if(G.fast||G.off){g.font='bold 15px Consolas,monospace';g.textAlign='center';g.fillStyle=C.red;g.fillText(G.fast?'TOO FAST':'OFF CORRIDOR',W/2,46);}}
function draw(){
var cv=$('scope'),g=cv.getContext('2d'),W=cv.width,H=cv.height,cx=W/2,cy=H/2,vr=viewR(),S=(W/2-26)/vr,pod=R.kind=='pod',t=R.target,i,j;
$('zoom').innerHTML=(ZOOM?'':'auto ')+vr+' m';
g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.save();g.beginPath();g.arc(cx,cy,W/2-6,0,Math.PI*2);g.clip();
// The hull as last read, shifted by how far she has come since.
if(SCAN){var sx=(SC[0]-R.at[0])-R.ox/32,sy=(SC[1]-R.at[1])-R.oy/32;
for(j=0;j<SCAN.length;j++){var row=SCAN[j];for(i=0;i<row.length;i++){var ch=row.charAt(i);if(ch==' ')continue;
var mx=i-RAD+sx,my=RAD-j+sy,px=cx+(mx-0.5)*S,py=cy-(my+0.5)*S;if(px>W||py>H||px<-S||py<-S)continue;
if(ch=='#'){g.fillStyle=C.hull;g.fillRect(px+0.5,py+0.5,S-1,S-1);}
else if(ch=='_'){g.fillStyle=C.deck;g.fillRect(px,py,S,S);}
else if(ch=='w'){g.fillStyle=C.own;g.fillRect(px+0.5,py+0.5,S-1,S-1);}
else if(ch=='o'){g.fillStyle=C.ownfill;g.fillRect(px,py,S,S);}
else if(ch=='h'||ch=='O'||ch=='D'){g.fillStyle=C.deck;g.fillRect(px,py,S,S);g.strokeStyle=ch=='O'?C.own:ch=='D'?C.amber:C.dim;g.lineWidth=2;g.strokeRect(px+2,py+2,S-4,S-4);
if(ch=='D'){g.beginPath();g.moveTo(px+S/2,py+3);g.lineTo(px+S-3,py+S/2);g.lineTo(px+S/2,py+S-3);g.lineTo(px+3,py+S/2);g.closePath();g.stroke();}}
else if(ch=='t'){g.strokeStyle=C.hull;g.lineWidth=1;g.beginPath();g.moveTo(px,py);g.lineTo(px+S,py+S);g.moveTo(px+S,py);g.lineTo(px,py+S);g.stroke();}
else{g.strokeStyle=C.hull;g.lineWidth=1;g.strokeRect(px+0.5,py+0.5,S-1,S-1);g.beginPath();g.moveTo(px,py+S);g.lineTo(px+S,py);g.stroke();}
}}
// Pods and satellites floating near.
for(i=0;i<BODIES.length;i++){var bd=BODIES[i],bx=bd[1]/32+sx,by=bd[2]/32+sy,half=(bd[0]=='pod'?2.5:1)*S;
g.save();g.translate(cx+bx*S,cy-by*S);g.rotate(bd[3]*Math.PI/180);g.strokeStyle=C.dim;g.lineWidth=1.5;g.strokeRect(-half,-half,half*2,half*2);
if(bd[0]=='sat'){g.beginPath();g.moveTo(-half*2,0);g.lineTo(half*2,0);g.stroke();}g.restore();}}
// Range rings and the cross.
g.lineWidth=1;g.strokeStyle=C.ring;g.fillStyle=C.dim;g.font='10px Consolas,monospace';g.textAlign='left';
for(i=1;i<=4;i++){g.beginPath();g.arc(cx,cy,vr*S*i/4,0,Math.PI*2);g.stroke();g.fillText((vr*i/4)+' m',cx+4,cy-vr*S*i/4+11);}
g.strokeStyle=C.grid;g.beginPath();g.moveTo(cx,6);g.lineTo(cx,H-6);g.moveTo(6,cy);g.lineTo(W-6,cy);g.stroke();
// The corridor of a lit beacon: a funnel out from the port along its centre line.
var G=R.guide&&R.guide.lit?R.guide:null;
if(G&&t){var cvx=(t.side==8)-(t.side==4),cvy=(t.side==2)-(t.side==1),c0x=cx+t.dx*S,c0y=cy-t.dy*S,gl=G.length,w0=1.5,w1=1.5+gl/5;
g.strokeStyle='rgba(255,181,61,0.55)';g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,4]);
for(i=-1;i<=1;i+=2){g.beginPath();g.moveTo(c0x-cvy*i*w0*S,c0y-cvx*i*w0*S);g.lineTo(c0x+(cvx*gl-cvy*i*w1)*S,c0y-(cvy*gl+cvx*i*w1)*S);g.stroke();}
g.beginPath();g.moveTo(c0x,c0y);g.lineTo(c0x+cvx*gl*S,c0y-cvy*gl*S);g.stroke();if(g.setLineDash)g.setLineDash([]);}
// Where she must come to rest, and the lead to it.
if(t){var tx=cx+t.dx*S,ty=cy-t.dy*S,th=(pod?2.5:0.5)*S,far=Math.sqrt(t.dx*t.dx+t.dy*t.dy)>vr;
g.strokeStyle=C.amber;g.fillStyle=C.amber;g.lineWidth=1;
if(!far){if(g.setLineDash)g.setLineDash([3,5]);g.beginPath();g.moveTo(cx,cy);g.lineTo(tx,ty);g.stroke();
if(g.setLineDash)g.setLineDash([7,4]);g.lineWidth=2;g.strokeRect(tx-th,ty-th,th*2,th*2);if(g.setLineDash)g.setLineDash([]);
g.lineWidth=1;g.beginPath();g.moveTo(tx-6,ty);g.lineTo(tx+6,ty);g.moveTo(tx,ty-6);g.lineTo(tx,ty+6);g.stroke();
// The side that meets the module or the port.
var sd=t.side,ex=(sd==4)-(sd==8),ey=(sd==1)-(sd==2);if(pod){ex=-ex;ey=-ey;}
g.lineWidth=4;g.beginPath();if(ex){g.moveTo(tx+ex*th,ty-th*0.5);g.lineTo(tx+ex*th,ty+th*0.5);}else{g.moveTo(tx-th*0.5,ty-ey*th);g.lineTo(tx+th*0.5,ty-ey*th);}g.stroke();g.lineWidth=1;}
}
g.restore();
// The craft herself.
g.strokeStyle=C.own;g.fillStyle=C.own;g.lineWidth=2;
if(pod){g.save();g.translate(cx,cy);g.rotate(R.heading*Math.PI/180);var ph=2.5*S;g.strokeRect(-ph,-ph,ph*2,ph*2);
g.beginPath();g.moveTo(0,-ph-9);g.lineTo(-6,-ph);g.lineTo(6,-ph);g.closePath();g.fill();
g.lineWidth=1;g.beginPath();g.moveTo(-5,0);g.lineTo(5,0);g.moveTo(0,-5);g.lineTo(0,5);g.stroke();g.restore();}
else{g.beginPath();g.arc(cx,cy,Math.max(5,S*0.5),0,Math.PI*2);g.stroke();
if(R.helm){var hx=cx+R.helm[0]*S,hy=cy-R.helm[1]*S;g.lineWidth=1;g.beginPath();g.moveTo(hx-4,hy-4);g.lineTo(hx+4,hy+4);g.moveTo(hx+4,hy-4);g.lineTo(hx-4,hy+4);g.stroke();}}
// Where her drift takes her in four seconds.
if(R.speed>0.01){var lead=pod?4:(R.run||1)/R.speed;var vx=R.vx*lead*S,vy=-R.vy*lead*S,vl=Math.sqrt(vx*vx+vy*vy),ux=vx/vl,uy=vy/vl;
g.strokeStyle=C.vec;g.fillStyle=C.vec;g.lineWidth=2;g.beginPath();g.moveTo(cx,cy);g.lineTo(cx+vx,cy+vy);g.stroke();
g.beginPath();g.moveTo(cx+vx+ux*7,cy+vy+uy*7);g.lineTo(cx+vx-uy*4,cy+vy+ux*4);g.lineTo(cx+vx+uy*4,cy+vy-ux*4);g.closePath();g.fill();}
// A target beyond the rim.
if(t&&Math.sqrt(t.dx*t.dx+t.dy*t.dy)>vr){var a=Math.atan2(t.dx,t.dy),rr=W/2-16,ax=cx+Math.sin(a)*rr,ay=cy-Math.cos(a)*rr;
g.save();g.translate(ax,ay);g.rotate(a);g.fillStyle=C.amber;g.beginPath();g.moveTo(0,-9);g.lineTo(-7,6);g.lineTo(7,6);g.closePath();g.fill();g.restore();
g.fillStyle=C.amber;g.textAlign='center';g.fillText(fix(t.range,1)+' m',cx+Math.sin(a)*(rr-22),cy-Math.cos(a)*(rr-22)+4);}
// The needle, the closing gauge and the alerts.
if(G)needles(g,G,W,H);
// The rim and north.
g.strokeStyle=C.hull;g.lineWidth=2;g.beginPath();g.arc(cx,cy,W/2-6,0,Math.PI*2);g.stroke();
g.fillStyle=C.own;g.font='12px Consolas,monospace';g.textAlign='center';g.fillText('N',cx,20);
g.textAlign='left';g.fillStyle=C.dim;g.font='10px Consolas,monospace';
g.fillText(pod?'POD CENTRE':'HATCH',10,H-22);g.fillText('1 TILE = 1 M',10,H-10);
g.textAlign='right';g.fillStyle=C.amber;g.fillText('DOCK BOX',W-10,H-22);g.fillStyle=C.vec;g.fillText(pod?'DRIFT, 4 S AHEAD':'THRUST STILL TO RUN',W-10,H-10);
}
take(R);pad();panel();draw();
</script></body></html>"}
