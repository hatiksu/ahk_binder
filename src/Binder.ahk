#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn All, StdOut
OnError(CheckError)
CheckError(err, mode) {
    static showing := false
    if A_Args.Length && A_Args[1] = '--check' {
        FileAppend err.Message ' at ' err.File ':' err.Line '`n' err.Stack '`n', '*'
        ExitApp 1
    }
    if showing
        return false
    try {
        showing := true
        DarkDialog.Message('Не удалось выполнить действие.`n`n' err.Message, 'Ошибка')
    } finally
        showing := false
    return true
}
SetWorkingDir Resources.AppDir
SendMode 'Event'
SetKeyDelay 25, 25

#Include ..\lib\Resources.ahk
#Include ..\lib\Icons.ahk
#Include ..\lib\Theme.ahk
#Include ..\lib\Controls.ahk
#Include ..\lib\Dialogs.ahk
#Include ..\lib\ScrollPage.ahk
#Include ..\lib\AppViewport.ahk
#Include ..\lib\ReportCounter.ahk
#Include ..\lib\ReportDetector.ahk
#Include ..\lib\ReportOverlay.ahk
#Include ..\lib\GameWindow.ahk
#Include ..\lib\EntryCommands.ahk
#Include ..\lib\UtilityHotkey.ahk
#Include ..\lib\MassPunishments.ahk
#Include ..\lib\Clicker.ahk
#Include ..\lib\TextInput.ahk
#Include ..\lib\TriggerIndex.ahk
#Include ..\lib\CommandLayout.ahk
#Include ..\lib\Updater.ahk
#Include ..\lib\ReleaseNotes.ahk
#Include ..\lib\StartupScreen.ahk
#Include ..\lib\Appearance.ahk
#Include ..\lib\Rules.ahk
#Include ..\lib\RulesPanel.ahk
#Include ..\lib\RuleReader.ahk
#Include ..\lib\Features.ahk
#Include ..\lib\View.ahk
Resources.Prepare()

class Binder extends BinderView {
    __New() {
        this.InitProfile()
        Theme.Configure(this.appIni)
        this.version := '0.16.3'
        this.history := ReleaseHistory.Load(Resources.Get('CHANGELOG.md'))
        this.gender := IniRead(this.ini, 'General', 'Gender', 'male')
        if this.gender != 'female'
            this.gender := 'male'
        this.gameWindow := GameWindow(this.ini)
        this.gameWindow.Refresh()
        this.chatKey := IniRead(this.ini, 'Input', 'ChatKey', 't')
        this.chatDelay := Max(50, Min(2000, Integer(IniRead(this.ini, 'Input', 'ChatDelay', '180'))))
        this.ownPID := DllCall('GetCurrentProcessId', 'uint')
        this.registered := []
        this.bound := []
        this.rows := []
        this.binds := []
        this.context := (*) => this.gameWindow.Active()
        this.testChatHwnd := 0
        this.testInputHwnd := 0
        this.triggersEverywhere := IniRead(this.ini, 'Input', 'TriggersEverywhere', '0') = '1'
        this.triggerContext := this.TriggerAllowed.Bind(this)
        this.testKeyHandler := this.TestKeyDown.Bind(this)
        OnMessage(0x100, this.testKeyHandler)
        for gender in ['male', 'female'] {
            if !FileExist(this.dir '\' gender '.txt')
                FileCopy Resources.Get('configs\' gender '.txt'), this.dir '\' gender '.txt'
        }
        this.UpgradeStandard()
        this.Load()
        this.entry := EntryCommands(this)
        this.mass := MassPunishments(this)
        this.clicker := Clicker(this)
        this.updater := Updater(this)
        this.appearance := Appearance(this)
        this.rules := Rules(this)
        if FileExist(Resources.Get('assets\Binder.ico'))
            TraySetIcon Resources.Get('assets\Binder.ico'), 1, true
        this.Build()
        this.Activate()
        if !(A_Args.Length && A_Args[1] = '--check')
            this.commandLayout := CommandLayout(this)
        A_IconTip := 'Binder by Hatiksu'
        A_TrayMenu.Delete()
        A_TrayMenu.Add 'Открыть Binder by Hatiksu', (*) => this.viewport.Show()
        A_TrayMenu.Add 'Завершить работу', (*) => ExitApp()
        A_TrayMenu.Default := 'Открыть Binder by Hatiksu'
        this.RenderOverlays()
        OnExit(this.PersistPreferences.Bind(this))
        if !(A_Args.Length && A_Args[1] = '--check')
        {
            SetTimer this.DailyRefresh.Bind(this), 60000
            SetTimer this.updater.Startup.Bind(this.updater), -2000
            SetTimer this.rules.Start.Bind(this.rules), -8000
            this.reportWatcher := ReportCounter(this)
        }
    }

    Parse(text) {
        entries := [], problems := [], seen := Map(), category := 'Без категории'
        seen.CaseSense := false
        lines := StrSplit(StrReplace(text, '`r'), '`n')
        for n, line in lines {
            if RegExMatch(line, '^\s*;\s*(.+)$', &comment) {
                category := comment[1]
                continue
            }
            if Trim(line) = ''
                continue
            if !RegExMatch(line, '^:([?*OCcBb0-9SIETRZKPk-]*):([^:]+)::(.*)$', &m) {
                problems.Push('Строка ' n ': неподдерживаемый формат')
                continue
            }
            key := m[2]
            if seen.Has(key) {
                problems.Push('Строка ' n ': повтор ' key ' (работает первая запись)')
                continue
            }
            seen[key] := true
            entries.Push({line: n, key: key, text: m[3], options: m[1], category: category})
        }
        return {lines: lines, entries: entries, problems: problems}
    }

    Load() {
        this.favorites := Map()
        if FileExist(this.dir '\favorites-' this.gender '.txt')
            for key in StrSplit(FileRead(this.dir '\favorites-' this.gender '.txt', 'UTF-8'), '`n', '`r')
                if key != ''
                    this.favorites[key] := true
        this.favoriteOnly := this.HasOwnProp('favoriteOnly') ? this.favoriteOnly : false
        this.config := this.Parse(FileRead(this.dir '\' this.gender '.txt', 'UTF-8'))
        this.configRevision := this.HasOwnProp('configRevision') ? this.configRevision + 1 : 1
        if this.HasOwnProp('category')
            this.UpdateCategories()
        this.binds := []
        if FileExist(this.dir '\binds.txt') {
            for line in StrSplit(FileRead(this.dir '\binds.txt', 'UTF-8'), '`n', '`r') {
                parts := StrSplit(line, '`t',, 3)
                if parts.Length >= 2
                    this.binds.Push({key: parts[1], text: parts[2], mode: parts.Length = 3 && parts[3] = 'insert' ? 'insert' : 'chat'})
            }
        }
    }

    Write(path, text) {
        temp := path '.tmp'
        if FileExist(temp)
            FileDelete temp
        FileAppend text, temp, 'UTF-8'
        FileMove temp, path, 1
    }

    Join(lines) {
        text := ''
        for line in lines
            text .= (A_Index = 1 ? '' : '`r`n') line
        return text
    }

    SaveConfig() {
        path := this.dir '\' this.gender '.txt'
        FileCopy path, path '.bak', 1
        this.Write(path, this.Join(this.config.lines))
        this.Load()
        this.Activate()
        this.Refresh()
    }

    EditTrigger(fresh := false) {
        index := this.list.GetNext()
        if !fresh && !index
            return
        item := fresh ? {key: '', text: '', options: '?', line: 0} : this.rows[index]
        this.Editor('Триггер', item.key, item.text, (key, text) => this.StoreTrigger(item, key, text))
    }

    Editor(title, key, text, save, isBind := false, mode := 'insert') {
        d := DarkDialog.Window(title, 700)
        Theme.Window(d)
        d.MarginX := 24, d.MarginY := 24
        Theme.Add(d, 'Text', 'x24 y78 w650', isBind ? 'Нажми сочетание клавиш' : 'Триггер (например /ltk или .ключ)')
        if isBind
            k := KeyPicker(d, 'w650 h40', key)
        else {
            k := Theme.Add(d, 'Edit', 'w650 h36 Background252527 cEEEEF2 -Multi -VScroll', key)
            Theme.Dark(k)
        }
        Theme.Add(d, 'Text', 'w650', 'Текст и действия')
        t := Theme.Add(d, 'Edit', 'w650 r8 Background252527 cEEEEF2', text)
        Theme.Dark(t)
        if isBind {
            modeButton := Theme.Button(d, 'w650 h38 y+12', mode = 'insert' ? 'Вставить в открытое поле' : 'Открыть чат и выполнить шаблон')
            modeButton.OnEvent('Click', ToggleMode)
        }
        ToggleMode(*) {
            mode := mode = 'insert' ? 'chat' : 'insert'
            modeButton.Text := mode = 'insert' ? 'Вставить в открытое поле' : 'Открыть чат и выполнить шаблон'
        }
        saveButton := Theme.Button(d, 'w180 h38 y+20 Default', 'Сохранить', '765DFF')
        saveButton.OnEvent('Click', Commit)
        this.editorFields := {gui: d, key: k, body: t, save: saveButton}
        d.Show(A_Args.Length && A_Args[1] = '--check' ? 'Hide' : '')
        Commit(*) {
            if Trim(k.Value) = '' || Trim(t.Value) = '' {
                DarkDialog.Message 'Заполни оба поля.'
                return
            }
            if InStr(t.Value, '`n') || InStr(t.Value, '`r') || InStr(t.Value, '`t') {
                DarkDialog.Message 'Используй {enter} вместо переноса строки; табуляция недопустима.'
                return
            }
            saved := isBind ? save(Trim(k.Value), t.Value, mode) : save(Trim(k.Value), t.Value)
            if saved
                d.Destroy()
        }
    }

    StoreTrigger(item, key, text) {
        if key = this.entry.trigger {
            DarkDialog.Message 'Этот триггер занят командами при входе.'
            return false
        }
        if InStr(key, ':') || RegExMatch(key, '\s') {
            DarkDialog.Message 'В триггере нельзя использовать пробелы и двоеточия.'
            return false
        }
        for other in this.config.entries {
            if other.key = key && other.line != item.line {
                DarkDialog.Message 'Такой триггер уже существует.'
                return false
            }
        }
        line := ':' item.options ':' key '::' text
        if item.key !== key && this.favorites.Has(item.key) {
            this.favorites.Delete(item.key)
            this.favorites[key] := true
            this.SaveFavorites()
        }
        if item.line
            this.config.lines[item.line] := line
        else
            this.config.lines.Push(line)
        this.SaveConfig()
        return true
    }

    DeleteTrigger() {
        index := this.list.GetNext()
        if index && DarkDialog.Message('Удалить ' this.rows[index].key '?', 'Триггер', 'YesNo') = 'Yes' {
            key := this.rows[index].key
            if this.favorites.Has(key) {
                this.favorites.Delete(key)
                this.SaveFavorites()
            }
            this.config.lines.RemoveAt(this.rows[index].line)
            this.SaveConfig()
        }
    }

    Import() {
        path := DarkDialog.File(1, , 'Импорт конфига триггеров', 'Триггеры (*.txt)')
        if !path
            return
        incoming := this.Parse(FileRead(path, 'UTF-8'))
        if !incoming.entries.Length {
            DarkDialog.Message 'В файле нет распознанных триггеров. Текущий конфиг сохранён.'
            return
        }
        mode := DarkDialog.Message('Найдено: ' incoming.entries.Length '. Замечаний: ' incoming.problems.Length '.`nДа - заменить текущий набор.`nНет - объединить (существующие триггеры имеют приоритет).`nОтмена - ничего не менять.', 'Импорт', 'YesNoCancel')
        if mode = 'Cancel'
            return
        if mode = 'Yes'
            this.config.lines := incoming.lines
        else {
            seen := Map()
            seen.CaseSense := false
            for item in this.config.entries
                seen[item.key] := true
            skip := Map()
            for item in incoming.entries {
                if seen.Has(item.key)
                    skip[item.line] := true
                else
                    seen[item.key] := true
            }
            this.config.lines.Push('', '; Импорт: ' path)
            for n, line in incoming.lines {
                if !skip.Has(n)
                    this.config.lines.Push(line)
            }
        }
        this.SaveConfig()
        this.Diagnostics()
    }

    Export() {
        path := FileSelect('S16', 'hatiksu_' this.gender '.txt', 'Экспорт конфига', 'Текст (*.txt)')
        if path {
            if !RegExMatch(path, 'i)\.txt$')
                path .= '.txt'
            this.Write(path, this.Join(this.config.lines))
            DarkDialog.Message 'Конфиг экспортирован.'
        }
    }

    Diagnostics() {
        report := this.config.problems.Length ? this.Join(this.config.problems) : 'Ошибок формата и повторов нет.'
        d := DarkDialog.Window('Диагностика конфига', 830)
        Theme.Window(d)
        Theme.Add(d, 'Edit', 'x24 y78 w780 r22 ReadOnly Background252527 cEEEEF2', report)
        d.Show()
    }

    EditBind(fresh := false) {
        index := this.bindList.GetNext()
        if !fresh && !index
            return
        item := fresh ? {key: '', text: ''} : this.binds[index]
        this.Editor('Бинд клавиш', item.key, item.text, (key, text, mode) => this.StoreBind(fresh ? 0 : index, key, text, mode), true, fresh ? 'insert' : item.HasOwnProp('mode') ? item.mode : 'chat')
    }

    StoreBind(index, key, text, mode := 'insert') {
        if mode = 'insert' && RegExMatch(text, 'i)\{(?:enter|rep|tab|esc|left|right)(?: \d+)?\}') {
            DarkDialog.Message 'В режиме вставки убери управляющие действия из текста.'
            return false
        }
        key := StrLower(key)
        if key != '' && (UtilityHotkey.Same(key, this.mass.key) || UtilityHotkey.Same(key, this.clicker.key)) {
            DarkDialog.Message 'Эта клавиша занята массовой выдачей или кликером.'
            return
        }
        if key != '' && UtilityHotkey.Same(key, this.entry.key) {
            DarkDialog.Message 'Эта клавиша занята командами при входе.'
            return false
        }
        for n, item in this.binds {
            if n != index && UtilityHotkey.Same(item.key, key) {
                DarkDialog.Message 'Это сочетание уже занято.'
                return false
            }
        }
        for item in this.customOverlays {
            if item.key != '' && UtilityHotkey.Same(item.key, key) {
                DarkDialog.Message 'Это сочетание занято оверлеем.'
                return false
            }
        }
        if index
            this.binds[index] := {key: key, text: text, mode: mode}
        else
            this.binds.Push({key: key, text: text, mode: mode})
        this.SaveBinds()
        return true
    }

    DeleteBind() {
        index := this.bindList.GetNext()
        if index && DarkDialog.Message('Удалить бинд?', 'Бинды', 'YesNo') = 'Yes' {
            this.binds.RemoveAt(index)
            this.SaveBinds()
        }
    }

    SaveBinds() {
        lines := []
        for item in this.binds
            lines.Push(item.key '`t' item.text '`t' (item.HasOwnProp('mode') ? item.mode : 'chat'))
        this.Write(this.dir '\binds.txt', this.Join(lines))
        this.Activate()
        this.Refresh()
    }

    Restart(*) {
        this.PersistPreferences()
        Reload
    }

    SaveSettings() {
        key := this.chatKeyField.Value
        if key = '' || !GetKeyVK(key) {
            this.Notify('Выбери одну клавишу открытия чата.')
            return
        }
        if !RegExMatch(this.chatDelayField.Value, '^\d{2,4}$') || Integer(this.chatDelayField.Value) < 50 || Integer(this.chatDelayField.Value) > 2000 {
            this.Notify('Задержка должна быть от 50 до 2000 мс.')
            return
        }
        this.chatKey := key
        this.chatDelay := Integer(this.chatDelayField.Value)
        IniWrite this.chatKey, this.ini, 'Input', 'ChatKey'
        IniWrite this.chatDelay, this.ini, 'Input', 'ChatDelay'
        for name, field in this.variables
            IniWrite field.Value, this.ini, 'Variables', name
        this.Refresh()
        this.Notify('Настройки сохранены')
    }

    Activate() {
        HotIf this.triggerContext
        for name in this.registered
            Hotstring name, , 'Off'
        this.registered := [], failures := []
        for registration in TriggerIndex.Registrations(this.config.entries, this.entry.trigger) {
            item := registration.item
            options := '?XOZK-1'
            if InStr(item.options, '*')
                options .= '*'
            name := ':' options ':' registration.key
            try {
                Hotstring name, this.EmitTrigger.Bind(this, item.text), 'On'
                this.registered.Push(name)
            } catch as err
                failures.Push(item.key ': ' err.Message)
        }
        HotIf this.context
        for key in this.bound
            Hotkey key, 'Off'
        this.bound := []
        for item in this.binds {
            try {
                Hotkey item.key, this.EmitBind.Bind(this, item), 'On'
                this.bound.Push(item.key)
            } catch as err
                failures.Push(item.key ': ' err.Message)
        }
        HotIf
        this.config.problems.Push(failures*)
        this.BindOverlayKeys()
        this.entry.Register()
    }

    TriggerAllowed(*) {
        active := DllCall('GetForegroundWindow', 'ptr')
        if !active
            return false
        if active = this.testChatHwnd
            return true
        if A_Args.Length && (A_Args[1] = '--check' || A_Args[1] = '--ui-test')
            return false
        if !this.triggersEverywhere
            return this.context()
        DllCall('GetWindowThreadProcessId', 'ptr', active, 'uint*', &ownerPID := 0)
        return ownerPID != this.ownPID
    }

    ToggleTriggerScope(*) {
        this.triggersEverywhere := !this.triggersEverywhere
        IniWrite this.triggersEverywhere ? 1 : 0, this.ini, 'Input', 'TriggersEverywhere'
        this.triggerScope.Text := 'Триггеры: ' (this.triggersEverywhere ? 'во всех приложениях' : 'только в игре')
    }

    AppendText(actions, text) {
        if text = ''
            return
        if actions.Length && actions[-1].type = 'text'
            actions[-1].value .= text
        else
            actions.Push({type: 'text', value: text})
    }

    BuildActions(text, endChar := '') {
        for name, field in this.variables
            text := StrReplace(text, '%' name '%', field.Value)
        text := this.PrepareCommands(text)
        actions := [], pos := 1
        while RegExMatch(text, '\{([^{}]+)\}', &match, pos) {
            literal := SubStr(text, pos, match.Pos - pos)
            if literal != ''
                this.AppendText(actions, literal)
            token := StrLower(match[1])
            if token = 'rep' {
                if !actions.Length || actions[-1].type != 'key' || actions[-1].value != 'Enter'
                    actions.Push({type: 'key', value: 'Enter'})
            } else if token = 'enter' || token = 'tab' || token = 'esc'
                actions.Push({type: 'key', value: token = 'enter' ? 'Enter' : token})
            else if RegExMatch(token, '^(left|right|space)(?: (\d{1,3}))?$', &action) {
                count := action[2] = '' ? 1 : Min(100, Integer(action[2]))
                if action[1] = 'space' {
                    spaces := ''
                    loop count
                        spaces .= ' '
                    this.AppendText(actions, spaces)
                } else
                    actions.Push({type: 'key', value: action[1] ' ' count})
            } else if token = '!'
                this.AppendText(actions, '!')
            pos := match.Pos + match.Len
        }
        if pos <= StrLen(text)
            this.AppendText(actions, SubStr(text, pos))
        if (endChar = '`n' || endChar = '`r') && actions.Length && (actions[-1].type != 'key' || actions[-1].value != 'Enter')
            actions.Push({type: 'key', value: 'Enter'})
        return actions
    }

    EmitBind(item, *) {
        if !this.context() || this.mass.running
            return
        target := WinExist('A')
        for modifier in ['Ctrl', 'Alt', 'Shift', 'LWin', 'RWin']
            KeyWait modifier
        if !this.context() || WinExist('A') != target
            return
        if !item.HasOwnProp('mode') || item.mode = 'chat' {
            this.Emit(item.text, true)
            return
        }
        text := ''
        for action in this.BuildActions(item.text)
            if action.type = 'text'
                text .= action.value
        TextInput.Put(text, target)
    }

    EmitTrigger(text, *) {
        endChar := A_EndChar
        this.Emit(text, false, endChar)
    }

    Emit(text, openChat, endChar := '', *) {
        if this.mass.running
            return
        if !(openChat ? this.context() : this.triggerContext())
            return
        target := WinExist('A')
        SetKeyDelay -1, -1
        Hotstring 'Reset'
        actions := this.BuildActions(text, openChat ? '' : endChar)
        if openChat {
            for modifier in ['Ctrl', 'Alt', 'Shift', 'LWin', 'RWin']
                KeyWait modifier
            if !this.context() || WinExist('A') != target
                return
            SendEvent '{' this.chatKey '}'
            Sleep this.chatDelay
        }
        for index, action in actions {
            if WinExist('A') != target
                return
            if action.type = 'text' {
                if !TextInput.Put(action.value, target)
                    return
            } else {
                SendEvent '{' action.value '}'
                if index < actions.Length && action.value = 'Enter'
                    Sleep 30
            }
        }
    }

    OpenTriggerTest(*) {
        if this.testChatHwnd && DllCall('IsWindow', 'ptr', this.testChatHwnd) {
            this.testChat.Show()
            return
        }
        g := DarkDialog.Window('Проверка триггеров', 780, this.CloseTriggerTest.Bind(this))
        this.testChat := g
        this.testChatHwnd := g.Hwnd
        Theme.Add(g, 'Text', 'x24 y78 w732 h54 cB0B0BD', 'Введи .ку и нажми пробел. Сообщение появится в журнале ниже.`nЭто локальная проверка: текст никуда не отправляется.')
        this.testInput := Theme.Add(g, 'Edit', 'x24 y150 w732 h40 Background171719 cEEEEF2 -Multi -VScroll')
        Theme.SingleLine(this.testInput)
        this.testInputHwnd := this.testInput.Hwnd
        this.testStatus := Theme.Add(g, 'Text', 'x24 y210 w732 h26 cA695EC', 'Отправлено сообщений: 0')
        this.testOutput := Theme.Add(g, 'Edit', 'x24 y251 w732 h164 ReadOnly Background171719 cEEEEF2')
        Theme.Dark(this.testOutput)
        this.testMessages := []
        Theme.Button(g, 'x24 y438 w180 h38', 'Очистить').OnEvent('Click', (*) => this.ClearTriggerTest())
        g.Show('w780 h502' (A_Args.Length && A_Args[1] = '--check' ? ' Hide' : ''))
        this.testInput.Focus()
    }

    CloseTriggerTest(*) {
        this.testChatHwnd := 0
        this.testInputHwnd := 0
    }

    ClearTriggerTest() {
        this.testMessages := []
        this.testInput.Value := ''
        this.testOutput.Value := ''
        this.testStatus.Text := 'Отправлено сообщений: 0'
    }

    ApplyTestAction(action) {
        if action.type = 'text'
            SendMessage 0xC2, true, StrPtr(action.value), this.testInput
        else if action.value = 'Enter'
            this.RecordTestMessage()
        else if RegExMatch(action.value, '^(left|right|space) (\d+)$', &movement) {
            count := Integer(movement[2])
            if movement[1] = 'space' {
                spaces := ''
                loop count
                    spaces .= ' '
                SendMessage 0xC2, true, StrPtr(spaces), this.testInput
            } else {
                start := Buffer(4), finish := Buffer(4)
                SendMessage 0xB0, start.Ptr, finish.Ptr, this.testInput
                position := movement[1] = 'left' ? Max(0, NumGet(start, 0, 'uint') - count) : Min(StrLen(this.testInput.Value), NumGet(finish, 0, 'uint') + count)
                SendMessage 0xB1, position, position, this.testInput
            }
        } else if action.value = 'esc'
            this.testInput.Value := ''
    }

    RecordTestMessage() {
        value := this.testInput.Value
        if value = ''
            return
        this.testMessages.Push(value)
        this.testOutput.Value := this.Join(this.testMessages)
        this.testInput.Value := ''
        this.testStatus.Text := 'Отправлено сообщений: ' this.testMessages.Length
    }

    TestKeyDown(key, lp, msg, hwnd) {
        if this.currentPage = 'Триггеры' && DllCall('GetForegroundWindow', 'ptr') = this.window.Hwnd {
            if key = 70 && GetKeyState('Ctrl') {
                this.search.Focus()
                SendMessage 0xB1, 0, -1, this.search
                return 0
            }
            if key = 27 && hwnd = this.search.Hwnd {
                this.ClearSearch()
                return 0
            }
        }
        if this.HasOwnProp('rules') && this.currentPage = 'Правила' && this.rules.Key(key, hwnd)
            return 0
        if key = 13 && hwnd = this.testInputHwnd {
            this.RecordTestMessage()
            return 0
        }
    }

}

RunChecks() {
    checkData := Resources.AppDir '\work\check-data-' DllCall('GetCurrentProcessId', 'uint') '-' BinderFeatures.checkRun
    DirCreate checkData
    IniWrite 37, checkData '\settings.ini', 'Reports', 'Norm'
    app := Binder()
    if app.normWeekday != 37 || app.normWeekend != 37
        throw Error('Не перенесена старая дневная норма')
    for required in ['0.1.0', '0.2.0', '0.3.0', '0.4.0', '0.5.0'] {
        found := false
        for entry in app.history {
            if entry.version = required
                found := true
        }
        if !found
            throw Error('Из истории пропала версия ' required)
    }
    for entry in app.history {
        if !RegExMatch(entry.date, '^\d{2}\.\d{2}\.\d{4}$')
            throw Error('Нет даты выпуска версии ' entry.version)
        if entry.version = '0.8.1' && entry.date != '18.11.2026'
            throw Error('Дата выпуска не совпадает с GitHub')
    }
    if app.historyScroll.cards.Length != app.history.Length
        throw Error('Не все версии отображаются в истории')
    FileAppend 'OK: ' app.config.entries.Length ' triggers; ' app.registered.Length ' registered; ' app.config.problems.Length ' diagnostics`n', '*'
    if app.registered.Length < app.config.entries.Length
        throw Error('Not all triggers registered')
    for gender in ['male', 'female'] {
        original := FileRead(Resources.Get('configs\' gender '.txt'), 'UTF-8')
        parsed := app.Parse(original)
        if StrReplace(original, '`r') != StrReplace(app.Join(parsed.lines), '`r')
            throw Error('Round-trip changed ' gender)
        if parsed.entries.Length != 1545 || parsed.problems.Length != 5
            throw Error('Unexpected parsing result: ' gender)
        app.gender := gender
        app.Load()
        app.Activate()
        if app.registered.Length < app.config.entries.Length
            throw Error('Registration failed: ' gender)
        FileAppend 'OK: ' gender ' parse, lossless export, registration`n', '*'
    }
    sample := app.Parse('; Test`n:?:/ltk::Приветствую. Сделано.{enter}{rep}`n:?:/ltk::duplicate`n?:bad::line`ncontinuation')
    if sample.entries.Length != 1 || sample.problems.Length != 3
        throw Error('Duplicate / malformed line handling failed')
    if sample.entries[1].text != 'Приветствую. Сделано.{enter}{rep}'
        throw Error('Action tokens changed')
    for page in ['Основное', 'Триггеры', 'Бинды клавиш', 'Настройки']
        app.ShowPage(page)
    app.search.Value := '/ltk'
    app.Refresh()
    for row in app.rows {
        if !InStr(row.key ' ' row.text ' ' row.category, '/ltk') && !InStr(row.key ' ' row.text ' ' row.category, TriggerIndex.Layout('/ltk'))
            throw Error('Search filtering failed')
    }
    for column in [1, 2, 3] {
        if Theme.ListText(app.list, 0, column - 1) != app.list.GetText(1, column)
            throw Error('Прямое чтение ячейки отличается от текста ListView')
    }
    registeredBefore := app.registered.Length
    signatureBefore := app.listSignature
    app.search.Value := 'поиск_без_результатов'
    app.ScheduleSearch()
    app.RefreshSearch()
    if app.listSignature != signatureBefore || !app.searchPending || app.registered.Length != registeredBefore
        throw Error('Поиск обработан в фоне или изменил регистрацию триггеров')
    app.Refresh()
    if app.rows.Length || app.registered.Length != registeredBefore
        throw Error('Фильтр отключил скрытые триггеры')
    app.search.Value := '/ltk'
    app.Refresh()
    if TriggerIndex.Layout('.ку') != '/re' || TriggerIndex.Layout('/re') != '.ку'
        throw Error('Неверное преобразование раскладки')
    sampleEntries := [{key: '.ку', text: 'Приветствие', category: 'Ответы'}, {key: '/re', text: 'Другой ответ', category: 'Ответы'}, {key: '.свой', text: 'Приветствие .ку', category: 'Свои'}]
    registrations := TriggerIndex.Registrations(sampleEntries)
    used := Map()
    used.CaseSense := false
    for registration in registrations {
        if used.Has(registration.key)
            throw Error('Повторная регистрация сокращения в другой раскладке')
        used[registration.key] := registration.item.text
    }
    if used['/re'] != 'Другой ответ' || used['.ку'] != 'Приветствие' || !used.Has(TriggerIndex.Layout('.свой'))
        throw Error('Раскладка заменила явно заданный триггер')
    found := TriggerIndex.Search(sampleEntries, '.ку', 'Все категории', Map(), false)
    if found.Length != 3 || found[1].key != '.ку' || found[2].key != '/re'
        throw Error('Точные совпадения не стоят первыми')
    found := TriggerIndex.Search(sampleEntries, TriggerIndex.Layout('.свой'), 'Свои', Map('.свой', true), true)
    if found.Length != 1 || found[1].key != '.свой'
        throw Error('Поиск в другой раскладке нарушил категорию или избранное')
    app.search.Value := 'ничего'
    CheckClick(app.clearSearchButton)
    if app.search.Value != ''
        throw Error('Не работает очистка поиска')
    FileAppend 'OK: duplicate detection, malformed lines, action preservation, pages, search`n', '*'
    for name in ['Оверлеи', 'Репорты', 'Бинды клавиш', 'Триггеры', 'Настройки', 'Основное'] {
        CheckClick(app.nav[name])
        if app.currentPage != name
            throw Error('Не работает кнопка раздела: ' name)
    }
    CheckClickText(app, 'Основное', '▤ Change Log')
    if app.currentPage != 'Change Log'
        throw Error('Не работает страница Change Log')
    CheckClickText(app, 'Change Log', '← На главную')
    app.Guide()
    if app.currentPage != 'Гайд' || app.guideScroll.cards.Length != 9
        throw Error('Не работает страница гайда')
    CheckClickText(app, 'Гайд', '← На главную')
    app.ShowPage('Change Log')
    scroll := app.historyScroll
    if scroll.total <= scroll.height
        throw Error('История не содержит ожидаемого объёма текста')
    SendMessage 0x20A, (65536 - 120) << 16, 0, scroll.viewport.Hwnd
    Sleep 40
    if scroll.offset <= 0
        throw Error('Не работает колесо мыши в истории')
    SendMessage 0x115, 7, 0, scroll.viewport.Hwnd
    Sleep 40
    if scroll.offset != scroll.total - scroll.height
        throw Error('Не работает прокрутка к последней версии')
    scrollInfo := Buffer(28, 0)
    NumPut('uint', 28, 'uint', 4, scrollInfo)
    DllCall('GetScrollInfo', 'ptr', scroll.viewport.Hwnd, 'int', 1, 'ptr', scrollInfo)
    if NumGet(scrollInfo, 20, 'int') != Round(scroll.offset)
        throw Error('Полоса прокрутки не соответствует положению страницы')
    scroll.SetOffset(0)
    app.ShowPage('Основное')
    app.switchingPage := true
    app.ShowPage('Репорты')
    app.ShowPage('Настройки')
    app.switchingPage := false
    app.DispatchQueuedPage()
    if app.currentPage != 'Настройки' || app.queuedPage != ''
        throw Error('Повторные клики не открывают последнюю выбранную страницу')
    for page, controls in app.pages {
        if page = app.currentPage
            continue
        for control in controls {
            if control is ScrollPage {
                if control.Visible
                    throw Error('Прокручиваемая область осталась на чужой странице')
            } else if DllCall('GetWindowLongPtr', 'ptr', control.Hwnd, 'int', -16, 'ptr') & 0x10000000
                throw Error('Элемент раздела остался видимым после переключения: ' page)
        }
    }
    for list in [app.list, app.bindList, app.customList] {
        if SendMessage(0x1037, 0, 0, list) & 1
            throw Error('В списке осталась сетка')
        style := DllCall('GetWindowLongPtr', 'ptr', list.Hwnd, 'int', -16, 'ptr')
        if !(style & 0x4000)
            throw Error('В списке остался системный заголовок')
    }
    app.search.Value := ''
    app.category.Select(2)
    for row in app.rows {
        if row.category != app.category.Text
            throw Error('Не работает фильтр категорий')
    }
    app.category.Select(1)
    for faction, id in BinderFeatures.factionIDs {
        app.SetFaction(faction)
        if app.PrepareCommands('/templeader{space}') != '/templeader{space}' || app.PrepareCommands('/templeader 99') != '/templeader 99'
            throw Error('Неверный ID /templeader: ' faction)
        if app.PrepareCommands('/prange 1000 99') != '/prange 1000 99' || app.PrepareCommands('/prange 500') != '/prange 500'
            throw Error('Неверный ID /prange: ' faction)
    }
    app.SetFaction('LSPD')
    CheckClick(app.genderButtons['female'])
    if app.gender != 'female'
        throw Error('Не работает женский набор')
    CheckClick(app.genderButtons['male'])
    if app.gender != 'male'
        throw Error('Не работает мужской набор')
    app.entry.ChooseESP(2)
    if app.PrepareCommands('/esp 3') != '/esp 3'
        throw Error('Обычная команда ESP изменена настройкой входа')
    app.ShowPage('Команды при входе')
    if app.currentPage != 'Команды при входе' || app.entry.buttons.Count != 8
        throw Error('Не открывается список команд при входе')
    for command in EntryCommands.commands {
        if !app.entry.selected[command]
            app.entry.Toggle(command)
    }
    app.SetFaction('FIB')
    for n in [1, 2, 3] {
        app.entry.ChooseESP(n)
        queue := app.entry.Queue()
        if queue.Length != 10 || queue[4] != '/esp ' n || queue[5] != '/templeader 7'
            throw Error('Неверный порядок или параметры очереди команд')
    }
    app.faction := 'Все'
    rejected := false
    try app.entry.Queue()
    catch ValueError
        rejected := true
    if !rejected
        throw Error('Темплидерка запускается без выбранной фракции')
    app.entry.ChooseESP(0)
    app.entry.SelectFaction('Не использовать')
    queue := app.entry.Queue()
    if queue.Length != 8 || app.entry.buttons.Has('/esp') || app.entry.buttons.Has('/templeader')
        throw Error('Дубли команд или выключенные команды остались в очереди')
    savedEntry := EntryCommands(app)
    if savedEntry.selected['/esp'] || savedEntry.selected['/templeader']
        throw Error('Выключение команд не сохранилось')
    app.entry.ChooseESP(3)
    app.entry.SelectFaction('FIB')
    app.entry.triggerField.Value := '.entry_test'
    app.entry.keyField.Value := 'F9'
    app.entry.Save()
    reloadedEntry := EntryCommands(app)
    if reloadedEntry.trigger != '.entry_test' || reloadedEntry.key != 'F9' || !reloadedEntry.selected['/netstat']
        throw Error('Набор команд не сохранился после перезапуска')
    app.entry.Toggle('/netstat')
    if app.entry.Queue().Length != 9
        throw Error('Выключенная команда осталась в очереди')
    if app.entry.Conflict('F9', app.config.entries[1].key) = ''
        throw Error('Конфликт с существующим триггером не обнаружен')
    FileAppend 'OK: entry command queue, ESP modes, factions, persistence and conflicts`n', '*'
    app.ShowPage('Бинды клавиш')
    CheckClickText(app, 'Бинды клавиш', '+ Добавить бинд')
    app.editorFields.key.control.GetPos(&editorX, &editorY)
    app.editorFields.gui.GetPos(, , &editorWidth)
    if editorX != 24 || editorY < 78 || editorWidth > 760 * A_ScreenDPI / 96
        throw Error('Содержимое редактора смещено относительно заголовка')
    app.editorFields.key.Capture()
    SendMessage 0x100, 0x78, 0, app.editorFields.key.control
    if !RegExMatch(app.editorFields.key.Value, 'F9$') || app.editorFields.key.active
        throw Error('Не работает запись клавиши F9')
    app.editorFields.key.Value := '^!F10'
    if app.editorFields.key.control.Text != 'Ctrl + Alt + F10'
        throw Error('Неправильное отображение сочетания клавиш')
    app.editorFields.body.Value := 'Проверка.'
    CheckClick(app.editorFields.save)
    app.Load()
    if app.binds.Length != 1 || app.binds[1].key != '^!F10'
        throw Error('Не работает сохранение биндa через кнопку')
    app.ShowPage('Триггеры')
    app.search.Value := ''
    app.Refresh()
    beforeAddCount := app.config.entries.Length
    CheckClickText(app, 'Триггеры', '+ Добавить')
    app.editorFields.key.Value := '/hatiksu_test'
    app.editorFields.body.Value := 'Проверка.{enter}{rep}'
    CheckClick(app.editorFields.save)
    if app.config.entries.Length != beforeAddCount + 1
        throw Error('Не работает сохранение триггера через кнопку')
    app.favorites['/hatiksu_test'] := true
    app.SaveFavorites()
    for item in app.config.entries {
        if item.key = '/hatiksu_test' {
            app.StoreTrigger(item, '/renamed_test', item.text)
            break
        }
    }
    if !app.favorites.Has('/renamed_test') || app.favorites.Has('/hatiksu_test')
        throw Error('При переименовании пропало избранное')
    for item in app.config.entries {
        if item.key = '/renamed_test' {
            app.StoreTrigger(item, '/hatiksu_test', item.text)
            break
        }
    }
    app.favorites.Delete('/hatiksu_test')
    app.SaveFavorites()
    app.ShowPage('Репорты')
    ReportCounter.Accept(app, '10000001', FormatTime(, 'yyyyMMddHHmmss'))
    if app.ReportCounts().day != 1
        throw Error('Не работает счётчик репортов')
    CheckClick(app.reportMinus)
    CheckClick(app.reportMinus)
    if app.ReportCounts().day != 0
        throw Error('Счётчик стал отрицательным')
    CheckClick(app.reportPlus)
    CheckClick(app.reportPlus)
    restoredReports := {}
    ObjSetBase(restoredReports, Binder.Prototype)
    restoredReports.InitProfile()
    if restoredReports.ReportCounts().day != 2 || restoredReports.ReportCounts().week != app.ReportCounts().week
        throw Error('Ручная поправка не сохранилась после перезапуска')
    if ReportCounter.Accept(app, '10000001', FormatTime(, 'yyyyMMddHHmmss'))
        throw Error('Ручная поправка нарушила защиту от повторного подсчёта')
    CheckClick(app.reportMinus)
    if app.historyTiles.Length != 14 || app.historyTiles[1].count.Text != '1'
        throw Error('Не обновляется история репортов')
    app.ShowPage('Оверлеи')
    CheckClick(app.overlayToggle)
    if !app.overlayEnabled
        throw Error('Не работает включение оверлея')
    CheckClick(app.classicButton)
    if app.overlayStyle != 'classic'
        throw Error('Не работает стиль оверлея')
    CheckClickText(app, 'Оверлеи', '+ Создать оверлей')
    app.overlayEditor.title.Value := 'Проверка'
    app.overlayEditor.body.Value := 'Репорты: {today} / {norm}'
    app.overlayEditor.key.Value := '^!F11'
    CheckClick(app.overlayEditor.save)
    if app.customOverlays.Length != 1 || app.overlayKeys.Length != 1
        throw Error('Не работает сохранение оверлея')
    app.ToggleCustomOverlay(1)
    if app.customOverlays[1].enabled
        throw Error('Не работает переключение оверлея')
    app.ShowPage('Настройки')
    if !GameWindow.Matches('Grand Theft Auto V', 'grcWindow') || GameWindow.Matches('Grand Theft Auto V', 'Chrome_WidgetWin_1') || GameWindow.Matches('Majestic Launcher', 'grcWindow')
        throw Error('Автоопределение выбирает неподходящее окно')
    probe := Gui(, 'Тест привязки окна')
    Theme.Add(probe, 'Text', , 'Тест')
    target := GameWindow(app.ini)
    target.Use(probe.Hwnd)
    if target.hwnd != probe.Hwnd || target.mode != 'manual' || target.Active()
        throw Error('Неверная привязка скрытого окна')
    restoredTarget := GameWindow(app.ini)
    if restoredTarget.mode != 'manual' || restoredTarget.title != 'Тест привязки окна'
        throw Error('Выбранное окно не сохранилось')
    probe.Destroy()
    if target.Refresh() || target.Active()
        throw Error('Закрытое окно осталось целью биндов')
    target.Use()
    if target.mode != 'auto'
        throw Error('Не включается автоматический поиск окна')
    app.chatKeyField.Value := 'F6'
    app.chatDelayField.Value := '250'
    CheckClickText(app, 'Настройки', 'Сохранить настройки')
    if IniRead(app.ini, 'Input', 'ChatKey') != 'F6' || IniRead(app.ini, 'Input', 'ChatDelay') != '250'
        throw Error('Не работает сохранение настроек')
    app.CreateOverlay(0, 'Проверка счётчика', '', 40, 60)
    CheckClick(app.moveButton)
    if !app.overlayMoving
        throw Error('Не работает режим перемещения оверлея')
    CheckClick(app.moveButton)
    if app.overlayMoving
        throw Error('Не работает сохранение положения оверлея')
    for hwnd, item in Theme.items {
        if DllCall('IsWindow', 'ptr', hwnd)
            SendMessage 0xF, 0, 0, hwnd
    }
    app.ShowPage('Репорты')
    app.weekdayNormField.Value := '50'
    app.weekendNormField.Value := '70'
    CheckClickText(app, 'Репорты', 'Сохранить')
    if IniRead(app.ini, 'Reports', 'WeekdayNorm') != '50' || IniRead(app.ini, 'Reports', 'WeekendNorm') != '70'
        throw Error('Не сохранены две нормы')
    for sample in [['20261120090000', 50], ['20261121090000', 70], ['20261122090000', 70], ['20261123090000', 50]] {
        if app.NormForDay(sample[1]) != sample[2]
            throw Error('Неверная норма для даты ' sample[1])
    }
    for field in [app.weekdayNormField, app.weekendNormField] {
        if DllCall('GetWindowLongPtr', 'ptr', field.Hwnd, 'int', -16, 'ptr') & 0x200004
            throw Error('В поле нормы остались прокрутка или многострочный режим')
    }
    SetTimer((*) => CheckClick(DarkDialog.last.buttons[2]), -100)
    if DarkDialog.Message('Проверка отмены', 'Подтверждение', 'YesNo') != 'No'
        throw Error('Не работает отмена в тёмном диалоге')
    SetTimer(FillPrompt, -100)
    prompt := DarkDialog.Prompt('Введите название', 'Новый профиль')
    if prompt.Result != 'OK' || prompt.Value != 'Проверка'
        throw Error('Не работает тёмный диалог ввода')
    SetTimer((*) => CheckClick(DarkDialog.last.buttons[1]), -100)
    if DarkDialog.Choice('Профили', ['Основной', 'Проверка'], 'Проверка') != 'Проверка'
        throw Error('Не работает тёмный выбор варианта')
    SetTimer(ChooseTestFile, -100)
    selected := DarkDialog.File(1, '', 'Выбор конфига', 'Триггеры (*.txt)')
    if selected != Resources.Get('configs\male.txt')
        throw Error('Не работает тёмный выбор файла')
    app.CreateOverlay(0, app.ReportOverlayText(app.ReportCounts()), '', 40, 60)
    overlayHandle := app.overlayWindows[1].gui.Hwnd
    builds := app.overlayBuilds
    paints := app.statsPaints
    loop 20 {
        app.DailyRefresh()
        app.UpdateStats()
    }
    if app.overlayBuilds != builds || app.statsPaints != paints
        throw Error('Фоновое обновление повторно строит неизменившийся интерфейс')
    ReportCounter.Accept(app, '10000002', FormatTime(, 'yyyyMMddHHmmss'))
    if app.overlayWindows[1].gui.Hwnd != overlayHandle || app.overlayBuilds != builds
        throw Error('Изменение счётчика пересоздало окно оверлея')
    if !InStr(app.overlayWindows[1].textControl.Text, app.ReportCounts().day ' /')
        throw Error('Текст оверлея не обновился')
    app.ShowPage('Триггеры')
    app.search.Value := ''
    app.Refresh()
    app.list.Modify(1, 'Select Focus')
    app.Refresh()
    if app.list.GetNext() != 1
        throw Error('Неизменившийся поиск повторно создаёт строки')
    app.search.Value := '/hatiksu_test'
    app.ScheduleSearch()
    Sleep 220
    if !app.searchPending && DllCall('GetForegroundWindow', 'ptr') != app.window.Hwnd
        throw Error('Поиск не отложен в неактивном окне')
    app.Refresh()
    if app.rows.Length != 1 || app.rows[1].key != '/hatiksu_test'
        throw Error('Не работает отложенный поиск')
    if Theme.listData[app.list.Hwnd].Length != app.list.GetCount() || Theme.listData[app.list.Hwnd][1][2] != app.list.GetText(1, 2)
        throw Error('Данные отрисовки списка не соответствуют результатам поиска')
    cachePointer := ObjPtr(Theme.listData[app.list.Hwnd])
    app.ShowPage('Основное')
    app.ShowPage('Триггеры')
    if ObjPtr(Theme.listData[app.list.Hwnd]) != cachePointer
        throw Error('Возврат в раздел заново создал неизменившийся список')
    app.SetFaction('WN')
    app.SetESP(2)
    for name, value in Map('dis', '@мой_дискорд', 'gadis', '@главный', 'zgadis', '@заместитель', 'chhdis', '@чифхелперов', 'chcrimedis', '@чифкрайма', 'chgosdis', '@чифгос') {
        app.variables[name].Value := value
        app.SaveVariable(name, app.variables[name])
    }
    app.PersistPreferences()
    loaded := {}
    ObjSetBase(loaded, Binder.Prototype)
    loaded.InitProfile()
    if loaded.faction != 'WN' || loaded.esp != '2'
        throw Error('Фракция или ESP не восстановились из сохранённого профиля')
    for name, field in app.variables {
        if IniRead(loaded.ini, 'Variables', name) != field.Value
            throw Error('Не сохранилось Discord-поле ' name)
    }
    chiefActions := app.BuildActions('%chhdis% %chcrimedis% %chgosdis%')
    if chiefActions.Length != 1 || chiefActions[1].value != '@чифхелперов @чифкрайма @чифгос'
        throw Error('Не подставляются Discord-поля чифов')
    merged := app.BuildActions('Привет{space 2}мир{!}{enter}')
    if merged.Length != 2 || merged[1].value != 'Привет  мир!' || merged[2].value != 'Enter'
        throw Error('Сообщение разбивается на отдельные части')
    for template in ['/ctp 1 2 3', '/templeader 7{space}', 'Приветствую.{enter}', 'Приветствую.{rep}', 'Приветствую.{enter}{rep}'] {
        actions := app.BuildActions(template, '`n')
        enterCount := 0
        for action in actions
            if action.type = 'key' && action.value = 'Enter'
                enterCount += 1
        if enterCount != 1 || actions[-1].value != 'Enter'
            throw Error('Enter не отправляет триггер один раз: ' template)
    }
    spaceActions := app.BuildActions('/ctp 1 2 3', ' ')
    if spaceActions.Length != 1 || spaceActions[1].type != 'text'
        throw Error('Пробел неожиданно отправляет команду')
    if app.BuildActions('/ctp 1 2 3', '`r')[-1].value != 'Enter'
        throw Error('Не обработано окончание строки CR')
    first := app.BuildActions('Приветствую.{enter}{rep}')
    second := app.BuildActions('Здравствуйте.{rep}')
    if first.Length != 2 || first[2].value != 'Enter' || second.Length != 2 || second[2].value != 'Enter'
        throw Error('Маркер rep должен отправлять один Enter')
    app.OpenTriggerTest()
    countBefore := app.ReportCounts().day
    for action in first
        app.ApplyTestAction(action)
    if app.testMessages.Length != 1 || app.testMessages[1] != 'Приветствую.' || app.ReportCounts().day != countBefore
        throw Error('Проверка триггера отправляет текст неверно или меняет счётчик')
    roleProbe := Binder.Prototype.Clone()
    roleProbe.rootDir := app.rootDir '\role-test'
    roleProbe.DefineProp('SwitchProfile', {Call: (self, name) => self.profile := name})
    for role in ['Ивентер', 'Тестер', 'Пиарщик'] {
        roleProbe.CreateRoleProfile(role)
        folder := roleProbe.rootDir '\profiles\' role
        roleConfig := app.Parse(FileRead(folder '\male.txt', 'UTF-8'))
        if roleConfig.entries.Length < 5 || !InStr(FileRead(folder '\binds.txt', 'UTF-8'), '`tinsert')
            throw Error('Не создан ролевой набор: ' role)
        IniWrite 'личный', folder '\settings.ini', 'Variables', 'dis'
        roleProbe.CreateRoleProfile(role)
        if IniRead(folder '\settings.ini', 'Variables', 'dis') != 'личный'
            throw Error('Ролевой набор затёр настройки')
    }
    migration := Binder.Prototype.Clone()
    migration.dir := app.rootDir '\migration-test'
    DirCreate migration.dir
    migration.ini := migration.dir '\settings.ini'
    for gender in ['male', 'female'] {
        legacy := FileRead(Resources.Get('configs\' gender '.txt'), 'UTF-8')
        migration.Write(migration.dir '\' gender '.txt.before-standard.txt', legacy '`n; Личное`n:?:.личный::Личная запись')
        migration.Write(migration.dir '\' gender '.txt', FileRead(Resources.Get('configs\standard-' gender '.txt'), 'UTF-8') '`n; Личное`n:?:.личный::Личная запись`n:?:.свойответ::Мой ответ')
    }
    migration.UpgradeStandard()
    migrated := FileRead(migration.dir '\male.txt', 'UTF-8')
    if !InStr(migrated, ':?:.личный::Личная запись') || !InStr(migrated, ':?:.свойответ::Мой ответ') || !InStr(migrated, ':?:.ключ::/ctp')
        throw Error('Обновление стандартного набора изменило личные записи')
    if !FileExist(migration.dir '\male.txt.before-standard.txt')
        throw Error('Не сохранена копия исходного набора')
    for gender in ['male', 'female'] {
        originalEntries := app.Parse(FileRead(Resources.Get('configs\' gender '.txt'), 'UTF-8')).entries
        for row in TriggerIndex.Registrations(originalEntries) {
            if StrLower(row.key) = '/esp' || StrLower(row.key) = '/templeader' || RegExMatch(row.key, 'i)^(наказал[а]?|yfrfpfk[f]?)[./]?$')
                throw Error('Осталась подстановка полного имени команды или обычного слова')
        }
    }
    if CommandLayout.Convert('/ьгеу') != '/mute' || CommandLayout.Convert('/ифт') != '/ban' || CommandLayout.Convert('/туцсщььфтв123') != '/newcommand123'
        throw Error('Не исправляется раскладка произвольной команды')
    if CommandLayout.Convert('обычный текст') != 'обычный текст' || CommandLayout.Convert('/mute') != '/mute'
        throw Error('Изменён обычный текст или английская команда')
    FileAppend 'OK: role profiles, personal settings, standard migration and backups`n', '*'
    if !UtilityHotkey.Same('!^F10', '^!f10') || UtilityHotkey.Same('!4', '^4')
        throw Error('Не работает сравнение сочетаний клавиш')
    if app.ReportNow('20261214205959') != '20261214235959' || app.ReportNow('20261214210000') != '20261215000000'
        throw Error('Неверная граница дня МСК')
    IniWrite 330, app.ini, 'Reports', 'UTCOffset'
    IniWrite 90, app.ini, 'Reports', 'ResetMinute'
    if app.ReportNow('20261214200000') != '20261215000000'
        throw Error('Не работает выбранное время сброса')
    IniWrite 180, app.ini, 'Reports', 'UTCOffset'
    IniWrite 0, app.ini, 'Reports', 'ResetMinute'
    if A_Args.Length > 1 && A_Args[2] = '--input' {
        probe := Gui(, 'Проверка полей ввода')
        field1 := probe.AddEdit('w500 h36')
        field2 := probe.AddEdit('w500 h36')
        probe.Show()
        WinActivate probe
        WinWaitActive probe, , 2
        savedContext := app.context
        app.context := (*) => WinActive('ahk_id ' probe.Hwnd)
        layoutProbe := CommandLayout(app)
        field1.Focus()
        for sample in ['/туцсщььфтв123', '/ьгеу', '/esp', 'Наказал'] {
            field1.Value := ''
            layoutProbe.Reset()
            SendLevel 1
            try {
                for character in StrSplit(sample) {
                    SendEvent character
                    Sleep 15
                }
                SendEvent ' '
            }
            finally SendLevel 0
            Sleep 100
            if field1.Value != CommandLayout.Convert(sample) ' '
                throw Error('Command input: [' field1.Value '] expected [' CommandLayout.Convert(sample) ' ] original [' layoutProbe.lastOriginal '] buffer [' layoutProbe.buffer ']')
        }
        layoutProbe.hook.Stop()
        SetTimer layoutProbe.watchCallback, 0
        probeContext := app.context
        oldLayout := DllCall('GetKeyboardLayout', 'uint', 0, 'ptr')
        try {
            HotIf probeContext
            Hotkey '!4', app.EmitBind.Bind(app, {text: 'Приветствую! Сейчас помогу.', mode: 'insert'}), 'On'
            HotIf
            for language in ['00000409', '00000419'] {
                layout := DllCall('LoadKeyboardLayoutW', 'str', language, 'uint', 0, 'ptr')
                if !layout
                    throw Error('Не удалось загрузить тестовую раскладку')
                DllCall('ActivateKeyboardLayout', 'ptr', layout, 'uint', 0)
                for field in [field1, field2] {
                    field.Value := ''
                    field.Focus()
                    SendLevel 1
                    try SendEvent '!4'
                    finally SendLevel 0
                    Sleep 100
                    if field.Value != 'Приветствую! Сейчас помогу.'
                        throw Error('Неверная вставка в поле: ' language)
                }
            }
            FileAppend 'OK: Alt+4 inserts exact text in two native fields on RU/EN layouts`n', '*'
        } finally {
            HotIf probeContext
            Hotkey '!4', 'Off'
            HotIf
            DllCall('ActivateKeyboardLayout', 'ptr', oldLayout, 'uint', 0)
            app.context := savedContext
            probe.Destroy()
        }

        app.search.Value := 'поиск_без_результатов'
        app.Refresh()
        app.ClearTriggerTest()
        app.testChat.Show()
        WinActivate app.testChat
        if !WinWaitActive(app.testChat, , 2)
            throw Error('Не удалось активировать тестовый чат')
        app.testInput.Focus()
        Sleep 100
        if !app.TriggerAllowed()
            throw Error('Тестовый чат не получил фокус: ' app.testChatHwnd ' / ' DllCall('GetForegroundWindow', 'ptr'))
        SendLevel 1
        try SendEvent '/hatiksu_test '
        finally SendLevel 0
        Sleep 100
        if app.testMessages.Length != 1 || app.testMessages[1] != 'Проверка.'
            throw Error('Скрытый поиском триггер не сработал по пробелу')
        SendLevel 1
        try SendEvent '/hatiksu_test{Enter}'
        finally SendLevel 0
        Sleep 100
        if app.testMessages.Length != 2 || app.testMessages[2] != 'Проверка.'
            throw Error('Скрытый поиском триггер не сработал по Enter')
    }
    app.testChat.Destroy()
    app.CloseTriggerTest()
    originalGameContext := app.context
    app.context := (*) => false
    FileAppend 'OK: saved faction, ESP and Discord fields; rep sends once; local trigger test does not change report counts`n', '*'
    FileAppend 'OK: complete version history, guide layout, wheel and scrollbar, cached stats, stable overlays, debounced search`n', '*'
    FileAppend 'OK: legacy norm migration, weekday/weekend boundaries, single-line inputs, dark dialogs, confirmations, file picker`n', '*'
    detector := ReportDetector()
    box := {x: 100, y: 100, w: 160, h: 40}
    detector.Observe('23267105', false, box, 1000)
    detector.Observe('23267105', false, box, 1300)
    detector.Click(150, 120, 1400)
    if detector.Observe('', false, 0, 1600) != ''
        throw Error('Потеря распознавания засчитана как закрытие')
    if detector.Observe('', true, 0, 1900) != '' || detector.Observe('', true, 0, 2200) != '23267105'
        throw Error('Подтверждённое закрытие не распознано')
    if detector.Observe('', true, 0, 2500) != ''
        throw Error('Повторное подтверждение прибавило репорт')
    detector.Observe('23267140', false, box, 3000)
    detector.Observe('23267140', false, box, 3300)
    detector.Click(150, 120, 3400)
    detector.Observe('23267105', false, box, 3500)
    if detector.Observe('', true, 0, 3700) != '' || detector.Observe('', true, 0, 4000) != ''
        throw Error('Переход к другому обращению засчитан как закрытие')
    detector.Reset()
    detector.Observe('23342682', false, box, 5000)
    detector.Observe('23342682', false, box, 5300)
    detector.Click(150, 120, 5400)
    if detector.Observe('', true, 0, 5500) != '' || detector.Observe('23342396', false, box, 5600) != '23342682'
        throw Error('Быстрый переход потерял подтверждённое закрытие')
    if detector.Observe('', true, 0, 5700) != ''
        throw Error('Следующее обращение засчитано без клика')
    beforeAuto := app.ReportCounts().day
    date := FormatTime(, 'yyyyMMddHHmmss')
    if !ReportCounter.Accept(app, '23267105', date) || ReportCounter.Accept(app, '23267105', date)
        throw Error('Не работает защита от повторного подсчёта')
    restored := {}
    ObjSetBase(restored, Binder.Prototype)
    restored.InitProfile()
    if restored.ReportCounts().day != beforeAuto + 1 || !restored.autoClosed.Has('23267105')
        throw Error('После перезапуска потерялся счётчик или защита от дублей')
    app.overlayMoving := true
    movingHUD := ReportOverlay(app, 40, 60)
    if movingHUD.gui.BackColor != '202023'
        throw Error('Не работает режим перемещения прозрачного оверлея')
    if movingHUD.width > 244 || movingHUD.height > 48 || movingHUD.HasOwnProp('progress')
        throw Error('Оверлей не стал компактным')
    movingHUD.gui.Destroy()
    app.overlayMoving := false
    FileAppend 'OK: confirmed closure, OCR gaps, report switching, deduplication, restart and automatic totals`n', '*'
    batch := MassPunishments.Queue('/mute 12 30 Причина`n/kick 34 Причина`n/mute 12 30 Причина')
    if batch.Length != 3 || batch[2] != '/kick 34 Причина' || batch[1] != batch[3]
        throw Error('Потерян порядок готовых наказаний')
    for invalid in ['', '12, 34', '/mute {id} 30 Причина', '/kick;bad'] {
        rejected := false
        try MassPunishments.Queue(invalid)
        catch ValueError
            rejected := true
        if !rejected
            throw Error('Принята неверная массовая команда')
    }
    app.mass.input.Value := '/mute 12 30 Причина`n/kick 34 Причина'
    app.mass.Add()
    if app.mass.draft.Length != 2 || app.mass.list.GetCount() != 2
        throw Error('Не добавлены готовые команды в очередь')
    app.mass.list.Modify(1, 'Select Focus')
    app.mass.Remove()
    if app.mass.draft.Length != 1 || app.mass.draft[1] != '/kick 34 Причина'
        throw Error('Удалена неверная строка наказаний')
    app.mass.Start()
    if app.mass.running
        throw Error('Разрешён запуск вне игры')
    app.mass.Clear()
    if app.mass.draft.Length
        throw Error('Не очищена очередь')
    for invalid in ['0', '49', '60001', '-100', 'abc'] {
        rejected := false
        try Clicker.Interval(invalid)
        catch ValueError
            rejected := true
        if !rejected
            throw Error('Принят неверный интервал кликера')
    }
    if Clicker.Interval('50') != 50 || Clicker.Interval('60000') != 60000
        throw Error('Неверный интервал кликера')
    app.mass.keyField.Value := 'F23'
    app.mass.SaveKey()
    if app.mass.key != 'F23' || IniRead(app.ini, 'MassPunishments', 'Key') != 'F23'
        throw Error('Не сохранена клавиша массовой выдачи')
    app.clicker.keyField.Value := 'F23'
    app.clicker.SaveKey()
    if app.clicker.key = 'F23'
        throw Error('Допущен конфликт клавиш')
    app.mass.keyField.Value := ''
    app.mass.SaveKey()
    app.clicker.Start()
    if app.clicker.running || app.TriggerAllowed()
        throw Error('Кликер или триггеры работают вне игры')
    savedClickContext := app.context
    app.context := (*) => true
    Critical
    try {
        app.clicker.Start()
        if !app.clicker.running
            throw Error('Кликер не запущен в игровом контексте')
        app.context := (*) => false
        app.clicker.Tick()
        if app.clicker.running
            throw Error('Кликер продолжил работу после ухода из игры')
        app.clicker.Stop()
        if app.clicker.running
            throw Error('Кликер не остановлен')
    } finally {
        app.clicker.Stop()
        app.context := savedClickContext
        Critical 'Off'
    }
    app.search.Value := ''
    app.category.Choose(1)
    app.favoriteOnly := false
    app.Refresh()
    favoriteKey := app.rows[1].key
    app.list.Modify(1, 'Select Focus')
    app.ToggleFavorite()
    if !app.favorites.Has(favoriteKey)
        throw Error('Триггер не добавлен в избранное')
    app.ToggleFavoriteFilter()
    if app.rows.Length != 1 || app.rows[1].key != favoriteKey
        throw Error('Неверно работает фильтр избранного')
    app.Load()
    if !app.favorites.Has(favoriteKey)
        throw Error('Избранное не сохранилось после загрузки профиля')
    app.list.Modify(1, 'Select Focus')
    app.ToggleFavorite()
    if app.rows.Length != 0
        throw Error('Триггер не удалён из избранного')
    app.ToggleFavoriteFilter()
    app.rules.query.Value := '5.10 ОПП'
    app.rules.Search()
    app.rules.Read()
    if !InStr(app.rules.panel.browser.Document.body.innerText, '5.10')
        throw Error('Не открывается оформленный текст правила')
    app.rules.query.Value := 'Правила перехвата поставок'
    app.rules.Search()
    if app.rules.rows.Length != 1 || app.rules.rows[1].HasOwnProp('number')
        throw Error('Поиск названия раздела дублирует каждый пункт')
    app.rules.ClearQuery()
    app.rules.panel.browser.Document.parentWindow.execScript("document.title='rule:2'", 'JScript')
    Sleep 200
    if app.rules.currentRow != 2 || app.rules.selected != app.rules.rows[2].index
        throw Error('Не работает выбор раздела внутри нового просмотра')
    if !InStr(RulesPanel.Highlight('<span>слово</span>', 'слово'), '<span class="hit">слово</span>') || RulesPanel.Highlight('<span>текст</span>', 'span') != '<span>текст</span>'
        throw Error('Подсветка повредила разметку или не выделила текст')
    Sleep 150
    nav := app.rules.panel.browser.Document.getElementById('navigation')
    article := app.rules.panel.browser.Document.getElementById('reader')
    if nav.currentStyle.position != 'absolute' || article.currentStyle.position != 'absolute' || nav.offsetWidth <= 0 || article.offsetWidth <= 0 || nav.offsetWidth > article.offsetLeft
        throw Error('Колонки правил не разделены: навигация ' nav.offsetWidth ', текст ' article.offsetLeft '/' article.offsetWidth)
    if app.rules.panel.browser.Document.getElementById('p1').currentStyle.display != 'block'
        throw Error('Пункты правил склеены в одну строку')
    block := app.rules.panel.browser.Document.getElementById('p1')
    previousHtml := block.innerHTML
    sampleText := ''
    loop 30
        sampleText .= 'Текст для проверки переноса строки. '
    block.innerHTML := sampleText
    block.className := 'rule'
    normalHeight := block.offsetHeight, normalWidth := block.offsetWidth
    block.className := 'rule found'
    if block.offsetHeight != normalHeight || block.offsetWidth != normalWidth
        throw Error('Подсветка пункта меняет размеры и переносы текста')
    block.innerHTML := RulesPanel.Highlight(sampleText, 'Текст')
    if block.offsetHeight != normalHeight
        throw Error('Подсветка слова меняет высоту пункта')
    block.innerHTML := previousHtml
    app.rules.panel.browser.Document.getElementById('navigation').scrollTop := 100
    app.rules.Read()
    Sleep 150
    if app.rules.panel.browser.Document.getElementById('navigation').scrollTop < 80
        throw Error('Выбор раздела сбросил прокрутку навигации')
    app.rules.query.Value := '5.10'
    DllCall('SetFocus', 'ptr', app.rules.query.Hwnd)
    SendMessage 0xB1, 2, 2, app.rules.query
    app.rules.Search()
    Sleep 150
    if DllCall('GetFocus', 'ptr') != app.rules.query.Hwnd
        throw Error('Поиск потерял фокус после перерисовки')
    startCaret := Buffer(4), endCaret := Buffer(4)
    SendMessage 0xB0, startCaret.Ptr, endCaret.Ptr, app.rules.query
    if NumGet(startCaret, 0, 'uint') != 2 || NumGet(endCaret, 0, 'uint') != 2
        throw Error('Поиск переместил курсор после перерисовки')
    app.ToggleTriggerScope()
    if IniRead(app.ini, 'Input', 'TriggersEverywhere') != '1'
        throw Error('Не сохранена область триггеров')
    app.ToggleTriggerScope()
    app.clicker.ToggleScope()
    if !app.clicker.Allowed() || IniRead(app.ini, 'Clicker', 'Everywhere') != '1'
        throw Error('Кликер не включился для всех приложений')
    app.clicker.ToggleScope()
    app.updater.ToggleAutomatic()
    if IniRead(app.appIni, 'Updates', 'Automatic') != '0'
        throw Error('Автоматическое обновление не отключено')
    app.updater.ToggleAutomatic()
    for ruleBlock in Rules.Blocks(FileRead(Resources.Get('rules\8036.txt'), 'UTF-8')) {
        if ruleBlock.number = '2.7' {
            actualList := RuleReader.Format(ruleBlock.text)
            if !InStr(actualList, '<li>Оплата налогов</li>') || !InStr(actualList, '<li>Оплата заказов</li>') || !InStr(actualList, '<li>АФК</li>')
                throw Error('Список из пункта 2.7 не восстановлен')
        }
    }
    listHtml := RuleReader.Format('Положение об игровом имуществе:`nИгровой активностью не считается:`nОплата налогов`nОплата заказов`nАФК`nМинимальная активность в месяц - 30 часов.`nИсключение: решение ГА.')
    if !InStr(listHtml, '<ul class="rule-list">') || !InStr(listHtml, '<li>Оплата налогов</li>') || InStr(listHtml, 'section-heading">Оплата') || InStr(listHtml, 'section-heading">АФК')
        throw Error('Элементы списка превращены в заголовки')
    if !InStr(listHtml, 'section-heading">Положение об игровом имуществе:') || !InStr(listHtml, 'class="label"')
        throw Error('Потеряны заголовок или пояснение списка')
    if !InStr(listHtml, '</li></ul><span class="label">Исключение:</span>')
        throw Error('Исключение осталось внутри списка')
    if InStr(ReleaseNotes.Html('Изменения`n`n[Поддержка в Discord](https://discord.gg/HhEAgE3XGZ).'), 'Поддержка в Discord')
        throw Error('В описании обновления осталась подпись поддержки')
    headings := RuleReader.Format('1. Общее положение`n1.1 Текст пункта | WARN.`n2. Правила для государственных организаций')
    if !InStr(headings, '<h2 class="section-heading">1. Общее положение</h2>') || !InStr(headings, '<h2 class="section-heading">2. Правила для государственных организаций</h2>') || InStr(headings, '<h2 class="section-heading">1.1')
        throw Error('Заголовки разделов не выделены отдельно от пунктов')
    for title in ['Захват офиса LS News', 'Захват грузового поезда', 'Захват городской газовой компании', 'Методы расправы', 'Судебная власть', 'Green zone']
        if !RuleReader.IsHeading(title)
            throw Error('Пропущен ненумерованный подзаголовок: ' title)
    if RuleReader.IsHeading('Оружейные материалы - 3000')
        throw Error('Количество материалов ошибочно стало заголовком')
    if RuleReader.IsHeading('1. Ваш никнейм:')
        throw Error('Поле формы ошибочно оформлено как заголовок')
    formatted := RuleReader.Format('Правило | WARN. Исключение: текст`nПримечание: ещё текст')
    if !InStr(formatted, 'class="penalty"') || !InStr(formatted, 'class="label"')
        throw Error('Не выделяются наказания и пояснения')
    if InStr(RuleReader.Html({title: 'Тест', text: '1.1`nТекст'}, '', 'Сохранённая копия'), 'Сохранённая копия')
        throw Error('В тексте осталась служебная подпись')
    if InStr(RuleReader.Html({title: 'Тест', text: '1.1`n<script>alert(1)</script>'}, '', ''), '<script>')
        throw Error('HTML правил не экранирован')
    themeIni := app.rootDir '\theme-test.ini'
    IniWrite 'Синяя', themeIni, 'Appearance', 'Theme'
    IniWrite 'Arial', themeIni, 'Appearance', 'Font'
    IniWrite '120', themeIni, 'Appearance', 'Scale'
    Theme.Configure(themeIni)
    if Theme.MapColor('765DFF') != '397DD1' || Theme.family != 'Arial' || Theme.scale != 120
        throw Error('Не загружены тема, шрифт и размер')
    for themeName in Theme.palettes {
        IniWrite themeName, themeIni, 'Appearance', 'Theme'
        Theme.Configure(themeIni)
        sample := Gui()
        Theme.Window(sample)
        Theme.Panel(sample, 'x0 y0 w400 h160', '222224')
        testView := BinderView.Prototype.Clone()
        testView.window := sample
        testView.pages := Map('Тест', [])
        sampleLabel := testView.Label('Тест', 20, 20, 300, 'Проверка фона')
        sampleInput := testView.RoundedInput('Тест', 20, 70, 300, 40, 'Текст')
        Theme.Dark(sampleInput)
        Theme.Opt(sampleInput, 'Background252527')
        for test in [[sampleLabel, 0x138, '222224'], [sampleInput, 0x133, '252527']] {
            dc := DllCall('GetDC', 'ptr', test[1].Hwnd, 'ptr')
            DllCall('SendMessageW', 'ptr', sample.Hwnd, 'uint', test[2], 'uptr', dc, 'ptr', test[1].Hwnd, 'ptr')
            actual := DllCall('GetBkColor', 'ptr', dc, 'uint')
            DllCall('ReleaseDC', 'ptr', test[1].Hwnd, 'ptr', dc)
            if actual != Theme.Color(test[3])
                throw Error('Неверный фон элемента в теме ' themeName)
        }
        sample.Destroy()
    }
    Theme.Configure(app.appIni)
    app.appearance.Reset()
    if app.appearance.scaleField.Value != 100 || app.appearance.opacity.Value != 100
        throw Error('Не сбрасывается оформление')
    app.appearance.opacity.Value := 35
    app.appearance.UpdateOpacity()
    Sleep 400
    if IniRead(app.ini, 'Overlay', 'Opacity') != '35' || app.appearance.opacityValue.Text != '35%'
        throw Error('Прозрачность не сохранилась после движения ползунка')
    opacityHUD := ReportOverlay(app, 40, 60)
    if !DllCall('GetLayeredWindowAttributes', 'ptr', opacityHUD.gui.Hwnd, 'uint*', &colorKey := 0, 'uchar*', &alpha := 0, 'uint*', &layerFlags := 0) || alpha != 89 || layerFlags != 3
        throw Error('Не применяется прозрачность счётчика')
    opacityHUD.gui.Destroy()
    app.appearance.opacity.Value := 100
    app.appearance.UpdateOpacity()
    if app.rules.catalog.Length != 18
        throw Error('Не все разделы правил добавлены')
    app.rules.catalog[1].text := '1.1 Проверочный текст`n`n2.2 Другой пункт'
    app.rules.query.Value := '2.2 пункт'
    app.rules.Search()
    if app.rules.rows.Length != 1 || app.rules.rows[1].index != 1
        throw Error('Не работает поиск по нескольким словам и номеру правила')
    app.rules.query.Value := '2.2 ОПП'
    app.rules.Search()
    if app.rules.rows.Length != 1
        throw Error('Не работает поиск в формате номер и сокращение')
    if !InStr(app.rules.panel.browser.Document.body.innerText, 'Основные правила проекта')
        throw Error('В результате поиска нет полного названия раздела')
    if Rules.Matches('5.100 ОПП', '5.10 ОПП')
        throw Error('Номер правила совпадает частично')
    app.rules.query.Value := 'нет_такого_слова'
    app.rules.Search()
    if app.rules.rows.Length
        throw Error('Неверный результат поиска правил')
    app.rules.query.Value := ''
    app.rules.Load()
    app.rules.Search()
    CheckClick(app.ButtonHeaderRules)
    if app.currentPage != 'Правила'
        throw Error('Не открывается раздел правил из верхней кнопки')
    if Theme.MapColor('1D1D1F') = '1D1D1F' || Theme.MapColor('303033') = '303033'
        throw Error('Тема не меняет фон приложения и кнопки')
    if Updater.Compare('0.12.0', '0.11.9') != 1 || Updater.Compare('0.9.0', '0.10.0') != -1 || Updater.Compare('1.0.0', '1.0.0') != 0
        throw Error('Неверное сравнение версий')
    rejected := false
    try Updater.Compare('latest', '0.12.0')
    catch ValueError
        rejected := true
    if !rejected
        throw Error('Принята некорректная версия')
    app.updater.folder := app.rootDir '\update-test'
    DirCreate app.updater.folder
    FileAppend 'Описание обновления', app.updater.folder '\notes.txt', 'UTF-8'
    IniWrite 'ready', app.updater.folder '\state.ini', 'State', 'Result'
    IniWrite 'v0.17.0', app.updater.folder '\state.ini', 'State', 'Tag'
    app.updater.Poll()
    if app.updater.tag != 'v0.17.0' || !app.updater.downloadButton.Enabled || app.updater.notes.Value != 'Описание обновления'
        throw Error('Не показана доступная новая версия')
    if !app.updater.HasOwnProp('banner') || app.updater.busy
        throw Error('Не показано уведомление об обновлении')
    formattedNotes := ReleaseNotes.Html('## Изменения`n`n**Исправлено** в ' Chr(96) 'Binder.ahk' Chr(96) '`n`n[Поддержка в Discord](https://discord.gg/HhEAgE3XGZ).')
    if !InStr(formattedNotes, '<h3>Изменения</h3>') || !InStr(formattedNotes, '<code>Binder.ahk</code>') || InStr(formattedNotes, '[Поддержка')
        throw Error('Описание релиза не отформатировано')
    app.updater.CloseNotice()
    if app.updater.HasOwnProp('banner') || app.updater.busy
        throw Error('Отложенное обновление запущено без нажатия')
    IniWrite 'v0.16.3', app.updater.folder '\state.ini', 'State', 'Tag'
    app.updater.Poll()
    if app.updater.tag != '' || app.updater.downloadButton.Enabled
        throw Error('Предложена повторная загрузка текущей версии')
    IniWrite 'error', app.updater.folder '\state.ini', 'State', 'Result'
    IniWrite 'Нет сети', app.updater.folder '\state.ini', 'State', 'Message'
    app.updater.Poll()
    if !InStr(app.updater.status.Text, 'Нет сети') || app.updater.busy
        throw Error('Не обработана ошибка обновления')
    for invalid in ['0', '0.49', '61', '-1', 'abc', '1e2'] {
        rejected := false
        try MassPunishments.Interval(invalid)
        catch ValueError
            rejected := true
        if !rejected
            throw Error('Принята неверная пауза массовой выдачи')
    }
    if MassPunishments.Interval('0,5') != 500 || MassPunishments.Interval('2.25') != 2250
        throw Error('Неверная пауза между командами')
    app.mass.input.Value := '/mute 12 30 Причина`n/kick 34 Причина`n/eventoff'
    app.mass.Add()
    app.mass.intervalField.Value := '2,5'
    oldContext := app.context
    captured := []
    app.mass.DefineProp('SendCommand', {Call: CaptureMassCommand})
    app.context := (*) => true
    Critical
    try {
        app.mass.Start()
        SetTimer app.mass.tickCallback, 0
        if !app.mass.running || app.mass.interval != 2500 || app.mass.input.Enabled
            throw Error('Очередь не запущена с выбранной паузой')
        app.mass.Tick()
        SetTimer app.mass.tickCallback, 0
        if app.mass.running || app.mass.completed != 1 || captured.Length != 1
            throw Error('Остановка потеряла текущую команду')
        savedMass := MassPunishments(app)
        if savedMass.completed != 1 || savedMass.draft.Length != 3 || savedMass.draft[2] != '/kick 34 Причина'
            throw Error('Список или позиция выдачи не сохранились')
        app.mass.Start()
        SetTimer app.mass.tickCallback, 0
        app.mass.Tick()
        SetTimer app.mass.tickCallback, 0
        if captured.Length != 2 || captured[2] != '/kick 34 Причина'
            throw Error('При продолжении повторно отправлена первая команда')
        app.mass.Tick()
        if app.mass.running || app.mass.completed != 3 || captured[3] != '/eventoff' || !app.mass.input.Enabled
            throw Error('Не завершена очередь готовых команд')
        app.mass.Start()
        if app.mass.running
            throw Error('Завершённая очередь запущена повторно')
    } finally {
        app.mass.FinishStop()
        app.mass.DeleteProp('SendCommand')
        app.context := oldContext
        Critical 'Off'
    }
    app.mass.Clear()
    app.entry.extra := '/gm`n/setweatherlocal extrasunny`n/togglesnow 0'
    app.entry.EditExtra()
    app.entry.extraEditor.save.Call()
    reloadedExtra := EntryCommands(app)
    if reloadedExtra.extra != app.entry.extra || EntryCommands.ExtraQueue(reloadedExtra.extra).Length != 3
        throw Error('Свои команды при входе не сохранились')
    combined := app.entry.Queue(), gmCount := 0
    for command in combined
        if command = '/gm'
            gmCount += 1
    if gmCount != 1
        throw Error('Дублируется команда из своего списка и основных настроек')
    app.clicker.ChooseMode('hold')
    if Clicker(app).mode != 'hold'
        throw Error('Не сохранился режим удержания кликера')
    app.clicker.ChooseMode('toggle')
    FileAppend 'OK: saved mass queue, stop after current command, resume without duplicates, custom entry commands, game-only clicker and triggers`n', '*'
    FileAppend 'OK: mass commands, duplicates, invalid input, frozen queue and cancellation`n', '*'
    for factor in [1, 1.25, 1.5, 2] {
        fixture := Gui('-Caption +Border')
        Theme.Window(fixture)
        dpi := A_ScreenDPI / 96
        edge := fixture.AddButton('x' Round(1140 * factor / dpi) ' y' Round(710 * factor / dpi) ' w' Round(30 * factor / dpi) ' h' Round(25 * factor / dpi) ' Hidden', 'OK')
        viewport := AppViewport(fixture, 1180 * factor / dpi, 746 * factor / dpi)
        try {
            viewport.Show({left: -800, top: 0, right: 0, bottom: 600}, true)
            outer := Buffer(16)
            DllCall('GetWindowRect', 'ptr', fixture.Hwnd, 'ptr', outer)
            if NumGet(outer, 0, 'int') < -800 || NumGet(outer, 8, 'int') > 0 || NumGet(outer, 4, 'int') < 0 || NumGet(outer, 12, 'int') > 600
                throw Error('Окно не помещается в рабочую область при масштабе ' factor)
            if viewport.maxX <= 0 || viewport.maxY <= 0
                throw Error('Нет прокрутки на небольшом экране')
            SendMessage 0x20A, (65536 - 120) << 16, 0, fixture
            if viewport.y <= 0
                throw Error('Не работает колесо главного окна')
            SendMessage 0x115, 7, 0, fixture
            SendMessage 0x114, 7, 0, fixture
            edge.Visible := true
            rect := Buffer(16)
            DllCall('GetWindowRect', 'ptr', edge.Hwnd, 'ptr', rect)
            DllCall('MapWindowPoints', 'ptr', 0, 'ptr', fixture.Hwnd, 'ptr', rect, 'uint', 2)
            if NumGet(rect, 0, 'int') < 0 || NumGet(rect, 4, 'int') < 0 || NumGet(rect, 8, 'int') > viewport.width || NumGet(rect, 12, 'int') > viewport.height
                throw Error('Нижняя правая кнопка недоступна после прокрутки при масштабе ' factor)
            viewport.SetOffset(0, 0)
            region := DllCall('CreateRectRgn', 'int', 0, 'int', 0, 'int', 0, 'int', 0, 'ptr')
            clipped := DllCall('GetWindowRgn', 'ptr', fixture.Hwnd, 'ptr', region, 'int')
            DllCall('DeleteObject', 'ptr', region)
            if clipped
                throw Error('Окно обрезано пользовательской областью')
        } finally {
            viewport.Dispose()
            fixture.Destroy()
        }
    }
    workArea := app.viewport.WorkArea()
    MonitorGetWorkArea(MonitorGetPrimary(), &primaryLeft, &primaryTop, &primaryRight, &primaryBottom)
    if workArea.left != primaryLeft || workArea.right != primaryRight || workArea.top != primaryTop || workArea.bottom != primaryBottom
        throw Error('Для запуска выбран не основной монитор')
    rect := Buffer(16)
    DllCall('GetWindowRect', 'ptr', app.guideScroll.viewport.Hwnd, 'ptr', rect)
    DllCall('MapWindowPoints', 'ptr', 0, 'ptr', app.window.Hwnd, 'ptr', rect, 'uint', 2)
    if Abs(NumGet(rect, 0, 'int') - Round(app.guideScroll.x * A_ScreenDPI / 96)) > 1 || Abs(NumGet(rect, 4, 'int') - Round(app.guideScroll.y * A_ScreenDPI / 96)) > 1
        throw Error('Прокручиваемая страница смещена относительно родителя')
    oldFamily := Theme.family, oldScale := Theme.scale
    for family in ['Segoe UI', 'Arial', 'Tahoma', 'Verdana', 'Consolas'] {
        for scale in [85, 100, 120] {
            Theme.family := family, Theme.scale := scale
            sample := Gui()
            heading := sample.AddText('x0 y0 w175 h34 +0x20C', 'Binder by Hatiksu')
            Theme.FitBrand(heading)
            if !Theme.TextFits(heading)
                throw Error('Не помещается название со шрифтом ' family ' ' scale)
            sample.Destroy()
        }
    }
    Theme.family := oldFamily, Theme.scale := oldScale
    app.clicker.intervalField.Value := '750'
    app.clicker.SaveKey()
    if IniRead(app.ini, 'Clicker', 'Interval') != '750' || app.clicker.running
        throw Error('Интервал кликера не сохранён без запуска')
    supervisor := {}
    ObjSetBase(supervisor, ReportCounter.Prototype)
    supervisor.app := app
    supervisor.pid := 123
    supervisor.lastStamp := 123
    supervisor.workerHandle := DllCall('CreateEventW', 'ptr', 0, 'int', true, 'int', true, 'ptr', 0, 'ptr')
    if supervisor.WorkerReady() || supervisor.HasOwnProp('pid') || supervisor.workerHandle || supervisor.lastStamp
        throw Error('Не обработано завершение процесса распознавания')
    supervisor.nextStart := A_TickCount - 1
    if !supervisor.WorkerReady()
        throw Error('Перезапуск распознавания заблокирован навсегда')
    reportPath := app.reportIni
    beforeCritical := A_IsCritical
    app.reportIni := app.dir '\missing-directory\reports.ini'
    try app.AdjustReports(1)
    catch OSError {
    }
    finally app.reportIni := reportPath
    if A_IsCritical != beforeCritical
        throw Error('После ошибки сохранения заблокирована обработка событий')
    app.ShowPage('Триггеры')
    app.context := originalGameContext
    app.search.Value := '/hatiksu_test'
    app.category.Choose(1)
    app.favoriteOnly := false
    app.Refresh()
    app.favorites['/hatiksu_test'] := true
    app.SaveFavorites()
    app.list.Modify(1, 'Select Focus')
    SetTimer ConfirmRemoval, -80
    app.DeleteTrigger()
    app.Load()
    if app.favorites.Has('/hatiksu_test')
        throw Error('Удалённый триггер остался в избранном после загрузки')
    FileAppend 'OK: window bounds and accessible controls at 100%, 125%, 150%, 200%; horizontal and vertical scrolling`n', '*'
    FileAppend 'OK: native button events, pages, Change Log, dark lists, categories, key capture, reports, overlays, settings`n', '*'
    ExitApp
    CaptureMassCommand(owner, command, serial) {
        captured.Push(command)
        if captured.Length = 1
            owner.Stop()
        return true
    }
    ConfirmRemoval() {
        CheckClick(DarkDialog.last.buttons[1])
    }
    FillPrompt() {
        DarkDialog.last.input.Value := 'Проверка'
        CheckClick(DarkDialog.last.buttons[1])
    }
    ChooseTestFile() {
        DarkDialog.last.filename.Value := Resources.Get('configs\male.txt')
        CheckClick(DarkDialog.last.buttons[1])
    }
    ChooseEMS() {
        DarkDialog.last.list.Modify(1, '-Select')
        DarkDialog.last.list.Modify(2, 'Select Focus')
        CheckClick(DarkDialog.last.buttons[1])
    }
}

CheckClick(control) {
    SendMessage 0xF5, 0, 0, control
    Sleep 80
}

CheckClickText(app, page, label) {
    for control in app.pages[page] {
        if control.Type = 'Button' && control.Text = label {
            CheckClick(control)
            return
        }
    }
    throw Error('Не найдена кнопка: ' label)
}
if A_Args.Length && A_Args[1] = '--check'
    RunChecks()
Theme.Configure(Resources.AppDir '\data\app.ini')
launchScreen := StartupScreen('Запускаю биндер', 'Загружаю профиль и настройки')
try rootBinder := Binder()
finally launchScreen.Close()
if A_Args.Length && A_Args[1] = '--rules'
    rootBinder.rules.Open()
if A_Args.Length && A_Args[1] = '--profile-ui' {
    uiProfilePoll := WaitForProfileWindow.Bind(rootBinder)
    SetTimer uiProfilePoll, 100
}

WaitForProfileWindow(app) {
    global uiProfilePoll
    if !DllCall('IsWindowVisible', 'ptr', app.window.Hwnd)
        return
    SetTimer uiProfilePoll, 0
    RunNavigationProfile(app)
}

RunNavigationProfile(app) {
    NavigationProfile(app)
}

class NavigationProfile {
    __New(app) {
        this.app := app
        label := A_Args.Length >= 2 ? A_Args[2] : 'navigation'
        DirCreate Resources.AppDir '\work'
        this.path := Resources.AppDir '\work\ui-profile-' RegExReplace(label, '[^a-zA-Z0-9_-]') '.txt'
        if FileExist(this.path)
            FileDelete this.path
        this.names := ['Триггеры', 'Основное', 'Триггеры', 'Бинды клавиш', 'Триггеры', 'Репорты', 'Триггеры', 'Настройки', 'Основное']
        this.index := 0
        this.pending := ''
        this.completed := A_TickCount
        this.receive := this.Complete.Bind(this)
        for name, button in app.nav
            button.OnEvent('Click', this.receive)
        this.timerCallback := this.Tick.Bind(this)
        SetTimer this.timerCallback, 20
    }

    Tick() {
        if this.pending != '' {
            if A_TickCount - this.started > 3000 {
                FileAppend 'TIMEOUT ' this.pending '`n', this.path, 'UTF-8'
                this.Stop()
            }
            return
        }
        if A_TickCount - this.completed < 150
            return
        this.index += 1
        if this.index > this.names.Length * 3 {
            FileAppend 'DONE`n', this.path, 'UTF-8'
            this.Stop()
            return
        }
        this.pending := this.names[Mod(this.index - 1, this.names.Length) + 1]
        this.started := A_TickCount
        PostMessage 0xF5, 0, 0, this.app.nav[this.pending]
    }

    Complete(control, *) {
        if this.pending = '' || control.Hwnd != this.app.nav[this.pending].Hwnd
            return
        if this.app.currentPage != this.pending {
            FileAppend 'WRONG PAGE ' this.pending '`n', this.path, 'UTF-8'
            this.Stop()
            return
        }
        DllCall('RedrawWindow', 'ptr', this.app.window.Hwnd, 'ptr', 0, 'ptr', 0, 'uint', 0x185)
        this.completed := A_TickCount
        FileAppend (this.completed - this.started) ' ms ' this.pending '`n', this.path, 'UTF-8'
        this.pending := ''
    }

    Stop() {
        SetTimer this.timerCallback, 0
        for name, button in this.app.nav
            button.OnEvent('Click', this.receive, 0)
    }
}
