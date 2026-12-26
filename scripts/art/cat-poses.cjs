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
// Eight contact / compression / pass / lift poses for the diagonal walk.
// Five extra drawings interpolate body, paw and tail positions during the turn.
const walkCount=8, riseCount=5;
const tau=Math.PI*2, sin=Math.sin,cos=Math.cos, PI=Math.PI;
const sat=(x)=>Math.min(1,Math.max(0,x));
const mix=(a,b,q)=>a+(b-a)*q, ease=x=>.5-.5*cos(Math.PI*sat(x));
const arr=(...pairs)=>pairs.map(pair=>pair.join(' ')).join(' ');
function gait(id,n,r=1){
 const [fur,mark,,sx,sy]=defs[id], tux=id==='tux',pattern=tabby(id),rag=fluffy(id), siam=id==='siam',cal=id==='calico';
 const dark=tux?'18171a':(id==='brit'?'778596':(id==='rag'?'cfbda8':cal?'e2d6c6':pattern?(id==='coon'?'784435':'d5772b'):'ab8d7a'));
 const a=n*tau/walkCount;
 const bounce= r*(14*sin(2*a) + 2.5*cos(2*a)), sway=10*sin(a+.25)*r;
 const hip=[mix(492,359,r)-sway*.8,mix(667,507,r)+bounce*.64-6*r*sin(a)];
 const shoulder=[mix(461,595,r)+sway,mix(535,545,r)+bounce];
 const [hx,hy]=hip, [cx,cy]=shoulder;
 const R=(x,y)=>mix(x,y,r);
 const tailFur=pointed(id)||cal?mark:fur;
 const tailTipX=mix(876,86+22*sin(a-.7),ease(r)),tailTipY=R(627,279+29*sin(a-.1))-67*sin(PI*r);
 const tailBase=[R(677,hx-33),R(770,hy+27)];
 const tip=[tailTipX,tailTipY];
 const pivot=[R(802,145-10*sin(a)),R(717,372+25*cos(a))-73*sin(PI*r)];
 const s1=[R(754,185),R(781,hy-6)-125*sin(PI*r)],s2=[R(783,155),R(761,483+19*cos(a))-146*sin(PI*r)];
 const s3=[R(821,148-8*sin(a)),R(675,251+29*cos(a))-116*sin(PI*r)],s4=[R(842,92+20*sin(a-.7)),R(639,220+28*sin(a-.1))-125*sin(PI*r)];
 let tailPath='M'+arr(tailBase)+' C'+arr(s1,s2,pivot)+' C'+arr(s3,s4,tip);
 const bush=rag?99:72;
 let tail=line(tailPath,ink,bush)+line(tailPath,tailFur,bush-13);
 if(pattern||cal){
  const point=(f)=>[0,1].map(j=>pivot[j]*(1-f)**3+3*s3[j]*f*(1-f)**2+3*s4[j]*f*f*(1-f)+tip[j]*f*f*f);
  tail+=line('M'+arr(point(.03),point(.085))+' M'+arr(point(.49),point(.56)),cal?'ea8d3b':mark,bush-15);
 }
 // Grounded paws travel exactly opposite to the forward displacement of the body.
 function limb(front,near){
   const t=(n+(near?0:4)+(front?0:1.75))%walkCount;
   const tContact=4.75;
   const u=sat((t-tContact)/(walkCount-tContact));
   const swing=sin(u*PI), curl=sin(PI*2*u);
   const offset=t<tContact?tContact/2-t:-tContact/2+(tContact+1.1)*ease(u)-1.1*u;
   const lift=(front?99:79)*swing;
   const x=R(front?(near?411:540):(near?356:634),
       (front?(near?531:691):(near?262:382)) + 35.75*offset + (front?-6:5)*swing);
   const y=R(front?(near?863:866):(near?833:836),
       (front?(near?884:832):(near?805:768)) + 14.875*offset-lift)-sin(PI*r)*(front?(near?19:27):(near?24:5));
   const ax=front?cx+R(near?-63:69,near?-75:67):hx+R(near?-144:142,near?-77:60);
   const ay=front?cy+R(110,28):hy+R(21,34);
   const radius=front?60:67;
   const color=near||r<.45?fur:dark;
   const kx=front?mix(ax,x,.42)-R(5,30)-r*35*swing:mix(ax,x,.44)+R(0,37)+r*14*swing;
   const ky=mix(ay,y,.53) - r*14*swing;
   let limbPath;
   if(front) limbPath='M'+arr([ax-radius,ay])+' Q'+arr([kx-radius,ky-18],[kx-48,ky+8])+
       ' Q'+arr([kx-42,ky+41],[x-38,y-7])+' L'+arr([x+38,y-6])+
       ' Q'+arr([kx+48,ky+27],[kx+47,ky-3])+' Q'+arr([ax+radius-9,ay+79],[ax+radius,ay]);
   else limbPath='M'+arr([ax-radius,ay])+' C'+arr([ax-85,ay+86],[kx-91,ky+11],[kx-74,ky+28])+
       ' Q'+arr([x-45,y-46],[x-42,y-9])+' L'+arr([x+37,y-8])+
       ' C'+arr([x+34,y-54],[kx-1,ky+44],[kx+21,ky+25])+' C'+arr([kx+76,ky-23],[ax+83,ay+59],[ax+radius,ay]);
   let leg=p(limbPath,color,near&&tux?'353136':ink,near&&tux?5:7);
   leg+=oval(ax,ay,radius-.25,front?48:65,color);
   if(siam)leg+=line('M'+arr([mix(x,kx,.25),y-52],[x,y-17]),mark,68);
   const foot=paw(id,x+(front?4:0),y,(front?1.075:.99)*(near?1:.952),R(near?4:-3,5+curl*19-5*swing));
   return leg+foot;
 }
 const sideL=[hx-R(215,161),hy+13],sideR=[cx+R(250,165),cy+13];
 let trunk='M'+arr(sideL)+' C'+arr([hx-R(217,158),hy-R(120,135)],[hx-R(99,67),hy-R(234,192)],[hx+23,hy-R(249,192)])+
  ' Q'+arr([cx-48,cy-R(173,208)],[cx+74,cy-R(167,190)])+
  ' C'+arr([cx+159,cy-150],[sideR[0]+7,cy-92],sideR)+
  ' C'+arr([sideR[0]-2,cy+R(311,136)],[cx+50,cy+R(285,174)],[cx-6,cy+R(285,174)])+
  ' Q'+arr([hx+15,hy+R(186,204)],[hx-76,hy+R(169,171)])+
  ' Q'+arr([sideL[0]-6,hy+114],sideL)+'Z';
 let torso=p(trunk,fur,ink,7.25);
 if(pattern&&id!=='gold'){
   torso+=at(hx,hy,p('M-73 -164 Q-43 -60 -16 -54 Q-8 -63 -28 -184 M10 -187 Q21 -94 59 -74 Q63 -91 54 -185 M89 -181 Q104 -102 133 -102 L136 -178',mark));
 }
 if(cal) torso+=at(hx,hy,p('M-135 -86 Q-112 -151 -32 -177 Q56 -153 50 -67 Q30 36 -117 43 Q-170 -9 -135 -86',mark)+oval(133,-11,67,96,'e3893e'));
 const bib=rag?'M-155 -129 Q-140 -59 -185 -25 L-153 -29 L-162 7 L-128 -7 Q-99 47 -67 60 L-77 81 L-33 78 L-30 67 L11 104 L40 70 L47 88 Q62 58 105 46 L99 30 L136 25 L132 9 L159 15 Q142 -15 143 -35 L161 -24 L145 -146 Q14 -198 -155 -129Z':'M-153 -135 Q-170 -24 -84 53 Q-43 90 -15 128 L-9 121 L12 155 L26 129 L33 138 Q37 103 87 66 Q171 12 142 -143 Q27 -217 -153 -135Z';
 const chest=siam?'':at(cx+24*r,cy,p(bib,id==='brit'?'b5bfca':bibColor(id),rag?ink:'none',5));
 const nod= r*(8*sin(2*a-.64)+2*cos(a));
 const aim=r<1?6:0;
 const face=at(R(0,158)+sway*.75,R(0,66)+nod+14*sin(Math.PI*r),head(id,{tilt:1.8*r+1.55*r*sin(a-.45)-2.5*sin(Math.PI*r),look:aim+9*r}));
 const farFront=limb(true,false), farBack=limb(false,false);
 // Before the shoulders have turned, keep the lower far foreleg in front of the chest.
 const heel='heel-'+id+'-'+Math.round(r*(riseCount+1));
 const liftPaw=r<.4?'<defs><clipPath id="'+heel+'"><rect x="0" y="'+R(733,779)+'" width="820" height="155"/></clipPath></defs><g clip-path="url(#'+heel+')">'+farFront+'</g>':'';
 return around(tail+farBack+farFront+torso+liftPaw+limb(false,true)+limb(true,true)+chest+face,470,899,0,sx,sy);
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
