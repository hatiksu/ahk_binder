param(
    [Parameter(Mandatory=$true)][string]$Catalog,
    [Parameter(Mandatory=$true)][string]$Cache,
    [Parameter(Mandatory=$true)][string]$Parser,
    [string]$ImportFile,
    [string]$TopicID
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1') -ErrorAction Stop
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Management\Microsoft.PowerShell.Management.psd1') -ErrorAction Stop
$ProgressPreference = 'SilentlyContinue'
[Diagnostics.Process]::GetCurrentProcess().PriorityClass = 'BelowNormal'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -Path $Parser
[IO.Directory]::CreateDirectory($Cache) | Out-Null
$catalogue = Get-Content -LiteralPath $Catalog -Raw -Encoding UTF8 | ConvertFrom-Json
$updated = 0
$loaded = 0
$errors = 0
function Save-Text([string]$path,[string]$text) {
    [IO.File]::WriteAllText(($path + '.tmp'), $text, [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath ($path + '.tmp') -Destination $path -Force
}
foreach ($topic in $catalogue) {
    if ($ImportFile -and $topic.id -ne $TopicID) { continue }
    try {
        $uri = [Uri]$topic.url
        if ($uri.Scheme -ne 'https' -or $uri.Host -ne 'forum.majestic-rp.ru' -or $topic.id -notmatch '^\d+$') { throw 'Неправильный источник правил.' }
        $pages = [Collections.Generic.List[string]]::new()
        if ($ImportFile) {
            $html = [IO.File]::ReadAllText($ImportFile)
            $pages.Add([ForumParser]::Parse($html,$topic.url))
        } else {
            try {
            $url = $topic.url
            $seen = @{}
            while ($url) {
                if ($seen.ContainsKey($url) -or $seen.Count -ge 200) { throw 'Не удалось прочитать все страницы темы.' }
                $seen[$url] = $true
                $response = Invoke-WebRequest -UseBasicParsing -Uri $url -TimeoutSec 10 -Headers @{'User-Agent'='Binder-by-Hatiksu/0.13.0'; Accept='text/html'}
                if ($response.BaseResponse.ResponseUri.Host -ne 'forum.majestic-rp.ru') { throw 'Форум перенаправил запрос на другой сайт.' }
                $pages.Add([ForumParser]::Parse($response.Content,$url))
                $url = [ForumParser]::Next($response.Content,$url,$topic.id)
                if ($url) { Start-Sleep -Milliseconds 250 }
            }
            $kind = 'online'
            } catch {
                $previousMeta = Join-Path $Cache ($topic.id + '.ini')
                if ((Test-Path -LiteralPath $previousMeta) -and ([IO.File]::ReadAllText($previousMeta).Contains('Source=online'))) { throw }
                if (!$topic.mirror -or ([Uri]$topic.mirror).Host -ne 'majestic.wiki') { throw }
                $copy = Invoke-WebRequest -UseBasicParsing -Uri $topic.mirror -TimeoutSec 20
                $pages.Clear()
                $pages.Add([ForumParser]::ParseMirror($copy.Content))
                $kind = 'mirror'
            }
        }
        $text = [string]::Join("`n`n",$pages)
        $file = Join-Path $Cache ($topic.id + '.txt')
        if (!(Test-Path -LiteralPath $file) -or [IO.File]::ReadAllText($file) -cne $text) {
            Save-Text $file $text
            $updated++
        }
        $loaded++
        $stamp = [DateTime]::Now.ToString('dd.MM.yyyy HH:mm')
        if ($ImportFile) { $kind = 'import' }
        Save-Text (Join-Path $Cache ($topic.id + '.ini')) "[State]`r`nChecked=$stamp`r`nSource=$kind`r`n"
    } catch {
        $errors++
        $message = $_.Exception.Message -replace '[\r\n]',' '
        Save-Text (Join-Path $Cache ($topic.id + '.error.txt')) $message
    }
    Save-Text (Join-Path $Cache 'progress.ini') "[State]`r`nLoaded=$loaded`r`nUpdated=$updated`r`nErrors=$errors`r`nDone=0`r`n"
}
Save-Text (Join-Path $Cache 'progress.ini') "[State]`r`nLoaded=$loaded`r`nUpdated=$updated`r`nErrors=$errors`r`nDone=1`r`n"
