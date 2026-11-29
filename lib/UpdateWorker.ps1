param(
    [ValidateSet('Check','Download')][string]$Mode,
    [Parameter(Mandatory=$true)][string]$Folder,
    [string]$Tag,
    [string]$Destination,
    [ValidateSet('Zip','Single')][string]$Package = 'Zip'
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Management\Microsoft.PowerShell.Management.psd1') -ErrorAction Stop
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$headers = @{Accept='application/vnd.github+json'; 'User-Agent'='Binder-by-Hatiksu'; 'X-GitHub-Api-Version'='2022-11-28'}
$base = 'https://api.github.com/repos/hatiksu/ahk_binder/releases'
$part = $null
try {
    if ($Mode -eq 'Check') { $url = $base + '/latest' }
    else {
        if ($Tag -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Некорректная версия релиза.' }
        $url = $base + '/tags/' + $Tag
    }
    $release = Invoke-RestMethod -Uri $url -Headers $headers -TimeoutSec 30
    if ($release.draft -or $release.prerelease -or $release.tag_name -notmatch '^v[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Нет подходящего стабильного релиза.' }
    $tagName = [string]$release.tag_name
    $name = if ($Package -eq 'Single') { 'Binder-by-Hatiksu.ahk' } else { 'Binder-by-Hatiksu-' + $tagName + '.zip' }
    $asset = @($release.assets | Where-Object { $_.name -ceq $name -and $_.state -eq 'uploaded' })
    if ($asset.Count -ne 1) { throw 'Архив релиза ещё не загружен. Попробуй позже.' }
    $asset = $asset[0]
    $expectedUrl = 'https://github.com/hatiksu/ahk_binder/releases/download/' + $tagName + '/' + [Uri]::EscapeDataString($name)
    if ($asset.browser_download_url -cne $expectedUrl) { throw 'Некорректный адрес архива.' }
    if ($Mode -eq 'Check') {
        [IO.File]::WriteAllText((Join-Path $Folder 'notes.txt'), [string]$release.body, [Text.UTF8Encoding]::new($false))
        $state = "[State]`r`nResult=ready`r`nTag=$tagName`r`nName=$name`r`n"
    } else {
        if ($asset.digest -notmatch '^sha256:([a-fA-F0-9]{64})$') { throw 'GitHub не предоставил контрольную сумму архива.' }
        $digest = $Matches[1]
        $part = $Destination + '.' + [Guid]::NewGuid().ToString('N') + '.part'
        Invoke-WebRequest -UseBasicParsing -Uri $expectedUrl -Headers @{'User-Agent'='Binder-by-Hatiksu'} -OutFile $part -TimeoutSec 180
        if ((Get-Item -LiteralPath $part).Length -ne [long]$asset.size -or (Get-FileHash -LiteralPath $part -Algorithm SHA256).Hash -ine $digest) { throw 'Архив не прошёл проверку целостности. Попробуй скачать снова.' }
        Move-Item -LiteralPath $part -Destination $Destination -Force
        $part = $null
        [IO.File]::WriteAllText(($Destination + '.sha256'), $digest, [Text.UTF8Encoding]::new($false))
        $state = "[State]`r`nResult=downloaded`r`n"
    }
} catch {
    $message = $_.Exception.Message -replace '[\r\n]', ' '
    $state = "[State]`r`nResult=error`r`nMessage=$message`r`n"
} finally {
    if ($part -and (Test-Path -LiteralPath $part)) { Remove-Item -LiteralPath $part -Force }
}
[IO.File]::WriteAllText((Join-Path $Folder 'state.tmp'), $state, [Text.Encoding]::Unicode)
Move-Item -LiteralPath (Join-Path $Folder 'state.tmp') -Destination (Join-Path $Folder 'state.ini') -Force
