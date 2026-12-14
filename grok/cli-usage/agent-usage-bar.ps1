# agent-usage-bar — clearer plan-usage view for the Grok/Cursor agent CLI.
# Called by the agent/grok/cursor-agent wrappers for a bare `usage` command.
# Usage: agent-usage-bar.ps1 [-Exe <path to agent-host.exe>] [-Width 40]
[CmdletBinding()]
param(
    [string]$Exe = (Join-Path $env:USERPROFILE '.grok\bin\agent-host.exe'),
    [int]$Width = 40
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

function Invoke-PlainUsage {
    & $Exe usage
    exit $LASTEXITCODE
}

# Fetch JSON; on any failure fall back to the CLI's own output.
try {
    $raw = & $Exe usage --json 2>$null
    if ($LASTEXITCODE -ne 0) { Invoke-PlainUsage }
    $u = (($raw | Out-String).Trim()) | ConvertFrom-Json
} catch { Invoke-PlainUsage }

if (-not $u -or ($u.status -and $u.status -ne 'ok') -or $null -eq $u.usedPercent) { Invoke-PlainUsage }

$used = [math]::Max(0.0, [math]::Min(100.0, [double]$u.usedPercent))
$left = 100.0 - $used

# Bar: filled = used, light shade = remaining
$full  = [string][char]0x2588
$empty = [string][char]0x2591
$usedCells = [int][math]::Round($Width * $used / 100.0)
if ($used -gt 0 -and $usedCells -eq 0) { $usedCells = 1 }
$leftCells = $Width - $usedCells

$usedColor = if ($used -ge 90) { 'Red' } elseif ($used -ge 70) { 'Yellow' } else { 'Green' }

$period = if ($u.period) { [string]$u.period } else { 'plan' }
$plan   = if ($u.plan) { [string]$u.plan } else { 'unknown' }

Write-Host ''
Write-Host ("  Plan: {0}  ({1} limit)" -f $plan, $period)
Write-Host '  [' -NoNewline
Write-Host ($full * $usedCells) -NoNewline -ForegroundColor $usedColor
Write-Host ($empty * $leftCells) -NoNewline -ForegroundColor DarkGray
Write-Host ']'

Write-Host '  ' -NoNewline
Write-Host ($full + ' USED      ') -NoNewline -ForegroundColor $usedColor
Write-Host ('{0,6:N1}%' -f $used) -ForegroundColor $usedColor
Write-Host '  ' -NoNewline
Write-Host ($empty + ' REMAINING ') -NoNewline -ForegroundColor DarkGray
Write-Host ('{0,6:N1}%' -f $left)

if ($u.resetsAt) {
    $reset = [datetimeoffset]::Parse([string]$u.resetsAt).ToLocalTime()
    $now = [datetimeoffset]::Now
    $span = $reset - $now
    $inText = if ($span.TotalSeconds -le 0) { 'now' } elseif ($span.TotalDays -ge 1) { '{0}d {1}h' -f [int][math]::Floor($span.TotalDays), $span.Hours } else { '{0}h {1}m' -f [int][math]::Floor($span.TotalHours), $span.Minutes }
    Write-Host ("  Resets:      {0}  (in {1})" -f $reset.ToString('ddd MMM d, HH:mm'), $inText)

    # Pace: compare share used with share of the period elapsed
    $start = if ($period -eq 'monthly') { $reset.AddMonths(-1) } elseif ($period -eq 'weekly') { $reset.AddDays(-7) } elseif ($period -eq 'daily') { $reset.AddDays(-1) } else { $null }
    if ($start) {
        $elapsed = [math]::Max(0.0, [math]::Min(100.0, 100.0 * ($now - $start).TotalSeconds / ($reset - $start).TotalSeconds))
        $paceColor = if ($used -gt $elapsed + 5) { 'Yellow' } else { 'Green' }
        $paceText  = if ($used -gt $elapsed + 5) { 'ahead of pace' } else { 'on/under pace' }
        Write-Host ("  Period done: {0,5:N1}%  -> " -f $elapsed) -NoNewline
        Write-Host $paceText -ForegroundColor $paceColor
    }
}

if ($u.payAsYouGo -and $u.payAsYouGo.mode) {
    Write-Host ("  Pay-as-you-go: {0}" -f $u.payAsYouGo.mode)
}
Write-Host ''
exit 0
