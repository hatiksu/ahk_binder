#Requires AutoHotkey v2.0
#SingleInstance Off
if A_Args.Length != 1
    ExitApp
parent := Integer(A_Args[1])
startedTick := A_TickCount
g := Gui('-Caption +Border +AlwaysOnTop +ToolWindow', 'Установка Binder by Hatiksu')
g.BackColor := '141E2D'
g.SetFont('s16 w600 cEDF3FC', 'Segoe UI')
g.AddPicture('Background141E2D x10 y10 w64 h64', A_ScriptDir '\Binder.ico')
g.AddText('x80 y24 w368 h38', 'Обновляю Binder by Hatiksu')
g.SetFont('s11 w400')
g.AddText('x24 y80 w424 h42', 'Устанавливаю файлы и сохраняю настройки')
bar := g.AddProgress('x24 y142 w424 h5 +0x8 c397DD1 Background2D405B')
SendMessage 0x40A, 1, 25, bar
g.Show('NoActivate w472 h174')
SetTimer Watch, 100
Watch() {
    global parent, startedTick
    if !ProcessExist(parent) || A_TickCount - startedTick > 120000
        ExitApp
}
