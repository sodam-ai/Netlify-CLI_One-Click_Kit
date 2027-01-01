// Things that go wrong, with the real tool: strangers, odd input, odd folders, Netlify failing.
'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');

const brief = (j) => ({ code: j.code, err: j.err, ok: j.ok, message: j.message, refused: j.refused && { code: j.refused.code, err: j.refused.err }, error: j.error });
const HELLO = 'export default async () => new Response("hi")\nexport const config = { path: "/api/hello" }\n';

async function auth(ctx) {
  const host = `127.0.0.1:${ctx.port}`;
  const H = { Host: host, 'x-kit-token': ctx.token };
  const strangers = [['no token', { Host: host }], ['wrong token', { Host: host, 'x-kit-token': 'x'.repeat(ctx.token.length) }],
    ['other host name', { Host: `localhost:${ctx.port}`, 'x-kit-token': ctx.token }], ['foreign host', { Host: 'evil.example', 'x-kit-token': ctx.token }]];
  for (const [label, headers] of strangers) { const r = await ctx.raw('GET', '/api/info', headers); ctx.say(label + ' is turned away', r.code >= 400, r.code); }
  for (const [label, method, route, code] of [['GET on an action', 'GET', '/api/run', 405], ['unknown route', 'POST', '/api/nothing', 404], ['a program file', 'GET', '/lib/dash_server.ps1?k=' + ctx.token, 404]]) {
    const r = await ctx.raw(method, route, H, method === 'POST' ? '{}' : undefined);
    ctx.say(label + ' is refused', r.code === code, r.code);
  }
  const page = await ctx.raw('GET', '/?k=' + ctx.token, H);
  ctx.say('the page is locked down and not cached', /script-src 'nonce-/.test(page.headers['content-security-policy'] || '') && page.headers['cache-control'] === 'no-store', page.headers);
  for (const [label, body] of [['broken JSON', '{"act":'], ['array', '[1,2]'], ['bare string', '"x"'], ['number', '5'], ['null', 'null'], ['empty', ''], ['5 MB', '{"act":"' + 'a'.repeat(5e6) + '"}']]) {
    const r = await ctx.raw('POST', '/api/run', H, body);
    ctx.say('run with ' + label + ' is refused and the helper lives', r.code >= 400 && (await ctx.alive()), { code: r.code, text: r.text.slice(0, 200) });
  }
  // notes left by the bodies above are expected; later areas must leave none
  fs.rmSync(path.join(ctx.work, 'last-error'), { force: true });
}

async function refusedFolders(ctx, odd) {
  const cases = [['empty', ''], ['missing', 'Z:\\nope\\x'], ['a file', path.join(odd, 'index.html')], ['drive root', 'C:\\'], ['drive letter only', 'C:'], ['Windows', 'C:\\Windows'], ['home', os.homedir()],
    ['network share root', '\\\\localhost\\c$'], ['long-path prefix', '\\\\?\\C:\\'], ['dot', '.'], ['dot dot', '..'], ['device name', 'CON'], ['bad characters', 'C:\\a|b<c>'],
    ['very long', 'C:\\' + 'a'.repeat(400)], ['wildcard', 'C:\\*'], ['home with forward slashes', os.homedir().replace(/\\/g, '/') + '/']];
  for (const [label, dir] of cases) for (const route of ['/api/inspect', '/api/local-inspect']) {
    const j = await ctx.call('POST', route, { dir });
    ctx.say(route.slice(5) + ' refuses ' + label, j.code === 200 && j.ok === false && !!j.message, brief(j));
  }
}

async function oddName(ctx, odd) {
  let j = await ctx.call('POST', '/api/inspect', { dir: odd });
  ctx.say('a folder name with odd characters is accepted', j.ok === true, brief(j));
  let k = await ctx.act({ act: 'deploy', dir: odd, siteId: 's1' });
  ctx.say('it uploads', k.ok === true, brief(k));
  ctx.put(path.join(odd, 'netlify', 'functions', 'hello.mjs'), HELLO);
  ctx.put(path.join(odd, 'package.json'), '{"name":"o","private":true}');
  ctx.state.log.length = 0;
  k = await ctx.act({ act: 'deploy', dir: odd, siteId: 's1', trust: 'YES' }, 200000);
  const up = ctx.state.log.filter((e) => e.method !== 'GET' && /deploys/.test(e.path)).map((e) => JSON.parse(e.body)).pop() || {};
  ctx.say('it uploads with its function', k.ok === true && Object.keys(up.functions || {}).join() === 'hello', { k: brief(k), log: (k.log || '').slice(-300) });
  const s = await ctx.call('POST', '/api/local-start', { kind: 'dev', dir: odd, confirm: 'YES' });
  let st = {};
  for (let i = 0; i < 200; i++) { await ctx.sleep(300); st = await ctx.call('GET', '/api/local'); if (st.url || !st.running) break; }
  let text = '';
  if (st.url) { await ctx.sleep(2000); try { text = await (await fetch(st.url + '/api/hello')).text(); } catch (e) { text = String(e); } }
  ctx.say('it previews on this PC', s.code === 200 && text === 'hi', { url: st.url, text, log: (st.log || '').slice(-400) });
  await ctx.call('POST', '/api/local-stop', {});
}

async function badSettings(ctx) {
  const cases = [['broken netlify.toml', { 'netlify.toml': '[build\npublish=' }], ['broken package.json', { 'package.json': '{oops' }],
    ['publish outside', { 'netlify.toml': '[build]\npublish = "../.."\n' }], ['publish another drive', { 'netlify.toml': '[build]\npublish = "C:\\\\Windows"\n' }],
    ['publish missing', { 'netlify.toml': '[build]\npublish = "nope"\n' }], ['nothing in it', null]];
  for (const [label, files] of cases) {
    const d = ctx.dir('bad-' + label.replace(/\W/g, '-'));
    if (files) { if (label !== 'publish missing') ctx.put(path.join(d, 'index.html')); for (const [f, t] of Object.entries(files)) ctx.put(path.join(d, f), t); }
    const a = await ctx.call('POST', '/api/inspect', { dir: d });
    const b = await ctx.call('POST', '/api/local-inspect', { dir: d });
    ctx.say(label + ' is answered, not a crash', a.code === 200 && b.code === 200 && (a.ok || !!a.message) && (await ctx.alive()), { a: brief(a), b: brief(b) });
  }
}

async function folder(ctx) {
  const odd = ctx.dir("내 사이트 [1] & (x) %TEMP% 'q");
  ctx.put(path.join(odd, 'index.html'), '<h1>odd</h1>');
  await refusedFolders(ctx, odd);
  await oddName(ctx, odd);
  await badSettings(ctx);
  const gone = ctx.dir('gone');
  ctx.put(path.join(gone, 'index.html'));
  await ctx.call('POST', '/api/inspect', { dir: gone });
  fs.rmSync(gone, { recursive: true, force: true });
  const k = await ctx.act({ act: 'deploy', dir: gone, siteId: 's1' });
  ctx.say('a folder removed after choosing is refused', !!k.refused && (await ctx.alive()), brief(k));
}

// the value the tool sent to Netlify last
function lastValue(ctx) {
  const e = ctx.state.log.filter((x) => /\/env/.test(x.path) && (x.method === 'POST' || x.method === 'PUT')).pop();
  if (!e) return null;
  const body = JSON.parse(e.body);
  return (Array.isArray(body) ? body[0] : body).values[0].value;
}

async function oddValues(ctx) {
  const values = ['abc\\', 'a\\"b', '"', '  pad  ', '한글 값 😀', 'line1\nline2', '-x', '--help', '%PATH% !x!', '^&|<>()', '=a=b', 'C:\\path with space\\', '{"j":[1,"2"]}', "'single'", 'x'.repeat(1900), 'y'.repeat(5000)];
  for (const value of values) {
    ctx.state.log.length = 0;
    const j = await ctx.act({ act: 'site-env-set', siteId: 's1', key: 'NEW_ONE', value, confirm: 'YES' });
    ctx.say('value arrives unchanged: ' + JSON.stringify(value).slice(0, 40), j.ok === true && lastValue(ctx) === value, { j: brief(j), sent: String(lastValue(ctx)).slice(0, 60) });
  }
}

async function refusedInput(ctx) {
  const bad = [['5001 characters', { key: 'K', value: 'y'.repeat(5001) }], ['empty value', { key: 'K', value: '' }], ['NUL in value', { key: 'K', value: 'a\u0000b' }],
    ['empty name', { key: '', value: 'v' }], ['digit first', { key: '1A', value: 'v' }], ['dash in name', { key: 'A-B', value: 'v' }], ['space in name', { key: 'A B', value: 'v' }],
    ['name 256', { key: 'A'.repeat(256), value: 'v' }], ['name with newline', { key: 'ABC\n', value: 'v' }], ['no yes', { key: 'K', value: 'v', confirm: 'yes' }]];
  for (const [label, body] of bad) { const k = await ctx.act({ act: 'site-env-set', siteId: 's1', confirm: 'YES', ...body }); ctx.say(label + ' refused', !!k.refused, brief(k)); }
  for (const siteId of ['', '../x', 's1 --auth x', 's1&calc', 's1\n']) { const k = await ctx.act({ act: 'site-env', siteId }); ctx.say('site id refused ' + JSON.stringify(siteId), !!k.refused, brief(k)); }
  for (const since of ['', '2h', '1h\n', '1h --json']) { const k = await ctx.act({ act: 'site-logs', siteId: 's1', since }); ctx.say('log period refused ' + JSON.stringify(since), !!k.refused, brief(k)); }
  for (const [label, newName] of [['capitals', 'Abc'], ['leading dash', '-a'], ['trailing dash', 'a-'], ['64 long', 'a'.repeat(64)], ['spaces', 'a b'], ['korean', '사이트'], ['newline', 'abc\n']]) {
    const k = await ctx.act({ act: 'site-create', newName, team: 'team1' });
    ctx.say('site name refused: ' + label, !!k.refused, brief(k));
  }
}

async function env(ctx) {
  await oddValues(ctx);
  await refusedInput(ctx);
  const j = await ctx.act({ act: 'site-env-set', siteId: 's1', key: 'A'.repeat(255), value: 'v', confirm: 'YES' });
  ctx.say('a name of 255 is accepted', j.ok === true, brief(j));
}

async function open(ctx) {
  for (const url of ['javascript:alert(1)', 'file:///C:/Windows', 'http://evil.example', 'http://localhost:80@evil.example', 'https://a.example/" & calc', 'ms-settings:', '\\\\host\\share', '']) {
    const j = await ctx.call('POST', '/api/open', { kind: 'url', url });
    ctx.say('refuses to open ' + JSON.stringify(url), j.code === 400, brief(j));
  }
  for (const url of ['https://my-site.netlify.app', 'http://localhost:8888/x?a=1&b=2']) {
    const j = await ctx.call('POST', '/api/open', { kind: 'url', url });
    ctx.say('opens ' + url, j.ok === true, brief(j));
  }
  const j = await ctx.call('POST', '/api/open', { kind: 'other' });
  ctx.say('unknown kind refused', j.code === 400, brief(j));
}

async function net(ctx) {
  for (const fault of ['401', '500', 'drop', 'garbage']) {
    ctx.state.fault = fault;
    for (const body of [{ act: 'sites' }, { act: 'site-env', siteId: 's1' }, { act: 'site-deploys', siteId: 's1' }, { act: 'site-logs', siteId: 's1', since: '1h' }]) {
      const j = await ctx.act(body, 150000);
      ctx.say(fault + ': ' + body.act + ' ends as a failure', !j.timeout && j.ok !== true, { j: brief(j), result: j.result });
    }
    ctx.state.fault = '';
  }
  const j = await ctx.act({ act: 'site-env', siteId: 's1' });
  ctx.say('it works again afterwards', j.ok === true, brief(j));
}

// netlify-cli says "Project not found" for any failed lookup: the window must name the real cause
async function cause(ctx) {
  const dir = ctx.dir('upsite');
  ctx.put(path.join(dir, 'index.html'));
  for (const [fault, right] of [['401', ['relogin']], ['500', ['failed']], ['drop', ['failed', 'network']], ['garbage', ['failed']], ['404', ['notfound']]]) {
    ctx.state.fault = fault;
    const k = await ctx.act({ act: 'deploy', dir, siteId: 's1' }, 150000);
    ctx.state.fault = '';
    ctx.say('upload under ' + fault + ' names the right cause', right.includes(k.error), { error: k.error, log: (k.log || '').slice(-200) });
  }
}

function manyFiles(ctx, root, sub) {
  for (let i = 0; i < 100; i++) for (let n = 0; n < 100; n++) ctx.put(path.join(root, sub, 'd' + i, n + '.txt'), '1');
}

async function load(ctx) {
  const big = ctx.dir('big');
  ctx.put(path.join(big, 'index.html'));
  manyFiles(ctx, big, 'assets');
  let t0 = Date.now();
  let j = await ctx.call('POST', '/api/inspect', { dir: big });
  ctx.say('10,000 files are checked within 15s', j.ok === true && Date.now() - t0 < 15000, { ms: Date.now() - t0, j: brief(j) });
  const parts = ctx.dir('withparts');
  ctx.put(path.join(parts, 'index.html'));
  ctx.put(path.join(parts, 'package.json'), '{"name":"n","private":true,"dependencies":{"a":"1"}}');
  manyFiles(ctx, parts, 'node_modules');
  t0 = Date.now();
  await ctx.call('POST', '/api/inspect', { dir: parts });
  ctx.say('installed parts do not slow the check', Date.now() - t0 < 8000, Date.now() - t0);
  const [a, b] = await Promise.all([ctx.call('POST', '/api/run', { act: 'sites' }), ctx.call('POST', '/api/run', { act: 'sites' })]);
  ctx.say('two actions at once: one is turned away', [a.code, b.code].sort().join() === '200,409', [brief(a), brief(b)]);
}

// the PC has no internet: the address of Netlify cannot even be looked up
async function offline(ctx) {
  const dir = ctx.dir('offsite');
  ctx.put(path.join(dir, 'index.html'));
  for (const body of [{ act: 'sites' }, { act: 'site-env', siteId: 's1' }, { act: 'site-logs', siteId: 's1', since: '1h' }, { act: 'deploy', dir, siteId: 's1' }]) {
    const j = await ctx.act(body, 150000);
    ctx.say('offline: ' + body.act + ' says to check the internet', j.error === 'network', { error: j.error, j: brief(j), log: (j.log || '').slice(-300) });
  }
}
offline.apiUrl = 'http://nfk-offline.invalid';

async function gone(ctx, ms) {
  for (let i = 0; i < ms / 200; i++) { if (ctx.server.exitCode !== null) return true; await ctx.sleep(200); }
  return false;
}

const deploys = (ctx) => ctx.state.log.filter((e) => e.method === 'POST' && /\/deploys$/.test(e.path)).length;

// the window is closed while a simple upload is on its way: the upload is finished first
async function closeSimple(ctx) {
  const dir = ctx.dir('closing');
  ctx.put(path.join(dir, 'index.html'));
  ctx.state.delay = 15000;
  await ctx.call('POST', '/api/run', { act: 'deploy', dir, siteId: 's1' });
  for (let i = 0; i < 300 && !deploys(ctx); i++) await ctx.sleep(200);
  const t0 = Date.now();
  await ctx.call('POST', '/api/bye');
  const ended = await gone(ctx, 90000);
  const after = ctx.state.log.some((e) => /deploys\/dep1$/.test(e.path));
  ctx.say('closing during a simple upload: the upload still completes, then the helper ends', ended && after && Date.now() - t0 > 12000, { ended, after, ms: Date.now() - t0 });
}
closeSimple.own = true;

// the window is closed during a trusted full upload: it is stopped, nothing is sent afterwards.
// netlify-cli registers an empty upload before it builds; no file list may ever follow
async function closeFull(ctx) {
  const dir = ctx.dir('closingfull');
  ctx.put(path.join(dir, 'public', 'index.html'));
  ctx.put(path.join(dir, 'package.json'), '{"name":"c","private":true}');
  // a project with its own build and server functions is uploaded in full
  ctx.put(path.join(dir, 'netlify', 'functions', 'hello.mjs'), HELLO);
  ctx.put(path.join(dir, 'netlify.toml'), '[build]\ncommand = "echo start> started.txt && ping -n 40 127.0.0.1 >nul"\npublish = "public"\n');
  await ctx.call('POST', '/api/run', { act: 'deploy', dir, siteId: 's1', trust: 'YES' });
  for (let i = 0; i < 300 && !fs.existsSync(path.join(dir, 'started.txt')); i++) await ctx.sleep(200);
  const began = fs.existsSync(path.join(dir, 'started.txt'));
  const later = ctx.sent();
  await ctx.call('POST', '/api/bye');
  const ended = await gone(ctx, 30000);
  await ctx.sleep(3000);
  const files = ctx.state.log.some((e) => e.method !== 'GET' && /"files"/.test(e.body));
  const left = fs.existsSync(ctx.work) ? fs.readdirSync(ctx.work).filter((f) => /^(out|err)-/.test(f)) : [];
  ctx.say('closing during a full upload leaves no raw tool output on this PC', left.length === 0, left);
  ctx.say('closing during a full upload: it is stopped and no file is sent', began && ended && !later().length && !files, { began, ended, later: later().map((e) => e.method + ' ' + e.path), files });
}
closeFull.own = true;

module.exports = { auth, folder, env, open, net, cause, load, offline, closeSimple, closeFull };
