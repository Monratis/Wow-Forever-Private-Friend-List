<#
.SYNOPSIS
    Checks and builds PrivateFriendsList into dist/PrivateFriendsList-v<version>.zip and dist/PrivateFriendsList.zip.
.DESCRIPTION
    1. Runs check.ps1 (syntax, imports, load test, translations, simulator scenarios) - stops on any problem.
    2. Builds the zip with PrivateFriendsList/ as its root folder.
    3. With -Deploy: extracts that same zip into the game's AddOns folder (like Who Won That's workflow), replacing
       only the PrivateFriendsList folder. Other addons, WTF and saved variables are never touched.
.PARAMETER Deploy
    Install the freshly built zip into the game.
.PARAMETER SkipCheck
    Build without running check.ps1 first (not recommended).
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File build.ps1 -Deploy
#>
param(
    [string]$OutputDir = "dist",
    [switch]$Deploy,
    [switch]$SkipCheck,
    [string]$AddOnsDir = "G:\World of Warcraft\_forever_\Interface\AddOns"
)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$addonName = "PrivateFriendsList"
$tocPath = Join-Path $root "$addonName.toc"
$version = ((Select-String -Path $tocPath -Pattern '## Version:\s*(.+)' | Select-Object -First 1).Matches.Groups[1].Value).Trim()

# ----- 1. checks -----
if (-not $SkipCheck) {
    Write-Host "Checking $addonName $version" -ForegroundColor Cyan
    & powershell -ExecutionPolicy Bypass -File (Join-Path $root "check.ps1")
    if ($LASTEXITCODE -ne 0) { throw "check.ps1 found problems - nothing was built or deployed." }
}

# ----- 2. build -----
$outDir = Join-Path $root $OutputDir
$stageRoot = Join-Path $outDir "stage"
$stageDir = Join-Path $stageRoot $addonName
if (Test-Path $stageRoot) { Remove-Item -Recurse -Force $stageRoot }
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
Write-Host "Building $addonName $version" -ForegroundColor Cyan

foreach ($file in @("$addonName.toc", "Bindings.xml", "README.md", "LICENSE", "CHANGELOG.md", "icon.tga")) {
    $src = Join-Path $root $file
    if (Test-Path $src) { Copy-Item $src $stageDir; Write-Host "  + $file" -ForegroundColor Gray }
}
# Libraries are copied whole: some are loaded through an .xml that lists more files.
New-Item -ItemType Directory -Force -Path (Join-Path $stageDir "src") | Out-Null
Copy-Item -Recurse (Join-Path $root "src\libs") (Join-Path $stageDir "src\libs")
Write-Host "  + src\libs" -ForegroundColor Gray
$tocFiles = Get-Content $tocPath | Where-Object { $_ -match '\.lua\s*$' -and $_ -notmatch '/libs/' } | ForEach-Object { $_.Trim() }
foreach ($file in $tocFiles) {
    $src = Join-Path $root $file
    if (-not (Test-Path $src)) { throw "Listed in the .toc but missing: $file" }
    $dest = Join-Path $stageDir $file
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    Copy-Item $src $dest
    Write-Host "  + $file" -ForegroundColor Gray
}

$versionZip = Join-Path $outDir "$addonName-v$version.zip"
$latestZip = Join-Path $outDir "$addonName.zip"
foreach ($z in @($versionZip, $latestZip)) { if (Test-Path $z) { Remove-Item -Force $z } }
Compress-Archive -Path $stageDir -DestinationPath $versionZip
Copy-Item $versionZip $latestZip -Force
Remove-Item -Recurse -Force $stageRoot
Write-Host "Built: $versionZip" -ForegroundColor Green

# ----- 3. deploy: extract the zip into the game -----
if ($Deploy) {
    if (-not (Test-Path $AddOnsDir)) { throw "AddOns folder not found: $AddOnsDir" }
    $target = Join-Path $AddOnsDir $addonName
    if (Test-Path $target) { Remove-Item -Recurse -Force $target } # only our own folder: no stale files stay behind
    Expand-Archive -Path $latestZip -DestinationPath $AddOnsDir -Force
    # the installed copy must list exactly the files of the .toc
    $missing = Get-Content (Join-Path $target "$addonName.toc") | Where-Object { $_ -match '\.(lua|xml)\s*$' } |
        ForEach-Object { $_.Trim() } | Where-Object { -not (Test-Path (Join-Path $target $_)) }
    if ($missing) { throw "Installed copy is missing: $($missing -join ', ')" }
    Write-Host "Deployed $addonName $version to $target" -ForegroundColor Green
    Write-Host "In game: /reload (restart the game if the .toc file list changed)." -ForegroundColor Gray
}
