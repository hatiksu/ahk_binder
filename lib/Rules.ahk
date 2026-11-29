class Rules {
    __New(app) {
        this.app := app
        this.catalog := []
        for line in StrSplit(FileRead(Resources.Get('rules\catalog.tsv'), 'UTF-8'), '`n', '`r') {
            parts := StrSplit(line, '`t')
            if parts.Length = 4
                this.catalog.Push({id: parts[1], short: parts[2], title: parts[3], url: parts[4], text: ''})
        }
        this.cache := app.rootDir '\rules'
        DirCreate this.cache
        this.busy := false
        this.selected := 1
        this.filter := 0
        this.pollCallback := this.Poll.Bind(this)
        this.queryCallback := this.Search.Bind(this)
        this.syncCallback := this.Sync.Bind(this)
        this.Load()
        OnExit(this.Shutdown.Bind(this))
    }
    Build() {
        app := this.app, page := 'Правила'
        app.pages[page] := []
        app.Card(page, 272, 102, 884, 611)
        this.query := app.RoundedInput(page, 298, 122, 480, 38, '')
        SendMessage 0x1501, 1, StrPtr('Поиск по всем правилам, номеру пункта или слову'), this.query
        this.query.OnEvent('Change', (*) => SetTimer(this.queryCallback, -180))
        this.section := app.Button(page, 794, 122, 328, 'Все разделы ⌄', this.ChooseSection.Bind(this))
        this.results := app.Add(page, 'ListView', 'x298 y180 w256 h412 -Multi', ['Раздел', 'Совпадение'])
        app.Columns(this.results, [86, 154])
        this.results.OnEvent('ItemSelect', this.Select.Bind(this))
        this.heading := app.Label(page, 578, 180, 544, '', 11, , 600, 42)
        this.body := Theme.Add(app.window, 'Edit', 'x578 y232 w544 h360 Multi ReadOnly VScroll Background252527 cEEEEF2 -E0x200')
        app.pages[page].Push(this.body)
        app.Button(page, 298, 610, 200, 'Обновить правила', this.Sync.Bind(this))
        app.Button(page, 514, 610, 200, 'Открыть источник', this.OpenSource.Bind(this))
        app.Button(page, 730, 610, 200, 'Импорт HTML', this.Import.Bind(this))
        this.status := app.Label(page, 298, 666, 824, '', 9, 'A9A9B3', , 34)
        this.Search()
    }
    Start(*) {
        SetTimer this.syncCallback, 900000
        this.Sync()
    }
    Open(*) {
        this.app.ShowPage('Правила')
    }
    Load() {
        for topic in this.catalog {
            path := this.cache '\' topic.id '.txt'
            topic.text := FileExist(path) ? FileRead(path, 'UTF-8') : ''
        }
    }
    static Matches(text, query) {
        for term in StrSplit(Trim(query), ' ')
            if term != '' && !InStr(text, term)
                return false
        return true
    }
    Search(*) {
        this.results.Delete()
        this.rows := []
        query := Trim(this.query.Value)
        for index, topic in this.catalog {
            if this.filter && index != this.filter
                continue
            if query = '' {
                this.rows.Push({index: index, position: 0})
                this.results.Add('', topic.short, topic.text = '' ? 'Не загружено' : topic.title)
                continue
            }
            offset := 1
            for block in StrSplit(StrReplace(topic.text, '`r'), '`n`n') {
                if block != '' && Rules.Matches(topic.title ' ' topic.short ' ' block, query) {
                    this.rows.Push({index: index, position: offset - 1})
                    this.results.Add('', topic.short, StrReplace(SubStr(block, 1, 180), '`n', ' '))
                }
                offset += StrLen(block) + 2
            }
        }
        this.app.Columns(this.results, [86, 154])
        if this.rows.Length
            this.results.Modify(1, 'Select Focus')
        else {
            this.heading.Text := 'Совпадений нет'
            this.body.Value := ''
        }
        if !this.busy {
            loaded := 0
            for topic in this.catalog
                loaded += topic.text != ''
            this.status.Text := 'Загружено разделов: ' loaded ' из ' this.catalog.Length '. Найдено: ' this.rows.Length '.'
        }
    }
    Select(control, row, selected) {
        if !selected || row < 1 || row > this.rows.Length
            return
        entry := this.rows[row]
        this.selected := entry.index
        topic := this.catalog[this.selected]
        this.heading.Text := topic.title
        this.body.Value := topic.text = '' ? 'Текст ещё не загружен. Проверь соединение с форумом или импортируй сохранённую HTML-страницу.' : StrReplace(topic.text, '`n', '`r`n')
        if entry.position {
            prefix := SubStr(topic.text, 1, entry.position)
            position := entry.position + StrLen(prefix) - StrLen(StrReplace(prefix, '`n'))
            SendMessage 0xB1, position, position, this.body
            SendMessage 0xB7, 0, 0, this.body
        }
    }
    ChooseSection(*) {
        names := ['Все разделы']
        for topic in this.catalog
            names.Push(topic.short)
        selected := DarkDialog.Choice('Раздел правил', names, this.filter ? this.catalog[this.filter].short : names[1])
        if selected = ''
            return
        this.filter := 0
        for index, topic in this.catalog
            if topic.short = selected
                this.filter := index
        this.section.Text := selected ' ⌄'
        this.Search()
    }
    OpenSource(*) {
        Run this.catalog[this.selected].url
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
            this.Load()
            this.Search()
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
