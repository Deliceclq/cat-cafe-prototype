(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else (root.CatCafe = root.CatCafe || {}).behavior = api;
})(globalThis, function () {
  'use strict';

  function createSimulation(world, navigation, random = Math.random) {
    const actors = new Map();
    const reservations = new Map();
    const range = (min, max) => min + random() * (max - min);
    let elapsed = 0;

    function release(actor) {
      if (actor.target && reservations.get(actor.target.id) === actor.id) reservations.delete(actor.target.id);
      actor.target = null;
      actor.path = [];
    }

    function syncCats(cats) {
      const ids = new Set(cats.map(cat => cat.id));
      actors.forEach((actor, id) => {
        if (ids.has(id)) return;
        release(actor);
        actors.delete(id);
      });
      cats.forEach((cat, index) => {
        if (actors.has(cat.id)) { actors.get(cat.id).cat = cat; return; }
        const spawn = navigation.nearestFree({ x: 68 + index * 64, y: 530 - index % 2 * 30 });
        if (!spawn) return;
        actors.set(cat.id, {
          id: cat.id, cat, x: spawn.x, y: spawn.y, height: 0, facing: 1,
          state: 'idle', wait: .5 + index * .7, path: [], target: null, jump: null,
          cooldowns: new Map(), lastTarget: null, label: '歇一会儿'
        });
      });
    }

    function weight(actor, fixture) {
      let value = 3;
      if (fixture.id === actor.lastTarget) value *= .15;
      if (fixture.kind === 'table') value *= .45;
      if (actor.cat.personality === '活泼' && fixture.kind === 'tower') value *= 3;
      if (actor.cat.personality === '好奇' && fixture.kind === 'table') value *= 3;
      if (['安静', '胆小'].includes(actor.cat.personality) && ['window', 'bed'].includes(fixture.kind)) value *= 2;
      if (Number(actor.cat.mood) < 45 && fixture.kind === 'bed') value *= 2;
      return value;
    }

    function choose(actor) {
      // Sample candidates before pathfinding; a room full of furniture need not
      // run one path search for every item whenever a cat chooses an activity.
      const options = world.fixtures.filter(fixture => !reservations.has(fixture.id) &&
        (actor.cooldowns.get(fixture.id) || 0) <= elapsed)
        .map(fixture => ({ fixture, weight: weight(actor, fixture) }));
      options.push({ fixture: null, weight: 3 });
      let selected = null;
      for (let attempt = 0; attempt < 8 && options.length; attempt += 1) {
        let pick = random() * options.reduce((sum, option) => sum + option.weight, 0);
        const index = options.findIndex(option => { pick -= option.weight; return pick <= 0; });
        const [candidate] = options.splice(index < 0 ? options.length - 1 : index, 1);
        if (!candidate.fixture) break;
        const path = navigation.findPath(actor, candidate.fixture.approach);
        if (path) { selected = { fixture: candidate.fixture, path }; break; }
      }
      for (let attempt = 0; attempt < 6 && navigation.points.length; attempt += 1) {
        if (selected) break;
        const point = navigation.points[Math.floor(random() * navigation.points.length)];
        if (navigation.distance(actor, point) < 80) continue;
        const path = navigation.findPath(actor, point);
        if (path) { selected = { fixture: null, path }; break; }
      }
      if (!selected) { actor.wait = range(1, 3); return; }
      actor.target = selected.fixture;
      actor.path = selected.path;
      actor.state = 'walking';
      actor.label = actor.target ? `走向${actor.target.name}` : '随意散步';
      if (actor.target) reservations.set(actor.target.id, actor.id);
    }

    function startJump(actor, returning = false) {
      const to = returning ? { ...actor.target.approach, height: 0 } : actor.target.perch;
      actor.jump = { from: { x: actor.x, y: actor.y, height: actor.height }, to, progress: 0, returning };
      actor.state = 'jumping';
      actor.label = returning ? '轻轻跳回地面' : `跳上${actor.target.name}`;
      actor.facing = facingForVelocity(to.x - actor.x, actor.facing);
    }

    function arrive(actor) {
      if (!actor.target) {
        actor.state = 'idle'; actor.wait = range(1, 3); actor.label = '歇一会儿';
      } else if (actor.target.perch.height) startJump(actor);
      else {
        actor.state = actor.target.action; actor.wait = range(...actor.target.duration);
        actor.label = actor.target.label;
      }
    }

    function finishInteraction(actor) {
      actor.lastTarget = actor.target.id;
      actor.cooldowns.set(actor.target.id, elapsed + range(8, 16));
      release(actor);
      actor.state = 'idle'; actor.wait = range(.6, 1.8); actor.label = '歇一会儿';
    }

    function step(delta) {
      const dt = Math.max(0, Math.min(.1, Number(delta) || 0));
      elapsed += dt;
      actors.forEach(actor => {
        if (actor.state === 'walking') {
          const previousX = actor.x;
          let budget = dt * (actor.cat.personality === '活泼' ? 92 : 70);
          while (actor.path.length && budget > 0) {
            const to = actor.path[0];
            const remaining = navigation.distance(actor, to);
            if (remaining <= budget) {
              actor.x = to.x; actor.y = to.y; actor.path.shift(); budget -= remaining;
            } else {
              actor.x += (to.x - actor.x) / remaining * budget;
              actor.y += (to.y - actor.y) / remaining * budget;
              budget = 0;
            }
          }
          actor.facing = facingForVelocity(actor.x - previousX, actor.facing);
          if (!actor.path.length) arrive(actor);
        } else if (actor.state === 'jumping') {
          const jump = actor.jump;
          jump.progress = Math.min(1, jump.progress + dt / .85);
          const t = jump.progress;
          actor.x = jump.from.x + (jump.to.x - jump.from.x) * t;
          actor.y = jump.from.y + (jump.to.y - jump.from.y) * t;
          actor.height = jump.from.height + (jump.to.height - jump.from.height) * t + Math.sin(t * Math.PI) * 52;
          if (t >= 1) {
            actor.height = jump.to.height;
            actor.jump = null;
            if (jump.returning) finishInteraction(actor);
            else {
              actor.state = actor.target.action; actor.label = actor.target.label;
              actor.wait = range(...actor.target.duration);
            }
          }
        } else {
          actor.wait -= dt;
          if (actor.wait > 0) return;
          if (actor.target) {
            if (actor.height > 0) startJump(actor, true);
            else finishInteraction(actor);
          } else choose(actor);
        }
      });
    }

    function updateWorld(nextWorld, nextNavigation) {
      if (world.key === nextWorld.key) return;
      world = nextWorld;
      navigation = nextNavigation;
      reservations.clear();
      actors.forEach(actor => {
        const point = navigation.nearestFree(actor.target?.approach || actor);
        release(actor);
        actor.jump = null; actor.height = 0; actor.state = 'idle'; actor.wait = range(.5, 1.5);
        actor.label = '看看新的布置';
        if (point) { actor.x = point.x; actor.y = point.y; }
      });
    }

    return { actors, reservations, syncCats, step, updateWorld };
  }

  // Logical facing is +1 for right; the SVG artwork faces left at scaleX(1).
  function facingForVelocity(dx, previous = 1) { return Math.abs(dx) > .001 ? Math.sign(dx) : previous; }
  function spriteScale(facing) { return facing < 0 ? 1 : -1; }
  return { createSimulation, facingForVelocity, spriteScale };
});
