const test = require('node:test');
const assert = require('node:assert/strict');
const layout = require('../src/cafe/cafe-layout');
const { createCamera } = require('../src/cafe/cafe-camera');
const { facingForVelocity, spriteScale } = require('../src/cafe/cafe-behavior');

test('legacy saves migrate once, preserving coffee tables and stable instance IDs', () => {
  const migrated = layout.hydrate({ 1: 'display', 4: 'display' });
  assert.equal(migrated.version, 2);
  assert.equal(layout.count(migrated, 'display'), 2);
  assert.equal(layout.count(migrated, 'cafeTower'), 1);
  assert.deepEqual(layout.hydrate(migrated), migrated);
  assert.equal(new Set(migrated.items.map(item => item.id)).size, migrated.items.length);
  assert.equal(layout.count({ 1: 'bed', 3: 'bed' }, 'bed'), 2);
});

test('initial furniture has reachable entrances', () => {
  const result = layout.validate(layout.hydrate());
  assert.equal(result.valid, true, result.message);
});

test('a movable tower keeps its ID and rotated interaction points after save/load', () => {
  const result = layout.move(layout.hydrate(), 'starter-tower', { x: 600, y: 480 }, 1, 90);
  assert.equal(result.valid, true, result.message);
  const restored = layout.hydrate(JSON.parse(JSON.stringify(result.layout)));
  const tower = layout.world(restored).fixtures.find(item => item.id === 'starter-tower');
  assert.equal(tower.rotation, 90);
  assert.deepEqual(tower.approach, { x: 535, y: 396 });
  assert.deepEqual(tower.perch, { x: 580, y: 480, height: 154 });
});

test('overlap, blocking the entrance and blocking an interaction are rejected', () => {
  const original = layout.hydrate();
  assert.equal(layout.move(original, 'starter-tower', { x: 120, y: 460 }, 1).valid, false);
  const door = layout.add(original, 'cafePlant', { x: 70, y: 565 }, 1);
  assert.equal(door.valid, false);
  assert.match(door.errors.join(' '), /门口/);
  const blocked = layout.add(original, 'cafePlant', { x: 600, y: 400 }, 1);
  assert.equal(blocked.valid, false);
  assert.match(blocked.errors.join(' '), /互动入口/);
  assert.equal(original.items.length, 4, 'failed placement must not mutate saved furniture');
});

test('windows move along the wall and stay attached to it', () => {
  const result = layout.move(layout.hydrate(), 'starter-window', { x: 560, y: 550 }, 1);
  assert.equal(result.valid, true, result.message);
  assert.equal(result.layout.items.find(item => item.id === 'starter-window').y, 240);
  assert.equal(layout.move(result.layout, 'starter-window', { x: 560, y: 240 }, 1, 90).valid, false);
  assert.equal(layout.move(layout.hydrate(), 'starter-window', { x: 400, y: 240 }, 1).valid, false);
});

test('expansion increases usable area without moving existing furniture or imposing a 12-item limit', () => {
  const saved = layout.hydrate();
  const first = layout.world(saved, 1);
  const third = layout.world(saved, 3);
  assert.ok(third.width > first.width && third.height > first.height);
  assert.deepEqual(third.fixtures.map(item => [item.id, item.anchor]), first.fixtures.map(item => [item.id, item.anchor]));
  for (let row = 0; row < 5; row += 1) {
    for (let column = 0; column < 4; column += 1) {
      saved.items.push({ id: `plant-${row}-${column}`, type: 'cafePlant', x: 900 + column * 120, y: 330 + row * 130, rotation: 0 });
    }
  }
  const result = layout.validate(saved, 3);
  assert.equal(result.valid, true, result.message);
  assert.equal(layout.world(saved, 3).fixtures.length, 24);
  assert.equal(layout.validate(saved, 1).valid, false);
});

test('adding multiple copies allocates distinct persisted IDs and recall stays recalled', () => {
  const original = layout.hydrate();
  const result = layout.add(original, 'cafeBed', { x: 420, y: 500 }, 1);
  assert.equal(result.valid, true, result.message);
  assert.equal(layout.count(result.layout, 'cafeBed'), 2);
  assert.equal(new Set(result.layout.items.map(item => item.id)).size, 5);
  const empty = { version: 2, nextId: 6, items: [] };
  assert.deepEqual(layout.hydrate(empty).items, []);
});

test('camera zoom and pan preserve screen/world coordinates, with expansion outside the old viewport', () => {
  const camera = createCamera();
  camera.setViewport(320, 256);
  const point = { x: 400, y: 400 };
  const before = camera.toScreen(point);
  camera.setWorld(1440, 1040);
  assert.deepEqual(camera.toScreen(point), before);
  camera.zoomAt(2, { x: 160, y: 128 });
  camera.pan(-70, -30);
  const screen = camera.toScreen(point);
  const restored = camera.toWorld(screen);
  assert.ok(Math.abs(restored.x - point.x) < .0001 && Math.abs(restored.y - point.y) < .0001);
  camera.fit();
  assert.ok(camera.visible({ x: 1400, y: 1000 }, 0));
  camera.reset();
  assert.equal(camera.zoom, 1);
});

test('the left-facing SVG is mirrored for rightward movement and keeps its direction on vertical paths', () => {
  assert.equal(spriteScale(facingForVelocity(10)), -1);
  assert.equal(spriteScale(facingForVelocity(-10)), 1);
  assert.equal(facingForVelocity(0, -1), -1);
  assert.equal(facingForVelocity(.2, 1), 1);
});
