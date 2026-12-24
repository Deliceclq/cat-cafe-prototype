(function (root, factory) {
  const layout = typeof module === 'object' && module.exports ? require('./cafe-layout') : root.CatCafe.layout;
  const api = factory(layout);
  if (typeof module === 'object' && module.exports) module.exports = api;
  else (root.CatCafe = root.CatCafe || {}).sceneData = api;
})(globalThis, function (layout) {
  'use strict';
  return { WIDTH: 800, HEIGHT: 640, createWorld: (saved, catalog, level = 1) => layout.world(saved, level) };
});
