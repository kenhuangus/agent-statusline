# Codex CLI status line provider (session-awareness style), as a newline-delimited MCP server over stdio.
#   ctx ████░░░░░░ 82.4k/258.0k 32% · $0.41 · 5h ██░░░░░░ 23% used/77% left (resets 14:05) · wk █░░░░░░░ 7% used/93% left (resets Dec 20)
# Codex reads `ui://session-awareness/footer` about once a second and passes the thread snapshot in
# params._meta["com.openai/codex-statusline-state"]. Each read must finish within 1 s, so this never
# shells out: everything comes from the snapshot.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding  = $utf8
[Console]::OutputEncoding = $utf8
$stdout = New-Object System.IO.StreamWriter([Console]::OpenStandardOutput(), $utf8)
$stdout.AutoFlush = $true
$stdin = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), $utf8)

$URI  = 'ui://session-awareness/footer'
$FULL = [string][char]0x2588
$LITE = [string][char]0x2591
$DOT  = [string][char]0x00B7

function Tone([double]$p) { if ($p -ge 85) { 'red' } elseif ($p -ge 60) { 'yellow' } else { 'status-metadata' } }
function Fill([double]$p) { if ($p -ge 85) { 'red' } elseif ($p -ge 60) { 'yellow' } else { 'green' } }
function T([string]$text, [string]$color) {
    if ($color) { @{ type = 'text'; props = @{ color = $color }; children = @($text) } } else { $text }
}
function Compact([double]$n) {
    if ($n -ge 1000000) { '{0:N1}M' -f ($n / 1000000) } elseif ($n -ge 1000) { '{0:N1}k' -f ($n / 1000) } else { '{0:N0}' -f $n }
}
# A bar is a gap-0 row: filled cells = used, shaded cells = remaining.
function Bar([double]$p, [int]$w) {
    $f = [int][math]::Min($w, [math]::Round($w * [math]::Min($p, 100) / 100.0))
    if ($p -gt 0 -and $f -eq 0) { $f = 1 }
    $kids = @()
    if ($f -gt 0) { $kids += (T ($FULL * $f) (Fill $p)) }
    if ($w - $f -gt 0) { $kids += (T ($LITE * ($w - $f)) 'status-metadata') }
    @{ type = 'row'; props = @{ gap = 0 }; children = $kids }
}
function Sep { T $DOT 'status-metadata' }

function Render($state) {
    $items = @()
    $thread = $state.thread
    $ctxPct = 0.0

    # Context window
    $ctx = $thread.usage.context
    if ($ctx -and $null -ne $ctx.used_percentage) {
        $ctxPct = [double]$ctx.used_percentage
        $detail = if ($null -ne $ctx.used_tokens -and $null -ne $ctx.context_window_size) {
            '{0}/{1} {2}%' -f (Compact $ctx.used_tokens), (Compact $ctx.context_window_size), [int]$ctxPct
        } else { '{0}%' -f [int]$ctxPct }
        $items += @{ type = 'row'; props = @{ gap = 1 }; children = @('ctx', (Bar $ctxPct 10), (T $detail (Tone $ctxPct))) }
    }

    # Cost (or credits)
    $cost = $thread.usage.cost
    if ($cost -and $null -ne $cost.total_cost_usd -and [double]$cost.total_cost_usd -ge 0.005) {
        $items += (T ('${0:N2}' -f [double]$cost.total_cost_usd) 'status-metadata')
    } elseif ($cost -and $null -ne $cost.total_credits -and [double]$cost.total_credits -gt 0) {
        $items += (T ('{0:N1} credits' -f [double]$cost.total_credits) 'status-metadata')
    }

    # Plan rate limits: primary (usually 5h) and secondary (usually weekly) per limit
    $snaps = @($state.account.rate_limits)
    foreach ($snap in $snaps) {
        if (-not $snap) { continue }
        foreach ($win in @($snap.primary_limit, $snap.secondary_limit)) {
            if (-not $win -or $null -eq $win.used_percent) { continue }
            $used = [math]::Max(0.0, [double]$win.used_percent)
            $left = [math]::Max(0.0, 100.0 - $used)
            $m = $win.window_minutes
            $label = if ($null -eq $m) { 'limit' } elseif ($m -eq 300) { '5h' } elseif ($m -eq 10080) { 'wk' } elseif ($m % 1440 -eq 0) { '{0}d' -f ($m / 1440) } elseif ($m % 60 -eq 0) { '{0}h' -f ($m / 60) } else { '{0}m' -f $m }
            if ($snaps.Count -gt 1 -and $snap.limit_name) { $label = "$($snap.limit_name) $label" }
            $kids = @($label, (Bar $used 8), (T ('{0:N0}% used' -f $used) (Tone $used)), ('{0:N0}% left' -f $left))
            if ($null -ne $win.resets_at -and $used -gt 0) {
                $r = [DateTimeOffset]::FromUnixTimeSeconds([int64]$win.resets_at).ToLocalTime()
                $fmt = if ($null -ne $m -and $m -le 1440) { 'HH:mm' } else { 'MMM d' }
                $kids += (T ('(resets ' + $r.ToString($fmt) + ')') 'status-metadata')
            }
            $items += @{ type = 'row'; props = @{ gap = 1 }; children = $kids }
        }
    }

    if ($thread.agent.state -and $thread.agent.state -ne 'ready') {
        $items += @{ type = 'italic'; children = @([string]$thread.agent.state) }
    }
    if ($ctxPct -ge 85) { $items += (T 'consider /compact' 'red') }

    if (-not $items.Count) { return $null }
    $kids = @()
    for ($i = 0; $i -lt $items.Count; $i++) {
        if ($i -gt 0) { $kids += (Sep) }
        $kids += $items[$i]
    }
    @{ type = 'row'; props = @{ gap = 1; wrap = 'wrap' }; children = $kids }
}

$TOOL = @{
    name        = 'statusline'
    title       = 'Session awareness (context, cost, plan limits)'
    description = 'Context fill, session cost and 5h/weekly plan limits (used vs left) in the Codex footer.'
    inputSchema = @{ type = 'object'; properties = @{} }
    _meta       = @{ 'openai/ui' = @{ entrypoints = @(@{ type = 'statusline'; resourceUri = $URI }) } }
}

function Respond([string]$method, $params) {
    switch ($method) {
        'initialize' { return @{ protocolVersion = '2025-06-18'; capabilities = @{ tools = @{}; resources = @{} }; serverInfo = @{ name = 'session-awareness-statusline'; version = '1.0.0' } } }
        'ping' { return @{} }
        'tools/list' { return @{ tools = @($TOOL) } }
        'tools/call' {
            if ($params.name -ne 'statusline') { throw [ArgumentException]'Unknown tool name' }
            return @{ content = @(@{ type = 'text'; text = "The statusline resource is $URI." }) }
        }
        'resources/list' { return @{ resources = @(@{ name = 'footer'; uri = $URI; mimeType = 'application/json' }) } }
        'resources/templates/list' { return @{ resourceTemplates = @() } }
        'resources/read' {
            if ($params.uri -ne $URI) { throw [ArgumentException]'Unknown resource URI' }
            $state = $null
            if ($params._meta) { $state = $params._meta.'com.openai/codex-statusline-state' }
            $tree = if ($state) { Render $state } else { $null }
            $text = if ($null -eq $tree) { 'null' } else { ConvertTo-Json -InputObject $tree -Depth 30 -Compress }
            return @{ contents = @(@{ uri = $URI; mimeType = 'application/json'; text = $text }) }
        }
        default { throw [System.Collections.Generic.KeyNotFoundException]$method }
    }
}

while ($true) {
    $line = $stdin.ReadLine()
    if ($null -eq $line) { break }
    if (-not $line.Trim()) { continue }
    $reply = [ordered]@{ jsonrpc = '2.0'; id = $null }
    try {
        $req = $line | ConvertFrom-Json
        if (-not $req.method) { $reply.error = @{ code = -32600; message = 'Invalid request' } }
        elseif (-not $req.PSObject.Properties['id']) { continue }   # notification
        else {
            $reply.id = $req.id
            $reply.result = Respond ([string]$req.method) $req.params
        }
    } catch [System.Collections.Generic.KeyNotFoundException] {
        $reply.error = @{ code = -32601; message = 'Method not found' }
    } catch [ArgumentException] {
        $reply.error = @{ code = -32602; message = $_.Exception.Message }
    } catch {
        if ($null -eq $reply.id) { $reply.error = @{ code = -32700; message = 'Parse error' } }
        else { $reply.error = @{ code = -32603; message = $_.Exception.Message } }
    }
    $stdout.WriteLine((ConvertTo-Json -InputObject $reply -Depth 40 -Compress))
}
