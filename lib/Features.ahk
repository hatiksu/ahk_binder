class BinderFeatures {
    static checkRun := A_TickCount
    static factionIDs := Map('LSPD', 1, 'EMS', 2, 'LSCSD', 3, 'SANG', 4, 'GOV', 5, 'WN', 6, 'FIB', 7, 'BALLAS', 8, 'VAGOS', 9, 'FAM', 10, 'BLOODS', 11, 'MARA', 12)

    GetFactionID(name := '') {
        return BinderFeatures.factionIDs.Get(name = '' ? this.faction : name, '')
    }

    InitProfile() {
        this.rootDir := Resources.AppDir '\data'
        if A_Args.Length && A_Args[1] = '--check'
            this.rootDir := Resources.AppDir '\work\check-data-' DllCall('GetCurrentProcessId', 'uint') '-' BinderFeatures.checkRun
        DirCreate this.rootDir
        this.appIni := this.rootDir '\app.ini'
        this.profile := IniRead(this.appIni, 'Profiles', 'Current', 'Основной')
        if !RegExMatch(this.profile, '^[\p{L}\p{N}_ -]{1,32}$')
            this.profile := 'Основной'
        this.dir := this.profile = 'Основной' ? this.rootDir : this.rootDir '\profiles\' this.profile
        DirCreate this.dir
        this.ini := this.dir '\settings.ini'
        this.faction := IniRead(this.ini, 'General', 'Faction', 'Все')
        if this.faction != 'Все' && !BinderFeatures.factionIDs.Has(this.faction)
            this.faction := 'Все'
        this.esp := IniRead(this.ini, 'General', 'ESP', '3')
        this.overlayWindows := []
        this.overlayKeys := []
        this.overlayMoving := false
        this.reportIni := this.dir '\reports.ini'
        this.reportDays := Map()
        if FileExist(this.reportIni) {
            try {
                for line in StrSplit(IniRead(this.reportIni, 'Daily'), '`n', '`r') {
                    if RegExMatch(line, '^(\d{8})=(-?\d+)$', &record)
                        this.reportDays[record[1]] := Integer(record[2])
                }
            }
        }
        ReportCounter.Load(this)
        this.lastDate := FormatTime(this.ReportNow(), 'yyyyMMdd')
        this.statsSignature := ''
        this.statsPaints := 0
        this.overlayBuilds := 0
        this.overlayIni := this.dir '\overlays.ini'
        this.overlayEnabled := IniRead(this.ini, 'Overlay', 'Enabled', '0') = '1'
        this.overlayStyle := IniRead(this.ini, 'Overlay', 'Style', 'compact')
        legacyNorm := IniRead(this.ini, 'Reports', 'Norm', '20')
        this.normWeekday := Max(1, Integer(IniRead(this.ini, 'Reports', 'WeekdayNorm', legacyNorm)))
        this.normWeekend := Max(1, Integer(IniRead(this.ini, 'Reports', 'WeekendNorm', legacyNorm)))
        this.customOverlays := []
        count := Integer(IniRead(this.overlayIni, 'General', 'Count', '0'))
        loop Min(count, 100) {
            section := 'Overlay' A_Index
            this.customOverlays.Push({name: IniRead(this.overlayIni, section, 'Name', 'Оверлей'),
                text: IniRead(this.overlayIni, section, 'Text', ''),
                image: IniRead(this.overlayIni, section, 'Image', ''),
                key: IniRead(this.overlayIni, section, 'Key', ''),
                enabled: IniRead(this.overlayIni, section, 'Enabled', '1') = '1',
                x: IniRead(this.overlayIni, section, 'X', '60'), y: IniRead(this.overlayIni, section, 'Y', '180')})
        }
    }

    ProfileMenu(*) {
        choices := ['Основной']
        if DirExist(this.rootDir '\profiles') {
            loop files this.rootDir '\profiles\*', 'D' {
                if RegExMatch(A_LoopFileName, '^[\p{L}\p{N}_ -]{1,32}$')
                    choices.Push(A_LoopFileName)
            }
        }
        choices.Push('Шаблон: Ивентер', 'Шаблон: Тестер', 'Шаблон: Пиарщик')
        choices.Push('+ Новый профиль')
        selected := DarkDialog.Choice('Профили', choices, this.profile)
        if InStr(selected, 'Шаблон: ') = 1 {
            this.CreateRoleProfile(SubStr(selected, 9))
            return
        }
        if selected = '+ Новый профиль'
            this.NewProfile()
        else if selected != ''
            this.SwitchProfile(selected)
    }

    UpgradeStandard() {
        if IniRead(this.ini, 'Templates', 'RestoredFull', '') = '1'
            return
        for gender in ['male', 'female'] {
            path := this.dir '\' gender '.txt'
            current := FileRead(path, 'UTF-8')
            shortened := this.Parse(FileRead(Resources.Get('configs\standard-' gender '.txt'), 'UTF-8'))
            stock := Map(), custom := Map(), additions := []
            stock.CaseSense := false
            custom.CaseSense := false
            for item in shortened.entries
                stock[item.key] := item
            parsed := this.Parse(current)
            matches := 0
            for item in parsed.entries {
                if stock.Has(item.key) && stock[item.key].text == item.text && stock[item.key].options == item.options
                    matches += 1
                else {
                    custom[item.key] := true
                    additions.Push('; ' item.category '`n:' item.options ':' item.key '::' item.text)
                }
            }
            if !FileExist(path '.before-standard.txt') && (matches < 400 || parsed.entries.Length >= 1000 || IniRead(this.ini, 'Templates', 'Standard', '') != '1')
                continue
            original := FileRead(FileExist(path '.before-standard.txt') ? path '.before-standard.txt' : Resources.Get('configs\' gender '.txt'), 'UTF-8')
            output := ''
            for line in StrSplit(StrReplace(original, '`r'), '`n') {
                if RegExMatch(line, '^:[^:]*:([^:]+)::', &m) && custom.Has(m[1])
                    continue
                output .= line '`n'
            }
            for line in additions
                output .= line '`n'
            this.Write(path '.before-restore.txt', current)
            this.Write(path, output)
        }
        IniWrite '1', this.ini, 'Templates', 'RestoredFull'
    }

    CreateRoleProfile(role) {
        if !InStr('|Ивентер|Тестер|Пиарщик|', '|' role '|')
            return
        target := this.rootDir '\profiles\' role
        if !DirExist(target) {
            DirCreate target
            common := '; Ответы / Помощь`n:?:.помощь::Приветствую! Сейчас помогу.`n:?:.уточни::Расскажите, пожалуйста, что произошло и какая помощь нужна.`n'
            texts := Map('Ивентер', '; Ивенты / Участие`n:?:.старт::Мероприятие скоро начнётся. Пожалуйста, дождитесь объявления старта.`n:?:.правилаивента::Перед началом ознакомьтесь с правилами мероприятия. Если есть вопросы, задайте их организатору.`n:?:.спасибоивент::Спасибо за участие! Будем рады видеть вас на следующих мероприятиях.`n',
                'Тестер', '; Тестирование / Ошибки`n:?:.шаги::Опишите, пожалуйста, шаги для повторения ошибки и приложите видео. Спасибо за помощь!`n:?:.проверим::Спасибо за информацию! Проверим, удаётся ли повторить эту ситуацию.`n:?:.детали::Уточните, пожалуйста, сервер, время ошибки и что вы ожидали увидеть.`n',
                'Пиарщик', '; Сообщество / Информация`n:?:.вики::Подробную информацию можно найти в официальной Wiki: https://wiki.majestic-rp.ru/ru`n:?:.новости::Новости проекта: https://t.me/majestic_gta5. Приятной игры!`n:?:.дспроект::Официальный Discord проекта: https://discord.gg/majestic`n')
            for gender in ['male', 'female']
                this.Write(target '\' gender '.txt', common texts[role])
            answers := Map('Ивентер', 'Спасибо за участие! Ждём вас на следующих мероприятиях.', 'Тестер', 'Опишите, пожалуйста, шаги для повторения ошибки.', 'Пиарщик', 'Новости проекта: https://t.me/majestic_gta5')
            this.Write(target '\binds.txt', '!4`tПриветствую! Сейчас помогу.`tinsert`n!5`t' answers[role] '`tinsert')
        }
        this.SwitchProfile(role)
    }

    QuickLinks(*) {
        g := DarkDialog.Window('Быстрые ссылки', 700)
        links := [['Majestic Wiki', 'https://wiki.majestic-rp.ru/ru'], ['Личный кабинет', 'https://id.majestic-rp.ru/?project=majestic'], ['Discord проекта', 'https://discord.gg/majestic'], ['Telegram проекта', 'https://t.me/majestic_gta5']]
        for index, link in links {
            y := 80 + (index - 1) * 90
            Theme.Add(g, 'Text', 'x24 y' y ' w450 h24 BackgroundTrans', link[1])
            Theme.Add(g, 'Text', 'x24 y' (y + 28) ' w450 h30 BackgroundTrans', link[2])
            button := Theme.Button(g, 'x510 y' y ' w160 h38', 'Копировать')
            button.OnEvent('Click', CopyLink.Bind(link[2], button))
        }
        g.Show('w700 h470')
        CopyLink(url, button, *) {
            A_Clipboard := url
            button.Text := 'Скопировано'
        }
    }

    ReportNow(utc := '') {
        utc := utc = '' ? A_NowUTC : utc
        offset := Integer(IniRead(this.ini, 'Reports', 'UTCOffset', '180'))
        reset := Integer(IniRead(this.ini, 'Reports', 'ResetMinute', '0'))
        return DateAdd(utc, offset - reset, 'Minutes')
    }

    ReportClock(*) {
        zones := ['00:00 МСК']
        loop 27
            zones.Push('UTC' (A_Index - 13 >= 0 ? '+' : '') (A_Index - 13))
        zone := DarkDialog.Choice('Часовой пояс сброса', zones, '00:00 МСК')
        if zone = ''
            return
        offset := zone = '00:00 МСК' ? 180 : Integer(SubStr(zone, 4)) * 60
        minute := 0
        if zone != '00:00 МСК' {
            result := DarkDialog.Prompt('Время сброса в выбранном часовом поясе: ЧЧ:ММ', 'Сброс счётчика', 'w450 h150', '00:00')
            if result.Result != 'OK'
                return
            if !RegExMatch(result.Value, '^([01]\d|2[0-3]):([0-5]\d)$', &m) {
                DarkDialog.Message 'Укажи время в формате ЧЧ:ММ.'
                return
            }
            minute := Integer(m[1]) * 60 + Integer(m[2])
        }
        IniWrite offset, this.ini, 'Reports', 'UTCOffset'
        IniWrite minute, this.ini, 'Reports', 'ResetMinute'
        this.statsSignature := ''
        this.UpdateStats()
        this.UpdateOverlayText()
        this.Notify('Время сброса сохранено. История предыдущих дней сохранена.')
    }

    NewProfile() {
        result := DarkDialog.Prompt('Название профиля: до 32 букв, цифр, пробелов или дефисов.', 'Новый профиль', 'w430 h140')
        if result.Result != 'OK'
            return
        name := Trim(result.Value)
        if !RegExMatch(name, '^[\p{L}\p{N}_ -]{1,32}$') {
            DarkDialog.Message 'В названии допустимы буквы, цифры, пробелы, _ и -.'
            return
        }
        this.SwitchProfile(name)
    }

    SwitchProfile(name, *) {
        if name = this.profile
            return
        this.SaveOverlayPositions()
        IniWrite name, this.appIni, 'Profiles', 'Current'
        Reload
    }

    SetFaction(name, *) {
        if name = 'Все' {
            this.ChooseExtraFaction()
            return
        }
        this.faction := name
        IniWrite name, this.ini, 'General', 'Faction'
        if this.HasOwnProp('entry')
            this.entry.Refresh()
    }

    IsExtraFaction(name) {
        return InStr('|GOV|EMS|WN|BALLAS|VAGOS|FAM|BLOODS|MARA|', '|' name '|') != 0
    }

    ChooseExtraFaction() {
        current := this.IsExtraFaction(this.faction) ? this.faction : 'GOV'
        selected := DarkDialog.Choice('Остальные фракции', ['GOV', 'EMS', 'WN', 'BALLAS', 'VAGOS', 'FAM', 'BLOODS', 'MARA'], current)
        if selected != ''
            this.SetFaction(selected)
    }

    ChooseGameWindow(*) {
        choices := [], handles := []
        for hwnd in WinGetList() {
            try {
                title := WinGetTitle(hwnd)
                if title = '' || WinGetPID(hwnd) = DllCall('GetCurrentProcessId', 'uint') || (WinGetExStyle(hwnd) & 0x80)
                    continue
                choices.Push(title ' (' (choices.Length + 1) ')')
                handles.Push(hwnd)
            }
        }
        selected := DarkDialog.Choice('Выбери окно игры', choices)
        if selected = ''
            return
        for index, label in choices {
            if label = selected {
                if !DllCall('IsWindow', 'ptr', handles[index]) {
                    this.Notify('Окно уже закрыто. Открой список заново.')
                    return
                }
                this.gameWindow.Use(handles[index])
                break
            }
        }
        this.UpdateGameStatus()
    }

    AutoGameWindow(*) {
        this.gameWindow.Use()
        this.UpdateGameStatus()
    }

    UpdateGameStatus() {
        hwnd := this.gameWindow.Refresh()
        if !this.HasOwnProp('gameStatus')
            return
        try text := hwnd ? 'Окно игры: ' WinGetTitle(hwnd) : 'Ожидаю окно игры'
        catch TargetError
            text := 'Ожидаю окно игры'
        text .= this.gameWindow.mode = 'auto' ? ' (автоматически)' : ' (выбрано вручную)'
        if this.HasOwnProp('gameStatus') && this.gameStatus.Text != text
            this.gameStatus.Text := text
    }

    SetESP(number, *) {
        this.esp := number
        IniWrite number, this.ini, 'General', 'ESP'
        if this.HasOwnProp('entry')
            this.entry.Refresh()
    }

    SetGender(gender, *) {
        if this.gender = gender
            return
        this.gender := gender
        IniWrite gender, this.ini, 'General', 'Gender'
        this.Load()
        this.Activate()
        this.Refresh()
        for label, button in this.genderButtons
            Theme.Select(button, label = gender)
    }

    SaveVariable(name, field, *) {
        IniWrite field.Value, this.ini, 'Variables', name
        this.UpdateOverlayText()
    }

    PersistPreferences(*) {
        IniWrite this.faction, this.ini, 'General', 'Faction'
        IniWrite this.esp, this.ini, 'General', 'ESP'
        IniWrite this.gender, this.ini, 'General', 'Gender'
        for name, field in this.variables
            IniWrite field.Value, this.ini, 'Variables', name
        this.SaveOverlayPositions()
    }

    ReportCounts(now := '') {
        if now = ''
            now := this.ReportNow()
        today := FormatTime(now, 'yyyyMMdd')
        day := this.reportDays.Get(today, 0)
        week := 0
        days := Mod(Integer(FormatTime(now, 'WDay')) + 5, 7)
        loop days + 1 {
            date := FormatTime(DateAdd(now, -(A_Index - 1), 'Days'), 'yyyyMMdd')
            week += this.reportDays.Get(date, 0)
        }
        return {day: day, week: week}
    }

    AdjustReports(delta, *) {
        previousCritical := A_IsCritical
        Critical 'On'
        try {
            today := FormatTime(this.ReportNow(), 'yyyyMMdd')
            count := Max(0, this.reportDays.Get(today, 0) + delta)
            offset := count - this.autoDays.Get(today, 0)
            IniWrite offset, this.reportIni, 'Daily', today
            this.reportDays[today] := count
        } finally
            Critical previousCritical
        this.UpdateStats()
        this.UpdateOverlayText()
    }

    SaveNorm(*) {
        for field in [this.weekdayNormField, this.weekendNormField] {
            if !RegExMatch(field.Value, '^\d{1,5}$') || Integer(field.Value) < 1 {
                DarkDialog.Message('Укажи обе нормы: целые числа от 1 до 99999.', 'Норма репортов')
                return
            }
        }
        this.normWeekday := Integer(this.weekdayNormField.Value)
        this.normWeekend := Integer(this.weekendNormField.Value)
        IniWrite this.normWeekday, this.ini, 'Reports', 'WeekdayNorm'
        IniWrite this.normWeekend, this.ini, 'Reports', 'WeekendNorm'
        this.UpdateStats()
        this.UpdateOverlayText()
        this.Notify('Нормы для будней и выходных сохранены')
    }

    NormForDay(date := '') {
        if date = ''
            date := this.ReportNow()
        day := Integer(FormatTime(date, 'WDay'))
        return day = 1 || day = 7 ? this.normWeekend : this.normWeekday
    }

    norm {
        get => this.NormForDay()
    }

    UpdateStats(*) {
        stats := this.ReportCounts()
        signature := FormatTime(this.ReportNow(), 'yyyyMMdd') '|' stats.day '|' stats.week '|' this.norm '|' this.config.entries.Length
        if this.statsSignature = signature
            return
        this.statsSignature := signature
        this.statsPaints += 1
        this.triggerStat.Text := this.config.entries.Length
        this.todayStat.Text := stats.day
        this.weekStat.Text := stats.week
        this.reportToday.Text := stats.day ' / ' this.norm
        this.reportWeek.Text := stats.week
        this.reportProgress.Value := Min(100, Round(stats.day / this.norm * 100))
        weekend := FormatTime(this.ReportNow(), 'WDay') = '1' || FormatTime(this.ReportNow(), 'WDay') = '7'
        this.reportHint.Text := 'Выполнено ' Round(stats.day / this.norm * 100) '% · ' (weekend ? 'Норма выходного дня' : 'Норма буднего дня') ': ' this.norm
        loop 14 {
            date := DateAdd(this.ReportNow(), -(A_Index - 1), 'Days')
            key := FormatTime(date, 'yyyyMMdd')
            tile := this.historyTiles[A_Index]
            tile.date.Text := A_Index = 1 ? 'Сегодня' : FormatTime(date, 'dd.MM')
            tile.count.Text := this.reportDays.Get(key, 0)
        }
    }

    Notify(message) {
        this.statusText.Text := message
        this.statusText.Visible := true
        SetTimer this.ClearNotice.Bind(this), -4500
    }

    ClearNotice() {
        this.statusText.Text := ''
        this.statusText.Visible := false
    }

    ToggleReportOverlay(*) {
        this.overlayEnabled := !this.overlayEnabled
        IniWrite this.overlayEnabled ? 1 : 0, this.ini, 'Overlay', 'Enabled'
        this.overlayToggle.Text := this.overlayEnabled ? '● Включён' : '○ Выключен'
        Theme.Select(this.overlayToggle, this.overlayEnabled)
        this.RenderOverlays()
    }

    SetOverlayStyle(style, *) {
        this.overlayStyle := style
        IniWrite style, this.ini, 'Overlay', 'Style'
        Theme.Select(this.classicButton, style = 'classic')
        Theme.Select(this.compactButton, style = 'compact')
        this.RenderOverlays()
    }

    OverlayText(text) {
        text := StrReplace(text, '\n', '`n')
        stats := this.ReportCounts()
        for key, value in Map('{today}', stats.day, '{week}', stats.week, '{norm}', this.norm)
            text := StrReplace(text, key, value)
        for name, field in this.variables
            text := StrReplace(text, '%' name '%', field.Value)
        return text
    }

    RenderOverlays(*) {
        this.overlayBuilds += 1
        this.SaveOverlayPositions()
        for item in this.overlayWindows
            item.gui.Destroy()
        this.overlayWindows := []
        if A_Args.Length && A_Args[1] = '--check'
            return
        if this.overlayEnabled {
            stats := this.ReportCounts()
            text := this.ReportOverlayText(stats)
            x := IniRead(this.ini, 'Overlay', 'X', '40')
            y := IniRead(this.ini, 'Overlay', 'Y', '60')
            this.CreateOverlay(0, text, '', x, y)
        }
        for index, item in this.customOverlays {
            if item.enabled
                this.CreateOverlay(index, this.OverlayText(item.text), item.image, item.x, item.y)
        }
    }

    CreateOverlay(index, text, image, x, y) {
        if index = 0 {
            hud := ReportOverlay(this, x, y)
            this.overlayWindows.Push({gui: hud.gui, index: 0, textControl: hud.day.front, text: text, hud: hud})
            return
        }
        g := Gui('+AlwaysOnTop -Caption +ToolWindow +E0x08000000', 'Binder by Hatiksu • оверлей')
        Theme.Window(g)
        g.MarginX := 16, g.MarginY := 12
        Theme.Font(g, 's11 w600 cD8D0FF')
        if image != '' && FileExist(image) {
            try g.AddPicture('w240 h-1', image)
        }
        textControl := Theme.Add(g, 'Text', 'w300', text = '' ? ' ' : text)
        textControl.Visible := text != ''
        if this.overlayMoving {
            Theme.Add(g, 'Text', 'w300 cAA99FF', 'Перетащи окно • затем нажми «Готово»')
            for control in g
                control.OnEvent('Click', (*) => PostMessage(0xA1, 2, 0, , g))
        } else
            Theme.Opt(g, '+E0x20')
        this.overlayWindows.Push({gui: g, index: index, textControl: textControl, text: text})
        if x < -3000 || x > A_ScreenWidth || y < -3000 || y > A_ScreenHeight
            x := 40, y := 60
        g.Show((A_Args.Length && A_Args[1] = '--check' ? 'Hide ' : 'NoActivate ') 'AutoSize x' x ' y' y)
        WinSetTransparent 235, g
    }

    SaveOverlayPositions() {
        if !this.overlayMoving
            return
        for item in this.overlayWindows {
            item.gui.GetPos(&x, &y)
            if item.index = 0 {
                IniWrite x, this.ini, 'Overlay', 'X'
                IniWrite y, this.ini, 'Overlay', 'Y'
            } else {
                this.customOverlays[item.index].x := x
                this.customOverlays[item.index].y := y
            }
        }
        this.SaveCustomOverlays()
    }

    MoveOverlays(*) {
        this.SaveOverlayPositions()
        this.overlayMoving := !this.overlayMoving
        this.moveButton.Text := this.overlayMoving ? '✓ Готово' : '✥ Переместить'
        this.RenderOverlays()
    }

    ResetOverlayPosition(*) {
        this.overlayMoving := false
        this.moveButton.Text := '✥ Переместить'
        IniWrite 40, this.ini, 'Overlay', 'X'
        IniWrite 60, this.ini, 'Overlay', 'Y'
        for index, item in this.customOverlays
            item.x := 60, item.y := 180 + (index - 1) * 60
        this.SaveCustomOverlays()
        this.RenderOverlays()
    }

    SaveCustomOverlays() {
        IniWrite this.customOverlays.Length, this.overlayIni, 'General', 'Count'
        for index, item in this.customOverlays {
            section := 'Overlay' index
            for property in ['name', 'text', 'image', 'key', 'enabled', 'x', 'y']
                IniWrite item.%property%, this.overlayIni, section, property
        }
    }

    RefreshOverlayList() {
        this.customList.Delete()
        for item in this.customOverlays
            this.customList.Add(, item.enabled ? '●' : '○', item.name, item.key = '' ? '-' : KeyLabel(item.key), item.image = '' ? 'Текст' : 'Картинка + текст')
        this.Columns(this.customList, [40, 330, 200, 242])
        this.EmptyStates()
        this.BindOverlayKeys()
    }

    BindOverlayKeys() {
        HotIf this.context
        for key in this.overlayKeys {
            try Hotkey key, 'Off'
        }
        this.overlayKeys := []
        for index, item in this.customOverlays {
            if item.key = ''
                continue
            try {
                Hotkey item.key, this.ToggleCustomOverlay.Bind(this, index), 'On'
                this.overlayKeys.Push(item.key)
            } catch as err
                this.Notify('Оверлей «' item.name '»: ' err.Message)
        }
        HotIf
    }

    ToggleCustomOverlay(index, *) {
        this.customOverlays[index].enabled := !this.customOverlays[index].enabled
        this.SaveCustomOverlays()
        this.RefreshOverlayList()
        this.RenderOverlays()
    }

    EditOverlay(fresh := false) {
        index := this.customList.GetNext()
        if !fresh && !index
            return
        item := fresh ? {name: '', text: '', image: '', key: '', enabled: true, x: 60, y: 180} : this.customOverlays[index]
        d := DarkDialog.Window('Кастомный оверлей', 650)
        Theme.Window(d)
        d.MarginX := 24, d.MarginY := 20
        Theme.Add(d, 'Text', 'x24 y78 w600', 'Название')
        title := Theme.Add(d, 'Edit', 'w600 Background252527 cEEEEF2', item.name)
        Theme.Add(d, 'Text', 'w600 y+20', 'Текст • {today}, {week}, {norm}, %dis%')
        body := Theme.Add(d, 'Edit', 'w600 r3 Background252527 cEEEEF2', StrReplace(item.text, '\n', '`n'))
        Theme.Add(d, 'Text', 'w600 y+20', 'Изображение (необязательно)')
        picture := Theme.Add(d, 'Edit', 'w450 Background252527 cEEEEF2', item.image)
        Theme.Button(d, 'x+10 w140 h30', 'Выбрать…').OnEvent('Click', Browse)
        Theme.Add(d, 'Text', 'xm y+20 w600', 'Клавиши показа / скрытия в игре (необязательно)')
        key := KeyPicker(d, 'w600 h40', item.key)
        saveButton := Theme.Button(d, 'xm y+25 w180 h38 Default', 'Сохранить', '765DFF')
        saveButton.OnEvent('Click', Commit)
        this.overlayEditor := {gui: d, title: title, body: body, image: picture, key: key, save: saveButton}
        d.Show(A_Args.Length && A_Args[1] = '--check' ? 'Hide' : '')
        Browse(*) {
            selectedImage := DarkDialog.File(1, , 'Изображение оверлея', 'Изображения (*.png; *.jpg; *.jpeg; *.bmp; *.gif)')
            if selectedImage
                picture.Value := selectedImage
        }
        Commit(*) {
            if Trim(title.Value) = '' || (Trim(body.Value) = '' && picture.Value = '') {
                DarkDialog.Message 'Укажи название и текст или изображение.'
                return
            }
            if picture.Value != '' && !FileExist(picture.Value) {
                DarkDialog.Message 'Изображение не найдено.'
                return
            }
            if key.Value != '' && (key.Value = this.mass.key || key.Value = this.clicker.key) {
                DarkDialog.Message 'Эта клавиша занята массовой выдачей или кликером.'
                return
            }
            if key.Value != '' && key.Value = this.entry.key {
                DarkDialog.Message 'Эта клавиша занята командами при входе.'
                return
            }
            for binding in this.binds {
                if key.Value != '' && key.Value = binding.key {
                    DarkDialog.Message 'Сочетание занято биндом.'
                    return
                }
            }
            for n, overlay in this.customOverlays {
                if key.Value != '' && key.Value = overlay.key && (fresh || n != index) {
                    DarkDialog.Message 'Сочетание занято другим оверлеем.'
                    return
                }
            }
            saved := {name: Trim(title.Value), text: StrReplace(StrReplace(body.Value, '`r'), '`n', '\n'),
                image: picture.Value, key: key.Value, enabled: item.enabled, x: item.x, y: item.y}
            if fresh
                this.customOverlays.Push(saved)
            else
                this.customOverlays[index] := saved
            this.SaveCustomOverlays()
            this.RefreshOverlayList()
            this.RenderOverlays()
            d.Destroy()
        }
    }

    DeleteOverlay(*) {
        index := this.customList.GetNext()
        if index && DarkDialog.Message('Удалить выбранный оверлей?', 'Оверлей', 'YesNo') = 'Yes' {
            this.customOverlays.RemoveAt(index)
            this.SaveCustomOverlays()
            this.RefreshOverlayList()
            this.RenderOverlays()
        }
    }

    Guide(*) {
        this.ShowPage('Гайд')
    }

    Changelog(*) {
        this.ShowPage('Change Log')
    }

    DailyRefresh() {
        today := FormatTime(this.ReportNow(), 'yyyyMMdd')
        if today = this.lastDate
            return
        this.lastDate := today
        this.UpdateStats()
        this.UpdateOverlayText()
    }

    ReportOverlayText(stats) {
        return this.overlayStyle = 'compact' ? 'РЕПОРТЫ ' stats.day ' / ' this.norm ' • НЕДЕЛЯ ' stats.week : 'Репорты за день: ' stats.day ' / ' this.norm '`nЗа неделю: ' stats.week
    }

    UpdateOverlayText() {
        stats := this.ReportCounts()
        for item in this.overlayWindows {
            if item.HasOwnProp('hud') {
                item.hud.Update(stats)
                item.text := this.ReportOverlayText(stats)
                continue
            }
            text := item.index = 0 ? this.ReportOverlayText(stats) : this.OverlayText(this.customOverlays[item.index].text)
            if text = item.text
                continue
            item.text := text
            item.textControl.Text := text = '' ? ' ' : text
            item.textControl.Visible := text != ''
            if !this.overlayMoving && !(A_Args.Length && A_Args[1] = '--check')
                item.gui.Show('AutoSize NoActivate')
        }
    }

    PrepareCommands(text) {
        text := StrReplace(text, '%faction%', this.faction)
        text := StrReplace(text, '%esp%', this.esp)
        return text
    }

    UpdateCategories() {
        selected := this.category.Text
        categories := ['Все категории'], seen := Map()
        for item in this.config.entries {
            if !seen.Has(item.category) {
                seen[item.category] := true
                categories.Push(item.category)
            }
        }
        this.category.Delete()
        this.category.Add(categories)
        this.category.Choose(1)
        for index, name in categories {
            if name = selected
                this.category.Choose(index)
        }
    }
}

