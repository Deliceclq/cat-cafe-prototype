// Original café visitors. Run with "node scripts/art/cafe-guests.cjs" and sharp.
// One row pair per café_customer.gd type. Frames match guest_sprite.gd.
const fs = require('node:fs');
const path = require('node:path');
const sharp = require('sharp');
const output = path.resolve(__dirname, '../../godot-game/assets/ui/cafe_guests');
const ink = '352624', paper = 'fff5dd', gold = 'ffd062';
const guests = [
  {hair:'664238', shine:'946457', skin:'ffdec0', coat:'90c1ab', trim:'537c70', pants:'605969'},
  {hair:'ab5c3d', shine:'dc8b5a', skin:'ffdfc4', coat:'ef9f9c', trim:'b65b6b', pants:'76494a'},
  {hair:'35303c', shine:'665771', skin:'eca67e', coat:'a6bde3', trim:'7377a7', pants:'424052'},
  {hair:'95827d', shine:'dec4ac', skin:'ffd4ad', coat:'f8c86b', trim:'b06544', pants:'704448'}
];
const color = c => c ? '#' + c : 'none';
const style = (fill, stroke=null, width=2.65, opacity=1) =>
  'fill="'+color(fill)+'" stroke="'+color(stroke)+'" stroke-width="'+width+'" opacity="'+opacity+'"';
const p = (d,...a) => '<path d="'+d+'" '+style(...a)+'/>';
const oval = (x,y,rx,ry,...a) => '<ellipse cx="'+x+'" cy="'+y+'" rx="'+rx+'" ry="'+ry+'" '+style(...a)+'/>';
const circle = (x,y,r,...a) => oval(x,y,r,r,...a);
const box = (x,y,w,h,r,...a) => '<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+r+'" '+style(...a)+'/>';
const at = (x,y,art,angle=0,s=1) => '<g transform="translate('+x+' '+y+') rotate('+angle+') scale('+s+')">'+art+'</g>';
const line = (d,stroke=ink,w=2,alpha=1) => p(d,null,stroke,w,alpha);
const gleam = (x,y,s=1) => at(x,y,p('M0-12Q1-2 9 0Q1 2 0 12Q-1 2-9 0Q-1-2 0-12Z','fff9ca','eead44',1.5),0,s);
const flower = at(0,0,Array.from({length:5},(_,i)=>at(0,0,oval(0,-5,4,5,paper),i*72)).join('')+circle(0,0,4,gold));
const paw = oval(0,2,6,4.5,paper)+circle(-6,-3,2.2,paper)+oval(0,-6,2.4,3,paper)+circle(6,-3,2.2,paper);

// Faces are in three-quarter view. Looking toward the extended hand makes
// the petting gesture legible even on a small phone.
function head(i,eyes,mouth) {
  const {hair,shine,skin,coat,trim} = guests[i];
  let back='', fringe='', accessory='';
  if(i===0) {
    back=oval(-30,-39,21,18,hair,ink)+line('M-43-39Q-42-49-30-49',shine,3.5)+
      line('M-38-23Q-34-38-15-36',ink,10)+line('M-38-23Q-34-38-15-36',coat,6);
    fringe=p('M-41 8Q-55-33-8-41C27-48 50-26 46-1Q31-4 24-23Q20-7 3-4L8-15Q-1-4-22-3L-29 12Q-35 9-41 8Z',hair)+
      line('M-28 11L-22-3Q-2-4 8-15L3-4Q20-7 24-23Q31-4 46-1')+
      line('M-37-14Q-30-28-15-30M-9-30L-5-30',shine,4)+at(-29,-12,flower,15,.88);
  } else if(i===1) {
    back=p('M-45-10Q-54 8-51 27L-55 36Q-43 48-22 45L30 44Q53 41 48 32L45 11Z',hair,ink);
    fringe=p('M-43 5L-37-27L21-33Q45-26 45-4L38-6L35-15L33-6Q18-3 7-5L3-14L1-4Q-12-3-23-5L-26 17Q-32 17-35 8Z',hair)+
      line('M-35 8Q-32 17-26 17L-23-5Q-12-3 1-4L3-14L7-5Q18-3 33-6L35-15L38-6L45-4');
    accessory=p('M-49 2Q-56-18-44-35L-41-53Q-40-59-35-56L-19-46Q1-53 21-44L36-54Q41-56 42-48L43-32Q51-17 46-8Q6-23-49 2Z',coat,ink)+
      p('M-48 6Q-55 8-55-4Q-53-16-17-20Q28-27 47-16Q53-9 48-5Q8-15-32-2Z',trim,ink)+
      line('M-40-26Q-32-35-14-36',paper,3,.6)+at(-33,-11,paw,-12,.8);
  } else if(i===2) {
    fringe=p('M-44 3L-40-23L26-31L46-6L34-10L38-4L20-10L16-5L13-14Q0-3-16-4L-13-10L-29 6L-32 15L-37 7Z',hair)+
      line('M-32 15L-29 6L-13-10L-16-4Q0-3 13-14L16-5L20-10L38-4L34-10L46-6');
    accessory=p('M-48-5Q-48-51-14-52Q31-59 41-25L45-13Z',coat,ink)+
      line('M-44-17Q-13-28 41-23',trim,9)+
      p('M-55 6Q-61 4-57-3L-46-16Q-9-30 42-23L53-16Q61-8 47-9Q-16-15-55 6Z',coat,ink)+
      line('M-35-32Q-29-41-14-43',paper,3,.75)+at(-21,-30,box(-8,-5,16,10,3,paper,trim,2),-12);
  } else {
    back=oval(-38,-9,19,18,hair,ink)+oval(-38,14,18,19,hair,ink)+oval(-24,30,16,15,hair,ink);
    fringe=p('M-48 8Q-58-10-47-21Q-48-39-29-40Q-14-56 4-46Q20-53 30-39Q51-38 46-15Q52 1 39-1Q25-4 24-19Q13-3-7-8Q-22 0-30 0L-34 12Z',hair,ink)+
      line('M-42-15Q-45-26-33-27M-28-33Q-15-43-4-35M4-37Q14-39 19-30',shine,4);
    accessory=oval(-7,10,15,14,null,ink,2.4)+oval(34,9,13,13,null,ink,2.4)+
      line('M8 8Q16 4 21 8M-21 8L-34 6',ink,2.5)+circle(-35,24,5,gold,ink,1.8)+at(-37,-13,flower,-15,.82);
  }
  const face = p('M-35-3Q-31-28 1-31Q36-32 43-4Q57 34 24 42Q-17 51-33 24C-51 24-51 3-37 6Z',skin,ink)+
    line('M-41 13Q-38 11-36 16','b7664f',2,.7)+
    oval(-17,23,8,4.5,'ee7872',null,0,.55)+oval(40,21,5,4,'ee7872',null,0,.55)+
    (eyes==='open' ? oval(-4,11,4.7,6.7,'271c1e')+oval(33,10,4.4,6.2,'271c1e') :
      line(eyes==='blink'?'M-9 12L1 12M29 11L37 11':'M-10 13Q-5 5 1 12M28 11Q33 4 38 10',ink,3))+
    (mouth==='sip'?circle(16,27,2.8,ink):line('M10 25Q16 32 22 24',ink,2.5));
  return back+p('M-34 30C-61 15-57-42-12-44Q37-50 45-17L47 10L22 32Z',hair,ink)+face+fringe+accessory;
}

function leg(i,x,y,angle) {
  const {pants} = guests[i];
  const shoe=p('M-10-12Q-7-18 8-16L17-11Q23-6 19-2Q15 0-7 0Q-13-1-10-12Z','804734',ink)+
    line('M-8-5Q4-3 18-6',paper,3)+line('M5-12L7-15',paper,2.2);
  return at(x,y,shoe+box(-11,-65,22,51,4,pants,ink)+
    line('M-8-21L8-21',paper,2,.5),angle);
}
function crouch(i) {
  const {pants}=guests[i];
  return p('M20-11Q15-23 32-20Q49-16 46-6Q41-1 19-5Z','804734',ink)+
    p('M-24-6Q-43-1-40-19Q-38-32-25-32L-17-23Z','804734',ink)+
    line('M-35-11Q-40-18-33-26M22-9L42-9',paper,2.5)+
    p('M-13-52L30-46Q47-45 42-31L37-16L16-19L17-29L-12-27Z',pants,ink)+
    p('M-18-54L9-49L16-20C21-2 7 1-3-3L-28-12L-20-30L-11-29Z',pants,ink);
}
function torso(i) {
  const {coat,trim} = guests[i];
  let detail;
  if (i===0) detail=at(3,29,paw,0,1.25)+line('M-21 46Q4 50 27 46',trim,4);
  if (i===1) detail=p('M-29 51L-38 62Q-18 69 3 65Q29 67 36 61L28 50Z',trim,ink)+
    line('M-15 3L-13 28M18 4L16 28',paper,4)+at(-13,30,flower,0,.56);
  if (i===2) detail=line('M-19 0L1 34L19 4',ink,4);
  if (i===3) detail=line('M0 11L0 54',trim,3)+circle(6,34,3,trim)+circle(6,46,3,trim)+
    p('M-20 4Q-10 22 17 11L25 30Q11 30 8 20Q-15 27-24 12Z','ac4142',ink,2);
  return p('M-23 1Q-35 10-36 47C-39 60 30 61 34 51Q34 11 22 2Z',coat,ink)+
    p('M-33 45Q-28 51 29 49Q23 57-11 54Q-31 53-33 45Z',trim,null,0,.48)+detail;
}
function arm(i,x,y,mx,my,hx,hy) {
  const {skin,coat,trim}=guests[i];
  const dx=hx-mx, dy=hy-my;
  const w=Math.hypot(dx,dy);
  const sx=hx-dx/w*14, sy=hy-dy/w*14;
  const d='M'+x+' '+y+' Q'+mx+' '+my+' '+sx+' '+sy;
  return oval(hx,hy,10,9,skin,ink)+line(d,ink,26)+line(d,coat,20.6)+
    at(sx,sy,line('M-2-8L-2 8',trim,4),Math.atan2(dy,dx)*180/Math.PI);
}
const camera=box(-10,-15,16,8,2,'cecdd3',ink)+box(-20,-11,42,26,5,'625b66',ink)+
  box(-18,-9,38,7,3,'ded6c9')+circle(6,3,11,'c9cbd3',ink)+circle(6,3,7,'434259',ink,1.5)+circle(4,0,2.6,'b8f5f4');
const mug=oval(12,1,11,9,paper,ink)+p('M-17-9Q-16 16 0 16Q16 15 17-9Z',paper,ink)+
  oval(0,-9,17,4,'914a35',ink)+oval(0,-9,10,2,'e8b17e')+at(0,4,paw,0,.72).replaceAll(paper,'ce7456');
const coin=circle(0,0,14,gold,ink)+circle(0,0,10,'efa543','be7135',1.6)+at(0,0,paw,0,.95)+gleam(11,-12,.7);

function pose(i,frame) {
  const walk=frame>=2 && frame<10;
  const pet=frame>=10 && frame<14;
  const photo=pet && i===2;
  const drink=frame>=14 && frame<17;
  const pay=frame===17;
  const step=walk ? (frame-2)*Math.PI/4 : 0;
  const sway=Math.sin(step), lift=walk ? Math.abs(Math.cos(step)) : 0;
  const bend=pet ? 16 : -2*lift;
  const lean=pet ? 9 : 0;
  const feet=pet ? crouch(i) :
    leg(i,12+16*sway,-3-9*Math.max(0,Math.cos(step))*Number(walk),-16*sway)+
    leg(i,-13-16*sway,-2-9*Math.max(0,-Math.cos(step))*Number(walk),16*sway);
  let back=arm(i,24,16,28,38,32-14*sway,48), front=arm(i,-22,16,-34,40,-32+17*sway,52);
  let eyes=frame===1?'blink':'open', mouth='smile', angle=sway*2;
  if(photo || drink) {
    const up = photo ? [0,1,1,.4][frame-10] : [0,.55,1][frame-14];
    const x=photo ? 25+12*up : 16+6*(1-up), y=photo ? 32-55*up : 26-35*up;
    back = arm(i,21,17,42,38-28*up,x+17,y+6);
    front = at(x,y,photo?camera:mug,photo?10:up*8) + arm(i,-20,20,-23,45-27*up,x-14,y+9);
    if (photo && frame===12) front+=gleam(x+32,y-9,1.35)+gleam(x+44,y+10,.6);
    if (up===1 && drink) {eyes='smile'; mouth='sip';}
    angle=photo?7:up*-3;
  } else {
    if(i===2) front=at(5,35,camera,-4)+front;
    if (pet) {
      const t=[0,1,0,-1][frame-10];
      back='';
      front=arm(i,-23,15,-4,29,21,31)+arm(i,29,10,48,-13,78+t*8,-40+Math.abs(t)*5);
      angle=10+t*2;
      eyes=frame===10?'open':'smile';
    }
    if (pay) {
      back=arm(i,26,17,39,36,64,12)+at(69,0,coin);
      eyes='smile';
    }
  }
  return feet+at(lean,-107+bend,
    back+torso(i)+at(lean*.7,-39,head(i,eyes,mouth),angle)+front);
}

async function render() {
  const width=184, height=216;
  const pieces=[];
  for (let i=0;i<guests.length;i++) for(let f=0;f<18;f++) {
    pieces.push(at((f%9)*width+66,(i*2+Math.floor(f/9))*height+210,pose(i,f)));
  }
  const svg='<svg xmlns="http://www.w3.org/2000/svg" width="'+width*9+'" height="'+height*8+
    '" stroke-linecap="round" stroke-linejoin="round">'+pieces.join('')+'</svg>';
  fs.mkdirSync(output,{recursive:true});
  await sharp(Buffer.from(svg),{density:216}).resize(width*9,height*8)
    .png({palette:true,colours:256,dither:0,effort:9}).toFile(path.join(output,'guests.png'));
}
render().catch(e=>{console.error(e); process.exitCode=1;});
