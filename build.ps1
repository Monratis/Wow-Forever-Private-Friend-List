<#
.SYNOPSIS
    Builds PrivateFriendsList into dist/PrivateFriendsList-v<version>.zip and dist/PrivateFriendsList.zip.
.PARAMETER Deploy
    Also replaces the addon folder in the game (only that folder; other addons are never touched).
#>
param(
    [string]$OutputDir = "dist",
    [switch]$Deploy,
    [string]$AddOnsDir = "G:\World of Warcraft\_forever_\Interface\AddOns"
)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$addonName = "PrivateFriendsList"
$tocPath = Join-Path $root "$addonName.toc"
$version = ((Select-String -Path $tocPath -Pattern '## Version:\s*(.+)' | Select-Object -First 1).Matches.Groups[1].Value).Trim()

$outDir = Join-Path $root $OutputDir
$stageRoot = Join-Path $outDir "stage"
$stageDir = Join-Path $stageRoot $addonName
if (Test-Path $stageRoot) { Remove-Item -Recurse -Force $stageRoot }
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
Write-Host "Building $addonName $version" -ForegroundColor Cyan

foreach ($file in @("$addonName.toc", "README.md", "LICENSE", "CHANGELOG.md", "icon.tga")) {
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
    if (Test-Path $dest) { continue }
    Copy-Item $src $dest
    Write-Host "  + $file" -ForegroundColor Gray
}

$versionZip = Join-Path $outDir "$addonName-v$version.zip"
$latestZip = Join-Path $outDir "$addonName.zip"
foreach ($z in @($versionZip, $latestZip)) { if (Test-Path $z) { Remove-Item -Force $z } }
Compress-Archive -Path $stageDir -DestinationPath $versionZip
Copy-Item $versionZip $latestZip -Force

if ($Deploy) {
    $target = Join-Path $AddOnsDir $addonName
    if (Test-Path $target) { Remove-Item -Recurse -Force $target }
    Copy-Item -Recurse $stageDir $AddOnsDir
    Write-Host "Deployed to $target" -ForegroundColor Green
}
Remove-Item -Recurse -Force $stageRoot
Write-Host "Done: $versionZip" -ForegroundColor Green
