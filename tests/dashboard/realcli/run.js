// node tests/dashboard/realcli/run.js [area,area,...]
// Needs netlify-cli installed with "npm install -g netlify-cli". No account is used.
// All areas together take more than ten minutes; run a few at a time if that is too long.
// Do not run while another check suite is running: they share the "one job at a time" lock.
'use strict';
const fs = require('fs');
const path = require('path');
const { start, stop, cli } = require('./harness');

const areas = { ...require('./flows'), ...require('./faults') };

async function main() {
  const names = process.argv[2] ? process.argv[2].split(',') : Object.keys(areas);
  const unknown = names.filter((n) => !areas[n]);
  if (unknown.length) { console.log('unknown area: ' + unknown.join() + ' (choose from ' + Object.keys(areas).join() + ')'); return 2; }
  if (!fs.existsSync(path.join(cli, 'bin', 'run.js'))) { console.log('netlify-cli is not installed: npm install -g netlify-cli'); return 2; }
  // an area that ends the helper or needs another address gets a helper of its own
  const alone = (n) => areas[n].own || areas[n].apiUrl;
  const shared = names.filter((n) => !alone(n));
  const groups = [...(shared.length ? [shared] : []), ...names.filter(alone).map((n) => [n])];
  const total = { passed: 0, failed: 0 };
  for (const group of groups) {
    const done = await check(group);
    total.passed += done.passed;
    total.failed += done.failed;
  }
  console.log(`realcli: ${total.passed} passed, ${total.failed} failed`);
  return total.failed ? 1 : 0;
}

async function check(names) {
  const ctx = await start(areas[names[0]].apiUrl);
  try {
    for (const name of names) { console.log('== ' + name); await areas[name](ctx); }
    const note = path.join(ctx.work, 'last-error');
    ctx.say('the helper noted no internal error', !fs.existsSync(note), fs.existsSync(note) ? fs.readFileSync(note, 'utf8').slice(0, 300) : '');
  } finally {
    await stop(ctx);
  }
  return ctx;
}

main().then((code) => process.exit(code), (e) => { console.log('FAIL ' + (e && e.stack || e)); process.exit(1); });
