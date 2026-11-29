class Updater {
    __New(app) {
        this.app := app
        this.busy := false
        this.tag := ''
        this.automatic := false
        this.timer := this.Poll.Bind(this)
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
        app.Label(page, 298, 184, 360, 'Установлена версия ' app.version, 12, , 600)
        this.latest := app.Label(page, 714, 184, 408, 'Новая версия: не проверено', 12, 'B49FFF', 600)
        this.notes := Theme.Add(app.window, 'Edit', 'x298 y232 w824 h310 Multi ReadOnly VScroll Background252527 cEEEEF2 -E0x200')
        Theme.Dark(this.notes)
        app.pages[page].Push(this.notes)
        this.checkButton := app.Button(page, 298, 566, 240, 'Проверить обновления', this.Check.Bind(this))
        this.downloadButton := app.Button(page, 554, 566, 260, 'Установить обновление', this.Download.Bind(this), true)
        this.downloadButton.Enabled := false
        app.Button(page, 830, 566, 292, 'Открыть GitHub Releases', (*) => Run('https://github.com/hatiksu/ahk_binder/releases'))
        this.status := app.Label(page, 298, 631, 824, '', 10, 'B8B8C0', , 58)
    }
    Startup(*) {
        marker := this.app.rootDir '\update-result.txt'
        if FileExist(marker) {
            message := FileRead(marker, 'UTF-8')
            FileDelete marker
            this.status.Text := message
            if InStr(message, 'Не удалось')
                return
        }
        if !DirExist(Resources.AppDir '\.git') && !FileExist(Resources.AppDir '\.git')
            this.Check(true)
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
        this.tag := ''
        this.downloadButton.Enabled := false
        this.status.Text := 'Проверяю обновления...'
        this.Work('Check')
    }
    Download(*) {
        if this.busy || this.tag = ''
            return
        this.destination := this.folder (Resources.standalone ? '\package.ahk' : '\package.zip')
        this.status.Text := 'Скачиваю обновление...'
        this.Work('Download')
    }
    Work(mode) {
        this.busy := true
        this.checkButton.Enabled := false
        this.downloadButton.Enabled := false
        try {
            if mode = 'Check'
                this.folder := A_Temp '\Binder-update-' DllCall('GetCurrentProcessId', 'uint') '-' A_TickCount
            DirCreate this.folder
            if FileExist(this.folder '\state.ini')
                FileDelete this.folder '\state.ini'
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' Resources.Get('lib\UpdateWorker.ps1') '" -Mode ' mode ' -Folder "' this.folder '" -Package ' (Resources.standalone ? 'Single' : 'Zip')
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
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' helper '" -Folder "' this.folder '" -Root "' Resources.AppDir '" -Tag ' this.tag ' -Ahk "' A_AhkPath '" -ScriptPath "' A_ScriptFullPath '" -Package ' (Resources.standalone ? 'Single' : 'Zip') ' -ParentPID ' DllCall('GetCurrentProcessId', 'uint')
            Run command, , 'Hide'
            ExitApp
        } catch as err
            this.Finish('Не удалось установить обновление: ' err.Message)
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
                this.latest.Text := 'Последняя версия: ' SubStr(tag, 2)
                this.notes.Value := FileRead(this.folder '\notes.txt', 'UTF-8')
                comparison := Updater.Compare(SubStr(tag, 2), this.app.version)
                this.tag := comparison > 0 ? tag : ''
                this.Finish(comparison > 0 ? 'Доступно обновление.' : comparison = 0 ? 'Установлена последняя версия.' : 'Установленная версия новее опубликованной.')
                if comparison > 0 && this.automatic
                    this.Download()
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
