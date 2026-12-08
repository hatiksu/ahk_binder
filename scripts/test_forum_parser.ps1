param([string]$Root)
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1')
Add-Type -Path (Join-Path $Root 'lib/ForumParser.cs')
$url='https://forum.majestic-rp.ru/threads/test.8036/'
$html='<article data-content="post-1"><div class="bbWrapper"><h2>1. Раздел</h2><p>1.1 Первый пункт<br>Примечание</p><div>Исключение</div><a href="/attachments/map.png">Карта</a></div></article><article data-content="post-2"><div class="bbWrapper">Изменён пункт 1.1</div></article>'
$text=[ForumParser]::Parse($html,$url)
foreach($required in @('Первый пункт','Примечание','Исключение','Изменён пункт 1.1','https://forum.majestic-rp.ru/attachments/map.png')) { if(!$text.Contains($required)){throw ('Пропущено: '+$required)} }
$next=[ForumParser]::Next('<a rel="next" href="/threads/test.8036/page-2">Дальше</a>',$url,'8036')
if($next -ne ($url+'page-2')) {throw 'Не разобрана следующая страница'}
$rejected=$false
try { [ForumParser]::Parse('<html>Please turn JavaScript on</html>',$url) | Out-Null } catch {$rejected=$true}
if(!$rejected){throw 'Принята страница защиты'}
$folder=Join-Path $Root 'work/forum-fixture'
[IO.Directory]::CreateDirectory($folder)|Out-Null
$input=Join-Path $folder 'page.html'
[IO.File]::WriteAllText($input,$html,[Text.UTF8Encoding]::new($false))
& (Join-Path $Root 'lib/RulesWorker.ps1') -Catalog (Join-Path $Root 'rules/catalog.json') -Cache $folder -Parser (Join-Path $Root 'lib/ForumParser.cs') -ImportFile $input -TopicID '8036'
$before=[IO.File]::ReadAllText((Join-Path $folder '8036.txt'))
[IO.File]::WriteAllText($input,'<html>Access denied</html>')
& (Join-Path $Root 'lib/RulesWorker.ps1') -Catalog (Join-Path $Root 'rules/catalog.json') -Cache $folder -Parser (Join-Path $Root 'lib/ForumParser.cs') -ImportFile $input -TopicID '8036'
if([IO.File]::ReadAllText((Join-Path $folder '8036.txt')) -cne $before){throw 'Ошибка запроса повредила кэш'}
'OK: сообщения, примечания, ссылки, пагинация, отказ защиты и сохранение кэша'

$mirror='<section id="rule-test"><h3>Положение об игровом имуществе:</h3><h4>2.7</h4><p>Игровой активностью не считается:</p><ul><li><b>Оплата налогов</b></li><li><p>Оплата заказов</p></li><li>АФК</li></ul><p>Длинный текст для проверки достаточной длины сохранённой копии правил и сохранения структуры списка.</p></section>'
$parsed=[ForumParser]::ParseMirror($mirror)
foreach($required in @('## Положение об игровом имуществе:','- Оплата налогов','- Оплата заказов','- АФК')) {if(!$parsed.Contains($required)){throw ('Потеряна структура: '+$required)}}
'OK: маркеры списков, вложенные абзацы и явные заголовки'

if($parsed.Contains('## 2.7')){throw 'Номер пункта ошибочно превращён в заголовок'}
