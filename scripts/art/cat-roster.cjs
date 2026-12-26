// Original artwork for the cat roster. No input images or fonts.
// Run with Node.js and sharp. Pass --export <folder> for separate SVGs and PNGs.
const sharp = require('sharp');
const fs = require('node:fs');
const path = require('node:path');
const dir = path.resolve(__dirname, '../../godot-game/assets/ui/cat_roster');
const pieces = [], defs = [];
const paint = v => v === '-' ? 'none' : v.startsWith('@') ? 'url(#'+v.slice(1)+')' : '#'+v;
const ink = '74391d';
function gradient(id, colors, radial = false) {
  const tag = radial ? 'radialGradient' : 'linearGradient';
  const attrs = radial ? 'cx=".45" cy=".34" r=".68"' : 'x2="0" y2="1"';
  defs.push(`<${tag} id="${id}" ${attrs}>`+colors.split(' ').map((c,i,a)=>
    `<stop offset="${i/(a.length-1)}" stop-color="#${c}"/>`).join('')+`</${tag}>`);
}
function shape(tag, attr, fill, stroke, w=1, opacity=1) {
  return `<${tag} ${attr} fill="${paint(fill)}" ${stroke ? 'stroke="'+paint(stroke)+'" stroke-width="'+w+'"' : ''} opacity="${opacity}"/>`;
}
const d = (s,...a)=>shape('path',`d="${s}"`,...a);
const e = (x,y,rx,ry,...a)=>shape('ellipse',`cx="${x}" cy="${y}" rx="${rx}" ry="${ry}"`,...a);
const c = (x,y,r,...a)=>e(x,y,r,r,...a);
const r = (x,y,w,h,rad,...a)=>shape('rect',`x="${x}" y="${y}" width="${w}" height="${h}" rx="${rad}"`,...a);
const g = (t,a,opacity=1)=>`<g transform="${t}" opacity="${opacity}">${a}</g>`;
const at = (x,y,a,scale=1,angle=0)=>g(`translate(${x} ${y}) rotate(${angle}) scale(${scale})`,a);
const mirror = (x,a)=>a+g(`translate(${x*2} 0) scale(-1 1)`,a);
const add = (key,w,h,svg)=>pieces.push({key,w,h,svg});
const shadow = (a,dy=3,opacity=.25)=>g('translate(0 '+dy+')',a,opacity);
const star4 = (x,y,s)=>at(x,y,d('M0 -10 Q1 -1 8 0 Q1 1 0 10 Q-1 1 -8 0 Q-1 -1 0 -10','fffdf2','f4af35',1.2),s);
function paw(color, outline) {
  return d('M-10 5 Q-5 -4 0 -4 Q5 -4 10 5 C15 12 8 15 3 13 Q0 12 -3 13 C-8 15 -15 12 -10 5',color,outline,1.2)+
    mirror(0,g('rotate(-22 -12 -4)',e(-12,-4,3.6,4.9,color,outline,1.2))+g('rotate(-10 -4.5 -11)',e(-4.5,-11,3.85,5,color,outline,1.2)));
}
gradient('maple','ffebb4 ffd083 ffb05b e78538');
gradient('lightwood','fff0c5 ffd599 ffc77a ffb963');
gradient('darkwood','ca7538 914122 74331c');
gradient('ivory','fffff8 fff9eb fff0d7');
gradient('sprout','d6ef64 99c63d 668c21');
gradient('gold','fffda8 ffe55a ffab19');
gradient('tomato','ff9554 ff693c ed4423 d73821');
gradient('chest','ffffff fff6e4 e6c3a1');
const littleHeart='M0 10 C-23 -4 -8 -16 0 -7 C8 -16 23 -4 0 10Z';
function daisy(x,y,size){
  let a='';
  for(let i=0;i<5;i++) a+=g('rotate('+i*72+')',e(0,-7,4.6,6,'fffbed','b97c37',1.25));
  return at(x,y,a+c(0,0,4.5,'@gold','bd742f',1.4),size);
}
function leaf(x,y,scale,angle){
  return at(x,y,d('M0 0 C-20 -11 -17 -33 0 -47 C21 -35 18 -12 0 0Z','@sprout','55621f',2.1)+
    d('M-1 -2 Q1 -15 0 -35 M0 -12 L7 -22','-','698128',1.8)+
    d('M-9 -26 Q-9 -32 -3 -39','-','f2ff90',2.8,.75),scale,angle);
}
const sprig = leaf(81,106,.97,-86)+leaf(89,105,1.16,-54)+leaf(99,105,1.25,-19)+leaf(100,106,.9,20)+
  leaf(86,105,.87,-129)+leaf(103,102,1.02,-167)+leaf(112,106,.82,156)+daisy(86,101,.88);
const sign = 'M100 49 Q135 24 260 24 Q385 24 420 49 C455 72 437 120 400 120 Q260 115 120 120 C83 120 65 72 100 49Z';
const rope=d('M127 49 L127 13','-','723417',17)+d('M127 48 L127 13','-','eb963f',12)+
  [13,24,35,46].map(y=>at(127,y,d('M-5 4 Q-3 -2 5 -5','-','b36127',5)+d('M-5 2 Q-3 -4 5 -6','-','ffcf79',4)+c(-3,-1,1.7,'fff3bc'))).join('');
let wood = '';
for(let i=0;i<12;i++){
  const y=42+i*6,x=104+Math.sin(i*7)*9;
  wood+=d(`M${x} ${y} q41 -4 68 0 t65 0 t85 0 t86 0`,'-',i%3?'b26023':'fff4b8',i%3?1:2,.20);
}
add('header',520,150,
  shadow(mirror(260,sprig),4,.35)+mirror(260,sprig)+
  shadow(d(sign,'6b2816','632511',7),7,.33)+g('translate(0 4)',d(sign,'@darkwood','652e17',5))+
  d(sign,'@lightwood','733117',3)+g('translate(260 73) scale(.978 .918) translate(-260 -73)',d(sign,'-','fff2bc',3))+
  wood+mirror(260,c(127,48,11,'ab5828','ffe49c',2)+c(127,47,8.5,'632b17')+rope+
  at(122,82,paw('98441c','ffefbf'),1.12,-18)+d('M151 97 Q167 94 192 97','-','b45c23',2,.8)+c(196,97,1.8,'ba6028')+
  d('M105 57 Q97 60 94 65','-','fff5d8',3.4)+star4(63,63,.74)+star4(28,100,.57)) );
add('close',84,84,
  c(42,45,38,'813819','682911',2)+c(42,41,38,'@tomato','8d3418',2.8)+
  c(42,41,34.7,'-','ffb562',2)+d('M13 33 Q24 3 55 11','-','ffdfa1',3,.8)+
  d('M29 31 L55 57 M55 31 L29 57','-','ad3119',13)+d('M29 28 L55 54 M55 28 L29 54','-','fff3cb',10)+
  d('M29 26 L39 36 M46 34 L54 26','-','ffffff',2.3,.9));
function board(w,h) {
  let art = r(5,10,w-10,h-12,50,'@darkwood','64321b',4)+r(4,3,w-8,h-14,50,'@maple','843c1a',3)+
    r(8,7,w-16,h-22,46,'-','ffe6a0',3)+r(13,13,w-26,h-33,42,'-','d97832',1.5);
  for(let i=0;i<23;i++) {
    const y=27+i*8;
    art+=mirror(w/2,d(`M${10+i%3*4} ${y} q3 7 0 18`,'-','bb5622',1,.3));
  }
  art+=r(21,20,w-42,h-46,34,'@ivory','ae5d2d',3)+r(25,25,w-50,h-55,31,'-','ffe3bc',3)+
    mirror(w/2,d('M10 52 Q11 14 49 8','-','ffebba',4.5,.8)+d('M9 63 L9 69','-','fff0c7',3.2));
  return art;
}
add('frame',256,256,board(256,256));
gradient('card','fffffb fffbf1 fff4df');
add('card',616,194,r(2,5,612,188,24,'ddaa79')+r(2,2,612,188,24,'@card','d9a374',2.3)+
  r(5,5,606,182,21,'-','fffffb',3)+d('M158 49 H466','-','edcfac',1.6)+
  mirror(308,d('M18 9 Q24 6 36 6','-','ffffff',3)));
add('capacity',600,68,mirror(300,d('M7 34 Q40 32 78 34 Q40 36 7 34Z','d19a5c')+at(103,34,paw('e0a665'),.98,-14))+
  r(134,8,332,58,29,'bb7538')+r(134,4,332,58,29,'@lightwood','a45120',2.5)+
  r(138,8,324,50,25,'-','ffefc3',2.5)+at(182,34,d('M-17 2 Q-20 -24 -10 -14 L-5 -11 Q0 -13 6 -11 L12 -15 Q20 -21 17 2 C23 21 -23 21 -17 2Z','71351b')+c(-7,3,2,'ffe9ad')+c(7,3,2,'ffe9ad')+d('M-3 8 Q0 11 3 8','-','ffe9ad',1.4)));
function pill(w,h,name,top,bot,edge,base,glare){
  gradient(name,top+' '+bot);
  return r(2,5,w-4,h-7,(h-7)/2,base,edge,2.5)+r(2,2,w-4,h-9,(h-9)/2,'@'+name,edge,2.4)+
    r(5,5,w-10,h-15,(h-15)/2,'-',glare,2,.85)+
    d(`M${h*.25} ${h*.22} Q${h*.33} 8 ${h*.55} 8 H${w-h*.58}`,'-','fffcee',2,.48);
}
add('detail',132,62,pill(132,62,'cream','fff4d0','ffc271','a85528','cb7031','fff8dd')+
  at(28,29,paw('964415'),.78,-12)+d('M107 22 L114 29 L107 36','-','873915',4));
add('tier',94,36,pill(94,36,'tier','fff8da','ffd083','a45223','bf6d2a','ffedc3'));
add('small',224,78,pill(224,78,'small','fff5d3','ffc66f','a45223','ce762d','fffae1'));
add('feed',310,84,pill(310,84,'grass','a6cf39','508817','415518','416315','dcf677'));
add('stock',274,75,pill(274,75,'stock','fff4ce','ffdc9b','ad5a28','ca7935','fffdf1')+at(38,35,paw('994418'),1.23,-8));
// The medallion is separate so the cats can also be used on a transparent background.
gradient('haze','fff7d7 ffc978',true);
add('portrait',148,150,
  c(74,78,67,'b46a31')+c(74,76,67,'@maple','a85421',2.2)+
  c(74,76,64,'-','ffecaf',2.2)+c(74,76,60.5,'@haze','cc7d36',1.7)+
  c(74,76,57.7,'-','fff2cd',1.1,.8)+e(74,131,37,7,'a85925',null,0,.25)+
  star4(17,66,.91)+star4(127,83,.8)+star4(120,68,.47)+c(28,75,2,'fff4d8')+
  d('M9 19 L16 24 M20 9 L24 16 M34 6 L35 11','-','fffcdb',7)+
  d('M9 19 L16 24 M20 9 L24 16 M34 6 L35 11','-','ffbb25',4.2));

// One drawing per coat for the roster, album and animated scenes.
const poses = require('./cat-poses.cjs');
for (const id of poses.coats) add(id,148,150,poses.portrait(id));

gradient('red','ff9397 f54451 c92138');
gradient('rose','ffa5bd ff607f f34f72');
gradient('sea','9feef6 59aeed 4284bf');
gradient('food','ffe182 fca027 c56812');
function bowl(food){
  let a = e(20,27,18,8,'78451c',null,0,.22);
  for (const [x,y] of [[11,13],[18,10],[26,12],[14,16],[24,15],[31,15]])
    a+=c(x,y,5.2,'@food','804213',1.3)+e(x-1,y-2,1.8,1,'fff2ae');
  return a+d('M6 16 Q19 19 34 16 L38 29 C38 36 2 36 2 29Z',food?'@ivory':'@sea','663d29',1.9)+
    d('M7 19 Q19 22 33 19','-','fff3b7',1.4)+
    (food?at(20,26,paw('914419'),.335):d('M12 25 Q16 21 23 25 L27 23 L27 29 L23 27 Q15 31 12 25','ffdc63','8f572b',1));
}
add('kibble',40,40,bowl(false));
add('bowl',40,40,bowl(true));
add('heart',40,40,at(20,21,d(littleHeart,'@red','903225',1.2)+d('M-8 -4 Q-7 -8 -4 -7','-','ffdfd8',1.5)+d('M-7 0 H-3 L-1 -3 L1 3 L3 0 H7','-','fff8dd',1.15),1.5));
add('bond',40,40,at(20,21,paw('@rose','a03234'),1.08)+at(20,28,d(littleHeart,'fff9da'),.38));
add('mood',40,40,d('M5 17 Q5 -1 15 10 Q20 9 25 10 Q35 1 35 17 C46 41 -6 41 5 17','@gold','834317',1.9)+
  mirror(20,d('M10 20 Q13 16 16 20','-','603013',2.2)+e(10,24,3,1.9,'f28046'))+d('M16 24 Q20 31 24 24Z','ad4731',ink,1.5));
add('star',32,32,d('M16 2 Q17 1 21 11 L30 12 Q32 12 24 20 L26 29 Q26 31 16 25 L7 30 Q5 30 8 20 L1 13 Q1 11 11 11Z','@gold','905012',1.6)+d('M6 14 L13 13 L16 7','-','ffffcb',2));
add('coffee',36,36,d('M4 14 H26 Q25 31 15 31 Q5 31 4 14','fffbe9')+d('M26 16 Q38 14 28 24 H23 M12 10 C7 6 14 5 11 2 M19 10 C14 6 21 5 18 2 M4 32 H27','-','fffbe9',2.4));
add('rest',36,36,d('M4 8 V30 M32 19 V30 M4 24 H31 M7 20 H30','-','fffcf0',3.6)+r(7,11,8,7,3,'fffbee')+r(16,13,15,8,3,'fffbee'));
add('love',36,36,at(18,20,d(littleHeart,'fff9ec'),1.28));
add('health',36,36,d('M6 18 H30 M18 6 V30','-','fff8f2',8));
add('travel',36,36,d('M3 15 L33 3 L21 33 L16 21 L25 11 L13 19Z','fff9eb'));
for(const [name,top,bot,edge] of [
 ['green','96c735','457912','3a5b0c'],['blue','72b5f5','367acb','24528f'],
 ['purple','c98bec','8650bf','643786'],['red','ff806d','d63832','a22a1c'],
 ['teal','5fcfb8','198a7a','126253'],['amber','ffac49','cc6a1b','914013'],
 ['plain','c39a72','946545','724126']
]){
  gradient(name,top+' '+bot);
  add(name,136,50,r(1.5,3,133,46,22,edge)+r(1,1,134,45,22,'@'+name,edge,2)+
    r(4,4,128,39,19,'-','fffbe3',1.3,.65)+d('M19 6 H117','-','ffffff',1.1,.3));
}
// The large portrait is shown at 418 x 423 in the logical viewport.
// Use the original vectors at 4.4x. Three columns fit in a 2048 texture.
const scale=4.4, width=2010, gap=8;
async function render() {
  const exporting = process.argv[2] === '--export';
  if (exporting && !process.argv[3]) throw Error('Expected a folder after --export');
  const target = exporting ? path.resolve(process.argv[3]) : dir;
  fs.mkdirSync(target,{recursive:true});
  let x=gap,y=gap,band=0;
  const tiles=[], coords={};
  for(const p of pieces.sort((a,b)=>b.h-a.h || b.w-a.w)) {
    // The old UI parts remain available for separate export only.
    const cat=poses.coats.includes(p.key);
    if(!exporting&&!cat)continue;
    const w=Math.round(p.w*(cat?scale:2)),h=Math.round(p.h*(cat?scale:2));
    if(x+w+gap>width){y+=band+gap;x=gap;band=0;}
    const gradients=defs.filter(def=>p.svg.includes('url(#'+def.match(/id="([^"]+)"/)[1]+')'));
    const source=`<svg xmlns="http://www.w3.org/2000/svg" width="${w*2}" height="${h*2}" viewBox="0 0 ${p.w} ${p.h}" stroke-linecap="round" stroke-linejoin="round"><defs>${gradients.join('')}</defs>${p.svg}</svg>`;
    if(exporting){
      fs.writeFileSync(path.join(target,p.key+'.svg'),source);
      await sharp(Buffer.from(source)).png().toFile(path.join(target,p.key+'.png'));
      continue;
    }
    const png=await sharp(Buffer.from(source)).resize(w,h).png().toBuffer();
    tiles.push({input:png,left:x,top:y}); coords[p.key]=[x,y,w,h];
    x+=w+gap; band=Math.max(h,band);
  }
  if(exporting) return;
  await sharp({create:{width,height:y+band+gap,channels:4,background:'#00000000'}}).composite(tiles).png({compressionLevel:9}).toFile(path.join(dir,'roster.png'));
  const lines=Object.entries(coords).map(([k,rect])=>'\t"'+k+'": Rect2('+rect.join(', ')+'),').join('\n');
  fs.writeFileSync(path.join(dir,'regions.gd'),'# Generated by scripts/art/cat-roster.cjs\nextends RefCounted\n\nconst REGIONS := {\n'+lines+'\n}\n');
}
render().catch(error=>{console.error(error);process.exitCode=1});
