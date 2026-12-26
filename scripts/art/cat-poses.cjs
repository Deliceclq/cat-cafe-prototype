// Cats in the same coordinates as the supplied 1024px tuxedo reference.
// Separate drawings for the seated silhouette, forepaws, diagonal gait and sleep.
// All region and animation frames come from these paths. No external files.
const sharp = require('sharp');
const fs = require('node:fs');
const path = require('node:path');
const out = path.resolve(__dirname,'../../godot-game/assets/ui/cat_roster');
const ink='151315', white='fbfaf5', gold='ffd34e';
const defs={
  brit:   ['929faf','697889',gold,1.055,.935,-3],
  rag:    ['f4e6d5','796058','91d5f0',1.012,1.016,3],
  orange: ['f3a142','cf662c',gold,1.028,.978,-2],
  calico: [white,'372f31','ffcf58',.99,1,5],
  siam:   ['ebd5b2','533830','92d9f6',.937,1.024,1],
  tux:    ['0f0e10','29292b','fbd044',1,1,0],
  coon:   ['966448','503832','efc65e',1.04,1.013,-2],
  gold:   ['f1b259','bc752f','b3ce72',1.055,.945,4]
};
const coats=Object.keys(defs);
const p=(d,f='none',s='none',w=6)=>'<path d="'+d+'" fill="'+(f==='none'?f:'#'+f)+'" stroke="'+(s==='none'?s:'#'+s)+'" stroke-width="'+w+'"/>';
const line=(d,s=ink,w=6)=>p(d,'none',s,w);
const oval=(x,y,rx,ry,f,s='none',w=6)=>'<ellipse cx="'+x+'" cy="'+y+'" rx="'+rx+'" ry="'+ry+'" fill="#'+f+'" stroke="'+(s==='none'?s:'#'+s)+'" stroke-width="'+w+'"/>';
const g=(t,a)=>'<g transform="'+t+'">'+a+'</g>';
const at=(x,y,a,s=1,r=0)=>g('translate('+x+' '+y+') rotate('+r+') scale('+s+')',a);
const flip=a=>g('translate(930 0) scale(-1 1)',a);
const around=(a,x,y,rot,sx,sy)=>g('translate('+x+' '+y+') rotate('+rot+') scale('+sx+' '+sy+') translate('+(-x)+' '+(-y)+')',a);
const pointed=id=>['siam','rag'].includes(id);
const fluffy=id=>['rag','coon'].includes(id);
const tabby=id=>['orange','coon','gold'].includes(id);
const bibColor=id=>id==='coon'?'dfb587':id==='gold'?'fff0cc':id==='siam'?defs[id][0]:white;
const toes=id=>id==='siam'?defs[id][1]:id==='brit'?'b6bfca':id==='coon'?'e6c29c':white;
function paw(id,x,y,size=1,a=0){
 const t=toes(id), dark=id==='siam'?'2f201e':'685d53';
 return at(x,y,p('M-51 5 C-54 -20 -39 -32 -15 -31 C20 -34 49 -26 49 -4 Q51 28 12 28 C-19 31 -48 28 -51 5 Z',t,ink,6.6)+
 line('M-19 8 Q-21 18 -14 26 M9 6 Q8 17 14 27',dark,4),size,a);
}
function earShape(id){
 if(id==='coon')return 'M295 276 Q282 202 276 105 L295 125 L291 88 Q344 125 404 193 Q471 175 521 191 Q576 134 622 85 L618 124 L644 104 Q637 208 635 263';
 if(id==='brit')return 'M295 276 C293 220 291 157 313 154 Q343 149 400 197 Q463 175 532 192 Q590 141 616 147 C642 151 643 220 635 263';
 if(id==='siam')return 'M295 276 C277 186 266 116 281 111 Q305 103 405 192 Q463 179 526 189 Q624 93 644 104 Q664 114 635 263';
 return 'M295 276 C290 248 291 138 319 140 Q344 133 408 198 C447 184 487 187 524 193 C579 140 612 116 626 139 Q642 164 638 265';
}
function head(id,{eyes='open',look=0,tilt=0,dx=0,dy=0,side=false,lick=false}={}){
 const [fur,mark,iris,sx,sy,lean]=defs[id], bib=bibColor(id), isTux=id==='tux';

 const ears=earShape(id);
 const R=fluffy(id)?'Q676 315 665 349 L686 378 L667 374 Q675 413 696 423 L664 422 Q650 454 609 466':'C695 347 661 431 578 453';
 const L=fluffy(id)?'M295 276 Q258 316 268 355 L246 383 L268 375 Q257 417 238 428 L271 425 Q288 458 327 472':'M295 276 C238 359 284 440 352 462';
 let base=p(ears+R+' Q471 504 317 446 L292 387 Z',fur)+p(L+' Q450 480 583 434 L571 232 L300 238 Z',fur);
 const half='M297 262 Q304 150 320 145 Q345 142 407 202 Q342 220 297 262';
 if(pointed(id)){
   base+=p(half,mark)+flip(p(half,mark));
   if(id==='siam')base+=p('M296 327 C308 286 333 253 373 251 Q418 251 454 271 Q486 265 534 248 C612 228 640 314 626 356 Q607 413 495 451 Q466 464 439 456 C352 436 282 395 296 327Z',mark);
   else base+=p('M307 280 Q338 217 394 215 Q444 212 450 275 Q454 381 326 403 Q268 365 307 280 M498 273 Q513 195 575 216 Q660 242 650 358 Q638 400 574 394 Q492 370 498 273',mark);
 }
 if(id==='calico'){
   base+=p('M296 275 Q292 152 318 141 Q348 142 407 198 L435 192 C467 217 433 281 415 312 Q352 387 277 356 Q273 320 296 275',mark)+
    p('M526 193 Q601 117 622 136 Q641 155 638 265 Q675 325 662 370 C570 384 482 315 485 255 Q487 210 526 193','e3893e');
 }
 if(tabby(id)){
   base+=p('M394 205 Q401 205 417 198 Q436 254 421 254 Q409 258 394 205 M445 193 Q456 190 474 191 C475 228 469 251 458 249 Q446 248 445 193 M501 193 Q513 194 526 197 Q512 246 500 240 Q487 238 501 193',mark);
   const cheek=p('M272 341 Q332 352 321 362 Q312 371 274 368 M280 382 Q341 383 330 394 L295 411',mark);
   base+=cheek+flip(cheek);
 }
 if(id==='brit')base+=p('M389 225 Q418 238 414 264 Q397 260 389 225 M451 208 Q480 223 462 252 Q448 251 451 208 M506 221 Q526 223 503 258 Q490 255 506 221','7e8c9e');
 if(isTux||id==='rag'){
   base+=p('M283 394 Q375 396 413 334 L420 328 L421 321 L430 309 L428 296 L434 292 L437 276 L443 278 Q454 256 460 241 L470 251 L475 267 L480 267 L483 284 L491 293 C478 352 549 404 650 389 Q619 451 561 472 Q469 510 370 470 Q303 435 283 394',bib);
 } else if(id!=='siam') {
   base+=p('M328 421 Q381 406 416 366 Q454 331 495 366 Q537 411 607 420 Q560 489 466 494 Q373 488 328 421',id==='brit'?'b5bfca':bib);
 }
 base+=line(ears+R+' '+L,'100e0f',7);
 const gap=id==='brit'?82:id==='siam'?72:76;
 const sf=side?1:0;
 const mid=458+sf*39;
 if(id!=='siam'&&!side&&!lick){
   const chestTone=id==='brit'?'b5bfca':bib;
   base+=p('M354 440 Q459 410 578 435 L563 466 L532 497 Q447 518 371 475Z',chestTone);
 }
 let features='';
 for(let i of [-1,1]){
   const x=mid+i*(gap-sf*8), y=308-i*2, f=side&&i>0?.89:1;
   const edge=isTux?'100e0f':ink;
   const stroke=(isTux||id==='siam')?'ffedc0':ink;
   if(eyes==='closed'||eyes==='happy'){
    features+=line(eyes==='happy'?'M'+(x-29)+' '+(y+6)+' q24 -31 56 -3':'M'+(x-29)+' '+(y+2)+' q24 25 55 -2',stroke,8.7);
   }else{
    features+=oval(x,y,45*f,43,iris,edge,6)+oval(x+look+sf*7,y+1,20.5*f,24,'080709');
   }
 }
 const nx=mid-2+sf*17;
 const nose=(id==='siam')?'f3ac99':ink;
 features+=at(nx,342,p('M-12 -1 Q-11 -7 2 -6 Q17 -6 11 1 L2 10 Q-2 12 -12 -1Z',nose,nose,2)+
 line('M0 8 L0 17 Q-6 27 -15 33 M0 18 Q6 27 19 32',nose,5.7)+
 (lick?p('M-8 27 Q-11 48 5 50 Q21 49 13 27 L1 20Z','fc9991',ink,4):''));
 const whisk=(isTux?'312e30':'31282a');
 features+=line('M345 375 Q294 363 228 373 M345 389 Q295 391 236 414 M350 404 Q309 413 258 451 M565 369 Q646 353 699 359 M561 384 Q636 384 694 401 M564 397 Q635 414 675 436',whisk,4.1);
 return g('translate('+dx+' '+dy+')',around(base+features,462,404,tilt+lean,id==='brit'?1.075:1,1));
}
function seated(id,pose='sit',k=0){
 const [fur,mark,iris,sx,sy]=defs[id], bib=bibColor(id);
 const tux=id==='tux', shag=fluffy(id), pawInk=tux?'413f40':ink;
 const t=Math.sin(k*Math.PI/2), wag=[0,-35,7,32][k%4];
 const tailColor=pointed(id)||id==='calico'?mark:fur;
 const curve='M677 770 C800 795 '+(795+wag)+' '+(644-wag)+' '+(876+wag)+' '+(627+wag);
 let tail=line(curve,ink,shag?104:65)+line(curve,tailColor,shag?90:52);
 if(tabby(id)||id==='calico'){
    const point=u=>[0,1].map(j=>[677,770][j]*(1-u)**3+[800,795][j]*3*u*(1-u)**2+[795+wag,644-wag][j]*3*u*u*(1-u)+[876+wag,627+wag][j]*u**3);
    tail+=line('M'+point(.44)+' L'+point(.455)+' M'+point(.74)+' L'+point(.75),id==='calico'?'ea8d3b':mark,shag?84:49);
 }
 if(shag)tail+=p('M706 818 Q782 837 831 760 L813 768 Q841 741 845 713 L757 745Z',tailColor,ink,5)+line('M745 789 L805 735',tailColor,53);
 const outline='M322 425 C313 507 258 587 272 718 Q278 770 315 814 C367 851 548 877 657 833 C746 797 762 664 705 552 Q666 473 635 418';
 let body=p(outline+' Q446 340 322 425Z',fur,ink,7.5);
 if(tabby(id)){
   const bands=p('M292 548 Q367 568 356 593 Q349 603 281 584 M277 621 Q330 635 325 651 Q314 666 273 655 M710 582 Q636 602 647 621 Q656 632 725 613 M734 653 Q689 664 691 679 Q700 691 736 688',mark);
   if(id!=='gold')body+=bands;
 }
 if(id==='calico')body+=p('M307 517 Q260 645 279 732 Q376 743 388 640 Q381 557 307 517','df843e')+p('M707 561 Q625 605 616 711 Q625 798 701 789 Q767 677 707 561','353135');
 if(id!=='siam'){
  let chest='M315 440 Q309 520 340 544 L337 547 Q357 569 386 590 Q421 617 424 652 L429 649 Q422 680 449 715 L455 710 L473 740 L480 748 L492 726 L501 731 Q507 680 525 649 Q523 610 579 577 Q646 518 643 428 Q467 329 315 440Z';
  if(shag)chest='M319 426 Q309 488 281 519 L319 513 L301 550 L349 541 Q362 578 399 588 L392 616 Q426 612 451 632 L455 615 L483 650 L510 607 L517 631 Q538 598 578 589 L572 568 L626 553 L620 535 L680 539 Q649 513 649 493 L682 500 L633 408 Q471 381 319 426Z';
  body+=p(chest,id==='brit'?'b5bfca':bib,shag?ink:'none',shag?5:0);
  if(tux)body+=p('M454 711 L481 748 L503 713 L485 856 L466 856Z','eae8e4');
 }
 if(id==='siam')body+=p('M360 735 L454 749 L466 850 L381 852Z M501 746 L594 746 L572 858 L490 852Z',mark);
 const back=paw(id,356,833,.95,1)+paw(id,634,836,.99,-3);
 const left=line('M337 679 Q346 732 377 835 M454 715 L466 852',pawInk,6)+paw(id,411,863,1.07,4);
 const right=line('M595 674 Q575 748 559 839 M502 712 Q490 808 489 855',pawInk,6)+paw(id,540,866,1.04,-4);
 let face={}, extra='', fore=left+right;
 if(pose==='blink')face.eyes='closed';
 if(pose==='pet'){
   face={eyes:k===0?'open':'happy',look:9,tilt:7+t*6,dx:23+8*t,dy:-3-9*t};
   if(k===2||k===3)fore=left+line('M537 720 Q580 664 638 612',ink,90)+line('M537 720 Q580 664 638 612',fur,78)+paw(id,642,602,.94,-47);
 }
 if(pose==='groom'){
   face={eyes:'closed',tilt:10+t*5,dx:7,dy:50+t*11,lick:k%2===0};
   fore=left;
   const reach='M534 721 C557 676 574 556 534 '+(451+t*23);
   extra=line(reach,ink,97)+line(reach,fur,84)+paw(id,530,451+t*23,1.08,45);
 }
 const collar=pose==='groom'||id==='siam'?'':p('M345 431 Q453 425 582 435 Q580 514 506 535 L421 532 Q355 511 345 431',id==='brit'?'b5bfca':bib);
 const all=(pose==='pet'?at(83,0,flip(tail)):tail)+body+back+fore+head(id,face)+collar+extra;
 return around(all,470,899,0,sx,sy);
}
function sleeping(id,k){
 const [fur,mark]=defs[id], breathe=k*9;
 const tailColor=pointed(id)||id==='calico'?mark:fur;
 const hump=p('M144 794 C119 '+(541-breathe)+' 237 '+(402-breathe)+' 470 '+(500-breathe)+' Q719 544 782 758 Q781 899 402 865 Q202 889 144 794',fur,ink,7);
 const tail='M176 734 C119 813 308 889 494 827';
 return hump+paw(id,691,850)+paw(id,582,858)+at(192,377-breathe*.3,head(id,{eyes:'closed',tilt:9}),.94)+
   line(tail,ink,110)+line(tail,tailColor,97)+
   (tabby(id)?line('M236 812 l17 6 M320 835 l14 1',mark,95):'');
}
// The leading forepaw alternates every four poses. The opposite back paw
// takes the weight. Coordinates are in drawing units, before atlas scaling.
const walkCount=8, riseCount=5;
const mix=(a,b,q)=>a+(b-a)*q;
const arr=(...pairs)=>pairs.map(pair=>pair.join(' ')).join(' ');
const down=[0,35,2,-19,0,34,1,-19];
const sways=[-9,-3,7,12,9,3,-7,-12];
// Ground contacts are 34 right, 16 down per drawing. On the return arc
// the wrist tucks under the chest before the round toes reach forward.
const steps=[
 [68,32,0,-8],[34,16,0,-3],[0,0,0,1],[-34,-16,0,5],
 [-68,-32,0,10],[-76,-40,26,22],[-27,-9,70,-15],[46,25,66,-18]
];
function gait(id,n,r=1){
 const [fur,mark,,sx,sy]=defs[id], tux=id==='tux',pattern=tabby(id),rag=fluffy(id), siam=id==='siam',cal=id==='calico';
 const farColor=tux?'272326':(id==='brit'?'778596':(id==='rag'?'cfbda8':cal?'e2d6c6':pattern?(id==='coon'?'784435':'d5772b'):'ab8d7a'));
 const R=(a,b)=>mix(a,b,r),turn=Math.sin(Math.PI*r);
 const bounce=down[n], sway=sways[n];
 const hx=R(483,365-sway),hy=R(655,550+bounce*.53);
 const cx=R(468,594+sway),cy=R(563,593+bounce);
 const tailFur=pointed(id)||cal?mark:fur;
 // The tip hooks back toward the rump and follows the hips a beat late.
 const tx=mix(876,151+[4,-16,-19,0,16,21,7,-6][n],r*r*(3-2*r));
 const ty=R(627,[235,346,286,253,221,304,282,242][n])+133*turn;
 const tailPath='M'+arr([R(677,hx-92),R(770,hy-9)])+
  ' C'+arr([R(800,126),R(795,hy-47)-87*turn],[mix(794,tx+151,r),ty+R(17,27)],[tx+R(-40,69),ty+R(8,-18)])+
  ' Q'+arr([tx+R(-18,30),ty+R(4,-38)],[tx,ty]);
 const bush=R(rag?104:65,rag?118:91);
 let tail=line(tailPath,ink,bush)+line(tailPath,tailFur,bush-16);
 if(pattern||cal)tail+='<path d="'+tailPath+'" fill="none" stroke="#'+(cal?'ea8d3b':mark)+'" stroke-width="'+(bush-20)+'" stroke-linecap="butt" stroke-dasharray="0 125 36 61 34 900"/>';
 // The belly curves over the far paws. Near legs merge into the flank:
 // avoid outlining a full vertical leg up to the shoulder.
 const left=[hx-R(211,185),hy+8], right=[cx+R(237,166),cy+13];
 const trunk='M'+arr(left)+' C'+arr([left[0],hy-116],[hx-101,hy-207],[hx+28,hy-207])+
  ' Q'+arr([cx-51,cy-243],[cx+74,cy-196])+
  ' C'+arr([right[0]-55,cy-150],[right[0]+7,cy-92],right)+
  ' C'+arr([right[0]-2,cy+131],[cx+46,cy+R(279,165)],[cx-11,cy+R(279,165)])+
  ' C'+arr([hx+35,hy+R(204,191)],[left[0]-6,hy+136],left)+'Z';
 let torso=p(trunk,fur,ink,9);
 if(pattern&&id!=='gold')torso+=at(hx,hy,p('M-69 -180 Q-45 -81 -11 -71 Q-7 -96 -23 -195 M9 -201 Q37 -105 69 -86 Q72 -103 54 -201 M96 -202 Q116 -138 144 -112 L139 -200',mark));
 if(cal)torso+=at(hx,hy,p('M-146 -95 Q-104 -178 -29 -187 Q63 -180 44 -73 Q18 16 -120 14 Q-177 -31 -146 -95',mark)+oval(130,-65,70,81,'e3893e'));
 const bib=rag?'M-153 -131 Q-150 -38 -177 -17 L-155 -18 L-175 17 L-125 1 Q-96 52 -64 65 L-76 87 L-33 81 L-32 72 L10 120 L40 81 L47 94 Q62 68 105 51 L99 30 L136 25 L132 9 L159 15 Q142 -15 143 -35 L161 -24 L145 -146 Q14 -198 -153 -131Z':
  'M-144 -144 Q-172 -57 -125 3 Q-97 57 -99 104 Q-42 159 18 146 C111 124 162 60 146 -16 L148 -135 Q14 -193 -144 -144Z';
 const chest=siam?'':at(cx+7*r,cy,p(bib,id==='brit'?'b5bfca':bibColor(id),rag?ink:'none',6),R(1.08,1));
 function limb(front,near){
   const [dx,dy,height,angle]=steps[(n+(near?4:0)+(front?0:4))%8];
   const lift=height*(front?1:.50);
   const x=R(front?(near?411:540):(near?356:634),
       (front?(near?553:716):(near?238:350))+dx);
   const y=R(front?(near?863:866):(near?833:836),
       (front?(near?851:825):(near?720:690))+dy-lift)-turn*(near?14:8);
   const ax=front?cx+R(near?-64:70,near?-101:77):hx+R(near?-135:139,near?-102:21);
   const ay=front?cy+R(117,37):hy+R(40,43);
   const knee=mix(ax,x,.51)+(front?-13-15*lift/83:22)*r;
   const ky=mix(ay,y,.54);
   const w=R(56,front?75:79);
   const foot=R(49,front?58:55)*(near?1:.96);
   const color=near||r<.4?fur:farColor;
   const edge=tux&&near?'31292b':ink;
   const shape='M'+arr([ax-w,ay])+
    ' C'+arr([ax-w-6,ky-28],[knee-w,ky],[x-foot,y-6])+
    ' C'+arr([x-foot,y+54],[x+foot,y+51],[x+foot,y-7])+
    ' C'+arr([x+foot,ky+19],[knee+w+8,ky-22],[ax+w,ay-3]);
   const leg=p(shape,color,edge,tux&&near?5:10);
   // A continuous rounded sock rather than a small separate oval shoe.
   const mitten='M'+arr([-foot,-7])+' C'+arr([-foot,-64],[foot,-67],[foot,-7])+
     ' C'+arr([foot,53],[-foot,54],[-foot,-7])+'Z';
   const sock=at(x,y,p(mitten,toes(id),ink,9)+
      line('M-17 14 Q-18 26 -12 35 M13 13 Q12 23 19 34',siam?'36251e':'bba193',4.7),1,R(0,angle));
   return leg+oval(ax,ay-4,w-1,40,color)+sock;
 }
 const nod=R(0,[0,31,-4,-18,0,30,-3,-17][n]);
 const face=at(R(461,620+sway*.65),R(318,418)+nod+8*turn,
   at(-461,-318,head(id,{side:r>.5,look:4*r,tilt:1.3*r+sway*.09*r-2*turn})),R(1,1.09));
 const far=limb(true,false);
 const heel='heel-'+id+'-'+Math.round(r*(riseCount+1));
 const shoe=r<.48?'<defs><clipPath id="'+heel+'"><rect x="0" y="765" width="824" height="185"/></clipPath></defs><g clip-path="url(#'+heel+')">'+far+'</g>':'';
 return around(tail+limb(false,false)+far+torso+chest+limb(false,true)+limb(true,true)+
   shoe+face,470,899,0,sx,sy);
}
const frames=[...Array.from({length:4},(_,k)=>['sit',k]),['blink',0],['doze',0],['doze',1],
 ...Array.from({length:4},(_,k)=>['groom',k]),...Array.from({length:4},(_,k)=>['pet',k]),
 ...Array.from({length:walkCount},(_,k)=>['walk',k])];
function drawing(id,action='sit',k=0){
 const art=action==='walk'?gait(id,k):action==='doze'?sleeping(id,k):seated(id,action,k);
 return art;
}
function portrait(id){
 // Keep the taller ear tips inside the 148 × 150 portrait, paws on the same baseline.
 const scale=id==='coon'?.164:id==='siam'?.169:.172;
 return g('translate('+(-19+(.172-scale)*470)+' '+(-14+(.172-scale)*899)+') scale('+scale+')',drawing(id));
}
module.exports={coats,portrait};
async function render(){
 fs.mkdirSync(out,{recursive:true});
 const w=200,h=184, cols=10, perSheet=4;
 const drawCell=(col,row,art)=>at(col*w+7,row*h+1,art,.18);
 const write=async (name,width,height,body)=>{
   const svg='<svg xmlns="http://www.w3.org/2000/svg" width="'+width+'" height="'+height+'" stroke-linecap="round" stroke-linejoin="round">'+body+'</svg>';
   await sharp(Buffer.from(svg),{density:144}).resize(width,height)
     .png({palette:true,colours:256,dither:0,effort:7}).toFile(path.join(out,name+'.png'));
 };
 const rise=coats.map((id,row)=>Array.from({length:riseCount},(_,col)=>
   drawCell(col,row,gait(id,0,(col+1)/(riseCount+1)))).join('')).join('');
 await write('stand',w*riseCount,h*coats.length,rise);
 for(let i=0;i<coats.length/perSheet;i++){
   const drawings=[];
   for(let r=0;r<perSheet;r++){
     const id=coats[r+i*perSheet];
     frames.forEach(([action,k],n)=>{
       const slot=r*frames.length+n;
       drawings.push(drawCell(slot%cols,Math.floor(slot/cols),drawing(id,action,k)));
     });
   }
   await write('movement-'+i,w*cols,h*Math.ceil(perSheet*frames.length/cols),drawings.join(''));
 }
}
if(require.main===module)render().catch(e=>{console.error(e);process.exitCode=1;});
