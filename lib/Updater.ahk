class Updater {
    __New(app) {
        this.app := app
        this.busy := false
        this.tag := ''
        this.automatic := false
        this.timer := this.Poll.Bind(this)
        this.periodic := this.Check.Bind(this, false)
        this.notified := ''
        this.autoEnabled := IniRead(app.appIni, 'Updates', 'Automatic', '1') = '1'
        this.isRollback := false
    }
    static Compare(left, right) {
        if !RegExMatch(left, '^\d+\.\d+\.\d+$') || !RegExMatch(right, '^\d+\.\d+\.\d+$')
            throw ValueError('Некорректный номер версии')
        a := StrSplit(left, '.'), b := StrSplit(right, '.')
        loop 3 {
            if Integer(a[A_Index]) != Integer(b[A_Index])
                return Integer(a[A_Index]) > Integer(b[A_Index]) ? 1 : -1
        }
        return 0
    }
    Build() {
        app := this.app, page := 'Обновления'
        app.pages[page] := []
        app.Card(page, 272, 102, 884, 611)
        app.Button(page, 298, 124, 180, '← На главную', (*) => app.ShowPage('Основное'))
        this.autoButton := app.Button(page, 494, 124, 290, 'Автообновление: ' (this.autoEnabled ? 'вкл.' : 'выкл.'), this.ToggleAutomatic.Bind(this))
        app.Button(page, 800, 124, 322, 'Предыдущая версия', this.Rollback.Bind(this))
        app.Card(page, 298, 180, 394, 94, '19191B')
        app.Card(page, 714, 180, 408, 94, '19191B')
        app.Label(page, 318, 193, 354, 'Установленная версия', 9, 'A9A9B3')
        app.Label(page, 318, 222, 354, app.version, 21, , 700, 34)
        app.Label(page, 734, 193, 368, 'Последняя версия', 9, 'A9A9B3')
        this.latest := app.Label(page, 734, 222, 368, '-', 21, 'B49FFF', 700, 34)
        app.Card(page, 298, 292, 824, 250, '19191B')
        this.notes := ReleaseNotes(app.window, 'x310 y302 w800 h230')
        app.pages[page].Push(this.notes.host)
        this.checkButton := app.Button(page, 298, 566, 240, 'Проверить обновления', this.Check.Bind(this))
        this.downloadButton := app.Button(page, 554, 566, 260, 'Установить обновление', this.Download.Bind(this), true)
        this.downloadButton.Enabled := false
        app.Button(page, 830, 566, 292, 'Открыть GitHub Releases', (*) => Run('https://github.com/hatiksu/ahk_binder/releases'))
        this.status := app.Label(page, 298, 631, 824, '', 10, 'B8B8C0', , 58)
    }
    Startup(*) {
        SetTimer this.periodic, 300000
        marker := this.app.rootDir '\update-result.txt'
        if FileExist(marker) {
            message := FileRead(marker, 'UTF-8')
            FileDelete marker
            this.status.Text := message
            if !InStr(message, 'Не удалось')
                this.Completed()
            return
        }
        if !DirExist(Resources.AppDir '\.git') && !FileExist(Resources.AppDir '\.git')
            this.Check(this.autoEnabled)
    }
    Open(*) {
        this.app.ShowPage('Обновления')
        if !this.busy
            this.Check()
    }
    Check(automatic := false, *) {
        if this.busy
            return
        this.automatic := automatic = true
        this.isRollback := false
        this.tag := ''
        this.downloadButton.Enabled := false
        this.status.Text := 'Проверяю обновления...'
        this.Work('Check')
    }
    Download(*) {
        if this.busy || this.tag = ''
            return
        this.destination := this.folder '\package.ahk'
        this.status.Text := 'Скачиваю обновление...'
        if !this.HasOwnProp('progressScreen')
            this.progressScreen := StartupScreen('Загружаю обновление', 'После установки биндер перезапустится')
        this.Work('Download')
    }
    Work(mode) {
        this.mode := mode
        this.busy := true
        this.checkButton.Enabled := false
        this.downloadButton.Enabled := false
        try {
            if mode = 'Check'
                this.folder := A_Temp '\Binder-update-' DllCall('GetCurrentProcessId', 'uint') '-' A_TickCount
            DirCreate this.folder
            if FileExist(this.folder '\state.ini')
                FileDelete this.folder '\state.ini'
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' Resources.Get('lib\UpdateWorker.ps1') '" -Mode ' mode ' -Folder "' this.folder '" -Package ' 'Single'
            if mode = 'Download'
                command .= ' -Tag ' this.tag ' -Destination "' this.destination '"'
            Run command, , 'Hide', &pid
            this.pid := pid
            this.started := A_TickCount
            SetTimer this.timer, 200
        } catch as err
            this.Finish('Не удалось запустить обновление: ' err.Message)
    }
    Finish(message) {
        SetTimer this.timer, 0
        this.busy := false
        this.checkButton.Enabled := true
        this.downloadButton.Enabled := this.tag != ''
        this.status.Text := message
        if this.HasOwnProp('progressScreen') {
            this.progressScreen.Close()
            this.DeleteProp('progressScreen')
        }
    }
    Install() {
        if DirExist(Resources.AppDir '\.git') || FileExist(Resources.AppDir '\.git') {
            this.Finish('Автоустановка отключена в рабочем репозитории. Архив: ' this.destination)
            return
        }
        try {
            if this.app.mass.running || this.app.clicker.running || this.app.entry.running {
                this.Finish('Заверши кликер и отправку команд, затем нажми «Установить обновление».')
                return
            }
            this.app.PersistPreferences()
            helper := this.folder '\InstallUpdate.ps1'
            FileCopy Resources.Get('lib\InstallUpdate.ps1'), helper, true
            FileCopy Resources.Get('assets\Binder.png'), this.folder '\Binder.png', true
            FileCopy Resources.Get('lib\UpdateScreen.ahk'), this.folder '\UpdateScreen.ahk', true
            IniWrite this.app.version, this.app.appIni, 'Updates', 'PreviousVersion'
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' helper '" -Folder "' this.folder '" -Root "' Resources.AppDir '" -Tag ' this.tag ' -Ahk "' A_AhkPath '" -ScriptPath "' A_ScriptFullPath '" -Package Single -ParentPID ' DllCall('GetCurrentProcessId', 'uint')
            if this.isRollback
                command .= ' -Rollback'
            Run command, , 'Hide'
            WinWait 'Установка Binder by Hatiksu', , 3
            ExitApp
        } catch as err
            this.Finish('Не удалось установить обновление: ' err.Message)
    }
    ToggleAutomatic(*) {
        this.autoEnabled := !this.autoEnabled
        if !this.autoEnabled
            this.automatic := false
        IniWrite this.autoEnabled ? 1 : 0, this.app.appIni, 'Updates', 'Automatic'
        this.autoButton.Text := 'Автообновление: ' (this.autoEnabled ? 'вкл.' : 'выкл.')
    }
    Rollback(*) {
        if this.busy
            return
        choices := []
        for entry in this.app.history
            if Updater.Compare(entry.version, this.app.version) < 0 && Updater.Compare(entry.version, '0.13.0') >= 0
                choices.Push(entry.version)
        selected := DarkDialog.Choice('Версия для установки', choices)
        if selected = ''
            return
        this.tag := 'v' selected
        this.folder := A_Temp '\Binder-rollback-' A_TickCount
        DirCreate this.folder
        this.isRollback := true
        this.autoEnabled := false
        IniWrite 0, this.app.appIni, 'Updates', 'Automatic'
        this.autoButton.Text := 'Автообновление: выкл.'
        this.Download()
    }
    Completed(*) {
        g := DarkDialog.Window('Обновлено до ' this.app.version, 700)
        viewer := ReleaseNotes(g, 'x24 y78 w652 h280')
        path := this.app.rootDir '\update-notes.txt'
        viewer.Value := FileExist(path) ? FileRead(path, 'UTF-8') : this.app.history[1].lines.Length ? this.app.Join(this.app.history[1].lines) : 'Обновление установлено.'
        this.completedNotes := viewer
        Theme.Button(g, 'x24 y382 w220 h40', 'Продолжить', '765DFF').OnEvent('Click', (*) => g.Destroy())
        g.Show((A_Args.Length && A_Args[1] = '--check' ? 'Hide ' : '') 'w700 h446')
    }
    Notify() {
        if this.tag = '' || this.notified = this.tag
            return
        this.CloseNotice()
        this.notified := this.tag
        g := Gui('+AlwaysOnTop -Caption +ToolWindow +Border', 'Обновление Binder by Hatiksu')
        this.banner := g
        Theme.Window(g)
        Theme.Font(g, 's18 w700')
        Theme.Add(g, 'Text', 'x24 y22 w512 h34 BackgroundTrans', 'Новая версия готова')
        Theme.Font(g, 's10 w400')
        Theme.Add(g, 'Text', 'x24 y66 w512 h28 BackgroundTrans', 'Можно обновить сейчас или продолжить работу.')
        Theme.Panel(g, 'x24 y108 w244 h82', '222224')
        Theme.Panel(g, 'x284 y108 w252 h82', '222224')
        Theme.Add(g, 'Text', 'x40 y120 w212 h20 BackgroundTrans', 'Сейчас установлена')
        Theme.Add(g, 'Text', 'x300 y120 w220 h20 BackgroundTrans', 'Доступна')
        Theme.Font(g, 's20 w700')
        Theme.Add(g, 'Text', 'x40 y146 w212 h34 BackgroundTrans', this.app.version)
        Theme.Add(g, 'Text', 'x300 y146 w220 h34 BackgroundTrans cB49FFF', SubStr(this.tag, 2))
        this.noticeNotes := ReleaseNotes(g, 'x24 y208 w512 h160')
        this.noticeNotes.Value := this.notes.Value
        this.noticeUpdate := Theme.Button(g, 'x24 y392 w244 h40', 'Обновить', '765DFF')
        this.noticeUpdate.OnEvent('Click', this.AcceptNotice.Bind(this, this.tag))
        Theme.Button(g, 'x284 y392 w252 h40', 'Позже').OnEvent('Click', this.CloseNotice.Bind(this))
        Theme.Restack()
        g.OnEvent('Close', this.CloseNotice.Bind(this))
        g.OnEvent('Escape', this.CloseNotice.Bind(this))
        this.noticeFrame := AppViewport(g, 560, 456)
        this.noticeFrame.Show(0, true)
        if !(A_Args.Length && A_Args[1] = '--check')
            g.Show('NoActivate')
    }
    CloseNotice(*) {
        if this.HasOwnProp('banner') {
            this.noticeFrame.Dispose()
            this.banner.Destroy()
            this.DeleteProp('banner')
        }
    }
    AcceptNotice(tag, *) {
        this.CloseNotice()
        if this.busy {
            this.wantTag := tag
            return
        }
        if this.tag != tag {
            this.Open()
            return
        }
        this.Download()
    }
    Poll() {
        statePath := this.folder '\state.ini'
        if !FileExist(statePath) {
            if A_TickCount - this.started > 240000 || !ProcessExist(this.pid)
                this.Finish('Не удалось завершить запрос. Проверь интернет и попробуй снова.')
            return
        }
        result := IniRead(statePath, 'State', 'Result', '')
        if result = ''
            return
        try {
            if result = 'ready' {
                tag := IniRead(statePath, 'State', 'Tag')
                if !RegExMatch(tag, '^v\d+\.\d+\.\d+$')
                    throw ValueError('Некорректная версия в ответе GitHub')
                this.latest.Text := SubStr(tag, 2)
                this.notes.Value := FileRead(this.folder '\notes.txt', 'UTF-8')
                comparison := Updater.Compare(SubStr(tag, 2), this.app.version)
                this.tag := comparison > 0 ? tag : ''
                this.Finish(comparison > 0 ? 'Доступно обновление.' : comparison = 0 ? 'Установлена последняя версия.' : 'Установленная версия новее опубликованной.')
                if comparison > 0 {
                    if this.automatic || (this.HasOwnProp('wantTag') && this.wantTag = this.tag) {
                        this.wantTag := ''
                        this.Download()
                    }
                    else
                        this.Notify()
                }
            } else if result = 'downloaded' {
                this.Finish('Файл проверен. Устанавливаю обновление...')
                this.Install()
            }
            else
                this.Finish('Не удалось получить обновление. ' IniRead(statePath, 'State', 'Message', 'Попробуй позже.'))
        } catch as err
            this.Finish('Не удалось прочитать ответ GitHub: ' err.Message)
    }
}
