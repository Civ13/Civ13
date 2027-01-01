// ---- a ship or boat (kind hull): what the four pages share
var TEL=['All stop','Slow ahead','Half ahead','Full ahead'],TELW=['ALL STOP','SLOW AHEAD','HALF AHEAD','FULL AHEAD'];
var BRG={north:0,northeast:45,east:90,southeast:135,south:180,southwest:225,west:270,northwest:315};
var BRGS={north:'N',northeast:'NE',east:'E',southeast:'SE',south:'S',southwest:'SW',west:'W',northwest:'NW'};
var CARD=['north','east','south','west'];
function up(t){return esc(String(t===null||t===undefined?'':t).toUpperCase());}
function cap(t){t=String(t===null||t===undefined?'':t).replace(/^\s+/,'');return t.charAt(0).toUpperCase()+t.slice(1);}
function known(v){return v!==null&&v!==undefined;}
function hasCtl(name){var cs=(R.d&&R.d.controls)||[],i;for(i=0;i<cs.length;i++)if(cs[i]==name)return i;return -1;}
function ord(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&(R.page=='HELM'||R.page=='CHART')&&i>=0&&i<cs.length){var c=cs[i];if(R.page=='CHART'&&c.indexOf('Come in by ')==0){var nm=c.slice(11),ch=(R.d&&R.d.channels)||[],j;for(j=0;j<ch.length;j++)if(ch[j]&&ch[j].name==nm&&ch[j].key){go('channel',ch[j].key);return;}}go('control',c);}}
function tel(n){var i=hasCtl(TEL[n]);if(i>=0)ord(i);}
// the rudder orders of a ship's wheel, port to starboard
var RUD=['Hard to port','Port rudder','Rudder amidships','Starboard rudder','Hard to starboard'];
function comeRound(h,by){var i,at=-1;for(i=0;i<4;i++)if(CARD[i]==h)at=i;return at<0?'':'Head '+CARD[(at+by+4)%4];}
// the order a key gives at the helm now: its menu words, '' when there is none to give, null when the key is not the helm's
function helmOrder(k){
var d=R.d||{},t=Number(d.telegraph)||0,ds=!!d.dead_slow,hasDs=hasCtl('Dead slow ahead')>=0,cs=d.controls||[],i;
if(k==87||k==38){if(hasDs&&!d.astern){if(t<=0)return 'Dead slow ahead';if(ds)return 'Slow ahead';}return t<3?TEL[t+1]:'';}
if(k==83||k==40){if(hasDs&&!d.astern){if(ds)return 'All stop';if(t==1)return 'Dead slow ahead';}return t>0?TEL[t-1]:'';}
if(d.wheel&&(k==81||k==37))return hasCtl(RUD[2])<0?'Turn left':RUD[(Number(d.rudder_set)||0)+1]||'';
if(d.wheel&&(k==69||k==39))return hasCtl(RUD[2])<0?'Turn right':RUD[(Number(d.rudder_set)||0)+3]||'';
if(k==81||k==37)return comeRound(d.turning||d.heading,-1);
if(k==69||k==39)return comeRound(d.turning||d.heading,1);
if(k==65){for(i=0;i<cs.length;i++)if(/^(Drop|Weigh) anchor$/.test(cs[i]))return cs[i];return '';}
return null;
}
function helmKeyOf(text){var ks=[[87,'W'],[83,'S'],[81,'Q'],[69,'E'],[65,'A']],i;for(i=0;i<ks.length;i++)if(helmOrder(ks[i][0])==text)return ks[i][1];return '';}
function aheadH(a,none){
if(!a)return '<div class="line dim"><span>'+none+'</span></div>';
var n=Number(a.tiles)||0;
return '<div class="ah"><div class="ahn'+(n<=3?' bad':'')+'">'+num(n)+'</div><div class="aht"><div class="k">'+(n==1?'TILE':'TILES')+' AHEAD</div><div class="ahw" title="'+esc(a.what)+'">'+up(a.what)+'</div></div></div>';
}
// what will not fit a list is counted in its last line
function trimTo(box,word){
var cut=0,e;
while(box.scrollHeight>box.clientHeight+1&&box.children.length>1){box.removeChild(box.lastChild);cut++;}
if(cut){e=document.createElement('div');e.className='line dim';e.innerHTML='<span>'+(cut+1)+' more '+word+'</span>';box.removeChild(box.lastChild);box.appendChild(e);
while(box.scrollHeight>box.clientHeight+1&&box.children.length>1){box.removeChild(box.children[box.children.length-2]);cut++;e.innerHTML='<span>'+(cut+1)+' more '+word+'</span>';}}
}

// ---- HELM
function rose(d){
var cv=$('rose'),g=cv.getContext('2d'),W=cv.width,H=cv.height,cx=W/2,cy=H/2-2,r=76,i,p,q;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
function head(deg,rad,size,inward){var a=deg*Math.PI/180,s=inward?-1:1,x=cx+Math.sin(a)*rad,y=cy-Math.cos(a)*rad,ux=Math.sin(a)*s,uy=-Math.cos(a)*s;
g.beginPath();g.moveTo(x+ux*size,y+uy*size);g.lineTo(x-uy*size*0.6,y+ux*size*0.6);g.lineTo(x+uy*size*0.6,y-ux*size*0.6);g.closePath();g.fill();}
g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,H);g.lineCap='butt';g.lineJoin='miter';if(g.setLineDash)g.setLineDash([]);
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r*0.55,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0,half=i%45==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?10:half?7:4)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ls=d.relative?['BOW','STBD','AFT','PORT']:['N','E','S','W'];for(i=0;i<4;i++){p=pt(i*90,i%2&&d.relative?r+24:r+16);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
var hd=known(d.course)?Number(d.course):BRG[d.heading],tn=d.turning?BRG[d.turning]:undefined,wf=d.wind_from?BRG[d.wind_from]:undefined,blows=wf!==undefined&&Number(d.wind)>0;
// how fast this wind drives her on each heading
var rg=d.ring||[],rs=rg.length?Math.PI*2/rg.length:0;
for(i=0;i<rg.length;i++){var sh=Number(rg[i])||0,wd=sh<0.15?2:sh<0.75?3:6;g.strokeStyle=sh<0.15?C.red:sh<0.75?C.mid:C.green;g.lineWidth=wd;g.beginPath();g.arc(cx,cy,r+2+wd/2,(i-0.5)*rs-Math.PI/2,(i+0.5)*rs-Math.PI/2);g.stroke();}
// the bearing of the line she follows
if(d.line&&known(d.line.steer)){g.fillStyle=C.green;head(Number(d.line.steer),r-3,8,true);}
// the heading she is coming round to
if(tn!==undefined&&hd!==undefined&&tn!=hd){var way=((tn-hd+540)%360)-180,a0=(hd-90)*Math.PI/180,a1=(tn-90)*Math.PI/180;
g.strokeStyle=C.amber;g.lineWidth=2;if(g.setLineDash)g.setLineDash([4,4]);g.beginPath();g.arc(cx,cy,r*0.55,a0,a1,way<0);g.stroke();seg(pt(tn,r*0.55),pt(tn,r-12));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.amber;head(tn,r-3,9,true);}
// her heading
if(hd!==undefined){g.strokeStyle=C.hot;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,4]);seg(pt(hd,34),pt(hd,r-12));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.hot;head(hd,r-11,7,false);}
// the wind, blowing in from where it comes
if(blows){g.strokeStyle=C.fg;g.lineWidth=3;p=pt(wf,r+2);q=pt(wf,r*0.55+11);
var off=(hd!==undefined&&(wf==hd||wf==tn))?7:0,ox=Math.cos(wf*Math.PI/180)*off,oy=Math.sin(wf*Math.PI/180)*off;
g.save();g.translate(ox,oy);seg(p,q);g.fillStyle=C.fg;head(wf,r*0.55+12,9,true);
g.restore();}
// the ship
g.save();g.translate(cx,cy);g.rotate((hd||0)*Math.PI/180);g.fillStyle=hd===undefined?C.dim:C.hot;
g.beginPath();g.moveTo(0,-30);g.quadraticCurveTo(10,-18,10,-4);g.lineTo(9,24);g.quadraticCurveTo(0,29,-9,24);g.lineTo(-10,-4);g.quadraticCurveTo(-10,-18,0,-30);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(-5,10,10,3);g.beginPath();g.arc(0,-6,2.5,0,Math.PI*2);g.fill();g.restore();
// the legends
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=blows?C.fg:C.dim;g.fillText(blows?'WIND':'NO WIND',2,H-3);
if(rg.length&&tn===undefined){g.textAlign='right';g.fillStyle=C.green;g.fillText('BEST HEADINGS',W-2,H-3);}
if(tn!==undefined&&tn!=hd){g.textAlign='right';g.fillStyle=C.amber;g.fillText('COMING TO '+String(d.turning).toUpperCase(),W-2,H-3);}
}
// three figures of a bearing
function deg3(v){v=((Math.round(Number(v)||0)%360)+360)%360;return (v<100?'0':'')+(v<10?'0':'')+v;}
function sideW(v){return v<0?'PORT':'STBD';}
// her course, pace, rudder and the swing of her bow
function gauges(d){
if(!known(d.pace))return '<div class="dim">She sails by quarter turns.</div>';
var pc=Number(d.pace)||0,best=Number(d.pace_best)||0,ru=Math.max(-2,Math.min(2,Number(d.rudder_at)||0)),sw=Number(d.swing)||0,h,i,sh=best>0?pc/best:0;
h='<div><div class="k">COURSE</div><div class="gbig">'+(d.relative?'<small>BY THE BOW</small>':deg3(d.course)+'&deg;')+(d.astern?' <small class="amb">ASTERN</small>':'')+'</div></div>';
h+='<div title="Tiles a minute, against the best she could make on this heading"><div class="k">PACE, TILES/MIN</div><div class="gbig">'+num(pc,1)+' <small>OF '+num(best,1)+'</small></div><div class="bar thin"><i style="width:'+pct(sh)+'%;background:'+(d.luffing?C.red:C.fg)+'"></i></div></div>';
h+='<div><div class="k">RUDDER</div><div class="rud">';for(i=-2;i<=2;i++)h+='<u'+(i?'':' class="m"')+' style="left:'+(50+i*25)+'%"></u>';
h+='<b'+(ru?'':' class="mid"')+' style="left:'+(50+ru*25)+'%"></b></div><div class="gr" style="margin-top:3px"><span class="k">PORT</span><span class="k">STBD</span></div></div>';
h+='<div><div class="k">BOW SWING /SECOND</div><div class="gbig">'+(Math.abs(sw)<0.05?'<small>STEADY</small>':num(Math.abs(sw),1)+'&deg; <small>TO '+sideW(sw)+'</small>')+'</div></div>';
return h;
}
function helm(d){
var i,h='',t=Number(d.telegraph)||0,best=Number(d.best)||0,cs=d.controls||[];
// the telegraph, full ahead at the top
for(i=3;i>=0;i--){var can=hasCtl(TEL[i])>=0,lit=i==t&&!(i>0&&(d.dead_slow||d.astern)),no=i>best,key=helmKeyOf(TEL[i]);
h+='<div id="ht'+i+'" class="tl'+(i==0?' zero last':'')+(lit?' lit':no?' no':can?'':' off')+'"'+(can&&!lit?' onclick="tel('+i+')" title="'+esc(TEL[i])+'"':'')+'><span>'+TELW[i]+'</span><small>'+(lit?'ORDERED':no?'NOT TO BE HAD':key)+'</small></div>';
if(i==1&&(hasCtl('Dead slow ahead')>=0||d.dead_slow)){var dsi=hasCtl('Dead slow ahead'),dlit=!!d.dead_slow&&!d.astern&&t>0,dno=best<=0,dkey=helmKeyOf('Dead slow ahead');
h+='<div id="ht_ds" class="tl'+(dlit?' lit':dno?' no':dsi>=0?'':' off')+'"'+(dsi>=0&&!dlit?' onclick="ord('+dsi+')" title="Dead slow ahead"':'')+'><span>DEAD SLOW AHEAD</span><small>'+(dlit?'ORDERED':dno?'NOT TO BE HAD':dkey)+'</small></div>';}}
// under sail alone she has no telegraph
if(d.telegraph===null)h='<div class="txt dim">Under sail she has no telegraph: the sails and the wind drive her.</div>';
put('h_tel',h)
put('h_best',d.telegraph===null?'':best>0?'UP TO '+TELW[Math.min(3,best)]:'NO WAY TO BE HAD')
put('h_lamps',lampH('ANCHOR DOWN',d.anchored?'amber':'')+(d.wheel?lampH('ASTERN',d.astern?'amber':'')+lampH('ON A LINE',d.line?'green':''):lampH('RUNNING DARK',d.dark?'amber':'')+lampH('GRAPPLED',d.grappled?'red':'')+lampH('LOOKOUT',d.lookout?'green':'')+lampH('AT A BERTH',d.berth?'green':'')))
// her drives
var ds=d.drives||[],box=$('h_drives'),room=box.clientHeight-12,used=26,shown=0,ready=0;
for(i=0;i<ds.length;i++)if(ds[i].ready)ready++;
put('h_dn',ds.length?ready+' OF '+ds.length+' READY':'')
h=known(d.mass)?'<div class="g">'+cell('THRUST',num(d.thrust),Number(d.thrust)>0?'':'dim','odd')+cell('MASS',num(d.mass),'','even')+'</div>':'';
for(i=0;i<ds.length;i++){var D=ds[i],eng=known(D.fuel),need=eng?52:40;
if(used+need>room-(i<ds.length-1?22:0))break;used+=need;shown++;
h+='<div class="dv"><div class="gr"><span class="dn" title="'+esc(D.name)+'">'+up(D.name)+'</span><span class="'+(D.ready?'ok':'bad')+'">'+(D.ready?'READY':'NOT READY')+'</span></div>';
h+='<div class="gr"><span class="k">'+up(D.kind)+(eng?' &middot; FUEL <span class="'+(D.fuel<0.15?'bad':'')+'">'+pct(D.fuel)+' %</span>':'')+'</span><span class="k">'+(known(D.push)?'PUSH <span class="v'+(D.ready?'':' dim')+'">'+num(D.push)+'</span>':'')+'</span></div>';
if(eng)h+='<div class="bar thin"><i style="width:'+pct(D.fuel)+'%;background:'+(D.fuel<0.15?C.red:C.fg)+'"></i><b style="left:15%"></b></div>';
h+='</div>';}
if(shown<ds.length)h+='<div class="dv dim">'+(ds.length-shown)+' more not shown</div>';
if(!ds.length)h+='<div class="dv dim">No sail, oar or engine is rigged.</div>';
vList(box.id,h);
// the rose, the wind and her point of sail
rose(d);
put('h_gauges',gauges(d))
put('h_hd',d.relative?'NO COMPASS ABOARD':up(d.heading)+(d.turning&&d.turning!=d.heading?' &rarr; '+up(d.turning):''))
var blows=d.wind_from&&Number(d.wind)>0;
h=cell('WIND',d.wind_word?up(d.wind_word):'<small>- -</small>','','wide');
h+=cell('FROM',blows?up(d.wind_side||d.wind_from)+' <small>FORCE '+num(d.wind)+'</small>':'<small>- -</small>','','wide');
if(blows&&known(d.wind_off)&&!d.relative){var wo=Math.round(Number(d.wind_off)||0),wa=Math.abs(wo);h+=cell('OFF HER BOW',wa<3?'DEAD AHEAD':wa>177?'DEAD ASTERN':wa+'&deg; <small>TO '+sideW(wo)+'</small>','','wide');}
h+=cell('SAILS',d.sail_point?up(d.sail_point):'<small>NONE RIGGED</small>',d.luffing||/^luffing/.test(String(d.sail_point))?'bad':'','wide');
put('h_wind',h)
// the line she follows
var ln=d.line;$('h_linesec').style.display=ln?'':'none';
if(ln){var lo=Number(ln.off)||0;put('h_ln',ln.channel?'INTO '+up(ln.channel):num(ln.legs)+(Number(ln.legs)==1?' LEG LEFT':' LEGS LEFT'));
put('h_line',cell('OFF THE LINE',Math.abs(lo)<0.5?'<span class="ok">ON IT</span>':num(Math.abs(lo),1)+' <small>TILES TO '+sideW(lo)+'</small>',Math.abs(lo)>=3?'amb':'','wide')+cell(Number(ln.legs)==1?'THE END IN':'NEXT TURN IN',num(ln.left)+' <small>TILES</small>','','wide'));}
// what lies on her course
$('h_ahead').parentNode.style.display=d.wheel?'none':'';
put('h_lk',d.lookout?'LOOKOUT POSTED':'NO LOOKOUT')
put('h_ahead',aheadH(d.ahead,'Nothing called on her course.'))
// what the helm has to say
var ws=[];
if(d.away)ws.push([d.away,C.red]);
if(d.refusal)ws.push(['Refused: '+d.refusal,C.amber]);
if(d.grappled)ws.push(['She is grappled.',C.amber]);
if(best<=0&&!d.away)ws.push(['Nothing is ready to drive her.',C.amber]);
if(d.berth)ws.push(['At a berth: '+d.berth,C.green]);
h='';for(i=0;i<ws.length&&i<4;i++)h+='<div class="w wr" style="color:'+ws[i][1]+';border-left-color:'+ws[i][1]+'" title="'+esc(ws[i][0])+'">'+esc(ws[i][0])+'</div>';
put('h_wn',ws.length?String(ws.length):'')
vList('h_warns',h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>')
// a key for every order of the tiller
h='';var any=false,hdg=d.turning||d.heading;
for(i=0;i<cs.length;i++){var k2=helmKeyOf(cs[i]),isTel=(cs[i]==TEL[t]&&d.telegraph!==null&&!(t>0&&(d.dead_slow||d.astern)))||(cs[i]=='Dead slow ahead'&&d.dead_slow&&!d.astern&&t>0)||(d.astern&&((cs[i]=='Half astern'&&t>=2)||(cs[i]=='Slow astern'&&t==1))),on=isTel||cs[i]=='Head '+hdg||(d.wheel&&cs[i]==RUD[(Number(d.rudder_set)||0)+2]),anc=/anchor/.test(cs[i]);if(k2)any=true;if(d.wheel&&/udder|^Hard to/.test(cs[i]))k2='';
h+='<button id="hb'+i+'" class="'+(on?'on':anc?'stop':'')+'"'+(cs[i].length>20?' style="width:calc(100% - 4px)"':'')+' onclick="ord('+i+')" title="'+esc(cs[i])+'">'+(k2?'<u>'+k2+'</u>':'')+esc(cs[i])+'</button>';}
put('h_os',cs.length?(d.wheel?'AT THE WHEEL':'AT THE TILLER'):'')
put('hctl',h||'<div class="watch">No order can be given from here just now.</div>')
put('hkhelp',any?'Keys work while this window has the focus. '+(d.telegraph===null?'':'W S or up down: the telegraph, a step at a time. ')+'Q E or left right: '+(d.wheel?'the rudder':'bring her round')+' to port or starboard. A: the anchor.':'')
}

// ---- HULL
function bayShort(nm){nm=String(nm||'');if(/^forward/.test(nm))return 'FORWARD';if(/^after/.test(nm))return 'AFTER';var m=/^compartment (\d+)/.exec(nm);return m?'NO. '+m[1]:nm.toUpperCase();}
function bayDraw(d){
var box=$('u_baybox'),cv=$('bays'),W=box.clientWidth,H=box.clientHeight,i;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='round';g.lineCap='butt';g.textBaseline='alphabetic';if(g.setLineDash)g.setLineDash([]);
var bs=d.bays||[],one=!bs.length,read=known(d.capacity);
if(one)bs=[{name:'',water:d.water,fill:d.fill,flooded:false}];
var n=bs.length,L=36,Rr=W-40,top=34,bot=H-48,stem=64,x0=L+stem*0.62,x1=Rr-12,bw=(x1-x0)/n,dh=bot-top;
function fit(text,max){text=String(text);while(text.length>3&&g.measureText(text).width>max)text=text.slice(0,-3)+'..';return text;}
function shape(){g.beginPath();g.moveTo(L,top);g.quadraticCurveTo(L+stem*0.3,bot,L+stem,bot);g.lineTo(Rr-26,bot);g.quadraticCurveTo(Rr-2,bot,Rr,top+dh*0.35);g.lineTo(Rr,top);g.closePath();}
// the sea she sits in
var sea=Math.round(top+dh*0.4)+0.5;g.strokeStyle=C.ring;g.lineWidth=1;if(g.setLineDash)g.setLineDash([7,5]);g.beginPath();g.moveTo(0,sea);g.lineTo(W,sea);g.stroke();if(g.setLineDash)g.setLineDash([]);
shape();g.fillStyle='#050d12';g.fill();
// the water standing in each
g.save();shape();g.clip();
for(i=0;i<n;i++){var xa=i==0?L:x0+i*bw,xb=i==n-1?Rr:x0+(i+1)*bw,f=Math.max(0,Math.min(1,Number(bs[i].fill)||0)),wy=bot-dh*f;
if(f>0){g.fillStyle=bs[i].flooded?'#7a2c24':'#1d5a66';g.fillRect(xa,wy,xb-xa,bot-wy);g.fillStyle=bs[i].flooded?C.red:C.fg;g.fillRect(xa,wy,xb-xa,2);}}
g.strokeStyle=C.fg;g.lineWidth=2;for(i=1;i<n;i++){g.beginPath();g.moveTo(Math.round(x0+i*bw),top);g.lineTo(Math.round(x0+i*bw),bot);g.stroke();}
g.restore();
shape();g.strokeStyle=C.fg;g.lineWidth=2;g.stroke();
g.strokeStyle=C.hot;g.lineWidth=3;g.beginPath();g.moveTo(L-4,top);g.lineTo(Rr+3,top);g.stroke();
// what each holds
g.textAlign='center';
for(i=0;i<n;i++){var ca=i==0?L+stem*0.5:x0+i*bw,cb=i==n-1?Rr-8:x0+(i+1)*bw,mx=(ca+cb)/2,room=cb-ca-8,B=bs[i],col=B.flooded?C.red:C.dim;
if(read){g.font='bold '+(room<54?13:18)+'px '+FONT;g.fillStyle=C.hot;g.fillText(pct(B.fill)+'%',mx,top+dh*0.5+6);}
g.font='11px '+FONT;g.fillStyle=B.flooded?C.red:C.fg;
g.fillText(fit(one?(read?'ONE OPEN HULL':'NO BILGE TO READ'):bayShort(B.name),room),mx,bot+17);
g.font=(B.flooded?'bold ':'')+'10px '+FONT;g.fillStyle=col;
if(read)g.fillText(fit(B.flooded?'FLOODED':num(B.water,Number(B.water)%1?1:0)+(room<76?'':' in her'),room),mx,bot+31);}
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='left';g.fillText('BOW',L-4,top-12);g.textAlign='right';g.fillText('STERN',Rr+3,top-12);
g.textAlign='right';g.fillStyle=C.ring;g.fillText('SEA',W-4,sea-4);
}
function hullPage(d){
var read=known(d.capacity),water=Number(d.water)||0,capy=Number(d.capacity)||0,aw=Number(d.awash_at)||0,h='',i,holes=Number(d.holes)||0;
var over=read&&aw>0&&water>=aw,bs=d.bays||[],wet=0;
for(i=0;i<bs.length;i++)if(bs[i].flooded)wet++;
// the worst of her state
var a=$('u_alert'),ac='green',al='AFLOAT',ar=String(d['class']||'');
if(d.sinking){ac='red';al='SINKING';ar='going down';}
else if(d.dived){ac='lit';al='DIVED';ar='under the surface';}
else if(d.disabled){ac='red';al='DISABLED';ar='out of action';}
else if(d.grounded){ac='amber';al='AGROUND';ar='on the bottom';}
else if(over){ac='red';al='AWASH';ar='bail or pump her';}
else if(wet){ac='red';al='FLOODING';ar=wet+' flooded';}
else if(holes>0){ac='amber';al='HOLED';ar=holes+(holes==1?' hole open':' holes open');}
a.className='band '+ac;a.innerHTML='<b>'+al+'</b><span>'+esc(ar)+'</span>';
// the bilge against what she holds
put('u_depth',read?up(d.depth):'')
if(!read)h='<div class="txt dim" style="padding:2px">A craft this small keeps no bilge to read.</div>';
else{var share=capy>0?Math.max(0,Math.min(1,water/capy)):0,mark=capy>0?Math.max(0,Math.min(1,aw/capy)):0,left=aw-water;
h='<div id="u_tank"><i style="height:'+(share*100)+'%;background:'+(over?C.red:C.fg)+'"></i>'+(mark>0&&mark<1?'<b style="bottom:'+(mark*100)+'%"></b><u style="bottom:'+(mark*100)+'%'+(share>mark+0.1?';color:#04090c':'')+'">AWASH</u>':'')+'</div>';
h+='<div id="u_figs">'+cell('WATER',num(water,water%1?1:0)+' <small>/ '+num(capy)+'</small>',over?'bad':'','wide')+cell('FULL',pct(d.fill)+' <small>%</small>',over?'bad':'','wide')+cell('AWASH AT',num(aw),'','wide')+cell(left>0?'ROOM LEFT':'OVER BY',num(Math.abs(left),Math.abs(left)%1?1:0),left>0?(left<aw*0.25?'amb':'ok'):'bad','wide')+'</div>';}
put('u_bilge',h)
// her planking
var seam=String(d.seams||''),sc=seam=='open'?'bad':seam=='working loose'?'amb':(seam=='tight'||seam=='sound')?'ok':'',seep=Number(d.seep)||0,foul=d.fouling;
h=cell('HOLES',read?num(holes):'<small>- -</small>',holes>0?'bad':'','odd')+cell('PATCHES',read?num(d.patches):'<small>- -</small>','','even');
h+=cell('SEAMS',seam?up(seam):'<small>- -</small>',sc,'wide');
h+=cell('SEEP',read?(seep>0?num(seep,1)+' <small>a minute</small>':'<small>NONE</small>'):'<small>- -</small>','','wide');
h+=cell('FOULING',foul?up(foul):'<small>'+(read?'CLEAN':'- -')+'</small>',foul=='foul'?'bad':foul?'amb':'','wide');
h+=cell('PUMPS',read?(Number(d.pumps)>0?num(d.pumps):'<small>NONE</small>'):'<small>- -</small>','','wide');
put('u_dmg',h)
put('u_anchor',d.anchor?esc(cap(d.anchor)):'<span class="dim">Nothing is read of her anchor.</span>')
// her compartments, bow to stern
put('u_bn',bs.length?bs.length+' &middot; BOW TO THE LEFT':'NOT DIVIDED')
bayDraw(d);
// her build
h=cell('CLASS',up(d['class']||'-'),'','wide')+cell('HULL',num(d.tiles)+' <small>tiles</small>','','wide')+cell('UPPER DECK',Number(d.upper)>0?num(d.upper)+' <small>tiles</small>':'<small>NONE</small>','','wide')+cell('HOLD',Number(d.hold)>0?num(d.hold)+' <small>tiles</small>':'<small>NONE</small>','','wide');
put('u_fig',h)
var arm=cap(d.armour);put('u_arm',arm?esc(arm):'She carries no belt armour.')
// the notes of her ledger
var ns=d.notes||[],nb=$('u_notes');h='';
for(i=0;i<ns.length;i++)h+='<div class="note">'+esc(cap(ns[i]))+'</div>';
put('u_nn',ns.length?String(ns.length):'')
nb.innerHTML=h||'<div class="line dim"><span>Nothing more is written of her.</span></div>';
trimTo(nb,'in her ledger');
}

// ---- WATCH
function watch(d){
var cr=d.crew||[],i,c,h='',box=$('w_crew'),per=Math.max(3,Math.floor((box.clientHeight-6)/34)),cols=cr.length>per?2:1,room=per*cols,more=cr.length-room,unfit=0,st={},order=[];
for(i=0;i<cr.length;i++){if(!cr[i].fit)unfit++;var s=String(cr[i].station||'');if(!st.hasOwnProperty(s)){st[s]=0;order.push(s);}st[s]++;}
put('w_n',cr.length?cr.length+(unfit?' &middot; '+unfit+' UNFIT':' &middot; ALL FIT'):'')
var show=more>0?room-1:cr.length;
for(c=0;c<cols;c++){h+='<div class="wcol'+(c==cols-1?' last':'')+'">';
for(i=c*per;i<Math.min(show,(c+1)*per);i++){var m=cr[i],post=/helm|lookout/.test(String(m.station));
h+='<div class="cw'+(m.fit?'':' unfit')+(post&&m.fit?' key':'')+'" title="'+esc(m.name)+', '+esc(m.station)+'"><span class="cn">'+(i+1)+'</span><span class="cm">'+esc(m.name)+'</span><span class="cs">'+up(m.station)+'</span>'+(m.fit?'':'<span class="cu">UNFIT</span>')+'</div>';}
if(c==cols-1&&more>0)h+='<div class="cw unfit"><span class="cn"></span><span class="cm">'+(more+1)+' more aboard</span></div>';
h+='</div>';}
vList(box.id,cr.length?h:'<div class="dim" style="padding:4px 2px">Nobody is counted aboard her.</div>');
// the lookout and what is called
var keeps=!!d.keeps_lookout;
put('w_lamps',lampH('POSTED',d.lookout?'green':'')+lampH('BOW EMPTY',keeps&&!d.lookout?'amber':'')+lampH('NONE KEPT',keeps?'':'lit'))
put('w_who',d.lookout?'<span class="v">'+esc(d.lookout)+'</span> keeps the lookout in her bow.':keeps?'<span class="amb">Nobody stands in her bow to call what lies ahead.</span>':'<span class="dim">A craft this small keeps no lookout.</span>')
put('w_ahead',aheadH(d.ahead,d.lookout?'Clear water is called ahead.':'Nothing is called without a lookout.'))
h='';for(i=0;i<order.length&&i<6;i++)h+='<div class="line"><span>'+up(order[i])+'</span><span class="v">'+st[order[i]]+'</span></div>';
if(order.length>6)h+='<div class="line dim"><span>'+(order.length-6)+' more stations</span></div>';
put('w_st',h||'<div class="line dim"><span>No hands at any station.</span></div>')
var duty=String(d.duties||'').replace(/^\s*The ship's work:\s*/i,'');
put('w_duty',duty?esc(cap(duty)):'<span class="dim">No work of the ship is read.</span>')
}

// ---- CHART
function sym(g,kind,x,y,deg,col,own){
g.save();g.translate(x,y);g.lineWidth=1.5;g.strokeStyle=col;g.fillStyle=col;g.lineJoin='miter';
if(kind=='unknown'){g.beginPath();g.moveTo(0,-8);g.lineTo(8,0);g.lineTo(0,8);g.lineTo(-8,0);g.closePath();g.fillStyle=C.bg;g.fill();g.stroke();g.fillStyle=col;g.font='bold 10px '+FONT;g.textAlign='center';g.textBaseline='middle';g.fillText('?',0,1);}
else if(kind=='harbour'){g.fillStyle=C.bg;g.fillRect(-6,-6,12,12);g.strokeRect(-6,-6,12,12);g.fillStyle=col;g.fillRect(-2.5,-2.5,5,5);}
else{g.rotate((deg||0)*Math.PI/180);
if(kind=='aircraft'){g.lineWidth=2;g.beginPath();g.moveTo(0,-9);g.lineTo(0,8);g.moveTo(-9,-2);g.lineTo(9,-2);g.moveTo(-4,7);g.lineTo(4,7);g.stroke();}
else if(kind=='boat'){g.beginPath();g.moveTo(0,-7);g.lineTo(5,5);g.lineTo(-5,5);g.closePath();g.fill();}
else{var s=own?1.5:1;g.beginPath();g.moveTo(0,-10*s);g.lineTo(5*s,-3*s);g.lineTo(5*s,8*s);g.lineTo(-5*s,8*s);g.lineTo(-5*s,-3*s);g.closePath();if(own)g.fill();else{g.fillStyle=C.bg;g.fill();g.stroke();}}}
g.restore();
}
function conCol(m){return m.kind=='unknown'?C.amber:m.kind=='aircraft'?C.hot:m.dark?C.stub:C.fg;}
function chart(d){
var i,h='',cs=d.contacts||[],hs=d.harbours||[],ct=cs.slice(0),ht=hs.slice(0),byTiles=function(a,b){return (Number(a.tiles)||0)-(Number(b.tiles)||0);};
ct.sort(byTiles);ht.sort(byTiles);
put('c_sq',d.square?'SQUARE '+up(d.square):'')
if(!d.afloat)h='<div class="txt dim" style="width:100%">No sea chart is kept of these waters.</div>';
else{h=cell('AT',num(d.x)+', '+num(d.y),'','wide')+cell('HEADING',up(d.heading),'','wide');
h+=cell('LOOKOUT SEES',num(d.sees)+' <small>tiles</small>',d.murk?'amb':'','wide');
if(d.murk)h+='<div class="c wide"><span class="k">MURK</span><span class="v amb ev">'+up(d.murk)+'</span></div>';
if(d.berth)h+='<div class="c wide"><span class="k">BERTH</span><span class="v ok ev" title="'+esc(d.berth)+'">'+up(d.berth)+'</span></div>';
if(d.dark)h+=cell('LIGHTS','DOUSED','amb','wide');}
put('c_pos',h)
lineH(d);
var os=d.controls||[];h=d.line?'<button class="'+(ADDING?'on wide':'')+'" onclick="adding()" title="The next places pressed carry this line on">'+(ADDING?'Adding places: click the chart':'Add places')+'</button>':'';
for(i=0;i<os.length;i++)h+='<button id="cb_h'+i+'"'+(/^(Come|Sail) /.test(os[i])?' class="wide"':'')+' onclick="ord('+i+')" title="'+esc(os[i])+'">'+(os[i]=='Make for a berth'?'<u>B</u>':'')+esc(os[i])+'</button>';
put('cctl',h||'<div class="watch">No order to give from the chart.</div>')
var cb=$('c_con'),hb=$('c_har');
h='';for(i=0;i<ct.length;i++){var m=ct[i],what=m.kind=='ship'?String(m.state||''):m.kind=='unknown'?'':String(m.kind)+(m.state?', '+m.state:'');
h+='<div class="it" style="color:'+conCol(m)+'" title="'+esc(m.name)+(what?', '+esc(what):'')+(m.heading?', heading '+esc(m.heading):'')+', '+esc(m.bearing)+'"><span class="n">'+num(m.tiles)+'</span><span class="t">'+up(m.name)+(what?'<small>'+up(what)+'</small>':'')+'</span><span class="b">'+(BRGS[m.bearing]||up(m.bearing))+'</span></div>';}
cb.innerHTML=h||'<div class="it dim"><span class="t">'+(d.afloat?'Nothing in sight.':'-')+'</span></div>';trimTo(cb,'in sight');
h='';for(i=0;i<ht.length;i++){var q=ht[i],fr=Number(q.freight)||0;
h+='<div class="it" style="color:'+harCol(q)+'" title="'+esc(q.name)+(q.takes===null?'':q.takes?', would take her':', '+esc(q.why||'would not take her'))+', '+esc(q.bearing)+'"><span class="n">'+num(q.tiles)+'</span><span class="t">'+up(q.name)+(fr?'<small>'+fr+' FREIGHT</small>':'')+'</span><span class="b">'+(BRGS[q.bearing]||up(q.bearing))+'</span></div>';}
var ch=d.channels||[];
for(i=0;i<ch.length;i++){var w=ch[i],st=w.why?'SHUT TO HER':w.seen?'MARKS SEEN':'';
h+='<div class="it" style="color:'+chCol(w)+'" title="The channel '+esc(w.name)+(w.why?': '+esc(w.why):'')+'"><span class="n">'+num(w.tiles)+'</span><span class="t">'+up(w.name)+(st?'<small>'+st+'</small>':'')+'</span><span class="b">'+(d.relative?'':'IN '+deg3(w.steer)+'&deg;')+'</span></div>';}
hb.innerHTML=h||'<div class="it dim"><span class="t">'+(d.afloat?'No harbour on this sea.':'-')+'</span></div>';trimTo(hb,'harbours or channels');
plot(d,ct,ht);
}
function harCol(q){return q.takes===null?C.fg:q.takes?C.green:C.red;}
function chCol(w){return w.why?C.red:C.hot;}
// the channels: the line through the two marks out to the seaward end, a bar at each mark
function drawChannels(g,d,cx,cy,S,label){
var ch=d.channels||[],i,k;
for(i=0;i<ch.length;i++){var w=ch[i],f=w.front,r=w.rear,o=w.start||f;if(!f||!r)continue;
var a=[cx+r[0]*S,cy-r[1]*S],b=[cx+o[0]*S,cy-o[1]*S],m=[cx+f[0]*S,cy-f[1]*S],th=Number(w.steer)*Math.PI/180,nx=Math.cos(th),ny=Math.sin(th),col=chCol(w);
g.strokeStyle=col;g.lineWidth=1.5;g.globalAlpha=w.seen||w.why?0.9:0.5;if(g.setLineDash)g.setLineDash([10,4]);g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.lineWidth=3;for(k=0;k<2;k++){var q=k?a:m,l=k?8:5;g.beginPath();g.moveTo(q[0]-nx*l,q[1]-ny*l);g.lineTo(q[0]+nx*l,q[1]+ny*l);g.stroke();}
if(w.end){g.lineWidth=1.5;g.beginPath();g.moveTo(cx+w.end[0]*S-nx*5,cy-w.end[1]*S-ny*5);g.lineTo(cx+w.end[0]*S+nx*5,cy-w.end[1]*S+ny*5);g.stroke();}
g.globalAlpha=1;label(up(w.name),m[0]+4,m[1]+4,col);}
}
// minutes and seconds in plain figures
function mins(s){if(!known(s))return '- -';s=Math.max(0,Math.round(Number(s)||0));var m=Math.floor(s/60),q=s%60;return m>=600?'OVER 10 H':m+':'+(q<10?'0':'')+q;}
var PLOT=null,ADDING=false;
// a press on the plot lays the line there, or carries it on
function lay(e){e=e||window.event;var d=R.d||{},b;if(!PLOT||R.kind!='hull'||R.page!='CHART'||!d.lays)return;
b=$('plot').getBoundingClientRect();var x=(e.clientX-b.left-PLOT[0])/PLOT[2],y=(PLOT[1]-(e.clientY-b.top))/PLOT[2];
if(e.clientY-b.top>PLOT[3])return;
go(d.line&&(ADDING||e.shiftKey)?'add':'lay',Math.round(x)+','+Math.round(y));}
function adding(){ADDING=!ADDING;render();}
function lineH(d){
var ln=d.line,i,h;$('c_linesec').style.display=ln?'':'none';if(!ln){ADDING=false;return;}
var ls=ln.legs||[];
put('c_ln',ln.channel?'INTO '+up(ln.channel):ln.draft?(d.followed?'NEW, NOT FOLLOWED YET':'NOT FOLLOWED YET'):'SHE FOLLOWS IT')
h=cell('TILES',num(ln.tiles),'','odd')+cell('MINUTES',mins(ln.seconds),known(ln.seconds)?'':'bad','even');
h+=cell('HEADING SURE TO','&plusmn;'+num(ln.doubt,Number(ln.doubt)%1?1:0)+'&deg;'+(ln.by_eye?' <small>BY EYE</small>':''),ln.by_eye?'amb':'','wide');
put('c_line',h)
h='';for(i=0;i<ls.length&&i<4;i++){if(i==3&&ls.length>4){h+='<div class="it dim"><span class="t">'+(ls.length-3)+' more legs</span></div>';break;}
h+='<div class="it"><span class="n">'+(i+1)+'</span><span class="t">'+(d.relative?'':deg3(ls[i].steer)+'&deg; ')+num(ls[i].tiles)+'<small>'+(ls[i].close?'TACK':'TILES')+'</small>'+(i==ls.length-1?'<small>'+(ln.anchor?'ANCHORS':'STOPS')+'</small>':'')+'</span><span class="b">'+mins(ls[i].seconds)+'</span></div>';}
put('c_legs',h)
}
// the line on the plot, under the marks: the fan she may lie in, the legs, her outline at each turn
function drawLine(g,d,cx,cy,S,label){
var ln=d.line,ls=ln&&ln.legs||[],i,w0=0,col=ln&&ln.draft?C.amber:C.green;if(!ls.length)return;
function P(x,y){return [cx+Number(x)*S,cy-Number(y)*S];}
var old=d.followed||[];if(old.length>1){g.strokeStyle=C.green;g.lineWidth=2;g.beginPath();for(i=0;i<old.length;i++){var o=P(old[i][0],old[i][1]);if(i)g.lineTo(o[0],o[1]);else g.moveTo(o[0],o[1]);}g.stroke();}
g.fillStyle=ln.draft?'rgba(255,181,61,0.12)':'rgba(123,228,149,0.12)';g.beginPath();
for(i=0;i<ls.length;i++){var a=P(ls[i].fx,ls[i].fy),b=P(ls[i].dx,ls[i].dy),th=Number(ls[i].steer)*Math.PI/180,nx=Math.cos(th),ny=Math.sin(th),w1=(Number(ls[i].off)||0)*S;
g.moveTo(a[0]-nx*w0,a[1]-ny*w0);g.lineTo(b[0]-nx*w1,b[1]-ny*w1);g.lineTo(b[0]+nx*w1,b[1]+ny*w1);g.lineTo(a[0]+nx*w0,a[1]+ny*w0);g.closePath();g.moveTo(b[0]+w1,b[1]);g.arc(b[0],b[1],w1,0,Math.PI*2);g.closePath();w0=w1;}
g.fill();
g.strokeStyle=col;g.lineWidth=2;if(ln.draft&&g.setLineDash)g.setLineDash([7,5]);g.beginPath();
for(i=0;i<ls.length;i++){a=P(ls[i].fx,ls[i].fy);b=P(ls[i].dx,ls[i].dy);if(!i)g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);}
g.stroke();if(g.setLineDash)g.setLineDash([]);
for(i=0;i<ls.length;i++){b=P(ls[i].dx,ls[i].dy);a=P(ls[i].fx,ls[i].fy);var next=ls[i+1]||ls[i],L=Math.max(10,(Number(ln.length)||0)*S),B=Math.max(5,(Number(ln.beam)||0)*S);
g.save();g.translate(b[0],b[1]);g.rotate(Number(next.steer)*Math.PI/180);g.globalAlpha=0.55;g.strokeStyle=col;g.lineWidth=1;g.beginPath();g.moveTo(0,-L/2);g.lineTo(B/2,-L/5);g.lineTo(B/2,L/2);g.lineTo(-B/2,L/2);g.lineTo(-B/2,-L/5);g.closePath();g.stroke();g.restore();
if(i==ls.length-1){g.fillStyle=C.bg;g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.arc(b[0],b[1],5,0,Math.PI*2);g.fill();g.stroke();}
else{g.fillStyle=col;g.fillRect(b[0]-2.5,b[1]-2.5,5,5);}
var dx=b[0]-a[0],dy=b[1]-a[1];var dl=Math.sqrt(dx*dx+dy*dy);if(dl>34)label(mins(ls[i].seconds),(a[0]+b[0])/2-dy/dl*14,(a[1]+b[1])/2+dx/dl*14+4,col);}
}
function plot(d,ct,ht){
var box=$('c_box'),cv=$('plot'),W=box.clientWidth,H=box.clientHeight,i,v;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';if(g.setLineDash)g.setLineDash([]);
PLOT=null;cv.onclick=lay;
if(!d.afloat){g.fillStyle=C.dim;g.textAlign='center';g.font='13px '+FONT;g.fillText('NO SEA CHART OF THESE WATERS',W/2,H/2);return;}
var sees=Math.max(0,Number(d.sees)||0),range=Math.max(10,Math.ceil((sees||30)*1.16/5)*5),cx=Math.round(W/2),cy=Math.round((H-22)/2)+2,S=(Math.min(W,H-22)/2-20)/range;
var bx0=18,bx1=W-18,by0=28,by1=H-40;PLOT=[cx,cy,S,H-22];
// the squares of the plot
var step=range<=25?5:range<=60?10:range<=120?20:50;
g.font='10px '+FONT;g.lineWidth=1;
for(v=-Math.floor(W/2/S/step)*step;v*S<W/2;v+=step){var gx=Math.round(cx+v*S)+0.5;g.strokeStyle=v==0?C.ring:C.grid;g.beginPath();g.moveTo(gx,16);g.lineTo(gx,H-24);g.stroke();
if(v!=0){g.fillStyle=C.dim;g.textAlign='center';g.fillText(String(Math.abs(v)),gx,11);}}
for(v=-Math.floor((cy-16)/S/step)*step;cy-v*S>16;v+=step){var gy=Math.round(cy-v*S)+0.5;if(gy>H-24)continue;g.strokeStyle=v==0?C.ring:C.grid;g.beginPath();g.moveTo(22,gy);g.lineTo(W,gy);g.stroke();
if(v!=0){g.fillStyle=C.dim;g.textAlign='left';g.fillText(String(Math.abs(v)),3,gy+3);}}
var rl=d.relative;g.font='bold 12px '+FONT;g.textAlign='center';g.fillStyle=C.hot;g.fillText(rl?'BOW':'N',cx,12);
g.fillStyle=C.dim;g.fillText(rl?'AFT':'S',cx,H-28);g.textAlign='left';g.fillText(rl?'PORT':'W',5,cy+4);g.textAlign='right';g.fillText(rl?'STBD':'E',W-5,cy-5);
// as far as her lookout sees: the game counts tiles squarely
if(sees>0){var q=sees*S;g.strokeStyle=C.mid;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([7,5]);g.strokeRect(Math.round(cx-q)+0.5,Math.round(cy-q)+0.5,Math.round(q*2),Math.round(q*2));if(g.setLineDash)g.setLineDash([]);
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.bg;g.fillRect(cx-q+6,cy-q-6,g.measureText('LOOKOUT '+num(sees)).width+8,12);g.fillStyle=C.mid;g.fillText('LOOKOUT '+num(sees),cx-q+10,cy-q+4);}
// labels keep clear of one another and of the marks
var taken=[];
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var w=g.measureText(text).width+6,lx=x+12,k,m,hit;
if(lx+w>W-4)lx=x-12-w;if(lx<4)lx=4;
for(k=0;k<10;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+w>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,w]);
g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,w,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
function clip(t,n){t=String(t||'').toUpperCase();return t.length>n?t.slice(0,n-2)+'..':t;}
// where a mark lies; whatever is beyond the plot is pinned to its edge
function place(m){var vx=(Number(m.dx)||0)*S,vy=-(Number(m.dy)||0)*S,t=1;
if(vx>0&&cx+vx>bx1)t=Math.min(t,(bx1-cx)/vx);if(vx<0&&cx+vx<bx0)t=Math.min(t,(bx0-cx)/vx);
if(vy>0&&cy+vy>by1)t=Math.min(t,(by1-cy)/vy);if(vy<0&&cy+vy<by0)t=Math.min(t,(by0-cy)/vy);
return [cx+vx*t,cy+vy*t,t<1,vx,vy];}
function pin(p,col){var l=Math.sqrt(p[3]*p[3]+p[4]*p[4])||1,ux=p[3]/l,uy=p[4]/l,x=p[0]+ux*10,y=p[1]+uy*10;
g.fillStyle=col;g.beginPath();g.moveTo(x+ux*7,y+uy*7);g.lineTo(x-uy*4,y+ux*4);g.lineTo(x+uy*4,y-ux*4);g.closePath();g.fill();}
var marks=[],p;
for(i=0;i<ht.length;i++){p=place(ht[i]);marks.push([p,'harbour',0,harCol(ht[i]),clip(ht[i].name,22)+' '+num(ht[i].tiles),false]);}
for(i=0;i<ct.length;i++){p=place(ct[i]);marks.push([p,ct[i].kind,BRG[ct[i].heading]||0,conCol(ct[i]),clip(ct[i].name,20)+' '+num(ct[i].tiles),ct[i].kind=='unknown']);}
for(i=0;i<marks.length;i++){taken.push([marks[i][0][0]-9,marks[i][0][1],18]);taken.push([marks[i][0][0]-9,marks[i][0][1]+9,18]);}
taken.push([cx-12,cy+14,24]);taken.push([cx-12,cy,24]);
// her heading, out to where she sees
var hd=known(d.course)?Number(d.course):BRG[d.heading];
if(hd!==undefined){var ha=hd*Math.PI/180,hl=Math.max(40,(sees||range)*S);g.strokeStyle=C.dim;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,5]);g.beginPath();g.moveTo(cx,cy);g.lineTo(cx+Math.sin(ha)*hl,cy-Math.cos(ha)*hl);g.stroke();if(g.setLineDash)g.setLineDash([]);}
drawChannels(g,d,cx,cy,S,label);
drawLine(g,d,cx,cy,S,label);
for(i=0;i<marks.length;i++){var M=marks[i];if(M[0][2])pin(M[0],M[3]);sym(g,M[1],M[0][0],M[0][1],M[2],M[3]);}
sym(g,'ship',cx,cy,hd||0,C.hot,true);
for(i=0;i<marks.length;i++)label(marks[i][4],marks[i][0][0],marks[i][0][1]+4,marks[i][3],marks[i][5]);
// the key to the marks
g.fillStyle=C.bg;g.fillRect(0,H-22,W,22);g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();g.moveTo(0,H-22.5);g.lineTo(W,H-22.5);g.stroke();
var ks=[['ship',C.fg,'SHIP'],['unknown',C.amber,'UNKNOWN'],['boat',C.fg,'BOAT'],['aircraft',C.hot,'AIRCRAFT'],['harbour',C.green,'TAKES HER'],['harbour',C.red,'REFUSES HER']],kx=14;
for(i=0;i<ks.length;i++){g.save();g.translate(kx,H-11);g.scale(0.72,0.72);sym(g,ks[i][0],0,0,0,ks[i][1]);g.restore();
g.font='10px '+FONT;g.textAlign='left';g.textBaseline='alphabetic';g.fillStyle=C.dim;g.fillText(ks[i][2],kx+11,H-7);kx+=11+g.measureText(ks[i][2]).width+16;if(kx>W-70)break;}
}

// ---- diving: the board of a diving hull (hull/DIVE) and the personal submersible (submersible/DIVE)
var DVZ=['the shelf','open water','the deep','the abyss'];
function dvZone(name){var i;for(i=0;i<DVZ.length;i++)if(DVZ[i]==name)return i;return -1;}
function dvIn(z){return z=='the shelf'?'ON THE SHELF':'IN '+up(z);}
function dvN(n){n=Number(n)||0;return num(n,n%1?1:0);}
function dvOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&R.page=='DIVE'&&i>=0&&i<cs.length)go('control',cs[i]);}
// a narrow window sets tighter words (the dvs rules in the style sheet)
function dvSlim(id){var e=$(id),slim=e.clientWidth<720;e.className='pg'+(slim?' dvs':'');return slim;}
// what stops her, in a box of its own, over the other notices; as much of both as leaves the section sec inside its
// column, after the note under the keys (its id in note) has gone to make room
function dvBoard(pre,rb,ws,sec,note){
var rf=$(pre+'ref'),id=pre+'warns',cnt=pre+'wn',n=ws.length,total=rb?1:0,i,over=function(){return sec.scrollHeight>sec.clientHeight+1;};
function put(k,tight){if(k>0)asWarns(id,cnt,ws,k,tight);else $(id).innerHTML=rb?'':'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';$(cnt).innerHTML=total?String(total):'';}
for(i=0;i<ws.length;i++)if(ws[i][1]!=C.green)total++;
rf.innerHTML=rb;put(n,0);
if(note&&over())$(note).innerHTML='';
if(n&&over())put(n,1);
while(n>1&&over()){n--;put(n,1);}
if(rb&&over())put(0,1);
// still too much: the box keeps as many whole lines as fit, and its title the rest
if(rb&&over()&&rf.firstChild){var bx=rf.firstChild,keep=bx.clientHeight-10-(sec.scrollHeight-sec.clientHeight);bx.style.paddingBottom='0';bx.style.maxHeight=(14+Math.max(1,Math.floor((keep-14)/15))*15)+'px';}
}
// the sea in section from the surface to the abyss: o.zone the water she lies in or over (-1 not known), o.rating the
// deepest zone her hull is built for, o.at surface, dived, bottom or docked, o.bad too deep, o.boat sub or pod
function dvColumn(box,cv,o){
var g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,pt=36,pb=5,bh=(H-pt-pb)/4,i,x,y,zi=o.zone,ri=o.rating,gx=Math.round(W*0.7),names=['THE SHELF','OPEN WATER','THE DEEP','THE ABYSS'],shade=['#0d2a36','#0a202a','#07161e','#050e14'];
function Y(n){return Math.round(pt+n*bh);}
function tag(text,xr,yb,col){g.font='10px '+FONT;g.textAlign='right';var w=g.measureText(text).width;g.fillStyle=C.bg;g.fillRect(xr-w-3,yb-10,w+6,13);g.fillStyle=col;g.fillText(text,xr,yb);}
// the zones: water down to the seabed here, the ground under it, and red across what her hull is not built for
for(i=0;i<4;i++){var wet=zi<0||i<=zi,y0=Y(i),y1=Y(i+1);
g.fillStyle=wet?shade[i]:'#06090b';g.fillRect(0,y0,W,y1-y0);
g.save();g.beginPath();g.rect(0,y0,W,y1-y0);g.clip();
if(!wet){g.strokeStyle=C.grid;g.lineWidth=1;for(x=-(y1-y0);x<W;x+=9){g.beginPath();g.moveTo(x,y1);g.lineTo(x+(y1-y0),y0);g.stroke();}}
if(i>ri){g.strokeStyle='rgba(255,93,74,0.2)';g.lineWidth=2;for(x=-(y1-y0);x<W;x+=14){g.beginPath();g.moveTo(x,y0);g.lineTo(x+(y1-y0),y1);g.stroke();}}
g.restore();
if(i>0){g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.moveTo(0,y0+0.5);g.lineTo(W,y0+0.5);g.stroke();}
g.font=(i==zi?'bold ':'')+'11px '+FONT;g.textAlign='left';g.fillStyle=i>ri?'#c9685b':i==zi?C.hot:wet?C.dim:C.mid;g.fillText(names[i],9,y0+16);
if(i>ri&&bh>=44){g.font='10px '+FONT;g.fillText(o.beyond,9,y0+29);}}
// the surface
y=Y(0);g.strokeStyle=o.at=='surface'?C.hot:C.fg;g.lineWidth=1.5;g.beginPath();for(x=0;x<=W;x+=2){if(x==0)g.moveTo(x,y+Math.sin(x/5)*2);else g.lineTo(x,y+Math.sin(x/5)*2);}g.stroke();
g.font='11px '+FONT;g.textAlign='left';g.fillStyle=o.at=='surface'?C.hot:C.dim;g.fillText('SURFACE',9,y-10);
// the seabed here, and the mark of her rating over it
if(zi>=0){y=Y(zi+1);g.strokeStyle=C.stub;g.lineWidth=2;g.beginPath();g.moveTo(0,y);g.lineTo(W,y);g.stroke();
if(zi<3){g.font='10px '+FONT;g.textAlign='right';g.fillStyle=C.stub;g.fillText('SEABED',W-7,y+13);}}
if(ri>=0&&ri<3){y=Y(ri+1);g.strokeStyle=C.green;g.lineWidth=2;if(g.setLineDash)g.setLineDash([8,5]);g.beginPath();g.moveTo(0,y);g.lineTo(W,y);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.font='10px '+FONT;g.textAlign='left';var rw=g.measureText('RATED').width;g.fillStyle=C.bg;g.fillRect(6,y-15,rw+6,13);g.fillStyle=C.green;g.fillText('RATED',9,y-5);}
// her: on the surface with a line down to what lies under her, in the zone she is dived in, or on the bottom
var band=zi<0?0:zi,cy=o.at=='surface'?Y(0)-4:o.at=='bottom'?Y(band+1)-11:Y(band)+Math.round(bh*0.56),col=o.bad||o.at=='bottom'?C.red:C.hot,s=W<220?0.8:1;
if(o.at=='surface'&&zi>=0){y=Y(zi+1)-3;g.strokeStyle=col;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,4]);g.beginPath();g.moveTo(gx+0.5,cy+12);g.lineTo(gx+0.5,y-7);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.fillStyle=col;g.beginPath();g.moveTo(gx+0.5,y);g.lineTo(gx-4,y-8);g.lineTo(gx+5,y-8);g.closePath();g.fill();tag(o.bad?'TOO DEEP':o.under,gx-9,y-3,col);}
if(o.at=='surface'&&zi<0&&o.none){g.font='10px '+FONT;var nt=g.measureText(o.none[0]).width<W-16?o.none[0]:o.none[1],nw=g.measureText(nt).width;y=Y(1)+Math.round(bh*0.6)+4;
g.fillStyle=C.bg;g.fillRect(Math.round(W/2-nw/2)-5,y-11,nw+10,15);g.textAlign='center';g.fillStyle=C.dim;g.fillText(nt,W/2,y);}
if(o.at=='docked'){g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.moveTo(gx-27*s,cy+13*s);g.lineTo(gx-27*s,cy-15*s);g.lineTo(gx+27*s,cy-15*s);g.lineTo(gx+27*s,cy+13*s);g.stroke();
g.font='10px '+FONT;g.textAlign='center';g.fillStyle=C.amber;g.fillText('BAY',gx,cy-19*s);}
g.save();g.translate(gx,cy);if(o.at=='bottom')g.rotate(0.16);g.scale(s,s);g.fillStyle=col;g.strokeStyle=C.bg;g.lineWidth=3;
if(o.boat=='pod'){g.beginPath();g.moveTo(-15,0);g.bezierCurveTo(-15,-12,13,-12,18,0);g.bezierCurveTo(13,12,-15,12,-15,0);g.closePath();g.stroke();g.fill();
g.fillRect(-22,-7,5,14);g.fillStyle=C.bg;g.beginPath();g.arc(9,-1,4.5,0,Math.PI*2);g.fill();}
else{g.beginPath();g.moveTo(-30,0);g.quadraticCurveTo(-24,-8,-8,-8);g.lineTo(14,-8);g.quadraticCurveTo(28,-7,32,0);g.quadraticCurveTo(28,7,14,8);g.lineTo(-8,8);g.quadraticCurveTo(-24,8,-30,0);g.closePath();g.stroke();g.fill();
g.fillRect(-3,-15,12,8);g.fillRect(4,-21,2,7);g.beginPath();g.moveTo(-26,0);g.lineTo(-36,-7);g.lineTo(-36,7);g.closePath();g.fill();}
g.restore();
}
// ---- DIVE (hull)
function dvHull(d){
var h='',i,slim=dvSlim('p_hull_DIVE'),cs=d.controls||[],dived=!!d.dived,lost=!!d.lost_trim,why=d.refusal?String(d.refusal):'',zi=dvZone(d.zone),ri=dvZone(d.rating);
// her state, large
var a=$('dv_state'),ac,al,ar;
if(lost){ac='red';al='LOST TRIM';ar='ON THE BOTTOM';}
else if(dived){al='DIVED';ac=why?'red':'lit';ar=why?'CANNOT SURFACE':d.zone?dvIn(d.zone):'';}
else{al='SURFACED';ac=why?'amber':'green';ar=why?'CANNOT DIVE':'READY TO DIVE';}
a.className='band '+ac;a.innerHTML='<b>'+al+'</b><span>'+ar+'</span>';
// the air bank against what it takes to blow her tanks: red when it will not bring her up
var bank=Number(d.air_bank)||0,amax=Math.max(1,Number(d.air_max)||0),cost=Number(d.blow_cost)||0,lowAir=bank<cost&&(dived||amax<cost),blows=cost>0?Math.floor(bank/cost):0;
var ap=Math.max(0,Math.min(100,bank/amax*100)),mp=Math.max(0,Math.min(100,cost/amax*100));
h='<div class="bar dvb '+(lowAir?'low':'ok')+'"><i style="width:'+ap+'%"></i><b style="left:'+mp+'%"></b></div>';
h+='<div class="sx"><span class="'+(lowAir?'bad':'dim')+'" style="'+(mp>50?'right:'+(100-mp)+'%':'left:'+mp+'%')+'">'+(slim?'TO BLOW':'TO BLOW HER TANKS')+'</span></div>';
var left=cell(lowAir?'SHORT BY':slim?'IN HAND':'SURFACINGS IN HAND',lowAir?dvN(cost-bank)+(slim?'':' <small>air</small>'):String(blows),lowAir?'bad':blows<2?'amb':'ok',slim?'even':'wide');
h+='<div class="g">'+cell('BANK',dvN(bank)+' <small>/ '+dvN(amax)+'</small>',lowAir?'bad':'',slim?'wide':'odd')+cell(slim?'TO BLOW':'TO SURFACE',dvN(cost),'',slim?'odd':'even')+left+'</div>';
put('dv_air',h)
put('dv_an',lowAir?'TOO LOW TO SURFACE':bank>=amax?'FULL':dived?(d.powered?'REFILLING':'NOT REFILLING'):'FILLS AS SHE DIVES')
// her ballast tanks against her tiles of hull
var bal=Number(d.ballast)||0,tiles=Number(d.tiles)||0,trimmed=tiles>0&&bal>=tiles,unit=slim?'':' <small>tiles</small>';
h='<div class="bar dvb '+(trimmed?'ok':'low')+'"><i style="width:'+(tiles>0?Math.min(100,bal/tiles*100):0)+'%"></i></div>';
h+='<div class="g" style="margin-top:-5px">'+cell('TANKS',dvN(bal)+unit,trimmed?'':'bad','odd')+cell('HULL',dvN(tiles)+unit,'','even');
h+=cell(trimmed?'TRIM':'SHORT BY',trimmed?'TRIMMED':dvN(tiles-bal)+' <small>tiles</small>',trimmed?'ok':'bad','wide')+'</div>';
put('dv_trim',h);put('dv_bn',trimmed?'':'NOT TRIMMED')
// the bilge, with the most she may carry down and the mark where she loses her trim
var fill=Math.max(0,Math.min(1,Number(d.fill)||0)),df=Number(d.dive_fill)||0,ff=Number(d.founder_fill)||0,holes=Number(d.holes)||0,wet=df>0&&fill>=df,heavy=ff>0&&fill>=ff;
h='<div class="bar dvb'+(heavy?' low':wet?' amb':'')+'"><i style="width:'+pct(fill)+'%"></i>'+(df>0?'<b class="g2" style="left:'+df*100+'%"></b>':'')+(ff>0?'<b style="left:'+ff*100+'%;background:#ff5d4a"></b>':'')+'</div>';
h+='<div class="sx">'+(df>0?'<span class="ok" style="left:'+df*100+'%;margin-left:3px">'+(slim?'DIVE':'TO DIVE')+'</span>':'')+(ff>0?'<span class="bad" style="right:'+(100-ff*100)+'%;margin-right:3px">LOSES TRIM</span>':'')+'</div>';
h+='<div class="g">'+cell('WATER',pct(fill)+' <small>%</small>',heavy?'bad':wet?'amb':'','odd')+cell('HOLES',String(holes),holes?'bad':'ok','even');
h+=lost?cell('TO RAISE HER','PATCH, PUMP','bad','wide'):dived?cell('HER TRIM',heavy?'LOSING IT':'HOLDING',heavy?'bad':'ok','wide'):cell('TO DIVE',holes?'PATCH HER':wet?'PUMP HER OUT':'DRY ENOUGH',holes||wet?'bad':'ok','wide');
put('dv_bilge',h+'</div>');put('dv_fn',pct(fill)+' %')
// the air in her sealed compartments, the lowest first; on the surface whether she is sealed
var rs=(d.rooms||[]).slice(0),rmax=Math.max(1,Number(d.room_max)||0);h='';
if(dived){rs.sort(function(p,q){return (Number(p)||0)-(Number(q)||0);});
var most=slim?8:12,show=rs.length>most?most-1:rs.length,low=0;
for(i=0;i<rs.length;i++)if((Number(rs[i])||0)<rmax/3)low++;
for(i=0;i<show;i++){var v=Number(rs[i])||0;h+='<div class="'+(v<rmax/3?'bad':v<rmax*2/3?'amb':'')+'" title="'+dvN(v)+' of '+dvN(rmax)+' breaths"><i style="width:'+Math.max(0,Math.min(100,v/rmax*100))+'%"></i><span>'+num(v)+'</span></div>';}
if(show<rs.length)h+='<div class="more"><span>+'+(rs.length-show)+'</span></div>';
h=rs.length?'<div class="dvrm">'+h+'</div><div class="gr" style="margin-bottom:2px"><span class="k">'+(slim?'BREATHS':'BREATHS, LOWEST FIRST')+'</span><span class="k">FULL AT '+dvN(rmax)+'</span></div>':'<div class="txt bad" style="padding:0 2px 3px 2px">No sealed compartment holds air.</div>';
put('dv_rn',rs.length?(low?low+' LOW':rs.length+' SEALED'):'NONE');}
else{h='<div class="g">'+cell(slim?'HULL':'HER HULL',d.unsealed?'OPEN AT '+esc(d.unsealed):'SEALED',d.unsealed?'bad':'ok','wide')+'</div>'+(slim?'':'<div class="k" style="padding:0 2px 3px 2px">THEIR AIR IS READ WHEN SHE IS DIVED</div>');
put('dv_rn',d.unsealed?'NOT SEALED':'');}
// the deep plating that rates her for the deep: a section of its own, or a line under the compartments in a narrow window
var pl=Number(d.plates)||0,pn=Math.max(1,Number(d.plates_needed)||0);
if(slim)h+='<div class="g">'+cell('DEEP PLATING',d.deep_rated?'FITTED':pl+' <small>/ '+pn+'</small>',d.deep_rated?'ok':'','wide')+'</div>';
put('dv_rooms',h);$('dv_psec').style.display=slim?'none':''
if(d.deep_rated)h='<div class="g">'+cell('RATED FOR',up(d.rating),'ok','wide')+'</div>';
else h='<div class="gr"><span class="k">'+(slim?'PLATING':'DEEP PLATING')+'</span><span class="v">'+pl+' <small>/ '+pn+(pn==1?' sheet':' sheets')+'</small></span></div><div class="bar dvb"><i style="width:'+Math.min(100,pl/pn*100)+'%"></i></div><div class="g" style="margin-top:-5px">'+cell('RATED FOR',up(d.rating),'','wide')+'</div>';
put('dv_plate',h);put('dv_pn',d.deep_rated?'DEEP RATED':(pn-pl)+' TO THE DEEP')
// the station, and the key that dives or surfaces her
put('dv_lamps',lampH('STATION',d.station?'lit':'red')+lampH(d.powered?'POWERED':'NO POWER',d.powered?'green':d.station?'amber':'')+(slim?'':lampH('AIR REFILL',dived&&d.powered?'green':'')))
h='';
for(i=0;i<cs.length;i++){var c=String(cs[i]),sub=c=='Dive'?'flood her ballast tanks':c=='Surface'?'blow her tanks: '+dvN(cost)+' air':'';
h+='<button id="dvk'+i+'" class="wide tall dvkey'+(why?' stop':'')+'" onclick="dvOrd('+i+')" title="'+esc(c)+'">'+up(c)+(sub?'<small>'+sub+'</small>':'')+'</button>';}
put('dv_ctl',h);put('dv_sn',cs.length?'AT THE BOARD':'READ ONLY')
$('dv_note').innerHTML=cs.length?'':'<div class="watch">READ ONLY - '+(d.station?'dive and surface her at the diving station.':'she has no diving station to dive her from.')+'</div>';
// what stops her, then whatever else the board has to say
var rb='',ws=[];
if(lost)rb='<div class="dvref red"><b>LOST TRIM</b>'+esc(why||'She is too heavy with water to hold her trim. Patch and pump her out to raise her.')+'</div>';
else if(why)rb='<div class="dvref'+(dived?' red':'')+'" title="'+esc(why)+'"><b>'+(dived?'CANNOT SURFACE':'CANNOT DIVE')+'</b>'+esc(why)+'</div>';
if(d.too_deep&&!/deeper than her hull/.test(why))ws.push(['The water '+(dived||lost?'here':'under her')+' is deeper than her hull is built for.',C.red,0,'TOO DEEP FOR HER']);
if(holes&&!lost&&!/hole/.test(why))ws.push([holes+(holes==1?' hole':' holes')+' in her hull.',C.red,0,holes+(holes==1?' HOLE':' HOLES')]);
if(d.unsealed&&!/not sealed/.test(why))ws.push(['Her hull is not sealed at '+d.unsealed+'.',C.amber,0,'OPEN AT '+d.unsealed]);
if(!d.station&&!/no diving station/.test(why))ws.push(['She has no diving station.',C.amber,0,'NO DIVING STATION']);
if(dived&&d.station&&!d.powered&&bank<amax)ws.push(['The diving station has no power: her air bank does not refill under water.',C.amber,0,'BANK NOT REFILLING']);
if(!rb&&!ws.length)ws.push([dived?'She can surface: her bank holds the air to blow her tanks.':'She is ready to dive.',C.green,0,dived?'READY TO SURFACE':'READY TO DIVE']);
dvBoard('dv_',rb,ws,$('dv_osec'));
// the column last, once its box has its height
put('dv_rt',d.rating?'RATED: '+up(d.rating):'')
dvColumn($('dv_colbox'),$('dv_col'),{zone:zi,rating:ri,at:lost?'bottom':dived?'dived':'surface',bad:!!d.too_deep,boat:'sub',under:'UNDER HER',beyond:'BEYOND HER HULL',none:['NO OPEN WATER UNDER HER','NO SEA BELOW']});
}
// ---- DIVE (submersible)
function sbOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='submersible'&&R.page=='DIVE'&&i>=0&&i<cs.length)go('control',cs[i]);}
// the last ping as tiles to the echo north, east, south and west, 0 for open water, or null when it never pinged.
// A ping that met open water all round may come as a plain list of the four words.
function sbSonar(s){
var out=[],i,v;if(!s||typeof s!='object')return null;
if(s instanceof Array){if(!s.length)return null;return [0,0,0,0];}
for(i=0;i<4;i++){v=s[CARD[i]];out.push(known(v)&&Number(v)>0?Number(v):0);}
return out;
}
// the sonar rose, north up: a beam each way out to the rock it met, or to the rim over open water
function sbRose(d,sn){
var cv=$('sbm_rose'),g=canvasIn($('sbm_rosebox'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.max(24,Math.min(W/2-20,H/2-18)),range=Math.max(1,Number(d.sonar_range)||0),S=r/range,i,p,q,ls=['N','E','S','W'],rad=Math.PI/180;
function pt(deg,far){var t=deg*rad;return [cx+Math.sin(t)*far,cy-Math.cos(t)*far];}
function seg(m,n){g.beginPath();g.moveTo(m[0],m[1]);g.lineTo(n[0],n[1]);g.stroke();}
function wedge(deg,r0,r1,half){g.beginPath();g.arc(cx,cy,r1,(deg-half-90)*rad,(deg+half-90)*rad);g.arc(cx,cy,r0,(deg+half-90)*rad,(deg-half-90)*rad,true);g.closePath();}
// beside a beam, clear of it: text for the beam at deg, far out along it and off pixels to its side
function beside(text,deg,far,off,col,font){p=pt(deg,far);g.font=font;g.fillStyle=col;if(deg%180==0){g.textAlign='left';g.fillText(text,p[0]+off,p[1]+4);}else{g.textAlign='center';g.fillText(text,p[0],p[1]-off);}}
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r/2,0,Math.PI*2);g.stroke();
g.strokeStyle=C.ring;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?8:i%45==0?6:3)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
for(i=0;i<4;i++){p=pt(i*90,r+10);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='left';
p=pt(45,r/2);g.fillText(dvN(range/2),p[0]+4,p[1]-3);p=pt(45,r);g.fillText(dvN(range),p[0]+4,p[1]-3);
if(sn)for(i=0;i<4;i++){var e=sn[i],deg=i*90,re=e>0?Math.min(r,e*S):r,near=e>0&&e<=3,col=e>0?(near?C.red:C.amber):C.fg;
g.globalAlpha=0.16;g.fillStyle=C.fg;wedge(deg,0,re,9);g.fill();g.globalAlpha=1;
g.strokeStyle=C.mid;g.lineWidth=1;seg(pt(deg,0),pt(deg,re));
if(e>0){var half=Math.max(16,Math.min(60,Math.asin(Math.min(1,7/re))/rad)),wide=Math.sin(half*rad)*re;
if(re<r-2){g.fillStyle=near?'#1d0b09':'#1f1a0a';wedge(deg,re,r-1,half);g.fill();}
g.strokeStyle=col;g.lineWidth=4;g.beginPath();g.arc(cx,cy,re,(deg-half-90)*rad,(deg+half-90)*rad);g.stroke();
beside(String(e),deg,re,wide+7,col,'bold 12px '+FONT);}
else{p=pt(deg,r-3);q=pt(deg,r-13);var sx=Math.cos(deg*rad)*5,sy=Math.sin(deg*rad)*5;g.fillStyle=C.fg;g.beginPath();g.moveTo(p[0],p[1]);g.lineTo(q[0]+sx,q[1]+sy);g.lineTo(q[0]-sx,q[1]-sy);g.closePath();g.fill();
if(r>=70)beside('OPEN',deg,r-13,10,C.dim,'10px '+FONT);}}
// her, in the middle
g.fillStyle=C.bg;g.strokeStyle=sn?C.hot:C.dim;g.lineWidth=2;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=sn?C.hot:C.dim;g.beginPath();g.arc(cx,cy,2,0,Math.PI*2);g.fill();
if(!sn){g.font='11px '+FONT;g.textAlign='center';g.fillStyle=C.dim;g.fillText('NO PING YET',cx,cy+r/2+16);}
}
function sbDive(d){
var h='',i,slim=dvSlim('p_submersible_DIVE'),cs=d.controls||[],st=String(d.state||'surface'),under=st=='submerged',dock=st=='docked',why=d.dive_refusal?String(d.dive_refusal):'';
var bat=Number(d.battery)||0,hl=Number(d.hull)||0,fl=Number(d.flask)||0,foul=!d.breathable,sn=sbSonar(d.sonar),range=Number(d.sonar_range)||0,cr=d.crew||[];
// where she is, large
var e=$('sbm_state');e.className='an '+(d.busy||dock?'amber':under?(d.too_deep?'red':'cyan'):'green');
e.innerHTML=(d.busy?'CHANGING DEPTH':dock?'IN '+up(d.docked_in||'a bay'):under?(d.zone?dvIn(d.zone):'UNDER WATER'):'AFLOAT')+'<b>'+(dock?'DOCKED':under?'SUBMERGED':'SURFACE')+'</b>';
// the seats, the pilot's marked
var seats=Math.max(Number(d.seats)||0,cr.length),pilot=false;
for(i=0;i<seats;i++){var m=cr[i];
if(!m){h+='<div class="cw vno"><span class="vd"></span><span class="cm dim">EMPTY SEAT</span></div>';continue;}
if(m.pilot)pilot=true;
h+='<div class="cw sbc'+(m.awake?(m.pilot?' key':''):' vdn')+'"><span class="vd '+(m.awake?'g':'r')+'"></span><span class="cm" title="'+esc(m.name)+'">'+up(m.name)+'</span><span class="cs '+(m.awake?(m.pilot?'':'dim'):'bad')+'">'+(m.awake?(m.pilot?'PILOT':'ABOARD'):(m.pilot?'PILOT, OUT':'OUT COLD'))+'</span></div>';}
put('sbm_crew',h);put('sbm_cn',cr.length+' OF '+seats)
// the last ping, in figures under the rose
h='';
for(i=0;i<4;i++){var t=sn?sn[i]:0;h+='<div class="ft'+(i?' r':'')+'"><span class="k">'+(slim?CARD[i].charAt(0).toUpperCase():CARD[i].toUpperCase())+'</span>'+(!sn?'<b class="dim sbo">- -</b>':t>0?'<b class="'+(t<=3?'bad':'amb')+'">'+dvN(t)+'</b>':'<b class="ok sbo">OPEN</b>')+'</div>';}
put('sbm_echo',h)
put('sbm_sn',!sn?'NO PING YET':(under?'':'LAST PING &middot; ')+'RANGE '+dvN(range)+(slim&&!under?'':' TILES'))
// the cabin air and the lamps
var o2=Number(d.oxygen)||0,fresh=Math.max(1,Number(d.oxygen_fresh)||0);
h=bar('OXYGEN',o2/fresh,num(o2,1)+' <small>/ '+dvN(fresh)+' kPa</small>');
h+='<div class="g" style="margin-top:-5px">'+cell('CO2',num(d.co2,1)+' <small>kPa</small>','','odd')+cell(slim?'TEMP':'CABIN',num(d.cabin_temp,1)+' <small>&deg;C</small>','','even')+'</div>';
put('sbm_air',h);put('sbm_an',foul?'FOUL':'BREATHABLE')
put('sbm_lamps',lampH(foul?'AIR FOUL':'AIR GOOD',foul?'red':'green')+lampH(d.lamps?'LAMPS LIT':'LAMPS OUT',d.lamps?'lit':''))
// battery, hull and flask: the battery warns under a fifth, the hull is rated a zone shallower under half
put('sbm_gauges',bar('BATTERY',bat,pct(bat)+' <small>%</small>',[[0.2,0]],0.2)+bar('HULL',hl,pct(hl)+' <small>%</small>',[[0.5,0]],0.5)+bar('OXYGEN FLASK',fl,pct(fl)+' <small>%</small>',null,0.1))
put('sbm_gn',bat<=0?'BATTERY FLAT':'')
// the keys this seat has
var mine=false;h='';
for(i=0;i<cs.length;i++){var c=String(cs[i]),big=/^(Dive|Surface|Dock|Launch)$/.test(c);if(big)mine=true;
h+='<button id="sbmk'+i+'" class="'+(big?'stop':c=='Lamps off'?'on':'')+(cs.length%2&&i==cs.length-1?' wide':'')+'" onclick="sbOrd('+i+')" title="'+esc(c)+'">'+esc(c)+'</button>';}
put('sbm_ctl',h);put('sbm_who',!cs.length?(d.busy?'BUSY':'WATCHING'):mine?'PILOT':'CREW')
$('sbm_note').innerHTML=cs.length?(mine?'':'<div class="watch">The pilot dives, surfaces, docks and launches her.</div>'):'<div class="watch">'+(d.busy?'She is changing depth: the keys come back when she is there.':'No key is to hand just now.')+'</div>';
// what stops a dive, then the notices
var rb='',ws=[];
if(why&&!dock)rb='<div class="dvref" title="'+esc(why)+'"><b>CANNOT DIVE</b>'+esc(why)+'</div>';
if(foul)ws.push(['The cabin air is foul.',C.red,1,'AIR FOUL']);
if(d.too_deep)ws.push(['The water here is deeper than the hull is rated for.',C.red,0,'TOO DEEP']);
if(bat<=0){if(!/battery is flat/.test(why)||dock)ws.push(['The battery is flat. Find a charger.',C.red,0,'BATTERY FLAT']);}
else if(bat<0.2)ws.push(['The battery is low.',C.amber,0,'BATTERY LOW']);
if(hl<0.5)ws.push(['The hull is battered: it is rated for '+String(d.rating||'less')+' until it is mended.',C.amber,0,'HULL BATTERED']);
if(fl<=0)ws.push(['The oxygen flask is empty.',C.amber,0,'FLASK EMPTY']);
if(cr.length&&!pilot)ws.push(['Nobody has the pilot\'s seat.',C.amber,0,'NO PILOT']);
if(d.bay_near)ws.push(['A docking bay is close: '+d.bay_near+'.',C.green,0,'BAY CLOSE']);
if(d.busy)ws.push(['She is changing depth.',C.fg,0,'CHANGING DEPTH']);
dvBoard('sbm_',rb,ws,$('sbm_osec'),'sbm_note');
// the canvases last, once their boxes have their size
put('sbm_rt',d.rating?'RATED: '+up(d.rating):'')
dvColumn($('sbm_colbox'),$('sbm_col'),{zone:dvZone(d.zone),rating:dvZone(d.rating),at:dock?'docked':under?'dived':'surface',bad:!!d.too_deep,boat:'pod',under:'UNDER HER',beyond:'BEYOND THE HULL',none:['HER DEPTH READS WHEN SHE IS DOWN','READS WHEN DOWN']});
sbRose(d,sn);
}

// ---- the crew stations of a submarine: the sonar station (hull/SONAR) and the reactor desk (reactor/REACTOR)
var SND=['north','northeast','east','southeast','south','southwest','west','northwest'],SNS=['N','NE','E','SE','S','SW','W','NW'];
function snOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&R.page=='SONAR'&&i>=0&&i<cs.length)go('control',cs[i]);}
// where a contact bears, in degrees clockwise from north: from its offset when it has one, else from its bearing word; null overhead
function snDeg(c){
var dx=Number(c.dx),dy=Number(c.dy),i;
if(!isNaN(dx)&&!isNaN(dy)&&(dx||dy))return Math.atan2(dx,dy)*180/Math.PI;
for(i=0;i<8;i++)if(SND[i]==c.bearing)return i*45;
return null;
}
function snAgo(s){s=Math.max(0,Math.round(Number(s)||0));return s<60?s+' s AGO':s<3600?Math.floor(s/60)+' min AGO':'OVER AN HOUR AGO';}
// an old sweep dims on the scope: full for five seconds, then down to about half over a minute
function snFade(age){age=Number(age)||0;return age<=5?1:Math.max(0.55,1-(age-5)/120);}
// a contact's mark at x,y: a diamond for a boat and a disc for an animal, with a dart over it when it lies above and under it when below
function snMark(g,c,x,y){
var boat=c.kind!='animal',col=boat?C.amber:C.green,s=boat?6:5,lv=String(c.level||'');
g.fillStyle=col;g.strokeStyle=C.bg;g.lineWidth=2;g.beginPath();
if(boat){g.moveTo(x,y-s);g.lineTo(x+s,y);g.lineTo(x,y+s);g.lineTo(x-s,y);g.closePath();}else g.arc(x,y,s,0,Math.PI*2);
g.stroke();g.fill();
if(lv=='above'||lv=='below'){var u=lv=='above'?-1:1,b=y+u*(s+3);g.beginPath();g.moveTo(x-4,b);g.lineTo(x+4,b);g.lineTo(x,b+u*5);g.closePath();g.fill();}
}
// the scope, north up, the boat in the middle: rings of range, the rock a ping met as arcs, the contacts as numbered marks
function snScope(d,cs,es,range,live){
var cv=$('sn_cv'),g=canvasIn($('sn_box'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.max(30,Math.min(W/2-22,H/2-20)),S=r/range,rad=Math.PI/180,i,k,p,q,step=range%3==0?range/3:range/2,fade=live?snFade(d.age):1;
function pt(deg,far){var t=deg*rad;return [cx+Math.sin(t)*far,cy-Math.cos(t)*far];}
function seg(m,n){g.beginPath();g.moveTo(m[0],m[1]);g.lineTo(n[0],n[1]);g.stroke();}
function wedge(deg,r0,r1,half){g.beginPath();g.arc(cx,cy,r1,(deg-half-90)*rad,(deg+half-90)*rad);g.arc(cx,cy,r0,(deg+half-90)*rad,(deg-half-90)*rad,true);g.closePath();}
function tag(text,x,y,col,font){g.font=font;g.textAlign='center';var w=g.measureText(text).width;g.fillStyle=C.bg;g.fillRect(x-w/2-2,y-9,w+4,12);g.fillStyle=col;g.fillText(text,x,y);}
// the water, the cross and the rings
g.fillStyle='#041018';g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.fill();
g.strokeStyle=C.grid;g.lineWidth=1;
for(i=0;i<8;i++)seg(pt(i*45,i%2?step*S:0),pt(i*45,r));
for(k=step;k<range;k+=step){g.beginPath();g.arc(cx,cy,k*S,0,Math.PI*2);g.stroke();}
g.strokeStyle=C.ring;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?8:i%45==0?6:3)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
for(i=0;i<8;i+=(r>=110?1:2)){p=pt(i*45,r+(i%2?13:10));g.font=(i%2?'10px ':'bold 12px ')+FONT;g.fillStyle=i==0?C.hot:C.dim;g.fillText(SNS[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
// the rock and the bottom a ping came back from, each way: the arc where it met them, shaded beyond
if(live&&es){g.globalAlpha=fade;
for(i=0;i<8;i++){var e=Number(es[SND[i]])||0;if(e<=0)continue;
var deg=i*45,re=Math.min(r,e*S),near=e<=3,col=near?C.red:C.amber;
if(re<r-2){g.fillStyle=near?'#2a0f0c':'#2a220c';wedge(deg,re,r-1,22.5);g.fill();}
g.strokeStyle=col;g.lineWidth=3;g.beginPath();g.arc(cx,cy,re,(deg-22.5-90)*rad,(deg+22.5-90)*rad);g.stroke();}
g.globalAlpha=1;}
// the rings' ranges, over the rock
for(k=step;k<=range;k+=step){p=pt(22.5,k*S);tag(dvN(k),p[0],p[1]+(k>=range?12:4),C.dim,'10px '+FONT);}
if(live&&es){g.globalAlpha=fade;
for(i=0;i<8;i++){var t=Number(es[SND[i]])||0;if(t<=0)continue;var te=Math.min(r,t*S);p=pt(i*45,te<r-26?te+13:te-12);tag(dvN(t),p[0],p[1]+4,t<=3?C.red:C.amber,'bold 11px '+FONT);}
g.globalAlpha=1;}
// the contacts, the farthest first so the nearest lies on top
if(live){g.globalAlpha=fade;
for(i=cs.length-1;i>=0;i--){var c=cs[i]||{},cd=snDeg(c),far=Math.min(range,Math.max(1,Number(c.tiles)||0))*S;
p=cd===null?[cx,cy-17]:pt(cd,far);
if(cd!==null){g.strokeStyle=C.mid;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,4]);seg(pt(cd,8),pt(cd,Math.max(8,far-9)));if(g.setLineDash)g.setLineDash([]);}
snMark(g,c,p[0],p[1]);
tag(String(i+1),p[0]+(p[0]>cx+r-24?-14:14),p[1]+4,C.hot,'bold 11px '+FONT);}
g.globalAlpha=1;}
// the boat, in the middle
g.fillStyle=C.bg;g.strokeStyle=live?C.hot:C.dim;g.lineWidth=2;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=live?C.hot:C.dim;g.beginPath();g.arc(cx,cy,2,0,Math.PI*2);g.fill();
if(!live){tag('NO SWEEP YET',cx,cy+r/2+4,C.fg,'bold 12px '+FONT);tag('LISTEN OR PING TO FILL THE SCOPE',cx,cy+r/2+20,C.dim,'10px '+FONT);}
// what the marks mean, in the corners the scope leaves free
if(W-2*r>=120){var kx=8,ky=H-40;g.font='10px '+FONT;g.textAlign='left';
snMark(g,{kind:'boat'},kx+6,ky);g.fillStyle=C.dim;g.fillText('BOAT',kx+18,ky+4);
snMark(g,{kind:'animal'},kx+6,ky+15);g.fillStyle=C.dim;g.fillText('ANIMAL',kx+18,ky+19);
g.strokeStyle=C.amber;g.lineWidth=3;g.beginPath();g.moveTo(kx,ky+30);g.lineTo(kx+12,ky+30);g.stroke();g.fillStyle=C.dim;g.fillText('ROCK',kx+18,ky+34);
g.textAlign='right';kx=W-8;g.fillText('ABOVE HER',kx,ky+19);g.fillText('BELOW HER',kx,ky+34);
g.fillStyle=C.fg;g.beginPath();g.moveTo(kx-66,ky+18);g.lineTo(kx-58,ky+18);g.lineTo(kx-62,ky+12);g.closePath();g.fill();
g.beginPath();g.moveTo(kx-66,ky+27);g.lineTo(kx-58,ky+27);g.lineTo(kx-62,ky+33);g.closePath();g.fill();}
}
function snSonar(d){
var h='',i,slim=dvSlim('p_hull_SONAR'),cs=d.controls||[],why=d.refusal?String(d.refusal):'',live=!why&&known(d.mode),ping=d.mode=='PING',con=live&&d.contacts instanceof Array?d.contacts:[],es=live&&ping&&d.echoes&&typeof d.echoes=='object'?d.echoes:null;
var lr=Math.max(1,Number(d.listen_range)||0),pr=Math.max(1,Number(d.ping_range)||0),range=live&&ping?pr:lr,st=Math.abs(Number(d.storey)||0),trip=d.breaker=='tripped';
// the last sweep, large
var e=$('sn_mode');e.className='an '+(why?'red':live?(ping?'amber':'cyan'):'off');
e.innerHTML=why?'SONAR<b>CANNOT SWEEP</b>':live?'LAST SWEEP &middot; '+snAgo(d.age)+'<b>'+(ping?'PING':'LISTEN')+'</b>':'LAST SWEEP<b>NONE YET</b>';
put('sn_sh',why?'':live?'NORTH UP &middot; '+(slim?'':'OUT TO ')+dvN(range)+' TILES':'NORTH UP')
// the station's figures and lamps
put('sn_figs',cell('LISTENS AT',st+(st==1?' STOREY':' STOREYS')+' DOWN','','wide')+(slim?cell('RANGE','<small>LISTEN</small> '+dvN(lr)+' <small>&middot; PING</small> '+dvN(pr),'','wide'):cell('LISTEN RANGE',dvN(lr)+' <small>tiles</small>','','wide')+cell('PING RANGE',dvN(pr)+' <small>tiles</small>','','wide')));
put('sn_lamps',lampH(d.ping_ready?'PING READY':'PING RINGING',d.ping_ready?'green':'amber')+lampH(trip?'BREAKER TRIPPED':'BREAKER CLOSED',trip?'red':'green'));
// the contacts, nearest first as the station lists them, numbered as on the scope
for(i=0;i<con.length;i++){var c=con[i]||{},t=Math.max(1,Number(c.tiles)||0),lv=String(c.level||'level'),br=String(c.bearing||'');
h+='<div class="snr" title="'+esc(cap(c.what||''))+'"><span class="n">'+(i+1)+'</span><span class="sng '+(c.kind=='animal'?'a':'b')+'"></span><span class="t"><b>'+up(c.what||'contact')+'</b><small>'+up(br)+' &middot; '+dvN(t)+(t==1?' TILE':' TILES')+'</small></span><span class="l" title="'+(lv=='above'?'Above her':lv=='below'?'Below her':'At her depth')+'">'+(lv=='above'?'&#9650;'+(slim?'':' ABOVE'):lv=='below'?'&#9660;'+(slim?'':' BELOW'):slim?'=':'LEVEL')+'</span></div>';}
if(!con.length)h='<div class="snn">'+(why?'The board shows nothing.':!live?'Nothing swept yet.':ping?'The pulse comes back from nothing out to '+dvN(pr)+' tiles.':'Only the sea.')+'</div>';
vList('sn_list',h);put('sn_cn',con.length?String(con.length):'')
// the rock each way, in figures under the scope
h='';
for(i=0;i<8;i++){var v=es?Number(es[SND[i]])||0:0;h+='<div'+(i?'':' class="first"')+'><span class="k">'+SNS[i]+'</span>'+(!es?'<b class="dim sno">- -</b>':v>0?'<b class="'+(v<=3?'bad':'amb')+'">'+dvN(v)+'</b>':'<b class="ok sno">'+(slim?'CLR':'OPEN')+'</b>')+'</div>';}
put('sn_echo',h);put('sn_en',es?'TILES TO THE ROCK':why?'':'SHOWS ON A PING')
// the keys the board offers
h='';
for(i=0;i<cs.length;i++){var n=String(cs[i]);h+='<button id="snk'+i+'" class="'+(n=='Ping'||/^Reset/.test(n)?'stop':'')+(/^Reset/.test(n)||(cs.length%2&&i==cs.length-1)?' wide':'')+'" onclick="snOrd('+i+')" title="'+esc(n)+'">'+esc(n)+'</button>';}
put('sn_ctl',h);put('sn_note',cs.length?(slim?'':'<div class="hint">Everything in the water hears a ping.</div>'):'<div class="watch">No key is to hand just now.</div>');
// what stops the board, in place of the scope
e=$('sn_dark');e.className=why?'on':'';
put('sn_dark',why?'<div class="dvref red">'+esc(why)+'</div>':'');
// the canvas last, once its box has its size
if(!why)snScope(d,con,es,range,live);
}
// ---- REACTOR: the desk of any crewed reactor, its gauges drawn from the list it sends
var RPB=[['NORMAL','green','ok'],['ALARM','amber','amb'],['SCRAM','red','bad'],['BURN-OUT','red','bad']];
function rpOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='reactor'&&R.page=='REACTOR'&&i>=0&&i<cs.length)go('control',cs[i]);}
function rpIsNum(v){return typeof v=='number'&&!isNaN(v);}
function rpVal(g){var u=g.unit?' <small>'+esc(g.unit)+'</small>':'';return rpIsNum(g.value)?fig(g.value)+u:up(g.value)+u;}
// the band a core temperature stands in on the 0 to 100 scale every reactor reads on
// the marks the reactor sends with its gauge (full power, alarm, scram, burn), else the naval plant's
function rpMarks(g){var b=g&&g.bands instanceof Array?g.bands:null,dflt=[30,45,60,80],o=[],i;for(i=0;i<4;i++){var v=b?b[i]:dflt[i];o.push(v===null||v===undefined||isNaN(Number(v))?null:Number(v));}return o;}
function rpBand(t,m){m=m||[30,45,60,80];return m[3]!==null&&t>=m[3]?3:m[2]!==null&&t>=m[2]?2:m[1]!==null&&t>=m[1]?1:0;}
// a gauge with a ceiling as a bar, amber when it warns
function rpBar(g){
var mx=Number(g.max)||0,v=Number(g.value)||0,u=g.unit?String(g.unit):'',right=fig(v)+(u=='%'&&mx==100?' <small>%</small>':' <small>/ '+fig(mx)+(u?' '+esc(u):'')+'</small>');
return '<div class="gr"><span class="k">'+up(g.name)+'</span><span class="v'+(g.warn?' amb':'')+'">'+right+'</span></div><div class="bar tall rpb'+(g.warn?' wn':'')+'"><i style="width:'+pct(v/mx)+'%"></i></div>';
}
// the core temperature, large: its figure, the band it stands in and a bar with the bands marked
function rpTemp(g){
var mx=Number(g.max)||0,v=Number(g.value)||0,banded=mx==100,M=rpMarks(g),bd=banded?rpBand(v,M):(g.warn?1:0),B=banded?RPB[bd]:(g.warn?['HIGH','amber','amb']:RPB[0]),col=bd>=2?C.red:bd==1?C.amber:C.fg,p=pct(v/mx);
var h='<div class="rpf"><span class="rpv '+(bd?B[2]:'')+'">'+fig(v)+'<small>'+(g.unit?esc(g.unit):'')+(banded?'':' / '+fig(mx))+'</small></span>'+lampH(B[0],B[1])+'</div>';
if(banded){
// marks and bands where this reactor puts them; a band runs to the next mark or the top
var F=M[0],A=M[1],S=M[2],U=M[3],top=function(x){var j,n=100;for(j=0;j<4;j++)if(M[j]!==null&&M[j]>x&&M[j]<n)n=M[j];return n;},mk='',bs='',ln='',lb='',lo=A!==null?A:S!==null?S:U!==null?U:100;
if(F!==null){mk+='<span style="left:'+F+'%" class="ok">'+fig(F)+'</span>';ln+='<b class="g" style="left:'+F+'%"></b>';}
if(A!==null){mk+='<span style="left:'+A+'%">'+fig(A)+'</span>';bs+='<s class="a" style="left:'+A+'%;width:'+(top(A)-A)+'%"></s>';ln+='<b style="left:'+A+'%"></b>';lb+='<span style="left:'+((A+top(A))/2)+'%" class="amb">ALARM</span>';}
if(S!==null){mk+='<span style="left:'+S+'%">'+fig(S)+'</span>';bs+='<s class="s" style="left:'+S+'%;width:'+(top(S)-S)+'%"></s>';ln+='<b style="left:'+S+'%"></b>';lb+='<span style="left:'+((S+top(S))/2)+'%" class="bad">SCRAM</span>';}
if(U!==null&&U<100){mk+='<span style="left:'+U+'%">'+fig(U)+'</span>';bs+='<s class="b" style="left:'+U+'%;width:'+(100-U)+'%"></s>';ln+='<b style="left:'+U+'%"></b>';lb+='<span style="left:'+((U+100)/2)+'%" class="bad">BURN-OUT</span>';}
lb='<span style="left:'+(lo/2)+'%">NORMAL</span>'+lb;
h+='<div class="rpm">'+mk+'</div><div class="rpt">'+bs+'<i style="width:'+p+'%;background:'+col+'"></i>'+ln+'<u style="left:'+p+'%"></u></div><div class="rpm">'+lb+'</div>';}
else h+='<div class="rpt"><i style="width:'+p+'%;background:'+col+'"></i><u style="left:'+p+'%"></u></div>';
return h;
}
function rpReactor(d){
var h='',hc='',i,slim=dvSlim('p_reactor_REACTOR'),cs=d.controls||[],gs=d.gauges instanceof Array?d.gauges:[],why=d.refusal?String(d.refusal):'',trip=d.breaker=='tripped',dead=!!why||!known(d.state),st=String(d.state||''),tg=null,ws=[],bars=0;
// what stops the desk, in place of its gauges
$('rp_dead').className=dead?'on':'';$('rp_live').style.display=dead?'none':'';
put('rp_dead',dead?'<div class="sndt">NO READING</div>'+(why?'<div class="dvref red">'+esc(why)+'</div>':'')+'<div class="lamps">'+lampH(trip?'DESK BREAKER TRIPPED':'DESK BREAKER CLOSED',trip?'red':'green')+'</div>':'');
// how the reactor stands, large, and the desk's breaker beside it
var sc=st=='running'?'green':st=='scrammed'||st=='ruined'?'red':st=='shut down'?'off':'cyan';
var e=$('rp_state');e.className='an '+sc;e.innerHTML=up(d.reactor||'reactor')+'<b>'+up(st||'- -')+'</b>';
e=$('rp_brk');e.className='an fix r '+(trip?'red':'green');e.innerHTML='DESK BREAKER<b>'+(trip?'TRIPPED':'CLOSED')+'</b>';
// the core temperature has the large bar; the first gauge named for it with a figure and a ceiling
for(i=0;i<gs.length;i++){var g=gs[i]||{};if(!tg&&/temperature/i.test(String(g.name))&&rpIsNum(g.value)&&Number(g.max)>0){tg=g;continue;}
if(rpIsNum(g.value)&&Number(g.max)>0){h+=rpBar(g);bars++;}
else hc+=cell(up(g.name),rpVal(g),g.warn?'amb':'','wide');
if(g.warn)ws.push([cap(g.name)+': '+(rpIsNum(g.value)?fig(g.value):String(g.value))+(g.unit?' '+g.unit:'')+'.',C.amber,0,String(g.name).toUpperCase()]);}
$('rp_tsec').style.display=tg?'':'none';
if(tg){put('rp_temp',rpTemp(tg));put('rp_tname',up(tg.name));put('rp_tn',Number(tg.max)==100&&rpMarks(tg)[0]!==null?'GREEN MARK: FULL POWER':'');
var bd=Number(tg.max)==100?rpBand(Number(tg.value)||0,rpMarks(tg)):(tg.warn?1:0);
if(bd)ws.unshift([cap(tg.name)+': '+fig(tg.value)+(tg.unit?' '+tg.unit:'')+'.',bd>=2?C.red:C.amber,0,String(tg.name).toUpperCase()]);}
put('rp_gauges',h);put('rp_cells',hc);$('rp_cells').style.display=hc?'':'none';put('rp_gn',gs.length?String(gs.length-(tg?1:0)):'')
if(st=='scrammed')ws.unshift(['Scrammed: the rods are in.',C.red,0,'SCRAMMED']);
if(st=='ruined')ws.unshift(['The core is ruined.',C.red,0,'RUINED']);
$('rp_wsec').style.display=dead?'none':'';
asWarns('rp_warns','rp_wn',ws,ws.length,0);
// gauges too many for the desk close up
var gsec=$('rp_gsec');gsec.className='sec fill secf';if(gsec.scrollHeight>gsec.clientHeight+1||$('rp_gin').scrollHeight>$('rp_gin').clientHeight+1)gsec.className='sec fill secf rpc';
// the keys the desk offers: the scram across the foot, guarded in red
h='';
for(i=0;i<cs.length;i++){var n=String(cs[i]),big=n=='Scram',odd=!big&&((cs.length-(has(cs,'Scram')?1:0))%2)&&i==cs.length-(has(cs,'Scram')?2:1);
h+='<button id="rpk'+i+'" class="'+(big?'rps':/^Reset/.test(n)?'stop':'')+(odd?' wide':'')+'" onclick="rpOrd('+i+')" title="'+esc(n)+'">'+(big?'SCRAM':esc(n))+'</button>';}
put('rp_ctl',h);put('rp_kn',cs.length?String(cs.length):'')
put('rp_note',cs.length?'':'<div class="watch">No key is to hand just now.</div>');
}
mfdMountHtml("<div class='pg' id='p_hull_HELM'><div style='display:flex;height:100%'>\n<div class='col' id='h_left'>\n<div class='sec'><h2>TELEGRAPH <span id='h_best'></span></h2><div class='in'><div id='h_tel'></div></div></div>\n<div class='sec'><h2>LAMPS</h2><div class='in' style='padding-bottom:1px'><div class='lamps' id='h_lamps'></div></div></div>\n<div class='sec fill' style='display:flex;flex-direction:column'><h2>DRIVES <span id='h_dn'></span></h2><div class='in' id='h_drives' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>\n</div>\n<div class='col' id='h_mid'>\n<div class='sec'><h2>HEADING <span id='h_hd'></span></h2><div class='in' style='padding:2px 6px'><div id='h_way'><canvas id='rose' width='232' height='204'></canvas><div id='h_gauges'></div></div></div></div>\n<div class='sec'><h2>WIND AND SAIL</h2><div class='in'><div class='g' id='h_wind'></div></div></div>\n<div class='sec' id='h_linesec'><h2>THE LINE <span id='h_ln'></span></h2><div class='in'><div class='g' id='h_line'></div></div></div>\n<div class='sec fill'><h2>AHEAD <span id='h_lk'></span></h2><div class='in' id='h_ahead'></div></div>\n</div>\n<div class='col' id='h_right'>\n<div class='sec'><h2>NOTICES <span id='h_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='h_warns'></div></div></div>\n<div class='sec fill'><h2>ORDERS <span id='h_os'></span></h2><div class='in'><div id='hctl'></div><div id='hkhelp'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_hull_HULL'><div style='display:flex;height:100%'>\n<div class='col' id='u_left'>\n<div class='band' id='u_alert'></div>\n<div class='sec'><h2>BILGE <span id='u_depth'></span></h2><div class='in'><div id='u_bilge'></div></div></div>\n<div class='sec'><h2>PLANKING AND PUMPS</h2><div class='in'><div class='g' id='u_dmg'></div></div></div>\n<div class='sec fill'><h2>WHAT HOLDS HER</h2><div class='in txt' id='u_anchor'></div></div>\n</div>\n<div class='col' id='u_right'>\n<div class='sec'><h2>COMPARTMENTS <span id='u_bn'></span></h2><div id='u_baybox'><canvas id='bays' width='10' height='10'></canvas></div></div>\n<div id='u_low'>\n<div class='sec fill' id='u_build'><h2>HER BUILD</h2><div class='in'><div class='g' id='u_fig'></div><div class='txt dim' id='u_arm' style='padding:4px 2px 0 2px'></div></div></div>\n<div class='sec fill' id='u_notesec'><h2>NOTES <span id='u_nn'></span></h2><div class='in' id='u_notes'></div></div>\n</div></div></div></div>\n<div class='pg' id='p_hull_WATCH'><div style='display:flex;height:100%'>\n<div class='col' id='w_left'><div class='sec fill' style='display:flex;flex-direction:column'><h2>ABOARD <span id='w_n'></span></h2><div class='in' id='w_crew' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div></div>\n<div class='col' id='w_right'>\n<div class='sec'><h2>LOOKOUT</h2><div class='in' style='padding-bottom:3px'><div class='lamps' id='w_lamps'></div><div id='w_who'></div></div></div>\n<div class='sec'><h2>AHEAD</h2><div class='in' id='w_ahead'></div></div>\n<div class='sec'><h2>STATIONS <span>hands</span></h2><div class='in' id='w_st'></div></div>\n<div class='sec fill'><h2>THE WORK OF THE SHIP</h2><div class='in txt' id='w_duty'></div></div>\n</div></div></div>\n<div class='pg' id='p_hull_CHART'><div style='display:flex;height:100%'>\n<div id='c_box'><canvas id='plot' width='10' height='10'></canvas></div>\n<div class='col' id='c_side'>\n<div class='sec'><h2>POSITION <span id='c_sq'></span></h2><div class='in'><div class='g' id='c_pos'></div></div></div>\n<div class='sec' id='c_linesec'><h2>THE LINE <span id='c_ln'></span></h2><div class='in'><div class='g' id='c_line'></div><div id='c_legs'></div></div></div>\n<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>CONTACTS <span>tiles</span></h2><div class='in lst' id='c_con'></div></div>\n<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>HARBOURS AND CHANNELS <span>tiles</span></h2><div class='in lst' id='c_har'></div></div>\n<div class='sec' style='margin-bottom:0'><h2>ORDERS</h2><div class='in'><div id='cctl'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_hull_DIVE'><div style='display:flex;height:100%'>\n<div class='col vc first'><div class='sec fill secf'><h2>DEPTH <span id='dv_rt'></span></h2><div class='cvbox' id='dv_colbox'><canvas id='dv_col' width='10' height='10'></canvas></div></div></div>\n<div class='col vc wide'>\n<div class='band' id='dv_state'></div>\n<div class='sec'><h2>AIR BANK <span id='dv_an'></span></h2><div class='in' style='padding-bottom:1px' id='dv_air'></div></div>\n<div class='sec'><h2>BALLAST TRIM <span id='dv_bn'></span></h2><div class='in' style='padding-bottom:1px' id='dv_trim'></div></div>\n<div class='sec fill'><h2>BILGE <span id='dv_fn'></span></h2><div class='in' style='padding-bottom:1px' id='dv_bilge'></div></div>\n</div>\n<div class='col vc'>\n<div class='sec'><h2>DIVING BOARD <span id='dv_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='dv_ref'></div><div id='dv_warns'></div></div></div>\n<div class='sec'><h2>COMPARTMENTS <span id='dv_rn'></span></h2><div class='in' style='padding-bottom:2px' id='dv_rooms'></div></div>\n<div class='sec' id='dv_psec'><h2>HULL PLATING <span id='dv_pn'></span></h2><div class='in' style='padding-bottom:1px' id='dv_plate'></div></div>\n<div class='sec fill' id='dv_osec'><h2>STATION <span id='dv_sn'></span></h2><div class='in' style='padding-bottom:1px'><div class='lamps' id='dv_lamps'></div><div class='pad' id='dv_ctl'></div><div id='dv_note'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_submersible_DIVE'><div style='display:flex;height:100%'>\n<div class='col vc first'>\n<div class='anrow'><div class='an' id='sbm_state'></div></div>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>DEPTH <span id='sbm_rt'></span></h2><div class='cvbox' id='sbm_colbox'><canvas id='sbm_col' width='10' height='10'></canvas></div></div>\n<div class='sec' style='margin-bottom:0'><h2>SEATS <span id='sbm_cn'></span></h2><div class='in' style='padding-bottom:1px' id='sbm_crew'></div></div>\n</div>\n<div class='col vc wide'>\n<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>SONAR <span id='sbm_sn'></span></h2><div class='cvbox' id='sbm_rosebox'><canvas id='sbm_rose' width='10' height='10'></canvas></div><div class='in' style='flex:0 0 auto'><div class='fts' id='sbm_echo' style='margin-top:0'></div></div></div>\n<div class='sec' style='margin-bottom:0'><h2>CABIN AIR <span id='sbm_an'></span></h2><div class='in' style='padding-bottom:0'><div id='sbm_air'></div><div class='lamps' id='sbm_lamps'></div></div></div>\n</div>\n<div class='col vc'>\n<div class='sec'><h2>GAUGES <span id='sbm_gn'></span></h2><div class='in' style='padding-bottom:0' id='sbm_gauges'></div></div>\n<div class='sec'><h2>NOTICES <span id='sbm_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='sbm_ref'></div><div id='sbm_warns'></div></div></div>\n<div class='sec fill' id='sbm_osec'><h2>CONTROLS <span id='sbm_who'></span></h2><div class='in' style='padding-bottom:1px'><div class='pad' id='sbm_ctl'></div><div id='sbm_note'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_hull_SONAR'><div style='display:flex;height:100%'>\n<div class='col vc first' id='sn_scope'><div class='sec fill secf'><h2>SONAR <span id='sn_sh'></span></h2><div class='cvbox' id='sn_box'><canvas id='sn_cv' width='10' height='10'></canvas><div id='sn_dark'></div></div><h2>ROCK AND BOTTOM <span id='sn_en'></span></h2><div class='sne' id='sn_echo'></div></div></div>\n<div class='col vc'>\n<div class='anrow'><div class='an' id='sn_mode'></div></div>\n<div class='sec'><h2>STATION</h2><div class='in' style='padding-bottom:1px'><div class='g' id='sn_figs'></div><div class='lamps' id='sn_lamps' style='margin-top:4px'></div></div></div>\n<div class='sec secf'><h2>CONTACTS <span id='sn_cn'></span></h2><div class='in scr' style='padding-top:2px' id='sn_list'></div></div>\n<div class='sec' id='sn_ksec'><h2>KEYS</h2><div class='in' style='padding-bottom:1px'><div class='pad' id='sn_ctl'></div><div id='sn_note'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_reactor_REACTOR'><div style='display:flex;height:100%'>\n<div class='col vc first' id='rp_main'>\n<div id='rp_dead'></div>\n<div class='col' id='rp_live'>\n<div class='anrow'><div class='an' id='rp_state'></div><div class='an fix r' id='rp_brk'></div></div>\n<div class='sec' id='rp_tsec'><h2><span id='rp_tn'></span><b id='rp_tname' style='font-weight:normal'></b></h2><div class='in' style='padding-bottom:3px' id='rp_temp'></div></div>\n<div class='sec fill secf' id='rp_gsec'><h2>GAUGES <span id='rp_gn'></span></h2><div class='in scr' id='rp_gin' style='padding-bottom:1px'><div id='rp_gauges'></div><div class='g' id='rp_cells'></div></div></div>\n</div></div>\n<div class='col vc'>\n<div class='sec' id='rp_wsec'><h2>NOTICES <span id='rp_wn'></span></h2><div class='in' style='padding-bottom:2px' id='rp_warns'></div></div>\n<div class='sec fill'><h2>DESK KEYS <span id='rp_kn'></span></h2><div class='in' style='padding-bottom:1px'><div class='pad rpk' id='rp_ctl'></div><div id='rp_note'></div></div></div>\n</div></div></div>");
mfdRegister({'hull/HELM':helm,'hull/HULL':hullPage,'hull/WATCH':watch,'hull/CHART':chart,'hull/DIVE':dvHull,'submersible/DIVE':sbDive,'hull/SONAR':snSonar,'reactor/REACTOR':rpReactor});
