# agy (Antigravity CLI) status line in the style of the session-awareness mod.
# Line 1: ctx bar · cost · quota for the active model's group (5h + weekly, used vs left)
# Line 2: quota for the other model group
# Quota comes from the payload when agy sends it, else from `agy usage --json` (cached).
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$dir     = Join-Path $env:USERPROFILE '.gemini\antigravity-cli'
$cache   = Join-Path $dir 'statusline-usage-cache.json'
$lastPay = Join-Path $dir 'statusline-last-payload.json'
$maxAgeSec = 120

$e    = [string][char]27
$FULL = [string][char]0x2588
$LITE = [string][char]0x2591
$SEP  = ' ' + [string][char]0x00B7 + ' '
function Paint([string]$t, [string]$code) { if ($code) { "$e[${code}m$t$e[0m" } else { $t } }
function Tone([double]$p) { if ($p -ge 85) { '31' } elseif ($p -ge 60) { '33' } else { '2' } }
function Compact([double]$n) {
    if ($n -ge 1000000) { '{0:N1}M' -f ($n / 1000000) } elseif ($n -ge 1000) { '{0:N1}k' -f ($n / 1000) } else { '{0:N0}' -f $n }
}
function Bar([double]$p, [int]$w = 10) {
    $f = [int][math]::Min($w, [math]::Round($w * $p / 100.0))
    if ($p -gt 0 -and $f -eq 0) { $f = 1 }
    $fill = if ($p -ge 60) { Tone $p } else { '32' }   # filled = used, shaded = remaining
    (Paint ($FULL * $f) $fill) + (Paint ($LITE * ($w - $f)) '90')
}
function Num($v) { if ($null -eq $v) { $null } else { [double]$v } }

# ---- payload
$s = $null
try {
    $in = [Console]::In.ReadToEnd()
    if ($in) { [IO.File]::WriteAllText($lastPay, $in); $s = $in | ConvertFrom-Json }
} catch {}

# ---- quota groups: [{ name; buckets = [{window; usedPct; reset}] }]
function Get-Groups($obj) {
    $out = @()
    if (-not $obj) { return $out }
    $groups = if ($obj.groups) { $obj.groups } elseif ($obj.quota.groups) { $obj.quota.groups } elseif ($obj.quota -is [array]) { $obj.quota } else { $null }
    foreach ($g in @($groups)) {
        $bs = @()
        foreach ($b in @($g.buckets)) {
            if ($null -eq $b.remaining_fraction) { continue }
            $win = if ($b.window) { [string]$b.window } elseif ($b.id -match '5h') { '5h' } else { 'weekly' }
            $bs += [pscustomobject]@{ Window = $win; Used = [math]::Max(0.0, [math]::Min(100.0, 100.0 * (1.0 - [double]$b.remaining_fraction))); Reset = $b.reset_time }
        }
        if ($bs.Count) { $out += [pscustomobject]@{ Name = [string]$g.name; Buckets = $bs } }
    }
    return $out
}

$groups = @()
if ($s -and $s.quota) { $groups = @(Get-Groups $s) }
if (-not $groups.Count) {
    $u = $null; $stale = $true
    if (Test-Path -LiteralPath $cache) {
        $stale = ((Get-Date) - (Get-Item -LiteralPath $cache).LastWriteTime).TotalSeconds -gt $maxAgeSec
        try { $u = Get-Content -LiteralPath $cache -Raw | ConvertFrom-Json } catch { $u = $null }
    }
    if ($stale -or -not $u) {
        # Never block: `agy usage` takes ~2s, longer than agy allows a status line run.
        # Start a detached refresher (one at a time) and draw from the existing cache now.
        $lock = Join-Path $dir 'statusline-refresh.lock'
        $lockOld = (Test-Path -LiteralPath $lock) -and (((Get-Date) - (Get-Item -LiteralPath $lock).LastWriteTime).TotalSeconds -gt 60)
        if ($lockOld) { Remove-Item -LiteralPath $lock -Force }
        if (-not (Test-Path -LiteralPath $lock)) {
            [IO.File]::WriteAllText($lock, [string]$PID)
            Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -WindowStyle Hidden `
                -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $dir 'statusline-refresh.ps1')
        }
    }
    if ($u) { $groups = @(Get-Groups $u.command.data) }
}

function Short([string]$n) {
    if ($n -match '(?i)gemini') { 'Gemini' } elseif ($n -match '(?i)claude|gpt') { 'Claude/GPT' } else { $n }
}
function Format-Group($g) {
    $txt = (Short $g.Name)
    foreach ($b in ($g.Buckets | Sort-Object { if ($_.Window -eq '5h') { 0 } else { 1 } })) {
        $lbl = if ($b.Window -eq '5h') { '5h' } elseif ($b.Window -match '^week') { 'wk' } else { $b.Window }
        $txt += ' ' + $lbl + ' ' + (Bar $b.Used 8) + ' ' + (Paint ('{0:N0}% used' -f $b.Used) (Tone $b.Used)) + '/' + ('{0:N0}% left' -f (100 - $b.Used))
        if ($b.Reset -and $b.Used -gt 0) {
            $r = [datetimeoffset]::Parse([string]$b.Reset).ToLocalTime()
            $fmt = if ($b.Window -eq '5h') { 'HH:mm' } else { 'MMM d' }
            $txt += (Paint (' (resets ' + $r.ToString($fmt) + ')') '2')
        }
    }
    $txt
}

# ---- line 1: context + cost
$line1 = @()
$ctxPct = 0.0
$cw = if ($s) { $s.context_window } else { $null }
if ($cw) {
    $size = Num $cw.context_window_size
    $pct  = Num $cw.used_percentage
    $tok  = $null
    $cu = $cw.current_usage
    if ($cu -is [System.Management.Automation.PSCustomObject]) {
        $tok = 0.0; foreach ($k in 'input_tokens','cache_creation_input_tokens','cache_read_input_tokens') { if ($null -ne $cu.$k) { $tok += [double]$cu.$k } }
    } elseif ($null -ne $cu) { $tok = [double]$cu }
    if ($null -eq $pct -and $size -and $null -ne $tok) { $pct = [math]::Round(100 * $tok / $size) }
    if ($null -eq $tok -and $size -and $null -ne $pct) { $tok = $size * $pct / 100 }
    if ($null -ne $pct) {
        $ctxPct = $pct
        $detail = if ($size -and $null -ne $tok) { '{0}/{1} {2}%' -f (Compact $tok), (Compact $size), [int]$pct } else { '{0}%' -f [int]$pct }
        $line1 += ('ctx ' + (Bar $pct) + ' ' + (Paint $detail (Tone $pct)))
    }
}
$cost = if ($s) { Num $s.cost.total_cost_usd } else { $null }
if ($null -ne $cost -and $cost -ge 0.005) { $line1 += (Paint ('${0:N2}' -f $cost) '2') }

# Active group first (by model name), the other on line 2
$model = if ($s) { [string]$s.model.display_name } else { '' }
$active = $null
if ($groups.Count) {
    $active = if ($model -match '(?i)claude|gpt') { $groups | Where-Object { $_.Name -match '(?i)claude|gpt' } | Select-Object -First 1 } else { $groups | Where-Object { $_.Name -match '(?i)gemini' } | Select-Object -First 1 }
    if (-not $active) { $active = $groups[0] }
    $line1 += (Format-Group $active)
} else {
    $line1 += (Paint 'quota unavailable' '2')
}
if ($ctxPct -ge 85) { $line1 += (Paint 'consider /compact' '31') }

$lines = @(($line1 -join (Paint $SEP '2')))
$others = @($groups | Where-Object { $_ -ne $active })
if ($others.Count) { $lines += (($others | ForEach-Object { Format-Group $_ }) -join (Paint $SEP '2')) }

foreach ($l in $lines) { [Console]::Out.WriteLine($l) }
exit 0
