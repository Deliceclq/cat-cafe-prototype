const test = require('node:test');
const assert = require('node:assert/strict');
const { createNavigation } = require('../src/cafe/cafe-navigation');
const { createWorld } = require('../src/cafe/cafe-scene-data');
const { createSimulation } = require('../src/cafe/cafe-behavior');

const catalog = { display: { name: '咖啡桌', size: 2 } };
const makeCat = (id, personality = '活泼') => ({ id, name: `猫${id}`, personality, mood: 80 });
function seeded(seed) {
  return () => { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed / 4294967296; };
}
function create(layout, seed = 7) {
  const world = createWorld(layout, catalog);
  const nav = createNavigation(world.bounds, world.obstacles);
  return { world, nav, sim: createSimulation(world, nav, seeded(seed)) };
}

test('walk paths route around furniture with clearance for the cat body', () => {
  const nav = createNavigation({ left: 0, right: 300, top: 0, bottom: 200 },
    [{ x: 120, y: 40, width: 60, height: 120 }], 10, 10);
  const start = { x: 20, y: 100 };
  const end = { x: 280, y: 100 };
  assert.equal(nav.segmentClear(start, end), false);
  const path = nav.findPath(start, end);
  assert.ok(path && path.length > 1);
  let previous = start;
  path.forEach(point => { assert.ok(nav.segmentClear(previous, point)); previous = point; });
  assert.deepEqual(path[path.length - 1], end);
});

test('a target across a sealed wall is unreachable', () => {
  const nav = createNavigation({ left: 0, right: 200, top: 0, bottom: 200 },
    [{ x: 95, y: 0, width: 10, height: 200 }], 5, 10);
  assert.equal(nav.findPath({ x: 20, y: 100 }, { x: 180, y: 100 }), null);
});

test('all built-in interactions remain reachable even with the table grid filled', () => {
  for (const layout of [{}, { 1: 'display' }, { 0: 'display', 2: 'display', 4: 'display', 6: 'display', 8: 'display', 10: 'display' }]) {
    const { world, nav } = create(layout);
    const spawn = nav.nearestFree({ x: 70, y: 530 });
    world.fixtures.slice(0, 3).forEach(fixture => {
      assert.ok(nav.findPath(spawn, fixture.approach), `${fixture.id} must have a path`);
    });
  }
});

test('cats walk, jump, perch, watch and sleep without walking through furniture', () => {
  const { nav, sim } = create({ 1: 'display' });
  sim.syncCats([makeCat(1), makeCat(2, '安静'), makeCat(3, '胆小')]);
  const observed = new Set();
  let airborne = false;
  for (let i = 0; i < 4800; i += 1) {
    const positions = new Map([...sim.actors].map(([id, actor]) => [id, actor.x]));
    sim.step(.05);
    const occupied = new Set();
    sim.actors.forEach(actor => {
      observed.add(actor.state);
      if (actor.state === 'jumping' && actor.height > 30) airborne = true;
      if (actor.state === 'walking' || actor.state === 'idle') assert.ok(nav.isWalkable(actor));
      const dx = actor.x - positions.get(actor.id);
      if (actor.state === 'walking' && Math.abs(dx) > .001) assert.equal(actor.facing, Math.sign(dx));
      if (actor.target) {
        assert.ok(!occupied.has(actor.target.id), 'interaction points must be reserved by one cat');
        occupied.add(actor.target.id);
      }
    });
  }
  ['walking', 'jumping', 'watching', 'perching', 'sleeping', 'sniffing'].forEach(state => {
    assert.ok(observed.has(state), `${state} should occur`);
  });
  assert.ok(airborne);
});

test('periodic cat sync preserves position, state and active reservation', () => {
  const { sim } = create({});
  const cats = [makeCat(1)];
  sim.syncCats(cats);
  for (let i = 0; i < 20; i += 1) sim.step(.05);
  const actor = sim.actors.get(1);
  const before = [actor.x, actor.y, actor.state, actor.target?.id];
  sim.syncCats(cats.map(cat => ({ ...cat, name: '新名字' })));
  assert.equal(sim.actors.get(1), actor);
  assert.deepEqual([actor.x, actor.y, actor.state, actor.target?.id], before);
  assert.equal(actor.cat.name, '新名字');
});

test('removing a working cat releases its target and editing invalidates old paths', () => {
  const { sim } = create({});
  sim.syncCats([makeCat(1), makeCat(2)]);
  for (let i = 0; i < 45; i += 1) sim.step(.05);
  sim.syncCats([makeCat(2)]);
  assert.ok(!sim.actors.has(1));
  assert.ok(![...sim.reservations.values()].includes(1));
  const changed = createWorld({ 4: 'display', 6: 'display' }, catalog);
  const nextNav = createNavigation(changed.bounds, changed.obstacles);
  sim.updateWorld(changed, nextNav);
  assert.equal(sim.reservations.size, 0);
  const actor = sim.actors.get(2);
  assert.equal(actor.state, 'idle');
  assert.equal(actor.height, 0);
  assert.ok(nextNav.isWalkable(actor));
});

test('nine cats keep valid routes and release every reservation when removed', () => {
  const { nav, sim } = create({ 0: 'display', 2: 'display', 4: 'display', 6: 'display', 8: 'display', 10: 'display' });
  sim.syncCats(Array.from({ length: 9 }, (_, index) => makeCat(index + 1)));
  const moved = new Set();
  for (let i = 0; i < 1800; i += 1) {
    sim.step(.05);
    sim.actors.forEach(actor => {
      if (actor.state === 'walking') moved.add(actor.id);
      if (['walking', 'idle'].includes(actor.state)) assert.ok(nav.isWalkable(actor));
    });
  }
  assert.equal(moved.size, 9);
  sim.syncCats([]);
  assert.equal(sim.actors.size, 0);
  assert.equal(sim.reservations.size, 0);
});
