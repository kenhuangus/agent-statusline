# agent-statusline

Session-awareness status lines for terminal coding agents on Windows: **Grok Build / Cursor agent**, **agy (Antigravity CLI)**, **Codex CLI**, **OpenCode** and **Claude Code**. Each agent gets a line at the bottom of its terminal UI that shows:

- **Context**: tokens in the context window against the model's limit, as a bar and a percentage.
- **Cost**: session cost (or credits), when the agent reports it.
- **Plan quota**: how much of each plan limit is **used** and how much is **left**, as a bar with both numbers spelled out, plus when it resets.
- **Activity**: a running turn timer (Grok, OpenCode) or the agent state (Codex).
- **`consider /compact`** in red once context reaches 85%.

Colours follow the `session-awareness` Claude Code mod: text is dim below 60%, yellow from 60% and red from 85%. In every bar, filled cells (`█`) are **used** and shaded cells (`░`) are **remaining**. Filled cells are green below 60%, so used and remaining stay distinguishable at low values.

```
Grok Build / Cursor agent
ctx ████░░░░░░ 82.4k/200.0k 41% · $1.37 · month ██░░░░░░░░ 20% used / 80% left · resets Jan 5 · turn 34s

agy (Antigravity CLI): line 1 = the active model group, line 2 = the other group
ctx █░░░░░░░░░ 120.0k/1.0M 12% · Gemini 5h █░░░░░░░ 6% used/94% left (resets 22:25) wk █░░░░░░░ 2% used/98% left (resets Dec 20)
Claude/GPT 5h ░░░░░░░░ 0% used/100% left wk ░░░░░░░░ 0% used/100% left

Codex CLI
ctx ███░░░░░░░ 82.4k/258.0k 32% · $0.41 · 5h ██░░░░░░ 23% used 77% left (resets 20:57) · wk █░░░░░░░ 7% used 93% left (resets Dec 20) · working

OpenCode (no plan quota: OpenCode doesn't expose provider rate limits)
ctx ████████░░ 82.4k/131.1k 63% · llama.cpp (local)/qwen4-35b-a3b · working 34s

Claude Code (session-awareness mod)
ctx ████░░░░░░ 82.4k/200.0k 41% · $1.37 · 5h 23% · 7d 7%
```

The repo also contains a `usage` command for any cmd window. It prints the Grok/Cursor plan limit with a used/remaining bar:

```
C:\> usage

  Plan: Pro  (monthly limit)
  [████████░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░]
  █ USED        19.8%
  ░ REMAINING   80.2%
  Resets:      Tue Jan 5, 23:49  (in 22d 5h)
  Period done:  28.2%  -> on/under pace
  Pay-as-you-go: disabled
```

## Contents

- [Supported agents](#supported-agents)
- [Requirements](#requirements)
- [Quick install](#quick-install)
- [Install per agent](#install-per-agent): [Grok Build / Cursor agent](#grok-build--cursor-agent) · [agy](#agy-antigravity-cli) · [Codex CLI](#codex-cli) · [OpenCode](#opencode) · [Claude Code](#claude-code) · [Cline](#cline-not-supported) · [`usage` command](#usage-command)
- [How the agents differ](#how-the-agents-differ)
- [What was found while debugging](#what-was-found-while-debugging)
- [Testing without opening the agent](#testing-without-opening-the-agent)
- [Troubleshooting](#troubleshooting)
- [Removing it](#removing-it)
- [Privacy and safety](#privacy-and-safety)
- [Repository layout](#repository-layout)

## Supported agents

| Agent | Tested version | Status | Mechanism |
| --- | --- | --- | --- |
| Grok Build / Cursor agent (`agent`, `grok`, `cursor-agent`) | Grok CLI 2.0.21 | Works | Command status line in `~/.grok/config.toml` |
| agy (Antigravity CLI) | current as of Dec 2026 | Works | Command status line in `settings.json` |
| Codex CLI | 0.171.0 | Works (experimental Codex feature) | MCP status line provider |
| OpenCode | 1.19.6 | Works (no plan quota) | TUI plugin in the `app_bottom` slot |
| Claude Code | current | Works | `session-awareness` mod (plugin) |
| Cline CLI | 3.0.76 | **Not supported** | Cline has no custom status line; see [Cline](#cline-not-supported) |

## Requirements

- Windows 10 or 11.
- Windows PowerShell 5.1, which ships with Windows. PowerShell 7 isn't needed.
- The agent CLIs you want to set up, installed and signed in.
- Git, to clone the repo (or download it as a ZIP).

## Quick install

From cmd:

```bat
git clone https://github.com/kenhuangus/agent-statusline.git
cd agent-statusline
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
```

This sets up every agent it finds: Grok, agy, Codex, OpenCode and the `usage` command. Use `-Only grok`, `-Only agy`, `-Only codex`, `-Only opencode` or `-Only usage` for one piece. The installer:

- copies the scripts next to each agent's config;
- saves a `.bak-<timestamp>` copy of every config file before changing it;
- leaves an existing status line setting alone and prints the value to use instead;
- skips agents that aren't installed.

Agents read these settings at startup, so restart any open agent terminal afterwards. Claude Code is installed from its plugin marketplace (see [Claude Code](#claude-code)).

## Install per agent

Each section below gives the manual steps; `install.ps1` performs the same steps. `<you>` is your Windows user name.

### Grok Build / Cursor agent

The `agent`, `grok` and `cursor-agent` commands all start the same program, `%USERPROFILE%\.grok\bin\agent-host.exe`, so one setup covers all three.

1. Copy `grok\statusline-usage.ps1` and `grok\statusline-usage.cmd` to `%USERPROFILE%\.grok\`.
2. Add this to `%USERPROFILE%\.grok\config.toml` (also in [`grok/config.example.toml`](grok/config.example.toml)):

   ```toml
   [ui.status_line]
   type = "command"
   command = 'C:/Users/<you>/.grok/statusline-usage.cmd'
   refresh_interval = 300
   ```

   The command must be the bare path to the `.cmd` launcher, **with no arguments and with forward slashes**. Anything else fails on Windows; see findings 3 and 4 below.
3. Start a new `agent` session. Run `grok inspect` to see any problems with the setting.

Plan figures come from `agent-host.exe usage --json`, cached for 5 minutes in `%USERPROFILE%\.grok\statusline-usage-cache.json`. `refresh_interval = 300` keeps them current while a session sits idle.

### agy (Antigravity CLI)

1. Copy `agy\statusline-usage.ps1` and `agy\statusline-refresh.ps1` to `%USERPROFILE%\.gemini\antigravity-cli\`.
2. Add a `statusLine` key to `%USERPROFILE%\.gemini\antigravity-cli\settings.json` (also in [`agy/settings.example.json`](agy/settings.example.json)):

   ```json
   "statusLine": {
     "type": "command",
     "command": "C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:/Users/<you>/.gemini/antigravity-cli/statusline-usage.ps1",
     "padding": 0
   }
   ```

3. Start a new `agy` session. `/statusline` toggles the line on and off.

Quota comes from `agy usage --json`. The script always draws from a cache and refreshes it in a hidden background process when it is more than 2 minutes old (see finding 5). The first run after installing can show `quota unavailable` for a few seconds.

### Codex CLI

Codex draws custom status lines through an **MCP status line provider**: a small stdio server that Codex polls about once a second. Each poll carries a snapshot of the thread (context, cost, rate limits). `codex\statusline-provider.ps1` is that server, written in PowerShell.

1. Copy `codex\statusline-provider.ps1` to `%USERPROFILE%\.codex\statusline\`.
2. Turn on Codex's experimental status line feature:

   ```bat
   codex features enable tui_extensions_statusline
   ```

3. Register the provider as a global MCP server:

   ```bat
   codex mcp add session-awareness-statusline -- C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\<you>\.codex\statusline\statusline-provider.ps1
   ```

4. Start Codex, run `/statusline`, choose **Choose a status line provider**, then select **Session awareness (context, cost, plan limits)**. Codex saves the choice.

Without a provider, Codex also has built-in status line items, which can be set under `[tui]` in `~/.codex/config.toml`, for example `status_line = ["model-with-reasoning", "context-used", "five-hour-limit", "weekly-limit"]`. They show the same data without bars.

### OpenCode

OpenCode has TUI plugins: modules listed in `~/.config/opencode/tui.json` that can render into named slots of the interface. `opencode\session-awareness-statusline.tsx` renders into `app_bottom`, the full-width strip at the bottom of the window. OpenCode transpiles `.tsx` plugins itself with its bundled Solid/OpenTUI runtime, so there is no build step or `npm install`.

1. Copy `opencode\session-awareness-statusline.tsx` to `%USERPROFILE%\.config\opencode\plugins\session-awareness-statusline\tui.tsx`. Keep it in a subfolder: OpenCode loads `.js`/`.ts` files placed directly in `plugins\` as *server* plugins.
2. Add it to the `plugin` list in `%USERPROFILE%\.config\opencode\tui.json`:

   ```json
   {
     "plugin": [
       "file:///C:/Users/<you>/.config/opencode/plugins/session-awareness-statusline/tui.tsx"
     ]
   }
   ```

3. Restart OpenCode and open a session. The line appears once the session has an assistant reply; the home screen shows nothing.

What it shows: context tokens of the latest reply against the model's `limit.context` (from your provider config), session cost when above half a cent, the provider/model, and a `working` timer while the session is busy. OpenCode has no plan quota to show: its API doesn't expose provider rate limits, and local models (llama.cpp, Ollama) have none. If a model in `opencode.jsonc` has no `limit.context`, the line shows the token count without a bar.

### Claude Code

The original `session-awareness` mod (source in [`claude/session-awareness`](claude/session-awareness)). It puts the line in Claude Code's status line and in a band above the prompt. It also shows a toast suggesting `/compact` at 85% context and one when a turn takes over two minutes.

```bat
claude plugin install session-awareness --marketplace kenhuangus/mods
```

Or, at the prompt of a Claude Code session: `/plugin install session-awareness --marketplace kenhuangus/mods`.

### Cline (not supported)

Cline CLI 3.0.76 has no way to customise the status line or footer of its terminal UI:

- Its settings (`~/.cline/data/settings/*.json`) have no status line or footer key.
- Its extension points, `cline hook` (lifecycle hooks) and MCP servers, can add context to the conversation, but neither can draw in the TUI footer.
- The binary does contain a `statusLine` / `refreshInterval` settings schema. Its surrounding text (`claude agents`, `--bg`) shows it belongs to the bundled Claude Agent SDK, which Cline uses for its `claude-code` provider. Cline's own TUI doesn't read it.

When signed in with the Cline provider, Cline's interactive screens show the account credit balance. That is the closest built-in equivalent. This repo will add Cline if a status line setting or footer extension appears in a later release.

### `usage` command

`usage` is a one-word command for cmd that shows the Grok/Cursor plan limit with a used/remaining bar.

1. Copy `grok\cli-usage\agent-usage-bar.ps1` and `grok\cli-usage\usage.cmd` to `%USERPROFILE%\.local\bin\`.
2. Make sure `%USERPROFILE%\.local\bin` is on your user `PATH`; the installer adds it.
3. Open a new cmd window and type `usage`.

## How the agents differ

| | Grok Build / Cursor agent | agy (Antigravity CLI) | Codex CLI | OpenCode | Claude Code |
| --- | --- | --- | --- | --- | --- |
| Config | `[ui.status_line]` in `~/.grok/config.toml`: `type` = `builtin` / `command` / `disabled`, `command`, `padding`, `refresh_interval` | `statusLine` in `settings.json`: `type`, `command`, `padding`; `/statusline` toggles it | Feature `tui_extensions_statusline`, plus an MCP server picked in `/statusline`. Built-in items under `[tui] status_line` | TUI plugin in `tui.json` `plugin` list, rendering into the `app_bottom` slot | Mod (plugin) hooks: `$.ui.status`, `ui.render`, `$.ui.toast` |
| How it runs | A new process per refresh; JSON payload on stdin; stdout is the line | A new process per refresh; JSON payload on stdin | One long-running MCP stdio server; Codex calls `resources/read` and the snapshot arrives in `params._meta["com.openai/codex-statusline-state"]` | In-process Solid component; re-renders on state changes and a 1 s tick | In-process TypeScript |
| Output | Text with ANSI colours, up to 5 lines | Text with ANSI colours, several lines | A JSON UI tree (`row`, `text`, `bold`, `italic`, `link`) with theme colours; no ANSI | OpenTUI elements (`box`, `text`) with theme colours | React-style components |
| Context data | `context_window.{context_tokens, context_window_size, used_percentage}` | Claude Code-compatible `context_window.*` | `thread.usage.context.{used_tokens, context_window_size, used_percentage}` | Latest assistant message `tokens` (input + output + reasoning + cache) against the model's `limit.context` | `$.session.usage().context` |
| Plan quota | Not in the payload. One **monthly** window from `agent usage --json` (`usedPercent`, `resetsAt`) | Not used from the payload here. Per model **group** (Gemini; Claude and GPT), each with **5-hour** and **weekly** windows, from `agy usage --json` (`remaining_fraction`, `reset_time`) | In the snapshot: `account.rate_limits[]`, each with `primary_limit` / `secondary_limit` (`used_percent`, `window_minutes`, `resets_at` in Unix seconds) | None exposed | `rateLimits[]` (`five_hour`, `seven_day`, `spend_limit`) with `percentUsed` |
| How the CLI words quota | `Monthly limit: 19%`, which is the **used** share, though the text doesn't say so | `Weekly Limit Remaining 98%`, the **remaining** share | `used_percent`, which can exceed 100 | n/a | `5h 23%`, the used share |
| Time limit | 10 s per run, then `[status line: timed out]` | Short. A slow run is killed and logged as `exit status 1`; it stops after 30 failures | 1 s per read. An error or timeout stops polling until the provider is selected again in `/statusline` | n/a (in-process) | n/a |
| Refresh | On state changes, continuously during a turn (debounced 300 ms), plus `refresh_interval` | On session events | Every ~1 s after a successful read | Reactive, plus a 1 s timer | `session.start`, `turn.complete` |
| How the command starts on Windows | A bare program path, started directly. A command line with arguments fails | A full command line with arguments works | `command` + `args` from `[mcp_servers.<name>]` | n/a | n/a |

## What was found while debugging

1. **"Monthly limit: 19%" doesn't say whether 19% is used or left.** `agent usage --json` names the field `usedPercent`, so it is the used share. agy reports the opposite (`remaining_fraction`, labelled "Remaining"), and Codex reports `used_percent`. Every bar here shows both numbers so the direction is never in doubt.

2. **The Grok CLI output can't be changed directly.** `agent`, `grok` and `cursor-agent` are thin `.ps1`/`.cmd` launchers around one compiled `agent-host.exe`. The bar view is therefore a separate script. It can be hooked into the launchers so that a bare `agent usage` goes through it:

   ```powershell
   # add just before `& $exe @args` in agent.ps1 / grok.ps1 / cursor-agent.ps1
   if ($args.Count -eq 1 -and $args[0] -eq 'usage') { & "$env:USERPROFILE\.local\bin\agent-usage-bar.ps1" -Exe $exe; exit $LASTEXITCODE }
   ```

   CLI updates rewrite those launchers and drop the hook, which is why `install.ps1` doesn't add it and the standalone `usage` command exists.

3. **Grok error: script not found, backslashes gone.** With `powershell -File C:\Users\me\.grok\statusline-usage.ps1`, Git Bash consumed the backslashes and PowerShell looked for `C:Usersme.grokstatusline-usage.ps1`. Forward slashes (`C:/Users/me/...`) work in Git Bash, cmd and PowerShell.

4. **Grok error: `could not start the script: The filename, directory name, or volume label syntax is incorrect. (os error 123)`.** Even with forward slashes, Grok on Windows started the whole command line, arguments included, as a single program path. The fix is an argument-free launcher, `statusline-usage.cmd`, with the config set to just its path.

5. **agy error: `command failed: exit status 1 (stderr: )`, logged as `failure 1/30`.** The script was being killed, not failing: a Go program that kills a child process on Windows reports `exit status 1` with empty stderr. The cause was `agy usage --json`, which starts a second copy of the roughly 300 MB `agy.exe` and takes about 2.2 s. The script now draws immediately from a cache. When the cache is older than 2 minutes, it starts `statusline-refresh.ps1` as a hidden, detached process, guarded by a lock file so only one runs at a time. A run takes about 0.4–0.5 s.

6. **Codex: no shelling out inside a read.** Codex gives each read one second and stops polling after a single error or timeout. The provider is a long-running process (PowerShell starts once), and everything it shows comes from the snapshot Codex sends, so no read starts another program.

7. **Codex's custom status lines are an experimental, MCP-based feature.** The protocol is documented only in the `create-statusline` skill bundled inside `codex.exe` (`SKILL.md`, a Python starter and `statusline.d.ts`). The provider here follows that protocol: one tool advertising a `statusline` entrypoint via `_meta["openai/ui"]`, and `resources/read` returning a JSON UI tree.

8. **Cline has nothing to hook into.** See [Cline](#cline-not-supported). The `statusLine` schema inside `cline.exe` comes from the bundled Claude Agent SDK, not from Cline's TUI.

9. **Grok's 10 s limit and busy turns.** Grok re-runs the script continuously during a turn. The plan figures are cached for 5 minutes, and `refresh_interval = 300` updates them while a session sits idle.

10. **Dim "used" cells looked the same as grey "remaining" cells.** The session-awareness palette dims everything below 60%, which made a 20% bar unreadable. Filled cells are green below 60%; the text keeps the dim style.

11. **Windows PowerShell 5.1 encoding.** The block characters are built from code points (`[char]0x2588`, `[char]0x2591`), and output is UTF-8 without a BOM. Literal glyphs in a BOM-less `.ps1` can be misread by PowerShell 5.1, and a BOM on stdout breaks Codex's JSON-RPC parsing.

12. **OpenCode has no status line command, but it does have TUI plugin slots.** `tui.json` lists plugin modules, and `api.slots.register` can render into `app_bottom`, `session_prompt_right`, `sidebar_content` and others. OpenCode transpiles `.tsx` plugins with Babel and the Solid preset, and maps `solid-js` and `@opentui/solid` to its own bundled copies, so a plugin needs no `package.json` or build. Two things to know: `.js`/`.ts` files placed directly in `~/.config/opencode/plugins/` load as server plugins, so the TUI plugin lives in a subfolder; and OpenCode's log doesn't record TUI plugin loads, so the only check is opening a session.
## Testing without opening the agent

From cmd:

```bat
rem Grok
echo {"context_window":{"context_window_size":200000,"context_tokens":82400,"used_percentage":41},"cost":{"total_cost_usd":1.37}} | "%USERPROFILE%\.grok\statusline-usage.cmd"

rem agy
echo {"model":{"display_name":"Gemini 4 Neon"},"context_window":{"context_window_size":1000000,"used_percentage":12}} | powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.gemini\antigravity-cli\statusline-usage.ps1"

rem Codex: the provider answers MCP JSON-RPC, one request per line
echo {"jsonrpc":"2.0","id":1,"method":"tools/list"} | powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.codex\statusline\statusline-provider.ps1"
```

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| Grok: `[status line: could not start the script: ... (os error 123)]` | The command has arguments. Point it at `statusline-usage.cmd` alone (finding 4). |
| Grok: `The argument 'C:Users...' to the -File parameter does not exist` | Backslashes were stripped. Use forward slashes (finding 3). |
| Grok: `[ui.status_line] ...` message in the row | Run `grok inspect` to see which key it couldn't read. |
| Grok: nothing shows | Grok reads the setting at startup: restart it. The row doesn't render on the welcome screen. |
| agy: `Statusline error: command failed: exit status 1 (stderr: )` | The run took too long. Make sure the installed script is the cached version (finding 5), then restart agy or run `/statusline`. |
| agy: `quota unavailable` | The first refresh is still running, or `agy usage --json` failed. Run it by hand to check sign-in. |
| Codex: footer falls back to the default | Press F2 to see the failed read. Check that `tui_extensions_statusline` is `true` in `codex features list` and that the provider is selected in `/statusline`. After an error, select it again to restart polling. |
| Codex: provider not listed in `/statusline` | Start a new conversation after `codex mcp add`, so Codex connects to the server. |
| `usage` not found | Open a new cmd window after installing, or add `%USERPROFILE%\.local\bin` to `PATH`. |
| Wrong numbers | Compare with the CLI: `agent usage --json`, `agy usage --json`, or Codex `/status`. |

Logs: Grok writes to `%USERPROFILE%\.grok\logs\unified.jsonl`; agy to `%USERPROFILE%\.gemini\antigravity-cli\log\cli-*.log` (search for `statusline`).

## Removing it

- **Grok**: delete the `[ui.status_line]` block from `config.toml`, or set `type = "disabled"`.
- **agy**: delete the `statusLine` key from `settings.json`, or turn it off with `/statusline`.
- **Codex**: `codex mcp remove session-awareness-statusline`, then `codex features disable tui_extensions_statusline`.
- **OpenCode**: remove the plugin's entry from `tui.json` and delete `plugins\session-awareness-statusline\`.
- **Claude Code**: `claude plugin uninstall session-awareness`.
- **`usage`**: delete `%USERPROFILE%\.local\bin\usage.cmd` and `agent-usage-bar.ps1`.

The `.bak-<timestamp>` files next to each config hold the version from before installation.

## Privacy and safety

- The scripts read only what each agent hands them, plus each CLI's own `usage --json` output. They make no network calls of their own and send nothing anywhere.
- Caches (`statusline-usage-cache.json`) store only quota percentages and reset times. The agy script also keeps the last payload it received in `statusline-last-payload.json` for debugging. That file can contain the working directory and session ID, and it stays on your machine.
- The scripts run with `-ExecutionPolicy Bypass` for that one process only; your system execution policy is unchanged.
- `install.ps1` changes only the files listed above and backs each one up first.

## Repository layout

```
agent-statusline/
├── install.ps1                      Installs Grok, agy, Codex, OpenCode and the `usage` command (backs up configs)
├── grok/
│   ├── statusline-usage.ps1         Status line script (reads Grok's JSON payload on stdin)
│   ├── statusline-usage.cmd         Argument-free launcher; Grok's config points here
│   ├── config.example.toml          The [ui.status_line] block
│   └── cli-usage/
│       ├── agent-usage-bar.ps1      Used/remaining bar for `usage --json`
│       └── usage.cmd                One-word `usage` command for cmd
├── agy/
│   ├── statusline-usage.ps1         Status line script (never blocks; draws from cache)
│   ├── statusline-refresh.ps1       Detached quota refresher
│   └── settings.example.json        The statusLine block
├── codex/
│   └── statusline-provider.ps1      MCP status line provider (newline-delimited JSON-RPC over stdio)
├── opencode/
│   └── session-awareness-statusline.tsx   TUI plugin for the app_bottom slot
└── claude/
    └── session-awareness/           Claude Code mod (plugin): status line, band above the prompt, toasts
```

## License

MIT
