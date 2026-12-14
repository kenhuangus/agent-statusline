# agent-statusline

Session-awareness status lines for terminal coding agents on Windows. Each agent gets one line at the bottom of its terminal UI that shows:

- **Context**: tokens in the context window against the model's limit, as a bar and a percentage.
- **Cost**: session cost, when the agent reports one.
- **Plan quota**: how much of your plan's limit is **used** and how much is **left**, as a bar with both numbers spelled out, plus when it resets.
- **Turn timer** (Grok): elapsed time of the running turn.
- **`consider /compact`** in red once context reaches 85%.

Colours follow the `session-awareness` Claude Code mod: text is dim below 60%, yellow from 60% and red from 85%. In every bar, filled cells (`█`) are **used** and shaded cells (`░`) are **remaining**. Filled cells are green below 60%, so used and remaining stay distinguishable at low values.

```
Grok Build / Cursor agent
ctx ████░░░░░░ 82.4k/200.0k 41% · $1.37 · month ██░░░░░░░░ 20% used / 80% left · resets Jan 5 · turn 34s

agy (Antigravity CLI): line 1 = active model group, line 2 = the other group
ctx █░░░░░░░░░ 120.0k/1.0M 12% · Gemini 5h █░░░░░░░ 6% used/94% left (resets 22:25) wk █░░░░░░░ 2% used/98% left (resets Dec 20)
Claude/GPT 5h ░░░░░░░░ 0% used/100% left wk ░░░░░░░░ 0% used/100% left

Claude Code (session-awareness mod)
ctx ████░░░░░░ 82.4k/200.0k 41% · $1.37 · 5h 23% · 7d 7%
```

The repo also contains a `usage` command for any cmd window, which prints the Grok/Cursor plan limit with a used/remaining bar:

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

## Repository layout

```
agent-statusline/
├── install.ps1                      Installs the Grok + agy status lines and the `usage` command (backs up configs)
├── grok/
│   ├── statusline-usage.ps1         Status line script (reads Grok's JSON payload on stdin)
│   ├── statusline-usage.cmd         Argument-free launcher; Grok's config points here
│   ├── config.example.toml          The [ui.status_line] block for ~/.grok/config.toml
│   └── cli-usage/
│       ├── agent-usage-bar.ps1      Used/remaining bar for `usage --json`
│       └── usage.cmd                One-word `usage` command for cmd
├── agy/
│   ├── statusline-usage.ps1         Status line script (never blocks; draws from cache)
│   ├── statusline-refresh.ps1       Detached quota refresher started by the script above
│   └── settings.example.json        The statusLine block for ~/.gemini/antigravity-cli/settings.json
└── claude/
    └── session-awareness/           Claude Code mod (plugin): status line, band above the prompt, toasts
```

## Install

Requirements: Windows 10/11 and Windows PowerShell 5.1, which ships with Windows. Run from cmd:

```bat
git clone https://github.com/kenhuangus/agent-statusline.git
cd agent-statusline
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
```

`install.ps1 -Only grok`, `-Only agy` or `-Only usage` installs one piece. The installer copies the scripts next to each agent's config and adds the status line setting, saving a `.bak-<timestamp>` copy of every config file it changes first. If a status line is already configured, it leaves the config alone and prints the command to use. Agents read these settings at startup, so restart any open agent terminal afterwards.

**Claude Code**: install the mod from its marketplace:

```bat
claude plugin install session-awareness --marketplace kenhuangus/mods
```

The source is in [`claude/session-awareness`](claude/session-awareness).

### Manual setup

| Agent | Config file | Setting |
| --- | --- | --- |
| Grok Build / Cursor agent | `%USERPROFILE%\.grok\config.toml` | [`grok/config.example.toml`](grok/config.example.toml) |
| agy | `%USERPROFILE%\.gemini\antigravity-cli\settings.json` | [`agy/settings.example.json`](agy/settings.example.json) |
| Claude Code | plugin | `claude plugin install session-awareness --marketplace kenhuangus/mods` |

### Remove

- **Grok**: delete the `[ui.status_line]` block, or set `type = "disabled"`.
- **agy**: delete the `statusLine` key, or toggle it with `/statusline` inside agy.
- **`usage`**: delete `%USERPROFILE%\.local\bin\usage.cmd`.

The `.bak-<timestamp>` files hold the configs as they were before installation.

## How the agents differ

| | Grok Build / Cursor agent | agy (Antigravity CLI) | Claude Code |
| --- | --- | --- | --- |
| Commands | `agent`, `grok` and `cursor-agent` all launch `%USERPROFILE%\.grok\bin\agent-host.exe` | `agy` | `claude` |
| Status line config | `[ui.status_line]` in `~/.grok/config.toml`: `type` = `builtin` / `command` / `disabled`, `command`, `padding`, `refresh_interval` | `statusLine` in `settings.json`: `type`, `command`, `padding`; toggled at runtime with `/statusline` | A mod (plugin) with hooks: `$.ui.status(...)` for the status line, `ui.render` for a band above the prompt, `$.ui.toast` for notifications |
| Payload | JSON on stdin: `context_window.{context_tokens, context_window_size, used_percentage}`, `cost.total_cost_usd`, `model.display_name`, `turn.started_at_ms`, `trigger` (`state` or `refresh_interval`) | JSON on stdin using Claude Code's status line field names (`context_window.*`, `cost`, `model.display_name`, `workspace`), plus quota fields | `$.session.usage()` returns context tokens and window, cost, and `rateLimits` (`five_hour`, `seven_day`, `spend_limit`) |
| Plan quota | Not in the payload. One **monthly** window from `agent usage --json`: `usedPercent`, `resetsAt` | Per model **group** (Gemini models; Claude and GPT models), each with a **5-hour** and a **weekly** window: `remaining_fraction`, `reset_time`. `agy usage --json` returns the same data | 5-hour and 7-day windows in `rateLimits[].percentUsed` |
| How the CLI words it | `Monthly limit: 19%`, which is the **used** share, though the text doesn't say so | `Weekly Limit Remaining 98%`, which is the **remaining** share | `5h 23%`, which is the used share |
| Refresh | On state changes and continuously during a turn (debounced 300 ms); `refresh_interval` adds a timer for idle sessions | On session events | On `session.start` and `turn.complete` |
| Time limit per run | 10 s, then `[status line: timed out]` | Short. A slow script is killed and reported as `command failed: exit status 1 (stderr: )`, and the CLI gives up after 30 failures | n/a (runs in-process) |
| Lines | Up to 5 | Multi-line output supported | One status line, plus the band |
| How the command starts on Windows | A bare program path, started directly. A command line with arguments fails (see below) | A full command line with arguments works | n/a |

## What was found while debugging

1. **"Monthly limit: 19%" doesn't say whether 19% is used or left.** `agent usage --json` names the field `usedPercent`, so it is the used share. agy reports the opposite: `remaining_fraction`, labelled "Remaining". Every bar here shows both numbers so the direction is never in doubt.

2. **The Grok CLI output can't be changed directly.** `agent`, `grok` and `cursor-agent` are thin `.ps1`/`.cmd` launchers around one compiled `agent-host.exe`. The `usage` view is therefore a separate script. It can also be hooked into the launchers so that a bare `agent usage` goes through it:

   ```powershell
   # agent-usage-bar (add just before `& $exe @args` in agent.ps1 / grok.ps1 / cursor-agent.ps1)
   if ($args.Count -eq 1 -and $args[0] -eq 'usage') { & "$env:USERPROFILE\.local\bin\agent-usage-bar.ps1" -Exe $exe; exit $LASTEXITCODE }
   ```

   CLI updates rewrite those launchers and drop the hook, which is why `install.ps1` doesn't add it and the standalone `usage` command exists.

3. **Grok error: script not found, backslashes gone.** With a command like `powershell -File C:\Users\me\.grok\statusline-usage.ps1`, Git Bash consumed the backslashes and PowerShell looked for `C:Usersme.grokstatusline-usage.ps1`. Forward slashes (`C:/Users/me/...`) work in Git Bash, cmd and PowerShell.

4. **Grok error: `could not start the script: The filename, directory name, or volume label syntax is incorrect. (os error 123)`.** Even with forward slashes, Grok on Windows started the whole command line, arguments included, as a single program path. The fix is an argument-free launcher, `statusline-usage.cmd`, with the config set to just its path:

   ```toml
   command = 'C:/Users/<you>/.grok/statusline-usage.cmd'
   ```

5. **agy error: `command failed: exit status 1 (stderr: )`, logged as `failure 1/30`.** The script was being killed, not failing: a Go program that kills a child process on Windows reports `exit status 1` with empty stderr. The cause was `agy usage --json`, which starts a second copy of the roughly 300 MB `agy.exe` and takes about 2.2 s, too long for a status line run. The script now draws immediately from a cached copy of the quota. When the cache is older than 2 minutes, it starts `statusline-refresh.ps1` as a hidden, detached process, guarded by a lock file so only one runs at a time. A status line run takes about 0.4–0.5 s.

6. **Grok's 10 s limit and busy turns.** Grok re-runs the script continuously during a turn. The plan figures are cached for 5 minutes, and `refresh_interval = 300` updates them while a session sits idle.

7. **Dim "used" cells looked the same as grey "remaining" cells.** The session-awareness palette dims everything below 60%, which made a 20% bar unreadable. Filled cells are green below 60%; the text keeps the dim style.

8. **Windows PowerShell 5.1 encoding.** The block characters are built from code points (`[char]0x2588`, `[char]0x2591`) and the scripts set `[Console]::OutputEncoding` to UTF-8. Literal glyphs in a BOM-less `.ps1` can be misread by PowerShell 5.1.

9. **Checking the config.** `grok inspect` lists problems in `[ui.status_line]`. agy writes status line failures to `%USERPROFILE%\.gemini\antigravity-cli\log\cli-*.log` (search for `statusline`).

## Testing a status line without opening the agent

Pipe a sample payload in from cmd:

```bat
echo {"context_window":{"context_window_size":200000,"context_tokens":82400,"used_percentage":41},"cost":{"total_cost_usd":1.37}} | "%USERPROFILE%\.grok\statusline-usage.cmd"

echo {"model":{"display_name":"Gemini 4 Neon"},"context_window":{"context_window_size":1000000,"used_percentage":12}} | powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\.gemini\antigravity-cli\statusline-usage.ps1"
```

## License

MIT
