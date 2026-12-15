# install.ps1 - install the status lines for Grok Build / Cursor agent, agy (Antigravity CLI), Codex CLI and OpenCode,
# plus the one-word `usage` command. Windows PowerShell 5.1+. Backs up every config it touches.
#
#   powershell -ExecutionPolicy Bypass -File .\install.ps1            # everything
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Only grok # grok | agy | codex | opencode | usage
[CmdletBinding()]
param(
    [ValidateSet('all', 'grok', 'agy', 'codex', 'opencode', 'usage')]
    [string]$Only = 'all'
)
$ErrorActionPreference = 'Stop'
$here  = Split-Path -Parent $MyInvocation.MyCommand.Definition
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$fwd   = { param($p) $p -replace '\\', '/' }

function Backup-File([string]$path) {
    if (Test-Path -LiteralPath $path) { Copy-Item -LiteralPath $path "$path.bak-$stamp" -Force; Write-Host "  backup: $path.bak-$stamp" }
}

if ($Only -in 'all', 'grok') {
    Write-Host 'Grok Build / Cursor agent status line'
    $gdir = Join-Path $env:USERPROFILE '.grok'
    if (-not (Test-Path $gdir)) { Write-Warning "  $gdir not found - is the Grok CLI installed? Skipping." }
    else {
        Copy-Item "$here\grok\statusline-usage.ps1", "$here\grok\statusline-usage.cmd" $gdir -Force
        $cfg = Join-Path $gdir 'config.toml'
        $cmdPath = & $fwd (Join-Path $gdir 'statusline-usage.cmd')
        $block = "[ui.status_line]`ntype = `"command`"`ncommand = '$cmdPath'`nrefresh_interval = 300`n"
        $t = if (Test-Path $cfg) { [IO.File]::ReadAllText($cfg) } else { '' }
        if ($t -match '(?m)^\[ui\.status_line\]') {
            Write-Warning "  $cfg already has [ui.status_line]; set its command to: $cmdPath"
        } else {
            Backup-File $cfg
            [IO.File]::WriteAllText($cfg, $t.TrimEnd() + "`n`n" + $block)
            Write-Host "  added [ui.status_line] to $cfg"
        }
    }
}

if ($Only -in 'all', 'agy') {
    Write-Host 'agy (Antigravity CLI) status line'
    $adir = Join-Path $env:USERPROFILE '.gemini\antigravity-cli'
    if (-not (Test-Path $adir)) { Write-Warning "  $adir not found - is agy installed? Skipping." }
    else {
        Copy-Item "$here\agy\statusline-usage.ps1", "$here\agy\statusline-refresh.ps1" $adir -Force
        $cfg = Join-Path $adir 'settings.json'
        $ps  = & $fwd (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
        $cmd = "$ps -NoProfile -ExecutionPolicy Bypass -File " + (& $fwd (Join-Path $adir 'statusline-usage.ps1'))
        $json = if (Test-Path $cfg) { Get-Content $cfg -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }
        if ($json.PSObject.Properties['statusLine']) {
            Write-Warning "  $cfg already has statusLine; set its command to: $cmd"
        } else {
            Backup-File $cfg
            $json | Add-Member -NotePropertyName statusLine -NotePropertyValue ([pscustomobject]@{ type = 'command'; command = $cmd; padding = 0 })
            [IO.File]::WriteAllText($cfg, ($json | ConvertTo-Json -Depth 20))
            Write-Host "  added statusLine to $cfg"
        }
    }
}

if ($Only -in 'all', 'codex') {
    Write-Host 'Codex CLI status line provider'
    $cdir = Join-Path $env:USERPROFILE '.codex'
    if (-not (Get-Command codex -ErrorAction SilentlyContinue)) { Write-Warning '  codex not found on PATH - is the Codex CLI installed? Skipping.' }
    else {
        $dst = Join-Path $cdir 'statusline'
        New-Item -ItemType Directory -Force $dst | Out-Null
        Copy-Item "$here\codex\statusline-provider.ps1" $dst -Force
        Backup-File (Join-Path $cdir 'config.toml')
        & codex features enable tui_extensions_statusline | Out-Null
        Write-Host '  enabled experimental feature tui_extensions_statusline'
        $null = & codex mcp get session-awareness-statusline 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-Host '  MCP server session-awareness-statusline already registered'
        } else {
            $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            & codex mcp add session-awareness-statusline -- $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dst 'statusline-provider.ps1') | Out-Null
            Write-Host '  registered MCP server session-awareness-statusline'
        }
        Write-Host '  In Codex: /statusline > Choose a status line provider > Session awareness'
    }
}

if ($Only -in 'all', 'opencode') {
    Write-Host 'OpenCode TUI plugin'
    $odir = Join-Path $env:USERPROFILE '.config\opencode'
    if (-not (Test-Path $odir)) { Write-Warning "  $odir not found - is OpenCode installed? Skipping." }
    else {
        $dst = Join-Path $odir 'plugins\session-awareness-statusline'
        New-Item -ItemType Directory -Force $dst | Out-Null
        Copy-Item "$here\opencode\session-awareness-statusline.tsx" (Join-Path $dst 'tui.tsx') -Force
        $cfg = Join-Path $odir 'tui.json'
        $url = 'file:///' + (& $fwd (Join-Path $dst 'tui.tsx'))
        $json = if (Test-Path $cfg) { Get-Content $cfg -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }
        $list = if ($json.PSObject.Properties['plugin']) { @($json.plugin) } else { @() }
        if ($list -contains $url) { Write-Host '  already listed in tui.json' }
        else {
            Backup-File $cfg
            if ($json.PSObject.Properties['plugin']) { $json.plugin = $list + $url } else { $json | Add-Member -NotePropertyName plugin -NotePropertyValue @($url) }
            [IO.File]::WriteAllText($cfg, ($json | ConvertTo-Json -Depth 10))
            Write-Host "  added plugin to $cfg"
        }
    }
}

if ($Only -in 'all', 'usage') {
    Write-Host 'One-word `usage` command'
    $bin = Join-Path $env:USERPROFILE '.local\bin'
    New-Item -ItemType Directory -Force $bin | Out-Null
    Copy-Item "$here\grok\cli-usage\agent-usage-bar.ps1", "$here\grok\cli-usage\usage.cmd" $bin -Force
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($userPath -split ';') -notcontains $bin) {
        [Environment]::SetEnvironmentVariable('Path', ($userPath.TrimEnd(';') + ';' + $bin), 'User')
        Write-Host "  added $bin to your user PATH (open a new cmd window)"
    }
    Write-Host "  installed $bin\usage.cmd"
}

Write-Host 'Done. Restart any open agent terminals; they read status line settings at startup.'
