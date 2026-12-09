# install-mcp

A Claude skill that installs a local MCP server into **Claude Desktop** on your Windows computer, starting from a project website, a GitHub repo, an npm or PyPI link, or just a package name. It is built for the case where you are not at the computer: Claude prepares a launcher script on your Desktop, starts it with one double-click through computer use, and reads the log back.

## Usage

Add `SKILL.md` to Claude as a skill, then in a chat that is linked to your computer:

```
/install-mcp https://github.com/morluto/rea
```

## What it does

1. Reads the project's install docs and checks that the package is the official one.
2. Tries the package in Claude's cloud workspace first (version, runtime needs, server command, setup flags) without touching your computer.
3. Writes a `.bat` launcher and a small config editor to your Desktop and runs them. The launcher:
   - checks the Node.js version and, only if you approve, downloads the official installer, verifies its SHA-256 and installs it (you click Yes on the Windows admin prompt)
   - installs the server at a pinned version
   - fully quits Claude Desktop, adds the server to the config file Claude actually uses (with a backup), and starts Claude again
4. Confirms the server shows up as running in Claude Desktop.

## Requirements

- Claude desktop app on the Windows computer, linked to the chat, with Computer use turned on
- Access to the Desktop folder (Claude asks once)

## Files

| File | What it is |
|---|---|
| `SKILL.md` | The skill itself, with both templates inside it |
| `install-mcp-template.bat` | The Windows launcher template on its own, for reading or running by hand |
| `register-mcp.js` | Safe Claude Desktop config editor: finds the active config file, backs it up and adds or replaces one MCP server |

Using `register-mcp.js` by hand (Claude Desktop must be fully closed):

```
set KNOWN_SERVERS=drawio,openflowkit
node register-mcp.js inspect
node register-mcp.js apply my-server @node "C:\path\to\server.mjs" mcp
```

## Notes

- Works with the Microsoft Store build of Claude Desktop, which can keep more than one config file.
- API keys are never written by Claude: a placeholder is left for you to fill in.
- To undo, copy the `.bak-<server>-<time>` backup over the config file while Claude Desktop is closed.
- macOS steps are included but not yet tested.

Made by Murtaza Akbari.
