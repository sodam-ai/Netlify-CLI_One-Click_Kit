// Normal flows with the real tool: looking after a site, uploading, running on this PC.
'use strict';
const fs = require('fs');
const path = require('path');
const { noSites } = require('./harness');

const brief = (j) => ({ ok: j.ok, error: j.error, refused: j.refused, log: (j.log || '').slice(-300) });
const HELLO = 'export default async () => new Response("hi")\n';
const routed = (text) => `export default async () => new Response("${text}")\nexport const config = { path: "/api/hello" }\n`;

async function manageLooks(ctx) {
  let j = await ctx.act({ act: 'site-env', siteId: 's1' });
  ctx.say('settings: own, production-only and team names, never values',
    j.ok && j.result.names.join() === 'API_KEY,PROD_ONLY' && j.result.shared.join() === 'TEAM_WIDE' && !/hidden-value/.test(JSON.stringify(j)), j);
  j = await ctx.act({ act: 'site-deploys', siteId: 's1' });
  ctx.say('upload history is listed', j.ok && j.result.items[0].state === 'ready', brief(j));
  j = await ctx.act({ act: 'site-functions', siteId: 's1' });
  ctx.say('functions are listed', j.ok && j.result.names.join() === 'hello', brief(j));
  j = await ctx.act({ act: 'site-logs', siteId: 's1', since: '1h' });
  ctx.say('logs are shown with the address hidden', j.ok && /hello from function/.test(j.result.text) && !/tester@example\.com/.test(JSON.stringify(j)), brief(j));
}

async function manage(ctx) {
  await manageLooks(ctx);
  const value = '-x "y" & z %PATH%';
  let sent = ctx.sent();
  let j = await ctx.act({ act: 'site-env-set', siteId: 's1', key: 'NEW_ONE', value, confirm: 'YES' });
  let first = sent()[0] || {};
  ctx.say('a new setting arrives unchanged', j.ok && first.method === 'POST' && JSON.parse(first.body)[0].values[0].value === value, { j: brief(j), first });
  sent = ctx.sent();
  j = await ctx.act({ act: 'site-env-set', siteId: 's1', key: 'API_KEY', value: 'changed', confirm: 'YES' });
  first = sent()[0] || {};
  ctx.say('an existing setting is overwritten', j.ok && first.method === 'PUT' && first.path === '/accounts/team1/env/API_KEY', { j: brief(j), first });
  sent = ctx.sent();
  j = await ctx.act({ act: 'site-env-unset', siteId: 's1', key: 'API_KEY', confirm: 'YES' });
  first = sent()[0] || {};
  ctx.say('a setting is removed', j.ok && first.method === 'DELETE' && first.path === '/accounts/team1/env/API_KEY', { j: brief(j), first });
}

// what the last upload carried
function uploaded(ctx) {
  const bodies = ctx.state.log.filter((e) => e.method !== 'GET' && /deploys/.test(e.path)).map((e) => JSON.parse(e.body));
  const last = bodies.filter((b) => b.files).pop() || {};
  return { files: Object.keys(last.files || {}), functions: Object.keys(last.functions || {}), edge: last.edge_functions };
}

async function upload(ctx, dir, extra) {
  ctx.state.log.length = 0;
  const j = await ctx.act({ act: 'deploy', dir, siteId: 's1', ...extra }, 300000);
  return { j, up: uploaded(ctx) };
}

async function deploy(ctx) {
  const plain = ctx.dir('plain');
  ctx.put(path.join(plain, 'index.html'), '<h1>hi</h1>');
  ctx.put(path.join(plain, 'netlify', 'functions', 'hello.js'), HELLO);
  let r = await upload(ctx, plain, {});
  ctx.say('upload of pages and functions', r.j.ok && r.up.files.includes('index.html') && r.up.functions.join() === 'hello', { j: brief(r.j), up: r.up });
  const full = ctx.dir('full');
  ctx.put(path.join(full, 'index.html'), '<h1>full</h1>');
  ctx.put(path.join(full, 'package.json'), '{"name":"full","private":true}');
  ctx.put(path.join(full, 'netlify', 'functions', 'hello.mjs'), HELLO);
  r = await upload(ctx, full, { trust: 'YES' });
  ctx.say('trusted upload of a project', r.j.ok && r.up.files.includes('index.html') && r.up.functions.join() === 'hello', { j: brief(r.j), up: r.up });
  ctx.put(path.join(full, 'netlify.toml'), '[build]\ncommand = "echo built-it"\npublish = "out"\n');
  ctx.put(path.join(full, 'out', 'index.html'), '<h1>out</h1>');
  r = await upload(ctx, full, { trust: 'YES' });
  ctx.say('trusted upload follows netlify.toml', r.j.ok && r.up.files.includes('index.html'), { j: brief(r.j), up: r.up });
}

// the project folder itself is published: its code and project files must not become pages
async function publicRoot(ctx) {
  const cases = [['no settings', []], ['settings', [['netlify.toml', '[functions]\ndirectory = "netlify/functions"\n']]],
    ['with edge', [['netlify/edge-functions/hi.js', 'export default async () => new Response("edge")\nexport const config = { path: "/edge" }\n']]]];
  for (const [label, extra] of cases) {
    const d = ctx.dir('root-' + label.replace(/ /g, '-'));
    ctx.put(path.join(d, 'index.html'), '<h1>root</h1>');
    ctx.put(path.join(d, 'package.json'), '{"name":"p","private":true}');
    ctx.put(path.join(d, 'netlify', 'functions', 'hello.mjs'), HELLO);
    for (const [file, text] of extra) ctx.put(path.join(d, file), text);
    const r = await upload(ctx, d, { trust: 'YES' });
    const leaked = r.up.files.filter((f) => /package\.json|netlify\/functions|edge-functions\/hi\.js/.test(f));
    ctx.say('project as pages, ' + label + ': code stays private', r.j.ok && r.up.functions.join() === 'hello' && !leaked.length && (label !== 'with edge' || !!r.up.edge), { j: brief(r.j), up: r.up });
  }
}

async function startLocal(ctx, kind, dir) {
  const started = await ctx.call('POST', '/api/local-start', { kind, dir, confirm: 'YES' });
  let st = {};
  for (let i = 0; i < 300; i++) { await ctx.sleep(300); st = await ctx.call('GET', '/api/local'); if (st.url || !st.running) break; }
  if (st.url) await ctx.sleep(1500);
  return { started, st };
}

const page = async (url) => { try { const r = await fetch(url); return (await r.text()).slice(0, 80); } catch (e) { return 'no answer'; } };

async function serve(ctx, label, kind, dir, wanted) {
  const { started, st } = await startLocal(ctx, kind, dir);
  for (const [route, text] of wanted) {
    const got = st.url ? await page(st.url + route) : 'no server';
    ctx.say(label + ' answers ' + route, started.code === 200 && got.includes(text), { got, log: (st.log || '').slice(-300) });
  }
  await ctx.call('POST', '/api/local-stop', {});
  await ctx.sleep(1500);
  const after = st.url ? await page(st.url + '/') : 'no server';
  ctx.say(label + ' is gone after stop', after === 'no answer', after);
}

async function local(ctx) {
  const proj = ctx.dir('devproj');
  ctx.put(path.join(proj, 'public', 'index.html'), '<h1>from public</h1>');
  ctx.put(path.join(proj, 'package.json'), '{"name":"d","private":true}');
  ctx.put(path.join(proj, 'netlify', 'functions', 'hello.mjs'), routed('proj function'));
  ctx.put(path.join(proj, 'netlify.toml'), '[build]\npublish = "public"\n');
  await serve(ctx, 'preview of a project', 'dev', proj, [['/', 'from public'], ['/api/hello', 'proj function']]);
  const plain = ctx.dir('page');
  ctx.put(path.join(plain, 'index.html'), '<h1>local page</h1>');
  ctx.put(path.join(plain, 'netlify', 'functions', 'hello.mjs'), routed('from function'));
  await serve(ctx, 'preview of plain pages', 'dev', plain, [['/', 'local page'], ['/api/hello', 'from function']]);
  await serve(ctx, 'functions server', 'functions', plain, [['/api/hello', 'from function']]);
  const build = ctx.dir('buildproj');
  ctx.put(path.join(build, 'netlify.toml'), '[build]\ncommand = "echo building-now && mkdir out 2>nul & echo ok> out\\\\index.html"\npublish = "out"\n');
  ctx.put(path.join(build, 'package.json'), '{"name":"b","private":true}');
  const { started, st } = await startLocal(ctx, 'build', build);
  ctx.say('build on this PC makes the pages', started.code === 200 && st.exit === 0 && fs.existsSync(path.join(build, 'out', 'index.html')), { exit: st.exit, log: (st.log || '').slice(-400) });
}

// the first minutes of someone who has just signed up: nothing exists yet
async function newAccount(ctx) {
  noSites(true);
  try {
    let j = await ctx.act({ act: 'sites' });
    ctx.say('a new account has an empty site list, not an error', j.ok && Array.isArray(j.result) && j.result.length === 0, brief(j));
    j = await ctx.act({ act: 'teams' });
    ctx.say('its team is listed', j.ok && j.result[0].slug === 'team1', brief(j));
    const dir = ctx.dir('first');
    ctx.put(path.join(dir, 'index.html'), '<h1>first</h1>');
    const sent = ctx.sent();
    j = await ctx.act({ act: 'deploy', dir, newName: 'my-first', team: 'team1', prod: false }, 300000);
    ctx.say('the first upload makes a site and sends the page', j.ok && /netlify\.app/.test(j.result.url) && sent().some((e) => /sites$/.test(e.path)), { j: brief(j), sent: sent().map((e) => e.path) });
  } finally {
    noSites(false);
  }
}

module.exports = { manage, deploy, publicRoot, local, newAccount };
