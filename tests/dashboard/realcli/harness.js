// Shared setup for the real-tool checks: the real helper (lib/dash_server.ps1) drives the real,
// globally installed netlify-cli against a mock Netlify API on this PC. The token is made up and
// every address points at the mock, so no account is touched.
'use strict';
const http = require('http');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { pathToFileURL } = require('url');
const { spawn } = require('child_process');

const kit = path.resolve(__dirname, '..', '..', '..');
const cli = path.join(process.env.APPDATA || '', 'npm', 'node_modules', 'netlify-cli');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const SITE = { id: 's1', name: 'my-site', account_id: 'acc1', account_slug: 'team1', ssl_url: 'https://my-site.netlify.app', url: 'http://my-site.netlify.app',
  admin_url: 'https://app.netlify.com/sites/my-site', build_settings: {}, functions_region: 'us-east-2', use_envelope: true };
const DEPLOY = { id: 'dep1', site_id: 's1', name: 'my-site', state: 'ready', required: [], required_functions: [], ssl_url: 'https://my-site.netlify.app',
  deploy_ssl_url: 'https://d1--my-site.netlify.app', url: 'http://my-site.netlify.app', deploy_url: 'http://d1--my-site.netlify.app',
  admin_url: 'https://app.netlify.com/sites/my-site', context: 'deploy-preview', created_at: '2027-01-01T00:00:00Z', title: 'first', summary: { messages: [] } };
const FAULTS = { 401: [401, '{"code":401,"message":"Access Denied"}'], 404: [404, '{"code":404,"message":"Not Found"}'],
  500: [500, '{"message":"boom"}'], garbage: [200, '<html>not json'] };

function logLines() {
  const now = new Date().toISOString();
  return { logs: [{ ts: now, timestamp: now, message: 'hello from function, mail tester@example.com', level: 'info', type: 'function',
    function_name: 'hello', source: 'functions', name: 'hello' }] };
}

// a site has its own values (one only for production); without a site: the team's
function envVars(url) {
  const pairs = url.searchParams.get('site_id') ? [['API_KEY', 'all'], ['PROD_ONLY', 'production']] : [['TEAM_WIDE', 'all']];
  return pairs.map(([key, context]) => ({ key, scopes: ['builds', 'functions'], values: [{ id: 'v1', value: 'hidden-value-1', context }] }));
}

function answer(method, p, url) {
  if (p.startsWith('/analytics')) return logLines();
  if (/integrations/.test(p)) return [];
  if (p === '/user') return { id: 'u1', full_name: 'Tester', email: 'tester@example.com' };
  if (p === '/accounts' || p === '/accounts/team1') return [{ id: 'acc1', slug: 'team1', name: 'Team One', type_slug: 'free' }];
  if (p === '/sites') return answer.noSites ? [] : [SITE];
  if (method === 'POST' && (p === '/team1/sites' || p === '/accounts/team1/sites')) return SITE;
  if (p === '/sites/s1') return SITE;
  if (/^\/accounts\/[^/]+\/env$/.test(p) && method === 'GET') return envVars(url);
  if (p === '/sites/s1/deploys') return method === 'GET' ? [DEPLOY] : { ...DEPLOY, state: 'preparing' };
  if (/deploys\/dep1$/.test(p)) return DEPLOY;
  if (p === '/sites/s1/functions') return { functions: [{ n: 'hello' }], log_type: 'x', provider: 'aws' };
  return {};
}

function reply(state, req, res, body) {
  const url = new URL(req.url, 'http://x');
  const p = url.pathname.replace(/^\/api\/v1/, '');
  state.log.push({ method: req.method, path: p, body });
  const slow = state.delay && req.method === 'POST' && /\/deploys$/.test(p);
  return slow ? setTimeout(() => respond(state, req, res, url, p), state.delay) : respond(state, req, res, url, p);
}

function respond(state, req, res, url, p) {
  if (state.fault === 'drop') return req.socket.destroy();
  const json = { 'content-type': 'application/json' };
  if (state.fault) { res.writeHead(FAULTS[state.fault][0], json); return res.end(FAULTS[state.fault][1]); }
  if (/^\/accounts\/[^/]+\/env(\/[^/]+)?$/.test(p) && req.method !== 'GET') {
    if (req.method === 'DELETE') { res.writeHead(204); return res.end(); }
    res.writeHead(201, json); return res.end('[]');
  }
  res.writeHead(200, json);
  return res.end(JSON.stringify(answer(req.method, p, url)));
}

function mockApi(state) {
  return http.createServer((req, res) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => reply(state, req, res, Buffer.concat(chunks).toString('utf8')));
  });
}

function helperEnv(ctx, apiUrl) {
  const env = { ...process.env, APPDATA: ctx.dir('appdata'), KIT_BROWSER: 'none', KIT_DATA_DIR: ctx.dir('data'), KIT_OPEN_LOG: path.join(ctx.tmp, 'open.log'),
    KIT_NETLIFY_JS: path.join(cli, 'bin', 'run.js'), KIT_NETLIFY_CONFIG: path.join(cli, 'node_modules', '@netlify', 'config'),
    KIT_PICK: path.join(ctx.tmp, 'picked'), NETLIFY_API_URL: apiUrl, NETLIFY_AUTH_TOKEN: 'fake-token-for-local-mock',
    NETLIFY_TELEMETRY_DISABLED: '1', DO_NOT_TRACK: '1', BROWSER: 'none', NETLIFY_SITE_ID: '',
    NODE_OPTIONS: '--import ' + pathToFileURL(path.join(__dirname, 'preload.mjs')).href };
  // with it set, a program inside a chosen folder could not run and a check would pass for the wrong reason
  delete env.NoDefaultCurrentDirectoryInExePath;
  return env;
}

async function startHelper(ctx, apiUrl) {
  ctx.work = ctx.dir('work');
  ctx.server = spawn('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(kit, 'lib', 'dash_server.ps1'), '-Screen', 'home', '-WorkDir', ctx.work],
    { env: helperEnv(ctx, apiUrl), cwd: ctx.tmp, stdio: 'ignore' });
  const ready = path.join(ctx.work, 'ready');
  for (let i = 0; i < 200 && !fs.existsSync(ready); i++) await sleep(100);
  [ctx.port, ctx.token] = fs.readFileSync(ready, 'utf8').split(' ');
}

function addRequests(ctx) {
  ctx.call = async (method, route, body) => {
    // a ping after "the window was closed" would take that back
    if (route === '/api/bye') clearInterval(ctx.heartbeat);
    const r = await fetch(`http://127.0.0.1:${ctx.port}${route}`, { method, headers: { 'x-kit-token': ctx.token, 'content-type': 'application/json' }, body: body ? JSON.stringify(body) : undefined });
    const text = await r.text();
    // code is the web status; the exit code a local job reports under that name is kept as exit
    try { const json = JSON.parse(text); return { ...json, exit: json.code, code: r.status }; } catch (e) { return { code: r.status, text }; }
  };
  ctx.act = async (body, ms = 90000) => {
    const start = await ctx.call('POST', '/api/run', body);
    if (start.code !== 200) return { refused: start };
    const end = Date.now() + ms;
    while (Date.now() < end) { const job = await ctx.call('GET', '/api/job'); if (!job.running) return job; await sleep(300); }
    return { timeout: true };
  };
  // a request made by hand: any header and any body
  ctx.raw = (method, route, headers, body) => new Promise((done) => {
    const q = http.request({ host: '127.0.0.1', port: ctx.port, method, path: route, headers }, (res) => {
      let text = '';
      res.on('data', (d) => { text += d; });
      res.on('end', () => done({ code: res.statusCode, text, headers: res.headers }));
    });
    q.on('error', (e) => done({ code: 0, text: String(e.message), headers: {} }));
    if (body !== undefined) q.write(body);
    q.end();
  });
  ctx.alive = async () => (await ctx.call('GET', '/api/ping')).ok === true;
}

function context() {
  const ctx = { tmp: fs.mkdtempSync(path.join(os.tmpdir(), 'nfk-real-')), state: { log: [], fault: '', delay: 0 }, passed: 0, failed: 0, sleep };
  ctx.dir = (...p) => { const d = path.join(ctx.tmp, ...p); fs.mkdirSync(d, { recursive: true }); return d; };
  ctx.put = (file, text = 'x') => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, text); };
  ctx.say = (name, ok, got) => {
    if (ok) { ctx.passed++; console.log('ok   ' + name); return; }
    ctx.failed++;
    console.log('FAIL ' + name + ' :: ' + String(JSON.stringify(got)).slice(0, 400));
  };
  // what the tool sent to Netlify since now, reading requests left out
  ctx.sent = () => { const n = ctx.state.log.length; return () => ctx.state.log.slice(n).filter((e) => e.method !== 'GET'); };
  return ctx;
}

// apiUrl: where the tool should look for Netlify, when a check needs somewhere other than the mock
async function start(apiUrl) {
  const ctx = context();
  ctx.api = mockApi(ctx.state);
  await new Promise((r) => ctx.api.listen(0, '127.0.0.2', r));
  addRequests(ctx);
  await startHelper(ctx, apiUrl || `http://127.0.0.2:${ctx.api.address().port}`);
  // like the real page: without pings the helper ends itself after five quiet minutes
  ctx.heartbeat = setInterval(() => { ctx.call('GET', '/api/ping').catch(() => {}); }, 5000);
  return ctx;
}

async function stop(ctx) {
  clearInterval(ctx.heartbeat);
  try { await ctx.call('POST', '/api/quit', {}); } catch (e) { console.log('note: the helper was already gone'); }
  await sleep(1500);
  ctx.server.kill();
  ctx.api.close();
  try { fs.rmSync(ctx.tmp, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }); } catch (e) { console.log('note: left behind ' + ctx.tmp); }
}

// a brand new account: the site list is empty until something is made
const noSites = (on) => { answer.noSites = on; };

module.exports = { start, stop, cli, sleep, noSites };
