class EntryCommands {
    static commands := ['/hidecheatinfo', '/showcheats', '/dl', '/esp', '/templeader', '/chide', '/zzdebug', '/objdl', '/netstat', '/gm']
    static simpleCommands := ['/hidecheatinfo', '/showcheats', '/dl', '/chide', '/zzdebug', '/objdl', '/netstat', '/gm']
    __New(app) {
        this.app := app
        this.selected := Map()
        for command in EntryCommands.commands
            this.selected[command] := IniRead(app.ini, 'EntryCommands', SubStr(command, 2), command = '/hidecheatinfo' || command = '/esp' || command = '/chide' ? '1' : '0') = '1'
        this.trigger := IniRead(app.ini, 'EntryCommands', 'Trigger', '.вход')
        this.key := IniRead(app.ini, 'EntryCommands', 'Key', '')
        this.extraPath := app.dir '\entry-extra.txt'
        this.extra := FileExist(this.extraPath) ? FileRead(this.extraPath, 'UTF-8') : ''
        this.running := false
        this.registeredTrigger := '', this.registeredKey := ''
    }
    Build() {
        app := this.app, page := 'Команды при входе'
        app.pages[page] := []
        app.Card(page, 272, 102, 884, 611)
        app.Button(page, 298, 122, 150, '← На главную', (*) => app.ShowPage('Основное'))
        app.Button(page, 894, 122, 228, 'Свои команды', this.EditExtra.Bind(this))
        app.Label(page, 298, 178, 810, 'Отметь команды для запуска одним биндом', 14, , 700)
        this.buttons := Map()
        for index, command in EntryCommands.simpleCommands {
            x := 298 + Mod(index - 1, 3) * 280
            y := 221 + ((index - 1) // 3) * 48
            this.buttons[command] := app.Button(page, x, y, 264, command, this.Toggle.Bind(this, command), false, 38)
        }
        app.Label(page, 298, 383, 240, 'Тип /esp', 10, 'B8B8C0')
        this.espButtons := Map()
        loop 4 {
            n := A_Index - 1
            this.espButtons[n] := app.Button(page, 298 + n * 66, 411, 60, n = 0 ? 'Выкл.' : n, this.ChooseESP.Bind(this, n), false, 38)
        }
        app.Label(page, 578, 383, 500, 'Фракция для /templeader', 10, 'B8B8C0')
        this.faction := app.Button(page, 578, 411, 544, '', this.ChooseFaction.Bind(this), false, 38)
        app.Label(page, 298, 480, 320, 'Триггер в открытом чате', 10, 'B8B8C0')
        this.triggerField := app.RoundedInput(page, 298, 510, 300, 40, this.trigger)
        app.Label(page, 638, 480, 450, 'Сочетание клавиш (необязательно)', 10, 'B8B8C0')
        this.keyField := KeyPicker(app.window, 'x638 y510 w484 h40', this.key)
        app.pages[page].Push(this.keyField.control)
        app.Button(page, 298, 578, 220, 'Сохранить бинд', this.Save.Bind(this), true)
        this.status := app.Label(page, 538, 586, 590, '', 9, 'B8B8C0')
        this.Refresh()
    }
    static ExtraQueue(text) {
        commands := []
        for line in StrSplit(text, '`n', '`r') {
            line := Trim(line)
            if line = ''
                continue
            if !RegExMatch(line, '^/[A-Za-z][A-Za-z0-9_]*(?: +[^{}\x00-\x1F]+)?$') || StrLen(line) > 500
                throw ValueError('Некорректная команда: ' SubStr(line, 1, 60))
            commands.Push(line)
            if commands.Length > 50
                throw ValueError('Можно добавить до 50 своих команд.')
        }
        return commands
    }
    EditExtra(*) {
        g := DarkDialog.Window('Свои команды при входе', 760)
        Theme.Add(g, 'Text', 'x24 y80 w712 h28', 'Команды выполняются после выбранных на главной странице.')
        buttons := [['Ясная погода', '/setweatherlocal extrasunny'], ['Убрать снег', '/togglesnow 0'], ['Скрыть объявления', '/advtoggle 0']]
        for index, item in buttons
            Theme.Button(g, 'x' (24 + (index - 1) * 240) ' y124 w232 h38', item[1]).OnEvent('Click', Append.Bind(item[2]))
        field := Theme.Add(g, 'Edit', 'x24 y182 w712 h260 Multi WantReturn VScroll Background252527 cEEEEF2', this.extra)
        Theme.Dark(field)
        validationStatus := Theme.Add(g, 'Text', 'x24 y458 w712 h42 cB8B8C0', '')
        Theme.Button(g, 'x24 y518 w220 h38', 'Сохранить', '765DFF').OnEvent('Click', Commit)
        this.extraEditor := {gui: g, field: field, save: Commit}
        g.Show(A_Args.Length && A_Args[1] = '--check' ? 'Hide' : 'w760 h580')
        Append(command, *) {
            field.Value := RTrim(field.Value, '`r`n') (Trim(field.Value) = '' ? '' : '`r`n') command
        }
        Commit(*) {
            try {
                commands := EntryCommands.ExtraQueue(field.Value)
                this.extra := this.app.Join(commands)
                this.app.Write(this.extraPath, this.extra)
                g.Destroy()
                this.status.Text := 'Свои команды сохранены: ' commands.Length '.'
            } catch as err
                validationStatus.Text := err.Message
        }
    }
    Refresh() {
        if !this.HasOwnProp('buttons')
            return
        for command, button in this.buttons {
            label := (this.selected[command] ? '● ' : '○ ') command
            if button.Text != label
                button.Text := label
            Theme.Select(button, this.selected[command])
        }
        for n, button in this.espButtons
            Theme.Select(button, this.selected['/esp'] ? n = this.app.esp : n = 0)
        id := this.app.GetFactionID()
        label := !this.selected['/templeader'] ? 'Не использовать ⌄' : (id = '' ? 'Выбрать фракцию ⌄' : this.app.faction ' /templeader ' id ' ⌄')
        if this.faction.Text != label
            this.faction.Text := label
        Theme.Select(this.faction, this.selected['/templeader'])
    }
    Toggle(command, *) {
        this.selected[command] := !this.selected[command]
        IniWrite this.selected[command] ? 1 : 0, this.app.ini, 'EntryCommands', SubStr(command, 2)
        this.Refresh()
    }
    ChooseESP(n, *) {
        this.selected['/esp'] := n != 0
        IniWrite n != 0 ? 1 : 0, this.app.ini, 'EntryCommands', 'esp'
        if n != 0
            this.app.SetESP(n)
        this.Refresh()
    }
    ChooseFaction(*) {
        choices := ['Не использовать']
        for name in BinderFeatures.factionIDs
            choices.Push(name)
        selected := DarkDialog.Choice('Фракция для /templeader', choices, this.selected['/templeader'] ? this.app.faction : 'Не использовать')
        if selected = ''
            return
        this.SelectFaction(selected)
        this.Refresh()
    }
    SelectFaction(name) {
        this.selected['/templeader'] := name != 'Не использовать'
        IniWrite this.selected['/templeader'] ? 1 : 0, this.app.ini, 'EntryCommands', 'templeader'
        if this.selected['/templeader']
            this.app.SetFaction(name)
        this.Refresh()
    }
    Conflict(key, trigger) {
        if key != '' && (UtilityHotkey.Same(key, this.app.mass.key) || UtilityHotkey.Same(key, this.app.clicker.key))
            return 'Эта клавиша занята массовой выдачей или кликером.'
        for item in this.app.binds {
            if key != '' && UtilityHotkey.Same(item.key, key)
                return 'Эта клавиша уже занята другим биндом.'
        }
        for item in this.app.customOverlays {
            if key != '' && UtilityHotkey.Same(item.key, key)
                return 'Эта клавиша уже занята оверлеем.'
        }
        for item in this.app.config.entries {
            if item.key = trigger
                return 'Такой триггер уже есть в конфиге.'
        }
        return ''
    }
    Save(*) {
        trigger := Trim(this.triggerField.Value), key := this.keyField.Value
        if trigger = '' || RegExMatch(trigger, '[\s:]') {
            this.status.Text := 'Триггер должен быть без пробелов и двоеточий.'
            return
        }
        conflict := this.Conflict(key, trigger)
        if conflict != '' {
            this.status.Text := conflict
            return
        }
        oldTrigger := this.trigger, oldKey := this.key
        this.trigger := trigger, this.key := key
        try this.Register()
        catch {
            this.trigger := oldTrigger, this.key := oldKey
            this.Register()
            this.status.Text := 'Не удалось назначить сочетание клавиш.'
            return
        }
        IniWrite this.trigger, this.app.ini, 'EntryCommands', 'Trigger'
        IniWrite this.key, this.app.ini, 'EntryCommands', 'Key'
        this.status.Text := 'Сохранено. Запуск: ' this.trigger ' + пробел'
    }
    Register() {
        HotIf this.app.context
        if this.registeredTrigger != ''
            Hotstring this.registeredTrigger, , 'Off'
        if this.registeredKey != ''
            Hotkey this.registeredKey, 'Off'
        this.registeredTrigger := '', this.registeredKey := ''
        try {
            if this.Conflict(this.key, this.trigger) != ''
                return
            name := ':?XOZK-1:' this.trigger
            Hotstring name, this.Run.Bind(this, true), 'On'
            this.registeredTrigger := name
            if this.key != '' {
                Hotkey this.key, this.Run.Bind(this, false), 'On'
                this.registeredKey := this.key
            }
        } finally
            HotIf
    }
    Queue() {
        commands := []
        for command in EntryCommands.commands {
            if !this.selected[command]
                continue
            if command = '/esp'
                command .= ' ' this.app.esp
            else if command = '/templeader' {
                id := this.app.GetFactionID()
                if id = ''
                    throw ValueError('Выбери фракцию для /templeader.')
                command .= ' ' id
            }
            commands.Push(command)
        }
        used := Map()
        used.CaseSense := false
        for command in commands
            used[command] := true
        for command in EntryCommands.ExtraQueue(this.extra) {
            if !used.Has(command) {
                used[command] := true
                commands.Push(command)
            }
        }
        return commands
    }
    Active(target) {
        return WinExist('A') = target && this.app.context()
    }
    Run(fromChat := false, *) {
        if this.running || this.app.mass.running || this.app.clicker.running || !this.app.context()
            return
        try commands := this.Queue()
        catch as err {
            this.app.Notify(err.Message)
            return
        }
        target := WinExist('A')
        Hotstring 'Reset'
        this.running := true
        try {
            for modifier in ['Ctrl', 'Alt', 'Shift', 'LWin', 'RWin']
                KeyWait modifier
            for index, command in commands {
                if !this.Active(target)
                    return
                if index != 1 || !fromChat {
                    SendEvent '{' this.app.chatKey '}'
                    Sleep this.app.chatDelay
                }
                if !this.Active(target)
                    return
                if !TextInput.Put(command, target)
                    return
                Sleep 40
                if !this.Active(target)
                    return
                SendEvent '{Enter}'
                Sleep 350
            }
        } finally
            this.running := false
    }
}
