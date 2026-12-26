// Original scene HUD illustrations. Run with Node.js + sharp; --export DIR includes editable SVG.
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const exportSource = process.argv[2] === '--export';
const out = exportSource ? path.resolve(process.argv[3]) : path.resolve(__dirname, '../../godot-game/assets/ui/scene_badges');
const ink='793f28', snow='fffbdf', cream='fff3cd';
const color=x=>x==='-'?'none':x.startsWith('@')?'url(#'+x.slice(1)+')':'#'+x;
const shape=(tag,args,f='-',s=ink,w=2.1,o=1)=>'<'+tag+' '+args+' fill="'+color(f)+'" stroke="'+color(s)+'" stroke-width="'+w+'" opacity="'+o+'"/>';
const d=(v,...a)=>shape('path','d="'+v+'"',...a);
const e=(x,y,w,h,...a)=>shape('ellipse','cx="'+x+'" cy="'+y+'" rx="'+w+'" ry="'+h+'"',...a);
const c=(x,y,r,...a)=>e(x,y,r,r,...a);
const box=(x,y,w,h,r,...a)=>shape('rect','x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+r+'"',...a);
const g=(t,z,a=1)=>'<g transform="'+t+'" opacity="'+a+'">'+z+'</g>';
const at=(x,y,z,s=1,a=0)=>g('translate('+x+' '+y+') rotate('+a+') scale('+s+')',z);
const spin=(a,x,y,z)=>g('rotate('+a+' '+x+' '+y+')',z);
const flip=(x,z)=>z+g('translate('+2*x+' 0) scale(-1 1)',z);
const ln=(p,s=ink,w=1.4,a=1)=>d(p,'-',s,w,a);
const hi=(p,w=2.2,a=.86)=>ln(p,snow,w,a);
const fill=(p,f,a=1)=>d(p,f,'-',0,a);
const sh=(p,a=.21)=>fill(p,'6c2f15',a);
const nub=(x,y,r,f=snow,a=.85)=>c(x,y,r,f,'-',0,a);
const under=(x,y,w,h)=>e(x,y,w,h,'773312','-',0,.24);
const loop=(n,fn)=>Array.from({length:n},(_,i)=>fn(i)).join('');
const shine=(x,y,s=1)=>at(x,y,d('M0 -9 Q1 -1 7 0 Q1 1 0 9 Q-1 1 -7 0 Q-1 -1 0 -9Z',snow,'edaa36',1.2),s);
const defs=[];
function grad(k,colors,radial=false){
 const tag=radial?'radialGradient':'linearGradient';
 const attr=radial?'cx=".37" cy=".29" r=".75"':'x1=".3" x2=".51" y1="0" y2="1"';
 const stops=colors.split(' ').map((v,i,a)=>'<stop offset="'+i/(a.length-1)+'" stop-color="#'+v+'"/>').join('');
 defs.push('<'+tag+' id="'+k+'" '+attr+'>'+stops+'</'+tag+'>');
}
grad('bark','c18961 965332 67341e');
grad('cedar','ffe2af efb673 d9864d');
grad('wood','ffe8b0 ffd38c f7c280 eba962');
grad('warm','fff7df ffebc9 f6d19e',true);
grad('paper','fffef3 fff2d7 f4d1a4');
grad('edge','f09b51 c16938 904629');
grad('cocoa','b86b40 743b23 582917');
grad('red','ffa06e e65f42 b33529');
grad('mint','c6ebc4 87c5a2 62a593');
grad('jade','94c9a2 4b9780 327065');
grad('sky','cbebef 8fc1d3 6898b3');
grad('lilac','e6d3f2 c6a7de 9270b1');
grad('gold','fff6a6 ffd355 ef9d2a');
grad('honey','ffdb7b fda74f e87330');
grad('leaf','c4d667 94b747 6a932d');
grad('blush','ffc3b1 ff8671 de5445');
grad('heart','ff8979 f23749 bf2c28',true);
grad('blue','a1d2df 739aba 557895');
function paw(f,edge='-'){
 return d('M-10 5 Q-4 -5 0 -4 Q5 -4 10 5 C14 12 7 16 1 13 C-3 12 -6 16 -10 12 Q-13 10 -10 5',f,edge,1.4)+
 flip(0,spin(-28,-12,-4,e(-12,-4,3.6,5,f,edge,1.4))+spin(-13,-4.4,-10,e(-4.4,-10,3.7,5,f,edge,1.4)));
}
const heart= d('M0 14 C-26 -2 -11 -18 0 -7 C10 -19 26 -4 0 14Z','@heart','9d3425',1.8)+hi('M-11 -3 Q-10 -8 -6 -8',1.9);
const fish=d('M-17 0 Q-7 -16 10 -4 L18 -10 Q21 0 18 10 L10 4 Q-7 16 -17 0Z','@honey',ink,1.8)+nub(-9,-1,1.9,ink,1)+ln('M-5 -8 Q0 -1 -5 8 M2 -4 Q6 0 2 4','bb612e',1.5)+hi('M-12 -4 Q-7 -8 -2 -7',1.5);
const leaf=d('M0 0 Q-17 -19 1 -35 Q20 -20 0 0Z','@leaf','657125',1.6)+ln('M0 1 Q3 -9 0 -23','657125',1.5)+hi('M-6 -16 Q-5 -23 0 -30',1.6,.55);
const leaves=at(0,0,leaf,.96,-34)+at(0,0,leaf,.87,28)+at(0,0,leaf,.65,60);
const rivet=c(0,1,3.5,'9a5534',ink,1.1)+c(0,0,3,'@gold',ink,.8)+nub(-.6,-1,1.1);
const gear=loop(8,i=>spin(45*i,0,0,box(-5.2,-28,10.4,17,1.9,'@paper',ink,2)))+c(0,0,21,'@paper',ink,2)+
 loop(8,i=>spin(45*i,0,0,box(-4.1,-25,8.2,10,1,cream,'-')))+hi('M-17 -4 Q-14 -17 0 -18',2.6)+c(0,0,9,'@edge',ink,1.8)+c(0,2,6.7,'c68852','-',0)+hi('M-6 5 Q0 11 6 5',1.4);
const base=c(100,106,92,'@bark','6e3a25',2.4)+
 flip(100,ln('M13 123 l1 12 M20 145 l5 9 M29 155 l7 10 M56 170 l12 20','76381c',1.6,.7))+
 c(100,98,92,'@cedar','89442a',2.2)+c(100,98,88.5,'-','ffe7b5',2.1,.85)+
 loop(7,i=>spin(9+i*51,100,98,d('M99 6 l2 11 l1 -10','994d2f','984f2e',.8)+hi('M103 8 l-.5 9',1.2)))+
 c(100,98,80,'@warm','b9673b',1.5)+c(100,98,77,'-','fff7e9',2.3,.95)+
 flip(100,ln('M34 83 Q41 43 81 32 M24 103 Q26 127 45 145','d69c61',1.3,.5)+hi('M34 75 Q43 45 73 35',2.1,.55))+
 under(100,131,64,13);
const plaquePath='M36 141 Q41 138 100 139 Q158 138 164 141 Q169 142 178 158 Q181 162 178 166 L168 182 Q166 186 161 186 Q100 185 39 186 Q34 186 31 181 L21 166 Q19 162 22 158 Q30 144 36 141Z';
const plate=g('translate(0 3)',d(plaquePath,'9d542d',ink,2.3))+d(plaquePath,'@wood',ink,2.2)+
 hi('M25 160 L34 145 Q35 143 41 143 Q95 141 160 143 Q165 143 169 150',2.1)+
 ln('M31 176 Q33 183 42 183 L157 183 Q165 184 168 177','b87038',1.8,.68)+
 loop(6,i=>at(36,148+i*5.7,ln('M0 0 q17 -1 35 .2 t33 .3 t30 -.4 t29 .1',i%3?'ab5a27':'fff2ac',i%3?1.1:1.6,.16),1,.35*Math.sin(i*2)))+
 flip(100,fill('M26 163 Q31 160 42 163 Q28 166 26 163 M37 174 Q43 171 50 174 Q45 176 37 174','b46b32',.25));
const badges={};
function add(key,art){badges[key]=base+art+plate;}
// Satchel and album.
const stitch=(p,t='ffe5b4')=>'<path d="'+p+'" stroke="#'+t+'" stroke-dasharray="3 3" fill="none" stroke-width="1.3"/>';
add('bag',at(157,137,leaves,.92,17)+at(48,131,leaves,.86,-30)+
 ln('M78 40 C70 5 130 5 122 40',ink,13)+ln('M78 40 C70 5 130 5 122 40','d07947',8)+hi('M79 28 Q83 13 108 17')+
 flip(100,box(34,73,36,61,11,'@edge')+box(31,78,30,22,6,'@cedar')+at(39,92,rivet,.9))+
 box(47,32,106,111,26,'@edge',ink,2.4)+box(54,29,92,113,22,'@mint',ink,2)+
 box(46,27,108,61,21,'@jade',ink,2.4)+box(46,23,108,58,19,'@mint',ink,2)+
 hi('M51 44 Q50 29 66 28 H131')+stitch('M51 57 Q51 76 68 76 H131 Q148 76 149 58')+
 at(100,50,paw(cream,'965126'),1.05,-12)+
 flip(100,box(60,65,15,33,5,'@edge',ink,1.6)+box(58,76,19,11,3,'@gold',ink,1.5)+at(67,78,rivet,.61))+
 box(59,94,82,42,10,'@honey',ink,2)+hi('M64 102 Q65 97 76 97 H120')+
 box(61,104,78,5,2.5,'925031','-',0)+box(117,104,8,16,3,'@gold',ink,1.4)+at(47,37,shine(0,0),1.4));
function book(f,front){
 return box(-52,-56,106,124,8,'@cocoa')+box(-46,36,95,27,5,'@paper')+
 ln('M-37 56 H42 M-39 60 H38','c38156',1.1,.71)+box(-52,-64,106,116,7,f)+
 hi('M-47 43 V-53 Q-47 -59 -39 -59 H37')+box(-52,-64,16,116,6,'@edge')+
 ln('M-50 -45 H-37 M-51 31 H-38','ffd995',3)+ln('M-47 -51 V23','fbc885',1.7,.8)+
 d('M17 52 V75 L26 68 L34 75 V52Z','@red',ink,1.2)+front;
}
function face(f,patch,smile=false){
 const eye=smile?ln('M-17 -3 Q-13 -9 -9 -3',ink,3):e(-13,-5,3.8,5.4,'592f20','-')+nub(-14,-7,1.4);
 return d('M-30 -10 Q-37 -42 -30 -41 Q-25 -43 -12 -28 Q0 -31 12 -28 Q30 -46 32 -39 Q35 -34 31 -10 C48 32 -48 32 -30 -10Z',f,ink,2.2)+
 flip(0,fill('M-28 -35 Q-26 -35 -18 -26 L-28 -18Z','f7a58a'))+patch+
 flip(0,eye+e(-21,3,5.6,3.1,'f08b70','-',0,.68)+ln('M-24 -1 L-37 -5 M-24 3 L-37 5',ink,1.5))+
 d('M-3 -3 H3 L0 0Z','dc7963',ink,.8)+ln('M-6 2 Q-3 7 0 1 Q4 7 6 2',ink,1.4);
}
const tabby=fill('M-10 -28 Q-7 -16 -4 -18 L-6 -28 M-3 -29 Q3 -8 4 -29 M6 -29 Q9 -16 12 -27','df7829')+
 fill('M-31 0 Q-10 4 0 -10 Q15 5 31 0 Q26 19 0 18 Q-22 18 -31 0',snow);
add('album',at(98,82,book('@jade',box(-29,-52,74,94,9,'@paper',ink,1.3)+at(9,-3,face('@honey',tabby),.83)+
 ln('M-8 24 H28 M-2 31 H20','b06942',2)),.98,-11)+
 at(148,108,c(0,2,23,'@cocoa')+c(0,0,23,'@gold')+c(0,0,19,'@wood','fff6bf',1.8)+at(0,0,paw(ink),.87),.96,16)+shine(158,47,1.2));
const bubbles=c(0,0,10,'@sky','6597ad',1.6)+hi('M-7 0 Q-6 -6 0 -7',2.8)+nub(4,5,1.7);
add('clean',at(159,94,ln('M-39 -77 L-16 11',ink,13)+ln('M-39 -77 L-16 11','eaab62',9)+hi('M-41 -77 L-26 -12')+
 d('M-28 -9 C-36 12 -26 33 -38 44 Q-13 58 18 35 Q-1 26 -12 -13Z','@gold')+
 ln('M-24 -2 Q-22 35 -29 46 M-19 1 Q-15 20 -11 35 M-15 4 Q-5 25 9 39','c97b31',1.7)+
 spin(-15,-18,0,box(-37,-12,35,15,4,'@red')),1,5)+
 d('M36 77 L47 130 Q84 151 118 130 L129 77Z','@sky')+
 hi('M45 84 L53 126',4)+e(82,77,47,11,'@blue')+
 loop(7,i=>at(44+12*i,74-Math.sin(i*3)*5,bubbles,.8+Math.sin(i*2)*.34))+
 ln('M35 78 Q84 98 130 78',ink,10)+ln('M35 78 Q84 98 130 78','fff7df',5)+
 ln('M34 84 C35 125 129 125 130 84',ink,4.8)+ln('M34 84 C35 125 129 125 130 84','ffefc1',2.1)+
 box(67,110,32,11,5,'@red',ink,1.4)+at(57,42,bubbles,1.14)+at(79,28,bubbles,.67)+at(88,57,bubbles,.52)+shine(167,90,1.4)+shine(36,51,.9));
function cottage(shop){
 return box(44,61,112,82,5,'@cedar')+
 loop(6,i=>ln('M'+(53+18*i)+' 72 V137','b3673b',1.3,.57))+
 sh('M44 78 L96 33 L156 72 V91 L100 55 L44 95Z')+
 d('M69 141 V111 C69 69 131 69 131 111 V141Z','@bark')+
 d('M76 141 V112 C76 78 124 78 124 112 V141Z','@cocoa')+
 (shop?box(79,96,42,40,6,'@mint')+ln('M100 96 V135 M81 110 H117','985234',3):
 at(99,127,face('@honey',tabby,true),.75))+
 d('M25 70 L89 16 Q99 7 110 16 L175 70 Q179 78 164 82 L100 34 L36 82 Q21 82 25 70Z',shop?'@jade':'@red',ink,2.7)+
 hi('M31 70 L94 18 Q99 15 105 19',2.6)+
 (shop ? c(100,46,13,'@edge')+at(100,46,paw(cream),.64) : c(100,60,18,'@edge')+at(100,60,paw(cream),.82))+at(45,140,leaves,.94,-23)+at(155,138,leaves,.68,16);
}
add('house',cottage(false)+at(157,48,gear,.99,7)+shine(35,46,.86));
const canopy=loop(7,i=>{
 const x=31+i*19.7;return d('M'+x+' 68 h20.1 l7 24 q-10 19 -22 2 Z',i%2?'@paper':'@red',ink,1.4);
});
add('cafe',cottage(true)+sh('M45 77 H156 V107 H46Z')+at(-5,0,canopy)+box(27,60,138,11,4,'@edge')+
 at(41,111,gear,.92,-15)+shine(146,36,.8));
// Serving cats, menu, advertising and reports.
const bow=flip(0,d('M-1 -4 Q-18 -15 -18 -8 L-18 8 Q-17 16 -1 4Z','@red')+ln('M-11 -2 L-3 0 L-9 4','a53828',1.3))+c(0,0,5,'@red','a53828',1.6);
const bib=fill('M-33 -3 Q-10 2 0 -21 Q8 1 33 -3 Q29 17 0 18 Q-24 18 -33 -3',snow);
function server(coat,mark,wink){
 return d('M-17 9 Q-40 31 -30 59 L32 62 Q40 35 17 9Z',coat)+d('M-18 10 L0 52 L18 10Z',cream,ink,1.2)+
 face(coat,mark,wink)+at(0,21,bow,.91)+
 flip(0,e(-26,52,12,9,'@paper')+ln('M-27 56 V60 M-31 55 L-32 58','b67d5d',1.2));
}
add('shift',at(63,81,server('@honey',tabby,true),.97,-4)+at(136,84,server('@blue',bib,false),.92,5)+at(102,30,heart,.91,10)+shine(43,34,.84));
const cup=ln('M26 -15 Q58 -20 47 -2 Q43 5 32 7',ink,12)+ln('M26 -15 Q58 -20 47 -2 Q43 5 32 7',cream,7)+
 e(0,19,47,11,'@paper')+under(1,19,32,7)+d('M-36 -19 Q-34 22 0 22 Q34 22 36 -19Z','@paper')+
 e(0,-20,36,11,'@paper')+e(0,-19,31,7,'@cocoa','c0884a',1.2)+g('translate(0 -19) scale(.93 .38)',paw('ffdf96'))+
 at(0,3,paw('bd6232'),.5)+hi('M-31 -10 Q-28 2 -21 8',2.4)+
 ln('M-15 -33 C-6 -45 -26 -43 -14 -55 M3 -36 C15 -47 -10 -47 2 -61 M19 -34 C27 -43 12 -46 19 -51','dda465',3.9,.8)+
 hi('M-14 -33 C-5 -45 -25 -43 -13 -55 M4 -36 C16 -47 -9 -47 3 -61 M20 -34 C28 -43 13 -46 20 -51',3.3);
add('menu',at(85,82,book('@red',box(-28,-54,72,96,6,'@paper',ink,1.4)+at(7,-28,fish,1.19)+
 loop(3,i=>at(-15,-5+i*15,nub(0,0,3.5,'d47f48')+ln('M8 -1 H45 M8 4 H32','c59a71',2)))),.97,-12)+
 at(133,118,cup,1.04,6)+shine(149,37,1.1));
const horn=d('M-35 7 L-12 6 L-5 46 Q-14 56 -27 51Z','@jade')+ln('M-29 13 L-21 44','a8d6ad',3)+
 box(-69,-18,37,36,11,'@red')+hi('M-64 -8 Q-64 -13 -57 -14')+
 d('M-33 -19 Q11 -24 43 -52 V52 Q7 23 -33 19Z','@paper',ink,2.4)+
 sh('M-26 14 Q15 6 41 22 L43 51 Q15 26 -26 19Z',.17)+hi('M-26 -13 Q12 -21 36 -41',3.5)+
 box(-54,-22,29,44,7,'@red')+hi('M-49 12 V-15 H-38')+
 at(-2,0,paw('db6946'),1.12,6)+e(42,0,23,54,'@red',ink,2.4)+e(43,0,16,45,'@cocoa')+hi('M24 -15 Q29 -46 40 -49')+
 d('M29 -13 Q54 -20 52 0 Q52 19 30 13Z','@paper',ink,1.5)+e(47,0,6,12,'@honey',ink,1.3);
add('promo',at(93,78,horn,1.05,-22)+at(155,111,heart,.96,9)+
 ln('M165 46 L178 35 M171 59 L187 57 M174 70 L184 75','bc5829',5)+
 ln('M165 45 L178 34 M171 58 L187 56 M174 69 L184 74','ffbb47',3)+shine(50,48,1.3));
function coin(){
 return c(0,3,35,'@edge','944817',2.6)+c(0,0,35,'@gold','a75a19',2.2)+
 c(0,0,31,'-','fff49b',2.4)+c(0,0,26,'@honey','ce7a1a',1.8)+
 hi('M-31 -8 Q-26 -29 -6 -31',2.4)+at(0,1,paw('cb7321'),1.25)+at(0,-1,paw('fff49b'),1.23)+
 shine(24,19,.98);
}
add('report',at(90,79,box(-52,-56,112,127,8,'@edge')+box(-51,-60,107,124,7,'@jade')+
 box(-44,-54,93,108,4,'@paper',ink,1.6)+
 d('M-17 -48 V-60 H-5 C-4 -76 13 -76 14 -60 H26 V-48Z','@gold',ink,1.9)+nub(4,-61,3.3,ink)+
 loop(3,i=>box(-31+23*i,18-15*i,17,20+15*i,2,['@gold','@mint','@red'][i],ink,1.4))+
 ln('M-35 39 H42 M-34 6 L-14 -13 L0 -5 L31 -34 M15 -34 H32 V-19','98422a',5)+
 ln('M-34 5 L-14 -14 L0 -6 L31 -35 M15 -35 H32 V-20','f87848',2.7),1,-7)+at(147,113,coin(),.95,8)+shine(155,42,1.2));
function stack(x,y,n){
 return at(x,y,loop(n,i=>at(0,-i*8,e(0,0,24,8,'ae591d',ink,1.2)+box(-24,-9,48,10,4,'@gold','a95523',1.5)+
 ln('M-17 -6 V0 M-10 -5 V2 M-3 -3 V2 M14 -5 V1','d38522',1.4)+e(0,-9,24,7,'@gold','a95523',1.3)+e(0,-9,17,4,'@honey','fff483',1.4))));
}
add('income',stack(61,128,6)+stack(136,127,11)+at(93,78,coin(),1.47,-14)+
 at(145,116,coin(),.8,18)+stack(58,133,2)+shine(82,32,1.3)+shine(37,67,1.1)+shine(165,94,.91));
badges.coin=at(100,96,coin(),2.45);
// Meals and supplies.
function foodPack(){
 return box(-26,-45,52,85,6,'@paper')+box(-30,-51,60,14,3,'@red')+hi('M-26 -47 H25')+
 ln('M-25 -38 H26','be5233',2)+c(0,-8,21,'@honey','b86436',1.3)+at(0,-8,paw(snow),.87);
}
const yarn=c(0,0,28,'@lilac')+
 ln('M-16 22 Q-19 -12 10 -25 M-10 25 Q-8 -12 17 -21 M-4 27 Q-3 -7 22 -16 M-26 -11 Q-18 -16 4 -19 M-27 -1 Q-19 -9 -6 -10 M-1 11 Q17 -1 27 -5 M-2 19 Q12 8 27 4 M5 27 Q10 21 23 16','8259a1',2)+
 hi('M-21 -12 Q-13 -22 -4 -23',3);
add('shop',at(143,74,yarn)+at(85,68,foodPack(),.96,-8)+at(102,85,fish,1.53,15)+
 d('M34 83 L47 134 Q49 140 57 140 H143 Q151 140 153 134 L166 83Z','@honey')+
 loop(6,i=>box(56+i*16,96,8,34,4,'@edge','b25228',1.5))+
 box(28,74,144,18,7,'@red')+hi('M33 82 Q33 78 41 78 H163')+
 flip(100,ln('M56 83 L97 31',ink,13)+ln('M56 83 L97 31','ffd084',9)+hi('M58 77 L92 34')+at(56,82,rivet,1.4))+
 c(100,111,21,'@paper')+at(100,111,paw('c65728'),.92)+shine(39,45,1.3));
const bowl=d('M-50 -9 Q-59 7 -66 29 C-68 53 68 53 66 29 Q57 4 50 -9Z','@mint',ink,2.5)+
 e(0,-9,50,14,'@paper')+e(0,-9,45,11,'@cocoa')+
 loop(13,i=>at(-36+(i%7)*12+(i>6?6:0),-14-5*Math.cos(i*2)+(i>6?6:0),e(0,0,8,7,'@honey',ink,1.3)+hi('M-5 0 Q-4 -4 0 -4',1.5)))+
 ln('M-50 -9 C-49 12 49 12 50 -9',ink,8)+ln('M-50 -9 C-49 12 49 12 50 -9',cream,5)+
 sh('M-65 27 C-22 41 28 39 65 27 Q64 46 0 45 Q-65 45 -65 27Z')+
 hi('M-50 0 L-58 23',3)+at(0,23,fish,1.16);
add('care',at(84,78,foodPack(),1.25,-13)+at(137,54,heart,1.85,9)+at(106,98,bowl)+shine(38,65,1.2));
async function render(){
 fs.mkdirSync(out,{recursive:true});
 for(const [name,art] of Object.entries(badges)){
   const used=defs.filter(s=>art.includes('url(#'+s.match(/id="([^"]+)"/)[1]+')'));
   const source='<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 200 200" stroke-linecap="round" stroke-linejoin="round"><defs>'+used.join('')+'</defs>'+art+'</svg>';
   if(exportSource) fs.writeFileSync(path.join(out,name+'.svg'),source);
   await sharp(Buffer.from(source)).resize(512,512).png({compressionLevel:9}).toFile(path.join(out,name+'.png'));
 }
}
render().catch(err=>{console.error(err);process.exitCode=1;});
