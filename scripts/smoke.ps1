# Smoke test for clawdcursor-zig stdio MCP server.
# Sends initialize + tools/list + a few tool calls, verifies JSON-RPC responses.

$ErrorActionPreference = "Stop"
$bin = "$PSScriptRoot\..\zig-out\bin\clawdcursor-zig.exe"
if (-not (Test-Path $bin)) {
    Write-Error "binary missing: $bin"
}

$lines = @(
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}',
    '{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}',
    '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}',
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_screen_size","arguments":{}}}',
    '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"wait","arguments":{"ms":50}}}',
    '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"get_windows","arguments":{}}}'
) -join "`n"

$input_file = New-TemporaryFile
$output_file = New-TemporaryFile
[System.IO.File]::WriteAllText($input_file.FullName, $lines + "`n", (New-Object System.Text.UTF8Encoding($false)))

$proc = Start-Process -FilePath $bin -RedirectStandardInput $input_file.FullName -RedirectStandardOutput $output_file.FullName -NoNewWindow -PassThru
$proc.WaitForExit(10000) | Out-Null
if (-not $proc.HasExited) { $proc.Kill() }

$out = Get-Content $output_file.FullName
Write-Host "=== responses ===" -ForegroundColor Cyan
foreach ($line in $out) {
    if ($line.Length -gt 300) {
        Write-Host ($line.Substring(0, 300) + "...[truncated " + ($line.Length - 300) + "B]")
    } else {
        Write-Host $line
    }
}

$tools_listed = ($out | Where-Object { $_ -match '"tools":\[' }).Count
$screen_ok = ($out | Where-Object { $_ -match '"width":\d+' }).Count
$wait_ok = ($out | Where-Object { $_ -match 'slept_ms' }).Count
$windows_ok = ($out | Where-Object { $_ -match '"is_active"' }).Count

Write-Host ""
Write-Host "tools_listed:$tools_listed  screen_ok:$screen_ok  wait_ok:$wait_ok  windows_ok:$windows_ok" -ForegroundColor Yellow

Remove-Item $input_file.FullName -Force
Remove-Item $output_file.FullName -Force
