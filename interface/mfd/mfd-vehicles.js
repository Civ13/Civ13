// ---- a car, truck, APC or tank (kind vehicle): DRIVE, HULL, GUN and CREW
var VSIDE=['front','back','left','right'],VSIDEW={front:'FRONT',back:'REAR',left:'LEFT',right:'RIGHT'};
var VARM=['INTACT','DAMAGED','CRITICAL','BREACHED'],VARMC=['ok','amb','bad','bad'];
var VBAND={good:['GOOD','ok'],worn:['WORN','amb'],failing:['FAILING','bad'],broken:['BROKEN','bad']};
var VCREW=[['driver','DRIVER'],['gunner','GUNNER'],['loader','LOADER'],['commander','COMMANDER']];
var VARC=['OVER THE NOSE','RIGHT FRONT','RIGHT SIDE','RIGHT REAR','OVER THE REAR','LEFT REAR','LEFT SIDE','LEFT FRONT'];
function vCtl(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='vehicle'&&(R.page=='DRIVE'||R.page=='GUN')&&i>=0&&i<cs.length)go('control',cs[i]);}
function vTurn(n){return ((Math.round(Number(n)||0)%360)+360)%360;}
function vDeg(n){n=vTurn(n);return (n<10?'00':n<100?'0':'')+n;}
function vPoint(n){return ['N','NE','E','SE','S','SW','W','NW'][Math.round(vTurn(n)/45)%8];}
function vDist(t){t=Math.max(0,Math.round(Number(t)||0));return t<1000?t+' <small>m</small>':num(t/1000,t<10000?2:1)+' <small>km</small>';}
function vEngine(s){return s=='on'?['RUNNING','green','ok']:s=='off'?['OFF','off','']:s=='broken'?['DAMAGED','red','bad']:['NONE FITTED','red','bad'];}
function vWorst(sd){var i,w=-1,s;for(i=0;i<4;i++){s=sd?sd[VSIDE[i]]:null;if(known(s)&&Number(s)>w)w=Math.min(3,Number(s));}return w;}
function vRoom(page){return $('p_vehicle_'+page).clientHeight-14;}
// a narrow window sets smaller figures (the vs rules in the style sheet)
function vSlim(page){var e=$('p_vehicle_'+page),slim=e.clientWidth<720;e.className='pg'+(slim?' vs':'');return slim;}
// a key for each control of the station; the last of an odd count, and Fire, run the full width,
// and in a narrow column every key does. Returns the rows they take.
function vKeys(id,cs,pre){
var i,h='',n=cs.length,fire=n&&cs[n-1]=='Fire'?1:0,odd=(n-fire)%2==1,one=$(id).clientWidth<236;
for(i=0;i<n;i++){var wide=one||(fire&&i==n-1)||(odd&&i==n-1-fire),cls=cs[i]=='Fire'?'now':/^(Stop the engine|Shift to )/.test(cs[i])?'stop':'';
h+='<button id="'+pre+i+'" class="'+cls+(wide?' wide':'')+'" onclick="vCtl('+i+')" title="'+esc(cs[i])+'">'+esc(cs[i])+'</button>';}
put(id,h);
return one?n:Math.ceil((n-fire)/2)+fire;
}
// every warning that fits room pixels: one column, two when it must, then a count of the rest
function vWarns(id,cnt,ws,room){
var e=$(id),i,h='',per=Math.max(2,Math.floor(room/27)),two=ws.length>per,most=two?per*2:per,show=ws.length>most?most-1:ws.length;
put(cnt,ws.length?String(ws.length):'');
for(i=0;i<show;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w" style="color:'+wc+';border-left-color:'+wc+'" title="'+esc(ws[i][0])+'">'+esc(ws[i][0])+'</div>';}
if(show<ws.length)h+='<div class="w dim" style="border-left-color:#1c4a55">+ '+(ws.length-show)+' MORE</div>';
e.className=two?'wg vt':'';
put(id,h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>');
}
// the vehicle from above, nose up: o.sides, o.wheels or o.gear, o.engine, o.leaking, o.bearing
function vPlan(box,cv,o){
var g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,i,sd=o.sides||{},ws=o.wheels||null,pt=8,pb=o.legend&&W>=240?30:8;
var hh=Math.max(40,H-pt-pb-44),hw=Math.max(24,Math.min(hh*0.5,(W-72)/1.5));hh=Math.min(hh,hw*2.3);
var tw=Math.max(6,Math.round(hw*0.17)),gap=Math.max(3,Math.round(hw*0.05)),cx=Math.round(W/2),x0=Math.round(cx-hw/2),x1=x0+Math.round(hw),y0=Math.round(pt+22+(H-pt-pb-44-hh)/2),y1=y0+Math.round(hh),cy=(y0+y1)/2,at=Math.max(5,Math.round(hw*0.085)),ch=Math.round(hw*0.2);
var SC=[C.green,C.amber,C.red,C.red];
function box4(x,y,w,h2,r){g.beginPath();g.moveTo(x+r,y);g.lineTo(x+w-r,y);g.lineTo(x+w,y+r);g.lineTo(x+w,y+h2-r);g.lineTo(x+w-r,y+h2);g.lineTo(x+r,y+h2);g.lineTo(x,y+h2-r);g.lineTo(x,y+r);g.closePath();}
function dash(on){if(g.setLineDash)g.setLineDash(on?[5,4]:[]);}
function fit(text,max){return g.measureText(text).width<=max?text:'';}
function part(x,y,w,h2,band){
var col=band=='good'?C.green:band=='worn'?C.amber:band=='plain'?C.mid:C.red,q;
box4(x,y,w,h2,Math.min(3,w/3));
if(band=='broken'){g.fillStyle=C.bg;g.fill();g.strokeStyle=C.red;g.lineWidth=2;dash(1);g.stroke();dash(0);
g.lineWidth=1.5;g.beginPath();g.moveTo(x+2,y+2);g.lineTo(x+w-2,y+h2-2);g.moveTo(x+w-2,y+2);g.lineTo(x+2,y+h2-2);g.stroke();return;}
g.fillStyle=col;g.fill();g.strokeStyle=C.bg;g.lineWidth=1;
for(q=y+4;q<y+h2-2;q+=4){g.beginPath();g.moveTo(x+1,Math.round(q)+0.5);g.lineTo(x+w-1,Math.round(q)+0.5);g.stroke();}
}
// the running gear: every wheel and track where it runs (a track runs the length of its tile, a
// wheel is short), or a track a side when only the sides are known
var mid=[];
if(ws&&ws.length){var lo=null,hi=null;
for(i=0;i<ws.length;i++){var al=Number(ws[i].along)||0;if(lo===null||al<lo)lo=al;if(hi===null||al>hi)hi=al;}
var span=hi-lo,rows=Math.round(span)+1,sh=Math.max(6,Math.min(hh*0.34,(hh-4)/rows-3));
for(i=0;i<ws.length;i++){var w=ws[i],ph=/track/i.test(String(w.name))?sh:Math.min(sh,Math.max(8,tw*2)),fr=span>0?(hi-(Number(w.along)||0))/span:0.5,wy=Math.round(y0+2+fr*(hh-4-ph));
if(w.side=='left')part(x0-gap-tw,wy,tw,ph,w.band);else if(w.side=='right')part(x1+gap,wy,tw,ph,w.band);else mid.push([wy,w.band,ph]);}}
else if(o.gear){part(x0-gap-tw,y0+2,tw,hh-4,o.gear.left?'broken':'plain');part(x1+gap,y0+2,tw,hh-4,o.gear.right?'broken':'plain');}
// the hull, its nose cut at the corners
g.beginPath();g.moveTo(x0+ch,y0);g.lineTo(x1-ch,y0);g.lineTo(x1,y0+ch);g.lineTo(x1,y1);g.lineTo(x0,y1);g.lineTo(x0,y0+ch);g.closePath();g.fillStyle='#07121a';g.fill();g.strokeStyle=C.ring;g.lineWidth=1;g.stroke();
for(i=0;i<mid.length;i++)part(Math.round(cx-tw/2),mid[i][0],tw,mid[i][2],mid[i][1]);
// each side in the colour of its worst plate
function plate(side,trace){
var s=sd[side],kn=known(s);s=Math.max(0,Math.min(3,Number(s)||0));
g.lineJoin='miter';g.lineCap='butt';
if(!kn){g.strokeStyle=C.ring;g.lineWidth=1;dash(1);trace();g.stroke();dash(0);return;}
g.strokeStyle=SC[s];g.lineWidth=at;trace();g.stroke();
if(s==3){g.strokeStyle=C.bg;g.lineWidth=Math.max(1,at-4);trace();g.stroke();g.strokeStyle=C.red;g.lineWidth=1;dash(1);trace();g.stroke();dash(0);}
}
var hf=at/2;
plate('front',function(){g.beginPath();g.moveTo(x0+hf,y0+ch+1);g.lineTo(x0+ch+hf*0.4,y0+hf);g.lineTo(x1-ch-hf*0.4,y0+hf);g.lineTo(x1-hf,y0+ch+1);});
plate('left',function(){g.beginPath();g.moveTo(x0+hf,y0+ch+4);g.lineTo(x0+hf,y1-at-3);});
plate('right',function(){g.beginPath();g.moveTo(x1-hf,y0+ch+4);g.lineTo(x1-hf,y1-at-3);});
plate('back',function(){g.beginPath();g.moveTo(x0,y1-hf);g.lineTo(x1,y1-hf);});
// the engine in the tail and the tank before it
var iw=x1-x0-2*at-10,ex=x0+at+5,eh=Math.round(Math.min(30,hh*0.14)),ey=y1-at-5-eh,th=Math.round(Math.min(22,hh*0.1)),ty=ey-5-th,st=o.engine,label;
if(st&&iw>12){g.font='10px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ec=st=='on'?C.green:st=='broken'?C.red:st=='off'?C.dim:C.ring;
if(st=='broken'){g.fillStyle=C.red;g.fillRect(ex,ey,iw,eh);}
g.strokeStyle=ec;g.lineWidth=1;dash(st=='none');g.strokeRect(ex+0.5,ey+0.5,iw-1,eh-1);dash(0);
label=fit(st=='none'?'NO ENGINE':st=='broken'?'ENGINE OUT':'ENGINE',iw-4)||fit('ENG',iw-4);
g.fillStyle=st=='broken'?C.bg:ec==C.ring?C.dim:ec;if(label&&eh>=11)g.fillText(label,cx,ey+eh/2+1);
g.strokeStyle=o.leaking?C.amber:C.ring;g.strokeRect(ex+0.5,ty+0.5,iw-1,th-1);
label=fit(o.leaking?'TANK LEAKS':'TANK',iw-4)||fit(o.leaking?'LEAK':'',iw-4);
g.fillStyle=o.leaking?C.amber:C.dim;if(label&&th>=11)g.fillText(label,cx,ty+th/2+1);}
// the gun where it bears from the nose
if(known(o.bearing)){var a=vTurn(o.bearing)*Math.PI/180,tr=Math.max(6,hw*0.22),gy=y0+hh*0.4,gl=Math.max(tr+10,hh*0.4),gc=o.traversing?C.amber:C.hot,bx=cx+Math.sin(a)*gl,by=gy-Math.cos(a)*gl;
g.lineCap='butt';g.strokeStyle=C.bg;g.lineWidth=8;g.beginPath();g.moveTo(cx,gy);g.lineTo(bx,by);g.stroke();
g.strokeStyle=gc;g.lineWidth=4;g.beginPath();g.moveTo(cx,gy);g.lineTo(bx,by);g.stroke();
g.fillStyle='#0b1d26';g.strokeStyle=gc;g.lineWidth=2;g.beginPath();g.arc(cx,gy,tr,0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=gc;g.beginPath();g.arc(cx,gy,2.5,0,Math.PI*2);g.fill();}
// what each side reads
function tag(side,x,y,turn){
var s=sd[side],kn=known(s);s=Math.max(0,Math.min(3,Number(s)||0));
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';g.fillStyle=kn?SC[s]:C.dim;
g.save();g.translate(x,y);if(turn)g.rotate(turn);g.fillText(VSIDEW[side]+' '+(kn?VARM[s]:'NO PLATE'),0,0);g.restore();
}
tag('front',cx,y0-11,0);tag('back',cx,y1+12,0);
tag('left',x0-gap-tw-11,cy,-Math.PI/2);tag('right',x1+gap+tw+11,cy,Math.PI/2);
// the colours
if(pb>=30){var ks=[['GOOD',C.green,0],['WORN',C.amber,0],['CRITICAL',C.red,0],['GONE',C.red,1]],kw=0,kx;
g.font='10px '+FONT;g.textAlign='left';g.textBaseline='middle';
for(i=0;i<ks.length;i++)kw+=14+g.measureText(ks[i][0]).width+(i<ks.length-1?12:0);
kx=Math.round((W-kw)/2);
for(i=0;i<ks.length;i++){if(ks[i][2]){g.strokeStyle=ks[i][1];g.lineWidth=1;dash(1);g.strokeRect(kx+0.5,H-18.5,9,9);dash(0);}else{g.fillStyle=ks[i][1];g.fillRect(kx,H-19,10,10);}
g.fillStyle=C.dim;g.fillText(ks[i][0],kx+14,H-13);kx+=14+g.measureText(ks[i][0]).width+12;}}
}

// ---- DRIVE (vehicle)
function vDial(d){
var cv=$('vd_dial'),g=canvasIn($('vd_dialbox'),cv);if(!g)return;
var W=cv.width,H=cv.height,top=Number(d.top_kmh)||0,sp=Number(d.kmh)||0,v,a,b;
var full=Math.max(10,Math.ceil(Math.max(top,sp)/10)*10),r=Math.max(34,Math.min(W/2-14,(H-16)/1.92)),cx=W/2,cy=Math.round((H-r*1.92)/2+r)+2,share=Math.max(0,Math.min(1,sp/full));
var step=full<=40?5:full<=80?10:full<=160?20:50,minor=step==5?1:step/2,small=r<70;
function ang(s){return (-120+240*s)*Math.PI/180;}
function pt(s,rad){var q=ang(s);return [cx+Math.sin(q)*rad,cy-Math.cos(q)*rad];}
// the scale: a dim arc, lit as far as the needle, the top gear's speed marked
g.lineWidth=small?5:7;g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(1)-Math.PI/2);g.stroke();
if(share>0){g.strokeStyle=d.reverse?C.amber:C.mid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(share)-Math.PI/2);g.stroke();}
g.font=(small?'10px ':'11px ')+FONT;g.textAlign='center';g.textBaseline='middle';
for(v=0;v<=full+0.001;v+=minor){var major=Math.abs(v/step-Math.round(v/step))<0.001;if(small&&!major)continue;
a=pt(v/full,r-4);b=pt(v/full,r-(major?14:9));g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();
if(major&&(!small||Math.round(v/step)%2==0)){b=pt(v/full,r-(small?22:27));g.fillStyle=C.dim;g.fillText(String(Math.round(v)),b[0],b[1]);}}
if(top>0&&top<=full){a=pt(top/full,r+7);b=pt(top/full,r-7);g.strokeStyle=C.green;g.lineWidth=3;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
// the needle and the figure
a=pt(share,r-16);b=pt(share,-r*0.13);g.strokeStyle=C.hot;g.lineWidth=3;g.beginPath();g.moveTo(b[0],b[1]);g.lineTo(a[0],a[1]);g.stroke();
g.fillStyle=C.amber;g.beginPath();g.arc(cx,cy,small?4:5,0,Math.PI*2);g.fill();
g.fillStyle=d.reverse&&sp>0?C.amber:C.hot;g.font='bold '+Math.round(r*0.42)+'px '+FONT;g.textBaseline='alphabetic';g.fillText(num(sp,sp>0&&sp<10?1:0),cx,cy+r*0.73);
g.fillStyle=C.dim;g.font='11px '+FONT;g.fillText(d.reverse&&sp>0?'km/h IN REVERSE':'km/h',cx,cy+r*0.73+16);
}
function vDrive(d){
var i,h='',st=String(d.engine||'none'),gear=known(d.gear)?Number(d.gear)||0:null,top=Math.max(1,Number(d.top)||0,gear||0),rev=!!d.reverse,cs=d.controls||[],kmh=Number(d.kmh)||0,en=vEngine(st);
vSlim('DRIVE');
put('vd_on',d.moving&&kmh>0?(rev?'BACKING':'UNDER WAY'):'STANDING')
put('vd_gear',gear===null?(st=='on'?'':'ENGINE '+(st=='off'?'OFF':'OUT')):gear>0?'GEAR '+gear+' OF '+top:'NEUTRAL')
for(i=0;i<=top;i++)h+='<div class="nt'+(i==0?' zero':'')+(i==top?' last':'')+(gear!==null&&i<=gear&&(i>0||gear==0)?' lit':'')+'">'+(i==0?'N':i)+'</div>';
put('vd_notches',h)
put('vd_way',rev?'REVERSE':'FORWARD')
put('vd_dir','<div class="gr"><span><span class="big'+(rev?'':' lit')+'">F</span><span class="big'+(rev?' amber':'')+'">R</span></span><span class="k">TOP <span class="v">'+num(d.top_kmh,Number(d.top_kmh)%1?1:0)+' <small>km/h</small></span></span></div>')
// the engine and what it has to burn
var e=$('vd_eng');e.className='an '+en[1];
e.innerHTML=(d.steam?'STEAM ':'')+'ENGINE'+(d.engine_name?' &middot; '+up(d.engine_name):'')+'<b>'+en[0]+'</b>';
var share=d.fuel,tank=Number(d.fuel_max)||0,left=Number(d.fuel_left)||0,has=known(share)&&tank>0,ls=d.lines||[];
put('vd_fp',has?pct(share)+' %':'')
if(has){h=bar('IN THE TANK',share,num(left,left<100&&left%1?1:0)+' <small>/ '+fig(tank)+' L</small>',[[0.15,0]],0.15);
h+='<div class="fts" style="margin-top:0"><div class="ft"><span class="k">RANGE</span><b'+(share<0.15?' class="bad"':'')+'>'+vDist(d.range)+'</b></div><div class="ft r"><span class="k">LEFT</span><b'+(share<0.15?' class="bad"':'')+'>'+num(left,left<100&&left%1?1:0)+' <small>L</small></b></div></div>';}
else h='<div class="line dim"><span>No fuel tank is connected to the engine.</span></div>';
put('vd_fuel',h)
h='';for(i=has?1:0;i<ls.length;i++)h+='<div class="note">'+esc(ls[i])+'</div>';
put('vd_lines',h||'<div class="line dim"><span>The gauge reads nothing more.</span></div>')
// every warning, and the driver's keys
var rows=vKeys('vd_ctl',cs,'vdk');
vWarns('vd_warns','vd_wn',d.warn||[],vRoom('DRIVE')-(cs.length?rows*42+12:44)-76);
put('vd_who',cs.length?'DRIVER':'WATCHING')
put('vd_note',cs.length?'':'<div class="watch">WATCHING - the driver has the wheel and the lever</div>')
// the dial last, once the boxes under it have their height
vDial(d);
}

// ---- HULL (vehicle)
function vHull(d){
var i,h='',sd=d.sides||{},ws=(d.wheels||[]).slice(0),st=String(d.engine||'none'),en=vEngine(st),worst=vWorst(sd),br=[],crit=[],out=0,bad=0;
vSlim('HULL');
put('vh_hd',d.heading?'NOSE '+up(d.heading):'')
for(i=0;i<4;i++){var s=sd[VSIDE[i]],kn=known(s);s=Math.max(0,Math.min(3,Number(s)||0));if(kn&&s>=3)br.push(VSIDEW[VSIDE[i]]);else if(kn&&s==2)crit.push(VSIDEW[VSIDE[i]]);
h+=cell(VSIDEW[VSIDE[i]],kn?VARM[s]:'<small>NO PLATE</small>',kn?VARMC[s]:'dim','wide');}
put('vh_sides',h)
// the running gear, the worst first
for(i=0;i<ws.length;i++){if(ws[i].band=='broken')out++;else if(ws[i].band=='failing')bad++;}
ws.sort(function(a,b){return (Number(a.condition)||0)-(Number(b.condition)||0);});
put('vh_wn',ws.length?(out?out+'/'+ws.length+' OUT':ws.length+' FITTED'):'')
var box=$('vh_wheels'),slim=box.clientWidth<230,room=Math.max(2,Math.floor((box.clientHeight-8)/21)),show=ws.length>room?room-1:ws.length;h='';
for(i=0;i<show;i++){var w=ws[i],b=VBAND[w.band]||['- -','dim'],al=Number(w.along)||0;
h+='<div class="vw"><span class="q">'+(w.side=='left'?'L':w.side=='right'?'R':'C')+'</span><span class="t" title="'+esc(w.name)+'">'+up(w.name)+'<small>'+(al>0.4?'FRONT':al<-0.4?'REAR':'MID')+'</small></span>'+(slim?'':'<span class="s '+b[1]+'">'+b[0]+'</span>')+'<span class="p '+b[1]+'">'+pct(w.condition)+' %</span></div>';}
if(show<ws.length)h+='<div class="vw"><span class="t dim">'+(ws.length-show)+' more, none of them worse</span></div>';
vList(box.id,h||'<div class="line dim"><span>No wheel or track is fitted.</span></div>');
put('vh_eng',cell('ENGINE',en[0],en[2],'wide')+cell('FUEL TANK',d.leaking?'LEAKING':'TIGHT',d.leaking?'amb':'ok','wide')+cell('FRAMES',num(d.frames),'','wide'))
// the worst of it
var a=$('vh_alert'),ac='green',al2='SOUND',ar=num(d.frames)+' frames';
if(br.length){ac='red';al2='BREACHED';ar=br.join(', ');}
else if(out){ac='red';al2='RUNNING GEAR';ar=out+' OUT OF '+ws.length;}
else if(st=='broken'||st=='none'){ac='red';al2='ENGINE';ar=en[0];}
else if(crit.length){ac='amber';al2='CRITICAL';ar=crit.join(', ');}
else if(d.leaking){ac='amber';al2='FUEL TANK';ar='LEAKING';}
else if(bad){ac='amber';al2='RUNNING GEAR';ar=bad+' FAILING';}
else if(worst==1){ac='amber';al2='DAMAGED';ar='armour';}
a.className='band '+ac;a.innerHTML='<b>'+al2+'</b><span>'+esc(ar)+'</span>';
vWarns('vh_warns','vh_an',d.warn||[],vRoom('HULL')-232);
vPlan($('vh_planbox'),$('vh_plan'),{sides:sd,wheels:d.wheels||[],engine:st,leaking:!!d.leaking,legend:1});
}

// ---- GUN (vehicle)
function vBearing(d){
var cv=$('vg_dial'),g=canvasIn($('vg_dialbox'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.max(30,Math.min(W,H)/2-24),i,p,q,brg=vTurn(d.bearing),hd=vTurn(d.hull_heading),col=d.traversing?C.amber:C.hot;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
// the rim, in degrees off the nose
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r*0.55,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?12:i%45==0?8:5)));}
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';
if(r>=70)for(i=0;i<4;i++){p=pt(i*90,r-24);g.fillStyle=i==0?C.hot:C.dim;g.fillText(vDeg(i*90),p[0],p[1]+1);}
// north, on the rim
p=pt(-hd,r+3);q=pt(-hd,r+9);g.strokeStyle=C.green;g.lineWidth=2;seg(p,q);
p=pt(-hd,r+16);g.fillStyle=C.green;g.font='bold 11px '+FONT;g.fillText('N',p[0],p[1]+1);
// the arc the gun lies in
var a0=(brg-7.5-90)*Math.PI/180,a1=(brg+7.5-90)*Math.PI/180;
g.globalAlpha=0.16;g.fillStyle=col;g.beginPath();g.moveTo(cx,cy);g.arc(cx,cy,r-13,a0,a1);g.closePath();g.fill();g.globalAlpha=1;
// the hull, nose up
var hw=Math.round(r*0.34),hh=Math.round(r*0.66),x0=cx-hw/2,y0=cy-hh/2,tw=Math.max(3,Math.round(hw*0.18)),ch=Math.round(hw*0.22);
g.fillStyle=C.ring;g.fillRect(x0-tw-2,y0+2,tw,hh-4);g.fillRect(x0+hw+2,y0+2,tw,hh-4);
g.beginPath();g.moveTo(x0+ch,y0);g.lineTo(x0+hw-ch,y0);g.lineTo(x0+hw,y0+ch);g.lineTo(x0+hw,y0+hh);g.lineTo(x0,y0+hh);g.lineTo(x0,y0+ch);g.closePath();g.fillStyle='#07121a';g.fill();g.strokeStyle=C.mid;g.lineWidth=1;g.stroke();
g.strokeStyle=C.fg;g.lineWidth=2;g.beginPath();g.moveTo(x0+ch,y0+1);g.lineTo(x0+hw-ch,y0+1);g.stroke();
// the gun
p=pt(brg,r-15);g.lineCap='butt';g.strokeStyle=C.bg;g.lineWidth=9;seg([cx,cy],p);g.strokeStyle=col;g.lineWidth=5;seg([cx,cy],p);
g.fillStyle='#0b1d26';g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.arc(cx,cy,Math.max(6,hw*0.36),0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=col;g.beginPath();g.arc(cx,cy,3,0,Math.PI*2);g.fill();
}
function vGun(d){
var has=!!d.turret&&known(d.bearing);
$('vg_none').style.display=has?'none':'block';$('vg_main').style.display=has?'flex':'none';if(!has)return;
var h='',w=d.weapon||{},brg=vTurn(d.bearing),rng=Number(d.range)||0,mx=Number(d.max_range)||0,cs=d.controls||[],st=String(d.engine||'none'),en=vEngine(st),sd=d.hull||{},worst=vWorst(sd),n=Number(d.weapons)||0,sp=Number(d.speed)||0;
vSlim('GUN');
put('vg_brg',VARC[Math.round(brg/45)%8]+(d.traversing?' &middot; TRAVERSING':''))
put('vg_figs','<div class="ft"><span class="k">GUN</span><b'+(d.traversing?' class="amb"':'')+'>'+vDeg(brg)+'</b></div><div class="ft r"><span class="k">TRUE '+vPoint(d.azimuth)+'</span><b>'+vDeg(d.azimuth)+'</b></div><div class="ft r"><span class="k">HULL '+vPoint(d.hull_heading)+'</span><b>'+vDeg(d.hull_heading)+'</b></div>')
// the breech and the weapon
var b=$('vg_breech'),bc='',bt='EMPTY',bs='BREECH',bb=' class="bad"';
if(!w.name){bc='off';bt='NO WEAPON';bb='';}else if(w.loading){bc='amber';bt='LOADING';bb='';}else if(w.loaded){bc='green';bt=up(w.loaded);bs='BREECH &middot; LOADED';bb='';}
b.className='an '+bc;b.innerHTML=bs+'<b'+bb+'>'+bt+'</b>';
put('vg_wn',n>1?n+' FITTED':'')
put('vg_wname',w.name?up(w.name):'<span class="dim">NONE</span>')
h='';
if(w.cannon)h+=cell('WITHIN REACH',num(w.reach)+' <small>'+(Number(w.reach)==1?'round':'rounds')+'</small>',Number(w.reach)>0?'':'bad','wide');
put('vg_weapon',h)
put('vg_range',bar('SET',mx>0?rng/mx:0,num(rng)+' <small>/ '+num(mx)+' m</small>'))
// the vehicle under the gun
put('vg_lamps',lampH('TRAVERSING',d.traversing?'amber':'')+lampH('FIRING',d.firing?'red':''))
h=cell('ENGINE',en[0],en[2],'wide')+cell('UNDER WAY',sp>0?'GEAR '+sp+(d.reverse?' <small>REVERSE</small>':''):'<small>STANDING</small>',sp>0&&d.reverse?'amb':'','wide');
h+=cell('FUEL',known(d.fuel)?pct(d.fuel)+' <small>%</small>':'<small>- -</small>',known(d.fuel)&&d.fuel<0.15?'bad':'','wide')+cell('ARMOUR',worst<0?'<small>NO PLATE</small>':VARM[worst],worst<0?'dim':VARMC[worst],'wide');
put('vg_veh',h)
// the keys of the station
vKeys('vg_ctl',cs,'vgk');
var who=String(d.station||'');
put('vg_who',cs.length?up(who):'WATCHING')
put('vg_note',cs.length?(who=='loader'?'<div class="watch">The gunner lays and fires the gun.</div>':''):'<div class="watch">WATCHING - the gunner lays and fires the gun</div>')
vBearing(d);
}

// ---- CREW (vehicle)
function vCrew(d){
var i,h='',cr=d.crew||{},st=String(d.engine||'none'),en=vEngine(st),w=d.weapon||{},ws=d.warn||[],sd=d.hull||{},worst=vWorst(sd),fit=0,seats=0,leak=false,sp=Number(d.speed)||0,has=known(d.bearing);
vSlim('CREW');
for(i=0;i<ws.length;i++)if(/LEAK/.test(String(ws[i][0])))leak=true;
for(i=0;i<VCREW.length;i++){var s=String(cr[VCREW[i][0]]||'none'),cls=s=='fit'?'ok':s=='down'?'bad':'dim',wd=s=='fit'?'FIT':s=='down'?'DOWN':s=='empty'?'EMPTY':'NO SEAT';
if(s!='none')seats++;if(s=='fit')fit++;
h+='<div class="cw'+(s=='fit'?' key':s=='down'?' vdn':s=='none'?' vno':'')+'"><span class="vd'+(s=='fit'?' g':s=='down'?' r':s=='empty'?' e':'')+'"></span><span class="cm'+(s=='fit'||s=='down'?'':' dim')+'">'+VCREW[i][1]+'</span><span class="cs '+cls+'">'+wd+'</span></div>';}
put('vc_crew',h);put('vc_n',fit+' OF '+seats+' FIT')
// the gun
put('vc_gh',has?(d.traversing?'TRAVERSING':VARC[Math.round(vTurn(d.bearing)/45)%8]):'')
put('vc_wname',w.name?up(w.name):'<span class="dim">'+(has?'NO WEAPON':'NO TURRET')+'</span>')
h='';
if(has){h=cell('OFF NOSE',vDeg(d.bearing),d.traversing?'amb':'','wide')+cell('RANGE',num(d.range)+' <small>/ '+num(d.max_range)+' m</small>','','wide');
h+=cell('BREECH',!w.name?'<small>- -</small>':w.loading?'LOADING':w.loaded?up(w.loaded):'EMPTY',!w.name?'':w.loading?'amb':w.loaded?'ok':'bad','wide');
if(w.cannon)h+=cell('WITHIN REACH',num(w.reach)+' <small>'+(Number(w.reach)==1?'round':'rounds')+'</small>',Number(w.reach)>0?'':'bad','wide');}
put('vc_gun',h)
// from above
vPlan($('vc_planbox'),$('vc_plan'),{sides:sd,gear:d.gear||{},engine:st,leaking:leak,bearing:has?d.bearing:null,traversing:!!d.traversing,legend:1});
put('vc_ph',worst<0?'':VARM[worst])
// what is left to run on
var e=$('vc_eng');e.className='an vh '+en[1];e.innerHTML='ENGINE<b>'+(st=='none'?'NONE':en[0])+'</b>';
e=$('vc_way');e.className='an vh r '+(sp>0?(d.reverse?'amber':'cyan'):'off');e.innerHTML='UNDER WAY<b>'+(sp>0?(d.reverse?'REV ':'GEAR ')+sp:'HALTED')+'</b>';
var share=d.fuel,fk=known(share);
put('vc_fp',fk?pct(share)+' %':'')
h=fk?bar('IN THE TANK',share,pct(share)+' <small>%</small>',[[0.15,0]],0.15)+'<div class="gr" style="margin-top:-2px"><span class="k">RANGE LEFT</span><span class="v'+(share<0.15?' bad':'')+'">'+vDist(d.range_left)+'</span></div>':'<div class="line dim"><span>No fuel tank is connected to the engine.</span></div>';
put('vc_fuel',h)
vWarns('vc_warns','vc_wn',ws,vRoom('CREW')-(fk?192:150));
}
// ---- STORES (vehicle): read only, it sends no orders
function vWeight(n){n=Math.round((Number(n)||0)*10)/10;return num(n,n%1?1:0);}
// a line for each kind of thing: "3 x wrench"; the server's last line may sum the rest as "other things"
function vItems(its){
var i,h='';
for(i=0;its&&i<its.length;i++){var X=its[i]||{},nm=String(X.name===null||X.name===undefined?'':X.name);
h+='<div class="vsi'+(nm=='other things'?' o':'')+'"><span class="q">'+num(X.count)+'<small>x</small></span><span class="t" title="'+esc(nm)+'">'+esc(nm)+'</span></div>';}
return h;
}
// a list keeps its place while the readings come
function vStores(d){
var ss=d.stores||[],ls=d.loose||[],i,h='',lk=0,ln=0,slim,w=Number(d.weight)||0,vw=Number(d.vehicle_weight)||0,lw=Number(d.loose_weight)||0,none=!ss.length&&!ls.length;
$('vs_none').style.display=none?'block':'none';$('vs_main').style.display=none?'none':'flex';if(none)return;
slim=vSlim('STORES')?'wide':'';
for(i=0;i<ss.length;i++){var S=ss[i]||{},L=S.liquid,its=S.items||[],b='';
if(S.locked){lk++;b='<div class="vsn">'+tag('locked',C.amber)+'Only its weight shows.</div>';}
else{b=vItems(its);
if(L){var cap=Number(L.capacity)||0,vol=Number(L.volume)||0;b+='<div class="gr"><span class="k">'+(vol>0?up(L.name):'EMPTY')+'</span><span class="v">'+num(vol)+' <small>/ '+num(cap)+'</small></span></div><div class="bar thin"><i style="width:'+pct(cap>0?vol/cap:0)+'%"></i></div>';}
if(!its.length&&!L)b='<div class="vsn">Empty.</div>';}
h+='<div class="vst'+(S.locked?' vlk':'')+'"><div class="vsh">'+tag(S.kind||'store',C.fg)+'<span class="t" title="'+esc(S.name||'')+'">'+up(S.name||'store')+'</span>'+'<span class="p"><small>WEIGHT</small>'+vWeight(S.weight)+'</span></div><div class="vsb">'+b+'</div></div>';}
vList('vs_list',ss.length?'<div id="vs_cols">'+h+'</div>':'<div class="evnone">NO STORES ABOARD<small>No crate, locker, hold or barrel is aboard.</small></div>');
put('vs_n',ss.length?String(ss.length):'');
// all that is stowed against the whole vehicle
var share=vw>0?w/vw:0;
put('vs_pc',vw>0?pct(share)+' %':'');
put('vs_load',bar('STOWED WEIGHT',share,vWeight(w)+' <small>/ '+vWeight(vw)+'</small>'));
put('vs_figs',cell('IN STORES',vWeight(Math.max(0,w-lw)),w-lw>0?'':'dim',slim)+cell('LOOSE',vWeight(lw),lw>0?'':'dim',slim)+cell('STORES',String(ss.length),ss.length?'':'dim',slim)+cell('LOCKED',String(lk),lk?'amb':'dim',slim));
for(i=0;i<ls.length;i++)ln+=Math.max(0,Math.round(Number((ls[i]||{}).count)||0));
put('vs_ln',ln?String(ln):'');
vList('vs_loose',vItems(ls)||'<div class="vsn">Nothing lies loose.</div>');
}
mfdMountHtml("<div class='pg' id='p_vehicle_DRIVE'><div style='display:flex;height:100%'>\n<div class='col vc first'>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>SPEED <span id='vd_on'></span></h2><div class='cvbox' id='vd_dialbox'><canvas id='vd_dial' width='10' height='10'></canvas></div></div>\n<div class='sec'><h2>GEAR <span id='vd_gear'></span></h2><div class='in'><div id='vd_notches' style='display:flex'></div></div></div>\n<div class='sec' style='margin-bottom:0'><h2>DIRECTION <span id='vd_way'></span></h2><div class='in' id='vd_dir'></div></div>\n</div>\n<div class='col vc'>\n<div class='anrow'><div class='an' id='vd_eng'></div></div>\n<div class='sec'><h2>FUEL <span id='vd_fp'></span></h2><div class='in' id='vd_fuel'></div></div>\n<div class='sec fill secf'><h2>FUEL GAUGE</h2><div class='in' id='vd_lines' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>\n</div>\n<div class='col vc'>\n<div class='sec'><h2>WARNINGS <span id='vd_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='vd_warns'></div></div></div>\n<div class='sec fill'><h2>CONTROLS <span id='vd_who'></span></h2><div class='in'><div class='pad fk' id='vd_ctl'></div><div id='vd_note'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_vehicle_HULL'><div style='display:flex;height:100%'>\n<div class='col vc first wide'><div class='sec fill secf'><h2>FROM ABOVE <span id='vh_hd'></span></h2><div class='cvbox' id='vh_planbox'><canvas id='vh_plan' width='10' height='10'></canvas></div></div></div>\n<div class='col vc'>\n<div class='sec'><h2>ARMOUR <span>worst plate</span></h2><div class='in' style='padding-bottom:1px'><div class='g' id='vh_sides'></div></div></div>\n<div class='sec fill secf'><h2>RUNNING GEAR <span id='vh_wn'></span></h2><div class='in' id='vh_wheels' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>\n</div>\n<div class='col vc'>\n<div class='band' id='vh_alert'></div>\n<div class='sec'><h2>ENGINE AND TANK</h2><div class='in' style='padding-bottom:1px'><div class='g' id='vh_eng'></div></div></div>\n<div class='sec fill'><h2>WARNINGS <span id='vh_an'></span></h2><div class='in' style='padding-bottom:2px'><div id='vh_warns'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_vehicle_GUN'><div class='vnone' id='vg_none'>NO TURRET<small>This seat works no gun.</small></div><div id='vg_main' style='display:flex;height:100%'>\n<div class='col vc first wide'>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>BEARING <span id='vg_brg'></span></h2><div class='cvbox' id='vg_dialbox'><canvas id='vg_dial' width='10' height='10'></canvas></div></div>\n<div class='sec' style='margin-bottom:0'><h2>DEGREES</h2><div class='in'><div class='fts vfig' id='vg_figs' style='margin-top:0'></div></div></div>\n</div>\n<div class='col vc'>\n<div class='anrow'><div class='an' id='vg_breech'></div></div>\n<div class='sec'><h2>WEAPON <span id='vg_wn'></span></h2><div class='in' style='padding-bottom:1px'><div class='vname' id='vg_wname'></div><div class='g' id='vg_weapon'></div></div></div>\n<div class='sec'><h2>RANGE <span>tiles</span></h2><div class='in' id='vg_range'></div></div>\n<div class='sec fill'><h2>THE VEHICLE</h2><div class='in'><div class='lamps' id='vg_lamps'></div><div class='g' id='vg_veh'></div></div></div>\n</div>\n<div class='col vc'>\n<div class='sec fill'><h2>CONTROLS <span id='vg_who'></span></h2><div class='in'><div class='pad fk' id='vg_ctl'></div><div id='vg_note'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_vehicle_CREW'><div style='display:flex;height:100%'>\n<div class='col vc first'>\n<div class='sec'><h2>STATIONS <span id='vc_n'></span></h2><div class='in' style='padding-bottom:1px' id='vc_crew'></div></div>\n<div class='sec fill'><h2>THE GUN <span id='vc_gh'></span></h2><div class='in'><div class='vname' id='vc_wname'></div><div class='g' id='vc_gun'></div></div></div>\n</div>\n<div class='col vc wide'><div class='sec fill secf'><h2>FROM ABOVE <span id='vc_ph'></span></h2><div class='cvbox' id='vc_planbox'><canvas id='vc_plan' width='10' height='10'></canvas></div></div></div>\n<div class='col vc'>\n<div class='anrow'><div class='an' id='vc_eng'></div><div class='an r' id='vc_way'></div></div>\n<div class='sec'><h2>FUEL <span id='vc_fp'></span></h2><div class='in' id='vc_fuel'></div></div>\n<div class='sec fill'><h2>WARNINGS <span id='vc_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='vc_warns'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_vehicle_STORES'><div class='vnone' id='vs_none'>NOTHING STOWED<small>No crate, locker, hold or barrel is aboard and nothing lies loose on the deck.</small></div><div id='vs_main' style='display:flex;height:100%'>\n<div class='col vc first'>\n<div class='sec'><h2>STOWED <span id='vs_pc'></span></h2><div class='in' style='padding-bottom:1px'><div id='vs_load'></div><div class='g' id='vs_figs'></div></div></div>\n<div class='sec fill secf'><h2>LOOSE ON DECK <span id='vs_ln'></span></h2><div class='in scr' id='vs_loose'></div></div>\n</div>\n<div class='col vc' style='flex:2.15 1 0'><div class='sec secf'><h2>STORES <span id='vs_n'></span></h2><div class='in scr' id='vs_list'></div></div></div>\n</div></div>");
mfdRegister({'vehicle/DRIVE':vDrive,'vehicle/HULL':vHull,'vehicle/GUN':vGun,'vehicle/CREW':vCrew,'vehicle/STORES':vStores});
