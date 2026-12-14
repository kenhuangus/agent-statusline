# Background refresher for the agy status line quota cache (started detached by statusline-usage.ps1).
$ErrorActionPreference = 'SilentlyContinue'
$dir   = Join-Path $env:USERPROFILE '.gemini\antigravity-cli'
$cache = Join-Path $dir 'statusline-usage-cache.json'
$lock  = Join-Path $dir 'statusline-refresh.lock'
try {
    $raw = (& (Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe') usage --json 2>$null | Out-String).Trim()
    if ($raw) {
        $j = $raw | ConvertFrom-Json
        if ($j.command.data.groups) {
            $tmp = "$cache.tmp"
            [IO.File]::WriteAllText($tmp, $raw)
            Move-Item -LiteralPath $tmp -Destination $cache -Force
        }
    }
} finally {
    Remove-Item -LiteralPath $lock -Force
}
