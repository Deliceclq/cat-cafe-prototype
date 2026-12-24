(function (root) {
  'use strict';
  const cafe = root.CatCafe;
  const instances = new WeakMap();
  let gradientId = 0;
  function element(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  }
  function button(text, action, label = text) {
    const node = element('button', 'cafe-control', text);
    node.type = 'button'; node.setAttribute('aria-label', label);
    node.addEventListener('click', action);
    return node;
  }
  function catSprite(cat) {
    const palettes = { 蓝: ['#91a4af', '#dce6e9'], 灰: ['#9a9caa', '#e4e2e8'], 金: ['#dca65c', '#fff1d6'],
      奶油: ['#e5c6a5', '#fff5e8'], 银: ['#bbc5c6', '#f8faf8'], 棕: ['#ad8066', '#efdbbb'] };
    const [coat, cream] = palettes[cat.color] || palettes.金;
    return `<svg viewBox="0 0 92 80" aria-hidden="true" class="cafe-sprite">
      <g class="cafe-sprite-tail"><path d="M67 56 Q88 58 80 35 Q76 28 73 36 Q71 42 76 47" fill="none" stroke="${coat}" stroke-width="8" stroke-linecap="round"/></g>
      <g class="cafe-sprite-body"><ellipse cx="51" cy="52" rx="25" ry="16" fill="${coat}"/><ellipse cx="43" cy="57" rx="14" ry="10" fill="${cream}"/>
      <path class="cafe-paw cafe-paw-a" d="M33 57v14h10V58" fill="${coat}"/><path class="cafe-paw cafe-paw-b" d="M57 58v13h11V56" fill="${coat}"/>
      <path d="M49 40l3 7m8-6 2 6m-17 5 4 2" stroke="${cream}" stroke-width="3" stroke-linecap="round" opacity=".7"/></g>
      <g class="cafe-sprite-head"><path d="M15 32 14 11 30 22 44 16 54 10 55 33" fill="${coat}" stroke="${coat}" stroke-width="3" stroke-linejoin="round"/>
      <path d="m18 18 1 11 8-5m24-7-7 7 8 4" fill="#e4a6a0"/><ellipse cx="34" cy="36" rx="23" ry="20" fill="${coat}"/>
      <ellipse cx="32" cy="46" rx="14" ry="9" fill="${cream}"/><path d="m28 42 4 3 4-3" fill="#bf827c"/>
      <g class="cafe-eyes-open" fill="#493f40"><ellipse cx="23" cy="35" rx="2.1" ry="3"/><ellipse cx="42" cy="35" rx="2.1" ry="3"/></g>
      <path class="cafe-eyes-closed" d="m19 35 4 2 4-2m11 0 4 2 4-2" fill="none" stroke="#493f40" stroke-width="2" stroke-linecap="round"/>
      <path d="M32 46v3m-12-5-11-2m11 6-11 1m35-5 11-2m-11 6 11 1" stroke="#796b64" stroke-width="1.3" stroke-linecap="round"/>
      <path d="m29 21 2 6m7-7-1 7" stroke="${cream}" stroke-width="3" stroke-linecap="round"/></g></svg>`;
  }
  function fixtureSprite(kind, fixture) {
    if (kind === 'window') {
      const sky = `cafe-sky-${++gradientId}`;
      return `<svg viewBox="0 0 220 190" aria-hidden="true"><defs><linearGradient id="${sky}" x2="0" y2="1"><stop stop-color="#bbd9d3"/><stop offset="1" stop-color="#eef3d8"/></linearGradient></defs>
      <rect x="12" y="8" width="196" height="163" rx="48" fill="#c5ab8d"/><rect x="20" y="14" width="180" height="151" rx="41" fill="url(#${sky})"/>
      <circle cx="155" cy="48" r="18" fill="#fff6ce"/><path d="M21 139q47-52 94-6 50-51 85 0v30H21" fill="#a7bea0"/><path d="M22 152q59-33 89-8 55-22 88 0v22H22" fill="#829e81"/>
      <path d="M110 16v149M22 88h176" stroke="#f6ebd6" stroke-width="8"/><path d="M4 166h212v12H4z" fill="#f1dcb7"/>
      <path d="M9 28q-21 62 4 127h15q-16-77 7-132m176 5q21 62-4 127h-15q16-77-7-132" fill="#e9e0cc"/></svg>`;
    }
    if (kind === 'tower') {
      let px = fixture ? 70 + (fixture.perch.x - fixture.x) / fixture.width * 140 : 66;
      if (fixture?.rotation >= 180) px = 140 - px;
      const py = fixture ? (fixture.perch.y - fixture.perch.height - fixture.y + fixture.height) / fixture.height * 211 : 35;
      return `<svg viewBox="0 0 140 211" aria-hidden="true">
      <ellipse cx="70" cy="201" rx="62" ry="9" fill="#ad916c" opacity=".15"/><rect x="19" y="185" width="104" height="14" rx="8" fill="#c7a174"/>
      <rect x="${px - 24}" y="${py + 7}" width="16" height="${182 - py}" rx="7" fill="#d8bd93"/><path d="M44 65h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12m-12 9h12" stroke="#b79973" stroke-width="2"/>
      <rect x="89" y="110" width="13" height="79" rx="6" fill="#c4a57e"/><rect x="64" y="110" width="63" height="13" rx="6" fill="#b79772"/><ellipse cx="94" cy="107" rx="34" ry="10" fill="#e2d3ad"/>
      <ellipse cx="${px}" cy="${py + 5}" rx="49" ry="16" fill="#88a78d"/><ellipse cx="${px}" cy="${py}" rx="49" ry="14" fill="#b2c9a7"/><ellipse cx="${px}" cy="${py}" rx="40" ry="9" fill="#cddcbb"/>
      <path d="M116 48v28" stroke="#a98b67" stroke-width="2"/><circle cx="116" cy="81" r="7" fill="#d6977e"/>
      <path d="M30 155q30-24 57 0v30H30z" fill="#e0c8a5"/><path d="M45 185v-14a12 12 0 0 1 24 0v14" fill="#9b7e61"/></svg>`;
    }
    if (kind === 'bed') return `<svg viewBox="0 0 156 98" aria-hidden="true"><ellipse cx="78" cy="84" rx="69" ry="10" fill="#ad916c" opacity=".16"/>
      <path d="M11 48q0-35 66-35t68 35l-8 32H21z" fill="#ad866e"/><ellipse cx="78" cy="47" rx="66" ry="28" fill="#d7b097"/>
      <ellipse cx="78" cy="49" rx="51" ry="19" fill="#f0d8c3"/><path d="M38 48q39-22 79 0" fill="none" stroke="#dfbdae" stroke-width="5"/></svg>`;
    if (kind === 'plant') return `<svg viewBox="0 0 66 108" aria-hidden="true"><ellipse cx="33" cy="101" rx="27" ry="6" fill="#9d8d6a" opacity=".18"/>
      <path d="M17 69h34l-5 29H22z" fill="#bd9179"/><path d="M33 74V19" stroke="#7a916d" stroke-width="4"/>
      <path d="M32 56Q0 52 7 25q33 3 25 31m3-17Q59 0 64 25 61 47 35 49M31 25Q18-4 30 2q20 7 8 29" fill="#8eaa83"/><path d="M17 69h34" stroke="#d5b39a" stroke-width="7"/></svg>`;
    return `<svg viewBox="0 0 180 105" aria-hidden="true"><ellipse cx="90" cy="93" rx="69" ry="9" fill="#927653" opacity=".13"/>
      <path d="m49 42-6 45m88-45 6 45" stroke="#a4805d" stroke-width="9" stroke-linecap="round"/>
      <ellipse cx="90" cy="40" rx="78" ry="29" fill="#a78362"/><ellipse cx="90" cy="33" rx="78" ry="27" fill="#dfbd8c"/><ellipse cx="90" cy="30" rx="71" ry="22" fill="#ead0a5"/>
      <ellipse cx="68" cy="30" rx="16" ry="6" fill="#c49d75"/><path d="M57 15h20v13q-10 13-20 0z" fill="#f9f3dd"/><path d="M78 17q16 0 0 10" fill="none" stroke="#f9f3dd" stroke-width="4"/>
      <ellipse cx="113" cy="37" rx="17" ry="6" fill="#c49d75"/><path d="m101 34 9-17 17 17z" fill="#a37659"/><path d="m105 32 6-11 12 11z" fill="#f7dfb3"/></svg>`;
  }

  function createScene(host, options) {
    const camera = cafe.camera.createCamera();
    const viewport = element('div', 'cafe-viewport');
    viewport.setAttribute('aria-label', '猫咖活动场景，可移动视野和缩放');
    const worldNode = element('div', 'cafe-world');
    worldNode.innerHTML = '<div class="cafe-wall"></div><div class="cafe-floor"></div><div class="cafe-floor-rug"></div><div class="cafe-wall-sign">THE LITTLE CAT CAFÉ<span>慢慢来，猫咪也是。</span></div><div class="cafe-door">入口</div><div class="cafe-editor-grid"></div>';
    const outline = element('div', 'cafe-placement-outline');
    outline.hidden = true; worldNode.append(outline);
    const empty = element('div', 'cafe-empty');
    empty.append(element('span', '', '☀'), element('strong', '', '阳光和猫窝都准备好了'), element('p', '', '在下方安排猫咪上岗，看看它们的一天。'));
    viewport.append(worldNode, empty);
    const controls = element('div', 'cafe-camera-controls');
    const scaleText = element('span', 'cafe-zoom-label');
    const roomText = element('span', 'cafe-room-label');
    controls.append(button('−', () => zoom(camera.zoom / 1.25), '缩小场景'), scaleText,
      button('＋', () => zoom(camera.zoom * 1.25), '放大场景'),
      button('全景', () => { camera.fit(); paintCamera(); }), button('入口', () => { camera.reset(); paintCamera(); }), roomText);
    const editPanel = element('div', 'cafe-edit-panel');
    const selectedLabel = element('strong', 'cafe-selected-label', '点选家具后可移动、旋转或收回');
    const rotateButton = button('旋转 90°', rotateSelected);
    const recallButton = button('收回家具', recallSelected);
    const deselectButton = button('取消选择', () => { selected = null; current.onPlacement(null); showSelection(); });
    const actions = element('div', 'cafe-edit-actions');
    actions.append(selectedLabel, rotateButton, recallButton, deselectButton);
    const feedback = element('div', 'cafe-placement-feedback', '拖动家具，或点选家具后点击目标位置。窗台沿后墙摆放。');
    feedback.setAttribute('role', 'status');
    const palette = element('div', 'cafe-furniture-palette');
    editPanel.append(actions, feedback, palette);
    const footer = element('div', 'cafe-scene-caption', '单指拖动视野 · 双指缩放 · 点击猫咪可撤下');
    const activity = element('div', 'cafe-activity');
    activity.setAttribute('aria-label', '猫咪当前活动');
    const slots = element('div', 'cafe-shift-slots');
    slots.setAttribute('aria-label', '猫咖营业阵容');
    host.classList.add('cafe-live-room');
    host.replaceChildren(controls, viewport, editPanel, footer, activity, slots);

    const fixtures = new Map();
    const visuals = new Map();
    const pointers = new Map();
    let current = options;
    let world, simulation;
    let selected = null;
    let gesture = null;
    let pinch = null;
    let placementGhost = null;
    let ignoreClickUntil = 0;
    let frame = null, lastTime = 0, inView = true, hovered = false, focused = false;
    let pauseForClick = false, slotsKey = '', activityKey = '', paletteKey = '';
    const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

    function localPoint(event) {
      const rect = viewport.getBoundingClientRect();
      return { x: event.clientX - rect.left, y: event.clientY - rect.top };
    }
    function hint(message, invalid = false) {
      feedback.textContent = message; feedback.classList.toggle('invalid', invalid);
    }
    function currentLayout() { return cafe.layout.hydrate(current.editing ? current.layout : current.savedLayout); }
    function applyFixture(node, fixture) {
      node.style.left = `${fixture.x}px`; node.style.top = `${fixture.y}px`;
      node.style.width = `${fixture.width}px`; node.style.height = `${fixture.height}px`;
      node.style.zIndex = String(fixture.kind === 'bed' ? Math.round(fixture.depth - 60) : Math.round(fixture.depth));
      node.style.setProperty('--furniture-facing', fixture.rotation >= 180 ? -1 : 1);
      node.dataset.rotation = String(fixture.rotation);
    }
    function showOutline(item, valid = true) {
      if (!current.editing || !item) { outline.hidden = true; return; }
      const fixture = cafe.layout.fixture(item);
      if (!fixture) { outline.hidden = true; return; }
      const rect = fixture.obstacle;
      outline.hidden = false;
      outline.style.cssText = `left:${rect.x}px;top:${rect.y}px;width:${rect.width}px;height:${rect.height}px;z-index:2000`;
      outline.classList.toggle('invalid', !valid);
    }
    function showSelection() {
      const item = currentLayout().items.find(item => item.id === selected);
      if (!item) selected = null;
      const def = item && cafe.layout.definitions[item.type];
      selectedLabel.textContent = item ? `${def?.name || item.type} · 朝向 ${item.rotation}°` :
        current.placement ? `待摆放：${current.catalog[current.placement]?.name || ''}，点击场景选择位置` : '点选家具后可移动、旋转或收回';
      rotateButton.disabled = !item || !!def?.wall;
      recallButton.disabled = !item;
      deselectButton.disabled = !item && !current.placement;
      fixtures.forEach((entry, id) => entry.node.classList.toggle('selected', current.editing && id === selected));
      if (!gesture || gesture.kind !== 'placement' && (gesture.kind !== 'item' || !gesture.moved)) showOutline(item);
    }
    function commit(result) {
      if (!result.valid) { hint(result.message, true); restorePreview(); return false; }
      current.onLayoutChange(result.layout);
      hint('位置已调整，点击“保存布局”后正式生效。');
      return true;
    }
    function rotateSelected() {
      const item = currentLayout().items.find(item => item.id === selected);
      if (item) commit(cafe.layout.move(currentLayout(), item.id, item, current.level, item.rotation + 90));
    }
    function recallSelected() {
      const layout = currentLayout();
      layout.items = layout.items.filter(item => item.id !== selected);
      selected = null; current.onLayoutChange(layout); hint('已放回库存，保存布局后生效。');
    }
    function restorePreview() {
      placementGhost?.remove(); placementGhost = null;
      world.fixtures.forEach(fixture => {
        const entry = fixtures.get(fixture.id);
        if (entry) { applyFixture(entry.node, fixture); if (entry.rim) { applyFixture(entry.rim, fixture); entry.rim.style.zIndex = String(Math.round(fixture.depth)); } }
      });
      showSelection();
    }
    function previewNew(point) {
      const type = current.placement;
      if (!type) return;
      const item = { id: 'placement-preview', type, x: cafe.layout.snap(point.x),
        y: cafe.layout.definitions[type]?.wall ? world.wallY : cafe.layout.snap(point.y), rotation: 0 };
      const fixture = cafe.layout.fixture(item);
      if (!fixture) return;
      if (!placementGhost) {
        placementGhost = element('div', `cafe-fixture cafe-fixture-${fixture.kind} cafe-ghost`);
        placementGhost.innerHTML = fixtureSprite(fixture.kind, fixture); worldNode.append(placementGhost);
      }
      applyFixture(placementGhost, fixture);
      const layout = currentLayout(); layout.items.push(item);
      const result = cafe.layout.validate(layout, current.level, false);
      showOutline(item, result.valid); hint(result.message, !result.valid);
    }
    function paintCamera() {
      worldNode.style.transform = `translate(${camera.x}px, ${camera.y}px) scale(${camera.scale})`;
      viewport.style.setProperty('--cafe-scale', camera.scale);
      scaleText.textContent = `${Math.round(camera.zoom * 100)}%`;
      fixtures.forEach((entry, id) => {
        const fixture = entry.fixture;
        if (fixture) entry.node.hidden = !camera.visible(fixture.anchor, fixture.height) && id !== selected;
        if (entry.rim) entry.rim.hidden = entry.node.hidden;
      });
      if (simulation) draw();
    }
    function zoom(value) { camera.zoomAt(value); paintCamera(); }

    function updateFixtures() {
      const ids = new Set(world.fixtures.map(item => item.id));
      fixtures.forEach((entry, id) => {
        if (ids.has(id)) return;
        entry.node.remove(); entry.rim?.remove(); fixtures.delete(id);
      });
      world.fixtures.forEach(fixture => {
        let entry = fixtures.get(fixture.id);
        if (!entry) {
          const node = element('button', `cafe-fixture cafe-fixture-${fixture.kind}`);
          node.type = 'button'; node.dataset.furnitureId = fixture.id;
          node.innerHTML = fixtureSprite(fixture.kind, fixture);
          node.addEventListener('click', event => {
            if (current.editing && event.detail === 0) { selected = fixture.id; current.onPlacement(null); showSelection(); }
          });
          worldNode.append(node);
          entry = { node, rim: null, rotation: fixture.rotation }; fixtures.set(fixture.id, entry);
          if (fixture.kind === 'bed') {
            entry.rim = element('div', 'cafe-bed-rim');
            entry.rim.innerHTML = '<svg viewBox="0 0 156 98" aria-hidden="true"><path d="M12 49q66 43 132 0l-7 31q-60 25-116 0z" fill="#bf9479"/><path d="M15 55q64 34 126 0" fill="none" stroke="#dfbaa1" stroke-width="6" stroke-linecap="round"/></svg>';
            worldNode.append(entry.rim);
          }
        }
        entry.node.setAttribute('aria-label', `${fixture.name}，朝向 ${fixture.rotation} 度${current.editing ? '，选择并移动家具' : ''}`);
        if (entry.rotation !== fixture.rotation) {
          entry.rotation = fixture.rotation; entry.node.innerHTML = fixtureSprite(fixture.kind, fixture);
        }
        entry.fixture = fixture;
        entry.node.tabIndex = current.editing ? 0 : -1;
        applyFixture(entry.node, fixture);
        if (entry.rim) {
          applyFixture(entry.rim, fixture);
          entry.rim.style.zIndex = String(Math.round(fixture.depth));
        }
      });
    }
    function makeActor(actor) {
      const node = element('button', 'cafe-actor');
      node.type = 'button'; node.dataset.catId = String(actor.id);
      const body = element('span', 'cafe-actor-body'); body.innerHTML = catSprite(actor.cat);
      const name = element('span', 'cafe-actor-name', actor.cat.name);
      node.append(body, name, element('span', 'cafe-actor-sleep', 'z z'));
      const shadow = element('span', 'cafe-actor-shadow');
      node.addEventListener('pointerenter', event => { if (event.pointerType === 'mouse') { hovered = true; schedule(); } });
      node.addEventListener('pointerleave', () => { hovered = false; schedule(); });
      node.addEventListener('focus', () => { focused = true; schedule(); });
      node.addEventListener('blur', () => { focused = false; schedule(); });
      node.addEventListener('click', () => {
        if (current.editing || Date.now() < ignoreClickUntil) return;
        pauseForClick = true; schedule(); current.onCatClick(actor.id);
      });
      worldNode.append(shadow, node);
      visuals.set(actor.id, { node, body, name, shadow, coat: actor.cat.color });
    }
    function draw() {
      simulation.actors.forEach(actor => {
        const visual = visuals.get(actor.id);
        const visible = camera.visible({ x: actor.x, y: actor.y - actor.height });
        visual.node.hidden = current.editing || !visible;
        visual.shadow.hidden = current.editing || !visible;
        if (!visible) return;
        visual.node.style.transform = `translate(${actor.x}px, ${actor.y - actor.height}px) translate(-50%, -100%)`;
        visual.node.style.zIndex = String(Math.round(actor.target && actor.height > 0
          ? actor.target.depth + (actor.target.kind === 'bed' ? -1 : 1) : actor.y));
        const stateKey = `${actor.state}:${actor.cat.name}:${actor.label}`;
        if (visual.stateKey !== stateKey) {
          visual.stateKey = stateKey; visual.node.dataset.state = actor.state; visual.node.dataset.activity = actor.label;
          visual.node.setAttribute('aria-label', `${actor.cat.name}，${actor.label}，点击查看营业操作`);
        }
        visual.body.style.setProperty('--cat-facing', cafe.behavior.spriteScale(actor.facing));
        visual.node.dataset.facing = String(actor.facing);
        visual.shadow.style.transform = `translate(${actor.x}px, ${actor.y}px) scale(${Math.max(.45, 1 - actor.height / 280)})`;
      });
      const key = [...simulation.actors.values()].map(actor => `${actor.id}:${actor.cat.name}:${actor.label}`).join('|');
      if (key !== activityKey) {
        activityKey = key;
        activity.replaceChildren(...[...simulation.actors.values()].map(actor => {
          const chip = element('span', 'cafe-activity-chip');
          chip.append(element('strong', '', actor.cat.name), element('span', '', actor.label)); return chip;
        }));
      }
    }
    function allowed() {
      return !current.editing && !current.paused && !pauseForClick && !hovered && !focused && pointers.size === 0 &&
        !document.hidden && inView && !reducedMotion.matches && simulation.actors.size > 0;
    }
    function animate(now) {
      frame = null;
      if (!allowed()) { lastTime = 0; return; }
      simulation.step(lastTime ? (now - lastTime) / 1000 : 0); lastTime = now; draw();
      frame = requestAnimationFrame(animate);
    }
    function schedule() {
      if (!allowed()) {
        if (frame !== null) cancelAnimationFrame(frame);
        frame = null; lastTime = 0;
      } else if (frame === null) frame = requestAnimationFrame(animate);
    }
    function update(options) {
      const wasEditing = current.editing;
      current = options; pauseForClick = !!current.paused;
      if (wasEditing !== current.editing) {
        pointers.clear(); gesture = null; pinch = null;
        placementGhost?.remove(); placementGhost = null;
      }
      const nextWorld = cafe.sceneData.createWorld(current.editing ? current.layout : current.savedLayout, current.catalog, current.level);
      if (!world || world.key !== nextWorld.key) {
        world = nextWorld;
        const nav = cafe.navigation.createNavigation(world.bounds, world.obstacles);
        if (simulation) simulation.updateWorld(world, nav);
        else simulation = cafe.behavior.createSimulation(world, nav);
        worldNode.style.width = `${world.width}px`; worldNode.style.height = `${world.height}px`;
        camera.setWorld(world.width, world.height); updateFixtures();
      }
      host.classList.toggle('cafe-is-editing', current.editing);
      worldNode.classList.toggle('editing', current.editing);
      if (wasEditing !== current.editing) updateFixtures();
      simulation.syncCats(current.cats);
      visuals.forEach((visual, id) => {
        if (simulation.actors.has(id)) return;
        if (document.activeElement === visual.node) focused = false;
        if (visual.node.matches(':hover')) hovered = false;
        visual.node.remove(); visual.shadow.remove(); visuals.delete(id);
      });
      simulation.actors.forEach(actor => {
        if (!visuals.has(actor.id)) makeActor(actor);
        const visual = visuals.get(actor.id);
        visual.name.textContent = actor.cat.name;
        if (visual.coat !== actor.cat.color) { visual.body.innerHTML = catSprite(actor.cat); visual.coat = actor.cat.color; }
      });
      empty.hidden = current.cats.length > 0 || current.editing;
      editPanel.hidden = !current.editing; activity.hidden = current.editing; slots.hidden = current.editing;
      roomText.textContent = `Lv.${current.level} · ${world.width} × ${world.height}`;
      const nextPaletteKey = JSON.stringify([current.placement, Object.keys(current.catalog)
        .filter(key => current.catalog[key].tag === '猫咖').map(key => [key, current.unplaced(key)])]);
      if (nextPaletteKey !== paletteKey) {
        paletteKey = nextPaletteKey;
        palette.replaceChildren(...Object.entries(current.catalog).filter(([, item]) => item.tag === '猫咖').map(([key, item]) => {
          const count = current.unplaced(key);
          const node = button(`${item.emoji} ${item.name} ×${count}`, () => {
            selected = null; current.onPlacement(current.placement === key ? null : key);
            hint('点击场景选择摆放位置；绿色表示可用，红色表示需要调整。');
            if (current.placement) viewport.scrollIntoView({ block: 'center', behavior: 'auto' });
          });
          node.disabled = count <= 0; node.classList.toggle('active', current.placement === key);
          return node;
        }));
      }
      const nextSlotsKey = JSON.stringify([current.slots, current.cats.map(cat => [cat.id, cat.name])]);
      if (nextSlotsKey !== slotsKey) {
        slotsKey = nextSlotsKey;
        slots.replaceChildren(...Array.from({ length: current.slots }, (_, i) => {
          const cat = current.cats[i];
          const node = element('button', `cafe-shift-slot${cat ? ' filled' : ''}`);
          node.type = 'button'; node.append(element('span', '', cat ? '🐾' : '＋'), element('span', '', cat ? cat.name : '安排猫咪'));
          node.setAttribute('aria-label', cat ? `${cat.name}的营业位，查看撤下操作` : `空营业位 ${i + 1}，选择上岗猫咪`);
          node.addEventListener('click', () => cat ? current.onCatClick(cat.id) : current.onAssign()); return node;
        }));
      }
      if (!current.editing) { selected = null; outline.hidden = true; }
      showSelection(); paintCamera(); schedule();
    }

    function pointerDown(event) {
      if (event.button !== 0 && event.pointerType === 'mouse') return;
      const point = localPoint(event);
      pointers.set(event.pointerId, point);
      if (pointers.size >= 2) {
        const [a, b] = [...pointers.values()];
        restorePreview(); gesture = null;
        pinch = { distance: Math.hypot(a.x - b.x, a.y - b.y), zoom: camera.zoom,
          center: { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 } };
        ignoreClickUntil = Date.now() + 500;
        pointers.forEach((_, id) => viewport.setPointerCapture(id));
        event.preventDefault(); schedule(); return;
      }
      const furniture = event.target.closest('[data-furniture-id]');
      const hit = furniture?.getBoundingClientRect();
      // Touch browsers may retarget a tap on nearby floor to a small button.
      // Placement owns the gesture, and selection requires an actual visual hit.
      const visualHit = hit && event.clientX >= hit.left && event.clientX <= hit.right &&
        event.clientY >= hit.top && event.clientY <= hit.bottom;
      const item = current.editing && !current.placement && furniture && visualHit &&
        currentLayout().items.find(item => item.id === furniture.dataset.furnitureId);
      if (item) {
        selected = item.id; current.onPlacement(null);
        const at = camera.toWorld(point);
        gesture = { kind: 'item', item: { ...item }, start: point, last: point,
          offset: { x: at.x - item.x, y: at.y - item.y }, moved: false };
        showSelection();
      } else {
        gesture = { kind: current.editing && current.placement ? 'placement' : 'pan', start: point, last: point, moved: false };
        if (gesture.kind === 'placement') previewNew(camera.toWorld(point));
      }
      if (!event.target.closest('.cafe-actor') || current.editing) viewport.setPointerCapture(event.pointerId);
      schedule();
    }
    function pointerMove(event) {
      if (!pointers.has(event.pointerId)) return;
      const point = localPoint(event); pointers.set(event.pointerId, point);
      if (pinch && pointers.size >= 2) {
        const [a, b] = [...pointers.values()];
        const center = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
        const distance = Math.hypot(a.x - b.x, a.y - b.y);
        camera.zoomAt(pinch.zoom * distance / Math.max(1, pinch.distance), center);
        camera.pan(center.x - pinch.center.x, center.y - pinch.center.y); pinch.center = center;
        paintCamera(); event.preventDefault(); return;
      }
      if (!gesture || pinch) return;
      if (Math.hypot(point.x - gesture.start.x, point.y - gesture.start.y) > 5) gesture.moved = true;
      if (gesture.kind === 'item' && gesture.moved) {
        const at = camera.toWorld(point);
        const item = { ...gesture.item, x: cafe.layout.snap(at.x - gesture.offset.x),
          y: cafe.layout.definitions[gesture.item.type]?.wall ? world.wallY : cafe.layout.snap(at.y - gesture.offset.y) };
        gesture.preview = item;
        const layout = currentLayout(); layout.items = layout.items.map(value => value.id === item.id ? item : value);
        const result = cafe.layout.validate(layout, current.level, false);
        const fixture = cafe.layout.fixture(item);
        const entry = fixtures.get(item.id);
        applyFixture(entry.node, fixture);
        if (entry.rim) { applyFixture(entry.rim, fixture); entry.rim.style.zIndex = String(Math.round(fixture.depth)); }
        showOutline(item, result.valid);
        hint(result.valid ? '松手放下家具，保存后生效。' : result.message, !result.valid);
      } else if (gesture.kind === 'placement') {
        previewNew(camera.toWorld(point));
      } else if (gesture.kind === 'pan' && gesture.moved) {
        if (document.activeElement?.classList.contains('cafe-actor')) document.activeElement.blur();
        camera.pan(point.x - gesture.last.x, point.y - gesture.last.y); paintCamera();
      }
      gesture.last = point;
      if (gesture.moved) { ignoreClickUntil = Date.now() + 500; event.preventDefault(); }
    }
    function pointerUp(event) {
      if (!pointers.has(event.pointerId)) return;
      const point = localPoint(event); pointers.delete(event.pointerId);
      if (pinch) {
        ignoreClickUntil = Date.now() + 500;
        if (!pointers.size) { pinch = null; gesture = null; }
      } else if (gesture) {
        const action = gesture; gesture = null;
        if (action.kind === 'item' && action.moved && action.preview) {
          commit(cafe.layout.move(currentLayout(), action.item.id, action.preview, current.level));
        } else if ((action.kind === 'placement' || action.kind === 'pan' && !action.moved) && current.editing) {
          const at = camera.toWorld(point);
          if (current.placement) {
            placementGhost?.remove(); placementGhost = null;
            if (current.unplaced(current.placement) <= 0) hint('库存不足，请先去用品商店购买。', true);
            else {
              const result = cafe.layout.add(currentLayout(), current.placement, at, current.level);
              if (commit(result)) { selected = result.id; current.onPlacement(null); showSelection(); }
            }
          } else if (selected) commit(cafe.layout.move(currentLayout(), selected, at, current.level));
        }
      }
      if (viewport.hasPointerCapture(event.pointerId)) viewport.releasePointerCapture(event.pointerId);
      schedule();
    }
    function pointerCancel(event) {
      pointers.delete(event.pointerId); gesture = null; pinch = null; restorePreview(); schedule();
    }
    function releaseOutside(event) {
      if (pointers.has(event.pointerId)) pointerCancel(event);
    }
    function windowBlur() {
      pointers.clear(); gesture = null; pinch = null; hovered = false;
      restorePreview(); schedule();
    }
    function wheel(event) {
      const point = localPoint(event);
      if (event.ctrlKey) { camera.zoomAt(camera.zoom * Math.exp(-event.deltaY * .005), point); event.preventDefault(); }
      else if (world.width * camera.scale > viewport.clientWidth + 1 || world.height * camera.scale > viewport.clientHeight + 1) {
        camera.pan(-event.deltaX, -event.deltaY); event.preventDefault();
      } else return;
      paintCamera();
    }
    function keyboard(event) {
      if (!current.editing || !selected) return;
      const item = currentLayout().items.find(item => item.id === selected);
      if (!item) return;
      const offsets = { ArrowLeft: [-20, 0], ArrowRight: [20, 0], ArrowUp: [0, -20], ArrowDown: [0, 20] };
      if (offsets[event.key]) {
        event.preventDefault(); const [dx, dy] = offsets[event.key];
        commit(cafe.layout.move(currentLayout(), item.id, { x: item.x + dx, y: item.y + dy }, current.level));
      } else if (event.key.toLowerCase() === 'r' && !cafe.layout.definitions[item.type]?.wall) { event.preventDefault(); rotateSelected(); }
      else if (event.key === 'Delete') { event.preventDefault(); recallSelected(); }
      else if (event.key === 'Escape') { selected = null; current.onPlacement(null); showSelection(); }
    }
    viewport.addEventListener('pointerdown', pointerDown);
    viewport.addEventListener('pointermove', pointerMove);
    viewport.addEventListener('pointerup', pointerUp);
    viewport.addEventListener('pointercancel', pointerCancel);
    viewport.addEventListener('lostpointercapture', releaseOutside);
    viewport.addEventListener('wheel', wheel, { passive: false });
    worldNode.addEventListener('keydown', keyboard);
    window.addEventListener('pointerup', releaseOutside);
    window.addEventListener('pointercancel', releaseOutside);
    window.addEventListener('blur', windowBlur);
    const resize = new ResizeObserver(entries => {
      const rect = entries[0].contentRect;
      if (rect.width && rect.height) { camera.setViewport(rect.width, rect.height); paintCamera(); }
    });
    resize.observe(viewport);
    const visible = new IntersectionObserver(entries => { inView = entries[0].isIntersecting; schedule(); });
    visible.observe(viewport);
    const visibilityChanged = () => {
      if (document.hidden) { pointers.clear(); gesture = null; pinch = null; }
      schedule();
    };
    document.addEventListener('visibilitychange', visibilityChanged);
    reducedMotion.addEventListener('change', visibilityChanged);
    update(options);
    return { update, destroy() {
      if (frame !== null) cancelAnimationFrame(frame);
      resize.disconnect(); visible.disconnect();
      document.removeEventListener('visibilitychange', visibilityChanged);
      reducedMotion.removeEventListener('change', visibilityChanged);
      window.removeEventListener('pointerup', releaseOutside);
      window.removeEventListener('pointercancel', releaseOutside);
      window.removeEventListener('blur', windowBlur);
      host.replaceChildren();
    } };
  }
  cafe.scene = { render(host, options) {
    let entry = instances.get(host);
    if (entry && entry.session !== options.session) { entry.scene.destroy(); instances.delete(host); entry = null; }
    if (!entry) { entry = { session: options.session, scene: createScene(host, options) }; instances.set(host, entry); }
    else entry.scene.update(options);
  } };
})(window);
