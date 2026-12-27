// ---- the building plan (storey_plan_mfd.dm): PLAN, SUPPORT, SERVICES, WATER, EXITS and SHEET
// One body serves the six pages: it is moved into the page that shows. The rows
// of the storeys come only when they change, so the last ones are kept here.
// The symbols are the house designer's (house_designer.dm), on dark glass.
var BLD={storeys:null,supports:null,rev:0,supRev:0,syncAt:0,shown:0,size:'',sel:null,ask:0,askw:4000,said:'',geo:null,E:null,page:'',here:0};
var BINK='#04090c',BLIGHT='#e7dcc0';
var BWALL={T:'#8a5a2b',S:'#77726a',C:'#b5b2a8',X:'#5f5145',N:'#8a5a2b',M:'#77726a',D:'#c98f4e',B:'#77726a',F:'#77726a',K:'#77726a',W:'#8a5a2b'};
var BFLOOR={n:'#14221b',w:'#4d3b22',s:'#3c4144',c:'#565a5b',e:'#33291f',k:'#261f19'};
var BKIND={T:'wall',S:'wall',C:'wall',X:'wall',D:'door',N:'window',M:'window',R:'pillar',P:'pillar',Y:'pillar',Q:'pillar',B:'brace',K:'brace',W:'brace',F:'brace',U:'stairs','^':'stairs',f:'stairs',H:'ladder',v:'down',x:'land',E:'fit'};
var BPN={T:'timber wall',S:'stone wall',C:'concrete wall',X:'solid wall',D:'door',N:'timber window',M:'stone window',R:'roof support',P:'stone pillar',Y:'wooden prop',Q:'concrete pillar',B:'buttress',K:'stone corbel',W:'wooden corbel',F:'flying buttress',U:'stairs',H:'ladder','^':'way up',v:'way down',x:'stairs arrive',f:'folded stairs',E:'fitting'};
var BFN={o:'open air',n:'ground',w:'boards',s:'stone floor',c:'concrete floor',e:'dug earth',k:'crawlspace'};
// grade: the floor's tint, the colour of its words, the words
var BGR={g:['#1d5a34',C.green,'HELD, ROOM TO SPARE'],a:['#8a6a1c',C.amber,'HELD AT ITS LIMIT'],r:['#8f2f25',C.red,'SAGGING OR HELD BY NOTHING'],n:['#1c4a55',C.fg,'HELD BY A HULL OR AS LAID']};
// what a click asks of a tile, by page
var BASK={PLAN:'what stands on it',SUPPORT:'what holds it up',SERVICES:'what runs through it',WATER:'how deep the water stands',EXITS:'what way off it is',SHEET:'what the sheet wants on it'};
// services: cables and their risers, line shafts and their gear boxes
var BSV={cable:'#ffd84a',shaft:'#c3cdd1',pipe:'#5fb4f0',floor:'#12303a'};
var BVN={c:'cable',p:'pipe',s:'line shaft',u:'cable riser',d:'cable riser',b:'cable riser','!':'cable riser',U:'gear box',D:'gear box',B:'gear box','?':'gear box'};
var BVJ={u:'JOINS THE STOREY ABOVE',d:'JOINS THE STOREY BELOW',b:'JOINS ABOVE AND BELOW','!':'JOINED TO NOTHING',U:'DRIVES THE STOREY ABOVE',D:'DRIVES THE STOREY BELOW',B:'DRIVES ABOVE AND BELOW','?':'MESHES WITH NOTHING'};
var BVK={c:'CABLE',p:'PIPE',s:'LINE SHAFT',u:'RISER, JOINS ABOVE',d:'RISER, JOINS BELOW',b:'RISER, JOINS BOTH','!':'RISER, JOINS NOTHING',U:'GEAR BOX, ABOVE',D:'GEAR BOX, BELOW',B:'GEAR BOX, BOTH','?':'GEAR BOX, NO PARTNER'};
// water: the floor's tint, the colour of its words, the words (storey_water_text's bands)
var BWA={'0':['#20282b',C.dim,'DRY'],'1':['#143e5a','#6fbcf5','A FEW INCHES'],'2':['#1c5f9c','#6fbcf5','KNEE-DEEP'],'3':['#2f8fe6',C.red,'CHEST-DEEP'],'4':['#b4e6ff',C.red,'FULL TO THE CEILING']};
// exits: what a way is, said under its name
var BXW={'^':'A WAY UP',v:'A WAY DOWN',x:'A WAY TO ANOTHER STOREY',f:'FOLDED UP: PULL IT DOWN',U:'A WAY TO ANOTHER LEVEL',H:'A WAY TO ANOTHER LEVEL',D:'A WAY THROUGH THE WALL'};
// the plan sheet: the tile's tint, the colour of its frame and words, the words (the ps rows of storey_plan_sheet_layers)
var BSH={'+':['rgba(123,228,149,0.24)',C.green,'BUILT AS PLANNED'],'~':['rgba(255,181,61,0.24)',C.amber,'PARTLY BUILT'],'-':['rgba(159,232,240,0.06)',C.hot,'NOT YET BUILT']};
// what the plan asks of a tile with no piece on it (the pp rows)
var BSN={l:'loft boards',r:'roofing',f:'floor'};
function bch(rows,c,r){var s=rows&&rows[r];if(typeof s!='string'||c<0||c>=s.length)return ' ';return s.charAt(c);}
function bKind(p){return own(BKIND,p)||'';}
function bWallish(p){var d=bKind(p);return d=='wall'||d=='window'||d=='door';}
function bGo(o,v){BLD.ask=0;go(o,v);}
// Whether a door or window runs west to east: a wall stands beside it there.
function bAcross(P,c,r){return bWallish(bch(P,c-1,r))||bWallish(bch(P,c+1,r))||!(bWallish(bch(P,c,r-1))||bWallish(bch(P,c,r+1)));}
// The way from a brace to the wall it serves, [dx,dy]: a flying buttress stands two tiles out.
function bFace(P,c,r,p){var D=[[0,-1],[0,1],[1,0],[-1,0]],i,n=p=='F'?2:1;if(bKind(p)!='brace')return null;
for(i=0;i<4;i++)if(bKind(bch(P,c+D[i][0]*n,r+D[i][1]*n))=='wall')return D[i];return [0,-1];}
function bHatch(g,px,py,k,st){var i;g.save();g.beginPath();g.rect(px,py,k,k);g.clip();g.beginPath();for(i=-k;i<k;i+=st){g.moveTo(px+i+0.5,py+k);g.lineTo(px+i+k+0.5,py);}g.stroke();g.restore();}
function bFloor(g,f,px,py,k){var i,n;
if(f=='o'){g.fillStyle='#0a1318';g.fillRect(px,py,k,k);g.fillStyle=C.ring;g.fillRect(px+Math.round(k/2)-1,py+Math.round(k/2)-1,2,2);return;}
g.fillStyle=own(BFLOOR,f)||C.bed;g.fillRect(px,py,k,k);g.strokeStyle='rgba(0,0,0,0.42)';g.lineWidth=1;
if(f=='k'){bHatch(g,px,py,k,Math.max(4,Math.round(k/4)));return;}
g.beginPath();
if(f=='w'){n=Math.max(2,Math.round(k/8));for(i=1;i<n;i++){g.moveTo(px,py+Math.round(i*k/n)+0.5);g.lineTo(px+k,py+Math.round(i*k/n)+0.5);}}
else if(f=='s'){g.moveTo(px,py+Math.round(k/2)+0.5);g.lineTo(px+k,py+Math.round(k/2)+0.5);g.moveTo(px+Math.round(k/3)+0.5,py);g.lineTo(px+Math.round(k/3)+0.5,py+k/2);g.moveTo(px+Math.round(2*k/3)+0.5,py+k/2);g.lineTo(px+Math.round(2*k/3)+0.5,py+k);}
g.stroke();
if(f=='e'||f=='n'){g.fillStyle=f=='e'?'rgba(0,0,0,0.45)':'rgba(123,228,149,0.2)';g.fillRect(px+Math.round(k*0.24),py+Math.round(k*0.3),2,2);g.fillRect(px+Math.round(k*0.64),py+Math.round(k*0.62),2,2);g.fillRect(px+Math.round(k*0.4),py+Math.round(k*0.8),1,1);}
}
// One piece on a tile k pixels a side. across: a door or window runs west to east; face: the way a brace looks to its wall.
function bPiece(g,p,px,py,k,across,faint,face){var d=bKind(p),col=own(BWALL,p)||BLIGHT,m,i,t;g.save();if(faint)g.globalAlpha=g.globalAlpha*faint;g.lineWidth=1;g.strokeStyle=BINK;
if(d=='wall'){g.fillStyle=col;g.fillRect(px,py,k,k);
if(p=='X'){g.strokeStyle='rgba(0,0,0,0.4)';bHatch(g,px,py,k,Math.max(4,Math.round(k/4)));g.strokeStyle=BINK;}
g.strokeRect(px+0.5,py+0.5,k-1,k-1);g.strokeStyle='rgba(0,0,0,0.45)';g.beginPath();
if(p=='T'){g.moveTo(px+1,py+Math.round(k/2)+0.5);g.lineTo(px+k-1,py+Math.round(k/2)+0.5);}
if(p=='S'){g.moveTo(px+1,py+Math.round(k/2)+0.5);g.lineTo(px+k-1,py+Math.round(k/2)+0.5);g.moveTo(px+Math.round(k/2)+0.5,py+1);g.lineTo(px+Math.round(k/2)+0.5,py+k/2);}
g.stroke();}
else if(d=='window'){t=Math.max(4,Math.round(k/3));m=Math.round((k-t)/2);g.fillStyle=col;
if(across){g.fillRect(px,py+m,k,t);g.strokeRect(px+0.5,py+m+0.5,k-1,t-1);g.fillStyle='#bfe3f2';g.fillRect(px+3,py+m+2,k-6,t-4);}
else{g.fillRect(px+m,py,t,k);g.strokeRect(px+m+0.5,py+0.5,t-1,k-1);g.fillStyle='#bfe3f2';g.fillRect(px+m+2,py+3,t-4,k-6);}}
else if(d=='door'){t=Math.max(3,Math.round(k/6));g.fillStyle=col;g.strokeStyle=col;g.lineWidth=Math.max(1.5,k/14);g.beginPath();
if(across){g.fillRect(px,py+k/2-t/2,t,t);g.fillRect(px+k-t,py+k/2-t/2,t,t);g.moveTo(px+t,py+k/2);g.lineTo(px+t,py+2);g.stroke();g.lineWidth=1;g.beginPath();g.arc(px+t,py+k/2,k/2-2,-Math.PI/2,0);g.stroke();}
else{g.fillRect(px+k/2-t/2,py,t,t);g.fillRect(px+k/2-t/2,py+k-t,t,t);g.moveTo(px+k/2,py+t);g.lineTo(px+k-2,py+t);g.stroke();g.lineWidth=1;g.beginPath();g.arc(px+k/2,py+t,k/2-2,0,Math.PI/2);g.stroke();}}
else if(d=='pillar'){g.strokeStyle=BLIGHT;
if(p=='R'){m=Math.round(k*0.26);g.fillStyle='#8a5a2b';g.fillRect(px+m,py+m,k-2*m,k-2*m);g.strokeRect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);g.beginPath();g.moveTo(px+m,py+m);g.lineTo(px+k-m,py+k-m);g.moveTo(px+k-m,py+m);g.lineTo(px+m,py+k-m);g.stroke();}
else if(p=='Y'){m=Math.round(k*0.14);t=Math.max(3,Math.round(k*0.2));g.fillStyle='#8a5a2b';g.beginPath();g.rect(px+m+0.5,py+m+0.5,k-2*m-1,t);g.rect(px+Math.round(k/2-t/2)+0.5,py+m+t+0.5,t,k-2*m-t-1);g.fill();g.stroke();g.beginPath();g.moveTo(px+m+2,py+m+t+1);g.lineTo(px+Math.round(k/2-t/2),py+k*0.6);g.moveTo(px+k-m-2,py+m+t+1);g.lineTo(px+Math.round(k/2-t/2)+t+1,py+k*0.6);g.stroke();}
else{g.fillStyle=p=='Q'?'#b5b2a8':'#77726a';g.beginPath();g.arc(px+k/2,py+k/2,k*0.32,0,Math.PI*2);g.fill();g.stroke();if(p=='Q'){g.strokeStyle=BINK;g.beginPath();g.arc(px+k/2,py+k/2,k*0.14,0,Math.PI*2);g.stroke();}}}
else if(d=='stairs'){g.strokeStyle=p=='f'?BLIGHT:BINK;
if(p=='f'){if(g.setLineDash)g.setLineDash([3,2]);}else{g.fillStyle=BLIGHT;g.fillRect(px+2,py+2,k-4,k-4);}
g.strokeRect(px+2.5,py+2.5,k-5,k-5);if(g.setLineDash)g.setLineDash([]);g.beginPath();for(i=1;i<5;i++){m=Math.round(2+i*(k-4)/5)+0.5;g.moveTo(px+2,py+m);g.lineTo(px+k-2,py+m);}g.stroke();
g.fillStyle=p=='f'?BLIGHT:BINK;g.beginPath();g.moveTo(px+k/2,py+3);g.lineTo(px+k/2-k*0.16,py+3+k*0.22);g.lineTo(px+k/2+k*0.16,py+3+k*0.22);g.closePath();g.fill();}
else if(d=='ladder'){m=Math.round(k*0.3);g.lineWidth=Math.max(1.5,k/13);g.strokeStyle='#c98f4e';g.beginPath();g.moveTo(px+m,py+2);g.lineTo(px+m,py+k-2);g.moveTo(px+k-m,py+2);g.lineTo(px+k-m,py+k-2);
for(i=1;i<5;i++){t=Math.round(i*k/5)+0.5;g.moveTo(px+m,py+t);g.lineTo(px+k-m,py+t);}g.stroke();}
else if(d=='brace'){m=k/2;g.translate(px+m,py+m);if(face)g.rotate(Math.atan2(face[0],-face[1]));g.fillStyle=col;g.strokeStyle=BLIGHT;g.beginPath();
// Drawn with the wall side up: a pier and its arch, a wedge, or a bracket.
if(p=='F'){i=k*0.2;g.moveTo(-i,m-2-2*i);g.lineTo(-k*0.07,-m);g.lineTo(k*0.07,-m);g.lineTo(i,m-2-2*i);g.closePath();g.rect(-i,m-2-2*i,2*i,2*i);}
else if(p=='B'){g.moveTo(-k*0.38,-m);g.lineTo(k*0.38,-m);g.lineTo(k*0.15,m-2);g.lineTo(-k*0.15,m-2);g.closePath();}
else{g.moveTo(-k*0.3,-m);g.lineTo(k*0.3,-m);g.lineTo(k*0.1,-m+k*0.36);g.lineTo(-k*0.1,-m+k*0.36);g.closePath();}
g.fill();g.stroke();}
else if(d=='down')bOpening(g,px,py,k);
else if(d=='land'){g.strokeStyle=BLIGHT;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(px+2.5,py+2.5,k-5,k-5);if(g.setLineDash)g.setLineDash([]);m=Math.max(2,Math.round(k*0.14));g.fillStyle=BLIGHT;g.fillRect(px+Math.round(k/2)-m,py+Math.round(k/2)-m,2*m,2*m);}
else if(d=='fit'){m=Math.round(k*0.22);g.fillStyle=C.ring;g.fillRect(px+m,py+m,k-2*m,k-2*m);g.strokeStyle=C.stub;g.strokeRect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);}
g.restore();}
// A way down: the opening over stairs or a ladder of the storey below.
function bOpening(g,px,py,k){g.save();g.strokeStyle=BLIGHT;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(px+2.5,py+2.5,k-5,k-5);if(g.setLineDash)g.setLineDash([]);
g.fillStyle=BLIGHT;g.beginPath();g.moveTo(px+k/2,py+k-4);g.lineTo(px+k/2-k*0.16,py+k-4-k*0.22);g.lineTo(px+k/2+k*0.16,py+k-4-k*0.22);g.closePath();g.fill();g.beginPath();g.moveTo(px+k/2,py+5);g.lineTo(px+k/2,py+k-8);g.stroke();g.restore();}
function bMe(g,cx,cy,k){g.save();g.fillStyle=C.amber;g.strokeStyle=BINK;g.lineWidth=Math.max(1.5,k/14);g.beginPath();g.arc(cx,cy,k*0.24,0,Math.PI*2);g.fill();g.stroke();g.strokeStyle=C.amber;g.lineWidth=1.5;g.beginPath();g.arc(cx,cy,k*0.4,0,Math.PI*2);g.stroke();g.restore();}
// The supports that hold the floor of entry E: those of the storey under it on its level, and under an upper level's own floor those of the level below.
function bHolders(E){var a=BLD.supports||[],o=[],i,q,s=Number(E.s)||0,lv=Number(E.lv)||0;
for(i=0;i<a.length;i++){q=a[i];if(!q||q.length<5)continue;
if(s?(q[2]==lv&&q[3]==s-1):(lv>0&&q[2]==lv-1&&q[3]==0))o.push(q);}
return o;}
function bRings(g,hs,q,F){var w=q.w,h=q.h,k=q.k,m=[],i,c,r,s,n,x0,y0,x1,y1;
for(i=0;i<hs.length;i++){s=hs[i];n=Math.max(0,Number(s[4])||0);for(r=Math.max(0,s[1]-n);r<=Math.min(h-1,s[1]+n);r++)for(c=Math.max(0,s[0]-n);c<=Math.min(w-1,s[0]+n);c++)m[r*w+c]=1;}
function at(c,r){return c>=0&&r>=0&&c<w&&r<h&&m[r*w+c];}
// everything they reach between them: lit where no floor is laid yet, and its edge
g.save();g.fillStyle='rgba(159,232,240,0.13)';
for(r=0;r<h;r++)for(c=0;c<w;c++)if(at(c,r)&&(bch(F,c,r)==' '||bch(F,c,r)=='o'))g.fillRect(q.ox+c*k,q.oy+r*k,k,k);
g.strokeStyle=C.mid;g.lineWidth=1;g.beginPath();
for(r=0;r<h;r++)for(c=0;c<w;c++){if(!at(c,r))continue;x0=q.ox+c*k;y0=q.oy+r*k;x1=x0+k;y1=y0+k;
if(!at(c,r-1)){g.moveTo(x0,y0);g.lineTo(x1,y0);}if(!at(c,r+1)){g.moveTo(x0,y1);g.lineTo(x1,y1);}
if(!at(c-1,r)){g.moveTo(x0,y0);g.lineTo(x0,y1);}if(!at(c+1,r)){g.moveTo(x1,y0);g.lineTo(x1,y1);}}
g.stroke();
// a pillar or beam reaches further than a wall: its own square
g.strokeStyle=C.hot;g.fillStyle=C.hot;g.lineWidth=1;
for(i=0;i<hs.length;i++){s=hs[i];n=Number(s[4])||0;if(n<2)continue;
x0=Math.max(0,s[0]-n);y0=Math.max(0,s[1]-n);x1=Math.min(w-1,s[0]+n);y1=Math.min(h-1,s[1]+n);
if(g.setLineDash)g.setLineDash([4,3]);g.strokeRect(q.ox+x0*k+3.5,q.oy+y0*k+3.5,(x1-x0+1)*k-7,(y1-y0+1)*k-7);if(g.setLineDash)g.setLineDash([]);
c=q.ox+s[0]*k+k/2;r=q.oy+s[1]*k+k/2;n=Math.max(3,k*0.12);g.beginPath();g.moveTo(c,r-n);g.lineTo(c+n,r);g.lineTo(c,r+n);g.lineTo(c-n,r);g.closePath();g.fill();}
g.restore();}
function bCab(v){return v=='c'||v=='u'||v=='d'||v=='b'||v=='!';}
function bSha(v){return v=='s'||v=='U'||v=='D'||v=='B'||v=='?';}
function bPip(v){return v=='p';}
// A run of pipe: a blue bar with a dark bore.
function bPSeg(g,x0,y0,x1,y1,k){var lw=Math.max(3,Math.round(k*0.14));g.save();g.lineCap='butt';g.strokeStyle=BSV.pipe;g.lineWidth=lw;g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();
if(lw>=4){g.strokeStyle=BINK;g.lineWidth=Math.max(1,Math.round(lw/3));g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();}g.restore();}
// A run of cable or line shaft from x0,y0 to x1,y1 on tiles k a side: a shaft is a pale bar with a dark core.
function bSeg(g,cab,x0,y0,x1,y1,k){var lw=cab?Math.max(2,Math.round(k/11)):Math.max(3,Math.round(k*0.2));g.save();g.lineCap='butt';
g.strokeStyle=cab?BSV.cable:BSV.shaft;g.lineWidth=lw;g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();
if(!cab&&lw>=3){g.strokeStyle=BINK;g.lineWidth=1;g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();}
g.restore();}
// What runs through a tile: toward each neighbour of its own sort, or a short piece of it alone.
function bRun(g,V,c,r,px,py,k){var v=bch(V,c,r),D=[[0,-1],[1,0],[0,1],[-1,0]],i,n=0,cab=bCab(v),pip=bPip(v),is=cab?bCab:pip?bPip:bSha,cx=px+Math.round(k/2),cy=py+Math.round(k/2),lw,seg=pip?function(a,b,x,y){bPSeg(g,a,b,x,y,k);}:function(a,b,x,y){bSeg(g,cab,a,b,x,y,k);};
if(!cab&&!pip&&!bSha(v))return;
for(i=0;i<4;i++)if(is(bch(V,c+D[i][0],r+D[i][1]))){n++;seg(cx,cy,D[i][0]?(D[i][0]>0?px+k:px):cx,D[i][1]?(D[i][1]>0?py+k:py):cy);}
if(!n)seg(px+Math.round(k*0.2),cy,px+k-Math.round(k*0.2),cy);
if(cab){lw=Math.max(2,Math.round(k/11));g.fillStyle=BSV.cable;g.fillRect(cx-lw/2,cy-lw/2,lw,lw);}}
function bTri(g,cx,tip,base,hw){g.beginPath();g.moveTo(cx,tip);g.lineTo(cx-hw,base);g.lineTo(cx+hw,base);g.closePath();g.fill();}
// A cable riser (a ring) or a gear box (a square) with the storeys it joins: up, down, both, or in red none.
function bSvSym(g,v,px,py,k){var ring=bCab(v),bad=v=='!'||v=='?',col=bad?C.red:ring?BSV.cable:BSV.shaft,cx=px+k/2,cy=py+k/2,m=Math.round(k*0.16),upw=v=='u'||v=='U'||v=='b'||v=='B',dn=v=='d'||v=='D'||v=='b'||v=='B';
if(v=='c'||v=='s'||v=='p'||(!ring&&!bSha(v)))return;
g.save();g.fillStyle=bad?'#3a0f0b':BINK;g.strokeStyle=col;g.lineWidth=Math.max(1.5,k/14);g.beginPath();
if(ring)g.arc(cx,cy,k*0.36,0,Math.PI*2);else g.rect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);
g.fill();g.stroke();g.fillStyle=col;
if(bad){g.font='bold '+Math.max(8,Math.round(k*0.56))+'px '+FONT;g.textAlign='center';g.textBaseline='middle';g.fillText(v,cx,cy+Math.max(1,k*0.03));}
else if(upw&&dn){bTri(g,cx,cy-k*0.27,cy-k*0.06,k*0.15);bTri(g,cx,cy+k*0.27,cy+k*0.06,k*0.15);}
else if(upw)bTri(g,cx,cy-k*0.2,cy+k*0.13,k*0.19);
else if(dn)bTri(g,cx,cy+k*0.2,cy-k*0.13,k*0.19);
g.restore();}
// A floor by the water standing on it: full to the ceiling is pale, hatched and framed.
function bWater(g,a,px,py,k){var W=own(BWA,a)||BWA['0'];g.fillStyle=W[0];g.fillRect(px,py,k,k);
if(a=='4'){g.save();g.strokeStyle='#1c5f9c';g.lineWidth=Math.max(1,k/16);bHatch(g,px,py,k,Math.max(4,Math.round(k/4)));g.strokeStyle=C.hot;g.lineWidth=2;g.strokeRect(px+1,py+1,k-2,k-2);g.restore();}}
function bWay(p){return p=='^'||p=='v'||p=='x'||p=='f'||p=='U'||p=='H'||p=='D';}
// The frame of a way off the storey: green, or amber for stairs still folded up.
function bWayMark(g,p,px,py,k){g.save();g.strokeStyle=p=='f'?C.amber:C.green;g.lineWidth=2;g.strokeRect(px+1,py+1,k-2,k-2);g.restore();}
// The way out of a tile with a hill step, [dx,dy]: toward the side with no floor.
function bOut(F,c,r){var D=[[0,-1],[1,0],[0,1],[-1,0]],i,f;for(i=0;i<4;i++){f=bch(F,c+D[i][0],r+D[i][1]);if(f==' '||f=='o')return D[i];}return [0,-1];}
// A step off onto the hill beside: an arrow out over the edge of the floor.
function bStep(g,px,py,k,dir){var m=k/2;g.save();g.translate(px+m,py+m);g.rotate(Math.atan2(dir[0],-dir[1]));
g.fillStyle='rgba(123,228,149,0.2)';g.fillRect(-m,-m,k,k);g.fillStyle=C.green;g.strokeStyle=C.green;
g.lineWidth=Math.max(2,k/9);g.beginPath();g.moveTo(0,m-k*0.2);g.lineTo(0,-k*0.1);g.stroke();
g.beginPath();g.moveTo(0,-m+k*0.1);g.lineTo(-k*0.24,-k*0.08);g.lineTo(k*0.24,-k*0.08);g.closePath();g.fill();
g.lineWidth=2;g.beginPath();g.moveTo(-m+2,-m+1);g.lineTo(m-2,-m+1);g.stroke();g.restore();}
// A tile the plan sheet asks something of: its tint and its frame, dashed where nothing is built yet.
function bSheetMark(g,v,px,py,k){var S=own(BSH,v);if(!S)return;g.save();g.fillStyle=S[0];g.fillRect(px,py,k,k);g.strokeStyle=S[1];
if(v=='-'){g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(px+1.5,py+1.5,k-3,k-3);}
else{g.lineWidth=v=='~'?2:1;g.strokeRect(px+g.lineWidth/2+1,py+g.lineWidth/2+1,k-g.lineWidth-2,k-g.lineWidth-2);}
g.restore();}
// What the plan asks of the tile: its piece, or for boards, roofing or a floor alone a small mark of it.
function bPlanned(g,P,c,r,px,py,k,faint){var p=bch(P,c,r),m=Math.round(k*0.3),i,n;
if(!own(BSN,p)){if(bKind(p))bPiece(g,p,px,py,k,bAcross(P,c,r),faint,bFace(P,c,r,p));return;}
g.save();g.globalAlpha=g.globalAlpha*(faint||1)*0.7;g.strokeStyle=BLIGHT;g.fillStyle=BLIGHT;g.lineWidth=1;g.beginPath();
if(p=='r'){g.moveTo(px+k/2,py+m);g.lineTo(px+k-m,py+k-m);g.lineTo(px+m,py+k-m);g.closePath();g.stroke();}
else if(p=='l'){n=Math.max(2,Math.round((k-2*m)/4));for(i=0;i<=n;i++){g.moveTo(px+m,py+m+Math.round(i*(k-2*m)/n)+0.5);g.lineTo(px+k-m,py+m+Math.round(i*(k-2*m)/n)+0.5);}g.stroke();}
else g.strokeRect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);
g.restore();}
// Words in the middle of the glass, broken to its width.
function bWords(g,t,W,H){var w=String(t).toUpperCase().split(' '),L=[],l='',i;g.fillStyle=C.dim;g.textAlign='center';g.textBaseline='middle';g.font='13px '+FONT;
for(i=0;i<w.length;i++){if(l&&g.measureText(l+' '+w[i]).width>W-24){L.push(l);l=w[i];}else l=l?l+' '+w[i]:w[i];}
if(l)L.push(l);for(i=0;i<L.length;i++)g.fillText(L[i],W/2,H/2+(i-(L.length-1)/2)*18);}
function bDraw(d,E,G,over,pg,hs){
var sup=pg=='SUPPORT',svc=pg=='SERVICES',wat=pg=='WATER',exi=pg=='EXITS',she=pg=='SHEET',flat=svc||exi||she,a,v;
var box=$('bp_box'),cv=$('bp_cv'),W=box.clientWidth,H=box.clientHeight,w=Number(d.w)||0,h=Number(d.h)||0,c,r,f,p,gr,px,py,gf,gp,i;
BLD.geo=null;if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.globalAlpha=1;g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='miter';g.lineCap='butt';if(g.setLineDash)g.setLineDash([]);
if(!E||w<1||h<1){g.fillStyle=C.dim;g.textAlign='center';g.textBaseline='middle';g.font='13px '+FONT;g.fillText(String(d.none||'Reading the building...').toUpperCase(),W/2,H/2);return;}
if(she&&!d.sheet){bWords(g,'Hold a pegged-out or traced house plan to check it against the building',W,H);return;}
var k=Math.max(6,Math.min(46,Math.floor((W-16)/w),Math.floor((H-16)/h))),ox=Math.round((W-k*w)/2),oy=Math.round((H-k*h)/2),q={ox:ox,oy:oy,k:k,w:w,h:h};
BLD.geo=q;
var held={};for(i=0;i<hs.length;i++)held[hs[i][0]+','+hs[i][1]]=1;
for(r=0;r<h;r++)for(c=0;c<w;c++){px=ox+c*k;py=oy+r*k;f=bch(E.f,c,r);p=bch(E.p,c,r);gr=bch(E.g,c,r);
gf=G?bch(G.f,c,r):' ';gp=G?bch(G.p,c,r):' ';
if(f!=' '){if(sup&&f!='o'){g.fillStyle=own(BGR,gr)?BGR[gr][0]:'#0d1c24';g.fillRect(px,py,k,k);}
else if(wat&&f!='o')bWater(g,bch(E.a,c,r),px,py,k);
else if(flat&&f!='o'){g.fillStyle=BSV.floor;g.fillRect(px,py,k,k);}
else bFloor(g,f,px,py,k);}
else if(gf!=' '&&gf!='o'&&!over){g.globalAlpha=flat?0.1:sup||wat?0.14:0.26;bFloor(g,gf,px,py,k);g.globalAlpha=1;}
if(p==' '&&gp!=' '){
if(!over&&(gp=='U'||gp=='H'||gp=='^')){g.globalAlpha=svc||wat?0.3:0.75;bOpening(g,px,py,k);g.globalAlpha=1;if(exi)bWayMark(g,'v',px,py,k);}
else if(gp!='v'&&gp!='x'&&gp!='f'&&gp!='E')bPiece(g,gp,px,py,k,bAcross(G.p,c,r),sup&&held[c+','+r]?0.7:wat||flat?0.16:0.3,bFace(G.p,c,r,gp));}
if(p!=' ')bPiece(g,p,px,py,k,bAcross(E.p,c,r),sup?0.8:svc||she?0.3:wat?0.55:exi&&!bWay(p)?0.3:0,bFace(E.p,c,r,p));}
// the grid, the sheet's edge and the tiles at fault
g.strokeStyle='rgba(159,232,240,0.07)';g.lineWidth=1;g.beginPath();
for(i=1;i<w;i++){g.moveTo(ox+i*k+0.5,oy);g.lineTo(ox+i*k+0.5,oy+h*k);}for(i=1;i<h;i++){g.moveTo(ox,oy+i*k+0.5);g.lineTo(ox+w*k,oy+i*k+0.5);}g.stroke();
g.strokeStyle=C.ring;g.strokeRect(ox-0.5,oy-0.5,w*k+1,h*k+1);
if(sup&&hs.length)bRings(g,hs,q,E.f);
if(svc){for(r=0;r<h;r++)for(c=0;c<w;c++)bRun(g,E.v,c,r,ox+c*k,oy+r*k,k);
for(r=0;r<h;r++)for(c=0;c<w;c++){v=bch(E.v,c,r);if(v==' '||v=='c'||v=='s'||v=='p')continue;px=ox+c*k;py=oy+r*k;bSvSym(g,v,px,py,k);
if(v=='!'||v=='?'){g.strokeStyle=C.red;g.lineWidth=2;g.strokeRect(px+1,py+1,k-2,k-2);}}}
if(she&&E.ps instanceof Array)for(r=0;r<h;r++)for(c=0;c<w;c++){v=bch(E.ps,c,r);if(!own(BSH,v))continue;px=ox+c*k;py=oy+r*k;
bSheetMark(g,v,px,py,k);bPlanned(g,E.pp,c,r,px,py,k,v=='+'?0:v=='~'?0.75:0.45);}
if(exi)for(r=0;r<h;r++)for(c=0;c<w;c++){px=ox+c*k;py=oy+r*k;p=bch(E.p,c,r);
if(bch(E.x,c,r)=='h'){bStep(g,px,py,k,bOut(E.f,c,r));bWayMark(g,'h',px,py,k);}else if(bWay(p))bWayMark(g,p,px,py,k);}
g.strokeStyle=C.red;g.lineWidth=2;if(pg=='PLAN'||sup)for(r=0;r<h;r++)for(c=0;c<w;c++)if(bch(E.g,c,r)=='r'){px=ox+c*k;py=oy+r*k;g.strokeRect(px+2,py+2,k-4,k-4);
g.beginPath();g.moveTo(px+2,py+2);g.lineTo(px+k-2,py+k-2);g.moveTo(px+k-2,py+2);g.lineTo(px+2,py+k-2);g.globalAlpha=sup?0.55:0.4;g.stroke();g.globalAlpha=1;}
if(d.me&&Number(d.storey)==Number(d.here)&&d.me[0]>=0&&d.me[1]>=0&&d.me[0]<w&&d.me[1]<h)bMe(g,ox+d.me[0]*k+k/2,oy+d.me[1]*k+k/2,k);
if(BLD.sel){g.strokeStyle=C.hot;g.lineWidth=2;g.strokeRect(ox+BLD.sel[0]*k+1,oy+BLD.sel[1]*k+1,k-2,k-2);}
// north
g.fillStyle=C.dim;g.font='10px '+FONT;g.textAlign='center';g.textBaseline='alphabetic';if(oy>=14)g.fillText('N',ox+w*k/2,oy-4);
}
function bTile(){
var s=BLD.sel,E=BLD.E,pg=BLD.page,h,f,p,G,v,t1='',t2='',c2=C.fg;
if(!s||!E){put('bp_tn','');put('bp_tile','<div class="hint" style="margin:0">Click a tile of the plan to ask '+(own(BASK,pg)||BASK.PLAN)+'.</div>');return;}
f=bch(E.f,s[0],s[1]);p=bch(E.p,s[0],s[1]);
put('bp_tn',(s[0]+1)+', '+(s[1]+1));
// the first line names the tile, the second is what this page says of it
if(pg=='SERVICES'){v=bch(E.v,s[0],s[1]);if(own(BVN,v)){t1=up(BVN[v]);if(own(BVJ,v)){t2=BVJ[v];c2=v=='!'||v=='?'?C.red:bCab(v)?BSV.cable:BSV.shaft;}}else if(f!=' ')t2='NOTHING RUNS HERE',c2=C.dim;}
else if(pg=='WATER'){G=f!=' '&&f!='o'?own(BWA,bch(E.a,s[0],s[1])):null;if(G){t2=G[2];c2=G[1];}}
else if(pg=='SHEET'){v=bch(E.ps,s[0],s[1]);G=own(BSH,v);if(G){p=bch(E.pp,s[0],s[1]);t1='PLAN: '+up(own(BSN,p)||own(BPN,p)||'');t2=G[2];c2=G[1];}else t2=E.plan===undefined||E.plan===null?'THE PLAN DOES NOT REACH THIS STOREY':'NOTHING PLANNED HERE',c2=C.dim;p=bch(E.p,s[0],s[1]);}
else if(pg=='EXITS'){if(bch(E.x,s[0],s[1])=='h'){t1='STEP ONTO THE HILL';t2='A WAY OFF THIS STOREY';c2=C.green;}else if(own(BXW,p)){t2=BXW[p];c2=p=='f'?C.amber:C.green;}}
else{G=own(BGR,bch(E.g,s[0],s[1]));if(G){t2=G[2];c2=G[1];}}
h='<div class="bt1">'+(t1||up(p!=' '?own(BPN,p)||'':f!=' '?own(BFN,f)||'':'nothing here')+(p!=' '&&f!=' '&&f!='o'?' <small>ON '+up(own(BFN,f)||'')+'</small>':''))+'</div>';
if(t2)h+='<div class="bt2" style="color:'+c2+'">'+t2+'</div>';
if(bFishable(pg,p))h+='<div class="bfk"><button id="bp_fc" onclick="bFish(\'fish_cable\')" title="Fish a cable through this wall from a coil you carry, cutting a chase first if it has none: C"><u>C</u>FISH CABLE</button><button id="bp_fp" onclick="bFish(\'fish_pipe\')" title="Work the pipe beside this wall into it with a wrench you carry, cutting a chase first if it has none: P"><u>P</u>FISH PIPE</button></div>';
h+='<div class="bt3">'+esc(BLD.said||'')+'</div>';
put('bp_tile',h);
}
// The answer to a tile asked about stays in the TILE box after the status line lets it go.
function bSaid(t){if(R.kind!='building'||!BLD.ask||!t)return;if(new Date().getTime()-BLD.ask<BLD.askw){BLD.said=String(t);bTile();}BLD.ask=0;BLD.askw=4000;}
// A built wall of the storey stood on, picked on SERVICES: a cable or a pipe can be fished through it.
function bFishable(pg,p){return pg=='SERVICES'&&bKind(p)=='wall'&&p!='X'&&BLD.shown==BLD.here&&!!BLD.sel;}
// Fishing takes a while (a chase first, then the run): its answer may come long after the click.
function bFish(o){var s=BLD.sel;if(!s||!bFishable(BLD.page,bch(BLD.E&&BLD.E.p,s[0],s[1])))return;BLD.said='Working on the wall...';BLD.ask=new Date().getTime();BLD.askw=40000;bTile();go(o,s[0]+','+s[1]);flash(o=='fish_cable'?'bp_fc':'bp_fp');}
function bClick(e){e=e||window.event;var q=BLD.geo,cv=$('bp_cv');if(!q||R.kind!='building')return;
var b=cv.getBoundingClientRect(),c=Math.floor((e.clientX-b.left-q.ox)/q.k),r=Math.floor((e.clientY-b.top-q.oy)/q.k);
if(c<0||r<0||c>=q.w||r>=q.h)return;
BLD.sel=[c,r];BLD.said='';BLD.ask=new Date().getTime();go('inspect',c+','+r);render();}
function bKey(E,G,over,pg,hs,me){
var sup=pg=='SUPPORT',it=[],i,c,vs,strip=false,far=false,order='TSCXDNMRPYQBKWFUH^vxfE',fl='wscneko',h='',note='',room=Math.max(1,Math.floor(($('bp_ksec').clientHeight-22)/17));
if(sup){it.push(['g','g','ROOM TO SPARE'],['g','a','AT ITS LIMIT'],['g','r','SAGGING, HELD BY NOTHING'],['g','n','HULL OR AS LAID']);
for(i=0;i<hs.length;i++)if(Number(hs[i][4])>=2)far=true;
if(hs.length)it.push(['u','','IN REACH OF A SUPPORT']);
if(far)it.push(['d','','A PILLAR OR BEAM']);
if(!hs.length)note=(Number(E.s)||0)<0||!(Number(E.lv)||0)&&!(Number(E.s)||0)?'The ground carries this storey.':'No support is seen under this storey.';}
else if(pg=='SERVICES'){vs=E.v instanceof Array?E.v.join(''):'';order='cpsudb!UDB?';
for(i=0;i<order.length;i++){c=order.charAt(i);if(vs.indexOf(c)>=0)it.push(['v',c,BVK[c]]);}
if(!it.length)note='Nothing runs through this storey.';
// a short key keeps the faults: they go first
if(it.length>room)it.sort(function(x,y){return (y[1]=='!'||y[1]=='?'?1:0)-(x[1]=='!'||x[1]=='?'?1:0);});}
else if(pg=='WATER'){for(i=0;i<5;i++)it.push(['a',String(i),BWA[i][2]]);
// no room for the five bands: one row of them, shallow to deep
if(room<5){for(i=0;i<5;i++)h+='<canvas id="bpk'+i+'" width="16" height="16" style="margin-right:'+(i<4?2:7)+'px"></canvas>';h='<div class="bl">'+h+'<span>DRY TO FULL</span></div>';room=5;strip=true;}}
else if(pg=='SHEET'){if(E.ps instanceof Array)it.push(['q','+',BSH['+'][2]],['q','~',BSH['~'][2]],['q','-',BSH['-'][2]]);
else note='Not on the plan.';
if(me)it.push(['m','','YOU']);}
else if(pg=='EXITS'){order='^vxfUHD';vs=E.p.join('');
if(E.x instanceof Array&&E.x.join('').indexOf('h')>=0)it.push(['h','','STEP ONTO THE HILL']);
for(i=0;i<order.length;i++){c=order.charAt(i);if(vs.indexOf(c)>=0)it.push(['w',c,up(BPN[c])]);}
if(!it.length)note='No way up, down or out is seen on this storey.';
if(me)it.push(['m','','YOU']);}
else{if(me)it.push(['m','','YOU']);
for(i=0;i<order.length;i++){c=order.charAt(i);if(E.p.join('').indexOf(c)>=0)it.push(['p',c,up(BPN[c])]);}
for(i=0;i<fl.length;i++){c=fl.charAt(i);if(own(BFN,c)&&E.f.join('').indexOf(c)>=0)it.push(['f',c,up(BFN[c])]);}
if(G)it.push(['b','',over?'GROUND FLOOR, FAINT':'STOREY BELOW, FAINT']);}
if(note)room--;if(it.length>room)it=it.slice(0,Math.max(0,room));
if(!strip)for(i=0;i<it.length;i++)h+='<div class="bl"><canvas id="bpk'+i+'" width="16" height="16"></canvas><span>'+it[i][2]+'</span></div>';
if(note)h+='<div class="hint" style="margin-top:3px">'+note+'</div>';
if(PUT.bp_key===h)return;put('bp_key',h);
for(i=0;i<it.length;i++){var g=$('bpk'+i).getContext('2d'),t=it[i][0];c=it[i][1];g.fillStyle=t=='p'||t=='m'||t=='b'?'#0d1c24':t=='v'||t=='w'||t=='h'||t=='q'?BSV.floor:C.bg;g.fillRect(0,0,16,16);
if(t=='q')bSheetMark(g,c,0,0,16);else
if(t=='v'){if(c=='c'||c=='s')bSeg(g,c=='c',0,8,16,8,16);else if(c=='p')bPSeg(g,0,8,16,8,16);else bSvSym(g,c,0,0,16);}
else if(t=='a')bWater(g,c,0,0,16);
else if(t=='h'){bStep(g,0,0,16,[0,-1]);}
else if(t=='w'){bPiece(g,c,0,0,16,true,0,[0,-1]);bWayMark(g,c,0,0,16);}
else if(t=='g'){g.fillStyle=BGR[c][0];g.fillRect(0,0,16,16);if(c=='r'){g.strokeStyle=C.red;g.lineWidth=2;g.strokeRect(2,2,12,12);}}
else if(t=='u'){g.fillStyle='rgba(159,232,240,0.2)';g.fillRect(0,0,16,16);g.strokeStyle=C.mid;g.lineWidth=1;g.strokeRect(0.5,0.5,15,15);}
else if(t=='d'){g.strokeStyle=C.hot;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(2.5,2.5,11,11);if(g.setLineDash)g.setLineDash([]);g.fillStyle=C.hot;g.beginPath();g.moveTo(8,5);g.lineTo(11,8);g.lineTo(8,11);g.lineTo(5,8);g.closePath();g.fill();}
else if(t=='m')bMe(g,8,8,16);
else if(t=='p')bPiece(g,c,0,0,16,true,0,[0,-1]);
else if(t=='f')bFloor(g,c,0,0,16);
else if(t=='b')bPiece(g,'S',0,0,16,true,0.3,null);}
}
function building(d){
var pg=own(BASK,String(R.page))?String(R.page):'PLAN',sup=pg=='SUPPORT',host=$('p_building_'+pg),body=$('bp_body'),i,h='',fn;
if(BLD.page!=pg){BLD.page=pg;BLD.said='';BLD.ask=0;}
if(body.parentNode!=host)host.appendChild(body);
var rv=Number(d.rev)||0;
if(d.storeys instanceof Array){BLD.storeys=d.storeys;BLD.rev=rv;}
if(d.supports instanceof Array){BLD.supports=d.supports;BLD.supRev=rv;}
if(!d.none&&rv&&(!BLD.storeys||BLD.rev!=rv||(sup&&(!BLD.supports||BLD.supRev!=rv)))){var snow=new Date().getTime();if(snow-BLD.syncAt>=2000){BLD.syncAt=snow;go('sync',String(rv));}}
// the faults of the page shown; a reading without them falls back to SUPPORT's
var fby=d.faults_by&&own(d.faults_by,pg);
var S=BLD.storeys||[],names=d.names||[],faults=fby instanceof Array?fby:d.faults||[],n=Number(d.storey)||1,here=Number(d.here)||0,E=d.none?null:S[n-1]||null,size=d.w+'x'+d.h;
if(E&&!(E.f instanceof Array&&E.p instanceof Array))E=null;
if(BLD.shown!=n||BLD.size!=size||!E){BLD.shown=n;BLD.size=size;BLD.sel=null;BLD.said='';BLD.ask=0;}
BLD.here=here;
BLD.E=E;
// what shows faint under it: the storey below, or over a storey under the floor the ground floor's walls
var G=null,over=false,bad=E?(pg=='EXITS'?(E.noexit?1:0):Number(faults[n-1])||0):0;
if(E){if((Number(E.s)||0)<0){over=true;for(i=0;i<S.length;i++)if(S[i]&&S[i].lv==E.lv&&!S[i].s)G=S[i];}
else if((Number(E.s)||0)>0||(Number(E.lv)||0)>0)G=S[n-2]||null;}
if(G&&!(G.f instanceof Array&&G.p instanceof Array))G=null;
var hs=E&&sup?bHolders(E):[];
var slim=$('bp_main').clientWidth<520;
var sub={SUPPORT:'WHAT HOLDS IT UP',SERVICES:'CABLES, PIPES AND SHAFTS',WATER:'STANDING WATER',EXITS:'WAYS OFF IT'};
// the sheet and the plan storey it shows here; a long name gives way to the storey alone
if(pg=='SHEET'&&E&&d.sheet){var ps=E.plan===undefined||E.plan===null?'':up(E.plan_name||'storey '+E.plan);
sub.SHEET=!ps?'THE PLAN DOES NOT REACH THIS STOREY':(String(d.sheet).length+ps.length>Math.floor(($('bp_main').clientWidth-200)/8.8)-String(names[n-1]||'').length-5?'PLAN':up(d.sheet))+', '+ps;}
var bw=!bad?'':pg=='SHEET'?bad+(slim?' LEFT':' TO BUILD'):pg=='EXITS'?'NO WAY OFF':pg=='WATER'?bad+(slim?' DEEP':bad==1?' TILE IN DEEP WATER':' TILES IN DEEP WATER'):pg=='SERVICES'?bad+(slim?' LOOSE':' JOINED TO NOTHING'):bad+(slim?'':bad==1?' TILE':' TILES')+' AT FAULT';
put('bp_h',(E?up(names[n-1]||'Storey '+n):pg)+(E&&own(sub,pg)&&!slim?' - '+sub[pg]:'')+'<span>'+bw+(bad&&E&&!slim?' &middot; ':'')+(E&&!(slim&&bad)?d.w+' x '+d.h+(slim?'':' TILES'):'')+'</span>');
for(i=names.length-1;i>=0;i--){fn=Number(faults[i])||0;h+='<div class="bs'+(i+1==n?' on':'')+'" onclick="bGo(\'storey\','+(i+1)+')" title="'+esc(names[i])+(i+1==here?', where you are':'')+(fn>0?pg=='EXITS'?', no way off':pg=='SHEET'?', '+fn+' to build':', '+fn+' at fault':'')+'"><span class="bn">'+up(names[i])+'</span>'+(fn>0?'<span class="bf"'+(pg=='SHEET'?' style="color:#ffb53d"':'')+'><i'+(pg=='EXITS'?' style="margin-right:0"':pg=='SHEET'?' style="background:#ffb53d"':'')+'></i>'+(pg=='EXITS'?'':fn)+'</span>':'')+(i+1==here?'<span class="bu">YOU</span>':'')+'</div>';}
var list=$('bp_list'),ksec=$('bp_ksec'),Hs=$('bp_side').clientHeight,was=PUT.bp_list,on,warn=$('bp_warn'),won=!!(E&&pg=='EXITS'&&E.noexit),cv=$('bp_cv'),ask='Click a tile to ask '+BASK[pg];
if(warn.style.display!=(won?'':'none'))warn.style.display=won?'':'none';
if(cv.title!=ask)cv.title=ask;
put('bp_list',h||'<div class="hint" style="margin:0 0 4px 0">No storey to list.</div>');
// a short window or a tall building: the tile box shrinks, then the key gives way to the list, then the list scrolls
$('bp_tile').style.height=((Hs<400?56:108)+(BLD.sel&&E&&bFishable(pg,bch(E.p,BLD.sel[0],BLD.sel[1]))?(Hs<400?32:44):0))+'px';
var avail=Hs-($('bp_ssec').offsetHeight-list.offsetHeight+6)-($('bp_tsec').offsetHeight+6)-(won?warn.offsetHeight+6:0),need=Math.max(1,names.length)*23,keyOn=avail-need>=56;
ksec.style.display=keyOn?'':'none';list.style.maxHeight=Math.max(46,keyOn?need:avail)+'px';
if(was!==h&&list.scrollHeight>list.clientHeight){on=(names.length-n)*23;if(on<list.scrollTop||on+21>list.scrollTop+list.clientHeight)list.scrollTop=Math.max(0,on-Math.floor(list.clientHeight/2)+10);}
put('bp_sn',names.length?n+' OF '+names.length:'');
var cls=function(id,off){var e=$(id),w=(id=='bp_here'?'wide':'')+(off?' dimk':'');if(e.className.replace(' hit','')!=w)e.className=w;};
cls('bp_up',!E||n>=names.length);cls('bp_down',!E||n<=1);cls('bp_here',!E||n==here);cls('bp_trace',!E||n!=here);cls('bp_designer',!E);
bDraw(d,E,G,over,pg,hs);
bTile();
if(E&&keyOn&&(pg!='SHEET'||d.sheet))bKey(E,G,over,pg,hs,n==here);else put('bp_key','');
}
function bSay(d){
if(d.none)return String(d.none);
if(R.page=='SUPPORT')return 'Floors by how they are held: green with a storey to spare, amber at the limit, red sagging or held by nothing. Lit tiles are within reach of the supports under this storey.';
if(R.page=='SERVICES')return 'Cables are yellow lines, pipes blue and line shafts pale bars. A ring is a cable riser, a square a gear box, its arrow the storey it joins. Red joins nothing. Click a wall near you to fish a cable or pipe through it.';
if(R.page=='WATER')return 'Floors by the water standing on them, from dry through deepening blue to full to the ceiling. Click a tile to ask how deep it stands.';
if(R.page=='SHEET')return d.sheet?'The house plan in your hand against what stands here: green is built as planned, amber partly, a dashed frame not yet. Click a tile to ask what is still wanted.':'Hold a pegged-out or traced house plan to check it against the building.';
if(R.page=='EXITS')return 'The ways off this storey in green, the rest faint: ways up and down, stairs, ladders, doors and steps onto the hill beside. Folded stairs are amber.';
return 'One storey as a floor plan, north up, the storey under it drawn faint. Click a tile to ask what stands on it. PageUp and PageDown change the storey, Home is your own.';
}

// ---- the safehouse (home_mfd.dm): HOME
// Names are players' words: always through esc(), never into a script. A row's order is found by its number in the reading.
// Orders that take something away go only on a second press of the same key within three seconds.
var HMASK=null;
function hmAsking(k){if(HMASK&&new Date().getTime()-HMASK.t>=3000)HMASK=null;return !!HMASK&&HMASK.k==k;}
function hmTwice(k){if(hmAsking(k)){HMASK=null;return true;}HMASK={k:k,t:new Date().getTime()};setTimeout(function(){if(SHOWN=='home/HOME')render();},3050);render();return false;}
function hmClaim(){var d=R.d||{};if(d.why||d.here!='free'){if(d.why)mfdSay(d.why);return;}go('claim');flash('hm_claim');}
function hmGo(){var H=(R.d||{}).home;if(!H)return;var o=H.keeper?'giveup':'leave';if(hmTwice(o)){go(o);flash('hm_go');}}
function hmFight(){var F=(R.d||{}).fight;if(!F||!F.can)return;if(hmTwice('fight')){go('fight');flash('hm_fight');}}
function hmRow(l,i,o){var x=l?l[i]:null;if(!x)return;if(o=='remove'&&!hmTwice('r'+x.id))return;go(o,x.id);}
function hmPerson(i){hmRow(((R.d||{}).home||{}).people,i,'remove');}
function hmNear(i){hmRow((R.d||{}).near,i,'ask');}
function hmAnswer(i,o){hmRow((R.d||{}).asks,i,o);}
function home(d){
var H=d.home,ps=H?H.people||[]:[],ns=d.near||[],as=d.asks||[],i,h='',X,ask,free=d.inside&&d.here=='free',e=$('hm_here');
e.className=!d.inside?'un':d.here=='yours'?'ok':d.here=='taken'?'no':'';
put('hm_here',!d.inside?'NOT IN A BUILDING':d.here=='yours'?'YOUR SAFEHOUSE':d.here=='taken'?'SOMEONE LIVES HERE':'UNCLAIMED');
put('hm_size',d.inside&&d.size?'<span class="k">SIZE</span>'+Math.round(Number(d.size[0])||0)+' x '+Math.round(Number(d.size[1])||0)+' TILES':'');
put('hm_text',!d.inside?'Go into a building to see whether it can be claimed.':free?(d.why?esc(d.why):'Claim it and you can ask others to live here with you.'):'');
$('hm_text').style.display=!d.inside||free?'block':'none';
var F=d.fight||null;put('hm_ft',F?esc(F.text):'');$('hm_ft').style.display=F?'block':'none';ask=hmAsking('fight');e=$('hm_fight');e.style.display=F&&F.can?'block':'none';e.className=ask?'ask':'';put('hm_fight',ask?'SURE? PRESS AGAIN':'FIGHT FOR THIS PLACE');
$('hm_claim').style.display=free?'block':'none';$('hm_claim').className=d.why?'dis':'';
put('hm_way',H?'<span class="k">WHERE</span>'+rmDir(H.dir)+(H.dir=='here'?'':'<span class="rdd" style="margin-left:8px">'+up(H.rough)+'</span>'):'<span class="dim">NONE</span>');
put('hm_mt',!H?'Claim a building, or have someone who keeps one ask you in.':(H.keeper?'You keep it: you say who lives there. Giving it up ends it for everyone.':'Its keeper says who lives there.')+(Number(H.days)>0?' If nobody who lives there comes online for '+Math.round(Number(H.days))+' real days, it can be claimed again.':''));
e=$('hm_go');e.style.display=H?'block':'none';
if(H){ask=hmAsking(H.keeper?'giveup':'leave');e.className=ask?'ask':'';put('hm_go','<small>G</small>'+(ask?'SURE? PRESS AGAIN':H.keeper?'GIVE IT UP':'LEAVE IT'));}
for(i=0;i<ps.length;i++){X=ps[i]||{};ask=hmAsking('r'+X.id);h+='<div class="hmr"><span class="rn" title=\''+esc(X.name)+'\'>'+esc(X.name)+'</span>'+(X.you?tag('you',C.green):'')+(X.keeper?tag('keeper',C.amber):'')+(H.keeper&&!X.you?'<button class="rk'+(ask?' ask':'')+'" onclick="hmPerson('+i+')" title="Take them off the list: press twice">'+(ask?'SURE?':'REMOVE')+'</button>':'')+'</div>';}
put('hm_pn',ps.length?String(ps.length):'');put('hm_people',h||'<div class="rnone">You have no safehouse.</div>');
h='';for(i=0;i<ns.length;i++){X=ns[i]||{};h+='<div class="hmr"><span class="rn" title=\''+esc(X.name)+'\'>'+esc(cap(X.name))+'</span>'+(X.asked?tag('asked',C.dim):'<button class="rk" onclick="hmNear('+i+')" title="Ask them to live there with you">ASK IN</button>')+'</div>';}
$('hm_nsec').style.display=H&&H.keeper?'block':'none';put('hm_nn',ns.length?String(ns.length):'');put('hm_near',h||'<div class="rnone">Stand beside someone to ask them in.</div>');
h='';for(i=0;i<as.length;i++){X=as[i]||{};h+='<div class="hmr"><span class="rn" title=\''+esc(X.by)+'\'>'+esc(cap(X.by))+'</span>'+rmDir(X.dir)+'<button class="rk" onclick="hmAnswer('+i+',\'accept\')" title="Live there. Everyone who lives there will read your name.">ACCEPT</button><button class="rk" onclick="hmAnswer('+i+',\'decline\')">DECLINE</button></div>';}
$('hm_ask').style.display=as.length?'block':'none';put('hm_an',as.length>1?String(as.length):'');put('hm_asks',h);
}

// ---- the grid control panel (/obj/structure/grid_panel): GRID
// One electrical grid from the operator's console. Names and statuses are the game's and
// players' words: always through esc(), never into a script. A row's order is found by the
// row's number in the reading. Nothing is kept in the window between readings.
var GDIR={north:'N',northeast:'NE',east:'E',southeast:'SE',south:'S',southwest:'SW',west:'W',northwest:'NW'};
var GTIER={LV:'LOW VOLTAGE',MV:'MEDIUM VOLTAGE',HV:'HIGH VOLTAGE'};
var GHZ=[45,51,50,49.5,50.1];
function gdN(n){n=Number(n);return isNaN(n)?0:n;}
function gdFig(n){n=gdN(n);var a=Math.abs(n);return a>=10000?num(n/1000,1):num(n,a<100&&Math.round(n*10)%10?1:0);}
function gdUnit(n){return Math.abs(gdN(n))>=10000?'MW':'KW';}
function gdKw(n){return gdFig(n)+'<small>'+gdUnit(n)+'</small>';}
function gdSign(n,p){n=gdN(n);return (n>0?'+':n<0?'-':'')+num(Math.abs(n),p);}
function gdCell(k,v,c){return '<div class="gdc"><span class="k">'+k+'</span><span class="v'+(c?' '+c:'')+'">'+v+'</span></div>';}
function gdToggle(i){var ds=(R.d||{}).devices||[],X=ds[i];if(R.kind!='grid'||R.page!='GRID'||!X||!gdN(X.switchable))return;go('toggle',X.id);flash('gd_t'+i);}
function gdDevice(X,i){
var kind=String(X.kind||''),k=kind=='fuse'||kind=='breaker'||kind=='isolator'?kind:'breaker',trip=!!gdN(X.tripped),open=trip||!!gdN(X.open),set=gdN(X.setting),S=X.sync,dir=String(X.dir||''),a=own(RDIR,dir),dist=Math.round(gdN(X.dist)),here=dir=='here',h,st,ang,ok;
st=trip?(k=='fuse'?'BLOWN':'TRIPPED'):open?'OPEN':'CLOSED';
h='<div class="gdd"><div class="gdr"><i class="gsy '+k+' '+(trip?'o t':open?'o':'c')+'" title="'+up(kind||k)+', '+st+'"><u></u><b></b></i>';
h+='<div class="gdn"><span class="a" title=\''+esc(X.name||'')+'\'>'+esc(X.name||k)+'</span><span class="b">'+up(kind||k)+'</span></div>';
h+='<span class="gdst"><span class="tag'+(trip?' bad':open?' dim':'')+'">'+st+'</span></span>';
h+='<span class="gdset">'+(set>0?gdKw(set):'')+'</span>';
h+=here?'<i class="ra at"></i>':a===undefined?'<i class="ra" style="visibility:hidden"></i>':'<i class="ra" title="'+up(dir)+'" style="-ms-transform:rotate('+a+'deg);transform:rotate('+a+'deg)"></i>';
h+='<span class="gdw'+(here?' amb':'')+'">'+(here?'HERE':(own(GDIR,dir)||'')+(dist>0?' '+dist:''))+'</span>';
if(gdN(X.switchable)){ok=!open||!S||!!gdN(S.ok);
h+='<button class="rk'+(ok?'':' warn')+'" id="gd_t'+i+'" onclick="gdToggle('+i+')" title="'+(open?(ok?'Close it from here':'Out of step: closing it now trips it at once'):'Open it from here')+'">'+(open?'CLOSE':'OPEN')+'</button>';}
else h+='<span class="gdh" title="Worked by hand at the device">BY HAND</span>';
h+='</div>';
if(open&&S&&typeof S=='object'){ok=!!gdN(S.ok);ang=Math.max(-180,Math.min(180,gdN(S.angle)));
h+='<div class="gdy'+(ok?' ok':'')+'"><span class="gdsc" title="Synchroscope: in step at the top"><b style="-ms-transform:rotate('+ang+'deg);transform:rotate('+ang+'deg)"></b></span><span class="f">'+num(S.a,2)+' / '+num(S.b,2)+'<small>HZ</small></span><span class="gdg"><span class="k">SLIP</span>'+num(Math.abs(gdN(S.a)-gdN(S.b)),2)+'<span class="k" style="margin-left:12px">ANGLE</span>'+gdSign(ang,0)+'<small>DEG</small></span><span class="tag">'+(ok?'IN STEP':'OUT OF STEP')+'</span></div>';}
return h+'</div>';
}
function gdConverter(X){
var feeds=String(X.side||'')=='in',out=Math.max(0,gdN(X.output)),inp=Math.max(0,gdN(X.input)),rat=Math.max(0,gdN(X.rating)),f=rat>0?out/rat:0,st=String(X.status===null||X.status===undefined?'':X.status),h;
h='<div class="gdv"><div class="gdvh"><i class="gda '+(feeds?'fi':'fo')+'"><u></u><b></b></i><span class="gdvd'+(feeds?' fi':'')+'" title="'+(feeds?'Feeds this grid':'Draws from this grid')+'">'+(feeds?'IN':'OUT')+'</span><span class="rn" title=\''+esc(X.name||'')+'\'>'+esc(X.name||'converter')+'</span></div>';
h+='<div class="gdvm"><div class="bar"><i style="width:'+Math.round(wkFrac(f)*1000)/10+'%'+(f>1?';background:#ff5d4a':f>0.85?';background:#ffb53d':'')+'"></i></div><span'+(f>1?' class="bad"':f>0.85?' class="amb"':'')+'>'+(rat>0?Math.round(f*100)+'%':'-')+'</span></div>';
h+='<div class="gdvf"><span><span class="k">DRAWS</span>'+gdFig(inp)+'</span><span><span class="k">GIVES</span>'+gdFig(out)+'</span><span><span class="k">RATED</span>'+(rat>0?gdFig(rat)+' '+gdUnit(rat):'-')+'</span></div>';
h+='<div class="gdvs'+(st?'':' run')+'">'+(st?esc(cap(st)):'RUNNING')+'</div>';
return h+'</div>';
}
function gridPage(d){
var cur=String(d.current||''),dead=cur!='AC'&&cur!='DC',tier=String(d.tier||''),sup=Math.max(0,gdN(d.supply)),dem=Math.max(0,gdN(d.demand)),rat=Math.max(0,gdN(d.rating)),hz=gdN(d.frequency),sag=!!gdN(d.sagging),ov=!!gdN(d.overload),idle=Math.max(0,gdN(d.idle)),loss=Math.max(0,gdN(d.loss)),ds=d.devices||[],cs=d.converters||[],top=Math.max(sup,dem,rat),ld=rat>0?dem/rat:-1,sh=dem>sup,i,h,n,c,X;
put('gd_bn',dead?'DEAD':sh||ov?'<b style="font-weight:normal;background:#04090c;color:#ff7a66;padding:0 5px">'+(ov?'OVERLOAD':'SHORT OF SUPPLY')+'</b>':sag?'<b style="font-weight:normal;background:#04090c;color:#ffc869;padding:0 5px">SAGGING</b>':'LIVE');
put('gd_b1','<div id="gd_cur"'+(dead?' class="dead"':'')+'>'+(dead?'DEAD':cur)+'</div><span class="k">'+(dead?'NO CURRENT':cur=='AC'?'ALTERNATING CURRENT':'DIRECT CURRENT')+'</span><div id="gd_tier">'+(own(GTIER,tier)?'<span class="tag">'+tier+'</span>'+GTIER[tier]:'')+'</div>');
if(cur=='AC'&&hz>0){h='<div id="gd_hzh"><span class="k">FREQUENCY</span>'+(sag?'<span class="tag">SAGGING</span>':'')+'</div><div id="gd_hz"'+(sag?' class="amb"':'')+'>'+num(hz,2)+'<small>HZ</small></div><div class="gdfs'+(sag?' sag':'')+'"><u style="left:'+(GHZ[3]-GHZ[0])/(GHZ[1]-GHZ[0])*100+'%;width:'+(GHZ[4]-GHZ[3])/(GHZ[1]-GHZ[0])*100+'%"></u>';
for(n=GHZ[0];n<=GHZ[1];n++){c=(n-GHZ[0])/(GHZ[1]-GHZ[0])*100;h+='<i'+(n==GHZ[2]?' class="n"':'')+' style="left:'+c+'%"></i><em style="left:'+c+'%">'+n+'</em>';}
h+='<b style="left:'+Math.round(wkFrac((hz-GHZ[0])/(GHZ[1]-GHZ[0]))*1000)/10+'%"></b></div>';}
else h='<div id="gd_hzh"><span class="k">FREQUENCY</span></div><div id="gd_hz" class="no">'+(dead?'- -':'NONE')+'</div><div class="hint" style="margin-top:2px">'+(dead?'A dead grid has no frequency.':cur=='DC'?'Direct current has no frequency.':'No frequency is read.')+'</div>';
put('gd_b2',h);
c=ov||sh||ld>1?'#ff5d4a':ld>0.85?'#ffb53d':'';
h='<div class="gr"><span class="k">DEMAND AGAINST SUPPLY</span><span class="v'+(sh?' bad':'')+'">'+gdFig(dem)+'<small>OF</small> '+gdKw(sup)+'</span></div>';
h+='<div class="bar"><i style="width:'+(top>0?Math.round(wkFrac(dem/top)*1000)/10:0)+'%'+(c?';background:'+c:'')+'"></i>'+(top>0?'<b class="g2" style="left:'+sup/top*100+'%"></b>':'')+(rat>0?'<b style="left:'+rat/top*100+'%"></b>':'')+'</div>';
h+='<div id="gd_leg"><span><i></i>SUPPLY '+gdFig(sup)+' '+gdUnit(sup)+'</span><span><i class="r"></i>'+(rat>0?'WEAKEST CABLE '+gdFig(rat)+' '+gdUnit(rat):'CABLE RATING UNKNOWN')+'</span></div>';
h+='<div class="gdcs">'+gdCell('LOADING',ld<0?'-':Math.round(ld*100)+'<small>%</small>',ld>1||ov?'bad':ld>0.85?'amb':'')+gdCell(sh?'SHORT':'SPARE',gdKw(Math.abs(sup-dem)),sh?'bad':'')+gdCell('LINE LOSS',num(loss,loss<10&&Math.round(loss*10)%10?1:0)+'<small>%</small>',loss>=10?'amb':'')+gdCell('IDLE',gdKw(idle),idle>0?'amb':'dim')+'</div>';
put('gd_b3',h);
h='';
if(ov)h+='<div class="w bad">CABLE OVERLOAD &middot; the weakest cable is overheating: shed load or open a breaker</div>';
if(sh)h+='<div class="w bad">SHORT OF SUPPLY &middot; the loads ask '+gdFig(dem-sup)+' '+gdUnit(dem-sup)+' more than the grid has</div>';
if(sag)h+='<div class="w amb">FREQUENCY SAGGING &middot; loads are about to be shed: raise the supply or drop load</div>';
if(idle>0)h+='<div class="w amb">'+gdFig(idle)+' '+gdUnit(idle)+' IDLE &middot; sources on the wrong current give this grid nothing</div>';
put('gd_msgs',h);
h='';n=0;for(i=0;i<ds.length;i++){X=ds[i]||{};if(gdN(X.tripped))n++;h+=gdDevice(X,i);}
put('gd_dn',ds.length?(n?'<b style="font-weight:normal;background:#04090c;color:#ff7a66;padding:0 5px">'+n+' TRIPPED</b> ':'')+ds.length:'');
put('gd_dev',h||'<div class="gdnone">NO SWITCHGEAR<small>The fuses, breakers and isolators on this grid or at its edge are listed here.</small></div>');
h='';for(i=0;i<cs.length;i++)h+=gdConverter(cs[i]||{});
put('gd_cn',cs.length?String(cs.length):'');
put('gd_conv',h||'<div class="gdnone">NONE<small>Transformers and converters that feed this grid or draw from it are listed here.</small></div>');
}
function gridSay(d){
var cur=String(d.current||'');
if(cur!='AC'&&cur!='DC')return 'The grid is dead: nothing feeds it. Its switchgear is still listed, and a breaker or isolator can be closed from here.';
return 'On the bar the green mark is the supply and the red one the weakest cable. OPEN and CLOSE work a breaker or isolator from here; a fuse is changed by hand. Close on a green synchroscope only.';
}
mfdMountHtml("<div class='pg' id='p_building_PLAN'><div id='bp_body' style='display:flex;height:100%'>\n<div class='col' id='bp_main'>\n<div class='sec secf'><h2 id='bp_h'>PLAN</h2><div class='cvbox' id='bp_box'><canvas id='bp_cv' width='10' height='10' onclick='bClick(event)' title='Click a tile to ask about it'></canvas></div></div>\n</div>\n<div class='col' id='bp_side'>\n<div class='sec' id='bp_ssec'><h2>STOREYS <span id='bp_sn'></span></h2><div class='in' style='padding-bottom:1px'><div class='scr' id='bp_list'></div><div class='pad' id='bp_keys'><button id='bp_up' onclick=\"bGo('up')\" title='Show the storey above: PageUp or the up arrow'><u>PGUP</u>UP</button><button id='bp_down' onclick=\"bGo('down')\" title='Show the storey below: PageDown or the down arrow'><u>PGDN</u>DOWN</button><button class='wide' id='bp_here' onclick=\"bGo('here')\" title='Back to the storey you stand on: Home'><u>HOME</u>MY STOREY</button><button id='bp_trace' onclick=\"bGo('trace')\" title='Trace the storey you stand on onto a blank sheet or house plan in hand: T'><u>T</u>TRACE</button><button id='bp_designer' onclick=\"bGo('designer')\" title='Open the held house plan in the house designer at this storey: D'><u>D</u>DESIGNER</button></div></div></div>\n<div id='bp_warn' style='display:none'><b>NO WAY OFF</b>No way off this storey in the part you can see.</div>\n<div class='sec' id='bp_tsec'><h2>TILE <span id='bp_tn'></span></h2><div class='in' id='bp_tile'></div></div>\n<div class='sec fill' id='bp_ksec'><h2>KEY</h2><div class='in' id='bp_key' style='padding-top:3px;padding-bottom:0'></div></div>\n</div></div></div>\n<div class='pg' id='p_building_SUPPORT'></div>\n<div class='pg' id='p_building_SERVICES'></div>\n<div class='pg' id='p_building_WATER'></div>\n<div class='pg' id='p_building_EXITS'></div>\n<div class='pg' id='p_building_SHEET'></div>\n<div class='pg' id='p_home_HOME'><div style='display:flex;height:100%'>\n<div class='col' id='hm_left'>\n<div class='sec'><h2>THIS BUILDING</h2><div class='in' id='hm_in'><div id='hm_here'></div><div id='hm_size'></div><div class='hmt' id='hm_text'></div><button id='hm_claim' onclick=\"hmClaim()\"><small>C</small>CLAIM AS SAFEHOUSE</button><div class='hmt' id='hm_ft'></div><button id='hm_fight' onclick=\"hmFight()\"></button></div></div>\n<div class='sec secf'><h2>YOUR SAFEHOUSE</h2><div class='in' id='hm_mine'><div id='hm_way'></div><div class='hmt' id='hm_mt'></div><button id='hm_go' onclick=\"hmGo()\"></button></div></div>\n</div>\n<div class='col' id='hm_right'>\n<div class='sec' id='hm_ask'><h2>YOU ARE ASKED IN BY <span id='hm_an'></span></h2><div class='in scr' id='hm_asks' style='max-height:100px'></div></div>\n<div class='sec secf' style='margin-bottom:6px'><h2>WHO LIVES IN YOUR SAFEHOUSE <span id='hm_pn'></span></h2><div class='in scr' id='hm_people'></div></div>\n<div class='sec' id='hm_nsec'><h2>PEOPLE BESIDE YOU <span id='hm_nn'></span></h2><div class='in scr' id='hm_near' style='max-height:116px'></div></div>\n</div></div></div>\n<div class='pg' id='p_grid_GRID'><div class='col'>\n<div class='sec'><h2>GRID <span id='gd_bn'></span></h2><div id='gd_band'><div class='gdb' id='gd_b1'></div><div class='gdb' id='gd_b2'></div><div class='gdb' id='gd_b3'></div></div></div>\n<div id='gd_msgs'></div>\n<div id='gd_low'>\n<div class='sec secf' id='gd_dsec'><h2>SWITCHGEAR <span id='gd_dn'></span></h2><div class='scr' id='gd_dev'></div></div>\n<div class='sec secf' id='gd_csec'><h2>TRANSFORMERS &amp; CONVERTERS <span id='gd_cn'></span></h2><div class='scr' id='gd_conv'></div></div>\n</div></div></div>");
mfdRegister({'home/HOME':home,'building/PLAN':building,'building/SUPPORT':building,'building/SERVICES':building,'building/WATER':building,'building/EXITS':building,'building/SHEET':building,'grid/GRID':gridPage});
