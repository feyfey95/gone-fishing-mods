param([string]$GameWin64)
$ErrorActionPreference = 'Stop'
if (-not $GameWin64) { $GameWin64 = Read-Host 'Paste your GONEfishing Binaries\Win64 folder' }
$root = [IO.Path]::GetFullPath($GameWin64.Trim().Trim('"')).TrimEnd('\')
if (-not (Test-Path -LiteralPath (Join-Path $root 'GONEfishing-Win64-Shipping.exe') -PathType Leaf)) { throw 'Game executable missing. Check the Win64 folder.' }
if (Get-Process GONEfishing* -ErrorAction SilentlyContinue) { throw 'Close GONE Fishing before uninstalling.' }
$container = Join-Path $root 'GFM-Coop-Backups'
if (-not (Test-Path -LiteralPath $container -PathType Container)) { throw 'No installer backups found. Cannot reconstruct the original files.' }
if ((Get-Item -LiteralPath $container -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected backup directory link.' }
$count = 0
foreach ($backup in (Get-ChildItem -LiteralPath $container -Directory | Sort-Object Name -Descending)) {
    if ($backup.Name -notmatch '^\d{8}T\d{9}Z$') { continue }
    $recordPath = Join-Path $backup.FullName 'record.json'
    if (($backup.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ((Get-Item -LiteralPath $recordPath -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unexpected backup record link.' }
    $record = Get-Content -LiteralPath $recordPath -Raw | ConvertFrom-Json
    if ($record.Status -in @('restored','rolled_back')) { continue }
    if ($record.Status -notin @('installed_verified','restoring')) { throw ('Incomplete installation record: '+$backup.Name) }
    & (Join-Path $PSScriptRoot 'Restore.ps1') -BackupPath $backup.FullName
    $count++
}
Write-Host ("Finished. Restored {0} recorded installation(s)." -f $count)
