class Rules {
    __New(app) {
        this.app := app
        this.catalog := []
        for line in StrSplit(FileRead(Resources.Get('rules\catalog.tsv'), 'UTF-8'), '`n', '`r') {
            parts := StrSplit(line, '`t')
            if parts.Length >= 4
                this.catalog.Push({id: parts[1], short: parts[2], title: parts[3], url: parts[4], mirror: parts.Length >= 5 ? parts[5] : '', edition: parts.Length >= 6 ? parts[6] : '', text: ''})
        }
        this.cache := app.rootDir '\rules'
        DirCreate this.cache
        this.busy := false
        this.selected := 1
        this.pollCallback := this.Poll.Bind(this)
        this.queryCallback := this.SearchWhenActive.Bind(this)
        this.syncCallback := this.Sync.Bind(this)
        this.Load()
        OnExit(this.Shutdown.Bind(this))
    }
    Build() {
        app := this.app, page := 'Правила'
        app.pages[page] := []
        app.Card(page, 272, 102, 884, 611)
        this.query := app.RoundedInput(page, 298, 122, 680, 40, '')
        app.Button(page, 994, 122, 128, 'Очистить', this.ClearQuery.Bind(this), false, 40)
        SendMessage 0x1501, 1, StrPtr('Поиск по тексту или номеру: 5.10 ОПП'), this.query
        this.query.OnEvent('Change', (*) => SetTimer(this.queryCallback, -180))
        this.panel := RulesPanel(this, app.window, 'x298 y178 w824 h420')
        app.pages[page].Push(this.panel.host)
        app.Button(page, 298, 610, 200, 'Обновить правила', this.Sync.Bind(this))
        this.sourceButton := app.Button(page, 514, 610, 200, 'Открыть источник', this.OpenSource.Bind(this))
        this.status := app.Label(page, 298, 666, 824, '', 9, 'A9A9B3', , 34)
        this.Search()
    }
    ClearQuery(*) {
        this.query.Value := ''
        this.query.Focus()
        this.Search()
    }
    Start(*) {
        SetTimer this.syncCallback, 900000
        this.Sync()
    }
    SearchWhenActive(*) {
        if DllCall('GetForegroundWindow', 'ptr') = this.app.window.Hwnd
            this.Search()
    }
    Open(*) {
        this.Search()
        this.app.ShowPage('Правила')
    }
    Load() {
        for topic in this.catalog {
            path := this.cache '\' topic.id '.txt'
            bundled := Resources.Get('rules\' topic.id '.txt')
            topic.text := StrReplace(FileExist(path) ? FileRead(path, 'UTF-8') : FileExist(bundled) ? FileRead(bundled, 'UTF-8') : '', '`r')
        }
    }
    static Matches(text, query) {
        query := StrReplace(StrLower(query), 'ё', 'е')
        text := StrReplace(StrLower(text), 'ё', 'е')
        for term in StrSplit(Trim(query), ' ') {
            if term = ''
                continue
            if RegExMatch(term, '^\d+[.,]\d+(?:\.\d+)*$') {
                term := StrReplace(term, ',', '.')
                pattern := '(?<![\d.])' StrReplace(term, '.', '\.') '(?![\d.])'
                if !RegExMatch(text, pattern)
                    return false
            } else if !InStr(text, term)
                return false
        }
        return true
    }
    static Blocks(text) {
        result := [], position := 1, previous := 1, pointID := 'Введение'
        while RegExMatch(text, 'm)^(\d+(?:\.\d+)+)(?=[.)]?(?:[ \t]|$))', &match, position) {
            if match.Pos > previous
                result.Push({text: SubStr(text, previous, match.Pos - previous), position: previous - 1, number: pointID})
            previous := match.Pos, position := match.Pos + match.Len, pointID := match[1]
        }
        if previous <= StrLen(text)
            result.Push({text: SubStr(text, previous), position: previous - 1, number: pointID})
        return result
    }
    Search(*) {
        this.rows := []
        query := Trim(RegExReplace(this.query.Value, '\s+', ' '))
        numbered := RegExMatch(query, '(?<![\d.])(\d+[.,]\d+(?:\.\d+)*)(?![\d.])', &numberMatch) ? StrReplace(numberMatch[1], ',', '.') : ''
        pending := []
        for index, topic in this.catalog {
            if query = '' || Rules.Matches(topic.title ' ' topic.short, query) {
                this.rows.Push({index: index, position: 0})
                continue
            }
            for block in Rules.Blocks(StrReplace(topic.text, '`r')) {
                if Rules.Matches(topic.title ' ' topic.short ' ' block.text, query) {
                    entry := {index: index, position: block.position, number: block.number, text: block.text}
                    if numbered != '' && block.number != numbered
                        pending.Push(entry)
                    else
                        this.AddResult(entry)
                }
            }
        }
        for entry in pending
            this.AddResult(entry)
        this.currentRow := 1
        if query = ''
            for index, entry in this.rows
                if entry.index = this.selected
                    this.currentRow := index
        this.Read()
        if !this.busy {
            loaded := 0
            for topic in this.catalog
                loaded += topic.text != ''
            this.status.Text := 'Загружено разделов: ' loaded ' из ' this.catalog.Length '. Найдено: ' this.rows.Length '.'
        }
    }
    AddResult(entry) {
        this.rows.Push(entry)

    }
    Key(key, hwnd) {
        if key = 27 && hwnd = this.query.Hwnd {
            this.query.Value := ''
            this.Search()
            return true
        }
        if key = 70 && GetKeyState('Ctrl', 'P') {
            this.query.Focus()
            return true
        }
        if key = 13 && hwnd = this.query.Hwnd {
            this.panel.host.Focus()
            return true
        }
        return false
    }
    Read(*) {
        this.sourceButton.Enabled := this.rows.Length > 0
        if this.rows.Length && this.currentRow <= this.rows.Length
            this.selected := this.rows[this.currentRow].index
        this.panel.Render()
    }
    OpenSource(*) {
        Run this.catalog[this.selected].url
    }
    OpenMirror(*) {
        Run this.catalog[this.selected].mirror != '' ? this.catalog[this.selected].mirror : 'https://majestic.wiki/catalog/rules'
    }
    Import(*) {
        if this.busy
            return
        path := FileSelect('3', , 'Импорт страницы: ' this.catalog[this.selected].title, 'HTML (*.html; *.htm)')
        if path != ''
            this.Sync(path)
    }
    Sync(importPath := '', *) {
        if this.busy
            return
        if Type(importPath) != 'String'
            importPath := ''
        try {
            this.busy := true
            progress := this.cache '\progress.ini'
            if FileExist(progress)
                FileDelete progress
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' Resources.Get('lib\RulesWorker.ps1') '" -Catalog "' Resources.Get('rules\catalog.json') '" -Cache "' this.cache '" -Parser "' Resources.Get('lib\ForumParser.cs') '"'
            if importPath != ''
                command .= ' -ImportFile "' importPath '" -TopicID ' this.catalog[this.selected].id
            Run command, , 'Hide', &pid
            this.pid := pid
            this.handle := DllCall('OpenProcess', 'uint', 0x100001, 'int', false, 'uint', pid, 'ptr')
            this.status.Text := 'Проверяю правила...'
            SetTimer this.pollCallback, 500
        } catch as err {
            this.busy := false
            this.status.Text := 'Не удалось проверить правила: ' err.Message
        }
    }
    Poll() {
        path := this.cache '\progress.ini'
        if !FileExist(path) {
            if !ProcessExist(this.pid) {
                this.Shutdown()
                this.status.Text := 'Синхронизация завершилась с ошибкой. Сохранённые правила доступны.'
            }
            return
        }
        loaded := IniRead(path, 'State', 'Loaded', '0')
        errors := IniRead(path, 'State', 'Errors', '0')
        this.status.Text := 'Проверено: ' loaded '. Ошибок загрузки: ' errors '.'
        if IniRead(path, 'State', 'Done', '0') = '1' {
            this.Shutdown()
            if IniRead(path, 'State', 'Updated', '0') != '0' {
                this.Load()
                if DllCall('GetForegroundWindow', 'ptr') = this.app.window.Hwnd && this.app.currentPage = 'Правила'
                    this.Search()
            }
            this.status.Text := 'Обновлено разделов: ' IniRead(path, 'State', 'Updated', '0') '. Ошибок загрузки: ' errors '. Проверка каждые 15 минут.'
        }
    }
    Shutdown(*) {
        SetTimer this.pollCallback, 0
        if this.HasOwnProp('handle') && this.handle {
            if DllCall('WaitForSingleObject', 'ptr', this.handle, 'uint', 0, 'uint') = 0x102
                DllCall('TerminateProcess', 'ptr', this.handle, 'uint', 0)
            DllCall('CloseHandle', 'ptr', this.handle)
            this.handle := 0
        }
        this.busy := false
    }
}
