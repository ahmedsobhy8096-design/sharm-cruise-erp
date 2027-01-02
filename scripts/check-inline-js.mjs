import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const scripts = [...html.matchAll(/<script\\b([^>]*)>([\\s\\S]*?)<\\/script>/gi)]
  .filter(([, attrs, body]) => !/\\bsrc\\s*=/.test(attrs) && body.trim());

if (!scripts.length) {
  console.error('No inline JavaScript blocks found.');
  process.exit(1);
}

for (const [, , source] of scripts) {
  new vm.Script(source, { filename: 'index.html:inline-script' });
}

console.log(`Syntax OK: ${scripts.length} inline JavaScript block(s).`);
