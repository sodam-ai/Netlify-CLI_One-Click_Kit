// Stand-in for netlify-cli in tests. Records every call; behaviour comes from a control file.
const fs = require('fs');
const path = require('path');
const argv = process.argv.slice(2);
const log = process.env.KIT_FAKE_LOG;
const list = (d, base = '') => fs.readdirSync(d, { withFileTypes: true })
  .flatMap((e) => (e.isDirectory() ? list(path.join(d, e.name), base + e.name + '/') : [base + e.name]));
const seen = { argv, cwd: process.cwd(), site: process.env.NETLIFY_SITE_ID || '' };
if (argv[0] === 'deploy') {
  // what the real tool would be able to see and upload
  const after = (name) => (argv.includes(name) ? argv[argv.indexOf(name) + 1] : '');
  if (argv.includes('--no-build') && after('--dir')) seen.files = list(after('--dir')).sort();
  if (after('--functions')) seen.functions = list(after('--functions')).sort();
  seen.near = fs.readdirSync('.').sort();
  seen.toml = fs.existsSync('netlify.toml') ? fs.readFileSync('netlify.toml', 'utf8') : '';
}
if (log) fs.appendFileSync(log, JSON.stringify(seen) + '\n');
let ctl = {};
try { ctl = JSON.parse(fs.readFileSync(process.env.KIT_FAKE_CTL, 'utf8').replace(/^\uFEFF/, '')); } catch (e) {}
const out = (o) => console.log(JSON.stringify(o, null, 2));
const die = (msg) => { console.error(msg); process.exit(1); };
const arg = (name) => { const i = argv.indexOf(name); return i < 0 ? null : argv[i + 1]; };
const cmd = argv[0];

if (cmd === '--version') { console.log('netlify-cli/27.5.0 win32-x64 node-v26.7.0'); process.exit(0); }
if (ctl.fail === '401') die(' \u203a   Error: Unauthorized: could not retrieve project (401)');
if (ctl.fail === 'net') die('request to https://api.netlify.com failed, reason: getaddrinfo ENOTFOUND api.netlify.com');
if (ctl.fail === 'exit1') die('something went wrong');
if (ctl.hang && cmd === ctl.hang) setInterval(() => {}, 1000);
else {

if (cmd === 'login') {
  if (argv.includes('--request')) out({ ticket_id: 'tk_1', url: 'https://app.netlify.com/authorize?response_type=ticket&ticket=tk_1' });
  else {
    const status = ctl.loginStatus || 'authorized';
    if (status === 'authorized') {
      out({ status, user: { id: 'u1', email: 'tester@example.com', name: 'Tester' } });
      console.log('Status: authorized\nName: Tester\nEmail: tester@example.com');
    } else out({ status });
  }
} else if (cmd === 'logout') {
  console.log('Logged out');
} else if (cmd === 'sites:list' && ctl.longName) {
  // the longest name Netlify allows, with no place to break
  const name = 'a'.repeat(63);
  out(['s1', 's2'].map((id) => ({ id, name, ssl_url: 'https://' + name + '.netlify.app' })));
} else if (cmd === 'sites:list' && ctl.noSites) {
  // like the real tool: with no sites it prints nothing at all, even with --json
} else if (cmd === 'sites:list') {
  out([{ id: 's1', name: 'my-site', ssl_url: 'https://my-site.netlify.app', account_name: 'tester@example.com' }]);
} else if (cmd === 'api' && argv[1] === 'listSiteDeploys') {
  out([{ id: 'd1', state: 'ready', context: 'production', created_at: '2027-01-01T00:00:00Z', title: 'first', deploy_ssl_url: 'https://d1--my-site.netlify.app' }]);
} else if (cmd === 'api' && argv[1] === 'getSite') {
  const id = JSON.parse(arg('--data') || '{}').site_id;
  if (ctl.siteError) die(ctl.siteError);
  if (ctl.siteGone || (ctl.staleSite && id === ctl.staleSite)) die('JSONHTTPError: Not Found');
  out({ id: 's1', account_slug: 'team1' });
} else if (cmd === 'api' && argv[1] === 'getEnvVars') {
  // with a site: its own values; without: the team's. Values are sent, as the real one does
  const query = JSON.parse(arg('--data'));
  if (query.site_id) out(['MODE', 'API_KEY'].map((key) => ({ key, values: [{ context: 'production', value: 'hidden-value' }] })));
  else if (ctl.teamDenied) die('JSONHTTPError: Forbidden');
  else out([{ key: 'TEAM_WIDE', values: [{ context: 'all', value: 'hidden-value' }] }, { key: 'MODE', values: [] }]);
} else if (cmd === 'api' && argv[1] === 'searchSiteFunctions') {
  out([{ functions: [{ name: 'hello' }, { n: 'bye' }] }]);
} else if (cmd === 'api') {
  out([{ slug: 'team1', name: 'Team One' }]);
} else if (cmd === 'env:set') {
  console.log('Set environment variable ' + argv[argv.length - 2] + '=' + argv[argv.length - 1]);
} else if (cmd === 'env:unset') {
  console.log('Unset environment variable');
} else if (cmd === 'logs') {
  console.log('12:00 hello from function, contact tester@example.com');
} else if (cmd === 'dev' || cmd === 'functions:serve') {
  // a server with a child of its own, as the real one has
  const child = require('child_process').spawn(process.execPath, ['-e', 'setInterval(() => {}, 1000)'], { stdio: 'ignore' });
  console.log('child ' + child.pid);
  console.log(cmd === 'dev' ? 'Local dev server ready: http://localhost:8888' : 'Functions server is listening on 9999');
  setInterval(() => {}, 1000);
} else if (cmd === 'sites:create') {
  const name = arg('--name') + (ctl.nameTaken ? '-482' : '');
  out({ id: 'new-' + name, name, ssl_url: 'https://' + name + '.netlify.app' });
} else if (cmd === 'build') {
  if (ctl.buildFail) die(ctl.buildFail);
  if (!ctl.buildNoOutput) {
    fs.mkdirSync('out', { recursive: true });
    fs.writeFileSync(path.join('out', 'index.html'), '<h1>built</h1>');
    if (ctl.buildMakesKey) fs.writeFileSync(path.join('out', 'server.pem'), 'x');
  }
  console.log('Build complete');
} else if (cmd === 'deploy') {
  if (ctl.failDeploy) die(ctl.failDeploy === true ? 'something went wrong' : ctl.failDeploy);
  if (ctl.staleSite && arg('--site') === ctl.staleSite) die('Error: Project not found');
  if (ctl.slow) { const end = Date.now() + ctl.slow; while (Date.now() < end) {} }
  const site = arg('--site');
  const r = { site_id: site, site_name: ctl.nameTaken ? String(site).replace(/^new-/, '') : 'my-site', deploy_id: 'd1', deploy_url: 'https://d1--my-site.netlify.app', logs: 'https://app.netlify.com/projects/my-site/deploys/d1' };
  if (argv.includes('--prod')) r.url = 'https://my-site.netlify.app';
  out(r);
} else die('unknown command ' + cmd);
}
