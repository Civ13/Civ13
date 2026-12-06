// The god's ledger page (god_ledger.dm): one window, seven tabs, inline SVG charts.
// The server splices the first data snapshot in place of the DATA token and calls
// ledgerData(json) after every action. Inside the raw string a double quote must
// never be followed by a closing brace, so the page uses single quotes throughout.
/proc/god_ledger_page()
	return @{"<!DOCTYPE html>
<html><head><meta charset='utf-8'><title>Ledger</title><style>
html,body{height:100%}
body{background:#211c16;color:#e9dfc8;font-family:Verdana,sans-serif;font-size:12px;margin:0;overflow:hidden;display:flex;flex-direction:column}
#top{flex:none;display:flex;align-items:center;gap:6px;padding:7px 10px 6px 10px}
#top h1{flex:1 1 auto;min-width:0;font-size:15px;margin:0;color:#ffd985;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#top h1 small{font-size:11px;font-weight:normal;color:#bfae96;margin-left:8px}
#tabs{flex:none;display:flex;gap:4px;padding:0 10px;border-bottom:2px solid #b48c4d}
#tabs button{padding:5px 13px;font-size:12px;border-bottom:none}
#body{flex:1 1 0;min-height:0;overflow-y:auto;overflow-x:hidden;padding:8px 10px 10px 10px}
button{background:#4a3a2a;color:#e9dfc8;border:1px solid #806040;margin:0;padding:3px 7px;cursor:pointer;font-family:Verdana,sans-serif;font-size:11px;white-space:nowrap}
button:hover{border-color:#ffd985}
button.on{background:#b48c4d;color:#211c16;border-color:#ffd985;font-weight:bold}
button.go{background:#6b4d1f;border-color:#b48c4d;font-weight:bold;font-size:12px;padding:4px 14px}
button.go.hot{background:#b48c4d;color:#211c16;border-color:#ffd985}
button.off{opacity:0.45;cursor:default}
button.off:hover{border-color:#806040}
.sec{border:1px solid #66513b;background:#30271e;margin-bottom:8px}
.sec h2{font-size:13px;margin:0;padding:5px 8px;border-bottom:2px solid #b48c4d;display:flex;align-items:baseline}
.sec h2 b{flex:1 1 auto;min-width:0}
.sec h2 span{flex:none;font-size:11px;font-weight:normal;color:#bfae96;margin-left:8px}
.sec .in{padding:7px 8px}
.cols{display:flex;gap:8px;align-items:flex-start}
.cols>div{flex:1 1 0;min-width:0}
.hint{color:#b0a080;font-size:11px;line-height:1.4}
.none{color:#b0a080;font-size:11px;padding:2px 0}
.fg{display:flex;gap:4px;margin:0 0 8px 0;align-items:stretch}
.fg div{flex:1 1 0;min-width:0;background:#262019;border:1px solid #54432f;padding:4px 4px;text-align:center}
.fg div.big{border-color:#b48c4d}
.fg b{display:block;font-size:16px;color:#ffd985;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.fg b.tx{font-size:12px;line-height:20px}
.fg span{font-size:10px;color:#bfae96;display:block;line-height:1.3}
.fg i{flex:none;align-self:center;font-style:normal;color:#b48c4d;font-size:15px;width:12px;text-align:center}
table{border-collapse:collapse;width:100%}
th{text-align:left;font-size:10px;font-weight:normal;color:#bfae96;text-transform:uppercase;letter-spacing:0.5px;padding:2px 8px 3px 0;border-bottom:1px solid #54432f}
td{padding:4px 8px 4px 0;border-bottom:1px solid #3d3226;vertical-align:middle}
tr:last-child td{border-bottom:none}
td.n,th.n{text-align:right}
.sw{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:5px;vertical-align:-1px}
.lg{display:flex;flex-wrap:wrap;gap:3px 14px;margin-bottom:4px;font-size:11px;color:#d8cbb0}
.chip{display:inline-block;background:#211c16;border:1px solid #66513b;border-radius:3px;padding:1px 6px;margin:2px 3px 0 0;font-size:11px;color:#bfae96;line-height:15px}
.chip.act{cursor:pointer;border-color:#806040;color:#e9dfc8}
.chip.act:hover{border-color:#ffd985}
.chip.on{background:#b48c4d;color:#211c16;border-color:#ffd985;font-weight:bold}
.chip.was{border-style:dashed;border-color:#b48c4d}
.tag{display:inline-block;font-size:10px;font-weight:bold;letter-spacing:0.5px;text-transform:uppercase;border-radius:2px;padding:0 5px;line-height:15px;border:1px solid #bfae96;color:#bfae96;white-space:nowrap}
.tag.good{border-color:#6caa68;color:#c4e8c0}
.tag.new{background:#b48c4d;border-color:#ffd985;color:#211c16}
.tag.bad{border-color:#c77a39;color:#f3c79a}
.vd{padding:5px 7px;border:1px solid #6caa68;border-radius:3px;background:#253b25;color:#c4e8c0;margin-top:5px;line-height:1.35}
.vd.bad{border-color:#c77a39;background:#3a2a1a;color:#f3c79a}
.kv{display:flex;margin-top:3px;line-height:1.35}
.kv i{flex:0 0 96px;font-style:normal;color:#bfae96;font-size:11px}
.kv span{flex:1 1 auto;min-width:0}
svg{display:block}
svg text{font-family:Verdana,sans-serif;font-size:10px;fill:#bfae96}
svg text.v{fill:#e9dfc8}
#tip{position:fixed;display:none;pointer-events:none;background:#1d1916;border:1px solid #b48c4d;padding:5px 7px;font-size:11px;line-height:1.5;z-index:9;white-space:nowrap}
#tip b{color:#ffd985}
#tip u{text-decoration:none;float:right;margin-left:14px;color:#ffd985}

/* Requirements */
#rq{display:flex;gap:8px;height:100%}
#rql{flex:1 1 0;min-width:0;height:100%;overflow-y:auto}
#rqr{flex:0 0 360px;width:360px;height:100%;overflow-y:auto}
#rq .sec:last-child{margin-bottom:0}
.kind{color:#ffd985;font-size:11px;font-weight:bold;padding:7px 8px 3px 8px;border-bottom:1px solid #54432f;text-transform:uppercase;letter-spacing:0.5px}
.rh,.rule{display:flex;align-items:flex-start;gap:8px;padding:5px 8px}
.rh{font-size:10px;color:#bfae96;text-transform:uppercase;letter-spacing:0.5px;padding-bottom:0}
.rule{border-bottom:1px solid #3d3226;border-left:3px solid transparent;cursor:pointer}
.rule:hover{background:#372d22}
.rule.in{background:#3a2f20;border-left-color:#b48c4d}
.rule.sel{box-shadow:inset 0 0 0 1px #ffd985}
.c0{flex:0 0 50px}
.c0 button{width:50px;padding:3px 0}
.c1{flex:1 1 0;min-width:0;line-height:1.35}
.c2{flex:0 0 44px;text-align:center}
.c3{flex:0 0 128px}
.c4{flex:0 0 138px}
.wt{display:inline-block;min-width:16px;padding:0 3px;text-align:center;border:1px solid #b48c4d;border-radius:3px;color:#ffd985;font-weight:bold;line-height:16px;background:#211c16}
.sm{font-size:10px;color:#bfae96;line-height:1.3;margin-top:2px}
.rule .tag{margin-left:5px}
.wi{font-size:13px;font-weight:bold;margin-bottom:4px}
ul{margin:2px 0 0 0;padding-left:16px;line-height:1.4}
.pc{display:flex;gap:10px;margin-top:6px}
.pc>div{flex:1 1 0;min-width:0}
.pc h3{font-size:11px;margin:0;color:#c4e8c0}
.pc div+div h3{color:#f3c79a}
.btns{display:flex;gap:6px;margin-top:8px;align-items:center}
.btns .hint{flex:1 1 auto}

/* Faiths and houses */
.cards{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.cards .sec{margin:0;min-width:0}
.hs{display:flex;gap:12px;align-items:center;padding:6px 0;border-bottom:1px solid #3d3226}
.hs:last-child{border-bottom:none}
.hs .hm{flex:0 0 250px;line-height:1.5}
.hs .hb{flex:1 1 0;min-width:0}
</style></head><body>
<div id='top'><h1 id='ttl'></h1>
<button data-a='take_up' title='Take a faith under your patronage'>Take up a faith</button><button data-a='let_go' title='Release a faith'>Let a faith go</button><button data-a='rank_policy'>Rank policy</button><button data-a='asks' title='Requests waiting on you'>Asks</button></div>
<div id='tabs'></div><div id='body'></div><div id='tip'></div>
<script>
var D=@@DATA@@;
var PAL=['#338ced','#e76624','#00a383','#cc8f14','#e06c9f','#8b6fe8'];
var GOOD='#6caa68',BAD='#c77a39',GOLD='#b48c4d',TRACK='#1d1916',SURF='#30271e';
var CH=[],lastTab=null;
function $(id){return document.getElementById(id);}
function esc(s){return String(s==null?'':s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;').replace(/'/g,'&#39;');}
function arr(x){return Array.isArray(x)?x:[];}
function isn(x){return typeof x=='number'&&isFinite(x);}
function fmt(x,d){return isn(x)?String(+x.toFixed(d==null?2:d)):'-';}
function pct(x){return isn(x)?Math.round(x*100)+'%':'-';}
function cl(x){return Math.max(0,Math.min(1,isn(x)?x:0));}
function pl(n,w){return fmt(n,0)+' '+w+(n==1?'':'s');}
function go(a,p){window.location.href='byond://?src='+D.ref+';ledger='+a+(p||'');}
function sec(title,side,inner,extra){return '<div class=\'sec\''+(extra||'')+'><h2><b>'+title+'</b>'+(side?'<span>'+side+'</span>':'')+'</h2><div class=\'in\'>'+inner+'</div></div>';}
function none(t){return '<div class=\'none\'>'+t+'</div>';}
function tile(v,label,cls,txt){return '<div'+(cls?' class=\''+cls+'\'':'')+'><b'+(txt?' class=\'tx\'':'')+' title=\''+esc(v)+'\'>'+esc(v)+'</b><span>'+label+'</span></div>';}
function chips(list,empty){list=arr(list);if(!list.length)return '<span class=\'hint\'>'+empty+'</span>';return list.map(function(x){return '<span class=\'chip\'>'+esc(x)+'</span>';}).join('');}
function legend(series){return '<div class=\'lg\'>'+series.map(function(s){return '<span><span class=\'sw\' style=\'background:'+s.c+'\'></span>'+esc(s.n)+'</span>';}).join('')+'</div>';}

/* A horizontal meter: value of max on a track, optional second mark. */
function meter(w,frac,color,ghost){
	var h=9,s='<svg width=\''+w+'\' height=\''+h+'\'><rect width=\''+w+'\' height=\''+h+'\' rx=\'2\' fill=\''+TRACK+'\'/>';
	if(ghost!=null)s+='<rect x=\'0.5\' y=\'0.5\' width=\''+Math.max(0,cl(ghost)*w-1)+'\' height=\''+(h-1)+'\' rx=\'2\' fill=\'none\' stroke=\'#806040\'/>';
	if(frac>0)s+='<rect width=\''+Math.max(2,cl(frac)*w)+'\' height=\''+h+'\' rx=\'2\' fill=\''+color+'\'/>';
	return s+'</svg>';
}
function step(x){var p=Math.pow(10,Math.floor(Math.log(x)/Math.LN10)),f=x/p;return (f<=1?1:f<=2?2:f<=2.5?2.5:f<=5?5:10)*p;}

/* Line chart. series: [{n:name,v:[numbers],c:color}] over days. */
function lineChart(days,series,o){
	days=arr(days);o=o||{};
	series=series.filter(function(s){return arr(s.v).length;});
	var n=days.length;
	if(!n||!series.length)return none(o.empty||'No history recorded yet.');
	var lab=series.length<=4,W=o.w||1120,H=o.h||190,l=40,r=lab?118:14,t=10,b=22,pw=W-l-r,ph=H-t-b,lo=Infinity,hi=-Infinity;
	series.forEach(function(s){s.v.forEach(function(x){if(isn(x)){lo=Math.min(lo,x);hi=Math.max(hi,x);}});});
	if(lo==Infinity){lo=0;hi=1;}
	if(o.zero){lo=Math.min(0,lo);hi=Math.max(0,hi);}
	var st=step(((hi-lo)||Math.abs(hi)||1)/4);
	if(o.int)st=Math.max(1,Math.ceil(st));
	lo=Math.floor(lo/st+1e-9)*st;hi=Math.ceil(hi/st-1e-9)*st;if(hi<=lo)hi=lo+st;
	var dx=n>1?pw/(n-1):0,X=function(i){return n>1?l+i*dx:l+pw/2;},Y=function(v){return t+ph-(v-lo)/(hi-lo)*ph;};
	var id=CH.length;CH.push({days:days,series:series,l:l,pw:pw,n:n,W:W,d:o.d});
	var s='<svg viewBox=\'0 0 '+W+' '+H+'\' width=\'100%\'>',v,k;
	for(k=0,v=lo;v<=hi+st/2;v+=st,k++){
		var zero=Math.abs(v)<st/1000;
		s+='<line x1=\''+l+'\' x2=\''+(l+pw)+'\' y1=\''+Y(v)+'\' y2=\''+Y(v)+'\' stroke=\''+(zero?'#806040':'#45382a')+'\'/><text x=\''+(l-6)+'\' y=\''+(Y(v)+3.5)+'\' text-anchor=\'end\'>'+fmt(zero?0:v,3)+'</text>';
	}
	var marks=n<3?[0,n-1]:[0,Math.floor((n-1)/2),n-1];
	marks.forEach(function(i,j){if(j&&marks[j-1]==i)return;s+='<text x=\''+X(i)+'\' y=\''+(H-6)+'\' text-anchor=\''+(n>1&&i==0?'start':n>1&&i==n-1?'end':'middle')+'\'>'+esc(days[i])+'</text>';});
	var ends=[];
	series.forEach(function(q){
		var pts=[];q.v.forEach(function(x,i){if(isn(x)&&i<n)pts.push([X(i),Y(x)]);});
		if(!pts.length)return;
		if(pts.length>1)s+='<path d=\'M'+pts.map(function(p){return p[0].toFixed(1)+' '+p[1].toFixed(1);}).join('L')+'\' fill=\'none\' stroke=\''+q.c+'\' stroke-width=\'2\' stroke-linejoin=\'round\' stroke-linecap=\'round\'/>';
		var e=pts[pts.length-1];
		s+='<circle cx=\''+e[0]+'\' cy=\''+e[1]+'\' r=\'4\' fill=\''+q.c+'\' stroke=\''+SURF+'\' stroke-width=\'2\'/>';
		ends.push({y:e[1],q:q});
	});
	if(lab){
		ends.sort(function(a,c){return a.y-c.y;});
		for(k=1;k<ends.length;k++)if(ends[k].y-ends[k-1].y<12)ends[k].y=ends[k-1].y+12;
		ends.forEach(function(e){var nm=e.q.n.length>17?e.q.n.slice(0,16)+'..':e.q.n;s+='<text class=\'v\' x=\''+(l+pw+9)+'\' y=\''+(e.y+3.5)+'\'>'+esc(nm)+'</text>';});
	}
	s+='<line id=\'cx'+id+'\' y1=\''+t+'\' y2=\''+(t+ph)+'\' stroke=\'#ffd985\' stroke-dasharray=\'2 2\' visibility=\'hidden\'/>';
	s+='<rect data-ch=\''+id+'\' x=\''+(l-8)+'\' y=\''+t+'\' width=\''+(pw+16)+'\' height=\''+ph+'\' fill=\'#000\' fill-opacity=\'0\'/></svg>';
	return (series.length>1?legend(series):'')+s;
}
function seriesOf(map,names){
	var out=[];map=map&&!Array.isArray(map)?map:{};
	(names||Object.keys(map)).forEach(function(nm,i){if(i<PAL.length&&map[nm])out.push({n:nm,v:arr(map[nm]),c:PAL[i]});});
	return out;
}
function more(map,shown){var k=map&&!Array.isArray(map)?Object.keys(map).length:0;return k>shown?'<div class=\'hint\'>The chart shows the first '+shown+' of '+k+'.</div>':'';}

/* One row of labelled horizontal bars. rows: [{n,f(0..1),t(value text),c,note}] */
function hbars(rows,W,lw){
	var rh=17,H=rows.length*rh,vw=150,bw=W-lw-vw,s='<svg viewBox=\'0 0 '+W+' '+H+'\' width=\'100%\' style=\'max-width:'+W+'px\'>';
	rows.forEach(function(r,i){
		var y=i*rh;
		s+='<text x=\'0\' y=\''+(y+12)+'\''+(r.note?' class=\'v\' font-weight=\'bold\'':'')+'>'+esc(r.n)+'</text><rect x=\''+lw+'\' y=\''+(y+4)+'\' width=\''+bw+'\' height=\'9\' rx=\'2\' fill=\''+TRACK+'\'/>';
		if(r.f>0)s+='<rect x=\''+lw+'\' y=\''+(y+4)+'\' width=\''+Math.max(2,cl(r.f)*bw)+'\' height=\'9\' rx=\'2\' fill=\''+r.c+'\'><title>'+esc(r.n+': '+r.t)+'</title></rect>';
		s+='<text class=\'v\' x=\''+(lw+bw+7)+'\' y=\''+(y+12)+'\'>'+esc(r.t)+(r.note?' - '+esc(r.note):'')+'</text>';
	});
	return s+'</svg>';
}

var R={};
R.overview=function(o){
	var parts=arr(o.parts),tot=0,h=arr(o.history);
	parts.forEach(function(p){tot+=Math.max(0,+p.score||0);});
	var s='<div class=\'fg\'>'+tile(fmt(o.base)+'x','Follower curve')+'<i>x</i>'+tile(fmt(o.strict_mult)+'x','Strictness '+fmt(o.strictness,1))+'<i>=</i>'+tile(fmt(o.own)+'x','Own might')+'<i>+</i>'+tile(fmt(o.seized,3),'Seized from rivals')+'<i>-</i>'+tile(fmt(o.lost,3),'Lost to rivals')+'<i>=</i>'+tile(fmt(o.might)+'x','Total might','big')+'<i></i>'+tile(fmt(o.era_mult)+'x','Land era, on all magic')+'</div>';
	var bar;
	if(tot<=0)bar=none('No followers, faiths or martyrs count yet.');
	else{
		var x=0;bar='<svg width=\'100%\' height=\'26\'>';
		parts.forEach(function(p,i){var w=Math.max(0,+p.score||0)/tot*100;if(w<=0)return;bar+='<rect x=\''+x+'%\' y=\'1\' width=\''+w+'%\' height=\'24\' fill=\''+PAL[i%PAL.length]+'\' stroke=\''+SURF+'\' stroke-width=\'2\'><title>'+esc(p.name+': '+fmt(p.score))+'</title></rect>';x+=w;});
		bar+='</svg>';
	}
	bar+='<table style=\'margin-top:6px\'><tr><th>Part</th><th class=\'n\'>Count</th><th class=\'n\'>Score</th><th class=\'n\'>Share</th></tr>'+parts.map(function(p,i){return '<tr><td><span class=\'sw\' style=\'background:'+PAL[i%PAL.length]+'\'></span>'+esc(p.name)+'</td><td class=\'n\'>'+fmt(p.count)+'</td><td class=\'n\'>'+fmt(p.score)+'</td><td class=\'n\'>'+(tot>0?pct(Math.max(0,+p.score||0)/tot):'-')+'</td></tr>';}).join('')+'</table><div class=\'hint\' style=\'margin-top:6px\'>The follower score sets the follower curve. Strictness then multiplies it, and might seized from or lost to rival gods is added on top.</div>';
	var line=lineChart(h.map(function(r){return String(r.day||'').slice(5);}),[{n:'Total might',v:h.map(function(r){return r.might;}),c:PAL[0]},{n:'Own might',v:h.map(function(r){return r.own;}),c:PAL[1]}],{w:640,h:250,empty:'No might history recorded yet.',d:2});
	return s+'<div class=\'cols\'><div style=\'flex:0 0 430px\'>'+sec('What the follower score is made of','score '+fmt(o.score),bar)+'</div><div>'+sec('Might, last 14 days','',line)+'</div></div>';
};

R.requirements=function(q){
	var rules=arr(q.rules),wi=q.whatif,kinds=[],by={},maxFull=0;
	rules.forEach(function(r){if(!by[r.kind]){by[r.kind]=[];kinds.push(r.kind);}by[r.kind].push(r);maxFull=Math.max(maxFull,+r.adds_full||0);});
	var L='<div class=\'rh\'><div class=\'c0\'></div><div class=\'c1\'>Rule</div><div class=\'c2\'>Weight</div><div class=\'c3\'>Kept by followers</div><div class=\'c4\'>Might it adds</div></div>';
	if(!rules.length)L+='<div class=\'in\'>'+none('No rules in the catalogue.')+'</div>';
	var full=(+q.draft_count||0)>=(+q.max||0);
	kinds.forEach(function(k){
		L+='<div class=\'kind\'>'+esc(k)+'</div>';
		by[k].forEach(function(r){
			var vals=arr(r.values),was=arr(r.published_values),diff=vals.slice().sort().join('|')!=was.slice().sort().join('|');
			var tag=r.draft&&r.published?(diff?'<span class=\'tag new\'>Changed</span>':'<span class=\'tag good\'>In force</span>'):r.draft?'<span class=\'tag new\'>New</span>':r.published?'<span class=\'tag bad\'>To be dropped</span>':'';
			var ch=arr(r.choices).map(function(c){var on=vals.indexOf(c)>=0;return '<span class=\'chip'+(on?' on':'')+(r.draft?' act':'')+(!on&&was.indexOf(c)>=0?' was':'')+'\''+(r.draft?' data-a=\'value\' data-id=\''+esc(r.id)+'\' data-v=\''+esc(c)+'\'':' title=\'Add the rule to choose\'')+'>'+esc(c)+'</span>';}).join('');
			var sm=[];
			if(arr(r.choices).length)sm.push(r.one?'pick one':'pick any');
			if(r.published&&diff&&was.length)sm.push('published: '+esc(was.join(', ')));
			if(isn(r.grace_hours))sm.push(fmt(r.grace_hours,1)+' h of grace left');
			var comp=r.setting?'<div class=\'sm\'>a setting</div>':isn(r.compliance)?meter(128,r.compliance,GOLD)+'<div class=\'sm\'>'+pct(r.compliance)+' keep it</div>':meter(128,0,GOLD)+'<div class=\'sm\'>not measured yet</div>';
			var adds=r.setting?'<div class=\'sm\'>adds no might</div>':meter(138,maxFull?(+r.adds_now||0)/maxFull:0,PAL[2],maxFull?(+r.adds_full||0)/maxFull:0)+'<div class=\'sm\'>+'+fmt(r.adds_now)+' now, +'+fmt(r.adds_full)+' if all keep it</div>';
			L+='<div class=\'rule'+(r.draft?' in':'')+(wi&&wi.id==r.id?' sel':'')+'\' data-a=\'whatif\' data-id=\''+esc(r.id)+'\'><div class=\'c0\'><button data-a=\'toggle\' data-id=\''+esc(r.id)+'\''+(r.draft?' class=\'on\'>Drop':(full?' class=\'off\' title=\'The draft is full\'':'')+'>Add')+'</button></div><div class=\'c1\'>'+esc(r.text)+tag+(ch?'<div>'+ch+'</div>':'')+(sm.length?'<div class=\'sm\'>'+sm.join(' - ')+'</div>':'')+'</div><div class=\'c2\'>'+(r.setting?'<span class=\'sm\'>-</span>':'<span class=\'wt\'>'+fmt(r.weight)+'</span>')+'</div><div class=\'c3\'>'+comp+'</div><div class=\'c4\'>'+adds+'</div></div>';
		});
	});
	var ch=arr(q.changes),out=arr(q.faiths_out),sm=Math.max(+q.strictness_now||0,+q.strictness_draft||0,+q.strictness_full||0,0.001),mm=Math.max(+q.might_now||0,+q.might_draft||0,0.001);
	var dr=hbars([{n:'Strictness now',f:q.strictness_now/sm,t:fmt(q.strictness_now,1),c:'#806040'},{n:'Draft, as kept',f:q.strictness_draft/sm,t:fmt(q.strictness_draft,1),c:GOLD},{n:'Draft, if all keep it',f:q.strictness_full/sm,t:fmt(q.strictness_full,1),c:'#ffd985'}],334,124)+'<div style=\'height:6px\'></div>'+hbars([{n:'Might now',f:q.might_now/mm,t:fmt(q.might_now)+'x',c:'#806040'},{n:'Might with draft',f:q.might_draft/mm,t:fmt(q.might_draft)+'x',c:PAL[2]}],334,124);
	dr+='<div class=\'hint\' style=\'margin-top:6px\'>'+(ch.length?'Publishing will change:':'The draft matches what is published.')+'</div>'+(ch.length?'<ul>'+ch.map(function(c){return '<li>'+esc(c)+'</li>';}).join('')+'</ul>':'');
	out.forEach(function(f){dr+='<div class=\'vd bad\'><b>'+esc(f.name)+'</b> would fall short: '+esc(arr(f.missing).join('; '))+'</div>';});
	dr+='<div class=\'btns\'><button class=\'go'+(q.changed?' hot':'')+'\' data-a=\'publish\'>Publish</button><button data-a=\'discard\'>Discard draft</button><span class=\'hint\'>'+(q.changed?'Unpublished changes.':'')+'</span></div>';
	var W;
	if(!wi)W=none('Click a rule to see what it would do.');
	else{
		var m2=Math.max(+wi.might_now||0,+wi.might_after||0,0.001),of=+wi.of||0,fo=arr(wi.faiths_out),pros=arr(wi.pros),cons=arr(wi.cons);
		W='<div class=\'wi\'>'+esc(wi.text)+'</div><div class=\'sm\' style=\'margin-bottom:6px\'>Weight '+fmt(wi.weight)+' - '+(wi.in_draft?'in the draft':'not in the draft')+'</div>'+hbars([{n:'Might now',f:wi.might_now/m2,t:fmt(wi.might_now)+'x',c:'#806040'},{n:'Might after',f:wi.might_after/m2,t:fmt(wi.might_after)+'x',c:PAL[2]}],334,124)+'<div style=\'height:6px\'></div>';
		W+=of>0?hbars([{n:'Would keep it',f:wi.keeping/of,t:fmt(wi.keeping)+' of '+fmt(of),c:GOOD},{n:'Would break it',f:wi.breaking/of,t:fmt(wi.breaking)+' of '+fmt(of),c:BAD}],334,124):none('No followers are playing here now to measure.');
		W+=fo.length?'<div class=\'vd bad\'>Faiths that would fall short: '+esc(fo.join(', '))+'</div>':'<div class=\'vd\'>No faith would fall short.</div>';
		W+='<div class=\'pc\'><div><h3>For</h3>'+(pros.length?'<ul>'+pros.map(function(p){return '<li>'+esc(p)+'</li>';}).join('')+'</ul>':none('Nothing noted.'))+'</div><div><h3>Against</h3>'+(cons.length?'<ul>'+cons.map(function(p){return '<li>'+esc(p)+'</li>';}).join('')+'</ul>':none('Nothing noted.'))+'</div></div>';
		if(wi.estimate)W+='<div class=\'hint\' style=\'margin-top:7px;border-top:1px solid #54432f;padding-top:5px\'>'+esc(wi.estimate)+'</div>';
	}
	var cm=arr(q.commandments),C=(cm.length?'<ol style=\'margin:0;padding-left:20px;line-height:1.45\'>'+cm.map(function(c){return '<li>'+esc(c)+'</li>';}).join('')+'</ol>':none('No commandments written.'))+'<div class=\'btns\'><button data-a=\'commandment\''+(cm.length>=5?' class=\'off\' title=\'Five is the most\'':'')+'>Add</button><button data-a=\'clear_commandments\''+(cm.length?'':' class=\'off\'')+'>Clear all</button><span class=\'hint\'>Shown in holy books, never checked.</span></div>';
	return '<div id=\'rq\'><div id=\'rql\'><div class=\'sec\'><h2><b>Rule catalogue</b><span>click a rule for its what-if</span></h2>'+L+'</div></div><div id=\'rqr\'>'+sec('Draft',fmt(q.draft_count)+' of '+fmt(q.max)+' rules',dr)+sec('What if','',W)+sec('Commandments',cm.length+' of 5',C)+'</div></div>';
};

R.faiths=function(f){
	var fs=arr(f.faiths),h=f.history||{},seek=arr(f.seeking),names=fs.map(function(x){return x.name;});
	var ser=seriesOf(h.series,names.filter(function(nm){return h.series&&h.series[nm];}));
	var s=sec('Active members, last 14 days','',lineChart(arr(h.days).map(function(d){return String(d).slice(5);}),ser,{h:170,zero:1,int:1,empty:'No member history recorded yet.',d:0})+more(h.series,ser.length));
	if(!fs.length)s+=sec('Faiths','',none('No faith follows you yet. Use Take up a faith above.'));
	else s+='<div class=\'cards\'>'+fs.map(function(x){
		var miss=arr(x.missing),tm=arr(x.temples);
		var b='<div class=\'fg\' style=\'margin-bottom:6px\'>'+tile(fmt(x.active),'Active members')+tile(fmt(x.members_here),'Playing here now')+tile(x.grade==null?'none':x.grade,'Best house',0,1)+'</div><div class=\'kv\'><i>Head</i><span>'+(x.head?esc(x.head):'<span class=\'hint\'>none</span>')+'</span></div>';
		b+=miss.length?'<div class=\'vd bad\'><b>Missing requirements</b>'+(isn(x.grace_hours)?' - '+fmt(x.grace_hours,1)+' h of grace left':'')+'<ul>'+miss.map(function(m){return '<li>'+esc(m)+'</li>';}).join('')+'</ul></div>':'<div class=\'vd\'>Meets every requirement.</div>';
		b+='<div style=\'margin-top:7px\'>'+(tm.length?'<table><tr><th>Temple</th><th>Land</th><th>Tier</th><th class=\'n\'>Charge</th></tr>'+tm.map(function(t){return '<tr><td>'+esc(t.name)+'</td><td>'+esc(t.land)+'</td><td>'+esc(t.tier)+'</td><td class=\'n\'>'+(isn(t.charge)?fmt(t.charge,0)+(isn(t.capacity)?' of '+fmt(t.capacity,0):''):'<span class=\'hint\'>not known here</span>')+'</td></tr>';}).join('')+'</table>':none('No temples.'))+'</div>';
		return sec(esc(x.name),esc(x.style||''),b);
	}).join('')+'</div><div style=\'height:8px\'></div>';
	return s+sec('Faiths seeking you',seek.length?String(seek.length):'',chips(seek,'No faith is asking to follow you.'));
};

R.houses=function(d){
	var fs=arr(d.faiths);
	if(!fs.length)return sec('Houses and sites','',none('No faith follows you yet, so there are no houses or sites.'));
	return fs.map(function(f){
		var hs=arr(f.houses),st=arr(f.sites),b;
		if(!hs.length)b=none('This faith has no house of worship.');
		else b=hs.map(function(h){
			var hb=h.held_back,rows=[];
			function row(key,name,frac,text){if(frac!=null)rows.push({n:name,f:frac,t:text,c:hb==key?BAD:GOLD,note:hb==key?'holds it back':''});}
			row('size','Size',isn(h.size)?Math.min(1,Math.sqrt(Math.max(0,h.size))/20):null,fmt(h.size,0)+' tiles');
			row('quality','Quality',isn(h.quality)?h.quality/3:null,fmt(h.quality,1)+' of 3');
			row('repair','Repair',isn(h.repair)?h.repair:null,pct(h.repair));
			row('furnishings','Furnishings',isn(h.furnish)?Math.min(1,h.furnish/1.5):null,fmt(h.furnish));
			return '<div class=\'hs\'><div class=\'hm\'><b>'+esc(h.land)+'</b> <span class=\'tag good\'>'+esc(h.grade)+'</span>'+(h.neglected?' <span class=\'tag bad\'>Neglected</span>':'')+'<div class=\'sm\'>Score '+fmt(h.score)+(hb?' - held back by '+esc(hb):'')+'</div></div><div class=\'hb\'>'+(rows.length?hbars(rows,620,90):none('Not measured yet.'))+'</div></div>';
		}).join('');
		b+='<div class=\'kv\' style=\'margin-top:8px\'><i>Holy sites here</i><span>'+(st.length?st.map(function(x){return '<span class=\'chip\'>'+esc(x.kind)+' x'+fmt(x.count,0)+'</span>';}).join(''):'<span class=\'hint\'>None dedicated in this land.</span>')+'</span></div>';
		return sec(esc(f.name),pl(hs.length,'house')+(f.land?' - this land: '+esc(f.land):''),b);
	}).join('');
};

R.stolen=function(d){
	var rv=arr(d.rivals),h=d.history||{},mx=0.000001;
	rv.forEach(function(r){mx=Math.max(mx,+r.seized||0,+r.lost||0);});
	var s='<div class=\'fg\'>'+tile(d.stance||'-','Stance on stolen power',0,1)+tile(fmt(d.draws_made,0),'Draws by followers, this week')+tile(fmt(d.draws_suffered,0),'Draws suffered here, today')+tile(fmt(d.seized,3),'Might seized')+tile(fmt(d.lost,3),'Might lost')+tile(fmt((+d.seized||0)-(+d.lost||0),3),'Net','big')+'</div>';
	var set='<div class=\'kv\'><i>May be spent on</i><span>'+chips(d.uses,'Nothing ticked.')+'</span></div><div class=\'kv\'><i>Plunder targets</i><span>'+chips(d.targets,'No god named.')+'</span></div><div class=\'hint\' style=\'margin-top:6px\'>Change these under Requirements, Stolen power.</div>';
	var tb=rv.length?'<table><tr><th>Rival god</th><th>Seized from them</th><th>Lost to them</th><th class=\'n\'>Net</th></tr>'+rv.map(function(r,i){return '<tr><td><span class=\'sw\' style=\'background:'+PAL[i%PAL.length]+'\'></span>'+esc(r.god)+'</td><td>'+meter(120,(+r.seized||0)/mx,GOOD)+'<div class=\'sm\'>'+fmt(r.seized,3)+'</div></td><td>'+meter(120,(+r.lost||0)/mx,BAD)+'<div class=\'sm\'>'+fmt(r.lost,3)+'</div></td><td class=\'n\'>'+fmt((+r.seized||0)-(+r.lost||0),3)+'</td></tr>';}).join('')+'</table>':none('No might has passed between you and any rival god.');
	var ser=seriesOf(h.series,rv.map(function(r){return r.god;}).filter(function(nm){return h.series&&h.series[nm];}));
	return s+'<div class=\'cols\'><div style=\'flex:0 0 380px\'>'+sec('Settings','',set)+'</div><div>'+sec('Per rival god','',tb)+'</div></div>'+sec('Seized minus lost might per rival, last 14 days','',lineChart(arr(h.days).map(function(x){return String(x).slice(5);}),ser,{h:210,zero:1,empty:rv.length?'No history recorded yet.':'No rivals to chart.',d:3})+more(h.series,ser.length));
};

R.redemption=function(d){
	var fs=arr(d.faiths),bands=arr(d.bands),bn=arr(d.band_names),tot=0,mx=0;
	bands.forEach(function(b){tot+=+b||0;mx=Math.max(mx,+b||0);});
	var s='<div class=\'fg\'>'+tile(d.consecration||'-','Clergy are consecrated by',0,1)+tile(arr(d.redemption).join(', ')||'not offered','The stained are redeemed by',0,1)+tile(fmt(d.penances,0),'Open penances')+tile(fmt(d.petitions,0),'Petitions waiting')+tile(fmt(d.consecrations,0),'Consecrations waiting')+'</div>';
	var ch;
	if(!bands.length||tot<=0)ch=none('No living followers to count.');
	else{
		var W=560,H=210,l=10,t=18,b=24,ph=H-t-b,bw=(W-2*l)/bands.length;
		ch='<svg viewBox=\'0 0 '+W+' '+H+'\' width=\'100%\'><line x1=\''+l+'\' x2=\''+(W-l)+'\' y1=\''+(t+ph+0.5)+'\' y2=\''+(t+ph+0.5)+'\' stroke=\'#806040\'/>';
		bands.forEach(function(v,i){
			v=+v||0;var bh=v/mx*ph,x=l+i*bw+bw*0.2,w=bw*0.6,nm=bn[i]==null?'Band '+i:bn[i];
			if(v>0)ch+='<path d=\'M'+x+' '+(t+ph)+'V'+(t+ph-bh+4)+'q0 -4 4 -4h'+(w-8)+'q4 0 4 4V'+(t+ph)+'Z\' fill=\''+GOLD+'\'><title>'+esc(nm+': '+v)+'</title></path>';
			ch+='<text class=\'v\' x=\''+(x+w/2)+'\' y=\''+(t+ph-bh-5)+'\' text-anchor=\'middle\'>'+fmt(v,0)+'</text><text x=\''+(x+w/2)+'\' y=\''+(H-8)+'\' text-anchor=\'middle\'>'+esc(nm)+'</text>';
		});
		ch+='</svg>';
	}
	var tb=fs.length?'<table><tr><th>Faith</th><th class=\'n\'>Clergy</th><th class=\'n\'>Sanctified</th><th class=\'n\'>Asks waiting</th></tr>'+fs.map(function(f){return '<tr><td>'+esc(f.name)+'</td><td class=\'n\'>'+fmt(f.clergy,0)+'</td><td class=\'n\'>'+fmt(f.sanctified,0)+'</td><td class=\'n\'>'+fmt(f.asks,0)+'</td></tr>';}).join('')+'</table>':none('No faith follows you yet.');
	tb+='<div class=\'btns\'><button data-a=\'asks\'>Open the asks</button><span class=\'hint\'>Change the settings under Requirements, Settings.</span></div>';
	return s+'<div class=\'cols\'><div>'+sec('Living followers by Stain band',pl(tot,'follower'),ch)+'</div><div style=\'flex:0 0 440px\'>'+sec('Clergy and asks by faith','',tb)+'</div></div>';
};

R.trials=function(d){
	var fs=arr(d.faiths),cl2=arr(d.closed),mem=0,mx=+d.max||0;
	function left(h){if(!isn(h))return '-';var dd=Math.floor(h/24),hh=Math.round(h-dd*24);if(hh==24){dd++;hh=0;}return dd>0?dd+' d '+hh+' h':(h<1?'under 1 h':Math.round(h)+' h');}
	function cap(t){t=String(t==null?'':t);return t.charAt(0).toUpperCase()+t.slice(1);}
	fs.forEach(function(f){arr(f.open).forEach(function(t){mem+=+t.members||0;});});
	var s='<div class=\'fg\'>'+tile(fmt(d.open,0),'Open trials','big')+tile(fmt(fs.length,0),'Faiths')+tile(fmt(d.wanted,0),'Winners still wanted')+tile(fmt(mem,0),'Members with progress')+tile(fmt(mx,0),'Most open per faith')+tile(fmt(d.days,0)+' d','A trial stays open')+'</div>';
	if(d.enabled===false||d.enabled===0)s+='<div class=\'vd bad\' style=\'margin:0 0 8px 0\'>Trials are switched off: none can be posted now.</div>';
	if(!fs.length)s+=sec('Trials','',none('No faith follows you yet, so there are no trials. Use Take up a faith above.'));
	else s+=fs.map(function(f){
		var op=arr(f.open),b;
		if(!op.length)b=none('No open trials. Post one under Divine Patron, Trials.');
		else b=op.map(function(t){
			var w=+t.winners||0,rows=[{n:'Winners found',f:w>0?(+t.done||0)/w:0,t:fmt(t.done,0)+' of '+fmt(w,0),c:GOOD}];
			if(!t.judged)rows.push({n:'Best progress',f:+t.share||0,t:t.best_text+' of '+t.need_text,c:GOLD});
			var soon=isn(t.hours_left)&&t.hours_left<24;
			return '<div class=\'hs\' style=\'align-items:flex-start\'><div class=\'hm\' style=\'flex:1 1 0;min-width:0\'><b>'+esc(cap(t.objective))+'</b> <span class=\'tag'+(t.wanted>0?' good':'')+'\'>'+pl(+t.wanted||0,'winner')+' wanted</span><div class=\'kv\'><i>Story</i><span>'+(t.story?esc(t.story):'<span class=\'hint\'>None told.</span>')+'</span></div><div class=\'kv\'><i>Reward</i><span>'+esc(cap(t.reward))+'</span></div><div class=\'kv\'><i>Closes in</i><span'+(soon?' style=\'color:#f3c79a\'':'')+'>'+left(t.hours_left)+'</span></div></div><div class=\'hb\' style=\'flex:0 0 430px\'>'+hbars(rows,430,104)+'<div class=\'sm\'>'+(t.judged?'You judge this one yourself - ':'')+pl(+t.members||0,'member')+' with progress</div></div><div style=\'flex:none\'><button data-a=\'close_trial\' data-id=\''+esc(t.id)+'\' title=\'End this trial now\'>Close trial</button></div></div>';
		}).join('');
		return sec(esc(f.name),fmt(op.length,0)+' of '+fmt(mx,0)+' open',b);
	}).join('');
	if(cl2.length)s+=sec('Recently closed',String(cl2.length),'<table><tr><th>Faith</th><th>Trial</th><th>Reward</th><th>Posted</th><th>Ended</th><th class=\'n\'>Winners</th><th class=\'n\'>With progress</th></tr>'+cl2.map(function(t){return '<tr><td>'+esc(t.faith)+'</td><td>'+esc(cap(t.objective))+'</td><td>'+esc(cap(t.reward))+'</td><td>'+esc(t.posted||'-')+'</td><td><span class=\'tag'+(t.ended=='winners found'?' good':t.ended=='ran out of time'?' bad':'')+'\'>'+esc(t.ended||'closed')+'</span></td><td class=\'n\'>'+fmt(t.done,0)+' of '+fmt(t.winners,0)+'</td><td class=\'n\'>'+fmt(t.members,0)+'</td></tr>';}).join('')+'</table>');
	return s;
};

function render(){
	var body=$('body'),same=lastTab==D.tab,keep=same?body.scrollTop:0,rl=$('rql'),rr=$('rqr'),k1=same&&rl?rl.scrollTop:0,k2=same&&rr?rr.scrollTop:0;
	CH=[];$('tip').style.display='none';
	$('ttl').innerHTML='The ledger of '+esc(D.god||'a god')+'<small>'+'</small>';
	$('tabs').innerHTML=arr(D.tabs).map(function(t){return '<button data-a=\'tab\' data-tab=\''+esc(t.id)+'\''+(t.id==D.tab?' class=\'on\'':'')+'>'+esc(t.name)+'</button>';}).join('');
	var fn=R[D.tab],data=D[D.tab];
	body.innerHTML=fn&&data&&typeof data=='object'?fn(data):sec('Nothing to show','',none('The ledger has no figures for this tab.'));
	body.scrollTop=keep;lastTab=D.tab;
	if($('rql')){$('rql').scrollTop=k1;$('rqr').scrollTop=k2;}
}
function ledgerData(json){
	try{var d=typeof json=='string'?JSON.parse(json):json;if(d&&typeof d=='object'){D=d;render();}}catch(e){}
}
document.addEventListener('click',function(e){
	var t=e.target&&e.target.closest?e.target.closest('[data-a]'):null;
	if(!t||(t.className&&String(t.className).indexOf('off')>=0&&t.tagName=='BUTTON'))return;
	var a=t.getAttribute('data-a'),p='';
	if(a=='tab')p=';tab='+encodeURIComponent(t.getAttribute('data-tab'));
	if(t.hasAttribute('data-id'))p+=';id='+encodeURIComponent(t.getAttribute('data-id'));
	if(t.hasAttribute('data-v'))p+=';value='+encodeURIComponent(t.getAttribute('data-v'));
	go(a,p);
});
document.addEventListener('mousemove',function(e){
	var t=e.target,tip=$('tip'),id=t&&t.getAttribute?t.getAttribute('data-ch'):null;
	if(id==null||!CH[id]){if(tip.style.display!='none'){tip.style.display='none';CH.forEach(function(c,i){var x=$('cx'+i);if(x)x.setAttribute('visibility','hidden');});}return;}
	var c=CH[id],r=t.getBoundingClientRect(),sc=r.width/(c.pw+16),i=c.n>1?Math.round(((e.clientX-r.left)/sc-8)/(c.pw/(c.n-1))):0;
	i=Math.max(0,Math.min(c.n-1,i));
	var x=c.n>1?c.l+i*c.pw/(c.n-1):c.l+c.pw/2,cx=$('cx'+id);
	cx.setAttribute('x1',x);cx.setAttribute('x2',x);cx.setAttribute('visibility','visible');
	tip.innerHTML='<b>'+esc(c.days[i])+'</b>'+c.series.map(function(s){return '<div><span class=\'sw\' style=\'background:'+s.c+'\'></span>'+esc(s.n)+'<u>'+fmt(s.v[i],c.d==null?2:c.d)+'</u></div>';}).join('');
	tip.style.display='block';
	var tw=tip.offsetWidth,lx=e.clientX+14;if(lx+tw>window.innerWidth-6)lx=e.clientX-tw-14;
	tip.style.left=lx+'px';tip.style.top=Math.max(4,e.clientY-tip.offsetHeight-8)+'px';
});
render();
</script></body></html>"}
