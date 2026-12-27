const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

// Run the loader helpers without starting Godot or touching browser saves.
const shell = fs.readFileSync(require.resolve('../godot-game/web/shell.html'), 'utf8');
const helpers = shell.slice(shell.indexOf('    async function fetchEngine('),
  shell.indexOf('</script>', shell.indexOf('    async function fetchEngine(')));
const wasm = Uint8Array.from([0, 97, 115, 109, 1, 0, 0, 0]).buffer;
const engine = 'engine-1234567890abcdef.wasm';
const href = 'https://example.org/cat-cafe/';

function fixture() {
  const files = new Map();
  const requests = [];
  const cache = {
    match: key => files.get(key)?.clone(),
    put: (key, response) => files.set(key, response),
    keys: () => [...files.keys()].map(url => ({url})),
    delete: request => files.delete(request.url)
  };
  const context = vm.createContext({
    URL, Response, setTimeout, clearTimeout, location: {href},
    config: {fileSizes: {[engine]: 8, 'index.wasm': 8}},
    recovering: false,
    caches: {open: async name => {
      assert.match(name, /^cat-cafe-(engine|pack):\/cat-cafe\/$/);
      return cache;
    }},
    download: async path => {
      requests.push(path);
      return wasm;
    }
  });
  context.window = context;
  vm.runInContext(helpers, context);
  async function load(path = engine) {
    let progress = 0;
    const bytes = await context.downloadEngine(path, '引擎', value => { progress = value; });
    assert.deepEqual(bytes, wasm);
    await new Promise(resolve => setImmediate(resolve));
    return progress;
  }
  return {files, requests, context, cache, load};
}

test('the published runtime is reused and old engines are dropped', async () => {
  const {files, requests, load} = fixture();
  files.set(href + 'engine-ffffffffffffffff.wasm', new Response(wasm));
  await load();
  assert.deepEqual([...files.keys()], [href + engine]);
  assert.equal(await load(), 1);
  assert.deepEqual(requests, [engine]);
});

test('an invalid engine, manual retry and ordinary editor exports use the network', async () => {
  const {files, requests, context, load} = fixture();
  for (const invalid of [new Uint8Array(3), new Uint8Array(8)]) {
    files.set(href + engine, new Response(invalid));
    await load();
  }
  context.recovering = true;
  await load();
  context.recovering = false;
  await load('index.wasm');
  await load('index.wasm');
  assert.deepEqual(requests, [engine, engine, engine, 'index.wasm', 'index.wasm']);
});

test('denied storage and failed cache writes still allow the game to load', async () => {
  const {requests, context, cache, load} = fixture();
  cache.put = async () => { throw Error('quota full'); };
  await load();
  context.caches.open = async () => { throw Error('private browsing'); };
  await load();
  delete context.caches;
  await load();
  assert.deepEqual(requests, [engine, engine, engine]);
});

test('reuse only a matching release pack and replace the previous version', async () => {
  const {files, requests, context} = fixture();
  const pack = Uint8Array.from([71, 68, 80, 67, 4, 0, 0, 0]).buffer;
  const a = 'cats-0123456789ab.pck', b = 'cats-0123456789ac.pck';
  context.download = async path => { requests.push(path); return pack; };
  async function load(path) {
    context.config.fileSizes[path] = pack.byteLength;
    assert.deepEqual(await context.downloadPack(path, '资源', () => {}), pack);
    await new Promise(resolve => setImmediate(resolve));
  }
  await load(a);
  await load(a);
  await load(b);
  assert.deepEqual([...files.keys()], [href + b]);
  files.set(href + b, new Response(wasm));
  await load(b);
  context.recovering = true;
  await load(b);
  context.recovering = false;
  await load('index.pck');
  await load('index.pck');
  assert.deepEqual(requests, [a, b, b, b, 'index.pck', 'index.pck']);
});
