// Keep the shareable preview standalone while the source uses ordinary local scripts.
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
let html = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
html = html.replace(/<link rel="stylesheet" href="(src\/styles\/cafe\.css)(?:\?[^"]*)?"\s*\/>/,
  (_, file) => `<style>\n${fs.readFileSync(path.join(root, file), 'utf8')}\n</style>`);
html = html.replace(/<script src="(src\/cafe\/[^"?]+\.js)(?:\?[^"]*)?"><\/script>/g,
  (_, file) => `<script>\n${fs.readFileSync(path.join(root, file), 'utf8').replace(/<\/script/gi, '<\\/script')}\n</script>`);
fs.mkdirSync(path.join(root, 'outputs'), { recursive: true });
fs.writeFileSync(path.join(root, 'outputs/cat_house_prototype.html'), html);
console.log('Built outputs/cat_house_prototype.html (standalone).');
