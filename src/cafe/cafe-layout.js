(function (root, factory) {
  const navigation = typeof module === 'object' && module.exports
    ? require('./cafe-navigation') : root.CatCafe.navigation;
  const api = factory(navigation);
  if (typeof module === 'object' && module.exports) module.exports = api;
  else (root.CatCafe = root.CatCafe || {}).layout = api;
})(globalThis, function (navigation) {
  'use strict';
  const VERSION = 2;
  const SNAP = 20;
  const definitions = {
    display: { kind: 'table', name: '咖啡桌', width: 132, depth: 64, visualWidth: 174, visualHeight: 105,
      approach: { x: 0, y: 62 }, perch: { x: 0, y: 62, height: 0 }, action: 'sniffing', label: '闻闻咖啡的香气', duration: [3, 6] },
    cafeTower: { kind: 'tower', name: '猫咖猫爬架', width: 96, depth: 80, visualWidth: 140, visualHeight: 211,
      approach: { x: -84, y: 65 }, perch: { x: 0, y: 20, height: 154 }, action: 'perching', label: '在猫爬架上发呆', duration: [5, 10] },
    cafeBed: { kind: 'bed', name: '猫咖软窝', width: 118, depth: 68, visualWidth: 156, visualHeight: 98,
      approach: { x: 90, y: 50 }, perch: { x: 0, y: 10, height: 12 }, action: 'sleeping', label: '窝在猫窝里小憩', duration: [11, 19] },
    cafeWindow: { kind: 'window', name: '阳光窗台', width: 180, depth: 28, visualWidth: 210, visualHeight: 184, wall: true,
      approach: { x: 0, y: 62 }, perch: { x: 0, y: 30, height: 36 }, action: 'watching', label: '趴在窗边看风景', duration: [9, 15] },
    cafePlant: { kind: 'plant', name: '绿植盆栽', width: 52, depth: 44, visualWidth: 66, visualHeight: 108,
      approach: { x: 0, y: 52 }, perch: { x: 0, y: 52, height: 0 }, action: 'sniffing', label: '闻闻绿叶的味道', duration: [3, 6] }
  };
  const catalog = {
    cafeTower: { name: '猫咖猫爬架', emoji: '🪵', cost: 320, desc: '让猫咪攀跳和在高处休息，可自由移动和旋转', tag: '猫咖', size: 1, sceneOnly: true, upgrades: [] },
    cafeBed: { name: '猫咖软窝', emoji: '🧺', cost: 180, desc: '供猫咪钻进去小憩，可自由移动和旋转', tag: '猫咖', size: 1, sceneOnly: true, upgrades: [] },
    cafeWindow: { name: '阳光窗台', emoji: '🪟', cost: 220, desc: '沿后墙摆放，让猫咪跳上窗台看风景', tag: '猫咖', size: 1, sceneOnly: true, upgrades: [] },
    cafePlant: { name: '绿植盆栽', emoji: '🪴', cost: 90, desc: '为猫咖增添绿意，猫咪会走近闻闻叶子', tag: '猫咖', size: 1, sceneOnly: true, upgrades: [] }
  };
  const starterInventory = { cafeTower: 1, cafeBed: 1, cafeWindow: 1 };
  const clone = value => JSON.parse(JSON.stringify(value));
  const snap = value => Math.round(value / SNAP) * SNAP;
  const normalizeRotation = value => ((Math.round((Number(value) || 0) / 90) * 90) % 360 + 360) % 360;

  function dimensions(level = 1) {
    const tier = Math.max(1, Math.min(3, Math.floor(Number(level) || 1)));
    return { width: 800 + (tier - 1) * 320, height: 640 + (tier - 1) * 200,
      bounds: { left: 42, right: 758 + (tier - 1) * 320, top: 270, bottom: 600 + (tier - 1) * 200 },
      wallY: 240, entrance: { x: 70, y: 565 } };
  }

  function hydrate(raw) {
    if (raw && raw.version === VERSION && Array.isArray(raw.items)) {
      const used = new Set();
      const items = raw.items.filter(item => item && typeof item.type === 'string').map((item, index) => {
        let id = typeof item.id === 'string' && item.id ? item.id : `item-${index + 1}`;
        while (used.has(id)) id += '-copy';
        used.add(id);
        return { id, type: item.type, x: Number.isFinite(Number(item.x)) ? Number(item.x) : 400,
          y: Number.isFinite(Number(item.y)) ? Number(item.y) : 400, rotation: normalizeRotation(item.rotation) };
      });
      return { version: VERSION, nextId: Math.max(items.length + 1, Math.floor(Number(raw.nextId) || 1)), items };
    }
    const items = [
      { id: 'starter-window', type: 'cafeWindow', x: 174, y: 240, rotation: 0 },
      { id: 'starter-tower', type: 'cafeTower', x: 690, y: 330, rotation: 0 },
      { id: 'starter-bed', type: 'cafeBed', x: 125, y: 465, rotation: 0 }
    ];
    Object.entries(raw && typeof raw === 'object' ? raw : { 1: 'display' }).forEach(([key, type]) => {
      const index = Number(key);
      if (!Number.isInteger(index) || index < 0 || typeof type !== 'string') return;
      items.push({ id: `legacy-${key}`, type, x: 248 + index % 4 * 88 + 88,
        y: 330 + Math.floor(index / 4) * 110, rotation: 0 });
    });
    return { version: VERSION, nextId: items.length + 1, items };
  }

  function count(layout, type) {
    if (layout?.version === VERSION && Array.isArray(layout.items)) return layout.items.filter(item => item.type === type).length;
    return Object.values(layout || {}).filter(value => value === type).length;
  }

  function rotatePoint(point, rotation) {
    switch (normalizeRotation(rotation)) {
      case 90: return { ...point, x: -point.y, y: point.x };
      case 180: return { ...point, x: -point.x, y: -point.y };
      case 270: return { ...point, x: point.y, y: -point.x };
      default: return { ...point };
    }
  }

  function fixture(item) {
    const def = definitions[item.type];
    if (!def) return null;
    const sideways = item.rotation % 180 !== 0;
    const width = sideways ? def.depth : def.width;
    const depth = sideways ? def.width : def.depth;
    const localApproach = rotatePoint(def.approach, item.rotation);
    const localPerch = rotatePoint(def.perch, item.rotation);
    const approach = { x: item.x + localApproach.x, y: item.y + localApproach.y };
    const perch = { x: item.x + localPerch.x, y: item.y + localPerch.y, height: def.perch.height };
    const visualHeight = Math.max(def.visualHeight + (depth - def.depth) / 2,
      def.kind === 'tower' ? item.y + depth / 2 - (perch.y - perch.height) + 22 : 0);
    return { id: item.id, type: item.type, kind: def.kind, name: def.name, rotation: item.rotation, wall: !!def.wall,
      x: item.x, y: item.y + depth / 2, anchor: { x: item.x, y: item.y },
      width: width + (def.visualWidth - def.width), height: visualHeight,
      depth: item.y + depth / 2,
      obstacle: { x: item.x - width / 2, y: item.y - depth / 2, width, height: depth },
      approach, perch, action: def.action, label: def.label, duration: def.duration };
  }

  function world(raw, level = 1) {
    const layout = hydrate(raw);
    const room = dimensions(level);
    const fixtures = layout.items.map(fixture).filter(Boolean);
    return { ...room, fixtures, obstacles: fixtures.map(item => item.obstacle),
      key: JSON.stringify([room.width, room.height, layout.items]) };
  }

  function overlaps(a, b, gap = 6) {
    return a.x < b.x + b.width + gap && a.x + a.width + gap > b.x &&
      a.y < b.y + b.height + gap && a.y + a.height + gap > b.y;
  }

  function validate(raw, level = 1, checkPaths = true) {
    const layout = hydrate(raw);
    const room = world(layout, level);
    const errors = [];
    layout.items.forEach(item => {
      if (!definitions[item.type]) errors.push('存在尚未支持的家具，请先收回。');
    });
    for (const item of room.fixtures) {
      const rect = item.obstacle;
      if (item.wall ? item.anchor.y !== room.wallY || item.rotation !== 0 :
          rect.y < room.bounds.top || rect.y + rect.height > room.bounds.bottom) {
        errors.push(item.wall ? `${item.name}需要沿后墙摆放。` : `${item.name}超出地板范围。`);
      }
      if (rect.x < room.bounds.left || rect.x + rect.width > room.bounds.right) errors.push(`${item.name}超出房间边界。`);
      if (Math.abs(item.anchor.x - room.entrance.x) < rect.width / 2 + 32 &&
          Math.abs(item.anchor.y - room.entrance.y) < rect.height / 2 + 32) errors.push('请留出门口的通道。');
    }
    for (let i = 0; i < room.fixtures.length; i += 1) {
      for (let j = i + 1; j < room.fixtures.length; j += 1) {
        if (overlaps(room.fixtures[i].obstacle, room.fixtures[j].obstacle)) {
          errors.push(`${room.fixtures[i].name}与${room.fixtures[j].name}重叠了。`);
        }
      }
    }
    if (!errors.length && checkPaths) {
      const nav = navigation.createNavigation(room.bounds, room.obstacles);
      for (const item of room.fixtures) {
        if (!nav.findPath(room.entrance, item.approach)) {
          errors.push(`${item.name}的互动入口被挡住了，请留出通道。`);
          break;
        }
      }
    }
    return { valid: errors.length === 0, message: errors[0] || '位置可用', errors, room };
  }

  function move(raw, id, point, level, rotation) {
    const layout = hydrate(raw);
    const item = layout.items.find(value => value.id === id);
    if (!item) return { valid: false, message: '家具已不存在。' };
    const def = definitions[item.type];
    item.x = snap(point.x);
    item.y = def?.wall ? dimensions(level).wallY : snap(point.y);
    if (rotation !== undefined) item.rotation = normalizeRotation(rotation);
    const result = validate(layout, level);
    return { ...result, layout };
  }

  function add(raw, type, point, level) {
    const layout = hydrate(raw);
    let id = `item-${layout.nextId++}`;
    while (layout.items.some(item => item.id === id)) id = `item-${layout.nextId++}`;
    layout.items.push({ id, type, x: snap(point.x),
      y: definitions[type]?.wall ? dimensions(level).wallY : snap(point.y), rotation: 0 });
    return { ...validate(layout, level), layout, id };
  }

  return { VERSION, SNAP, definitions, catalog, starterInventory, clone, snap, dimensions, hydrate, count,
    fixture, world, validate, move, add, normalizeRotation, rotatePoint };
});
