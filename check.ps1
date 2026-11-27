<#
.SYNOPSIS
    Checks the addon code: syntax, forgotten imports, load order, behavior. Run before every build / deploy.
.DESCRIPTION
    1. luac -p on every file listed in PrivateFriendsList.toc (syntax).
    2. A global read in one addon file of a name that is a top-level local of another file = a missing
       `local X = ns.X` import (or a missing export). Libraries in src/libs are skipped.
    3. tools/loadtest.lua: loads all files (libraries included) in .toc order with a stub of the game API.
    4. tools/sim/run.lua: the scenarios in tools/scenarios against a fake WoW world with several players.
    Needs Lua 5.4 (winget install DEVCOM.Lua). Exit code 0 = all good.
#>
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not (Get-Command luac -ErrorAction SilentlyContinue)) { throw "luac not found. Install it: winget install DEVCOM.Lua" }

$toc = Join-Path $root "PrivateFriendsList.toc"
$all = Get-Content $toc | Where-Object { $_ -match '\.lua\s*$' } | ForEach-Object { $_.Trim() }
$files = $all | ForEach-Object { Join-Path $root $_ }
$own = $all | Where-Object { $_ -notmatch '/libs/' } | ForEach-Object { Join-Path $root $_ }
$problems = 0

Write-Host "1. Syntax" -ForegroundColor Cyan
foreach ($f in $files) {
    luac -p $f
    if ($LASTEXITCODE -ne 0) { $problems++ }
}

Write-Host "2. Imports (globals that are locals of another file)" -ForegroundColor Cyan
$topLocals = @{}
foreach ($f in $own) {
    foreach ($line in Get-Content $f) {
        if ($line -match '^local [\w, ]+ = ns\.') { continue }
        if ($line -match '^local function (\w+)') { $topLocals[$Matches[1]] = $f }
        elseif ($line -match '^local ([\w, ]+?)\s*(=|$)') {
            foreach ($n in $Matches[1].Split(',')) { if ($n.Trim() -ne '_') { $topLocals[$n.Trim()] = $f } }
        }
    }
}
foreach ($f in $own) {
    $globals = luac -l -l -p $f | Select-String '_ENV "(\w+)"' -AllMatches |
        ForEach-Object { $_.Matches } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
    foreach ($g in $globals) {
        if ($topLocals.ContainsKey($g) -and $topLocals[$g] -ne $f) {
            Write-Host ("  {0}: uses '{1}' without import (defined in {2})" -f (Split-Path $f -Leaf), $g, (Split-Path $topLocals[$g] -Leaf)) -ForegroundColor Red
            $problems++
        }
    }
}

Push-Location $root
Write-Host "2b. Lua 5.1 (what WoW runs): no syntax or library that only newer Lua has" -ForegroundColor Cyan
lua tools/lua51check.lua
if ($LASTEXITCODE -ne 0) { $problems++ }

Write-Host "3. Load test" -ForegroundColor Cyan
lua tools/loadtest.lua
if ($LASTEXITCODE -ne 0) { $problems++ }

Write-Host "3b. Translations (same ids and format specifiers in every language)" -ForegroundColor Cyan
lua tools/checklocales.lua
if ($LASTEXITCODE -ne 0) { $problems++ }

Write-Host "3c. Layout (every window in every language: cut texts, things outside, overlaps, anchors)" -ForegroundColor Cyan
lua tools/layout.lua
if ($LASTEXITCODE -ne 0) { $problems++ }

Write-Host "4. Simulator scenarios" -ForegroundColor Cyan
lua tools/sim/run.lua
if ($LASTEXITCODE -ne 0) { $problems++ }
Pop-Location

if ($problems -eq 0) { Write-Host "`nAll checks passed." -ForegroundColor Green; exit 0 }
Write-Host "`n$problems problem(s) found." -ForegroundColor Red
exit 1
