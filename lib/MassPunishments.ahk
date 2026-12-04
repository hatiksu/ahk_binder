class MassPunishments {
    __New(app) {
        this.app := app
        this.running := false
        this.sending := false
        this.stopRequested := false
        this.serial := 0
        this.draft := []
        this.completed := 0
        this.key := IniRead(app.ini, 'MassPunishments', 'Key', '')
        this.tickCallback := this.Tick.Bind(this)
        this.path := app.dir '\mass-punishments.txt'
        this.Load()
    }
    Build() {
        app := this.app, page := 'Массовые наказания'
        app.Card(page, 272, 102, 884, 611)
        app.Label(page, 298, 122, 810, 'Добавить команды', 13, , 700)
        app.Label(page, 298, 156, 610, 'Одна готовая команда на строку', 10, 'B8B8C0')
        this.input := Theme.Add(app.window, 'Edit', 'x298 y187 w610 h80 Multi WantReturn VScroll Background252527 cEEEEF2 -E0x200')
        Theme.Dark(this.input)
        app.pages[page].Push(this.input)
        this.addButton := app.Button(page, 926, 187, 196, 'Добавить в список', this.Add.Bind(this))
        app.Label(page, 926, 239, 96, 'Пауза, сек.', 10, 'B8B8C0')
        this.intervalField := app.RoundedInput(page, 1022, 231, 100, 40, IniRead(app.ini, 'MassPunishments', 'IntervalSeconds', '1'), true)
        this.intervalField.OnEvent('LoseFocus', this.SaveInterval.Bind(this))
        this.list := app.Add(page, 'ListView', 'x298 y288 w824 h220 -Multi', ['№', 'Команда', 'Статус'])
        app.Columns(this.list, [50, 630, 120])
        this.removeButton := app.Button(page, 298, 523, 180, 'Удалить строку', this.Remove.Bind(this))
        this.clearButton := app.Button(page, 494, 523, 180, 'Очистить список', this.Clear.Bind(this))
        app.Button(page, 690, 523, 180, 'Остановить', this.Stop.Bind(this))
        this.keyField := KeyPicker(app.window, 'x298 y578 w420 h40', this.key)
        app.pages[page].Push(this.keyField.control)
        app.Button(page, 738, 578, 210, 'Сохранить клавишу', this.SaveKey.Bind(this))
        this.status := app.Label(page, 298, 636, 824, 'В очереди: 0.', 10, 'B8B8C0', , 52)
        this.Render()
        this.Register()
    }
    Load() {
        if !FileExist(this.path)
            return
        try {
            text := FileRead(this.path, 'UTF-8')
            end := InStr(text, '`n')
            if !end || !RegExMatch(Trim(SubStr(text, 1, end), '`r`n`t '), '^\d+$')
                throw ValueError('Неверный формат списка')
            body := SubStr(text, end + 1)
            this.draft := Trim(body) = '' ? [] : MassPunishments.Queue(body)
            this.completed := Min(this.draft.Length, Integer(Trim(SubStr(text, 1, end), '`r`n`t ')))
        } catch as err {
            this.draft := [], this.completed := 0
            this.loadError := 'Не удалось прочитать список команд: ' err.Message
        }
    }
    SaveDraft() {
        this.app.Write(this.path, this.completed '`r`n' this.app.Join(this.draft))
    }
    static Interval(value) {
        value := Trim(value)
        if !RegExMatch(value, '^\d{1,2}(?:[.,]\d{1,2})?$')
            throw ValueError('Укажи паузу от 0,5 до 60 секунд.')
        interval := Round(Number(StrReplace(value, ',', '.')) * 1000)
        if interval < 500 || interval > 60000
            throw ValueError('Укажи паузу от 0,5 до 60 секунд.')
        return interval
    }
    SaveInterval(*) {
        try {
            interval := MassPunishments.Interval(this.intervalField.Value)
            IniWrite interval / 1000, this.app.ini, 'MassPunishments', 'IntervalSeconds'
            return interval
        } catch as err {
            this.status.Text := err.Message
            return 0
        }
    }
    LockControls(locked) {
        for control in [this.input, this.intervalField, this.addButton, this.removeButton, this.clearButton]
            control.Enabled := !locked
    }
    static Queue(text) {
        queue := []
        for line in StrSplit(text, '`n', '`r') {
            line := Trim(line)
            if line = ''
                continue
            if !RegExMatch(line, '^/[A-Za-z][A-Za-z0-9_]*(?: +\S.*)?$') || RegExMatch(line, '[{}\x00-\x1F]') || StrLen(line) > 500
                throw ValueError('Введи готовую команду без маркеров: ' SubStr(line, 1, 60))
            queue.Push(line)
            if queue.Length > 500
                throw ValueError('За один запуск можно добавить до 500 команд.')
        }
        if !queue.Length
            throw ValueError('Введи хотя бы одну команду.')
        return queue
    }
    Add(*) {
        if this.running
            return
        try {
            commands := MassPunishments.Queue(this.input.Value)
            if this.draft.Length + commands.Length > 500
                throw ValueError('В списке может быть до 500 команд.')
            if this.HasOwnProp('loadError')
                this.DeleteProp('loadError')
            this.draft.Push(commands*)
            this.SaveDraft()
            this.input.Value := ''
            this.Render()
        } catch as err
            this.status.Text := err.Message
    }
    Render() {
        this.list.Delete()
        for index, command in this.draft
            this.list.Add('', index, command, index <= this.completed ? 'Отправлена' : 'В очереди')
        this.status.Text := this.HasOwnProp('loadError') ? this.loadError : 'В очереди: ' (this.draft.Length - this.completed) '. Отправлено: ' this.completed '.'
    }
    Remove(*) {
        if this.running
            return
        row := this.list.GetNext()
        if row {
            this.draft.RemoveAt(row)
            if row <= this.completed
                this.completed -= 1
            this.SaveDraft()
            this.Render()
        }
    }
    Clear(*) {
        if this.running
            return
        this.draft := [], this.completed := 0
        if this.HasOwnProp('loadError')
            this.DeleteProp('loadError')
        this.SaveDraft()
        this.Render()
    }
    SaveKey(*) {
        if this.SaveInterval()
            UtilityHotkey.Save(this)
    }
    Register() {
        UtilityHotkey.Register(this)
    }
    Toggle(*) {
        if this.running
            this.Stop()
        else {
            for modifier in ['Ctrl', 'Alt', 'Shift', 'LWin', 'RWin']
                KeyWait modifier
            this.Start()
        }
        if this.key != ''
            KeyWait RegExReplace(this.key, '^[~*$<>^!+#]+')
    }
    Start(*) {
        if this.running
            return
        if !this.draft.Length {
            this.status.Text := 'Добавь команды в список.'
            return
        }
        if this.completed >= this.draft.Length {
            this.status.Text := 'Все команды отправлены. Добавь новые команды.'
            return
        }
        interval := this.SaveInterval()
        if !interval
            return
        if this.app.entry.running || this.app.clicker.running {
            this.status.Text := 'Останови кликер и дождись завершения команд при входе.'
            return
        }
        if !this.app.context() {
            this.status.Text := 'Запуск доступен только в окне игры.'
            return
        }
        this.queue := this.draft.Clone(), this.sent := this.completed
        this.interval := interval
        this.LockControls(true)
        this.target := DllCall('GetForegroundWindow', 'ptr')
        this.serial += 1
        this.running := true
        this.stopRequested := false
        this.status.Text := 'Выдача запущена.'
        SetTimer this.tickCallback, -1
    }
    Stop(*) {
        if this.sending {
            this.stopRequested := true
            this.status.Text := 'Остановка после текущей команды.'
            return
        }
        this.FinishStop()
    }
    FinishStop() {
        this.serial += 1
        SetTimer this.tickCallback, 0
        if this.running
            this.status.Text := 'Остановлено. Отправлено: ' this.sent ' из ' this.queue.Length '.'
        this.running := false
        this.stopRequested := false
        this.LockControls(false)
    }
    Active(serial) {
        return this.running && this.serial = serial && this.app.context() && DllCall('GetForegroundWindow', 'ptr') = this.target
    }
    Cancel(serial) {
        if serial = this.serial
            this.FinishStop()
    }
    SendCommand(command, serial) {
        if !this.Active(serial)
            return false
        SendEvent '{' this.app.chatKey '}'
        Sleep this.app.chatDelay
        if !this.Active(serial)
            return false
        if !TextInput.Put(command, this.target) || !this.Active(serial)
            return false
        SendEvent '{Enter}'
        return true
    }
    Tick() {
        if !this.running
            return
        serial := this.serial
        if !this.target
            this.target := DllCall('GetForegroundWindow', 'ptr')
        try {
            if !this.Active(serial) {
                this.Cancel(serial)
                return
            }
            this.sending := true
            try sent := this.SendCommand(this.queue[this.sent + 1], serial)
            finally this.sending := false
            if !sent {
                this.Cancel(serial)
                return
            }
            this.sent += 1
            this.completed := this.sent
            this.SaveDraft()
            this.list.Modify(this.sent, '', this.sent, this.queue[this.sent], 'Отправлена')
            this.status.Text := 'Отправлено: ' this.sent ' из ' this.queue.Length '.'
            if this.stopRequested {
                this.FinishStop()
                return
            }
            if this.sent = this.queue.Length {
                this.running := false
                this.LockControls(false)
                this.status.Text := 'Отправка завершена. Команд: ' this.sent '.'
            } else
                SetTimer this.tickCallback, -this.interval
        } catch as err {
            this.Cancel(serial)
            this.status.Text := 'Отправка остановлена: ' err.Message
        }
    }
}
