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
