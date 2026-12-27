// ---- a character's own pages (personal_mfd.dm): HEALTH, NEEDS, GEAR, CONDITIONS
// A panel is rewritten only when what it shows changes: the readings come
// twice a second, and a click or a scrolled list must outlast them.
var ORANGE='#ff9a3d';
var GC=[C.mid,C.green,'#ffe066',ORANGE,C.red],GW=['UNHURT','LIGHT','HURT','BAD','GRAVE'];
// the doll faces the viewer: its right side is on the left of the screen
var DOLL={head:[78,0,44,42],chest:[62,46,76,78],groin:[62,128,76,40],r_arm:[32,46,26,84],l_arm:[142,46,26,84],r_hand:[26,134,32,28],l_hand:[142,134,32,28],r_leg:[62,172,36,100],l_leg:[102,172,36,100],r_foot:[50,276,48,22],l_foot:[102,276,48,22]};
var FEEL={none:'ok',fine:'ok',numbed:'dim',sore:'',aching:'amb',pain:'amb','light-headed':'amb','short of breath':'amb','sick all over':'amb','severe pain':'bad',agony:'bad',faint:'bad',fading:'bad',gasping:'bad','very sick':'bad'};
var FEELC={ok:C.green,dim:C.dim,amb:C.amber,bad:C.red};
function feel(w){return own(FEEL,String(w))||'';}
function markC(m){m=String(m);return /^(bleeding|broken|necrotic|useless)$/.test(m)?C.red:/^(dislocated|deep ache)/.test(m)?C.amber:m=='splinted'?C.fg:m=='bandaged'?C.green:'#8d979c';}
function limbsHurt(d){var ls=d.limbs||[],i,n=0;for(i=0;i<ls.length;i++)if(ls[i].missing||ls[i].grade>0)n++;return n;}

// ---- HEALTH
function health(d){
var ls=d.limbs||[],i,j,h='',dh='',L,g,ms,col,p,any,hurt=limbsHurt(d);
for(i=0;i<ls.length;i++){L=ls[i];g=Math.max(0,Math.min(4,Math.round(Number(L.grade)||0)));ms=L.marks||[];col=GC[g];
p=own(DOLL,String(L.part));
if(p){var box='left:'+Math.round(p[0]*1.2-20)+'px;top:'+Math.round(p[1]*1.2)+'px;width:'+Math.round(p[2]*1.2-2)+'px;height:'+Math.round(p[3]*1.2-2)+'px';
if(L.missing)dh+='<div class="dp gone" style="'+box+'" title="'+esc(L.name)+': missing"></div>';
else dh+='<div class="dp" style="'+box+';border-color:'+col+(g?';background:'+col:'')+'" title="'+esc(L.name)+': '+GW[g].toLowerCase()+'">'+(has(ms,'bleeding')?'<b>&bull;</b>':'')+(has(ms,'broken')?'<b class="bk">&times;</b>':'')+'</div>';}
h+='<div class="hl"><div class="hn"><div class="hname">'+up(L.name)+'</div><div class="hg" style="color:'+(L.missing?C.red:g?col:C.dim)+'">';
if(L.missing)h+='GONE';
else{for(j=1;j<=4;j++)h+='<i class="pip"'+(j<=g?' style="background:'+col+'"':'')+'></i>';h+=' '+GW[g];}
h+='</div></div><div class="hm">';any=false;
if(L.missing){h+=tag('missing',C.red);any=true;}
else{if(L.pain){h+='<span class="tag" style="border-color:transparent;padding-left:0;color:'+(FEELC[feel(L.pain)]||C.hot)+'">'+up(L.pain)+'</span>';any=true;}
for(j=0;j<ms.length;j++){h+=tag(ms[j],markC(ms[j]));any=true;}}
if(!any)h+='<span class="tag" style="border-color:transparent;padding-left:0;color:#35626c">NOTHING TO NOTE</span>';
h+='</div></div>';}
put('h_doll','<span class="dside" style="left:0">RIGHT</span><span class="dside" style="right:0">LEFT</span>'+dh);
if(!PUT.h_key){h_key();}
put('h_limbs',h||'<div class="dim" style="padding:6px 2px">No limbs to read.</div>');
put('h_hurt',hurt?hurt+' HURT':'SOUND');
put('h_ln',d.bleeding?d.bleeding+' BLEEDING':'');
// the body as a whole
var bl=Number(d.bleeding)||0;
h=cell('PAIN',up(d.pain||'-'),feel(d.pain),'wide')+cell('BLOOD',up(d.blood||'-'),feel(d.blood),'wide')+cell('BREATH',up(d.breath||'-'),feel(d.breath),'wide')+cell('SICKNESS',up(d.sick||'-'),feel(d.sick),'wide');
h+=cell('BLEEDING',bl?bl+' <small>'+(bl>1?'PLACES':'PLACE')+'</small>':'NO',bl?'bad':'ok','wide');
put('h_vit',h);
var st=d.stamina;
put('h_sta',st===undefined||st===null?'<div class="dim" style="padding-bottom:6px">No reading.</div>':bar('STAMINA',st/100,Math.round(st)+' <small>%</small>',[[0.25,0]],0.25));
var t=Math.max(-4,Math.min(4,Math.round(Number(d.temp)||0))),a=Math.abs(t),tc=a==0?C.green:a==1?C.fg:a==2?C.amber:C.red;
h='<div id="h_temp">';
for(i=-4;i<=4;i++){var lit=i==t,mid=(t<0&&i>t&&i<0)||(t>0&&i<t&&i>0);
h+='<div class="tc'+(i==0?' z':'')+(i==4?' last':'')+'" style="'+(lit?'background:'+tc+';border-color:'+tc+';color:#04090c':mid?'border-color:'+tc+';color:'+tc:'')+'">'+(i>0?'+':'')+i+'</div>';}
h+='</div><div class="gr"><span class="k">COLD</span><span class="v" style="color:'+tc+'">'+up(d.temp_word||'')+'</span><span class="k">HOT</span></div>';
put('h_warm',h);
}
function h_key(){
var i,h='';
for(i=0;i<5;i++)h+='<div class="ky"><i style="border-color:'+GC[i]+(i?';background:'+GC[i]:'')+'"></i>'+GW[i]+'</div>';
h+='<div class="ky"><i style="border:1px dashed #4f8f9a"></i>GONE</div><div class="ky"><b>&bull;</b>BLEEDING</div><div class="ky"><b class="bk">&times;</b>BROKEN</div>';
put('h_key',h);
}
function healthSay(d){
var n=limbsHurt(d),bl=Number(d.bleeding)||0,t=n?n+' of '+(d.limbs||[]).length+' parts hurt':'No part of you is hurt';
t+=bl?', '+bl+' bleeding. ':'. ';
t+='Pain: '+(d.pain||'-')+'. ';
if(d.stamina!==undefined&&d.stamina!==null)t+='Stamina '+Math.round(d.stamina)+'%. ';
t+='Warmth: '+(d.temp_word||'-')+'. Blood: '+(d.blood||'-')+'. Breath: '+(d.breath||'-')+'.';
if(d.sick&&d.sick!='fine')t+=' Feeling '+d.sick+'.';
return t;
}

// ---- NEEDS
function marked(share,col,marks,tall){
var i,h='<div class="bar'+(tall?' tall':'')+'"><i style="width:'+pct(share)+'%;background:'+col+'"></i>',l='';
for(i=0;marks&&i<marks.length;i++){h+='<b style="left:'+(marks[i][0]*100)+'%;background:'+marks[i][1]+'"></b>';if(marks[i][2])l+='<span style="left:'+(marks[i][0]*100)+'%">'+marks[i][2]+'</span>';}
return h+'</div>'+(l?'<div class="mk">'+l+'</div>':'');
}
function urge(label,o){
var s=Math.max(0,Math.min(3,Math.round(Number(o&&o.stage)||0))),w=['NO URGE','NEED TO GO','REALLY NEED TO GO','URGENT'],c=[C.green,C.fg,C.amber,C.red],i,h='<div class="gr"><span class="k">'+label+'</span><span class="v" style="color:'+c[s]+'">'+w[s]+'</span></div><div class="stg">';
for(i=1;i<=3;i++)h+='<div class="nt'+(i==3?' last':'')+'" style="'+(i<=s?'background:'+c[s]+';border-color:'+c[s]+';color:#04090c':'')+'">'+i+'</div>';
return h+'</div>';
}
function needs(d){
var h,i,cm=Number(d.calories_max)||1,cal=Number(d.calories)||0,mk=d.calories_marks||{},ms=[];
var cc=cal<(Number(mk.low)||0)?C.red:cal<(Number(mk.lean)||0)?C.amber:C.fg;
var nm=[['low',C.red,'LOW'],['lean',C.amber,'LEAN'],['healthy',C.green,'HEALTHY'],['set_point',C.hot,'SET POINT']];
for(i=0;i<nm.length;i++)if(Number(mk[nm[i][0]])>0)ms.push([Math.min(1,Number(mk[nm[i][0]])/cm),nm[i][1],nm[i][2]]);
put('n_cw',up(d.calories_word||''));
h='<div class="gr"><span class="k">CALORIES</span><span class="v" style="color:'+(cc==C.fg?C.hot:cc)+'">'+thou(cal)+' <small>/ '+thou(cm)+' kcal</small></span></div>'+marked(cal/cm,cc,ms,1);
h+='<div class="gr"><span class="k">WORK IN HAND</span><span class="v">'+(d.work_hours===undefined||d.work_hours===null?'<small>- -</small>':'about '+esc(d.work_hours)+' <small>'+(d.work_hours==1?'hour':'hours')+'</small>')+'</span></div>';
put('n_cal',h);
// water and the stomach, which fills past full
var wa=Number(d.water)||0,sm=Math.max(100,Number(d.stomach_max)||100),sto=Number(d.stomach)||0;
h=bar('WATER',wa/100,Math.round(wa)+' <small>%</small>',[[0.25,0]],0.25);
h+='<div class="gr"><span class="k">STOMACH</span><span class="v'+(d.stuffed?' amb':'')+'">'+(d.stuffed?'<small class="amb">STUFFED</small> ':'')+Math.round(sto)+' <small>%</small></span></div>'+marked(sto/sm,d.stuffed||sto>100?C.amber:C.fg,sm>100?[[100/sm,C.green,'FULL']]:null);
put('n_ws',h);
var mal=Number(d.malnourishment)||0,mw=d.malnourish_word,mc=!mw?C.fg:/severe/.test(String(mw))?C.red:C.amber;
put('n_mw',mw?up(mw):'NOURISHED');
h='<div class="gr"><span class="k">MALNOURISHMENT</span><span class="v" style="color:'+(mw?mc:C.green)+'">'+Math.round(mal)+' <small>/ 100</small></span></div>'+marked(mal/100,mc,null);
h+='<div class="w" style="margin:-4px 0 0 0;white-space:normal;color:'+(d.scurvy?C.amber:C.dim)+';border-left-color:'+(d.scurvy?C.amber:C.ring)+'">'+(d.scurvy?esc(d.scurvy):'No scurvy.')+'</div>';
put('n_mal',h);
var tiers=['horrible','bad','neutral','good','excellent'],tcol=[C.red,C.amber,C.fg,C.green,C.green];
h='';for(i=0;i<5;i++)h+='<div class="tier'+(i==4?' last':'')+'" style="'+(tiers[i]==d.mood_word?'background:'+tcol[i]+';border-color:'+tcol[i]+';color:#04090c':'')+'">'+tiers[i].toUpperCase()+'</div>';
put('n_tiers',h);
put('n_mv',up(d.mood_word||''));
put('n_fv',d.focus_word?'FOCUS '+up(d.focus_word)+' '+Math.round(Number(d.focus)||0)+'%':'');
put('n_toilet',urge('BLADDER',d.bladder)+urge('BOWELS',d.bowels));
// cleanliness
var hy=Number(d.hygiene)||0,hm=d.hygiene_marks||{},hw=String(d.hygiene_word||''),hc=hw=='filthy'?C.red:hw=='a bit dirty'?C.amber:hw=='very clean'?C.green:C.fg;ms=[];
if(Number(hm.dirty)>0)ms.push([Number(hm.dirty)/100,C.red,'DIRTY']);
if(Number(hm.clean)>0)ms.push([Number(hm.clean)/100,C.green,'CLEAN']);
put('n_hw',up(hw));
h='<div class="gr"><span class="k">HYGIENE</span><span class="v" style="color:'+(hc==C.fg?C.hot:hc)+'">'+Math.round(hy)+' <small>%</small></span></div>'+marked(hy/100,hc,ms);
h+='<div class="lamps">'+lampH(d.fleas?'FLEAS':'NO FLEAS',d.fleas?'red':'')+'</div>';
put('n_hyg',h);
var dp=d.dirty_parts||[];h='';
for(i=0;i<dp.length;i++){var dt=String(dp[i].dirt||'').replace(/\s*\(covered\)/,'');
h+='<div class="dr"><span>'+up(dp[i].name)+'</span><span class="'+(/filthy|waste|blood/.test(dt)?'bad':'amb')+'">'+up(dt)+(dp[i].covered?' <small class="dim">UNDER CLOTHES</small>':'')+'</span></div>';}
put('n_dirty',h||'<div class="dr dim" style="border:0"><span>No part of you is dirty.</span></div>');
}
function needsSay(d){
var t='Energy: '+(d.calories_word||'-')+', '+thou(d.calories)+' kcal';
if(d.work_hours!==undefined&&d.work_hours!==null)t+=', about '+d.work_hours+(d.work_hours==1?' hour':' hours')+' of work in hand';
t+='. Water '+Math.round(Number(d.water)||0)+'%. Stomach '+Math.round(Number(d.stomach)||0)+'%'+(d.stuffed?', stuffed':'')+'. ';
if(d.malnourish_word)t+='You are '+d.malnourish_word+'. ';
t+='You are '+(d.hygiene_word||'-')+(d.fleas?' and have fleas':'')+'. Mood: '+(d.mood_word||'-')+'.';
if(d.focus_word)t+=' Focus: '+d.focus_word+' '+Math.round(Number(d.focus)||0)+'%.';
return t;
}

// ---- GEAR
function condC(p){return p<=30?C.red:p<=55?ORANGE:p<=75?C.amber:p<=90?C.fg:C.green;}
function mini(p,w){p=Math.max(0,Math.min(100,Number(p)||0));return '<span class="mb" style="width:'+w+'px"><i style="width:'+p+'%;background:'+condC(p)+'"></i></span>';}
function look(i){var it=(R.d&&R.d.items)||[];if(R.kind=='personal'&&R.page=='GEAR'&&i>=0&&i<it.length)go('look',it[i].slot);}
function gear(d){
var it=d.items||[],i,j,h='',I,p,ps,c,dw;
for(i=0;i<it.length;i++){I=it[i];p=I.condition;ps=I.parts||[];dw=String(I.dirt_word||'');
h+='<div class="qi" onclick="look('+i+')" title="Look at '+esc(I.name)+'"><div class="qm"><span class="q1">'+up(I.slot)+'</span><span class="q2">'+esc(I.name)+'</span>';
if(p===undefined||p===null)h+='<span class="q3 dim">-</span><span class="q4"></span><span class="q5"></span>';
else{p=Math.round(Number(p)||0);c=condC(p);h+='<span class="q3">'+mini(p,110)+'</span><span class="q4" style="color:'+c+'">'+p+'%</span><span class="q5" style="color:'+c+'">'+up(I.word||'')+'</span>';}
h+='<span class="q6 '+(dw=='clean'?'dim':dw=='a bit dirty'?'amb':dw?'bad':'')+'">'+up(dw)+(dw&&dw!='clean'&&I.dirt!==undefined&&I.dirt!==null?' <small>'+Math.round(I.dirt)+'%</small>':'')+'</span>';
h+='<span class="q7">'+(I.fleas?tag('fleas',C.red):'')+'</span></div>';
if(ps.length){h+='<div class="qs">';
for(j=0;j<ps.length;j++){var pp=Math.round(Number(ps[j].condition)||0);h+='<span class="qp"><span class="k">'+up(ps[j].name)+'</span> '+mini(pp,40)+' <span style="color:'+condC(pp)+'">'+pp+'%</span></span>';}
h+='</div>';}
h+='</div>';}
put('q_n',it.length?it.length+(it.length==1?' ITEM':' ITEMS'):'');
put('q_list',h||'<div class="dim" style="padding:8px 2px">You wear and hold nothing.</div>');
}
function gearSay(d){
var it=d.items||[],i,j,w=null,wp=101,ps,fl=0,t;
if(!it.length)return 'You wear and hold nothing.';
for(i=0;i<it.length;i++){if(it[i].fleas)fl++;
if(typeof it[i].condition=='number'&&it[i].condition<wp){wp=it[i].condition;w=it[i].name+' ('+(it[i].word||wp+'%')+')';}
ps=it[i].parts||[];for(j=0;j<ps.length;j++)if(typeof ps[j].condition=='number'&&ps[j].condition<wp){wp=ps[j].condition;w='the '+String(ps[j].name).toLowerCase()+' of '+it[i].name+' ('+wp+'%)';}}
t=it.length+(it.length==1?' item':' items')+' worn or held.';
if(w&&wp<=75)t+=' In the worst state: '+w+'.';
if(fl)t+=' Fleas in '+fl+(fl==1?' garment.':' garments.');
return t+' Click a row to look at the item.';
}

// ---- CONDITIONS
function condCount(d){var ls=d.list||[],i,n={bad:0,warn:0,note:0};for(i=0;i<ls.length;i++){if(ls[i].level=='bad')n.bad++;else if(ls[i].level=='warn')n.warn++;else n.note++;}return n;}
function conds(d){
var ls=d.list||[],nm=['SERIOUS','WATCH','NOTE'],cc=[C.red,C.amber,C.fg],n=condCount(d),i,k,h='',lv,two=ls.length>16,half=Math.ceil(ls.length/2),m=0;
// a long list goes in two columns, read down the left one first
for(k=0;k<3;k++)for(i=0;i<ls.length;i++){lv=ls[i].level=='bad'?0:ls[i].level=='warn'?1:2;if(lv!=k)continue;
if(two&&m==half)h+='</div><div class="ccol last">';m++;
h+='<div class="cs'+(two?' c2':'')+'" style="border-left-color:'+cc[k]+'"><span class="cl" style="color:'+cc[k]+'">'+nm[k]+'</span><span class="ct" title="'+esc(ls[i].text)+'">'+esc(ls[i].text)+'</span><span class="ch" title="'+esc(ls[i].help||'')+'">'+esc(ls[i].help||'')+'</span></div>';}
put('c_n',ls.length?(n.bad?n.bad+' SERIOUS &middot; ':'')+(n.warn?n.warn+' TO WATCH &middot; ':'')+(n.note?n.note+(n.note==1?' NOTE':' NOTES'):'')+(n.note?'':'&nbsp;'):'');
if(two)h='<div class="ccols"><div class="ccol">'+h+'</div></div>';
put('c_list',h||'<div id="c_clear"><div class="cbig">ALL CLEAR</div>Nothing ails you just now.</div>');
}
function condSay(d){
var n=condCount(d),t=[];
if(!(d.list||[]).length)return 'Nothing ails you just now.';
if(n.bad)t.push(n.bad+' serious');if(n.warn)t.push(n.warn+' to watch');if(n.note)t.push(n.note+(n.note==1?' note':' notes'));
return t.join(', ')+'. The worst come first, each with what helps.';
}
var PSTAT={HEALTH:healthSay,NEEDS:needsSay,GEAR:gearSay,CONDITIONS:condSay};
mfdMountHtml("<div class='pg' id='p_personal_HEALTH'><div style='display:flex;height:100%'>\n<div class='col' id='h_left'>\n<div class='sec secf'><h2>BODY <span id='h_hurt'></span></h2><div class='in'><div id='h_doll'></div><div id='h_key'></div></div></div>\n</div>\n<div class='col' id='h_mid'>\n<div class='sec secf'><h2>LIMBS <span id='h_ln'></span></h2><div class='in scr' id='h_limbs' style='padding-top:1px;padding-bottom:0'></div></div>\n</div>\n<div class='col' id='h_right'>\n<div class='sec'><h2>VITALS</h2><div class='in'><div class='g' id='h_vit'></div></div></div>\n<div class='sec'><h2>STAMINA</h2><div class='in' id='h_sta' style='padding-bottom:2px'></div></div>\n<div class='sec'><h2>WARMTH</h2><div class='in' id='h_warm'></div></div>\n<div class='sec fill'><h2>LOOK YOURSELF OVER</h2><div class='in'><div class='pkeys'><button onclick=\"go('exam')\" title='Examine yourself: what you can tell of your own body, in the chat'>EXAMINE YOURSELF</button></div><div class='hint'>Tells you in the chat what you can make out of your own body.</div></div></div>\n</div></div></div>\n<div class='pg' id='p_personal_NEEDS'><div style='display:flex;height:100%'>\n<div class='col' id='n_left'>\n<div class='sec'><h2>ENERGY <span id='n_cw'></span></h2><div class='in' id='n_cal'></div></div>\n<div class='sec'><h2>WATER AND STOMACH</h2><div class='in' id='n_ws' style='padding-bottom:0'></div></div>\n<div class='sec'><h2>NOURISHMENT <span id='n_mw'></span></h2><div class='in' id='n_mal'></div></div>\n<div class='sec fill'><h2>MOOD <span><span id='n_fv'></span><span id='n_mv'></span></span></h2><div class='in'><div id='n_tiers'></div><div class='pkeys' style='margin-top:8px'><button onclick=\"go('mood')\" title='Prints what is lifting and lowering your mood to the chat'>MOOD DETAILS</button><button onclick=\"go('body')\" title='Opens the Body Status window: diet, meals and more'>BODY STATUS</button><button onclick=\"go('exam')\" title='Examine yourself, in the chat'>EXAMINE YOURSELF</button></div><div class='hint'>Mood details and examining yourself answer in the chat. Body Status opens its own window: diet, food groups and recent meals.</div></div></div>\n</div>\n<div class='col' id='n_right'>\n<div class='sec'><h2>TOILET</h2><div class='in' id='n_toilet' style='padding-bottom:0'></div></div>\n<div class='sec secf'><h2>CLEANLINESS <span id='n_hw'></span></h2><div class='in' style='display:flex;flex-direction:column'><div id='n_hyg' style='flex:0 0 auto'></div><div class='k' style='flex:0 0 auto;margin:2px 0 3px 0'>DIRTY PARTS</div><div class='scr' id='n_dirty' style='flex:1 1 0;min-height:0'></div></div></div>\n</div></div></div>\n<div class='pg' id='p_personal_GEAR'><div class='col'>\n<div class='sec secf'><h2>WORN AND HELD <span id='q_n'></span></h2><div id='q_head'><span class='q1'>WHERE</span><span class='q2'>ITEM</span><span class='q3'>CONDITION</span><span class='q4'></span><span class='q5'></span><span class='q6'>DIRT</span><span class='q7'></span></div><div class='in scr' id='q_list'></div></div>\n</div></div>\n<div class='pg' id='p_personal_CONDITIONS'><div class='col'>\n<div class='sec secf'><h2>CONDITIONS <span id='c_n'></span></h2><div class='in scr' id='c_list' style='padding-bottom:2px'></div></div>\n<div id='c_foot'><button onclick=\"go('exam')\" title='Examine yourself, in the chat'>EXAMINE YOURSELF</button><div class='hint' style='margin:0'>Everything wrong with you just now, the worst first, and what helps.</div></div>\n</div></div>");
mfdRegister({'personal/HEALTH':health,'personal/NEEDS':needs,'personal/GEAR':gear,'personal/CONDITIONS':conds});
