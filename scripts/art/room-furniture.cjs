// Original floor objects for the cafe and cattery. Run with Node + sharp.
// Optional --export DIR writes the standalone editable SVG files alongside PNGs.
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const exporting = process.argv[2] === '--export';
const output = exporting ? path.resolve(process.argv[3]) :
  path.resolve(__dirname, '../../godot-game/assets/ui/room_furniture');
const items = {};
const defs = {};
const repeat = (n, fn) => Array.from({length:n}, (_,i)=>fn(i)).join('');
function paint(id, palette, kind='vertical') {
  const tag = kind === 'radial' ? 'radialGradient' : 'linearGradient';
  const dir = {vertical:'x2="0" y2="1"', horizontal:'x2="1" y2=".1"', radial:'cx=".34" cy=".21" r=".84"'}[kind];
  const stops = palette.split(' ').map((c,i,list)=>'<stop offset="'+i/(list.length-1)+'" stop-color="#'+c+'"/>').join('');
  defs[id] = '<'+tag+' id="'+id+'" '+dir+'>'+stops+'</'+tag+'>';
}
paint('wood','ffe5ac edbd80 dca26a');
paint('rim','e8b37e f2c486 d59258 b77340 905334','horizontal');
paint('leg','b67646 dca065 a66438 734325','horizontal');
paint('walnut','6d412d a7663a 91562e');
paint('rope','e9bf88 f8dfac e7bd8d c79461 996443','horizontal');
paint('cream','fffdf1 fff3d6 e5c9a8 b69279','radial');
paint('milk','fffce8 f8dcb6 c29070');
paint('pink','ffd9bf f1a486 d57965 b75c48','radial');
paint('mint','eaf2c9 b1d7b4 91bfab 6f9e90','radial');
paint('sage','91ba9a c3e0bc a3ccb0 7fad99 547669','horizontal');
paint('dark','48302b 644035 a87149');
paint('pot','cf7851 ffbe87 e89565 b9664a 894734','horizontal');
paint('leaf','c4d883 88b05c 517a44');
paint('leaf2','b1bf62 658848 435936');
paint('berry','ffad82 f35b40 a8362b','radial');
defs.shadow = '<radialGradient id="shadow"><stop stop-color="#50261b" stop-opacity=".62"/><stop offset=".55" stop-color="#652c16" stop-opacity=".36"/><stop offset="1" stop-color="#612312" stop-opacity="0"/></radialGradient>';
const brown = '80533c';
const light = 'fff9df';
const color = s => !s?'none':defs[s]?'url(#'+s+')':'#'+s;
const shape = (t,a,f,s=brown,w=1.05,o=1) => '<'+t+' '+a+' fill="'+color(f)+'" stroke="'+color(s)+'" stroke-width="'+w+'" opacity="'+o+'"/>';
const p = (d,...a) => shape('path','d="'+d+'"',...a);
const e = (x,y,u,v,...a) => shape('ellipse','cx="'+x+'" cy="'+y+'" rx="'+u+'" ry="'+v+'"',...a);
const dot = (x,y,r,f=light,o=1) => e(x,y,r,r,f,null,0,o);
const rect = (x,y,w,h,r,...a) => shape('rect','x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+r+'"',...a);
const line = (d,s=brown,w=1,o=1) => p(d,null,s,w,o);
const hi = (d,w=1.45,o=.8) => line(d,light,w,o);
const shade = (d,o=.18) => p(d,'53271a',null,0,o);
const at = (x,y,d,s=1,r=0) => '<g transform="translate('+x+' '+y+') rotate('+r+') scale('+s+')">'+d+'</g>';
const mirror = (d,x=128) => d+'<g transform="translate('+2*x+' 0) scale(-1 1)">'+d+'</g>';
const shadow = (x,y,w,h,o=1) => e(x,y,w,h,'shadow',null,0,o);
const paw = f => p('M-8 4Q0 -10 8 4C12 12 5 11 0 10C-5 11 -12 12 -8 4',f,null)+
  mirror(at(-4,-8,e(0,0,2.9,4,f,null),1,-15)+at(-10,-3,e(0,0,2.6,3.6,f,null),1,-26),0);
const stitch = (d,c=light) => '<g stroke-dasharray="2.4 2.8">'+line(d,c,1,.85)+'</g>';
const grain = (x,y,w) => at(x,y,line('M-44 0 Q-12 -1 8 0 T47 0 M-27 -2 Q-18 -3 -8 -2 M20 2h12','ab6237',.7,.3)+hi('M-41 1 Q-21 0 -5 1',.8,.35),w/100);

// Cat-ear litter hood, with a removable green tray.
items.litter_box = shadow(131,210,122,37)+shadow(127,213,106,23)+
  mirror(p('M49 113Q36 46 50 45Q66 44 100 75Z','milk')+
    p('M55 94Q46 55 54 56Q63 57 83 76Z','pink','c68f76',.85)+hi('M47 70Q44 46 53 48'))+
  p('M26 178Q27 104 54 80C88 48 165 46 201 80Q228 104 230 178Q219 202 126 202Q32 203 26 178Z','cream')+
  hi('M34 138Q39 67 115 63',3)+
  p('M56 177Q55 91 128 91Q199 91 200 177Z','sage','73937e',1.4)+
  p('M65 178Q65 101 128 101Q190 101 191 178Z','dark')+
  hi('M63 139Q75 91 134 94',1.7)+
  p('M68 167Q76 151 102 153Q134 145 162 153Q184 155 189 170L185 182H68Z','wood')+
  repeat(31,i=>at(82+((i*19)%94),156+(i*103)%12,e(0,0,2.2,1.7,i%3===0?'c29368':'fff3cf','c99868',.75),1,i*47))+
  p('M25 160Q127 181 231 160L223 203Q218 228 128 228Q37 228 33 203Z','sage','5d776b')+
  p('M25 155Q126 176 231 155Q237 156 234 166Q130 191 22 166Q19 156 25 155','mint','597464')+
  hi('M25 158Q112 176 226 158',2)+hi('M36 174L42 201Q44 207 54 210',2.6,.58)+
  shade('M34 202Q70 226 199 211Q218 206 224 195Q224 228 128 228Q40 228 34 202')+
  rect(110,181,36,32,11,'milk','aa8c6c')+at(128,198,paw('c88656'),.86)+
  at(128,75,paw('b8825b'),.76);

function pole(x,y,h) {
  return at(x,y,e(0,h,16,5,'walnut')+rect(-16,0,32,h,3,'rope')+
    repeat(Math.floor((h-5)/4),i=>at(0,3+4*i,line('M-16 1Q-1 6 16 -1','91623f',.85,.72)+hi('M-13 0Q-6 2 2 1',.9,.8)))+
    shade('M-16 2H16V13Q5 18 -16 13Z'));
}
function disk(x,y,w,h,t=9) {
  return at(x,y,p('M-'+w+' 0v'+t+'a'+w+' '+h+' 0 0 0 '+(2*w)+' 0v-'+t+'Z','rim')+
    e(0,0,w,h,'wood')+grain(-w*.29,-h*.19,w)+grain(w*.43,h*.44,w*.68)+
    e(0,0,w-1.4,h-1.2,null,light,1.2,.62));
}
items.cat_tree = shadow(128,217,110,31)+shadow(126,219,83,23)+disk(128,204,90,19)+
  shadow(89,202,39,10)+pole(89,94,107)+shadow(165,201,46,12)+
  p('M119 149V195C119 214 213 214 213 195V149Z','cream')+
  p('M139 201V186C139 154 191 154 191 186V201Q165 208 139 201Z','rim')+
  p('M144 200V186C144 161 186 161 186 186V200Q166 205 144 200Z','dark')+
  p('M145 198Q159 190 185 197L185 200Q162 205 145 200','pink')+
  shade('M119 149H213V163Q166 176 119 162Z')+disk(166,143,58,14,7)+
  e(166,140,56,13,'mint')+hi('M116 139Q126 130 168 129')+
  disk(89,97,54,12,7)+pole(89,45,54)+pole(164,43,94)+
  line('M203 43v46','775132',2)+line('M202 43v46','ffe5b1',.8)+
  e(203,94,13,14,'pink')+hi('M194 91Q196 85 201 84',2)+
  stitch('M192 96Q205 101 214 93')+
  disk(149,42,79,15,7)+
  p('M73 30Q71 17 148 17Q225 17 225 30V42Q220 56 148 56Q76 56 73 42Z','sage','6c785c')+
  e(149,30,76,15,'mint')+e(149,30,59,10,'cream','839970',.8)+
  stitch('M78 42C95 55 205 54 221 42')+hi('M77 30Q81 20 127 18',2);

const wicker = (y,w,deep,phase) => {
  const arc = 'M-'+w+' 0Q0 '+(2*deep)+' '+w+' 0';
  return at(128,y,line(arc,'824527',8)+line(arc,'rim',6.8)+
    repeat(22,i=>{
      const dx=(i-10.5+phase)/11.5;
      return at(dx*w,deep*(1-dx*dx),line('M-2 -3L1 3','84522d',1.5,.72)+
        hi('M-1 -2L2 2',1.1,.6),1,-dx*deep*.95);
    }));
};
const pillow = (x,y,s,a) => at(x,y,p('M-31 -14Q-37 -26 -21 -21Q-4 -25 21 -21Q36 -26 31 -14Q35 0 31 12Q37 25 21 21Q0 24 -21 21Q-37 26 -31 12Q-35 0 -31 -14Z','mint','5a8067')+
  stitch('M-27 -13Q-29 -19 -19 -17Q0 -21 19 -17Q29 -19 27 -13Q31 0 27 13Q29 19 19 17Q0 21 -19 17Q-29 19 -27 13Q-31 0 -27 -13Z')+
  at(0,0,paw('fff5dc'),1.2),s,a);
items.bed = shadow(128,209,124,38)+shadow(128,208,104,26)+
  p('M18 143Q20 95 128 94Q236 95 238 143L219 199Q214 225 128 225Q45 225 37 199Z','rim')+
  e(128,144,106,44,'walnut')+
  repeat(3,i=>e(128,147+i*7,102,42,null,'f6bf7f',2,.6))+
  e(128,143,109,47,null,brown,11)+e(128,143,109,47,null,'wood',8)+
  p('M27 157C37 100 222 100 229 157Q231 202 128 206Q27 202 27 157','pink')+
  e(128,154,83,24,'d87564',null,0,.45)+e(128,154,78,20,'pink',null)+
  pillow(177,125,.92,16)+hi('M39 144Q51 128 94 123',2.4)+
  line('M36 157Q52 177 89 174M197 174Q213 161 216 153M95 172L88 185M42 149L65 161','bf6856',1.3,.74)+
  repeat(7,i=>wicker(199-i*8,89+i*3,24+i*1.8,i%2*.5))+
  line('M18 145Q26 178 128 178Q230 178 238 145',brown,12)+
  line('M18 145Q26 178 128 178Q230 178 238 145','wood',9)+
  hi('M16 142Q25 175 128 175Q227 175 238 145',2)+
  e(128,195,22,16,'walnut')+e(128,194,20,14,'rim')+at(128,194,paw('fff4ce'),1);

function leg(x,y,h,angle) {
  return shadow(x-h*Math.sin(angle*Math.PI/180),y+h,21,7)+
    at(x,y,p('M-11 0H11L7 '+h+'q-6 4 -14 0Z','leg')+
      hi('M-7 4L-4 '+(h-4),1.1,.45)+shade('M-11 0H11L10 17H-10Z',.22),1,angle);
}
const latte = e(0,3,36,12,'leg',null,0,.42)+e(0,0,34,12,'milk')+e(0,-2,33,11,'cream')+
  e(0,-2,25,8,'b28060',null,0,.4)+e(22,-17,10,9,null,brown,6)+e(22,-17,10,9,null,'cream',4)+
  p('M-24 -29Q-22 5 0 4Q22 5 24 -29Z','cream')+e(0,-29,24,9,'milk')+
  e(0,-28,21,7,'walnut')+p('M0 -23C-28 -29 -9 -35 0 -29C9 -35 28 -29 0 -23','fff3ce',null)+
  hi('M-20 -19Q-18 -11 -13 -9',2.3);
const cake = e(0,5,40,13,'leg',null,0,.42)+e(0,1,37,12,'milk')+e(0,-1,37,12,'cream')+
  p('M-27 -21L27 -18V2Q20 8 -27 5Z','wood')+
  p('M-27 -15L27 -13V-5L-27 -7Z','milk')+
  repeat(4,i=>e(-18+i*12,-11+i*.45,4,3.4,'berry',null))+
  p('M-27 -21L7 -31Q27 -30 27 -18V-14Q20 -9 11 -16Q5 -12 -4 -17Q-11 -13 -27 -18Z','cream')+
  p('M-27 -21L7 -31Q24 -31 27 -18Z','fffce8','dda580',.9)+
  e(6,-29,14,6,'cream')+p('M-2 -30Q-2 -37 5 -43Q11 -49 16 -36Q18 -27 9 -26Q-1 -24 -2 -30','berry','983c23')+
  hi('M2 -35L5 -39',1.9)+dot(10,-34,1)+dot(6,-30,.8);
items.coffee_table = shadow(128,196,121,44,.77)+
  mirror(leg(84,108,77,6))+mirror(leg(72,141,87,6))+
  disk(128,113,94,38,14)+disk(128,103,111,46,13)+
  grain(117,72,92)+grain(111,126,101)+
  line('M36 82Q128 84 220 82M18 106H238M43 131H213','b6753d',.8,.4)+
  hi('M43 132H210',.9,.56)+at(168,97,latte,1.17)+at(90,113,cake,1.15);

function step(x,y,w,h,depth) {
  return at(x,y,p('M0 0h'+w+'v'+h+'H0Z','rim')+
    rect(6,6,w-12,h-13,3,'walnut','814929',.8)+
    rect(7,9,w-14,h-17,2,'rim','9a5a32',.55)+grain(w*.5,h*.6,w*.72)+
    rect(-3,-2,w+6,8,2,'rim')+
    p('M-3 -2L4 -'+depth+'H'+(w-4)+'L'+(w+3)+' -2Z','wood')+
    hi('M-2 -1H'+w,1.4)+grain(w*.42,-depth*.53,w*.66));
}
items.window = shadow(129,211,123,36)+shadow(128,217,112,15)+at(9,0,
  leg(44,102,116,1)+leg(133,102,116,-1)+leg(70,90,95,0)+leg(113,90,95,0)+
  step(32,173,121,15,19)+step(26,111,125,33,39)+
  p('M25 94L38 68Q43 59 89 59T144 68L156 94Q165 115 130 116H47Q15 115 25 94','mint','66795b')+
  e(91,82,48,16,'sage',null)+e(91,85,46,14,'mint',null)+
  stitch('M26 96Q26 110 46 111H133Q152 109 153 98')+hi('M30 91L42 69L57 65')+
  pillow(109,66,.81,8)+step(157,145,55,49,25)+step(142,185,64,32,26)+
  step(123,211,72,17,22)+at(156,200,'<g transform="scale(1 .47)">'+paw('b2794a')+'</g>',.93,-14));

function leaf(x,y,s,r,f='leaf') {
  return at(x,y,p('M0 2Q-31 -20 -21 -46Q-15 -62 0 -79C11 -62 27 -51 24 -31Q22 -12 0 2Z',f,'526437',1)+
    p('M0 1Q-6 -32 0 -77C10 -60 27 -51 24 -31Q22 -12 0 1Z','385733',null,0,.19)+
    line('M0 3Q-6 -27 0 -67M-3 -35Q-3 -43 -13 -50M-2 -28Q0 -36 14 -44M-2 -18Q-9 -28 -18 -30','f6f6a6',1.4,.6)+
    hi('M-19 -43Q-15 -55 -7 -61',1.3,.43),s,r);
}
items.plant = shadow(132,214,98,31)+shadow(128,218,65,16)+
  p('M65 150L80 213C83 232 172 232 176 213L191 150Z','pot')+
  line('M81 209Q128 227 175 209','94442e',2)+
  p('M68 164Q128 184 188 164L182 188Q128 205 74 188Z','cream')+
  at(128,185,paw('bd744f'),.84)+
  p('M62 141Q128 161 194 141L192 159Q129 181 64 159Z','pot')+
  e(128,141,66,18,'wood')+e(128,141,59,13,'dark')+
  hi('M70 154Q102 161 120 160',2.4)+hi('M80 176L87 208',2.1,.58)+
  line('M128 145Q128 89 141 44M130 145Q91 87 62 93M128 145Q163 88 194 98M127 145Q96 78 98 62','506539',4.8)+
  line('M126 145Q126 89 139 44M128 145Q89 87 60 93','d1c86e',1.2)+
  leaf(134,107,1.19,11,'leaf2')+leaf(111,106,1.13,-33)+leaf(140,116,1.19,42)+
  leaf(101,124,1.04,-67,'leaf2')+leaf(152,125,1.02,68,'leaf2')+
  leaf(129,137,1.07,-5)+leaf(128,136,.87,50)+leaf(109,134,.96,-101)+
  leaf(150,134,.93,106)+leaf(121,132,.67,-139,'leaf2')+leaf(125,131,.57,147);

async function generate() {
  fs.mkdirSync(output,{recursive:true});
  for (const [key,art] of Object.entries(items)) {
    const paints = Object.keys(defs).filter(k=>art.includes('url(#'+k+')')).map(k=>defs[k]).join('');
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 256 256" stroke-linecap="round" stroke-linejoin="round"><defs>'+paints+'</defs>'+art+'</svg>';
    if (exporting) fs.writeFileSync(path.join(output,key+'.svg'),svg);
    await sharp(Buffer.from(svg)).resize(512,512).png({compressionLevel:9}).toFile(path.join(output,key+'.png'));
  }
}
generate().catch(e=>{console.error(e);process.exitCode=1;});
