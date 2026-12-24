(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else (root.CatCafe = root.CatCafe || {}).camera = api;
})(globalThis, function () {
  'use strict';
  function createCamera() {
    let viewportWidth = 800;
    let viewportHeight = 640;
    let worldWidth = 800;
    let worldHeight = 640;
    let zoom = 1;
    let x = 0;
    let y = 0;
    const baseScale = () => Math.min(viewportWidth / 800, viewportHeight / 640);
    const scale = () => baseScale() * zoom;
    const minZoom = () => Math.min(1, 800 / worldWidth, 640 / worldHeight);
    function clamp() {
      const width = worldWidth * scale();
      const height = worldHeight * scale();
      x = width < viewportWidth ? (viewportWidth - width) / 2 : Math.max(viewportWidth - width, Math.min(0, x));
      y = height < viewportHeight ? (viewportHeight - height) / 2 : Math.max(viewportHeight - height, Math.min(0, y));
    }
    function toWorld(point) { return { x: (point.x - x) / scale(), y: (point.y - y) / scale() }; }
    function toScreen(point) { return { x: point.x * scale() + x, y: point.y * scale() + y }; }
    function zoomAt(nextZoom, point = { x: viewportWidth / 2, y: viewportHeight / 2 }) {
      const before = toWorld(point);
      zoom = Math.max(minZoom(), Math.min(3.5, nextZoom));
      x = point.x - before.x * scale();
      y = point.y - before.y * scale();
      clamp();
    }
    return {
      get scale() { return scale(); }, get zoom() { return zoom; }, get x() { return x; }, get y() { return y; },
      setViewport(width, height) {
        const center = toWorld({ x: viewportWidth / 2, y: viewportHeight / 2 });
        viewportWidth = width; viewportHeight = height;
        x = viewportWidth / 2 - center.x * scale(); y = viewportHeight / 2 - center.y * scale(); clamp();
      },
      setWorld(width, height) { worldWidth = width; worldHeight = height; clamp(); },
      pan(dx, dy) { x += dx; y += dy; clamp(); },
      zoomAt, toWorld, toScreen,
      fit() { zoom = minZoom(); x = 0; y = 0; clamp(); },
      reset() { zoom = 1; x = 0; y = 0; clamp(); },
      visible(point, margin = 160) {
        const screen = toScreen(point);
        return screen.x >= -margin * scale() && screen.y >= -margin * scale() &&
          screen.x <= viewportWidth + margin * scale() && screen.y <= viewportHeight + margin * scale();
      }
    };
  }
  return { createCamera };
});
