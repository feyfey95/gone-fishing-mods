param([string]$BackupPath)
$ErrorActionPreference = 'Stop'
if (-not $BackupPath) { $BackupPath = Read-Host 'Paste the backup folder printed by Install.ps1' }
if (@(Get-Process GONEfishing* -ErrorAction SilentlyContinue).Count -gt 0) { throw 'Close GONE Fishing first.' }
$backupRoot = [IO.Path]::GetFullPath($BackupPath.Trim().Trim('"')).TrimEnd('\')
$container = [IO.DirectoryInfo][IO.Path]::GetDirectoryName($backupRoot)
if ($container.Name -ine 'GFM-Coop-Backups') { throw 'Unexpected backup location.' }
$gameRoot = $container.Parent.FullName
if (-not [IO.File]::Exists((Join-Path $gameRoot 'GONEfishing-Win64-Shipping.exe'))) { throw 'Game root missing.' }
function Join-Safe([string]$Root,[string]$Relative) {
    if ([IO.Path]::IsPathRooted($Relative)) { throw 'Absolute path rejected.' }
    $result = [IO.Path]::GetFullPath((Join-Path $Root $Relative))
    if (-not $result.StartsWith($Root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Path escapes root.' }
    $cursor = $result
    while ($cursor.Length -ge $gameRoot.Length) {
        if ((Test-Path -LiteralPath $cursor) -and ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw ('Unexpected path link: '+$cursor) }
        if ($cursor -ieq $gameRoot) { break }
        $cursor = [IO.Path]::GetDirectoryName($cursor)
    }
    return $result
}
function Hash-File([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose(); $stream.Dispose() }
}
$recordPath = Join-Safe $backupRoot 'record.json'
$record = Get-Content -LiteralPath $recordPath -Raw | ConvertFrom-Json
if ($record.GameRoot -ine $gameRoot -or $record.Status -notin @('installed_verified','restoring')) { throw 'Backup is not an installed record for this game folder.' }
function Save-Record {
    $temp = Join-Path $backupRoot ([Guid]::NewGuid().ToString('N')+'.tmp')
    [IO.File]::WriteAllText($temp, ($record | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($true))
    [IO.File]::Replace($temp,$recordPath,(Join-Safe $backupRoot 'record.previous.json'))
}
$allowed = @((Get-Content -LiteralPath (Join-Path $PSScriptRoot 'manifest.json') -Raw | ConvertFrom-Json).Files.Path) + 'ue4ss/Mods/mods.txt'
$pending = @()
foreach ($entry in $record.Files) {
    if ($entry.Relative -notin $allowed) { throw ('Unknown installation file: '+$entry.Relative) }
    $target = Join-Safe $gameRoot $entry.Relative
    $current = if ([IO.File]::Exists($target)) { Hash-File $target } else { $null }
    if ($record.Status -eq 'restoring' -and $current -eq $entry.Before) { continue }
    if ($current -ne $entry.After) { throw ('Changed after installation; not overwriting: '+$entry.Relative) }
    if ($entry.Existed) {
        if ((Hash-File (Join-Safe $backupRoot ('files/'+$entry.Relative))) -ne $entry.Before) { throw 'Original backup hash mismatch.' }
    }
    $pending += $entry
}
$record.Status='restoring'
Save-Record
foreach ($entry in $pending) {
    $target = Join-Safe $gameRoot $entry.Relative
    if ($entry.Existed) { [IO.File]::Copy((Join-Safe $backupRoot ('files/'+$entry.Relative)),$target,$true) }
    else { Remove-Item -LiteralPath $target -Force }
}
$record.Status='restored'
Save-Record
Write-Host 'Restored original files. SaveGames were not changed.'
