(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else (root.CatCafe = root.CatCafe || {}).navigation = api;
})(globalThis, function () {
  'use strict';

  const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

  function createNavigation(bounds, obstacles, radius = 14, step = 20) {
    const walls = obstacles.map(rect => ({
      x: rect.x - radius, y: rect.y - radius,
      width: rect.width + radius * 2, height: rect.height + radius * 2
    }));
    const inside = (point, rect) => point.x >= rect.x && point.x <= rect.x + rect.width &&
      point.y >= rect.y && point.y <= rect.y + rect.height;
    const isWalkable = point => point.x >= bounds.left && point.x <= bounds.right &&
      point.y >= bounds.top && point.y <= bounds.bottom && !walls.some(rect => inside(point, rect));

    function segmentClear(a, b) {
      if (!isWalkable(a) || !isWalkable(b)) return false;
      return !walls.some(rect => {
        let low = 0;
        let high = 1;
        for (const [origin, delta, min, max] of [
          [a.x, b.x - a.x, rect.x, rect.x + rect.width],
          [a.y, b.y - a.y, rect.y, rect.y + rect.height]
        ]) {
          if (Math.abs(delta) < .0001) {
            if (origin < min || origin > max) return false;
          } else {
            const first = (min - origin) / delta;
            const last = (max - origin) / delta;
            low = Math.max(low, Math.min(first, last));
            high = Math.min(high, Math.max(first, last));
            if (low > high) return false;
          }
        }
        return low <= high;
      });
    }

    const columns = Math.floor((bounds.right - bounds.left) / step) + 1;
    const rows = Math.floor((bounds.bottom - bounds.top) / step) + 1;
    const nodes = Array.from({ length: columns * rows }, (_, index) => ({
      x: bounds.left + (index % columns) * step,
      y: bounds.top + Math.floor(index / columns) * step,
      index
    }));
    const free = nodes.filter(isWalkable);
    const freeIndexes = new Set(free.map(point => point.index));

    function nearestFree(point) {
      return free.reduce((best, next) => !best || distance(point, next) < distance(point, best) ? next : best, null);
    }

    function nearestVisible(point) {
      const col = Math.round((point.x - bounds.left) / step);
      const row = Math.round((point.y - bounds.top) / step);
      for (let radius = 0; radius <= Math.max(columns, rows); radius += 1) {
        const candidates = [];
        for (let y = Math.max(0, row - radius); y <= Math.min(rows - 1, row + radius); y += 1) {
          for (let x = Math.max(0, col - radius); x <= Math.min(columns - 1, col + radius); x += 1) {
            if (radius && Math.abs(x - col) !== radius && Math.abs(y - row) !== radius) continue;
            const node = nodes[y * columns + x];
            if (freeIndexes.has(node.index) && segmentClear(point, node)) candidates.push(node);
          }
        }
        if (candidates.length) return candidates.sort((a, b) => distance(point, a) - distance(point, b))[0];
      }
      return null;
    }

    function findPath(start, end) {
      if (!isWalkable(start) || !isWalkable(end)) return null;
      if (segmentClear(start, end)) return [{ x: end.x, y: end.y }];
      const from = nearestVisible(start);
      const to = nearestVisible(end);
      if (!from || !to) return null;
      // A* only explores the part of an expanded room needed for this route.
      const open = [];
      function push(entry) {
        open.push(entry);
        let index = open.length - 1;
        while (index) {
          const parent = Math.floor((index - 1) / 2);
          if (open[parent].score <= entry.score) break;
          open[index] = open[parent]; index = parent;
        }
        open[index] = entry;
      }
      function pop() {
        const first = open[0];
        const last = open.pop();
        if (open.length) {
          let index = 0;
          while (index * 2 + 1 < open.length) {
            let child = index * 2 + 1;
            if (child + 1 < open.length && open[child + 1].score < open[child].score) child += 1;
            if (last.score <= open[child].score) break;
            open[index] = open[child]; index = child;
          }
          open[index] = last;
        }
        return first;
      }
      const heuristic = index => (Math.abs(index % columns - to.index % columns) +
        Math.abs(Math.floor(index / columns) - Math.floor(to.index / columns))) * step;
      push({ index: from.index, score: heuristic(from.index) });
      const cost = new Map([[from.index, 0]]);
      const previous = new Map([[from.index, null]]);
      const closed = new Set();
      while (open.length) {
        const { index } = pop();
        if (closed.has(index)) continue;
        closed.add(index);
        if (index === to.index) break;
        const col = index % columns;
        const row = Math.floor(index / columns);
        const neighbors = [];
        if (col > 0) neighbors.push(index - 1);
        if (col + 1 < columns) neighbors.push(index + 1);
        if (row > 0) neighbors.push(index - columns);
        if (row + 1 < rows) neighbors.push(index + columns);
        for (const neighbor of neighbors) {
          if (closed.has(neighbor) || !freeIndexes.has(neighbor) ||
              !segmentClear(nodes[index], nodes[neighbor])) continue;
          const nextCost = cost.get(index) + step;
          if (nextCost >= (cost.get(neighbor) ?? Infinity)) continue;
          cost.set(neighbor, nextCost);
          previous.set(neighbor, index);
          push({ index: neighbor, score: nextCost + heuristic(neighbor) });
        }
      }
      if (!previous.has(to.index)) return null;
      const reversed = [];
      for (let index = to.index; index !== null; index = previous.get(index)) reversed.push(nodes[index]);
      const route = [start, ...reversed.reverse(), end];
      const simplified = [];
      let cursor = 0;
      while (cursor < route.length - 1) {
        let next = route.length - 1;
        while (next > cursor + 1 && !segmentClear(route[cursor], route[next])) next -= 1;
        simplified.push({ x: route[next].x, y: route[next].y });
        cursor = next;
      }
      return simplified;
    }

    return { isWalkable, segmentClear, nearestFree, findPath, points: free, distance };
  }

  return { createNavigation, distance };
});
