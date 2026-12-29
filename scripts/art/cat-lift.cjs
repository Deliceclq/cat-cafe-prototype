// Bake the suspended body parts from each cat's own neutral standing colours.
// Node + sharp. The face, markings on the head and eye layers stay on pose 55.
const path = require('node:path');
const sharp = require('sharp');
const root = path.join(__dirname, '../../godot-game/assets/ui/cat_roster');
const width = 160, height = 144, columns = 10;

function tile(body) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="640" height="576"
    viewBox="0 0 160 144" stroke-linejoin="round" stroke-linecap="round">${body}</svg>`;
  return sharp(Buffer.from(svg)).resize(width, height).png().toBuffer();
}

// The fingertips close at (89, 101). Keep the cuff away from the ears.
const hand = `
<defs>
  <linearGradient id="skin" x2=".2" y2="1">
    <stop stop-color="#ffe4bf"/><stop offset=".55" stop-color="#ffcfaa"/><stop offset="1" stop-color="#f5aa84"/>
  </linearGradient>
  <linearGradient id="mint">
    <stop stop-color="#a6e1c9"/><stop offset=".56" stop-color="#7cc1ab"/><stop offset="1" stop-color="#4a9080"/>
  </linearGradient>
</defs>
<g transform="translate(89 101) scale(.82)" stroke="#784839" stroke-width="3.2" fill="url(#skin)">
  <path d="M-60-36 Q-73-25-65-11L-56 0Q-49 7-42 0L-26-20Z" fill="#e69a7a"/>
  <path d="M-58-29Q-58-11-43 4Q-34 12-27 2L-15-21Z" fill="#f5af8d"/>
  <path d="M-42-32Q-41-12-29 5Q-24 13-14 7L-6-7Q-4-18 7-20Q12-20 12 2
    C12 13 29 15 33 3Q39-17 30-38Q25-49 10-57L-19-72L-41-93L-77-57L-60-28Z"/>
  <path d="M8-33Q20-27 19-9Q18 3 24 7Q16 9 14 3L12-15Q10-23 4-21Z" fill="#eb9a77" stroke="none"/>
  <path d="M25-34Q31-21 29-13M-15-63Q-5-59 2-52" fill="none" stroke="#fff2d9" stroke-width="4"/>
  <path d="M-14-12Q-9-31 7-25" fill="none" stroke="#b76d56"/>
  <path d="M-64-48Q-68-34-53-20C-45-14-28-16-17-4Q-12 2-10 10
    C-7 23 9 25 13 12C17 0 7-21-6-31Q-16-39-28-39"/>
  <path d="M-59-43Q-55-26-35-25C-8-23-9 1-3 12Q1 17 7 16Q-4 25-9 9Q-13-7-29-11Q-41-14-49-19Q-60-25-61-37Z"
    fill="#ee9c79" stroke="none"/>
  <path d="M-6-2Q-2-7 5-5Q10 0 10 7Q6 13 0 11Z" fill="#ffe3cc" stroke="#da9278" stroke-width="1.5"/>
  <path d="M-48-37Q-40-33-35-33" stroke="#fff0d5" stroke-width="4"/>
  <g transform="translate(-59 -76) rotate(-39.5)" stroke="#593f35" fill="url(#mint)">
    <rect x="-32" y="-34" width="64" height="42" rx="13"/>
    <path d="M-28-24Q-22-35 4-30" stroke="#ddf5d7" fill="none"/>
    <rect x="-37" y="-12" width="74" height="23" rx="8"/>
    <path d="M-29-7v12m8-12v12m8-12v12m8-12v12m8-12v12m8-12v12m16-12v12" stroke="#589681" stroke-width="2"/>
    <circle cx="19" cy="-1" r="7.6" fill="#ffcb62"/>
    <circle cx="17" cy="-3" r="2.3" fill="#fff2b4" stroke="none"/>
  </g>
</g>
<path d="M144 4 Q146 15 155 17 Q146 19 144 30 Q142 19 133 17 Q142 15 144 4Z" fill="#ffcb57" stroke="#fff8d0" stroke-width="2"/>
<path d="M134 47Q142 44 143 37M137 55Q150 51 151 40" fill="none" stroke="#fffbea" stroke-width="3"/>`;

async function palette(id) {
  const data = await sharp(path.join(root, `poses/pose-${id}.png`))
    .extract({left:0, top:720, width, height}).ensureAlpha().raw().toBuffer();
  // Sample inside each patch rather than its antialiased edge. Some breeds
  // have very slim tails or much shorter legs, so search around each point.
  function sample(x,y,radius=6) {
    const counts = new Map();
    for(let v=y-radius;v<=y+radius;v++) for(let u=x-radius;u<=x+radius;u++) {
      const k=(v*width+u)*4;
      if(data[k+3]!==255) continue;
      const rgb='#'+data.toString('hex',k,k+3);
      counts.set(rgb,(counts.get(rgb)||0)+1);
    }
    return [...counts].sort((a,b)=>b[1]-a[1])[0]?.[0];
  }
  const body=sample(62,101), leg=sample(58,112,4), foot=sample(88,129,3)||sample(57,120,3);
  const bib=sample(101,94), tail=sample(34,81,10)||sample(28,78,12);
  const stripe=sample(31,60,12)||body, tip=sample(31,42,13)||stripe;
  const back=sample(66,81,5)||body;
  if(!body||!leg||!foot||!bib||!tail) throw new Error(`Missing lift colour: ${id}`);
  return {body,leg,foot,bib,tail,stripe,tip,back};
}

// Torso, tail, ruff and two independent sock shapes. The mirrored legs
// reuse these shapes with a darker far-side tint. See cat_lift.gd.
function parts({body,leg,foot,bib,tail,stripe,tip,back},mask=false) {
  const edge=mask?'none':'#5c322b80', shadow=mask?'none':'#6f382021';
  const sock = (x,side) => `<g transform="translate(${x} 102) scale(${side*.4} .4)">
    <path d="M-23 0Q-20-22 0-21Q23-21 23 3L19 80C16 108-23 107-22 78Z" fill="${leg}" stroke="${edge}"/>
    <path d="M-21 70Q-8 77 18 72L18 82C15 104-19 105-21 81Z" fill="${foot}"/>
    <path d="M-8 96L-9 90M4 97L4 91" fill="none" stroke="${edge}"/>
  </g>`;
  return `<g stroke-width="2.3">
    <g transform="translate(20 8) scale(.4)">
      <path d="M-12-4Q-3-16 11-9L47 24Q108 44 96 127Q95 173 64 189Q19 211-21 183
        Q-45 169-38 119Q-35 75-30 49L-36 54Q-35 34-21 21Z" fill="${body}" stroke="${edge}"/>
      <path d="M-35 107Q-31 72-31 48L-36 53Q-33 24-11 11Q-24 43 14 58Q-20 68-10 114L-30 87Z" fill="${back}"/>
      <path d="M-28 145Q-4 166 19 164Q48 164 84 126Q70 190 27 191Q-25 187-28 145Z" fill="${shadow}"/>
      <path d="M-14 27L-6 11M-5 30L2 19" stroke="${edge}"/>
    </g>
    <g transform="translate(142 20) scale(.4)">
      <path d="M13-15C-47-4-52 62-105 40Q-143 21-112-9Q-94-32-117-38
        C-153-44-171 14-151 51C-124 97-41 90 15 29Z" fill="${tail}" stroke="${edge}"/>
      <path d="M-155 39Q-169-1-141-30Q-117-33-107-22L-112-10Q-132 8-119 28Q-141 24-155 39Z" fill="${stripe}"/>
      <path d="M-154-8Q-136-48-111-35Q-98-27-113-9Q-126-18-154-8Z" fill="${tip}"/>
      <path d="M-121 73Q-50 91 8 26Q-42 101-121 73Z" fill="${shadow}"/>
    </g>
    <g transform="translate(92 65) scale(.4)">
      <path d="M-21 6L26 20L107 23Q119 38 116 58L109 52Q112 76 94 88L92 82Q81 98 65 99
        L60 107Q34 98 22 103Q8 103-9 90L-16 95Q-16 83-29 72L-34 75Q-41 61-31 43L-39 43Q-35 22-21 6Z" fill="${bib}"/>
      <path d="M-27 64Q-8 83 17 83L33 91Q63 83 100 73L90 85Q81 98 65 99L60 107Q36 99 22 103Q6 102-8 90L-16 95Q-16 82-27 72Z" fill="${shadow}"/>
    </g>
    ${sock(13,1)}${sock(39,-1)}
  </g>`;
}

async function bake() {
  const cells=[];
  for (let id=0;id<150;id++) cells.push(parts(await palette(id)));
  cells.push(hand,parts({body:'#f8f6f87e',leg:'#f8f6f87e',foot:'#927d9ba5',bib:'#f8f6f87e',
    tail:'#c2bed487',stripe:'#7e78aacc',tip:'#ffffffef',back:'#f8f6f87e'},true));
  const stamps=await Promise.all(cells.map(async (svg,i)=>({
    input:await tile(svg),left:(i%columns)*width,top:Math.floor(i/columns)*height
  })));
  const create={width:width*columns,height:height*Math.ceil(cells.length/columns),channels:4,background:'#0000'};
  await sharp({create}).composite(stamps).png().toFile(path.join(root,'lift.png'));
}

module.exports = {palette, parts, hand};
if (require.main === module) bake().catch(err=>{console.error(err);process.exitCode=1});
