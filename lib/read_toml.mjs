// Reads netlify.toml with netlify-cli's own reader and prints what the window needs:
// the build command to show and run, the publish folder, the redirects and headers to carry
// over, and whether the project needs things only netlify's own build and deploy would do.
// usage: node read_toml.mjs <@netlify/config/lib/parse.js> <netlify.toml>
import { pathToFileURL } from 'node:url';

const [parser, file] = process.argv.slice(2);
const { parseConfig } = await import(pathToFileURL(parser).href);
const { parseToml, serializeToml } = await import(new URL('./utils/toml.js', pathToFileURL(parser)).href);
const config = await parseConfig(file);

const out = { simple: true, netlifyOnly: false, command: '', publish: '', rules: '', base: '', codeDirs: [] };
const NAMES = ['build', 'context', 'plugins', 'functions', 'environment', 'redirects', 'headers', 'command', 'publish', 'base', 'edge_functions'];
// these only pick which tool versions Netlify's own machines use
const VERSION_PINS = ['NODE_VERSION', 'NPM_VERSION', 'NPM_FLAGS', 'YARN_VERSION', 'PNPM_VERSION'];
// control, invisible and text-reordering characters could make the screen show something else
const HIDDEN = /(?!\t)[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u;
const isTable = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

// netlify also accepts "Command", "[Build]" and the like; the window does not try to follow that
function table(v) {
  if (v === undefined) return {};
  if (!isTable(v)) { out.simple = false; return {}; }
  if (Object.keys(v).some((k) => NAMES.includes(k.toLowerCase()) && k !== k.toLowerCase())) out.simple = false;
  return v;
}
// netlify reads setting names in any capitals
function anyCase(part, name) {
  return Object.entries(isTable(part) ? part : {}).filter(([k]) => k.toLowerCase() === name).map(([, v]) => v);
}
// every way netlify lets a server code folder be written, [functions."*"] directory included
function codeFolders(part) {
  const functions = anyCase(part, 'functions');
  const inside = functions.flatMap((f) => [...anyCase(f, 'directory'), ...anyCase(f, '*').flatMap((w) => anyCase(w, 'directory'))]);
  return [...functions, ...inside, ...anyCase(part, 'edge_functions')].filter((v) => typeof v === 'string' && v !== '');
}
// a functions folder of its own, extra environment values: netlify would apply them, the window does not
function needsNetlify(part) {
  if (Object.keys(table(part.environment)).some((k) => !VERSION_PINS.includes(k))) return true;
  if (codeFolders(part).length > 0) return true;
  if (isTable(part.functions) && part.functions.directory !== undefined) return true;
  return part.edge_functions !== undefined && !Array.isArray(part.edge_functions);
}

const top = table(config);
const build = table(top.build);
for (const key of ['command', 'publish']) {
  if (build[key] === undefined) continue;
  if (typeof build[key] === 'string' && !HIDDEN.test(build[key])) out[key] = build[key];
  else out.simple = false;
}
const folder = (v) => typeof v === 'string' && !HIDDEN.test(v) && v !== '';
if (folder(build.base)) out.base = build.base;
const contexts = anyCase(top, 'context').flatMap((c) => Object.values(isTable(c) ? c : {}));
// wherever server code may be kept, so that the window never uploads it as pages
for (const part of [top, ...anyCase(top, 'build'), ...contexts, ...contexts.flatMap((c) => anyCase(c, 'build'))]) out.codeDirs.push(...codeFolders(part));
// every publish folder written anywhere netlify may take it from. netlify also reads "[Build]" or
// "Publish", and one written for a context takes the place of the [build] one
// a table written where a name belongs must not stop the reader: every local check depends on it
const shown = (v) => (typeof v === 'string' ? v : JSON.stringify(v));
const publishIn = (part) => anyCase(part, 'publish').map(shown);
out.otherPublish = [
  ...anyCase(top, 'build').flatMap(publishIn),
  ...contexts.flatMap((c) => [...publishIn(c), ...anyCase(c, 'build').flatMap(publishIn)]),
];
out.devPublish = anyCase(top, 'dev').flatMap(publishIn);
// netlify takes publish, and a second netlify.toml, from a base folder
const parts = [...anyCase(top, 'build'), ...contexts, ...contexts.flatMap((c) => anyCase(c, 'build'))];
out.bases = parts.flatMap((p) => anyCase(p, 'base')).filter(Boolean).map(shown);
if (build.base !== undefined || needsNetlify(top) || needsNetlify(build)) out.netlifyOnly = true;
if (top.plugins !== undefined && !(Array.isArray(top.plugins) && top.plugins.length === 0)) out.netlifyOnly = true;

// which context netlify picks depends on the branch, so any build setting in one counts
for (const value of Object.values(table(top.context))) {
  const entry = table(value);
  for (const part of [entry, table(entry.build)]) {
    // redirects and headers set for one context only would not be carried over
    if (['command', 'publish', 'base', 'plugins', 'redirects', 'headers'].some((k) => part[k] !== undefined) || needsNetlify(part)) out.netlifyOnly = true;
  }
}

const rules = {};
for (const key of ['redirects', 'headers']) if (top[key] !== undefined) rules[key] = top[key];
if (Object.keys(rules).length > 0) {
  const sorted = (v) => JSON.stringify(v, (k, x) => (isTable(x) ? Object.fromEntries(Object.entries(x).sort()) : x));
  // it has to read back as exactly these two settings, or nothing is written. Failing here must not
  // lose what was read above: the checks depend on it
  try {
    const text = serializeToml(rules);
    if (sorted(parseToml(text)) === sorted(rules)) out.rules = text;
    else out.simple = false;
  } catch { out.simple = false; }
}

// plain ASCII, so Windows PowerShell reads Korean text back unchanged
process.stdout.write(JSON.stringify(out).replace(/[\u007f-\uffff]/g, (c) => '\\u' + c.charCodeAt(0).toString(16).padStart(4, '0')));
