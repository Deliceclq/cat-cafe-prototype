// Illustrated HUD for the two room panoramas. Node 22 + sharp.
// node scripts/art/flat-hud.cjs [--export <folder for individual SVGs and PNGs>]
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const project = path.resolve(__dirname, '../../godot-game/assets/ui/flat_hud');
const ink = '#262421', paper = '#fffaf0', white = '#fffdf6', yolk = '#ffce45',
  red = '#f16e55', rose = '#ff9a89', tea = '#88c6ad', sea = '#549c91',
  sky = '#a2ccdf', sand = '#fac578', tabby = '#f6a341', grey = '#93a5b6', black='#1d1c20';
const attr=(fill,stroke,width)=>' fill="'+(fill || 'none')+'" stroke="'+(stroke || 'none')+'" stroke-width="'+width+'"/>';
const p=(d,f,c=ink,w=3.5)=>'<path d="'+d+'"'+attr(f,c,w);
const l=(d,c=ink,w=3.5)=>p(d,null,c,w);
const e=(x,y,a,b,f,c=ink,w=3.5)=>'<ellipse cx="'+x+'" cy="'+y+'" rx="'+a+'" ry="'+b+'"'+attr(f,c,w);
const dot=(x,y,r,...a)=>e(x,y,r,r,...a);
const r=(x,y,a,b,h,f,c=ink,w=3.5)=>'<rect x="'+x+'" y="'+y+'" width="'+a+'" height="'+b+'" rx="'+h+'"'+attr(f,c,w);
const at=(x,y,src,q=1,deg=0,sy=q)=>'<g transform="translate('+x+' '+y+') rotate('+deg+') scale('+q+' '+sy+')">'+src+'</g>';
const times=(n,fn)=>Array.from({length:n},(_,i)=>fn(i)).join('');
const paw=fill=>p('M-13 5Q-8-5 0-5Q7-6 14 5C20 16 11 19 4 16Q0 14-7 17C-15 19-20 13-13 5Z',fill,null)+
  at(-16,-4,e(0,0,4.8,6.6,fill,null),1,-23)+at(-6,-13,e(0,0,5,6.6,fill,null),1,-9)+
  at(6,-13,e(0,0,5,6.6,fill,null),1,13)+at(16,-4,e(0,0,4.8,6.6,fill,null),1,24);
const heart=(c,edge=ink)=>p('M0 15C-11 8-20 1-16-9Q-10-18 0-9Q9-18 16-10Q23 1 0 15Z',c,edge,3);
const sparkle=(x,y,q=1,c=yolk)=>at(x,y,p('M0 -15Q2 -3 11 0Q2 2 0 15Q-2 2-11 0Q-1 -2 0-15Z',c,ink,2.4),q);
const fish=(f)=>p('M-19-1Q-10-16 9-5L18-11V10L9 5Q-10 16-19-1Z',f,ink,2.5)+dot(-9,-1,2,ink,null);
const coin=dot(0,0,32,yolk,ink,4.3)+dot(0,0,24,null,'#ce842b',2.5)+at(0,1,paw('#8f561c'),.88,-14);
function cat(f,expression='round'){
  const mask='M-31-8Q-35-40-27-38Q-22-38-11-26Q0-29 12-26Q28-43 30-37Q33-34 31-10C52 37-50 39-31-8Z';
  let a=p(mask,f,null);
  const bib=f===black?'M-32 8Q-5 8 0-15Q8 8 33 8C25 31-24 32-32 8Z':'M-30 12Q-18 15-9 5Q0-7 9 5Q18 15 30 12C17 30-17 30-30 12Z';
  if(f===tabby||f===grey)a+=l('M-12-23l2 6M0-25v8M12-23l-2 6M-33 0l7 2M33 0l-6 2', f===tabby?'#cc672b':'#62778a',4);
  a+=p(bib,white,null)+p(mask,null,ink,3.7);
  if(expression==='round'){
    for(const i of [-1,1])a+=dot(12*i,-6,8.4,yolk,ink,2.4)+e(12*i,-6,4.2,5,black,null);
  } else if(expression==='happy')a+=l('M-19-3Q-14-11-9-4 M9-4Q14-11 19-3',ink,3.2);
  else a+=e(-13,-5,2.7,4,black,null)+e(13,-5,2.7,4,black,null);
  a+=p('M-3 2Q0 0 3 2L0 5Z',black,black,1.6)+l('M0 5Q0 9-5 9 M0 5Q1 9 5 9',black,2.3)+
    l('M-24 4L-41 2M-23 8L-38 13 M24 4L41 1M24 8L38 13',ink,2.3);
  if(expression!=='round')a+=e(-21,3,5,2.7,rose,null)+e(21,3,5,2.7,rose,null);
  return a;
}
const mitten=e(0,0,8,6.5,white,ink,2.7)+l('M-2 2V5M3 2V5',ink,1.5);
const mug=l('M18-9C46-18 39 11 20 9',ink,10)+l('M18-9C46-18 39 11 20 9',paper,4)+
  p('M-27-12Q-23 18-14 21H12Q23 18 25-12Z',white)+e(-1,-13,26,6,'#935d45',ink,3)+at(-1,5,paw('#925838'),.54,-6)+l('M-15-22C-22-29-11-29-14-37M1-23C-6-29 4-32 1-38',ink,3.3);
const house=p('M-31-5V29H32V-5L0-31Z',paper)+p('M-10 29V13C-10-2 10-2 10 13V29Z',sand)+
  p('M-41-5L-6-38Q-1-43 5-38L42-5L35 3L0-27L-33 4Z',red)+at(0,-10,paw(ink),.32)+
  l('M-18 29H19')+dot(5,18,2,ink,null);
const gear=times(8,i=>at(0,0,r(-4,-23,8,14,2,ink,null),1,i*45))+dot(0,0,18,ink,null)+dot(0,0,10,white,null);
const art={};
art.manager=dot(0,0,43,yolk,paper,5.5)+at(-2,6,cat(black),.89,-4)+at(31,30,dot(0,0,23,paper,null)+at(0,0,gear,.79),.95);
art.coin=at(0,0,coin,1.29);
art.to_house=at(0,3,house,1.02);
art.to_cafe=at(-4,7,mug,1.17,-7);
art.arrow=l('M-20-11H20M11-20L21-11L11-2M19 10H-21M-11 0L-21 10L-11 20',ink,5.6);
art.fold=l('M9-21 L-13 0L9 21',ink,9.5);
art.event=at(0,5,p('M-35 22V-14L-3-37Q0-40 5-36L35-14V22Z',rose)+
  r(-27,-30,54,41,5,white)+l('M-15-20H13M-15-12H5','#b59f82',2.7)+
  p('M-35-15L-2 5L35-15V24Q35 29 30 29H-29Q-35 29-35 23Z',sand)+
  l('M-32 25L-9 4M32 25L9 4',ink,3)+at(0,5,heart(red),.87),1,-8);
art.bag=at(0,0,l('M-12-26C-14-47 14-47 11-26',ink,9)+l('M-12-26C-14-47 14-47 11-26',sand,3)+
  r(-38,0,76,31,9,sand)+p('M-31 25L-30-9Q-30-32-10-31H10Q31-31 31-8L32 25Q33 37 20 37H-19Q-33 37-31 25Z',tea)+
  l('M-25-8Q0-15 26-8M19-9L17-2',ink,3)+r(-20,2,40,26,7,paper,ink,3)+at(0,16,paw(ink),.49),1,6);
art.album=at(0,3,r(-30,-34,61,72,7,'#79ae9d')+r(-30,-30,61,64,5,white)+
  p('M-30 29V-28Q-29-35-22-35H26Q29-35 29-31V23H-22Q-30 23-30 29Z',sky)+
  l('M-20-32V21',ink,2.9)+at(4,-1,cat(paper,'dot'),.57)+p('M12 24H22V40L17 36L12 40Z',red,ink,2.4),.98,-11);
art.decor=at(-3,6,
  r(-29,-27,59,48,14,sand)+r(-23,17,8,13,2,'#b58966')+r(14,17,8,13,2,'#b58966')+
  p('M-36-2C-36-14-22-15-21-3V3H20V-2C20-14 35-14 35-3V12Q35 20 26 20H-26Q-36 20-36 13Z',tea)+
  at(-3,-11,r(-14,-12,28,25,5,paper,ink,2.8)+at(0,0,paw(red),.44),1,-6)+sparkle(27,-31,.93)+sparkle(9,-38,.52),1.06);
// Two sets of room tools.
art.shift=at(-17,-4,cat(grey,'dot'),.64,-10)+at(16,-2,cat(tabby,'happy'),.66,9)+
  at(0,21,cat(black),.76)+at(-13,36,mitten,.85)+at(12,36,mitten,.85);
art.menu=at(-2,1,r(-30,-37,60,75,6,red)+r(-29,-37,51,71,5,paper)+
  l('M-24-33V32',ink,2.3)+at(-2,-3,mug,.53)+l('M-14 16H10M-14 23H3',ink,2.7)+p('M5-37H16V-22L10-25L5-22Z',yolk,ink,2.4),1,9);
art.promo=at(-3,1,p('M-21 2L-4 4L0 28Q0 35-6 35H-15Q-20 35-20 29Z',tea)+
  r(-36,-16,29,30,8,red)+p('M-18-16Q4-16 22-31L22 24Q6 12-18 12Z',white)+
  e(23,-3,9,29,red)+e(25,-4,4,11,ink,null)+l('M36-19L43-26M39-7L47-8M37 6L45 10',ink,3.8)+
  at(-4,-2,heart(red,null),.41),.95,-20);
art.report=at(0,0,r(-29,-35,58,71,5,white)+r(-20,4,9,17,1,sky,ink,2.5)+r(-5,-4,9,25,1,tea,ink,2.5)+
  r(10,-10,9,31,1,red,ink,2.5)+l('M-21-5L-10-16L-1-13L16-26M7-26H16V-18',ink,3.5)+
  at(22,22,coin,.59),1,5);
art.cafe=at(0,0,
  r(-37,-16,74,51,8,tea)+r(-29,-6,58,29,6,white,ink,3)+e(-2,25,9,4,'#ffdf96',ink,2.8)+
  p('M-27-33H22L31-15V-7H-32L-32-16Z',yolk)+r(-17,-26,24,10,1,white,ink,2.7)+
  times(3,i=>dot(14+i*6,-20,1.5,ink,null))+at(0,6,paw(sea),.49)+l('M-24 29H-18 M16 29H25',ink,2.4)+sparkle(28,-31,.88),1);
art.clinic=at(0,3,l('M-14-18V-33Q-14-39-6-39H7Q14-39 14-33V-18',ink,10)+
  l('M-14-18V-33Q-14-39-6-39H7Q14-39 14-33V-18',red,4)+r(-36,-24,72,55,11,white)+
  r(-34,-14,68,8,2,rose,null)+dot(0,3,20,red,ink,2.6)+l('M0-8V14M-11 3H11',white,7.5),.98,-7);
art.dispatch=at(1,0,p('M-40-12L40-32L21 32L-5 17L-20 31L-22 6Z',sky)+
  p('M-40-12L40-32L-21 5Z',white)+p('M-20 31L-12 13L40-32L21 32L-5 17Z',paper)+
  l('M-12 13L-4 17',ink,3)+at(15,9,paw(red),.52,-18)+l('M-42 4L-34 7M-39 19L-31 16',ink,3.5),.98,-7);
art.market=at(0,-11,cat(tabby,'dot'),.83)+p('M-38-4 H37L29 28Q27 34 20 34H-21Q-28 34-30 26Z',sand)+
  r(-41,-6,81,11,5,yolk)+at(-14,-4,mitten)+at(13,-4,mitten)+at(0,20,heart(red),.68)+l('M-23 13L-20 25 M23 13L20 25',ink,2.6);
art.clean=at(-4,0,l('M-1-40V8',ink,11)+l('M-1-40V8',sand,4.5)+
  p('M-10-1Q-16 23-28 30Q-6 42 25 30Q13 21 9-2Z',yolk)+r(-13,-6,26,12,4,red)+
  l('M-8 20L-13 35 M0 22V36 M8 19L13 34',ink,2.7),.95,32)+sparkle(29,7,1.08,white)+sparkle(-28,-14,.68,yolk);
art.house=at(-5,0,house,.98)+at(21,20,dot(0,0,21,white)+at(0,0,gear,.73));
art.income=at(-4,4,r(-32,-24,48,37,5,'#c68753',ink,4)+at(7,-18,coin,.64)+
  r(-35,-9,70,37,9,sand)+l('M-28-3H29',ink,2.6)+r(7,1,30,18,6,'#db7957',ink,2.9)+dot(16,10,3,white,null)+
  at(-12,10,paw(ink),.62,-14)+sparkle(35,-21,.83,white),1.04,-5);
art.care=at(0,1,at(-2,-6,heart(red),1.75,7)+at(0,-5,paw(white),.79,4)+
  p('M-42 0Q-35-5-29 4L-15 15Q-10 9-1 20L5 28L-9 36Q-21 39-33 24Z',white,ink,3.2)+
  p('M42 0Q35-5 29 4L15 15Q10 9 1 20L-5 28L9 36Q21 39 33 24Z',white,ink,3.2)+
  l('M-16 15L-9 23 M16 15L9 23',ink,2.7),.96);
// Bottom navigation. These are full silhouettes on the paper strip.
art.cats=at(-6,0,cat(black),1.04,-5)+at(24,14,cat(tabby,'happy'),.63,9)+
  at(-19,25,mitten)+at(-1,25,mitten)+at(23,31,mitten,.74);
art.breed=at(-18,11,cat(white,'happy'),.7,12)+at(16,12,cat(grey,'happy'),.71,-9)+
  at(0,-26,heart(red),1.05,-8)+l('M-26-21L-32-26 M23-22L31-30',ink,3.1);
art.task=at(-3,0,r(-29,-31,58,68,6,sand)+r(-22,-24,43,54,4,white,ink,2.8)+
  p('M-14-34H-8C-8-46 8-46 8-34H14V-22H-14Z',tea,ink,3)+
  l('M-15-7L-11-3L-6-11 M-15 9L-11 13L-6 5',sea,3.5)+l('M0-7H12 M0 9H12',ink,2.8),.97,-6)+
  at(25,9,p('M-5-25H5V18L0 28L-5 18Z',yolk,ink,2.7)+r(-5,-28,10,9,2,red,ink,2.7)+l('M-4 18H5',ink,2.5),1,31);
art.shop=at(0,0,r(-31,-8,62,41,4,white)+r(-21,5,16,28,3,tea,ink,3)+r(4,3,18,17,3,sky,ink,3)+
  p('M-38-9L-27-31H26L38-9Z',paper)+
  times(5,i=>{const x=-38+15.2*i,a=-27+10.6*i;
    return p('M'+x+' -9L'+a+' -31h10.6L'+(x+15.2)+' -9v3c0 10-15.2 10-15.2 0Z',i%2?white:red,ink,2.5)})+
  l('M-37 34H37',ink,4)+at(13,12,paw(ink),.31),1.02);

// A small paper edge separates the drawings from busy room backgrounds.
art.love=at(0,0,heart(red),2.5,-9);
const windowArt=require('./window-art.cjs');
Object.assign(art,windowArt.art);
// Small scenes across the headers use the same line work as the shortcut illustrations.
const sun=dot(0,0,35,'#ffe388',null);
const cloud=p('M-54 5Q-54-6-34-6C-25-35 15-35 20-10Q39-15 54 5Z',white,null);
const stem=(x,y,deg,c)=>at(x,y,l('M0 0L0 -48',c,4)+p('M0 -46Q-38 -63 -5 -87Q12 -60 0 -46 M0 -21Q-33 -20 -37 -53Q-2 -49 0 -21 M0 -34Q3 -66 30 -61Q33 -38 0 -34',c,null),1,deg);
function sceneHeader(bg,accent,right,theme){
 const edge='M0 126Q78 139 164 126 T333 128 T493 124 T660 124 V160H0Z';
 const shelf=theme==='store'?times(10,i=>at(82.5+55*i,0,p('M-28 0H28V22Q23 44 0 41Q-25 41-28 22Z',i%2?creamTint:accent,null))):'';
 const plant=stem(598,141,-16,accent)+stem(634,146,10,'#75a991');
 let doodle=at(166,49,sun,.76)+at(127,75,cloud,1.12)+at(507,56,cloud,.68);
 if(theme==='care')doodle=at(161,54,heart(white,null),.8,-13)+at(196,77,heart(accent,null),.45,17)+at(504,50,heart(white,null),.69,9);
 if(theme==='store')doodle=at(165,84,paw(white),.69,-19)+at(499,67,paw(white),.58,23);
 if(theme==='cafe')doodle=at(160,70,paw(white),.77,-24)+at(491,65,sparkle(0,0,1,white),.7);
 return r(0,0,660,160,42,bg,null)+r(0,64,660,96,0,bg,null)+doodle+shelf+plant+
   at(553,110,cat(right,theme==='cafe'?'round':'happy'),1.03,6)+
   p(edge,paper,null)+at(532,127,mitten,1.13,-11)+at(574,126,mitten,1.13,14);
}
const creamTint='#fff5d9';
const headers=[
 sceneHeader('#bae0ed','#97c5ad',grey,'sky'),
 sceneHeader('#ffdf9f','#dba468',black,'cafe'),
 sceneHeader('#fbcfbe','#f6a393',white,'care'),
 sceneHeader('#c9e8d8','#f58b6b',tabby,'store')
];
const logo=p('M22 98Q26 57 97 63Q112 22 190 43Q233 1 304 42Q392 30 400 73Q471 68 475 120C492 182 406 192 342 184Q249 205 192 187C118 202 76 180 66 166Q7 167 22 98Z',paper,null)+
  at(106,65,cat(black),1.2,-14)+at(389,69,cat(tabby,'happy'),1.04,11)+
  p('M80 87Q146 61 213 79Q311 67 425 100V158H78Z',paper,null)+at(91,85,mitten,1.35,-7)+at(131,80,mitten,1.35,3)+
  at(366,85,mitten,1.24,-6)+at(401,92,mitten,1.24,8)+
  l('M105 159Q236 147 392 163',yolk,12)+sparkle(51,110,.72)+sparkle(446,125,.82);
art.cake=at(0,5,p('M-38 20 L-34-12L21-25 L36-4 L36 19Q2 34-38 20Z',sand)+
 l('M-33 2Q6 9 33 0',white,8)+p('M-34 -12 L20-26 L37-6Q32 5 18 0Q7 10 0 2Q-14 11-19 0Q-35 7-34-12Z',white)+
 dot(0,-22,13,red)+l('M0-35Q1-46 18-43',sea,5));
art.camera=at(0,3,r(-20,-32,41,16,6,ink)+r(-39,-22,79,53,9,sky)+r(-30,-28,11,6,1,red)+
 dot(0,3,20,paper)+dot(0,3,13,ink)+dot(-4,-2,5,white,null)+dot(29,-12,4,yolk,ink,2)+sparkle(28,-33,.7),1,-9);
const edgeKeys = new Set(['event','bag','album','decor','shift','menu','promo','report','cafe','clinic','dispatch','market','clean','house']);
function svg(code,w=256,h=256,viewBox='-56 -56 112 112'){
  return '<svg xmlns="http://www.w3.org/2000/svg" width="'+w+'" height="'+h+'" viewBox="'+viewBox+'" stroke-linejoin="round" stroke-linecap="round">'+code+'</svg>';
}
async function patch(code,edge) {
  const glyph=await sharp(Buffer.from(svg(code)),{density:216}).resize(256).png().toBuffer();
  if(!edge)return glyph;
  const alpha=await sharp(glyph).extractChannel('alpha').raw().toBuffer();
  // Extend the opaque contour without filling the transparent corners.
  const expanded=Buffer.alloc(256*256);
  for(let index=0;index<alpha.length;index++){
    if(alpha[index]<96)continue;
    if(alpha[index-1]>190 && alpha[index+1]>190 && alpha[index-256]>190 && alpha[index+256]>190){
      expanded[index]=255;
      continue;
    }
    for(let y=-10;y<=10;y++){
      const half=Math.round(Math.sqrt(100-y*y)), center=index+y*256;
      expanded.fill(255,center-half,center+half+1);
    }
  }
  const mask=await sharp(expanded,{raw:{width:256,height:256,channels:1}})
    .blur(1.05).greyscale().raw().toBuffer();
  const backing = await sharp({create:{width:256,height:256,channels:3,background:paper}})
    .joinChannel(mask,{raw:{width:256,height:256,channels:1}}).png().toBuffer();
  return sharp(backing).composite([{input:glyph}]).png().toBuffer();
}
async function main(){
  const separate=process.argv[2]==='--export';
  if(separate && !process.argv[3])throw Error('Expected an export path');
  const target=separate?path.resolve(process.argv[3]):project;
  fs.mkdirSync(target,{recursive:true});
  const pieces=[],names=[];
  for(const [key,code] of Object.entries(art)){
    const input=await patch(code,edgeKeys.has(key));
    pieces.push({input,left:names.length%5*256,top:Math.floor(names.length/5)*256});
    names.push(key);
    if(separate){
      fs.writeFileSync(path.join(target,key+'.svg'),svg(code));
      fs.writeFileSync(path.join(target,key+'.png'),input);
    }
  }
  for(const [key,scene] of [['headers',svg(headers.map((h,i)=>at(0,i*160,h)).join(''),1320,1280,'0 0 660 640')],['logo',svg(logo,1000,420,'0 0 500 210')]]){
    if(separate)fs.writeFileSync(path.join(target,key+'.svg'),scene);
    await sharp(Buffer.from(scene)).png({palette:true,colours:256,effort:7}).toFile(path.join(target,key+'.png'));
  }
  const scene=svg(windowArt.window,1440,1240,'0 0 720 620');
  if(separate)fs.writeFileSync(path.join(target,'window.svg'),scene);
  await sharp(Buffer.from(scene)).png({palette:true,colours:256,effort:7}).toFile(path.join(target,'window.png'));
  const nav=p('M-3 18 C97 -3 200 22 294 12 S479 26 586 12 Q674 5 723 15V165H-3Z',paper,null)+
    at(178,78,paw('#e7dbc5'),.43,-20)+at(359,78,paw('#e7dbc5'),.43,16)+at(542,78,paw('#e7dbc5'),.43,-22);
  const band=svg(nav,1440,320,'0 0 720 160');
  if(separate)fs.writeFileSync(path.join(target,'nav.svg'),band);
  await sharp(Buffer.from(band)).png().toFile(path.join(target,'nav.png'));
  await sharp({create:{width:1280,height:Math.ceil(names.length/5)*256,channels:4,background:'#00000000'}})
    .composite(pieces).png({palette:true,colours:256,dither:0,effort:7}).toFile(path.join(target,'icons.png'));
  if(!separate){
    const ids=names.map((key,i)=>'\t"'+key+'": '+i+',').join('\n');
    fs.writeFileSync(path.join(target,'regions.gd'),`# Generated by scripts/art/flat-hud.cjs
extends RefCounted

const INDEX := {
${ids}
}

static func region(key: String) -> Rect2:
	var index: int = INDEX[key]
	return Rect2(Vector2(index % 5, floori(index / 5.0)) * 256, Vector2(256, 256))
`);
  }
}
main().catch(err=>{console.error(err);process.exitCode=1;});
