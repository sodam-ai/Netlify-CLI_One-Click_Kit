// End-to-end tests of the dashboard window in headless Edge, against the real server with fake tools.
// The point of these tests: how few clicks each job takes, and that nothing has to be typed.
//   node tests/dashboard/ui.tests.js [screenshot folder]
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');

const root = path.resolve(__dirname, '..', '..');
const shots = process.argv[2] || null;
const EDGE = [process.env['ProgramFiles(x86)'], process.env.ProgramFiles]
  .filter(Boolean).map((d) => path.join(d, 'Microsoft', 'Edge', 'Application', 'msedge.exe')).find((p) => fs.existsSync(p));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let pass = 0, fail = 0;
const check = (name, ok, extra) => { if (ok) pass++; else { fail++; console.log('FAIL ' + name + (extra ? ' :: ' + extra : '')); } };

const worlds = [];

function world(label) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'nfk-ui-' + label + '-'));
  worlds.push(tmp);
  const dir = (...p) => { const d = path.join(tmp, ...p); fs.mkdirSync(d, { recursive: true }); return d; };
  const put = (file, text = 'x') => { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, text); };
  const kit = dir('kit');
  for (const n of ['lib', 'sample-site']) fs.cpSync(path.join(root, n), path.join(kit, n), { recursive: true });
  for (const n of ['INSTALL.bat', 'UNINSTALL.bat', 'RUN.bat']) fs.copyFileSync(path.join(root, n), path.join(kit, n));
  const prefix = dir('prefix'), fakebin = dir('fakebin'), nodehome = dir('nodehome');
  const cli = path.join(prefix, 'node_modules', 'netlify-cli', 'bin', 'run.js');
  const npm = ['@echo off', 'if "%1"=="-v" echo 11.0.0& exit /b 0', 'if "%1"=="config" echo %npm_config_prefix%& exit /b 0',
    'if "%1"=="uninstall" goto :UN', 'if "%1"=="run" goto :B', 'if "%2"=="-g" if exist "%KIT_FAKE_NPMFAIL%" exit /b 1', 'if "%2"=="-g" goto :G', 'md node_modules 2>nul', 'echo {}>node_modules\\.package-lock.json', 'exit /b 0', ':B', '"%KIT_NODE_REAL%" "%KIT_FAKE_JS%" build', 'exit /b %errorlevel%', ':G',
    'md "%npm_config_prefix%\\node_modules\\netlify-cli\\bin" 2>nul',
    'copy /y "%KIT_FAKE_JS%" "%npm_config_prefix%\\node_modules\\netlify-cli\\bin\\run.js" >nul',
    '> "%npm_config_prefix%\\netlify.cmd" echo @"%KIT_NODE_REAL%" "%npm_config_prefix%\\node_modules\\netlify-cli\\bin\\run.js" %%*',
    'exit /b 0', ':UN', 'rd /s /q "%npm_config_prefix%\\node_modules\\netlify-cli" 2>nul', 'del "%npm_config_prefix%\\netlify.cmd" 2>nul', 'exit /b 0', ''];
  put(path.join(fakebin, 'npm.cmd'), npm.join('\r\n'));
  put(path.join(fakebin, 'node.cmd'), '@echo v26.7.0\r\n');
  put(path.join(fakebin, 'winget.cmd'), '@echo off\r\ncopy /y "%KIT_NODE_REAL%" "%KIT_NODE%" >nul\r\necho installed\r\nexit /b 0\r\n');
  const callLog = path.join(tmp, 'calls.log'), openLog = path.join(tmp, 'open.log'), ctl = path.join(tmp, 'ctl.json');
  fs.writeFileSync(ctl, '{}');
  const sys = process.env.SystemRoot;
  const env = {
    ...process.env,
    APPDATA: dir('appdata'), LOCALAPPDATA: dir('localappdata'), USERPROFILE: path.dirname(path.dirname(dir('profile', 'AppData', 'Local'))), npm_config_prefix: prefix,
    PATH: [fakebin, sys + '\\System32', sys, sys + '\\System32\\WindowsPowerShell\\v1.0'].join(';'),
    KIT_NODE: process.execPath, KIT_NODE_REAL: process.execPath, KIT_NETLIFY_JS: cli, KIT_BROWSER: 'none',
    KIT_NETLIFY_CONFIG: path.join(process.env.APPDATA, 'npm', 'node_modules', 'netlify-cli', 'node_modules', '@netlify', 'config'),
    KIT_OPEN_LOG: openLog, KIT_DATA_DIR: dir('data'), KIT_NO_FRESH_PATH: '1', KIT_FAKE_LOG: callLog, KIT_FAKE_CTL: ctl,
    KIT_FAKE_JS: path.join(root, 'tests', 'dashboard', 'fake-netlify.js'), KIT_PICK: path.join(tmp, 'picked'),
    KIT_WINGET: path.join(fakebin, 'winget.cmd'), KIT_FAKE_NPMFAIL: path.join(tmp, 'npmfail'), NETLIFY_AUTH_TOKEN: '',
  };
  delete env.Path;
  delete env.NoDefaultCurrentDirectoryInExePath; // a normal PC does not set it
  const calls = () => (fs.existsSync(callLog) ? fs.readFileSync(callLog, 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse) : []);
  const installCli = () => put(cli, fs.readFileSync(env.KIT_FAKE_JS));
  const logIn = () => put(path.join(env.APPDATA, 'netlify', 'Config', 'config.json'),
    '{"userId":"u1","users":{"u1":{"name":"Tester","auth":{"token":"t"}}}}');
  return { tmp, dir, put, kit, env, calls, installCli, logIn, cli, ctl, openLog, nodehome };
}

async function open(w, screen) {
  const work = w.dir('work-' + screen);
  const server = spawn('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(w.kit, 'lib', 'dash_server.ps1'),
    '-Screen', screen, '-WorkDir', work], { env: w.env, cwd: w.tmp, stdio: 'ignore' });
  const ready = path.join(work, 'ready');
  for (let i = 0; i < 200 && !fs.existsSync(ready); i++) await sleep(100);
  const [port, token] = fs.readFileSync(ready, 'utf8').split(' ');
  const profile = w.dir('edge-' + screen);
  const edge = spawn(EDGE, ['--headless=new', '--remote-debugging-port=0', '--user-data-dir=' + profile, '--no-first-run', '--disable-extensions',
    '--no-default-browser-check', 'about:blank'], { stdio: 'ignore' });
  const portFile = path.join(profile, 'DevToolsActivePort');
  for (let i = 0; i < 200 && !fs.existsSync(portFile); i++) await sleep(100);
  await sleep(300);
  const dport = fs.readFileSync(portFile, 'utf8').split('\n')[0];
  const targets = await (await fetch(`http://127.0.0.1:${dport}/json/list`)).json();
  const ws = new WebSocket(targets.find((t) => t.type === 'page').webSocketDebuggerUrl);
  await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  let id = 0; const waiting = new Map(); const errors = [];
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && waiting.has(d.id)) { waiting.get(d.id)(d.result); waiting.delete(d.id); }
    if (d.method === 'Runtime.exceptionThrown') {
      const e = d.params.exceptionDetails, x = e.exception || {};
      const fields = ((x.preview || {}).properties || []).map((q) => q.name + '=' + q.value).join(',');
      const at = ((e.stackTrace || {}).callFrames || []).slice(0, 4).map((c) => c.functionName + ':' + c.lineNumber).join('<');
      errors.push(e.text + ' ' + x.description + ' {' + fields + '} ' + at);
    }
    if (d.method === 'Log.entryAdded' && d.params.entry.level === 'error' && !/favicon/.test(d.params.entry.url || '')) errors.push(d.params.entry.text);
  };
  const send = (method, params = {}) => new Promise((r) => { waiting.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
  await send('Runtime.enable'); await send('Log.enable'); await send('Page.enable');
  const js = async (expr) => (await send('Runtime.evaluate', { expression: expr, returnByValue: true })).result.value;
  await send('Page.navigate', { url: `http://127.0.0.1:${port}/?k=${token}` });
  let clicks = 0;
  const view = () => js('document.body.dataset.view || ""');
  return {
    js, view, errors, send,
    get clicks() { return clicks; },
    async until(name, ms = 40000) {
      const end = Date.now() + ms; let v = '';
      while (Date.now() < end) { v = await view(); if (v === name) return true; await sleep(100); }
      console.log('  (waited for view "' + name + '", still "' + v + '": ' + String(await js('document.body.innerText.slice(0,200)')).replace(/\s+/g, ' ') + ')');
      return false;
    },
    async click(dataId) {
      clicks++;
      return js(`(()=>{const e=document.querySelector('[data-id="${dataId}"]'); if(!e||e.disabled) return false; e.click(); return true;})()`);
    },
    has: (dataId) => js(`!!document.querySelector('[data-id="${dataId}"]')`),
    text: () => js('document.querySelector("main").innerText'),
    typing: () => js('[...document.querySelectorAll("input,textarea")].filter(e=>e.required || (e.type==="text" && !e.value)).length'),
    async shot(file, width, height = 900) {
      await send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
      await sleep(250);
      // clientWidth, not innerWidth: a vertical scroll bar takes room away from the page
      const wide = await js('document.documentElement.scrollWidth > document.documentElement.clientWidth + 1');
      if (shots) { const r = await send('Page.captureScreenshot', { captureBeyondViewport: true }); fs.writeFileSync(path.join(shots, file), Buffer.from(r.data, 'base64')); }
      await send('Emulation.clearDeviceMetricsOverride');
      return !wide;
    },
    async close() { try { ws.close(); } catch (e) {} edge.kill(); server.kill(); await sleep(300); },
  };
}

async function main() {
  if (!EDGE) { console.log('FAIL Edge not found'); process.exit(1); }
  if (shots) fs.mkdirSync(shots, { recursive: true });

  // 1. first run on a fresh PC: no click at all until the home screen
  let w = world('first');
  let p = await open(w, 'home');
  if (!(await p.until('home'))) { check('first run reaches home by itself', false); await p.close(); return; }
  check('first run reaches home by itself', true);
  check('first run installed the tool', fs.existsSync(w.cli));
  check('first run opened the login page by itself', /app\.netlify\.com\/authorize/.test(fs.existsSync(w.openLog) ? fs.readFileSync(w.openLog, 'utf8') : ''));
  check('first run took 0 clicks', p.clicks === 0);
  check('home has nothing to type', (await p.typing()) === 0);
  for (const width of [400, 760, 1200]) check(`home has no sideways scroll at ${width}`, await p.shot(`home-${width}.png`, width));

  // 2. publish a folder: [올리기] -> [미리보기] -> [진짜 공개]
  w.logIn();
  const site = w.dir('picked');
  w.put(path.join(site, 'index.html'), '<h1>hi</h1>');
  await p.click('deploy');
  check('choosing a folder goes straight to the target screen', await p.until('target'));
  check('target screen has nothing to type', (await p.typing()) === 0);
  check('target screen fits 400', await p.shot('target-400.png', 400));
  await p.js(`window.__real = window.fetch; window.fetch = (u, o) => u === '/api/run' ? new Promise((r) => setTimeout(r, 1500)).then(() => window.__real(u, o)) : window.__real(u, o)`);
  await p.click('preview');
  check('the upload screen says to keep the window open', (await p.until('working')) && /창을 닫지 마세요/.test(await p.text()));
  check('preview result', await p.until('result'));
  await p.js('window.fetch = window.__real');
  check('preview address shown', /d1--my-site\.netlify\.app/.test(await p.text()));
  check('result screenshot', await p.shot('result-760.png', 760));
  await p.click('republish');
  await sleep(300);
  check('publish result', await p.until('result') && /https:\/\/my-site\.netlify\.app/.test(await p.text()));
  const deploys = w.calls().filter((c) => c.argv[0] === 'deploy');
  check('published with --prod to the same site', deploys.length === 2 && deploys[1].argv.includes('--prod') && deploys[1].argv.join(' ').includes('--site ' + deploys[0].argv[deploys[0].argv.indexOf('--site') + 1]));
  check('publishing took 3 clicks in the window', p.clicks === 3, String(p.clicks));
  check('only one new site was made', w.calls().filter((c) => c.argv[0] === 'sites:create').length === 1);

  // 3. practice: one click
  await p.click('home');
  await p.until('home');
  const before = p.clicks;
  await p.click('practice');
  check('practice needs one click', (await p.until('result')) && p.clicks === before + 1);
  check('practice says that a site was made in the account', /연습용 사이트/.test(await p.text()));

  // 4. a project that builds: one yes before the folder's own programs run
  await p.click('home'); await p.until('home');
  fs.rmSync(site, { recursive: true, force: true });
  w.put(path.join(site, 'netlify.toml'), '[build]\r\ncommand = "npm run build"\r\npublish = "out"\r\n');
  w.put(path.join(site, 'package.json'), '{"devDependencies":{"x":"1"}}');
  await p.click('deploy');
  check('a build project asks before running anything', (await p.until('runcheck')) && /npm run build/.test(await p.text()));
  check('run check screen fits 400', await p.shot('runcheck-400.png', 400));
  check('nothing ran before the yes', !fs.existsSync(path.join(site, 'node_modules')) && w.calls().filter((c) => c.argv[0] === 'build').length === 0);
  await p.click('run-build');
  check('build project reaches the target screen after the yes', await p.until('target'));
  check('parts were installed and the project built', fs.existsSync(path.join(site, 'node_modules')) && fs.existsSync(path.join(site, 'out', 'index.html')));
  // the source may have changed since: picking the folder again must build again
  await p.click('home'); await p.until('home');
  await p.click('deploy'); await p.until('runcheck'); await p.click('run-build'); await p.until('target');
  check('the same project is built again on the next upload', w.calls().filter((c) => c.argv[0] === 'build').length === 2, String(w.calls().filter((c) => c.argv[0] === 'build').length));

  // a folder that may need a build offers its finished folder as a button
  await p.click('home'); await p.until('home');
  fs.rmSync(site, { recursive: true, force: true });
  w.put(path.join(site, 'index.html')); w.put(path.join(site, 'package.json'), '{"scripts":{"build":"x"}}');
  w.put(path.join(site, 'dist', 'index.html'));
  await p.click('deploy');
  check('finished folder is offered on the target screen', (await p.until('target')) && (await p.has('suggest')));

  // 5. key file: blocked, no publish button
  await p.click('home'); await p.until('home');
  fs.rmSync(site, { recursive: true, force: true });
  w.put(path.join(site, 'index.html')); w.put(path.join(site, 'server.pem'));
  await p.click('deploy');
  check('key file is blocked', (await p.until('blocked')) && !(await p.has('preview')) && !(await p.has('publish')) && /server\.pem/.test(await p.text()));

  // a link that points somewhere else on this PC is blocked like a key file
  await p.click('home'); await p.until('home');
  fs.rmSync(path.join(site, 'server.pem'));
  fs.symlinkSync(w.dir('private'), path.join(site, 'docs'), 'junction');
  await p.click('deploy');
  check('a folder link is blocked', (await p.until('blocked')) && !(await p.has('preview')) && /docs/.test(await p.text()));
  fs.rmdirSync(path.join(site, 'docs'));

  // 6. a suspicious name is shown, but needs no extra click
  await p.click('home'); await p.until('home');
  w.put(path.join(site, 'reset-password.js'));
  await p.click('deploy');
  check('suspicious name is listed on the target screen', (await p.until('target')) && /reset-password\.js/.test(await p.text()));
  await p.click('preview');
  check('and one click still publishes the preview', await p.until('result'));
  // a new suspicious file after the list was shown: publishing stops and says so
  w.put(path.join(site, 'secret-late.txt'));
  await p.click('republish');
  check('a late suspicious file stops the publish', (await p.until('error')) && /비밀/.test(await p.text()));
  // that refusal is a 400 on purpose: take exactly that one entry out of the script-error list
  const refused = p.errors.findIndex((e) => /status of 400/.test(e));
  if (refused >= 0) p.errors.splice(refused, 1);
  await p.click('retry');
  check('retry lists the new file', (await p.until('target')) && /secret-late\.txt/.test(await p.text()));

  // 7. the other screens open, and a failure is shown as a failure
  await p.click('home'); await p.until('home');
  await p.click('sites');
  check('site list', (await p.until('sites')) && /my-site/.test(await p.text()));
  fs.writeFileSync(w.ctl, '{"longName":true}');
  await p.click('home'); await p.until('home');
  await p.click('sites'); await p.until('sites');
  check('a 63-letter site name fits the list at 320', await p.shot('sites-long-320.png', 320));
  await p.click('home'); await p.until('home');
  await p.click('deploy'); await p.until('target');
  await p.js('document.querySelectorAll("details").forEach((d) => { d.open = true; })');
  check('a 63-letter site name fits the target screen at 320', await p.shot('target-long-320.png', 320));
  // a brand new account: nothing to pick from, and that is not an error
  fs.writeFileSync(w.ctl, '{"noSites":true}');
  await p.click('home'); await p.until('home');
  await p.click('sites');
  check('an account with no sites shows an empty list', (await p.until('sites')) && /아직 사이트가 없어요/.test(await p.text()));
  await p.click('home'); await p.until('home');
  await p.click('deploy');
  check('and the first upload offers a new site', (await p.until('target')) && /새 사이트/.test(await p.text()));
  fs.writeFileSync(w.ctl, '{}');
  // the folder carries a note about a site that is gone: the window falls back to its own record
  w.put(path.join(site, '.netlify', 'state.json'), '{"siteId":"gone-site"}');
  w.put(path.join(w.env.KIT_DATA_DIR, 'folders.json'), JSON.stringify([{ dir: site, siteId: 's1' }]));
  await p.click('home'); await p.until('home');
  await p.click('deploy');
  check('a stale note in the folder does not start another new site', (await p.until('target')) && /이 폴더가 올라갔던 사이트/.test(await p.text()));
  fs.rmSync(path.join(site, '.netlify'), { recursive: true });
  fs.writeFileSync(w.ctl, '{}');
  await p.click('home'); await p.until('home');
  await p.click('diag');
  check('diagnosis', (await p.until('diag')) && /Node/.test(await p.text()));
  await p.click('home'); await p.until('home');
  fs.writeFileSync(w.ctl, '{"fail":"net"}');
  await p.click('sites');
  check('no internet shows the error screen', (await p.until('error')) && /인터넷/.test(await p.text()));
  check('error screen fits 400', await p.shot('error-400.png', 400));
  // 7b. looking after a site: every screen opens, a removal asks first
  fs.writeFileSync(w.ctl, '{}');
  await p.click('home'); await p.until('home');
  await p.click('sites'); await p.until('sites');
  await p.click('manage');
  check('manage screen', (await p.until('manage')) && (await p.has('env')) && (await p.has('logs')));
  check('manage screen fits 400', await p.shot('manage-400.png', 400));
  await p.click('env');
  check('env names are shown, values are not', (await p.until('env')) && /API_KEY/.test(await p.text()) && !/hidden-value/.test(await p.text()));
  check('env screen fits 400', await p.shot('env-400.png', 400));
  const unsets = () => w.calls().filter((c) => c.argv[0] === 'env:unset').length;
  await p.click('env-remove');
  check('removing a value asks first', (await p.until('ask')) && unsets() === 0);
  await p.click('yes');
  check('after yes it is removed and the list returns', (await p.until('env')) && unsets() === 1);
  await p.js('document.querySelector(\'[data-id="env-name"]\').value="NEW_ONE"; document.querySelector(\'[data-id="env-value"]\').value="v1"');
  await p.click('env-save');
  await sleep(300);
  check('a new value is saved', (await p.until('env')) && w.calls().filter((c) => c.argv[0] === 'env:set').length === 1);
  for (const [id, name, pattern] of [['deploys', 'deploys', /완료/], ['functions', 'functions', /hello/], ['logs', 'logs', /hello from function/]]) {
    await p.click('back'); await p.until('manage');
    await p.click(id);
    check(name + ' screen', (await p.until(name)) && pattern.test(await p.text()));
    check(name + ' screen fits 400', await p.shot(name + '-400.png', 400));
  }

  // 7c. running on this PC: a yes, a running server with its address, stop
  await p.click('home'); await p.until('home');
  fs.rmSync(site, { recursive: true, force: true });
  w.put(path.join(site, 'index.html'));
  const runs = () => w.calls().filter((c) => c.argv[0] === 'dev').length;
  await p.click('local');
  check('local run asks what to do before running', (await p.until('local')) && runs() === 0);
  check('local screen fits 400', await p.shot('local-400.png', 400));
  await p.click('local-dev');
  check('running screen', await p.until('running'));
  for (let i = 0; i < 100 && !(await p.js('!document.querySelector(\'[data-id="local-open"]\').hidden')); i++) await sleep(100);
  check('address can be opened', await p.js('!document.querySelector(\'[data-id="local-open"]\').hidden'));
  check('running screen fits 400', await p.shot('running-400.png', 400));
  await p.click('home'); await p.until('home');
  check('home shows that something is running', /실행 중인 서버 보기/.test(await p.text()));
  await p.click('local'); await p.until('running');
  await p.click('local-stop');
  for (let i = 0; i < 100 && !/중지했어요/.test(await p.text()); i++) await sleep(100);
  check('stopped', /중지했어요/.test(await p.text()));

  // 7d. a project netlify has to run in: nothing happens before the trust answer
  await p.click('home'); await p.until('home');
  w.put(path.join(site, 'package.json'), '{}');
  w.put(path.join(site, 'netlify', 'functions', 'a.js'));
  const sent = () => w.calls().filter((c) => c.argv[0] === 'deploy').length;
  const before7d = sent();
  await p.click('deploy');
  check('trust question first', (await p.until('fullcheck')) && sent() === before7d);
  check('trust screen fits 400', await p.shot('fullcheck-400.png', 400));
  await p.click('trust');
  check('then the target screen', await p.until('target'));
  await p.click('preview');
  check('and it uploads', (await p.until('result')) && sent() === before7d + 1);

  check('no script errors (first world)', p.errors.length === 0, p.errors.join(' | '));
  await p.close();

  // 8. remove: nothing happens by itself, one click removes
  w = world('remove');
  w.installCli(); w.logIn();
  p = await open(w, 'remove');
  check('remove screen waits', (await p.until('remove')) && fs.existsSync(w.cli));
  check('remove screen fits 400', await p.shot('remove-400.png', 400));
  await p.click('remove-go');
  check('one click removes', (await p.until('removed')) && p.clicks === 1 && !fs.existsSync(w.cli));
  check('no script errors (remove)', p.errors.length === 0, p.errors.join(' | '));
  await p.close();

  // 8b. a failed automatic install: [다시 시도] really installs
  w = world('retry');
  w.logIn();
  w.put(w.env.KIT_FAKE_NPMFAIL);
  p = await open(w, 'home');
  check('failed install shows the error', await p.until('error'));
  fs.rmSync(w.env.KIT_FAKE_NPMFAIL);
  await p.click('retry');
  check('retry installs the tool', (await p.until('home')) && fs.existsSync(w.cli) && p.clicks === 1);
  await p.close();

  // 8c. things that go wrong must say so
  w = world('edges');
  w.logIn();
  w.installCli();
  p = await open(w, 'home');
  await p.until('home');
  const slow = (path, ms) => p.js(`window.__real = window.__real || window.fetch; window.fetch = (u, o) => u === '${path}' ? new Promise((r) => setTimeout(r, ${ms})).then(() => window.__real(u, o)) : window.__real(u, o)`);
  const plain = () => p.js('window.fetch = window.__real || window.fetch');
  await p.js(`window.__real = window.fetch; window.fetch = (u, o) => u === '/api/run' ? Promise.resolve(new Response('{"err":"server"}', { status: 500 })) : window.__real(u, o)`);
  await p.click('sites');
  check('a broken reply ends as an error, not an endless wait', (await p.until('error', 10000)) && /도우미가 요청을 처리하지 못했어요/.test(await p.text()));
  await plain();

  await p.click('home'); await p.until('home');
  await p.click('sites'); await p.until('sites');
  await p.click('manage'); await p.until('manage');
  await p.click('env'); await p.until('env');
  check('team values are shown apart, without a delete button', /팀 전체에 설정된 값/.test(await p.text()) && /TEAM_WIDE/.test(await p.text()) && (await p.js('document.querySelectorAll(\'[data-id="env-remove"]\').length')) === 2);
  const pasted = await p.js(`(()=>{const v=document.querySelector('[data-id="env-value"]'); const data=new DataTransfer(); data.setData('text','line1\\nline2'); const e=new ClipboardEvent('paste',{clipboardData:data,cancelable:true,bubbles:true}); v.dispatchEvent(e); return e.defaultPrevented;})()`);
  check('a value with several lines is not silently flattened', pasted === true && /줄바꿈이 사라져요/.test(await p.text()));
  await p.js('document.querySelector(\'[data-id="env-name"]\').value="MODE"; document.querySelector(\'[data-id="env-value"]\').value="v2"');
  await p.click('env-save');
  check('overwriting says every environment changes', (await p.until('ask')) && /모두 새 값으로/.test(await p.text()));
  await p.click('no'); await p.until('env');

  // pressing on while the home screen is still loading must keep the newer screen
  await p.click('back'); await p.until('manage');
  await slow('/api/local', 1500);
  await p.click('home');
  await sleep(300);
  await p.click('env');
  await sleep(3000);
  check('a late home screen does not cover the screen chosen after it', (await p.view()) === 'env', await p.view());
  await plain();

  await p.click('home'); await p.until('home');
  await p.click('sites'); await p.until('sites');
  fs.writeFileSync(w.ctl, '{"nameTaken":true}');
  await p.click('new-site'); await p.until('newsite');
  await p.click('create');
  check('a name changed by Netlify is told', (await p.until('created')) && /이미 쓰는 이름/.test(await p.text()));
  check('new name notice fits 400', await p.shot('created-400.png', 400));
  check('no script errors (edges)', p.errors.length === 0, p.errors.join(' | '));
  await p.close();

  // 9. no Node.js: one click installs it and everything continues
  w = world('nonode');
  w.env.KIT_NODE = path.join(w.nodehome, 'node.exe');
  w.logIn();
  p = await open(w, 'install');
  check('missing Node screen', (await p.until('node')) && (await p.has('node-install')));
  check('node screen fits 400', await p.shot('node-400.png', 400));
  await p.click('node-install');
  check('after one click the tool gets installed and home appears', (await p.until('home', 90000)) && fs.existsSync(w.cli) && p.clicks === 1);
  check('no script errors (no node)', p.errors.length === 0, p.errors.join(' | '));
  await p.close();
}

main().catch((e) => { console.log('FAIL ' + (e && e.stack || e)); fail++; }).finally(async () => {
  // do not pile up fake PCs in %TEMP%; the browser may need a moment to let go of its files
  await sleep(1000);
  for (const tmp of worlds) {
    try { fs.rmSync(tmp, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }); } catch (e) { console.log('note: left behind ' + tmp); }
  }
  console.log(`ui: ${pass} passed, ${fail} failed`);
  process.exit(fail ? 1 : 0);
});
