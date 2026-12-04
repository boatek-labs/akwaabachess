const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..', 'web');
const required = ['index.html', 'play.html', 'account.html', 'styles.css', 'play.css', 'app.js', 'play.js', 'account.js', 'config.js', '404.html', 'robots.txt', 'sitemap.xml'];
const failures = [];

for (const file of required) {
  if (!fs.existsSync(path.join(root, file))) failures.push('Missing required web file: ' + file);
}

for (const page of ['index.html', 'play.html', 'account.html', '404.html']) {
  const filePath = path.join(root, page);
  if (!fs.existsSync(filePath)) continue;
  const html = fs.readFileSync(filePath, 'utf8');
  for (const match of html.matchAll(/(?:src|href)=[\"']([^\"']+)[\"']/gi)) {
    const reference = match[1];
    if (/^(?:https?:|mailto:|tel:|#|data:|javascript:)/i.test(reference)) continue;
    const localPath = reference.split(/[?#]/, 1)[0];
    if (!localPath || localPath.startsWith('/')) continue;
    const target = path.resolve(root, path.dirname(page), localPath);
    if (!target.startsWith(root + path.sep) && target !== root) failures.push('Unsafe local reference in ' + page + ': ' + reference);
    else if (!fs.existsSync(target)) failures.push('Broken local reference in ' + page + ': ' + reference);
  }
}

if (failures.length) {
  console.error(failures.join('\n'));
  process.exit(1);
}
console.log('Web deployment smoke checks passed.');
