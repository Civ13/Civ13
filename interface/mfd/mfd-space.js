// ---- the orbital pod or the spacecraft's helm (docking_view.dm): DOCK, on the context display
// The page only reads: she is flown from the docking view, which OPEN calls. Names, lamps and warnings are the game's and players' words: always through esc(), never into a script.
function dkOpen(){var d=R.d||{};if(!d.can_open)return;go('open');flash('dk_open');}
function dkSign(n,p){n=Number(n)||0;return (n>0?'+':n<0?'-':'')+num(Math.abs(n),p);}
function dkCell(k,v,c){return '<div class="dkc"><span class="k">'+k+'</span><span class="v'+(c?' '+c:'')+'">'+v+'</span></div>';}
function dock(d){
var pod=d.kind=='pod',tank=Number(d.tank)||0,prop=Number(d.propellant)||0,f=tank>0?wkFrac(prop/tank):0,low=tank>0&&prop<tank*0.15,t=d.target,ls=d.lamps||[],ws=d.warn||[],i,h,st='',c;
if(pod)st=d.clamped?'<span class="tag ok">CLAMPED IN</span>':'<span class="tag dim">ALONGSIDE</span>';
else st=d.docked?'<span class="tag ok">DOCKED</span>':d.lanes?'<span class="tag dim">IN THE LANES</span>':'<span class="tag dim">FREE</span>';
put('dk_cn',pod?'ORBITAL POD':'SPACECRAFT');
h='<div id="dk_head"><span id="dk_name" title=\''+esc(d.name||'')+'\'>'+esc(d.name||'-')+'</span><span class="dks">'+st+'</span></div>';
h+='<div class="dkp"><span class="k">PROPELLANT</span><div class="bar tall"><i style="width:'+Math.round(f*1000)/10+'%'+(low?';background:#ffb53d':'')+'"></i></div><span class="wkt'+(low?' amb':'')+'">'+num(prop,1)+'<small>OF '+num(tank,0)+'</small></span></div>';
h+='<div class="dkr">'+dkCell(pod?'DRIFT':'PACE',num(d.speed,2)+'<small>M/S</small>');
if(pod){c=Number(d.frame);h+=dkCell('FRAME',isNaN(c)?'-':num(c,0)+'<small>%</small>',c<50?'bad':c<100?'amb':'');
h+=dkCell('HEADING',num(d.heading,0)+'<small>DEG</small>');
c=Number(d.square)||0;h+=dkCell('OFF SQUARE',dkSign(c,0)+'<small>DEG</small>',Math.abs(c)>=1?'amb':'ok');}
else h+=dkCell('HULL',d.docked?'DOCKED':'FREE',d.docked?'ok':'')+dkCell('THRUSTERS',Number(d.run)>0?'FIRING':'AT REST',Number(d.run)>0?'amb':'');
h+='</div>';
put('dk_cr',h);
put('dk_tn',t?((d.targets||[]).length>1?(d.targets.length-1)+' MORE NEAR':''):'');
if(t){c=Number(t.closing)||0;
h='<div id="dk_thead"><span id="dk_tname" title=\''+esc(t.name||'')+'\'>'+esc(t.name||'-')+'</span>'+(t.welcome===0?'<span class="dks"><span class="tag amb">SHUT TO YOU</span></span>':'')+'</div>';
h+='<div class="dkr">'+dkCell('RANGE',num(t.range,1)+'<small>M</small>')+dkCell('CLOSING',dkSign(c,2)+'<small>M/S</small>',pod&&Number(d.ram)>0&&c>Number(d.ram)?'bad':'')+dkCell('ACROSS',dkSign(t.dx,pod?2:0)+'<small>M</small>','sm')+dkCell('ALONG',dkSign(t.dy,pod?2:0)+'<small>M</small>','sm')+'</div>';
if(ls.length){h+='<div class="lamps" id="dk_lamps">';for(i=0;i<ls.length;i++)h+='<span class="lamp'+(ls[i][1]?' lit':'')+'" title=\''+(ls[i][1]?'':esc(ls[i][2]||''))+'\'>'+esc(ls[i][0])+'</span>';h+='</div>';}
}
var G=d.guide&&d.guide.lit?d.guide:null,lim,off;
if(t&&G){lim=Number(G.width)||1;off=Math.max(-1,Math.min(1,Number(G.cross)/lim));c=Number(G.closing)||0;
h+='<div class="dkn"><span class="k">CENTRE LINE</span><div class="nb"><i style="left:50%;width:1px;background:#4f8f9a"></i><i style="left:'+(49-off*46)+'%;width:2%;background:'+(G.off?C.red:C.amber)+'"></i></div><span class="wkt'+(G.off?' bad':'')+'">'+(Number(G.cross)?num(Math.abs(G.cross),0)+'<small>M '+(G.cross>0?'RIGHT':'LEFT')+'</small>':'<small>ON IT</small>')+'</span></div>';
h+='<div class="dkn"><span class="k">CLOSING</span><div class="nb"><i style="left:0;width:'+Math.max(0,Math.min(100,c/3*100))+'%;background:'+(G.fast?C.red:C.green)+'"></i><i style="left:'+Math.min(100,Number(G.limit)/3*100)+'%;width:2px;background:'+C.amber+'"></i></div><span class="wkt'+(G.fast?' bad':'')+'">'+num(c,1)+'<small>MOST '+num(G.limit,1)+'</small></span></div>';}
if(!t)h='<div id="dk_quiet">'+(d.lanes?'NOTHING NEAR TO DOCK WITH':pod?'NO DOCKING SITE IN REACH':'NO PORT IN REACH')+'</div>';
put('dk_tg',h);
h='';
if(d.dead)h+='<div class="dead"><b>THRUSTERS DEAD</b>'+esc(d.dead)+'</div>';
for(i=0;i<ws.length;i++)h+='<div>'+esc(ws[i])+'</div>';
if(d.auto)h+='<div class="ok" style="color:'+C.green+'">Autopilot: '+esc(d.auto)+'</div>';
else if(d.auto_why)h+='<div>Autopilot off: '+esc(d.auto_why)+'</div>';
put('dk_msgs',h);
put('dk_foot','<button id="dk_open"'+(d.can_open?'':' class="dis"')+' onclick="dkOpen()" title="Open the docking view: O"><small>O</small>DOCKING VIEW</button>'+(d.can_auto?'<button id="dk_auto" onclick="xtAuto()" title="Her docking autopilot: A"><small>A</small>'+XTA[d.can_auto]+'</button>':'')+'<div class="hint">'+(d.can_open?(d.kind=='pod'?'It is':'She is')+' flown from the docking view.':d.lanes?'Nothing to close with out here.':'The docking view is not to be had here.')+'</div>');
}
// ---- TRAFFIC: what flies and drifts round a spacecraft or a pod (space_traffic_page.dm). Names and calls are players' words: always through esc() or fillText.
var XTA={'in':'AUTODOCK','out':'UNDOCK, FLY OUT','stop':'TAKE CONTROL'};
function xtAuto(){if(R.kind!='spacecraft'||!R.d||!R.d.can_auto)return;go('auto');flash(R.page=='DOCK'?'dk_auto':'xk_auto');}
function xtAnswer(v){if(R.kind=='spacecraft'&&R.page=='TRAFFIC')go('answer',v);}
function xtXpdr(){if(R.kind=='spacecraft'&&R.page=='TRAFFIC')go('xpdr');}
// What she is, unless her name says it already.
function xtTy(c){return String(c.name).toLowerCase().indexOf(String(c.type).toLowerCase())<0;}
function xtSp(n){n=Number(n)||0;return (n>0?'+':n<0?'-':'')+fig(Math.abs(n));}
function spTraffic(d){
var i,h='',cs=d.contacts||[],al=Number(d.alert)||0,x=d.xpdr=='on',st=$('xt_stat'),c,col;
if(al){st.className='an '+(al>1?'red':'amber');st.innerHTML='<b>'+(al>1?'COLLISION':'CONVERGING')+'</b>'+esc(d.alert_words||'');}
else if(cs.length){st.className='an green';st.innerHTML='<b>'+cs.length+' NEAR</b>Nearest: '+esc(cs[0].name)+', '+num(cs[0].dist)+' m';}
else{st.className='an off';st.innerHTML='<b>CLEAR</b>No craft within '+num(d.range)+' m.';}
$('xt_xp').className='an fix r '+(x?'cyan':'amber');put('xt_xp','<b>'+(x?'XPDR ON':d.xpdr=='off'?'XPDR OFF':'NO XPDR')+'</b>'+(x?'SHOWS HER NAME':'A BARE BLIP'))
put('xt_rng',num(d.range)+' M &middot; '+(x?'TRANSPONDERS':'RADAR ALONE '+num(d.near)+' M'))
xtPlot(d,cs);
var room=Math.max(2,Math.floor(($('xt_list').clientHeight-8)/27)),more=cs.length-room,n=more>0?room-1:cs.length;
for(i=0;i<n;i++){c=cs[i];col=tfCol(c);h+='<div class="tg sm ro" style="border-color:'+(c.level?col:'#0e2a33')+'" title="'+esc((c.bare?'Unidentified craft':c.name+(xtTy(c)?', '+c.type:''))+(c.plan?', bound for '+c.plan:''))+'"><span class="tn" style="color:'+col+'">'+(c.bare?'UNIDENTIFIED':up(c.name)+(xtTy(c)?' &middot; '+up(c.type):''))+'</span><span class="tw">'+xtSp(c.closing)+'</span><span class="ta">'+num(c.dist)+'</span></div>';}
if(more>0)h+='<div class="tg sm more"><span class="tn">'+(more+1)+' more beyond</span></div>';
vList('xt_list',h||'<div class="dim" style="padding:4px 2px;line-height:16px">No craft in range.</div>')
h=d.call?'<div class="lk">TRAFFIC CONTROL CALLED</div><div id="xt_words" title="'+esc(d.call)+'">'+esc(d.call)+'</div>':'<div class="dim" style="font-size:11px;line-height:14px;padding-bottom:4px">'+(d.tower?'A traffic console has her on its picture. No call yet.':'No traffic console has her on its picture.')+'</div>';
if(d.answer)h+='<div class="lk" style="margin-top:4px">ANSWERED: <span style="color:'+C.green+'">'+up(d.answer)+'</span></div>';
if(d.auto)h+='<div class="lk" style="margin-top:4px">AUTOPILOT: <span style="color:'+C.green+'">'+up(d.auto)+'</span></div>';
put('xt_call',h);put('xt_who',d.port?'PORT '+up(d.port)+' IS HERS':'')
var on=x&&!!d.tower,cl=on&&!!d.call;
put('xt_ctl',key('xk_wilco','WILCO','','xtAnswer(\'wilco\')',cl)+key('xk_unable','UNABLE','','xtAnswer(\'unable\')',cl)+key('xk_again','SAY AGAIN','','xtAnswer(\'again\')',cl))
put('xt_sys',key('xk_dock','REQ DOCK','','xtAnswer(\'dock\')',on)+key('xk_dep','REQ LEAVE','','xtAnswer(\'depart\')',on)+key('xk_xp',x?'XPDR OFF':'XPDR ON','','xtXpdr()',d.xpdr!='none')+key('xk_auto',d.can_auto=='stop'?'TAKE OVER':d.can_auto=='out'?'FLY OUT':'AUTODOCK','A','xtAuto()',!!d.can_auto))
}
function xtPlot(d,cs){
var box=$('xt_plotbox'),cv=$('xt_plot'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),rg=Math.max(1,Number(d.range)||60),S=(Math.min(W,H)/2-20)/rg,st=rg>100?40:20,i,r,x,y,o,col,taken=[];
function X(n){return cx+(Number(n)||0)*S;}function Y(n){return cy-(Number(n)||0)*S;}
function lev(l){return l>1?C.red:l?C.amber:'';}
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var tw=g.measureText(text).width+6,lx=x,k,m,hit;
if(lx+tw>W-2)lx=x-tw-22;if(lx<2)lx=2;if(y<12)y=12;if(y>H-4)y=H-4;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+tw>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,tw]);g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,tw,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
g.fillStyle='#050d12';g.fillRect(cx-rg*S,cy-rg*S,rg*S*2,rg*S*2);
g.save();g.beginPath();g.rect(cx-rg*S,cy-rg*S,rg*S*2,rg*S*2);g.clip();
// the lanes: the chart's fields and storms under everything else
for(i=0;i<(d.hazards||[]).length;i++){o=d.hazards[i];r=o[2]*S;g.globalAlpha=0.16;g.fillStyle=lev(o[4])||C.dim;g.fillRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);g.globalAlpha=0.8;g.strokeStyle=lev(o[4])||C.dim;g.lineWidth=1;g.strokeRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);g.globalAlpha=1;}
g.strokeStyle=C.grid;g.lineWidth=1;
for(r=st;r<rg;r+=st)g.strokeRect(Math.round(cx-r*S)+0.5,Math.round(cy-r*S)+0.5,Math.round(r*S*2),Math.round(r*S*2));
g.beginPath();g.moveTo(cx+0.5,cy-rg*S);g.lineTo(cx+0.5,cy+rg*S);g.moveTo(cx-rg*S,cy+0.5);g.lineTo(cx+rg*S,cy+0.5);g.stroke();
// the station: its modules and its lit corridors
for(i=0;i<(d.modules||[]).length;i++){o=d.modules[i];r=o[2]*S;g.fillStyle='#12303a';g.strokeStyle=C.mid;g.fillRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);g.strokeRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);}
if(g.setLineDash)g.setLineDash([5,4]);g.strokeStyle='#5fb4e6';g.lineWidth=1.5;
for(i=0;i<(d.corridors||[]).length;i++){o=d.corridors[i];g.beginPath();g.moveTo(X(o[0]),Y(o[1]));g.lineTo(X(o[2]),Y(o[3]));g.stroke();}
if(g.setLineDash)g.setLineDash([]);
// rocks as rings, satellites as bars
for(i=0;i<(d.rocks||[]).length;i++){o=d.rocks[i];x=X(o[0]);y=Y(o[1]);col=lev(o[4])||'#8a7f72';g.strokeStyle=col;g.fillStyle=col;g.lineWidth=1.5;g.beginPath();
if(o[3]=='sat'){g.moveTo(x-6,y);g.lineTo(x+6,y);g.stroke();g.fillRect(x-2,y-2,4,4);}else{g.arc(x,y,Math.max(3,o[2]*S),0,Math.PI*2);g.stroke();}if(o[4])label(o[3]=='sat'?'SATELLITE':'ROCK',x+9,y+4,col,true);}
g.restore();
g.strokeStyle=C.mid;g.lineWidth=1.5;g.strokeRect(Math.round(cx-rg*S)+0.5,Math.round(cy-rg*S)+0.5,Math.round(rg*S*2),Math.round(rg*S*2));
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='center';g.fillText('N',cx,cy-rg*S-6);g.fillText('S',cx,cy+rg*S+13);
g.textAlign='left';for(r=st;r<=rg;r+=st)g.fillText(String(r),cx+r*S-(r==rg?22:20),cy+11);
for(i=0;i<(d.hazards||[]).length;i++){o=d.hazards[i];label(String(o[3]).toUpperCase(),Math.max(cx-rg*S,Math.min(cx+rg*S-60,X(o[0])-20)),Math.max(cy-rg*S+14,Math.min(cy+rg*S-4,Y(o[1]))),lev(o[4])||C.dim);}
for(i=0;i<(d.corridors||[]).length;i++){o=d.corridors[i];if(Math.abs(o[2])<rg&&Math.abs(o[3])<rg)label('PORT '+o[4],X(o[2])+4,Y(o[3])-4,'#5fb4e6');}
// the others: a diamond that answers, a ring that does not, each with where it goes in five seconds
for(i=0;i<cs.length;i++){var c=cs[i];x=X(Math.max(-rg,Math.min(rg,c.dx)));y=Y(Math.max(-rg,Math.min(rg,c.dy)));col=tfCol(c);
if(Number(c.vx)||Number(c.vy)){g.strokeStyle=col;g.lineWidth=1.5;g.beginPath();g.moveTo(x,y);g.lineTo(x+c.vx*5*S,y-c.vy*5*S);g.stroke();}
if(c.bare){g.strokeStyle=col;g.lineWidth=2;g.fillStyle=C.bg;g.beginPath();g.arc(x,y,5,0,Math.PI*2);g.fill();g.stroke();if(c.level)label('UNIDENTIFIED',x+10,y+4,col,true);}
else{g.fillStyle=c.level?col:C.bg;g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.moveTo(x,y-7);g.lineTo(x+7,y);g.lineTo(x,y+7);g.lineTo(x-7,y);g.closePath();g.fill();g.stroke();
label(String(c.name||'').toUpperCase(),x+11,y+4,col,c.level>0);}}
// her, and where she goes in five seconds
if(Number(d.vx)||Number(d.vy)){g.strokeStyle=C.hot;g.lineWidth=2;g.beginPath();g.moveTo(cx,cy);g.lineTo(X(d.vx*5),Y(d.vy*5));g.stroke();}
g.fillStyle=C.hot;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();
}
function dockSay(d){
var t=d.target,ls=d.lamps||[],dark=[],i;
for(i=0;i<ls.length;i++)if(!ls[i][1])dark.push(ls[i][0]);
return (d.kind=='pod'?'The pod':'The spacecraft')+': propellant, speed'+(t?', the range and closing speed to '+t.name:'')+'.'+(d.lanes?' Nothing near to dock with.':'')+(dark.length?' Dark lamps: '+dark.join(', ')+'.':t&&ls.length?' Every lamp is lit.':'')+(d.dead?' '+d.dead:'')+(d.can_open?' O opens the docking view, where she is flown.':'')+(d.can_auto?' A: '+(d.can_auto=='in'?'the autopilot flies her in and docks.':d.can_auto=='out'?'the autopilot undocks and flies her out.':'take her back from the autopilot.'):'');
}
mfdMountHtml("<div class='pg' id='p_spacecraft_DOCK'><div class='col'>\n<div class='sec'><h2>CRAFT <span id='dk_cn'></span></h2><div id='dk_cr'></div></div>\n<div class='sec'><h2 id='dk_th'>DOCK AT <span id='dk_tn'></span></h2><div id='dk_tg'></div></div>\n<div id='dk_msgs'></div>\n<div id='dk_foot'></div>\n</div></div>\n<div class='pg' id='p_spacecraft_TRAFFIC'><div style='display:flex;height:100%'>\n<div class='col' id='xt_left'>\n<div class='anrow'><div class='an' id='xt_stat'></div><div class='an fix r' id='xt_xp'></div></div>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>TRAFFIC <span id='xt_rng'></span></h2><div class='cvbox' id='xt_plotbox'><canvas id='xt_plot' width='10' height='10'></canvas></div></div>\n</div>\n<div class='col' id='xt_right'>\n<div class='sec secf' style='flex:1 1 0;min-height:0;margin-bottom:6px'><h2>CRAFT NEAR <span>m, closing m/s</span></h2><div class='in' id='xt_list' style='flex:1 1 0;min-height:0'></div></div>\n<div class='sec' style='margin-bottom:0'><h2>TRAFFIC CONTROL <span id='xt_who'></span></h2><div class='in' style='padding-bottom:1px'><div id='xt_call'></div><div class='pad three' id='xt_ctl'></div><div class='pad' id='xt_sys'></div></div></div>\n</div></div></div>");
mfdRegister({'spacecraft/DOCK':dock,'spacecraft/TRAFFIC':spTraffic});
