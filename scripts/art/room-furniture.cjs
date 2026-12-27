// Six original room sprites. Node 22 + sharp.
// node scripts/art/room-furniture.cjs [--export DIR] also exports editable SVGs.
// Coordinates are in a 256-unit square. All feet rest at y=230 so existing
// 512px textures, layout grid, touch masks and low-resolution previews align.
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const exporting = process.argv[2] === '--export';
const output = exporting ? path.resolve(process.argv[3]) :
  path.resolve(__dirname, '../../godot-game/assets/ui/room_furniture');
const items = {};

const ink = '563938', milk = 'fff6df', cream = 'f4dfbb', sand = 'f8c477', honey = 'e89b55',
  caramel = 'be6e45', toast = 'a5593b', mint = '94d5bd', teal = '5aad99', spruce = '428a7c',
  sea = '327269', peach = 'ff9b7c', coral = 'e76b54', rose = 'be5347',
  sun = 'ffcc47', light = 'fffbed', dark = '483237';

function shape(tag, attrs, fill, stroke, width) {
  return '<'+tag+' '+attrs+' fill="'+(fill ? '#'+fill : 'none')+
    '" stroke="'+(stroke ? '#'+stroke : 'none')+'" stroke-width="'+width+'"/>';
}
const p = (d, f, c, w = 2.7) => shape('path', 'd="'+d+'"', f, c, w);
const l = (d, c = ink, w = 2.7) => p(d, null, c, w);
const e = (x, y, a, b, f, c, w = 2.7) =>
  shape('ellipse', 'cx="'+x+'" cy="'+y+'" rx="'+a+'" ry="'+b+'"', f, c, w);
const dot = (x, y, a, f, c, w) => e(x, y, a, a, f, c, w);
const r = (x, y, w, h, radius, f, c, sw = 2.7) =>
  shape('rect', 'x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+radius+'"', f, c, sw);
const at = (x, y, child, q = 1, angle = 0, sy = q) =>
  '<g transform="translate('+x+' '+y+') rotate('+angle+') scale('+q+' '+sy+')">'+child+'</g>';
const both = (child, center = 128) => child + at(2 * center, 0, child, -1, 0, 1);
const repeat = (n, f) => Array.from({length:n}, (_,i) => f(i)).join('');
const fade = (opacity, child) => '<g opacity="'+opacity+'">'+child+'</g>';
const shadow = (x, y, a, b) => fade(.12, e(x, y, a, b, '652e1e')) +
  fade(.13, e(x, y - 1, .82*a, .77*b, '652e1e'));
const paw = (f) => p('M-10 5Q-5-3 0-3T10 5C16 15 6 11 0 11S-16 15-10 5', f) +
  both(at(-4,-9,e(0,0,3.2,4.7,f),1,-10)+at(-11,-4,e(0,0,3,4.1,f),1,-26),0);
const flower = repeat(5, i => at(0, 0, e(0,-6,4,6,light), 1, i*72)) + dot(0,0,4,sun);
const stitch = (d, c = milk) => '<g stroke-dasharray="4 4.5">'+l(d, c, 1.8)+'</g>';
const sunlit = d => l(d, milk, 2.6);
const face = both(l('M-21-3Q-16 5-11-3', dark, 2.7) + e(-20,5,4,2,peach), 0) +
  p('M-3 1Q0-1 3 1L0 4Z', dark, dark, 1.3) + l('M0 3Q0 8-5 6M0 3Q0 8 5 6', dark, 1.8);

// Rounded lacquer table. A broad, clear mat at (125,108) is the perch.
// The cup stays at the back-right corner, outside the cat's standing area.
const tableLeg = r(-9,0,18,89,8,honey,ink) +
  p('M-7.7 1H7.7V81Q7.7 87 1 87.5H-1L2 31L-7.7 25Z',caramel)+
  p('M-8 69Q0 72 8 69V80Q8 88 0 88Q-8 88-8 80Z',milk)+
  l('M-8 69Q0 72 8 69',toast,1.6);
const cup = e(1,6,26,8,caramel)+e(0,4,24,7,coral,ink,2.2)+e(0,3,20,4,rose)+
  l('M13-18C33-21 27-3 12-5',ink,7.5) + l('M13-18C33-21 27-3 12-5',milk,3.2)+
  p('M-18-21Q-17 4-6 5H6Q17 4 18-21Z',milk,ink,2.2)+
  p('M14-21Q11-3 4 4Q14 6 17-21Z',cream)+
  e(0,-21,18,5.5,light,ink,2.2)+e(0,-20,15,3.5,'955438')+
  at(0,-6,paw(caramel),.34);
items.coffee_table = shadow(128,209,105,28)+
  both(shadow(55,228,16,4)+shadow(80,194,15,4))+
  both(at(85,122,tableLeg,.82,4))+
  both(at(66,140,tableLeg,1,7))+
  p('M21 116L23 137C39 186 218 186 233 137L235 116Z',caramel,ink)+
  p('M15 105V120C15 188 241 188 241 120V105Z',honey,ink)+
  p('M170 138Q217 127 239 109V121Q237 147 170 166Z',caramel)+
  e(128,105,113,53,sand,ink)+
  l('M26 96C36 73 88 57 150 58',milk,2.8)+
  l('M29 128L37 133M49 140L54 142M219 134L226 129',honey,2)+
  e(125,109,75,34,caramel)+e(125,107,75,34,milk,toast,1.9)+
  e(125,107,69,30,mint)+stitch('M62 107a63 26 0 1 1 126 0a63 26 0 1 1-126 0')+
  at(125,107,paw(milk),1.42,0,.92)+at(201,89,cup,.94);

// Three levels. The top mat center is (141,38), the left step is (64,119).
function post(x,y,h) {
  const bands = Math.floor((h-10)/8);
  return at(x,y, r(-13,0,26,h,6,cream,ink) +
    p('M4 1H12V'+(h-6)+'Q12 '+(h-1)+' 5 '+(h-1)+'H2Q8 '+(h/2)+' 4 1Z',sand)+
    repeat(bands,i=>l('M-11 '+(6+i*8)+'q10 4 22 0','cb8a59',2))+
    r(-12,1,24,13,1,'c78653')+r(-13,h-8,26,10,3,honey,ink,2.1));
}
function level(x, y, width, height) {
  const d = 'M-'+width+' 0v9a'+width+' '+height+' 0 0 0 '+(2*width)+' 0v-9Z';
  return at(x,y,p(d, honey, ink)+e(0,0,width,height,cream,ink)+
    e(0,-1,width-4,height-2,mint,sea,1.9)+
    l('M-'+(width*.7)+' -'+(height*.5)+'Q-'+(width*.5)+' -'+(height*.8)+' 3 -'+(height*.8),light,2.4));
}
const fish = p('M-14 0Q-5-14 11-4L17-8V8L11 4Q-5 14-14 0Z',peach,ink,2)+
  dot(-7,-.5,1.8,dark)+l('M0-5Q4 0 0 5M5-4Q8 0 5 4',coral,2);
items.cat_tree = shadow(129,220,106,20)+
  p('M32 202V213C32 238 224 238 224 213V202Z',honey,ink)+
  e(128,202,96,22,sand,ink)+e(128,201,87,18,milk)+
  shadow(66,204,22,5)+post(66,126,77)+level(64,119,50,15)+
  shadow(154,204,63,13)+
  p('M105 141V197C105 220 209 220 209 197V141Z',milk,ink)+
  p('M106.5 145L207.5 143V196Q207.5 206 183 209Q194 204 194 160Q132 167 106.5 156Z',cream)+
  p('M126 208V170Q125 164 130 166L142 172Q155 167 167 172L178 166Q184 163 183 172V208Q154 214 126 208',dark,ink,2.3)+
  p('M128 203Q150 196 181 203V207Q155 212 128 207Z',peach)+
  level(156,135,62,15)+post(144,57,76)+
  l('M203 55V92',ink,2.5)+dot(203,84,4.6,sun,ink,1.8)+at(203,98,fish,1.06,16)+
  level(141,39,79,23)+
  p('M66 37C70 16 203 12 216 37C214 8 76 5 66 37Z',mint,sea,2)+
  at(140,38,paw(milk),1.05,0,.69);

// Sunny window seat with a stepped side shelf. The seat is open at (104,111).
const step = p('M-29 0H28V36H-29Z',caramel,ink)+
  r(-33,-3,65,11,4,honey,ink,2.2)+
  p('M-25-21H23L32-3Q34 1 29 1H-30Q-35 1-33-4Z',sand,ink,2.3)+
  l('M-29-2H23',cream,1.8);
const pillow = p('M-22-14Q-24-22-15-19Q-3-16 15-20Q25-23 23-15Q19-2 23 13Q25 21 16 19Q-1 16-18 19Q-25 21-22 13Q-19-2-22-14Z',peach,ink,2.3)+
  p('M-20 13Q7 20 21 3L22 14Q24 20 17 18Q0 15-17 18Q-23 20-20 13Z',coral)+
  at(0,-1,flower,1.12);
items.window = shadow(127,215,116,25)+
  both(at(42,142,tableLeg,.85,0,.91),102)+
  r(30,129,144,59,6,caramel,ink)+r(38,145,128,36,4,sand,ink,2.1)+
  r(84,152,35,11,5,honey,ink,2)+
  p('M24 117L34 76Q36 69 45 69H156Q165 69 167 76L178 117V137Q178 144 170 144H32Q24 144 24 137Z',honey,ink)+
  p('M25 119L34 76Q36 69 45 69H156Q165 69 167 76L177 119Q177 134 163 134H37Q25 134 25 119Z',teal,ink)+
  p('M26 112L34 76Q36 69 45 69H156Q165 69 167 76L176 112Q178 125 163 125H38Q24 125 26 112Z',mint,ink,2.1)+
  p('M34 91L32 100Q93 95 171 100L169 91Q103 87 34 91Z',milk)+
  stitch('M39 99L35 111Q34 119 41 119H161Q169 119 167 110L164 100')+
  at(136,76,pillow,1.15,9)+
  p('M36 85L29 63Q28 58 34 59L46 67Q55 64 64 67L73 59Q80 56 79 64L77 86Q72 96 56 95Q41 96 36 85Z',milk,ink,2.1)+
  at(55,80,face,.73)+
  r(46,202,10,20,4,caramel,ink,2.3)+r(131,202,10,20,4,caramel,ink,2.3)+
  r(40,196,124,14,5,honey,ink)+
  p('M40 195L49 178H156L165 195Z',sand,ink)+
  p('M179 151H226V212L197 227H171Z',toast,ink)+
  at(205,137,step,.97)+at(193,175,step,1.04)+
  r(140,206,63,24,3,caramel,ink)+
  p('M136 208L144 185H207L212 208V216H136Z',honey,ink)+
  p('M136 208L144 185H207L212 208Z',sand,ink)+
  at(174,196,paw(toast),.75,0,.45);

// A sleepy ginger donut with an unobstructed cushion at (128,147).
items.bed = shadow(128,213,113,24)+
  both(p('M37 137Q29 69 43 67Q57 64 94 102Z',peach,ink,3)+
       p('M44 115Q39 78 46 78Q53 77 77 102Z',milk))+
  p('M14 145L24 189C33 246 223 246 232 189L242 145Z',coral,ink,3)+
  p('M27 184Q59 222 129 221Q220 220 235 175L230 191C220 240 40 242 26 189Z',rose)+
  e(128,144,114,58,peach,ink,3)+
  e(128,144,96,44,rose,ink,2.25)+
  p('M36 156C50 110 205 109 220 156Q204 187 128 187Q53 187 36 156Z',milk)+
  p('M36 156Q42 135 93 126Q44 143 56 169Q40 163 36 156Z',cream)+
  p('M221 156Q216 135 165 126Q215 143 201 169Q216 163 221 156Z',cream)+
  l('M61 149Q68 145 75 147M183 152Q190 149 195 152',sand,2.5)+
  sunlit('M35 119Q56 100 96 96')+
  p('M15 151Q11 140 20 138Q29 136 33 147C52 196 204 196 223 147Q227 136 236 138Q245 140 241 151C220 221 36 221 15 151Z',peach,ink,2.7)+
  both(l('M47 186L38 200M59 191L54 208',rose,5.2))+
  both(l('M69 200L81 203M68 208L80 209',ink,2.2))+
  p('M91 191Q127 198 165 191Q175 211 159 219Q129 231 97 219Q80 211 91 191Z',milk)+
  at(128,205,face,1.24)+
  at(211,177,r(-12,-8,24,17,3,teal,ink,2)+at(0,0,paw(milk),.46),1,-29);

// Ivory hood, scoop vents and a deep mint removable tray.
items.litter_box = shadow(128,214,115,26)+
  both(p('M40 100Q31 30 48 31Q63 30 101 67Z',milk,ink,3.6)+
       p('M47 79Q42 40 50 43Q61 46 81 66Z',peach))+
  p('M24 171Q21 49 128 49T232 171Z',milk,ink,3.6)+
  p('M189 70Q225 91 230 161L205 164Q211 100 189 70Z',cream)+
  r(103,60,50,21,10,cream)+
  l('M116 67V74M128 67V74M140 67V74',ink,4)+
  p('M55 170Q53 88 128 88T201 170Z',mint,ink,3.2)+
  p('M66 170Q63 99 128 99T190 170Z',dark,ink,2.5)+
  p('M67 164Q69 117 105 112Q83 125 87 164Z','6c4840')+
  p('M66 161Q86 145 128 147Q170 145 190 161V171H66Z',sand)+
  repeat(14,i=>dot(88+(17*i)%79,152+(i*47)%10,i%3?2:3,i%2?milk:honey))+
  p('M20 159Q128 173 236 159L227 205Q224 230 128 230Q32 230 29 205Z',teal,ink,3.6)+
  p('M28 174Q116 186 229 174L221 199Q217 218 128 218Q44 218 36 199Z',mint)+
  p('M20 151Q126 169 236 151Q244 150 242 161Q241 169 236 169Q129 188 20 169Q14 168 14 161Q12 150 20 151Z',mint,ink,3.2)+
  sunlit('M22 157Q51 162 79 164')+
  r(102,167,52,46,15,milk,ink,2.8)+at(128,190,paw(coral),1.12);

// Broad, irregular leaves and a few small daisies, visible at 44px.
function leaf(f, mid) {
  return p('M0 1C-25-6-42-39-23-65C-9-84 21-78 26-50Q31-17 0 1Z',f,ink,3.4)+
    l('M0-1Q-6-25 2-52M-2-25L12-37M-2-35L-12-46',mid,3);
}
items.plant = shadow(128,216,88,22)+
  p('M55 141H201L184 209C179 237 77 237 72 209Z',coral,ink,4.3)+
  p('M60 151H188L177 200C174 217 84 222 74 204Z',peach)+
  p('M65 168Q127 182 191 168L184 195Q128 206 72 195Z',milk)+
  r(47,130,162,28,10,coral,ink,4.2)+e(128,130,81,17,peach,ink,4.2)+e(128,130,71,11,ink)+
  at(128,189,paw(coral),.77)+
  l('M124 131Q101 84 75 67M137 131Q163 91 187 72M136 128L147 52',sea,8)+
  at(127,120,leaf(teal,mint),1.22,-33)+at(118,129,leaf(spruce,mint),1.44,13)+
  at(140,124,leaf(mint,spruce),1.29,49)+at(116,130,leaf(mint,spruce),1.29,-68)+
  at(134,133,leaf(teal,sea),1.17,85)+at(123,133,leaf(teal,spruce),.88,-8)+
  at(123,132,leaf(spruce,mint),.89,-124)+at(135,132,leaf(mint,spruce),.77,141)+
  at(79,67,flower,1.8,-22)+at(167,91,flower,1.55,9)+at(124,114,flower,1.06,16);

async function generate() {
  fs.mkdirSync(output, {recursive:true});
  for (const [key, art] of Object.entries(items)) {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="2048" height="2048" '+
      'viewBox="0 0 256 256" stroke-linecap="round" stroke-linejoin="round">'+art+'</svg>';
    if (exporting) fs.writeFileSync(path.join(output,key+'.svg'),svg);
    await sharp(Buffer.from(svg)).resize(512,512).png({compressionLevel:9}).toFile(path.join(output,key+'.png'));
  }
}
generate().catch(e => {console.error(e); process.exitCode = 1;});
