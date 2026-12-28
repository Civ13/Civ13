// MFD core shell, helpers, router, and client-ready handshake (ES5).
var REF=DATA.REF||'';var R=DATA.FIRST||{};var SAID='',saidAt=0,DONE=false,keysSig='',SHOWN='',MFD_BOOTED=false;
var PAGES={};var MFD_HTML=[];
function mfdMountHtml(h){MFD_HTML.push(h);}
function mfdRegister(m){var k;for(k in m)if(Object.prototype.hasOwnProperty.call(m,k))PAGES[k]=m[k];}
var PUT={};
function put(id,h){var e=$(id);if(!e||PUT[id]===h)return;PUT[id]=h;e.innerHTML=h;}
function up(t){return esc(t===null||t===undefined?'':t).toUpperCase();}
function has(a,w){for(var i=0;a&&i<a.length;i++)if(a[i]==w)return true;return false;}
function thou(n){return String(Math.round(Number(n)||0)).replace(/\B(?=(\d{3})+$)/g,' ');}
function own(o,k){return Object.prototype.hasOwnProperty.call(o,k)?o[k]:undefined;}
function tag(t,col){return '<span class="tag" style="color:'+col+'">'+up(t)+'</span>';}
function vList(id,h){var e=$(id),s=e.scrollTop;put(id,h);if(s&&e.scrollTop!=s)e.scrollTop=s;}
var C={bg:'#03070a',grid:'#0e2a33',ring:'#1c4a55',mid:'#2a7f8f',dim:'#4f8f9a',fg:'#9fe8f0',hot:'#e6fdff',amber:'#ffb53d',red:'#ff5d4a',green:'#7be495',bed:'#0d2630',stub:'#4d93a1'};
var FONT='Consolas,\'Lucida Console\',\'Courier New\',monospace';
function $(i){return document.getElementById(i);}
function esc(t){return String(t).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;').replace(/'/g,'&#39;');}
function num(n,d){n=Number(n);if(isNaN(n))return '-';return n.toFixed(d||0);}
function pct(n){return Math.round(Math.max(0,Math.min(1,Number(n)||0))*100);}
function go(order,v){location.href='byond://?src='+REF+';mfd='+order+';p='+encodeURIComponent(R.page||'')+(R.ctx?';t='+encodeURIComponent(R.ctx.t):'')+(v===undefined||v===null||v===''?'':';v='+encodeURIComponent(v));}
function mfdData(j){try{R=JSON.parse(j)||{};}catch(e){return;}render();}
function mfdSay(t){if(!t&&DONE)return;DONE=false;SAID=String(t||'');saidAt=new Date().getTime();bSaid(SAID);status();}
// an order that worked: the empty mfdSay that follows it leaves it standing
function mfdDone(t){mfdSay(t);DONE=!!SAID;status();}
function flash(id){var e=$(id);if(!e)return;e.className+=' hit';setTimeout(function(){e.className=e.className.replace(' hit','');},120);}
function colour(c,or){return /^#[0-9a-fA-F]{3,8}$/.test(String(c))?c:or;}

// ---- the frame
function frame(){
var ps=R.pages||[],i,h='',other=R.slot==1?2:1,kb=$('keys'),cx=R.ctx,sig=ps.join('|')+'#'+R.page+'#'+R.other+'#'+R.slot+(cx?'#ctx'+(cx.status?1:0)+(cx.pinned?1:0):'')+'#'+kb.clientWidth;
// the context display names what it follows where the others give their number
put('slot',cx?'CONTEXT &middot; <i'+(cx.pinned?' class="pin"':'')+'>'+esc(cx.where||'')+'</i>':'MFD '+(R.slot||1)+'/'+(R.slots||2))
put('title',esc(R.title||'').toUpperCase())
put('pname',esc(R.page||''))
if(sig==keysSig)return;keysSig=sig;
for(i=0;i<ps.length;i++)h+='<div class="sk'+(ps[i]==R.page?' cur':'')+'" onclick="turn('+i+')"><small>'+(i+1)+'</small>'+esc(ps[i])+'</div>';
h+='<div id="kfill"></div><div id="brand">MULTI-FUNCTION DISPLAY</div>';
// the context display has no second window: its own two keys stand there, STATUS and PIN
if(cx)h+='<div class="sk'+(cx.status?' cur':'')+'" onclick="go(\'status\')" title="Show your own status pages, or go back to following what you work: the backquote key"><small>&#96;</small>STATUS</div><div class="sk'+(cx.pinned?' cur':'')+'" style="margin-right:0" onclick="go(\'pin\')" title="'+(cx.pinned?'Let the display follow you again: P':'Keep the display on what it shows now while you move on: P')+'"><small>P</small>'+(cx.pinned?'PINNED':'PIN')+'</div>';
else if((R.slots||2)>1)h+=R.other?'<div class="sk off" style="margin-right:0">MFD '+other+' IS OPEN</div>':'<div class="sk" style="margin-right:0" onclick="go(\'other\')" title="Open a second display window">OPEN MFD '+other+'</div>';
// when they would run off the bar, as five pages do in a narrow window, the keys close up
kb.className='';kb.innerHTML=h;if(kb.scrollWidth>kb.clientWidth)kb.className='tight';
}
function turn(i){var ps=R.pages||[];if(i>=0&&i<ps.length&&ps[i]!=R.page)go('page',ps[i]);}
function status(){
var now=new Date().getTime(),e=$('status');
if(SAID&&now-saidAt<5000){e.className=DONE?'say done':'say';put('status',esc(SAID));return;}
SAID='';DONE=false;e.className='';
var d=R.d||{},t='',key=(R.kind||'')+'/'+R.page;
if(key=='train/DRIVE')t=d.summary||'';
else if(key=='train/LINE')t='The track ahead the way the reverser is set, the train at the foot of the scope. The bright run from the train is where it would stop if the brake went on now.';
else if(key=='train/STOP')t='The last tiles up to the stop chosen on the right, the train at the foot of the strip. The bright run from the train is what the brake needs if it goes on now: keep it short of the mark.';
else if(key=='train/TRAIN')t='The train from the front, as the guard\'s journal lists it. It is only to read: nothing is worked from this page.'+(d.tail?' '+d.tail:'');
else if(key=='hull/HELM')t=d.summary||'';
else if(key=='hull/HULL')t='The water in her bilge against what she holds, with the mark where she goes awash. Her compartments are drawn in profile, the bow to the left, with the water standing in each.';
else if(key=='hull/WATCH')t='Everyone aboard and where they stand. A lookout stands in her bow, clear of the helm and the oars, and calls what lies on her course.';
else if(key=='hull/CHART')t=(d.voyage?d.voyage+'. ':'')+(d.horizon||(d.lays?'Click the chart to lay a line there. ':'')+(d.relative?'Her bow':'North')+' is up. The dashed square is as far as her lookout sees; whatever lies beyond the plot is pinned to its edge.');
else if(key=='aircraft/FLIGHT')t='The tape reads her height against the ground under her, the highest ground ahead, the height she is set to hold and her ceiling.'+(d.heli?'':' In the air she stalls under gear '+fig(d.stall)+'; she lands at gear '+fig(d.land)+' or under.');
else if(key=='aircraft/ILS')t='The needles show where the beam and the glide path lie from her: fly toward them. Each dot is a tile off the centreline or a level off the path.';
else if(key=='aircraft/AUTO')t=d.pick&&d.pick.summary?d.pick.summary:'The land from above, north up: her, the runways with the way each is landed on, and the edge or runway the plan flies for. Pick a runway to reckon the trip, then set the plan.';
else if(key=='aircraft/TRAFFIC')t='North up. Diamonds answer her transponder and show levels above or below her; rings are seen only by ground radar. The warning starts inside the dashed square.';
else if(key=='aircraft/WEAPONS')t=d.sight?'The red ring on the ground is where the next bomb lands. Click the ground with the control column to mark a target for a guided bomb.':'Bombs land ahead of her, further the higher and faster she flies. A bombsight shows where. Click the ground with the control column to mark a target for a guided bomb.';
else if(key=='vehicle/DRIVE')t='Speed against the top gear\'s, the gear that is in, and the fuel in litres with how far it takes the vehicle in top gear. A tile is a metre.';
else if(key=='vehicle/HULL')t='The vehicle from above, nose up. Each side shows its worst plate and each wheel or track is drawn where it runs: green is good, amber worn, red critical, a dashed outline gone.';
else if(key=='vehicle/GUN')t=!d.turret?'This seat has no turret to report on.':'The hull is drawn nose up and the gun lies where it bears from the nose; N on the rim is north. The range is in tiles, a metre each.';
else if(key=='vehicle/CREW')t='A lamp for each station, the vehicle from above, nose up, with the gun where it bears, and what is left to run on.';
else if(key=='vehicle/STORES')t='Every crate, locker, hold and barrel aboard with its weight and what it holds, and what lies loose on the deck. A locked store shows only its weight.';
else if(key=='airship/HELM')t=d.summary||'';
else if(key=='airship/GAS')t='Her gas cells from above, the bow up, each where it hangs from the helm, its gas standing in it from the foot. She sinks with her lift under her load and falls with it under half.';
else if(key=='hull/DIVE')t='She dives with her tanks trimming every tile of her hull, sealed, patched and pumped dry. Blowing her tanks to surface takes a breath of air for every tile of hull.';
else if(key=='hull/SONAR')t='North is up and the boat is in the middle. A diamond is a boat, a disc an animal. A dart over or under a mark means it lies above or below her.';
else if(key=='reactor/REACTOR')t='The core temperature bar is marked where the alarm sounds, where the rods drop in and where the core burns out, as this reactor sets them. The green mark, where there is one, is full power.';
else if(key=='submersible/DIVE')t='The rose is the last sonar ping, north up: each beam runs out to the rock it met, or to the rim over open water. A hull under half its strength is rated a zone shallower.';
else if(R.kind=='building'&&key.indexOf('building/')==0)t=bSay(d);
else if(key=='room/ROOM')t=roomSay(d);
else if(key=='travel/TRAVEL')t=travelSay(d);
else if(key=='home/HOME')t='What runs in a safehouse goes on running while anyone who lives there is online, and nothing in it is restocked. It keeps nobody out: fit locks for that.';
else if(key=='work/WORK')t=workSay(d);
else if(key=='spacecraft/DOCK')t=dockSay(d);
else if(key=='spacecraft/TRAFFIC')t='North up, in metres. Diamonds answer her transponder, rings are seen by radar alone, and the line from each is where it goes in five seconds. Amber and red mark what is on a path that meets hers.';
else if(R.kind=='evidence'&&key.indexOf('evidence/')==0)t=evSay(d);
else if(key=='grid/GRID')t=gridSay(d);
else if(R.kind=='personal'&&typeof own(PSTAT,String(R.page))=='function')t=PSTAT[R.page](d);
put('status',esc(t));
}
function render(){
var key=(R.kind||'')+'/'+R.page,id=!R.page?'NONE':PAGES.hasOwnProperty(key)?key:'GEN',k;
for(k in PAGES)if(PAGES.hasOwnProperty(k))$('p_'+k.replace('/','_')).style.display=k==id?'block':'none';
$('p_GEN').style.display=id=='GEN'?'block':'none';$('p_NONE').style.display=id=='NONE'?'block':'none';
SHOWN=id;frame();
try{if(id=='GEN')generic(R.d||{});else if(id!='NONE')PAGES[id](R.d||{});}catch(e){}
status();
}

// ---- any page without a renderer of its own: names and values
function word(v){if(v===null||v===undefined)return '-';if(v===true)return 'YES';if(v===false)return 'NO';return String(v);}
function plain(v){return v===null||typeof v!='object';}
function flat(o,pre,out){
var k,v,i,all;
for(k in o){if(!Object.prototype.hasOwnProperty.call(o,k))continue;v=o[k];
var name=(o instanceof Array)?pre+'['+(Number(k)+1)+']':(pre?pre+'.':'')+k;
if(plain(v)){out.push([name,word(v)]);continue;}
if(v instanceof Array){all=true;for(i=0;i<v.length;i++)if(!plain(v[i]))all=false;
if(all){out.push([name,v.length?v.join(', '):'-']);continue;}
if(v.length>12){flat(v.slice(0,12),name,out);out.push([name,'... '+(v.length-12)+' more']);continue;}}
flat(v,name,out);}
}
function generic(d){
var rows=[],i,c,h='',box=$('p_GEN'),per=Math.max(4,Math.floor((box.clientHeight-10)/20)),cols=2;
flat(d,'',rows);
if(rows.length>per*2)cols=3;
if(!rows.length){put('gen','<div class="dim" style="padding:6px">This page reads nothing just now.</div>');return;}
var cap=per*cols,more=rows.length-cap;if(more>0)rows=rows.slice(0,cap-1);
for(c=0;c<cols;c++){h+='<div class="gcol'+(c==cols-1?' last':'')+'">';
for(i=c*per;i<Math.min(rows.length,(c+1)*per);i++)h+='<div class="gt"><span class="gk" title="'+esc(rows[i][0])+'">'+esc(rows[i][0].replace(/_/g,' ')).toUpperCase()+'</span><span class="gv" title="'+esc(rows[i][1])+'">'+esc(rows[i][1])+'</span></div>';
if(c==cols-1&&more>0)h+='<div class="gt"><span class="gk">...</span><span class="gv dim">'+(more+1)+' more not shown</span></div>';
h+='</div>';}
put('gen',h)
}
document.onkeydown=function(e){e=e||window.event;var t=e.target||e.srcElement;if(t&&(t.tagName=='INPUT'||t.tagName=='TEXTAREA'))return;
if(e.ctrlKey||e.altKey||e.metaKey)return;
var k=e.keyCode,ps=R.pages||[],i,n=k>=49&&k<=57?k-48:k>=97&&k<=105?k-96:0,used=false;
if(n&&n<=ps.length){if(!e.repeat)turn(n-1);used=true;}
// the context display's own two keys, clear of every page's keyboard: backquote is STATUS, P is PIN
else if(R.ctx&&(k==192||k==80)){used=true;if(!e.repeat)go(k==80?'pin':'status');}
else if(R.kind=='train'&&(SHOWN=='train/DRIVE'||SHOWN=='train/STOP')){for(i=0;i<KEYS.length;i++)if(KEYS[i][0]==k){used=true;var c=ctlIndex(KEYS[i][1]);if(c>=0&&!e.repeat){go('control',KEYS[i][1]);flash((SHOWN=='train/STOP'?'sb':'cb')+c);}break;}}
else if(R.kind=='hull'&&SHOWN=='hull/HELM'){var o=helmOrder(k);if(o!==null){used=true;var hc=o?hasCtl(o):-1;if(hc>=0&&!e.repeat){go('control',o);flash('hb'+hc);}}}
else if(R.kind=='hull'&&SHOWN=='hull/CHART'&&k==66){used=true;var bc=hasCtl('Make for a berth');if(bc>=0&&!e.repeat){go('control','Make for a berth');flash('cb_h'+bc);}}
else if(R.kind=='airship'&&SHOWN=='airship/HELM'){var ao=asKey(k);if(ao!==null){used=true;var ai=ao?hasCtl(ao):-1;if(ai>=0&&!e.repeat){go('control',ao);for(i=0;i<4;i++)if(TEL[i]==ao)flash('ast'+i);flash('ask'+ai);}}}
else if(R.kind=='aircraft'&&SHOWN=='aircraft/FLIGHT'){for(i=0;i<FKEYS.length;i++)if(FKEYS[i][0]==k){used=true;if(R.d&&R.d.pilot&&!e.repeat){fly(FKEYS[i][1]);flash('fk_'+FKEYS[i][1]);}break;}}
else if(R.kind=='train'&&SHOWN=='train/TRAIN'&&(k==37||k==39)){used=true;tpage(TPG+(k==39?1:-1));}
else if(R.kind=='building'&&SHOWN.indexOf('building/')==0){var bo=k==33||k==38?'up':k==34||k==40?'down':k==36?'here':k==84?'trace':k==68?'designer':'';if(bo){used=true;if(!e.repeat){bGo(bo);flash('bp_'+bo);}}
else if((k==67||k==80)&&BLD.sel&&BLD.E&&bFishable(BLD.page,bch(BLD.E.p,BLD.sel[0],BLD.sel[1]))){used=true;if(!e.repeat)bFish(k==67?'fish_cable':'fish_pipe');}}
else if(R.kind=='room'&&SHOWN=='room/ROOM'&&(k==76||k==66||(k==72&&R.d&&R.d.home))){used=true;if(!e.repeat)rmKey(k==76?'around':k==66?'plan':'home');}
else if(R.kind=='home'&&SHOWN=='home/HOME'&&(k==67||k==71)){used=true;if(!e.repeat){if(k==67)hmClaim();else hmGo();}}
else if(R.kind=='travel'&&SHOWN=='travel/TRAVEL'&&(k==88||k==70||k==82)){used=true;if(!e.repeat){if(k==88)tvStop();else if(k==70)tvForget();else tvRemember();}}
else if(R.kind=='work'&&SHOWN=='work/WORK'&&k==79){used=true;if(!e.repeat)wkOpen();}
else if(R.kind=='spacecraft'&&SHOWN=='spacecraft/DOCK'&&k==79){used=true;if(!e.repeat)dkOpen();}
else if(R.kind=='spacecraft'&&(SHOWN=='spacecraft/DOCK'||SHOWN=='spacecraft/TRAFFIC')&&k==65){used=true;if(!e.repeat)xtAuto();}
else if(R.kind=='evidence'&&SHOWN.indexOf('evidence/')==0){if(evKey(k,!!e.repeat))used=true;}
if(!used)return;
if(e.preventDefault)e.preventDefault();return false;};
window.onresize=function(){render();};
setInterval(function(){if(SAID&&new Date().getTime()-saidAt>=5000)status();},500);
function mfdBoot(){
if(MFD_BOOTED)return;MFD_BOOTED=true;
var v=$('view');
if(v)v.innerHTML=MFD_HTML.join('\n')+"\n<div class='pg' id='p_GEN'><div id='gen'></div></div>\n<div class='pg' id='p_NONE'><div id='none'>NO PAGE TO SHOW</div></div>";
MFD_HTML=[];
render();
if(typeof MFD_V2!='undefined'&&MFD_V2&&REF){location.href='byond://?src='+REF+';mfd=mfd_ready';}
}
