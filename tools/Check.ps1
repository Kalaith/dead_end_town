<#
.SYNOPSIS
  Runs every headless check: script loading, the editor import, then tools/sim_checks.gd.
.DESCRIPTION
  tools/sim_checks.gd is the toolkit's check runner over every tools/checks/check_*.gd module; it prints PASS or
  FAIL per check. A step fails on a non-zero exit, a FAIL line or a SCRIPT ERROR. Prints one line per step and a
  summary; exits 1 when anything failed. Nothing opens a window or touches input.
.EXAMPLE
  .\tools\Check.ps1
  .\tools\Check.ps1 -Only save,travel      # checks whose name contains one of these
  .\tools\Check.ps1 -Bot                   # also run the scripted run to the ending (a few minutes)
#>
param(
    [string[]]$Only = @(),
    [switch]$Bot
)
$ErrorActionPreference = 'Stop'
$godot = Get-ChildItem -Path 'C:\Program Files\Godot' -Filter 'Godot_v4.7.*-stable_win64_console.exe' |
    Sort-Object { [version]($_.Name -replace '^Godot_v(\d+\.\d+(\.\d+)?)-.*', '$1') } -Descending | Select-Object -First 1
if (-not $godot) { throw 'Godot 4.7 console executable not found in C:\Program Files\Godot.' }
$project = Split-Path -Parent $PSScriptRoot
$failed = @()

function Invoke-Check([string]$Name, [string[]]$Arguments) {
    $started = Get-Date
    $output = & $godot.FullName @Arguments 2>&1 | Out-String
    $code = $LASTEXITCODE
    $seconds = ((Get-Date) - $started).TotalSeconds
    $bad = $code -ne 0 -or $output -match '(?m)^FAIL' -or $output -match 'SCRIPT ERROR'
    $label = if ($bad) { 'FAIL' } else { 'ok  ' }
    Write-Host ('{0} {1} ({2:N0}s)' -f $label, $Name, $seconds)
    if ($bad) {
        ($output -split "`n" | Where-Object { $_ -match '^FAIL|SCRIPT ERROR|^\s+at:' } | Select-Object -First 8) | ForEach-Object { Write-Host "     $_" }
        $script:failed += $Name
    }
}

if ($Only.Count -eq 0) {
    Invoke-Check 'parse_all' @('--headless', '--path', $project, '--script', 'res://tools/parse_all.gd')
    Invoke-Check 'editor import' @('--headless', '--editor', '--path', $project, '--quit')
}
if ($Only.Count -eq 0) {
    Invoke-Check 'sim_checks' @('--headless', '--path', $project, '--script', 'res://tools/sim_checks.gd')
}
foreach ($name in $Only) {
    Invoke-Check "sim_checks ($name)" @('--headless', '--path', $project, '--script', 'res://tools/sim_checks.gd', '--', "--module=$name")
}
if ($Bot) {
    Invoke-Check 'bot_ending' @('--headless', '--path', $project, '--script', 'res://tools/bot_ending.gd')
}
if ($failed.Count -gt 0) {
    Write-Host ("{0} failed: {1}" -f $failed.Count, ($failed -join ', '))
    exit 1
}
Write-Host 'All checks passed.'
exit 0
