// Render the permanent fittings at the same scale as room-panorama.py.
// Node + sharp, as for room-furniture.cjs. No external fonts or images.
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const root = path.resolve(__dirname, '../../godot-game');
const layout = fs.readFileSync(path.join(root, 'scripts/cafe_layout.gd'), 'utf8');
function anchor(name) {
  const m = layout.match(new RegExp(`^const ${name} := Vector2\\((\\d+), (\\d+)\\)`, 'm'));
  if (!m) throw new Error('Missing panorama anchor: ' + name);
  return [+m[1], +m[2]];
}
const [tillX, tillY] = anchor('REGISTER');
const [doorX, doorY] = anchor('DOOR');
const repeat = (n, f) => Array.from({length: n}, (_, i) => f(i)).join('');
const defs = `
<defs>
  <linearGradient id="wood" x2="0" y2="1">
    <stop stop-color="#f4c58a"/><stop offset=".22" stop-color="#d59155"/>
    <stop offset=".8" stop-color="#b26939"/><stop offset="1" stop-color="#8c472c"/>
  </linearGradient>
  <linearGradient id="brass" x2="1" y2="0">
    <stop stop-color="#b67136"/><stop offset=".28" stop-color="#ffe4a1"/>
    <stop offset=".54" stop-color="#ffcf66"/><stop offset="1" stop-color="#b16a28"/>
  </linearGradient>
  <linearGradient id="jade" x2=".1" y2="1">
    <stop stop-color="#c8efcf"/><stop offset=".32" stop-color="#8acbb4"/>
    <stop offset="1" stop-color="#4a907c"/>
  </linearGradient>
  <linearGradient id="enamel" x2="0" y2="1">
    <stop stop-color="#fffced"/><stop offset=".64" stop-color="#ffedc9"/>
    <stop offset="1" stop-color="#dfac73"/>
  </linearGradient>
  <linearGradient id="sky" x2="0" y2="1">
    <stop stop-color="#86c9d9"/><stop offset=".54" stop-color="#fff5cd"/>
    <stop offset="1" stop-color="#ffd997"/>
  </linearGradient>
  <linearGradient id="glass" x1="0" y1="0" x2=".75" y2=".8">
    <stop stop-color="#cce9ec" stop-opacity=".62"/><stop offset=".33" stop-color="#fff" stop-opacity=".16"/>
    <stop offset=".6" stop-color="#faffff" stop-opacity=".01"/><stop offset="1" stop-color="#aee7f3" stop-opacity=".36"/>
  </linearGradient>
  <radialGradient id="shadow">
    <stop stop-color="#4d2218" stop-opacity=".56"/><stop offset="1" stop-color="#712f0f" stop-opacity="0"/>
  </radialGradient>
  <g id="paw" fill="#fff5cf" stroke="none">
    <path d="M-15 7Q0-15 15 7C22 22 8 17 0 17S-22 22-15 7"/>
    <ellipse cx="-7" cy="-10" rx="4" ry="6" transform="rotate(-10 -7 -10)"/>
    <ellipse cx="7" cy="-10" rx="4" ry="6" transform="rotate(10 7 -10)"/>
    <ellipse cx="-17" cy="-3" rx="4" ry="6" transform="rotate(-25 -17 -3)"/>
    <ellipse cx="17" cy="-3" rx="4" ry="6" transform="rotate(25 17 -3)"/>
  </g>
  <g id="cake" stroke="#995136" stroke-width="1.4">
    <ellipse cy="1" rx="20" ry="4" fill="#faf9e7"/>
    <path d="M-15 -1V-19L16 -19V-1Q0 3-15-1" fill="#ffbf68"/>
    <path d="M-14-8Q0-5 15-8" stroke="#fff4d5" stroke-width="6"/>
    <path d="M-14-9Q-8-6 0-9T15-9" stroke="#d65748" stroke-width="2.6"/>
    <path d="M-16-18Q-16-26-3-24L17-19Q20-15 10-15Q5-9 1-15Q-4-16-8-13Q-16-13-16-18" fill="#fff9e6"/>
    <path d="M-5-21C-14-33 7-36 4-24L0-20Z" fill="#ef5445"/>
    <path d="M-6-30L-2-29L0-33L2-30L6-31" fill="#64934d" stroke="#467a46"/>
    <circle cx="-4" cy="-26" r="1.6" fill="#ffcda1" stroke="none"/>
  </g>
  <g id="bun" stroke="#a4643f" stroke-width="1.3">
    <ellipse rx="18" ry="3.6" fill="#fff3ce"/>
    <path d="M-14-3Q-17-10-12-15L-11-24L-4-20Q1-21 5-20L12-24L13-14Q17-6 12-2Q1 3-14-3" fill="#f8b858"/>
    <path d="M-12-9Q-6-12-4-7Q0-5 5-8T13-6Q11 1 0 0Q-12 0-12-9" fill="#ffe3a2" stroke="none"/>
    <path d="M-7-11V-9M7-11V-9M-2-7Q0-4 2-7" stroke="#633527" fill="none" stroke-width="2.1"/>
  </g>
  <g id="leaves" stroke="none">
    ${repeat(11, i => `<ellipse cx="0" cy="-15" rx="${6+i%3}" ry="${13+i%5}"
      fill="${['#4b8755','#97ac56','#75a95d','#d1d879'][i%4]}" transform="rotate(${i*137})"/>`)}
    <circle r="6" fill="#ffedb3"/><circle r="3.3" fill="#ffc85a"/>
  </g>
</defs>`;

const checkout = `
<g transform="translate(${tillX} ${tillY})" stroke="#713e28" stroke-width="2">
  <!-- Solid polished lip, shadow on the cupboard doors, enamel shop crest. -->
  <path d="M-233 21H219L216 31H-232Z" fill="#502313" opacity=".31" stroke="none"/>
  <path d="M-239 7H227L226 21H-237Z" fill="url(#wood)"/>
  <path d="M-236 8H225" stroke="#ffe2a4" stroke-width="3"/>
  <path d="M-221 109H208" stroke="#794026" stroke-width="3"/>
  <rect x="-78" y="22" width="156" height="90" rx="5" fill="#5e3423" opacity=".4"/>
  <path d="M-74 22H74V108H-74Z" fill="#477d69"/>
  ${repeat(11, i => `<path d="M${-65+i*13} 24v81" stroke="#38604f" stroke-width="2"/>`)}
  <circle cy="65" r="36" fill="#754427"/><circle cy="63" r="35" fill="url(#brass)"/>
  <circle cy="63" r="30" fill="#2e6258" stroke="#ffe8a7"/>
  <use href="#paw" transform="translate(0 62) scale(1.09)"/>
  ${[-1,1].map(s=>`<path d="M${s*45} 64h17" transform="translate(${s<0?-17:0} 0)" stroke="#edc577" stroke-width="3"/>`).join('')}
  <!-- Brass service bell beside the till. -->
  <ellipse cx="-79" cy="-3" rx="27" ry="9" fill="url(#shadow)" stroke="none"/>
  <path d="M-103-7Q-83-10-64-7V-2H-103Z" fill="#80523a"/>
  <path d="M-100-7Q-99-24-84-24T-67-7Z" fill="url(#brass)"/>
  <path d="M-84-24v-5m-3 0h6" stroke-width="3"/>
  <!-- Register: receipt roll, display, staggered keys, brass trim and drawer. -->
  <ellipse cy="1" rx="85" ry="12" fill="url(#shadow)" stroke="none"/>
  <rect x="-55" y="-68" width="111" height="62" rx="8" fill="#417866"/>
  <path d="M-49-57L-46-90L-37-87L-28-90L-20-87L-10-90L-12-57" fill="#fffbee" stroke-width="1.4"/>
  <path d="M-40-81h22m-23 5h13m3 0h7m-23 5h8" fill="none" stroke="#946e5b"/>
  <rect x="-58" y="-25" width="117" height="27" rx="6" fill="url(#jade)" stroke-width="2.8"/>
  <rect x="-51" y="-15" width="103" height="12" rx="3" fill="#397164"/>
  <rect x="-14" y="-13" width="28" height="6" rx="3" fill="url(#brass)"/>
  <path d="M-58-21L-55-61Q-55-68-49-68H48Q55-68 55-61L60-21Z" fill="url(#jade)" stroke-width="2.6"/>
  <path d="M-50-64H49M-53-24H54" fill="none" stroke="#daf5ce" stroke-width="3"/>
  <rect x="-13" y="-87" width="70" height="35" rx="7" fill="url(#enamel)" stroke-width="2.8"/>
  <rect x="-7" y="-81" width="58" height="23" rx="4" fill="#253e3b" stroke-width="1.6"/>
  <path d="M-4-80h23L5-59H-4Z" fill="#3f5852" stroke="none"/>
  <path d="M-49-57H-22" stroke="#305948" stroke-width="4"/>
  ${repeat(3, j => repeat(7, i => `<rect x="${i*14-49}" y="${j*8-48}" width="11" height="6.6" rx="2.4"
     fill="${i===6 ? '#f9ac4a' : i===5 && j===2 ? '#ed8563' : '#fffae5'}" stroke="#63533e" stroke-width="1.25"/>`))}
  <!-- Curved bakery display with two types of pastry. -->
  <g transform="translate(76 0)">
    <ellipse cx="72" cy="0" rx="93" ry="13" stroke="none" fill="url(#shadow)"/>
    <path d="M0-5V-86Q0-99 12-99H133L151-75V-4Z" fill="#775843"/>
    <path d="M3-92H135L146-74H13Z" fill="#f9db9d"/>
    <path d="M2-87H134V-7H2Z" fill="#bf9067"/>
    ${repeat(2,j=>`<g transform="translate(0 ${j*40})">
      <path d="M3-56H135L146-46H7Z" fill="#856049"/>
      <path d="M6-46H146" stroke="#ffdf91" stroke-width="4"/>
      ${repeat(3,i=>`<use href="#${j?'bun':'cake'}" transform="translate(${28+44*i} -50)"/>`)}
    </g>`)}
    <path d="M0-6V-87Q0-99 12-99H126Q149-98 149-69V-6Z" fill="url(#glass)"/>
    <path d="M4-78Q5-96 14-96H125Q145-96 146-77M10-77V-9M134-87V-8" fill="none" stroke="#fff6db" stroke-width="3" opacity=".85"/>
    <path d="M54-93H69L27-12H12ZM74-93h5L37-12h-5" fill="#fff" opacity=".25" stroke="none"/>
    <path d="M0-8H151V1H0Z" fill="url(#wood)"/>
  </g>
</g>`;

// A glass entrance lobby at the front-left edge of the floor. The rear pane
// and doormat stay in the panorama; the sliding leaf is a separate texture.
const lobby = `
<g transform="translate(${doorX} ${doorY})" stroke-linejoin="round" stroke="#70432e" stroke-width="2.5">
  <ellipse cx="-54" cy="22" rx="256" ry="70" fill="url(#shadow)" stroke="none"/>
  <ellipse cx="-218" cy="83" rx="161" ry="128" fill="url(#shadow)" stroke="none"/>
  <!-- The vestibule projects into the shop. Its return and skylight give
       the glass a real depth when the camera is panned to the far left. -->
  <path d="M-341-154L-287-115L-288 165L-341 116Z" fill="url(#wood)"/>
  <path d="M-332-127L-296-105V94L-332 63Z" fill="#a0ccc3"/>
  <path d="M-331-66L-296-43M-331 18L-296 46" stroke="#8d5b39" stroke-width="6"/>
  <path d="M-341-154L-66-308L58-281L-294-124Z" fill="#477d69"/>
  <path d="M-323-156L-66-298L30-278L-294-139Z" fill="url(#jade)"/>
  <path d="M-254-197L-199-175M-169-243L-103-215M-99-282L-7-258" stroke="#417367" stroke-width="6"/>
  <path d="M-341-154L-296-128L58-282" stroke="#f7d498" stroke-width="4" fill="none"/>
  <path d="M-75-28L43-52L227 20L102 101Z" fill="#fff6b1" opacity=".3" stroke="none"/>
  <g transform="translate(111 22) matrix(1 -.3 .68 .55 0 0)">
    <rect x="-79" y="-54" width="158" height="112" rx="27" fill="#934a2e"/>
    <rect x="-79" y="-57" width="158" height="109" rx="26" fill="#49977e"/>
    <rect x="-71" y="-49" width="142" height="93" rx="21" fill="#71b5a1" stroke="#fff0c6" stroke-width="2" stroke-dasharray="6 4"/>
    <use href="#paw" transform="scale(2.05)"/>
  </g>
  <!-- Glazed return wall and a continuous sill down to the front cutaway. -->
  <path d="M-298-127L-56-234L-56 26L-299 180Z" fill="url(#wood)"/>
  <path d="M-287-117L-68-218V22L-287 150Z" fill="url(#sky)"/>
  <path d="M-287 28Q-244-36-218-25Q-193-53-169-32Q-107-121-68-103V16L-286 152Z"
    fill="#b2c974" stroke="none"/>
  ${repeat(7,i=>`<use href="#leaves" transform="translate(${-255+28*i} ${14-i*15}) scale(.93)"/>`)}
  <path d="M-287-117L-68-218V22L-287 150Z" fill="url(#glass)"/>
  <path d="M-171-168L-140-182L-287 38V-5ZM-124-190L-115-194L-278 62L-283 49Z" stroke="none" fill="#fff" opacity=".38"/>
  ${repeat(4,i=>`<path d="M${-286+55*i} ${-119-25*i}v${266-6*i}" stroke="#865031" stroke-width="9"/>`)}
  <path d="M-293 51L-58-85M-293-129L-61-235" stroke="#875033" stroke-width="9"/>
  <path d="M-293 48L-58-88M-293-132L-61-238" stroke="#f3bd77" stroke-width="3"/>
  <path d="M-342 117L-298 153L-349 366H-392Z" fill="#804729"/>
  <path d="M-300 147L-60 9L-44 23L-100 370H-353Z" fill="#9b5734"/>
  <path d="M-300 158L-57 21L-113 363H-349Z" fill="#d49a61"/>
  <path d="M-295 171L-82 52L-136 363H-346Z" fill="#9ba24b"/>
  ${repeat(36,i=>`<use href="#leaves" transform="translate(${-272+(i*29)%158} ${191+((i*61)%224)-(i*29)%158*.57}) scale(${.9+i%4*.27})"/>`)}
  <path d="M-116 367L-57 18L-41 12L-88 365Z" fill="url(#wood)"/>
  <path d="M-109 367L-52 27" stroke="#ffe3ac"/>
  <!-- Bright view through the doorway. Local opening is 112 by 216. -->
  <g transform="matrix(1 -.37 0 1 0 0)">
    <path d="M-69-238H66V0H-69Z" fill="url(#wood)"/>
    <path d="M-57-219H57V0H-57Z" fill="url(#sky)"/>
    <path d="M-55-139Q-44-144-39-141Q-22-177-6-151Q12-157 17-142L55-143V-108H-55Z" fill="#fffbe4" stroke="none"/>
    <path d="M-55-122L55-97V-38H-55Z" fill="#96b65f" stroke="none"/>
    <path d="M-56-55L56-85V-2H-56Z" fill="#ffe1aa" stroke="none"/>
    ${repeat(5,i=>`<use href="#leaves" transform="translate(${-43+21*i} ${-104+12*Math.sin(i*5)}) scale(.6)"/>`)}
    <path d="M-71-229V0H-56V-217H56V0H69V-233Z" fill="url(#wood)"/>
    <path d="M-67-224V-7M59-217V-8" stroke="#ffe9ad" stroke-width="3"/>
    <path d="M-69-4H69L78 6H-62Z" fill="#f2c685"/>
    <path d="M-62 6H78V11H-62Z" fill="#99613c"/>
    <path d="M-80-222L-59-262H56L78-222Z" fill="#f8e6b9"/>
    ${repeat(7,i=>`<path d="M${-59+i*16.43}-261h16.43L${-80+(i+1)*22.57}-221v6q-11 16-22.57 0v-6Z"
        fill="${i%2 ? '#ffefc9':'#5a9e86'}" stroke="#72462e" stroke-width="1.8"/>`)}
    <path d="M-59-261H56" stroke-width="6"/>
    <path d="M-10-215q11-15 22 0v10l6 7h-33l5-7Z" fill="url(#brass)"/>
    <circle cy="-196" r="4" fill="#db8742"/>
  </g>
</g>`;
const door = `
<g stroke="#70442d" stroke-width="2.2">
  <rect x="1.5" y="1.5" width="109" height="213" rx="4" fill="url(#glass)"/>
  <path d="M3 4H109V212H3Z M10 12V164H102V12Z" fill-rule="evenodd" fill="url(#jade)"/>
  <path d="M12 24H100V162H12Z" fill="#b6e2d9" fill-opacity=".36" stroke="none"/>
  <path d="M11 42H102M56 13V41" stroke="#457566" stroke-width="5"/>
  <path d="M65 14H88L11 133V102ZM100 25V39L20 162H12Z" stroke="none" fill="#fff" opacity=".42"/>
  <path d="M15 175H97V201H15Z" fill="#58927c" stroke="#336855"/>
  <path d="M18 199H97V176" stroke="#a1d6b5" fill="none"/>
  <path d="M27 87L55 55L83 87" stroke-width="2" fill="none"/>
  <circle cx="55" cy="55" r="4" fill="url(#brass)"/>
  <rect x="23" y="81" width="65" height="45" rx="10" fill="url(#wood)"/>
  <use href="#paw" transform="translate(55 103)"/>
  <rect x="93" y="113" width="8" height="40" rx="4" fill="url(#brass)"/>
</g>`;
function png(view, width, height, body) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${view}" width="${width}" height="${height}"
    stroke-linejoin="round" stroke-linecap="round">${defs}${body}</svg>`;
  return sharp(Buffer.from(svg), {density:144}).resize(width, height).png().toBuffer();
}
async function bake() {
  const pngDoor = await png('0 0 112 216',224,432,door);
  fs.writeFileSync(path.join(root,'assets/ui/cafe_door.png'),pngDoor);
  process.stdout.write(await png('0 0 2275.556 1280',2816,1584,checkout+lobby));
}
bake().catch(e => { console.error(e); process.exitCode=1; });
