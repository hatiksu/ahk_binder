param(
    [Parameter(Mandatory=$true)][string]$Folder,
    [Parameter(Mandatory=$true)][string]$Root,
    [Parameter(Mandatory=$true)][string]$Tag,
    [Parameter(Mandatory=$true)][string]$Ahk,
    [int]$ParentPID,
    [string]$ScriptPath,
    [ValidateSet('Zip','Single')][string]$Package = 'Zip',
    [switch]$Rollback,
    [switch]$NoRestart
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Management\Microsoft.PowerShell.Management.psd1') -ErrorAction Stop
$main = if ($ScriptPath) { [IO.Path]::GetFullPath($ScriptPath) } else { Join-Path $Root 'Binder by Hatiksu.ahk' }
$changed = @()
$backup = $null
try {
    if (!$NoRestart -and (Test-Path -LiteralPath (Join-Path $Folder 'UpdateScreen.ahk'))) {
        Start-Process -FilePath $Ahk -ArgumentList @('/ErrorStdOut',('"'+(Join-Path $Folder 'UpdateScreen.ahk')+'"'),[string]$PID) -WindowStyle Hidden | Out-Null
    }
    if ($Tag -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Некорректная версия.' }
    $rootPath = [IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
    if ([IO.Path]::GetDirectoryName($main) -ine $Root.TrimEnd('\')) { throw 'Скрипт находится вне папки биндера.' }
    $packageName = if ($Package -eq 'Single') { 'package.ahk' } else { 'package.zip' }
    $archive = Join-Path $Folder $packageName
    $expected = [IO.File]::ReadAllText(($archive + '.sha256')).Trim()
    if ($expected -notmatch '^[a-fA-F0-9]{64}$' -or (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ine $expected) { throw 'Архив повреждён.' }
    $stage = Join-Path $Folder 'stage'
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    if ($Package -eq 'Single') {
        if ((Get-Item -LiteralPath $archive).Length -gt 20MB) { throw 'Файл обновления слишком большой.' }
        $source = [IO.File]::ReadAllText($archive)
        if ($source -notmatch '#Requires AutoHotkey v2.0' -or $source -notmatch 'static standalone := true' -or $source -notmatch [regex]::Escape("this.version := '" + $Tag.Substring(1) + "'")) { throw 'Некорректная сборка обновления.' }
        $files = @([IO.Path]::GetFileName($main))
        Copy-Item -LiteralPath $archive -Destination (Join-Path $stage $files[0])
    } else {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $prefix = 'Binder-by-Hatiksu-' + $Tag + '/'
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    $files = @()
    $seen = @{}
    $total = 0L
    try {
        foreach ($entry in $zip.Entries) {
            if (!$entry.FullName.StartsWith($prefix, [StringComparison]::Ordinal)) { throw 'Неизвестная структура архива.' }
            $relative = $entry.FullName.Substring($prefix.Length)
            if ($relative -eq '') { continue }
            if ($relative.Contains('\') -or $relative -match '(^/|:|(^|/)\.\.?(/|$))' -or (($entry.ExternalAttributes -shr 16) -band 61440) -eq 40960) { throw 'Некорректный путь в архиве.' }
            $top = $relative.Split('/')[0]
            $allowed = @('lib','configs','assets','.github','scripts','src','rules') -contains $top
            if (!$allowed -and @('Binder by Hatiksu.ahk','README.md','CHANGELOG.md','AGENTS.md','.gitignore') -notcontains $relative) { throw 'Неожиданный файл в архиве: ' + $relative }
            if ($relative.EndsWith('/')) { continue }
            if ($seen.ContainsKey($relative)) { throw 'Повторный путь в архиве.' }
            $seen[$relative] = $true
            $total += $entry.Length
            if ($total -gt 100MB -or $seen.Count -gt 10000) { throw 'Архив слишком большой.' }
            $destination = [IO.Path]::GetFullPath((Join-Path $rootPath $relative))
            if (!$destination.StartsWith($rootPath, [StringComparison]::OrdinalIgnoreCase)) { throw 'Путь выходит за папку биндера.' }
            $ancestor = $destination
            while ($ancestor.Length -gt $rootPath.Length) {
                if ((Test-Path -LiteralPath $ancestor) -and ((Get-Item -LiteralPath $ancestor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Нельзя обновить файл через ссылку.' }
                $ancestor = [IO.Path]::GetDirectoryName($ancestor)
            }
            $staged = Join-Path $stage $relative
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($staged)) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $staged, $false)
            $files += $relative
        }
    } finally { $zip.Dispose() }
    if ($files -notcontains 'Binder by Hatiksu.ahk' -or $files -notcontains 'lib/UpdateWorker.ps1') { throw 'В архиве нет обязательных файлов.' }
    $source = [IO.File]::ReadAllText((Join-Path $stage 'Binder by Hatiksu.ahk'))
    if ($source -notmatch [regex]::Escape("this.version := '" + $Tag.Substring(1) + "'")) { throw 'Версия скрипта не совпадает с релизом.' }
    }
    if ($ParentPID -gt 0) {
        $parent = Get-Process -Id $ParentPID -ErrorAction SilentlyContinue
        if ($parent) {
            if (!$parent.WaitForExit(30000)) { throw 'Биндер не завершился для обновления.' }
        }
    }
    $backup = Join-Path $rootPath ('data/update-backups/' + $Tag + '-' + [Guid]::NewGuid().ToString('N'))
    foreach ($relative in $files) {
        $destination = Join-Path $rootPath $relative
        $exists = Test-Path -LiteralPath $destination
        if ($exists) {
            $copy = Join-Path $backup $relative
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($copy)) | Out-Null
            Copy-Item -LiteralPath $destination -Destination $copy
        }
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination)) | Out-Null
        $changed += @{Path=$relative; Existed=$exists}
        Copy-Item -LiteralPath (Join-Path $stage $relative) -Destination $destination -Force
    }
    if ($Rollback) {
        $installed = [IO.File]::ReadAllText($main)
        $installed = $installed.Replace('this.Check(true)', 'this.Check(false)')
        [IO.File]::WriteAllText($main, $installed, [Text.UTF8Encoding]::new($true))
    }
    $notes = Join-Path $Folder 'notes.txt'
    if (Test-Path -LiteralPath $notes) { Copy-Item -LiteralPath $notes -Destination (Join-Path $rootPath 'data/update-notes.txt') -Force }
    [IO.File]::WriteAllText((Join-Path $rootPath 'data/update-result.txt'), 'Обновлено до ' + $Tag, [Text.UTF8Encoding]::new($false))
} catch {
    $failure = $_.Exception.Message
    $rollbackError = $false
    for ($index=$changed.Count-1; $index -ge 0; $index--) {
        $item = $changed[$index]
        try {
            $destination = Join-Path $Root $item.Path
            if ($item.Existed) { Copy-Item -LiteralPath (Join-Path $backup $item.Path) -Destination $destination -Force }
            elseif (Test-Path -LiteralPath $destination) { Remove-Item -LiteralPath $destination -Force }
        } catch { $rollbackError = $true }
    }
    [IO.File]::WriteAllText((Join-Path $Folder 'install-error.txt'), $failure, [Text.UTF8Encoding]::new($false))
    $resultFolder = Join-Path $Root 'data'
    [IO.Directory]::CreateDirectory($resultFolder) | Out-Null
    [IO.File]::WriteAllText((Join-Path $resultFolder 'update-result.txt'), 'Не удалось обновить: ' + $failure, [Text.UTF8Encoding]::new($false))
    if ($rollbackError) { exit 1 }
}
if (!$NoRestart -and (Test-Path -LiteralPath $main)) {
    Start-Process -FilePath $Ahk -ArgumentList @('/ErrorStdOut',('"'+$main+'"')) -WorkingDirectory $Root -WindowStyle Hidden
}
