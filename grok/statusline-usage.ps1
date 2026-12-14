# Grok status line in the style of the session-awareness mod:
#   ctx ████░░░░░░ 82.4k/200.0k 41% · $1.37 · plan ██░░░░░░░░ 20% used / 80% left · resets Jan 5 · turn 34s
# Grok pipes session JSON on stdin. Plan usage comes from `agent-host.exe usage --json`,
# cached so busy turns don't call it on every repaint.
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$exe   = Join-Path $env:USERPROFILE '.grok\bin\agent-host.exe'
$cache = Join-Path $env:USERPROFILE '.grok\statusline-usage-cache.json'
$maxAgeSec = 300

$e    = [string][char]27
$FULL = [string][char]0x2588
$LITE = [string][char]0x2591
$DOT  = ' ' + [string][char]0x00B7 + ' '
function Paint([string]$t, [string]$code) { if ($code) { "$e[${code}m$t$e[0m" } else { $t } }
function Tone([double]$p) { if ($p -ge 85) { '31' } elseif ($p -ge 60) { '33' } else { '2' } }  # red / yellow / dim
function Compact([double]$n) {
    if ($n -ge 1000000) { '{0:N1}M' -f ($n / 1000000) } elseif ($n -ge 1000) { '{0:N1}k' -f ($n / 1000) } else { '{0:N0}' -f $n }
}
function Bar([double]$p, [int]$w = 10) {
    $f = [int][math]::Min($w, [math]::Round($w * $p / 100.0))
    if ($p -gt 0 -and $f -eq 0) { $f = 1 }
    $fill = if ($p -ge 60) { Tone $p } else { '32' }   # filled = used (green/yellow/red), shaded = remaining
    (Paint ($FULL * $f) $fill) + (Paint ($LITE * ($w - $f)) '90')
}

# ---- session payload
$s = $null
try { $in = [Console]::In.ReadToEnd(); if ($in) { $s = $in | ConvertFrom-Json } } catch {}

# ---- plan usage (cached)
$u = $null; $stale = $true
if (Test-Path -LiteralPath $cache) {
    $stale = ((Get-Date) - (Get-Item -LiteralPath $cache).LastWriteTime).TotalSeconds -gt $maxAgeSec
    try { $u = Get-Content -LiteralPath $cache -Raw | ConvertFrom-Json } catch { $u = $null }
}
if ($stale -or ($s -and $s.trigger -eq 'refresh_interval') -or -not $u) {
    try {
        $raw = (& $exe usage --json 2>$null | Out-String).Trim()
        if ($LASTEXITCODE -eq 0 -and $raw) {
            $fresh = $raw | ConvertFrom-Json
            if ($fresh.status -eq 'ok' -and $null -ne $fresh.usedPercent) { $u = $fresh; [IO.File]::WriteAllText($cache, $raw) }
        }
    } catch {}
}

$parts = @()
$ctxPct = 0.0

# ---- context window
$cw = if ($s) { $s.context_window } else { $null }
if ($cw -and $null -ne $cw.context_window_size) {
    $win = [double]$cw.context_window_size
    if ($null -ne $cw.context_tokens) {
        $tok = [double]$cw.context_tokens
        $ctxPct = if ($null -ne $cw.used_percentage) { [double]$cw.used_percentage } elseif ($win -gt 0) { [math]::Round(100 * $tok / $win) } else { 0 }
        $parts += ('ctx ' + (Bar $ctxPct) + ' ' + (Paint ('{0}/{1} {2}%' -f (Compact $tok), (Compact $win), [int]$ctxPct) (Tone $ctxPct)))
    } else {
        $parts += (Paint ('ctx ' + [char]0x2014 + ' / ' + (Compact $win)) '2')
    }
} elseif ($cw -and $null -ne $cw.used_percentage) {
    $ctxPct = [double]$cw.used_percentage
    $parts += ('ctx ' + (Bar $ctxPct) + ' ' + (Paint ('{0}%' -f [int]$ctxPct) (Tone $ctxPct)))
}

# ---- session cost (Grok omits it until something carries a price)
if ($s -and $null -ne $s.cost.total_cost_usd -and [double]$s.cost.total_cost_usd -ge 0.005) {
    $parts += (Paint ('${0:N2}' -f [double]$s.cost.total_cost_usd) '2')
}

# ---- plan window: used vs remaining
$planPct = 0.0
if ($u -and $null -ne $u.usedPercent) {
    $planPct = [math]::Max(0.0, [math]::Min(100.0, [double]$u.usedPercent))
    $label = if ($u.period -eq 'monthly') { 'month' } elseif ($u.period) { [string]$u.period } else { 'plan' }
    $txt = $label + ' ' + (Bar $planPct) + ' ' + (Paint ('{0:N0}% used' -f $planPct) (Tone $planPct)) + ' / ' + ('{0:N0}% left' -f (100 - $planPct))
    if ($u.resetsAt) {
        $r = [datetimeoffset]::Parse([string]$u.resetsAt).ToLocalTime()
        $txt += (Paint ($DOT + 'resets ' + $r.ToString('MMM d')) '2')
    }
    $parts += $txt
} else {
    $parts += (Paint 'plan usage unavailable' '2')
}

# ---- running turn timer
if ($s -and $null -ne $s.turn.started_at_ms) {
    $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $sec = [int][math]::Max(0, ($nowMs - [double]$s.turn.started_at_ms) / 1000)
    $tt = if ($sec -ge 60) { '{0}m{1:D2}s' -f [int][math]::Floor($sec / 60), ($sec % 60) } else { "${sec}s" }
    $parts += (Paint ('turn ' + $tt) $(if ($sec -gt 120) { '33' } else { '2' }))
}

# ---- compact nudge, like session-awareness's toast
if ($ctxPct -ge 85) { $parts += (Paint 'consider /compact' '31') }

[Console]::Out.WriteLine(($parts -join (Paint $DOT '2')))
exit 0
