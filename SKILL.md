---
name: install-mcp
description: Install a local MCP server into Claude Desktop on the person's linked Windows computer, starting from a website, GitHub repo, npm or PyPI link, README or package name. Use for /install-mcp.
---

# install-mcp

Install a local (stdio) MCP server into Claude Desktop on the person's own computer, starting from whatever they give: a project website, a GitHub repo, an npm or PyPI page, a README, or a package name. Assume the person is away from the computer (on their phone, in bed). Everything is done remotely: a launcher script is written to their Desktop, started with one double-click through computer use, and its log is read back.

Reply to the person in the language they write in. Keep progress messages short.

## Why it works this way (lessons from the first real install)

- `device_bash` runs in a Linux VM on the person's machine, not in Windows. It can't run Windows node/npm, and it can't read Claude Desktop's config (Claude's own data folders are protected and can't be granted). Use it only to write files into a connected folder (the Desktop) and to read logs back.
- Computer use grants File Explorer, Command Prompt and Terminal only at "click" tier: no typing, no keys. So commands can't be typed anywhere. The way to run something is to double-click a script file on the Desktop.
- Claude Desktop must be **fully quit** while its config is edited, because a running app can overwrite the file from memory. Quitting it cuts your connection to the computer for 1-2 minutes. So the script quits Claude, does the work, and starts Claude again itself.
- After Claude restarts, computer-use grants are gone. Run resolve/request access again before the next click.
- The Microsoft Store (MSIX) build of Claude Desktop can have up to three config files. A project's own setup CLI may refuse (`status: needs_human`) because it can't tell which one is active. The active file is the one whose `mcpServers` already lists the servers that `get_device_info.localMcpServers` reports. `register-mcp.js` below uses exactly that rule.
- Check runtime versions before running anything: an old Node (24.18 vs `engines` ^24.22.1) made the first attempt fail after Claude had already been closed.

## Workflow

Make a task list: Research, Check computer, Write scripts, Run, Verify, Report.

### 1. Research the server (cloud side, nothing changes on the computer)

1. Fetch what the person gave (WebFetch; for GitHub also the README and any docs/installation page; use raw.githubusercontent.com or `gh` if a page won't load). Find:
   - the official package and where it lives (npm, PyPI, Docker image, release binary)
   - the server start command (`npx -y <pkg> mcp`, `uvx <pkg>`, `docker run -i --rm <image>`, ...)
   - whether the project ships its own setup CLI (`setup --client claude_desktop` and the like)
   - runtime requirements and any env vars or API keys
2. Check it is the real project: the package name matches the repo's own docs, the repo is the official one, no look-alike name. If something looks off (typosquat, brand-new package, an installer that pipes a script from an unknown host into a shell), stop and tell the person before installing anything.
3. Inspect the package in the cloud `Bash`, in a scratch directory:
   - npm: `npm view <pkg> version engines bin --json`, then `npx --yes <pkg>@<version> --help`. If it has a setup command: `... setup --help` and `... setup --client claude_desktop --dry-run`. Note the non-interactive flag (`--yes`, `-y`, `--non-interactive`), the server name it registers, and the exact start command.
   - PyPI: `pip download --no-deps <pkg>==<version>` and read `Requires-Python` and the console-script names.
4. Pin the exact latest stable version.

API keys and tokens never go into a file from you. Leave a placeholder value in the config and tell the person which file and key to fill in, or ask them to set it as a user environment variable.

A remote MCP server (a URL, not a command) isn't installed this way. Tell the person to add it in Claude Desktop under Settings, Connectors. If they want it as a local entry, bridge it with command `npx`, args `-y mcp-remote <url>`.

### 2. Check the computer

1. Call `get_device_info`. Note `platform` and the names in `localMcpServers` (they mark the active config file). If the server is already there and `announced`, say it is already installed and stop.
2. Ask once for the Desktop folder: `device_request_folder_access(["~/Desktop"])`, reason: to save the installer script and its log.
3. For macOS, see the last section.

### 3. Node or Python too old or missing

The script checks the runtime itself against the package's `engines` range. If the computer may need an upgrade:

- Ask the person first (AskUserQuestion), naming the file, source and size, for example: node-v24.24.0-x64.msi, about 33 MB, from nodejs.org, checked against its official SHA-256.
- Get the version and hash in the cloud Bash: `curl -s https://nodejs.org/dist/index.json` (newest LTS that satisfies `engines`), then `curl -s https://nodejs.org/dist/vX.Y.Z/SHASUMS256.txt | grep x64.msi`. Put them in `NODE_FULL` and `NODE_SHA`. Leave `NODE_SHA` empty if the person did not approve, so the script stops before closing Claude.
- The script downloads from nodejs.org, with npmmirror.com as a fallback (useful in China), verifies the SHA-256, and runs `msiexec /i ... /passive /norestart`. That raises a Windows admin (UAC) prompt you cannot see or click. Tell the person beforehand to click Yes on the computer. msiexec exit code 0 or 3010 means success, 1602 means they cancelled.
- Python servers follow the same pattern with `uv` (ask before installing uv): `uv tool install <pkg>==<version>`, then register the absolute exe in `%USERPROFILE%\.local\bin`.

### 4. Write the two scripts to the Desktop

Write them with `device_bash` into `$HOME/mnt/Desktop/`:

- `install-mcp-<server>.bat`: the launcher (template below). Fill in its `set` lines.
- `register-mcp.js`: safe config editor (template below). Copy it unchanged.

Then convert the .bat to CRLF with `sed -i 's/$/\r/' install-mcp-<server>.bat`, and run `node --check register-mcp.js` (the VM has node). If you change the JS, first test it in the cloud Bash against fake config files: set LOCALAPPDATA, APPDATA and KNOWN_SERVERS to temporary values.

What the config entry points at: the package is installed globally at the pinned version, and the entry uses absolute paths (`node.exe` plus the package's bin script). Claude then starts it fast, and it doesn't depend on the npx cache. Read `BIN_REL` from `bin` in `npm view <pkg> bin`, using backslashes.

If the project has its own setup CLI, put its arguments in `SETUP_ARGS`. The script still registers the server afterwards with `register-mcp.js` under the same name, because the setup CLI may stop with `needs_human`, write to the wrong file, or pin the npx cache. Use the server name the setup CLI's dry run showed, so you don't end up with two entries.

Batch-file rules that caused bugs before:

- Run `npm`, `npx` and `uvx` with `call`. They are .cmd files, and without `call` the script ends there.
- Leave a space before `>>` when a line ends in a number or variable: `echo code: %ERRORLEVEL% >> "%LOG%"`. Otherwise `1>>` is read as a handle redirect.
- No parentheses in `echo` text inside `if (...)` blocks.
- ASCII only. Never echo `NODE_RANGE` unquoted, because it contains `|` and `>`.

### 5. Run it

1. Tell the person with SendUserMessage what's about to happen: Claude Desktop will close and reopen, the connection drops for 1-2 minutes, and, if Node is being upgraded, they must click Yes on a Windows admin prompt.
2. Computer use: `computer_resolve_access(["File Explorer","Command Prompt","Terminal"])`, then `computer_request_access` with the returned entries, `willHide` and `screenshotFiltering` passed verbatim, plus a one-line reason.
3. Call `computer_open_application("File Explorer")`, because another app in front blocks clicks. Take a screenshot at scale 0.6, find the .bat icon on the desktop, and double-click it using coordinates in the full frame the screenshot reports. If a finished script window from an earlier run is open, click its X first.
4. Take one screenshot to confirm the script window opened, then call `computer_release_lock` immediately, before the script closes Claude.

### 6. Watch and verify

1. Read the log: `tr -d '\r' < "$HOME/mnt/Desktop/install-mcp-<server>-log.txt" | grep -v '^npm warn' | tail -40`. Once Claude quits, the device disconnects. Wait about 60 seconds in the cloud Bash (`sleep 60`), then read the log again.
2. Call `get_device_info` again. The new server should be in `localMcpServers` with state `announced`. On `failed` or `retrying`, read `lastErrorUntrustedServerOutput`, fix the cause (path, runtime, missing env), and re-run only what's needed.
3. If the person interrupts or says to stop, stop and wait for them.

### 7. Report

Briefly cover:

- what is installed and its state
- what changed: runtime version, which config file(s), where the `.bak-<server>-<time>` backups are
- what is left for the person: an API key placeholder, optional extras
- which files are on the Desktop for them to delete

To undo: copy the backup over the config file while Claude Desktop is fully quit.

## Template: install-mcp-SERVER.bat (Windows)

```bat
@echo off
setlocal EnableExtensions
rem ======== fill in ========
set "SERVER=rea"
set "PKG=rea-agents"
set "VERSION=7.0.0"
set "BIN_REL=scripts\rea.mjs"
set "SERVER_ARGS=mcp"
set "KNOWN_SERVERS=drawio,openflowkit,velorn"
set "NODE_RANGE=^22.23.4 || ^24.22.1 || >=26.12.1"
set "NODE_FULL=24.24.0"
set "NODE_SHA="
set "SETUP_ARGS="
rem NODE_SHA = SHA-256 of node-vNODE_FULL-x64.msi, only if the person approved a Node upgrade
rem SETUP_ARGS = the project's own setup command, e.g. setup --client claude_desktop --yes
rem =========================
title Install MCP server %SERVER%
cd /d "%~dp0"
set "LOG=%~dp0install-mcp-%SERVER%-log.txt"
set "PS=powershell -NoProfile -ExecutionPolicy Bypass -Command"
set "NODEMSI=%TEMP%\node-v%NODE_FULL%-x64.msi"

echo ===== install %SERVER% started %DATE% %TIME% ===== > "%LOG%"
echo Installing MCP server %SERVER%. Log: %LOG%
echo Node.js before: >> "%LOG%"
node --version >> "%LOG%" 2>&1

rem ---- 1. Node.js version, upgrade only if approved ----
call :nodecheck
if not errorlevel 1 goto :nodeok
if "%NODE_SHA%"=="" (
  echo [ERROR] Node.js is missing or too old and no upgrade was approved. Nothing changed. >> "%LOG%"
  goto :finish
)
echo ===== Upgrading Node.js to %NODE_FULL% ===== >> "%LOG%"
%PS% "$ProgressPreference='SilentlyContinue'; $out='%NODEMSI%'; $sha='%NODE_SHA%'.ToLower(); $f='node-v%NODE_FULL%-x64.msi'; foreach ($u in @('https://nodejs.org/dist/v%NODE_FULL%/'+$f, 'https://npmmirror.com/mirrors/node/v%NODE_FULL%/'+$f)) { try { 'Downloading ' + $u; Invoke-WebRequest -Uri $u -OutFile $out -UseBasicParsing -TimeoutSec 900; $h=(Get-FileHash $out -Algorithm SHA256).Hash.ToLower(); if ($h -eq $sha) { 'SHA-256 OK'; exit 0 }; 'SHA-256 mismatch: ' + $h; Remove-Item $out -Force } catch { 'Download failed: ' + $_.Exception.Message } }; exit 1" >> "%LOG%" 2>&1
if errorlevel 1 (
  echo [ERROR] No verified Node.js installer could be downloaded. Nothing changed. >> "%LOG%"
  goto :finish
)
echo.
echo   Installing Node.js %NODE_FULL% - click YES on the Windows admin prompt
start "" /wait msiexec /i "%NODEMSI%" /passive /norestart
echo msiexec exit code: %ERRORLEVEL% >> "%LOG%"
set "PATH=%ProgramFiles%\nodejs;%APPDATA%\npm;%PATH%"
call :nodecheck
if errorlevel 1 (
  echo [ERROR] Node.js is still too old. Nothing else changed. >> "%LOG%"
  goto :finish
)

:nodeok
echo Node.js in use: >> "%LOG%"
node --version >> "%LOG%" 2>&1

rem ---- 2. Install the server at a pinned version ----
echo ===== npm install -g %PKG%@%VERSION% ===== >> "%LOG%"
call npm install -g %PKG%@%VERSION% >> "%LOG%" 2>&1
for /f "delims=" %%p in ('npm prefix -g') do set "NPMPREFIX=%%p"
set "PKGDIR=%PKG:/=\%"
set "SCRIPT=%NPMPREFIX%\node_modules\%PKGDIR%\%BIN_REL%"
echo Server script: %SCRIPT% >> "%LOG%"
if not exist "%SCRIPT%" (
  echo [ERROR] Package did not install. Claude Desktop was not touched. >> "%LOG%"
  goto :finish
)

rem ---- 3. Find the Claude Desktop config in use ----
echo ===== Claude Desktop config files ===== >> "%LOG%"
node "%~dp0register-mcp.js" inspect >> "%LOG%" 2>&1
if errorlevel 1 (
  echo [ERROR] No Claude Desktop config location found. Claude Desktop was not touched. >> "%LOG%"
  goto :finish
)

rem ---- 4. Fully quit Claude Desktop ----
echo Waiting 10 seconds, then closing Claude Desktop... >> "%LOG%"
timeout /t 10 /nobreak >nul
%PS% "$p = Get-Process -Name claude -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -notlike '*\.local\*' }; if ($p) { $p | Stop-Process -Force; 'Closed Claude Desktop: ' + $p.Count + ' process(es)' } else { 'Claude Desktop was not running' }" >> "%LOG%" 2>&1
timeout /t 5 /nobreak >nul

rem ---- 5. The project's own setup command, if it has one ----
if "%SETUP_ARGS%"=="" goto :register
echo ===== %PKG% %SETUP_ARGS% ===== >> "%LOG%"
node "%SCRIPT%" %SETUP_ARGS% >> "%LOG%" 2>&1
echo setup exit code: %ERRORLEVEL% >> "%LOG%"

:register
rem ---- 6. Register with absolute paths, backing up each file it edits ----
echo ===== Registering %SERVER% ===== >> "%LOG%"
node "%~dp0register-mcp.js" apply "%SERVER%" @node "%SCRIPT%" %SERVER_ARGS% >> "%LOG%" 2>&1
echo register exit code: %ERRORLEVEL% >> "%LOG%"

rem ---- 7. Start Claude Desktop again ----
%PS% "$a = Get-StartApps | Where-Object { $_.Name -eq 'Claude' } | Select-Object -First 1; if ($a) { Start-Process explorer.exe -ArgumentList ('shell:AppsFolder\' + $a.AppID); 'Restarted Claude Desktop: ' + $a.AppID } else { 'Could not find Claude Desktop to restart' }" >> "%LOG%" 2>&1

:finish
echo ===== Finished %DATE% %TIME% ===== >> "%LOG%"
type "%LOG%"
echo.
echo Done. You can close this window.
pause >nul
exit /b 0

:nodecheck
node -e "const p=require('path');const s=require(p.join(p.dirname(process.execPath),'node_modules','npm','node_modules','semver'));process.exit(s.satisfies(process.version,process.argv[1])?0:1)" "%NODE_RANGE%" >nul 2>&1
exit /b %ERRORLEVEL%
```

For a uv/PyPI server, replace step 2 with `call uv tool install %PKG%==%VERSION%`, and in step 6 register `"%USERPROFILE%\.local\bin\<exe>.exe"` as the command instead of `@node "%SCRIPT%"`. For Docker: command `docker`, args `run -i --rm <image>`.

## Template: register-mcp.js

```js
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
```

## macOS (not yet tested)

Same plan with a `.command` shell script on the Desktop (`chmod +x` via device_bash), double-clicked in Finder. The config is `~/Library/Application Support/Claude/claude_desktop_config.json`. Quit Claude with `osascript -e 'quit app "Claude"'`, then `pkill -x Claude` if it is still running. Start it again with `open -a Claude`. Point `register-mcp.js` at that single path.
