// Window illustration and item drawings for flat-hud.cjs. Dynamic cats, buttons and text are drawn by Godot.
let seed=1546; function rnd(){seed=(seed*16807)%2147483647; return seed/2147483647;}
const pick=a=>a[Math.floor(rnd()*a.length)]
const K='#272524', WH='#fffcf3',cream='#fffaf0',YL='#f9cd45',red='#ea644b',bark='#435351';
let s='';
const esc=c=>c?c[0]=='#'||c.startsWith('url')?c:'#'+c:'none';
const attr=(f,c,w,op)=>' fill="'+esc(f)+'" stroke="'+esc(c)+'" stroke-width="'+(w||0)+'" opacity="'+(op??1)+'"/>';
function p(d,f,c,w,op){return '<path d="'+d+'"'+attr(f,c,w,op)}
const l=(d,c=K,w=2,op=1)=>p(d,null,c,w,op)
const e=(x,y,a,b,f,c,w,op)=>'<ellipse cx="'+x+'" cy="'+y+'" rx="'+a+'" ry="'+b+'"'+attr(f,c,w,op)
const dot=(x,y,r,f,c,w,op)=>e(x,y,r,r,f,c,w,op)
const r=(x,y,a,b,h,f,c,w,op)=>'<rect x="'+x+'" y="'+y+'" width="'+a+'" height="'+b+'" rx="'+h+'"'+attr(f,c,w,op)
const at=(x,y,src,q=1,deg=0,sy=q,op=1)=>'<g transform="translate('+x+' '+y+') rotate('+deg+') scale('+q+' '+sy+')" opacity="'+op+'">'+src+'</g>';

const basicPaw=(fill)=>p('M-13 5 Q-9-7-1-6Q5-7 12 3C21 13 12 19 5 16Q0 14-7 17C-15 19-20 13-13 5Z',fill)+at(-16,-5,e(0,0,4.4,6.1,fill),1,-22)+at(-5,-14,e(0,0,4.9,6.5,fill),1,-10)+at(7,-14,e(0,0,4.9,6.3,fill),1,14)+at(17,-5,e(0,0,4,5.6,fill),1,25)
const cathead=(fill)=>p('M-21 -4Q-23 -25 -17 -22Q-14 -21 -8 -14 Q0 -16 8 -14 Q20 -26 21 -20 L21 -3 C33 27 -31 27 -21 -4Z',fill)+e(-9,2,2,3,WH)+e(9,2,2,3,WH)+l('M-2 6 Q0 10 2 6',WH,1.6)
const heart=(c,edge,w)=>p('M0 14C-10 8-19 2-15-8Q-10-17 0-9C6-16 15-13 16-6Q18 3 0 14Z',c,edge,w)
const star=(c)=>p('M-3-6Q0-14 3-6L4-4L10-3Q13-2 7 3L6 4Q10 15 0 8 Q-11 14-7 4L-10 0Q-14-4-4-4Z',c)
const shine=(c)=>p('M0 -13 Q1 -2 9 0 Q1 2 0 13 Q-1 2 -9 0 Q-1 -2 0 -13Z',c)
s+='<defs><linearGradient id="air" x2="0" y2="1" gradientUnits="objectBoundingBox"><stop stop-color="#89c9da"/><stop offset=".68" stop-color="#c8e5df"/><stop offset="1" stop-color="#f1edd0"/></linearGradient></defs>';
s+=r(0,0,720,1280,0,cream)+r(0,0,720,500,0,'url(#air)');
s+=dot(159,202,52,'ffeaa1')
const cloud=(x,y,q)=>at(x,y,p('M-131 0Q-125-9-104-9Q-112-26-80-24C-79-57-41-62-32-50C-27-101 56-88 45-47Q88-54 90-23Q118-29 122-8Q168-8 166 0Z','fffced')+p('M-71-15Q-57-34-41-23Q-12-32-1-15L29-8H-68Z','f7efdb')+r(-90,10,77,4,2,'fffef3')+r(25,11,35,2,1,'fffef3'),q)
s+=cloud(109,270,1.12)+cloud(569,239,.79)+cloud(741,183,.67)+cloud(4,149,.66)+cloud(471,322,1.26)+cloud(173,366,.65)
s+=l('M178 174q10 -3 17 5 q3-11 16-12 M225 158q6-1 10 4q4-8 10-7 M451 131q7 -6 17 -1 q3-9 15-13',bark,2.9)
s+=p('M0 376 Q144 304 303 365 Q431 318 599 340 Q668 314 760 305 V529H0Z','a1c5ba')+p('M0 401 Q144 340 303 390 Q431 342 599 371 Q668 350 760 324 V553 H0Z','84b4a7')
function roof(x,y,q,tile,wall,windows){
 let body=r(-85,1,170,79,0,wall)+p('M-84 17 H85V30H-83Z','ebdfc5')+r(35,-30,13,27,0,wall)+r(33,-32,17,4,0,tile)
 body+=p('M-74-15 H69L99 21H-100Z',tile)+l('M-101 22 H103',bark,3,.55)
 for(let i=0;i<14;i++)body+=l('M'+(-66+10*i)+' -11l'+((-6+i)*2.7)+' 26',cream,2,.37)
 for(let i=0;i<windows;i++)body+=r(-64+i*63,39,20,24,1,'88a7a2')+l('M'+(-54+i*63)+' 40v23',WH,1.8)
 return at(x,y,body,q)
}
s+=roof(162,357,.65,'8da3a1','fff4dc',3)+roof(28,350,.82,'b78369','f4dec5',2)+roof(600,334,.76,'779b9d','fde6c8',3)+roof(674,398,.93,'b5765c','fdf0d4',3)+roof(501,390,.95,'658784','fff9dd',3)+roof(166,411,1.25,'cf8462','ffedcd',2)
s+=l('M565 401 V272M549 282H580M553 291H577M560 284V274 M573 284V274','668986',3.5)+l('M0 264Q260 373 565 281 Q643 303 740 251 M0 268Q260 386 565 288Q626 331 740 266M565 290Q468 345 376 344','628482',1.35,.85)
function bush(x,y,q,front=false){
 let a=''
 for(let i=0;i<56;i++){let f=i*2.4,rad=55*Math.sqrt(i/56),xx=Math.cos(f)*rad,yy=Math.sin(f)*rad*.85
  a+=dot(xx,yy,11+14*rnd(),front?pick(['738e54','74975e','80a36d']):pick(['93b17a','a9bf76','98b372'])) }
 for(let i=0;i<80;i++){let f=i*2.4,rad=58*Math.sqrt(i/80),xx=Math.cos(f)*rad,yy=Math.sin(f)*rad*.84;
 a+=at(xx,yy,e(0,0,3+2*rnd(),7*rnd()+2,front?pick(['9eb85c','b0bf56','677f52','98b26a']):pick(['b5c985','d4d788','819e70','bbcb8a'])),1,50+120*rnd())}
 return at(x,y,a,q)
}
s+=bush(102,374,.86)+bush(624,378,.66)+bush(207,468,.8)+bush(557,457,.91)+bush(47,443,1.1,true)+bush(658,447,1.2,true)
s+=r(0,462,720,14,0,'fff5d4')+r(0,476,720,8,0,'aeafa0')
s+=r(0,484,720,160,0,'f9e5b9')+p('M51 484 H285L185 626H-10V545Z M335 484H461L365 630H234Z M542 484H690L605 616H456Z','fff3cf')
s+=p('M-45-10H136 C124 83 80 125 74 203 C66 282 134 270 113 366 Q74 446 118 495Q81 522 39 502Q12 494-13 514Z','fff8db')+
 p('M-30-11H105Q101 61 57 161Q33 214 67 282C95 343 23 389 83 510 L22 501L-10 502Z','f0dfb4')+
 p('M0-5 H57Q66 64 29 148Q1 215 40 303C68 339-4 391 43 507L0 516Z','fffbed')
s+=p('M755-8H628 C631 98 704 189 668 281Q613 358 664 503Q692 481 726 504Z','fff9e1')+
 p('M714-8H656Q658 75 687 150Q719 196 687 309C653 365 717 412 680 495L721 505Z','efe0bb')+
 p('M717 30C706 153 761 167 701 321Q673 383 726 463V30Z','fffbed')
s+=l('M69 254Q113 246 123 179M661 255Q619 224 610 190','fff9e9',2.3,.8)
function furi(){
 return l('M-99 -194Q-92-81 0-28',bark,1.6)+dot(0,-31,4,K)+
 p('M-27 9 C-28 -43 24 -45 27 9Q4 14-27 9Z','fafff2',bark,2.5,.74)+
 p('M-27 8 Q-8 2 27 8Q10 20-27 8Z','91bab7',bark,2)+l('M-19-4Q-17-17-8-20',WH,4)+
 at(4,-5,p('M-10 2 Q-8 -8 2 -2 Q6 -1 10 -9 L10 4Q10 8 4 3 Q-6 11-10 2',red)+dot(-5,1,1,K),1,-19)+
 l('M0 1V30L-3 34',bark,1.8)+dot(0,16,4,'ed7355',K,1.2)+
 p('M-12 32L5 36L-4 101L-15 95L-21 96Z','e95f48','983f2e',1.5)+l('M-9 52l8 2M-12 73l8 2',WH,1.6)+at(-8,63,shine(WH),.49)
}
s+=at(600,156,furi(),.94)
// Flowerpot and quiet highlights
const leaf=(x,y,angle,q=1,fill='679276')=>at(x,y,p('M0 0 Q-31-43-2-69Q21-43 0 0Z',fill,'45544b',2.5)+l('M0 1Q-7-22-1-54','45544b',1.8),q,angle)
function floret(x,y,q){
 let d='';for(let i=0;i<7;i++)d+=at(0,0,e(0,-8,3.4,7,WH),1,i*360/7)
 return at(x,y,d+dot(0,0,5,YL),q,12)
}
let plant=e(0,-1,72,11,'8f7757',null,null,.25)+l('M0-58Q-20-123-40-154M0-55Q3-161 26-188M-3-69Q13-119 52-140','435844',3)
for(const [x,y,a,q,c] of [[-7,-80,-54,1.35,'59896c'],[0,-94,25,1.04,'86ae6c'],[0,-95,-12,1.24,'789f65'],[0,-84,61,1.3,'476f5d'],[0,-65,-70,1,'81a668'],[0,-70,41,1,'8eb774'],[-5,-60,-23,1.07,'64875b']])plant+=leaf(x,y,a,q,c)
plant+=floret(-40,-153,1.24)+floret(25,-185,1.5)+floret(53,-141,1.12)+floret(-3,-114,.94)
plant+=p('M-46 -74L-38-10Q-34-3 0-2 Q35-2 37-9L45-75Z','da7859','473932',3)+r(-50,-82,101,19,6,'ec9265','473932',3.2)+l('M-39-34Q-2-26 38-34','ffe6b4',2.8)
s+=at(49,531,plant,.87)
function yarn(fill){
 return l('M-172 58C-146 31-88 66-55 53Q-28 44-51 38Q-75 39-61 53C-39 68-10 58 13 34','b04837',3.5)+
 dot(0,0,42,fill,'3d302b',3)+l('M-36-19Q-17-19 15 34M-42-8Q-17-3 6 40M-42 4Q-20 8-7 41M-38 18Q-23 26-21 36M-28-29Q-5-21 22 35M-21-24Q-6-38 14-39M-13-17Q6-32 29-30M-4-7Q19-24 33-22M3 1Q19-15 41-9M10 9Q25-2 41 2M17 19Q28 10 39 13','953f35',2.4)
}
s+=e(568,559,68,10,'b48768',null,0,.3)+at(571,519,yarn('f47c60'),.96)
s+=e(336,535,211,24,'93744e',null,0,.19)+e(323,535,125,18,'76583d',null,0,.15)
s+=p('M-10 614 Q102 586 230 596 Q355 608 470 593 Q618 578 730 603 V1300 H-10Z',cream)
function bowl(fill='89c6c1'){
 let a='';for(let i=0;i<7;i++)a+=dot(-18+i*6,-10-(i%3)*3,6,i%2?'c07d4a':'eba15d',K,2.2)
 return a+p('M-24-9Q0-5 24-9 L31 10Q32 19 3 18Q-31 18-31 12Z',fill,K,3)+at(0,5,p('M-10-1Q-3-10 6-3L10-6V5L6 3Q-4 11-10-1',WH)+dot(-5,-1,1.5,K),.94)
}
const snack=bowl('f4b349')
const happy=p('M-20-5Q-21-24-15-22L-7-15Q0-17 9-14L16-21Q21-21 20-4C34 27-33 27-20-5Z','ffce5c',K,3)+l('M-14 0Q-10-6-6 0 M6 0Q10-6 14 0 M-4 5Q0 11 4 5',K,2.6)+e(-15,5,3.25,2,red)+e(15,5,3.25,2,red)
const health=heart('f58073',K,2.4)+l('M-11 0H-6L-3-4L1 5L4 0H11',WH,2.1)
const bond=at(0,0,basicPaw(K),1.1)+at(0,0,basicPaw('ed9f9c'),.92)+at(0,6,heart('fff6dc'),.4)
function wand(){
 return l('M-24 17L-2-22',K,6)+l('M-2-22Q36-39 21 0',K,2.5)+
 at(16,8,p('M0-9Q-30-7-13 16Q-1 14 0-9','f17560',K,2.8)+p('M0-9Q0 15 12 17Q26-4 0-9','ffd35f',K,2.8)+dot(0,-9,5,WH,K,2),1,19)
}

const art={
  bowl:at(0,0,snack,1.55),
  food:at(0,0,at(0,0,p('M-18-16 L-22-29 L21-29 L18-17 Q30 9 24 23Q-7 28-24 21Q-30 13-18-16Z','f6c154',K,3)+l('M-18-16L18-16',K,2.4)+at(0,4,basicPaw(K),.64),.9,-7),1.58),
  health:at(0,0,health,2.7),
  mood:at(0,4,happy,2.05),
  bond:at(0,1,bond,2.1),
  wand:at(0,0,wand(),1.72),
  paw:at(0,0,basicPaw(YL),2.24,-14),
  star:at(0,0,star('eda92e'),4.3,-8),
  back:l('M32 0 H-32 M-5 -27L-34 0L-5 27',K,10),
  close:l('M-25 -25L25 25 M25 -25L-25 25',K,10),
  heart_note:at(-472,-185,at(-5,0,p('M447 212Q434 199 441 179C457 138 536 150 544 177C555 206 511 231 472 222L450 233L452 217Z',WH,'38352e',2.9)+at(492,189,heart('ed6b57'),1.5,-9)),.96),
  pencil:at(0,0,at(0,0,at(0,0,p('M-5 8V-12 Q0-15 5-12V8L0 16Z','ffcf4c',K,2.4)+l('M-5-7H5M-5 8H5',K,2),1,40),.97),3.3),
  next:l('M-13 -29 L16 0 L-13 29',K,11),
  cat_head:at(0,3,at(0,0,cathead(K)+dot(-9,0,5.3,YL)+dot(9,0,5.3,YL)+dot(-9,0,2.6,K)+dot(9,0,2.6,K)+l('M-19 3l-9 -2M-19 7l-9 3 M19 3l9 -2M19 7l9 3',K,2.4),.8),1.7),
  moon:at(3,3,at(0,0,p('M0-12C-11-9-5 9 10 5Q2 18-10 8Q-19-2-6-10Z','528779')+at(6,-5,shine('528779'),.42)),3.25),
  shine:at(0,0,shine('fffaf2'),3.5),
  underline:l('M-46 2 Q-18 -4 46 0','ffe079',5),
  check:l('M-27 0L-8 21 L29 -23',K,11),
  plus:l('M-26 0H26M0-26V26',K,10),
  fish:at(0,0,at(0,0,p('M-20-9Q-11-22 6-10L20-17L17 12L7 5Q-8 17-20 6Z','92c7c0',K,3)+dot(-10,-3,2.7,K)+l('M-2-12Q3-2-2 8',K,2.2),1,-22),2.15),
  yarn:at(0,0,yarn('f47c60').slice(yarn('f47c60').indexOf('<ellipse')),.98),
  note:at(0,0,heart('ed6b57'),2.6,-8),
  leaf:at(0,30,leaf(0,0,30,.98)),
};
module.exports={art,window:s};
