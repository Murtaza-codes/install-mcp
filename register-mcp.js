// register-mcp.js - add or replace one MCP server in Claude Desktop's config on Windows.
//   node register-mcp.js inspect
//   node register-mcp.js apply <name> <command|@node> [args...]
// env KNOWN_SERVERS=a,b,c   servers Claude Desktop already runs (from get_device_info); marks the active file
// env MCP_ENV=K=V;K2=V2     optional non-secret env vars for the server
const fs = require('fs');
const path = require('path');

const [mode, name, command, ...args] = process.argv.slice(2);
const L = process.env.LOCALAPPDATA || '';
const R = process.env.APPDATA || '';
const known = (process.env.KNOWN_SERVERS || '').split(',').map(s => s.trim().toLowerCase()).filter(Boolean);

function sub(dir, re) {
  try { return fs.readdirSync(dir).filter(n => re.test(n)).map(n => path.join(dir, n)); } catch { return []; }
}
// Microsoft Store (MSIX) builds can use any of these; the classic installer uses the last one.
const candidates = [
  ...sub(path.join(L, 'Claude-Data'), /^claude_/i).map(d => path.join(d, 'claude_desktop_config.json')),
  ...sub(path.join(L, 'Packages'), /^Claude_/i).map(d => path.join(d, 'LocalCache', 'Roaming', 'Claude', 'claude_desktop_config.json')),
  path.join(R, 'Claude', 'claude_desktop_config.json'),
];

function read(p) {
  try {
    const text = fs.readFileSync(p, 'utf8').replace(/^\uFEFF/, '');
    return { ok: true, json: text.trim() ? JSON.parse(text) : {}, mtime: fs.statSync(p).mtimeMs };
  } catch (e) { return { ok: false, err: e.code || e.message }; }
}

const files = [];
for (const p of candidates) {
  if (!fs.existsSync(p)) { if (mode === 'inspect') console.log('missing    : ' + p); continue; }
  const r = read(p);
  if (!r.ok) { console.log('unreadable : ' + p + ' (' + r.err + ') - will not touch'); continue; }
  const names = Object.keys((r.json && r.json.mcpServers) || {});
  const hits = names.filter(n => known.includes(n.toLowerCase())).length;
  if (mode === 'inspect') console.log('found      : ' + p + '\n             servers=[' + names.join(', ') + '] modified=' + new Date(r.mtime).toISOString());
  files.push({ p, json: r.json, hits });
}

let why, targets;
const active = files.filter(f => f.hits > 0);
if (active.length) { why = 'these files list the servers Claude Desktop already runs'; targets = active; }
else if (files.length) { why = 'no file lists the running servers, so every existing config file gets the entry'; targets = files; }
else {
  const dir = candidates.map(c => path.dirname(c)).find(d => fs.existsSync(d));
  why = dir ? 'no config file yet, creating one' : 'no Claude Desktop config location found';
  targets = dir ? [{ p: path.join(dir, 'claude_desktop_config.json'), json: {}, create: true }] : [];
}

if (mode === 'inspect') {
  console.log('plan       : ' + why);
  targets.forEach(t => console.log('target     : ' + t.p));
  process.exit(targets.length ? 0 : 3);
}

if (mode === 'apply') {
  if (!name || !command) { console.log('usage: apply <name> <command|@node> [args...]'); process.exit(2); }
  if (!targets.length) { console.log('Nothing written: ' + why); process.exit(3); }
  const entry = { command: command === '@node' ? process.execPath : command, args };
  if (process.env.MCP_ENV) {
    entry.env = {};
    for (const kv of process.env.MCP_ENV.split(';').filter(Boolean)) {
      const i = kv.indexOf('=');
      if (i > 0) entry.env[kv.slice(0, i)] = kv.slice(i + 1);
    }
  }
  const stamp = new Date().toISOString().replace(/[-:]/g, '').replace('T', '-').slice(0, 15);
  for (const t of targets) {
    if (!t.create) { const bak = t.p + '.bak-' + name + '-' + stamp; fs.copyFileSync(t.p, bak); console.log('backup     : ' + bak); }
    const json = t.json && typeof t.json === 'object' && !Array.isArray(t.json) ? t.json : {};
    json.mcpServers = json.mcpServers || {};
    const replaced = Object.prototype.hasOwnProperty.call(json.mcpServers, name);
    json.mcpServers[name] = entry;
    fs.writeFileSync(t.p, JSON.stringify(json, null, 2) + '\n', 'utf8');
    console.log((replaced ? 'replaced   : ' : 'added      : ') + name + ' in ' + t.p);
    console.log('servers now: [' + Object.keys(json.mcpServers).join(', ') + ']');
  }
  console.log('entry      : ' + JSON.stringify(entry));
  process.exit(0);
}

console.log('usage: inspect | apply <name> <command|@node> [args...]');
process.exit(2);
