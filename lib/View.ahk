class BinderView extends BinderFeatures {
    Build() {
        g := Gui('-Caption +Border', 'Binder by Hatiksu')
        this.window := g
        Theme.Window(g)
        sidebar := Theme.Add(g, 'Text', 'x0 y0 w246 h746 Background1B1B1D +0x4000000', '')
        Theme.Add(g, 'Text', 'x245 y0 w1 h746 Background333335', '')
        logo := g.AddPicture('Background' Theme.MapColor('1B1B1D') ' x8 y12 w52 h52', Resources.Get('assets\Binder.ico'))
        brand := Theme.Add(g, 'Text', 'x65 y22 w175 h34 BackgroundTrans +0x20C', 'Binder by Hatiksu')
        Theme.FitBrand(brand)
        brand.OnEvent('Click', (*) => PostMessage(0xA1, 2, 0, , g))
        this.profileButton := Theme.Button(g, 'x18 y80 w210 h44', '● ' this.profile ' ⌄', '18181A')
        this.profileButton.OnEvent('Click', this.ProfileMenu.Bind(this))
        this.pages := Map(), this.nav := Map()
        this.tables := Map()
        this.switchingPage := false
        this.refreshing := false
        this.searchPending := false
        this.queuedPage := ''
        this.pageDispatch := this.DispatchQueuedPage.Bind(this)
        names := ['Основное', 'Оверлеи', 'Бинды клавиш', 'Триггеры', 'Репорты', 'Массовые наказания', 'Кликер', 'Настройки']
        symbols := ['⌂', '▱', '⌨', 'ϟ', '▣', '≡', '☝', '⚙']
        for i, name in names {
            y := 144 + (i - 1) * 40
            if name = 'Настройки'
                y += 18
            button := Theme.Button(g, 'x18 y' y ' w210 h34', symbols[i] ' ' name, '1B1B1D')
            Theme.items[button.Hwnd].nav := true
            button.OnEvent('Click', this.ShowPage.Bind(this, name))
            this.nav[name] := button
            this.pages[name] := []
        }
        this.ButtonHeaderClothes := Theme.Button(g, 'x750 y22 w198 h30', 'Одежда гос. организаций')
        this.ButtonHeaderClothes.OnEvent('Click', (*) => Run('https://wiki.majestic-rp.ru/ru/clothes/male?filters=stateAllowed'))
        this.ButtonHeaderRules := Theme.Button(g, 'x960 y22 w114 h30', 'Правила')
        this.ButtonHeaderRules.OnEvent('Click', (*) => this.rules.Open())
        this.pageTitle := Theme.Add(g, 'Text', 'x272 y25 w460 h30 BackgroundTrans', 'Основное')
        Theme.Font(this.pageTitle, 's17 w700')
        this.pageTitle.OnEvent('Click', (*) => PostMessage(0xA1, 2, 0, , g))
        this.pageSubtitle := Theme.Add(g, 'Text', 'x272 y61 w760 h22 cA9A9B1 BackgroundTrans', '')
        Theme.Button(g, 'x1090 y22 w27 h26 -Tabstop', '−', '19191B').OnEvent('Click', (*) => g.Minimize())
        Theme.Button(g, 'x1128 y22 w27 h26 -Tabstop', '×', '19191B').OnEvent('Click', (*) => g.Hide())
        this.statusText := Theme.Add(g, 'Text', 'x276 y724 w870 h20 c777780 BackgroundTrans Hidden', '')
        this.Card('Основное', 272, 90, 884, 623)
        this.BuildHome()
        this.entry.Build()
        this.mass.Build()
        this.clicker.Build()
        this.BuildTriggers()
        this.BuildBinds()
        this.BuildSettings()
        this.BuildOverlayPage()
        this.BuildReports()
        this.updater.Build()
        this.appearance.Build()
        this.rules.Build()
        this.pages['Change Log'] := []
        this.BuildChangelog()
        this.pages['Гайд'] := []
        this.BuildGuide()
        Theme.Restack()
        DllCall('SetWindowPos', 'ptr', sidebar.Hwnd, 'ptr', 1, 'int', 0, 'int', 0, 'int', 0, 'int', 0, 'uint', 0x13)
        this.activationCallback := this.WindowActivated.Bind(this)
        OnMessage(0x6, this.activationCallback)
        g.OnEvent('Close', (*) => g.Hide())
        this.currentPage := 'Основное'
        this.Refresh()
        this.RefreshOverlayList()
        this.ShowPage('Основное')
        this.viewport := AppViewport(g)
        if !(A_Args.Length && A_Args[1] = '--check')
            this.viewport.Show()
    }

    Add(page, type, options, value) {
        options := Theme.Options(options)
        if type = 'Button'
            c := Theme.Button(this.window, options, value)
        else if type = 'ListView' {
            customHeader := !InStr(options, '-Hdr')
            c := Theme.Add(this.window, 'ListView', options ' -Hdr -LV0x1 Background1C1C1F cE6E6ED -E0x200', value)
            Theme.Dark(c)
            Theme.List(c, value.Length)
            c.GetPos(&x, &y, &w, &h)
            labels := []
            if customHeader {
                panel := Theme.Panel(this.window, 'x' x ' y' y ' w' w ' h38', '242427')
                this.pages[page].Push(panel)
                for index, title in value {
                    label := Theme.Add(this.window, 'Text', 'x' (x + 14) ' y' (y + 9) ' w100 h22 Background242427 cA9A9B7', title)
                    Theme.Font(label, 's9 w600')
                    labels.Push(label)
                    this.pages[page].Push(label)
                }
                c.Move(x, y + 40, w, h - 40)
            } else
                panel := 0
            this.tables[c.Hwnd] := {control: c, panel: panel, labels: labels, x: x, y: y, width: w}
        }
        else {
            if type = 'Edit'
                options .= ' Background171719 cEEEEF2 -E0x200 -Multi -VScroll'
            else if type = 'ListView'
                options .= ' Background1D1D1F cDEDEE5 -E0x200'
            else if type = 'Text'
                options .= ' BackgroundTrans'
            c := Theme.Add(this.window, type, options, value)
            if type = 'Edit'
                Theme.SingleLine(c)
            if type = 'Edit' || type = 'ListView' || type = 'DropDownList'
                Theme.Dark(c)
        }
        this.pages[page].Push(c)
        return c
    }

    Columns(c, widths) {
        table := this.tables[c.Hwnd]
        offset := 0
        for index, width in widths {
            c.ModifyCol(index, width)
            if table.labels.Length >= index
                table.labels[index].Move(table.x + offset + 14, table.y + 9, Max(30, width - 24), 22)
            offset += width
        }
    }

    TableVisible(c, visible) {
        this.SetVisible(c, visible)
        table := this.tables[c.Hwnd]
        if table.panel
            this.SetVisible(table.panel, visible)
        for label in table.labels
            this.SetVisible(label, visible)
    }

    SetVisible(control, visible) {
        if control is ScrollPage {
            if control.Visible != visible
                control.Visible := visible
        } else {
            shown := DllCall('GetWindowLongPtr', 'ptr', control.Hwnd, 'int', -16, 'ptr') & 0x10000000
            if (shown != 0) != visible
                control.Visible := visible
        }
    }

    Label(page, x, y, w, text, size := 10, color := 'EEEEF2', weight := 400, h := 24) {
        decoded := Icons.Decode(text)
        if decoded.name != '' && decoded.label != '' {
            icon := Theme.Icon(this.window, 'x' x ' y' y ' w22 h' Min(h, 26), decoded.name, 'B2A4DC')
            this.pages[page].Push(icon)
            x += 30, w -= 30, text := decoded.label
        }
        c := this.Add(page, 'Text', 'x' x ' y' y ' w' w ' h' h ' c' Theme.MapColor(color), text)
        Theme.Font(c, 's' size ' w' weight)
        return c
    }

    Button(page, x, y, w, text, callback, accent := false, h := 38) {
        c := Theme.Button(this.window, 'x' x ' y' y ' w' w ' h' h, text, accent ? '765DFF' : '303033')
        this.pages[page].Push(c)
        c.OnEvent('Click', callback)
        return c
    }

    Card(page, x, y, w, h, color := '1D1D1F') {
        c := Theme.Panel(this.window, 'x' x ' y' y ' w' w ' h' h, color)
        this.pages[page].Push(c)
        return c
    }

    RoundedInput(page, x, y, width, height, value, center := false) {
        frame := this.Card(page, x, y, width, height, '252527')
        Theme.items[frame.Hwnd].inputFrame := true
        field := this.Add(page, 'Edit', 'x' (x + 12) ' y' (y + (height - 20) // 2) ' w' (width - 24) ' h20' (center ? ' Center' : ''), value)
        Theme.Opt(field, 'Background252527')
        field.OnEvent('Focus', (*) => Theme.Select(frame, true))
        field.OnEvent('LoseFocus', (*) => Theme.Select(frame, false))
        return field
    }

    BuildHome() {
        page := 'Основное'
        titles := ['Всего триггеров', 'Репортов за день', 'Репортов за неделю', 'Версия']
        values := []
        for i, title in titles {
            x := 298 + (i - 1) * 211
            this.Card(page, x, 115, 196, 78, '222224')
            caption := this.Label(page, x + 16, 129, 170, title, 9, 'C9C9D0', 600)
            Theme.Opt(caption, 'Background222224')
            value := this.Label(page, x + 16, 153, 165, i = 4 ? this.version : '0', 16, i = 2 ? 'ED6969' : 'FFFFFF', 700, 30)
            Theme.Opt(value, 'Background222224')
            values.Push(value)
        }
        this.triggerStat := values[1], this.todayStat := values[2], this.weekStat := values[3]
        this.Label(page, 298, 219, 700, 'Быстрые действия', 13, , 700)
        this.Button(page, 298, 254, 170, '▤ Change Log', (*) => this.ShowPage('Change Log'))
        this.Button(page, 480, 254, 170, '↻ Обновления', this.updater.Open.Bind(this.updater))
        this.Button(page, 662, 254, 170, '◉ Discord', (*) => Run('https://discord.gg/HhEAgE3XGZ'), true)
        this.Button(page, 844, 254, 170, 'ⓘ Пройти гайд', this.Guide.Bind(this))
        this.Label(page, 298, 322, 700, '⌁ Рабочее пространство', 13, , 700)
        this.Button(page, 298, 357, 238, '▣ Открыть конфиги профиля', (*) => Run(this.dir))
        this.Button(page, 550, 357, 238, '↗ Экспортировать триггеры', (*) => this.Export())
        this.Button(page, 802, 357, 224, 'Команды при входе', (*) => this.ShowPage('Команды при входе'), true)
        this.Label(page, 298, 423, 700, 'Персонаж', 13, , 700)
        this.Label(page, 298, 465, 510, 'Род написания триггеров', 9, 'B8B8C0', 600)
        this.genderButtons := Map()
        for i, pair in [['male', 'Мужской'], ['female', 'Женский']] {
            b := this.Button(page, 298 + (i - 1) * 136, 492, 128, pair[2], this.SetGender.Bind(this, pair[1]), false, 36)
            this.genderButtons[pair[1]] := b
            Theme.Select(b, this.gender = pair[1])
        }
        this.variables := Map()
        for i, name in ['dis', 'gadis', 'zgadis', 'chhdis', 'chcrimedis', 'chgosdis'] {
            x := 298 + Mod(i - 1, 3) * 280
            y := i <= 3 ? 554 : 634
            this.Label(page, x + 5, y, 260, '%' name '%', 9, 'B8B8C0', 600)
            field := this.RoundedInput(page, x, y + 27, 264, 40, IniRead(this.ini, 'Variables', name, ''))
            field.OnEvent('Change', this.SaveVariable.Bind(this, name))
            this.variables[name] := field
        }
    }

    BuildTriggers() {
        page := 'Триггеры'
        this.Card(page, 272, 102, 884, 611)
        this.search := this.RoundedInput(page, 298, 126, 202, 34, '')
        this.clearSearchButton := this.Button(page, 508, 126, 34, '×', this.ClearSearch.Bind(this), false, 34)
        SendMessage 0x1501, 1, StrPtr('Поиск триггера, текста или категории…'), this.search
        this.favoriteFilter := this.Button(page, 554, 126, 108, 'Избранное', this.ToggleFavoriteFilter.Bind(this), false, 34)
        this.searchRefresh := this.RefreshSearch.Bind(this)
        this.search.OnEvent('Change', this.ScheduleSearch.Bind(this))
        categories := ['Все категории'], seen := Map()
        for item in this.config.entries {
            if !seen.Has(item.category) {
                seen[item.category] := true
                categories.Push(item.category)
            }
        }
        this.category := CategoryPicker(this.window, 'x674 y126 w208 h34', categories, (*) => this.Refresh())
        this.pages[page].Push(this.category.control)
        this.Button(page, 896, 126, 106, '↓ Импорт', (*) => this.Import(), false, 34)
        this.Button(page, 1014, 126, 116, '↑ Экспорт', (*) => this.Export(), true, 34)
        this.list := this.Add(page, 'ListView', 'x298 y182 w832 h410 -Multi', ['Триггер', 'Текст / действия', 'Категория'])
        this.list.OnEvent('DoubleClick', (*) => this.EditTrigger())
        this.triggerEmpty := this.Label(page, 350, 338, 730, 'Ничего не найдено. Попробуй другой запрос или категорию.', 11, '9999A8', , 60)
        Theme.Opt(this.triggerEmpty, 'Center')
        this.Button(page, 298, 615, 110, '+ Добавить', (*) => this.EditTrigger(true), true)
        this.Button(page, 420, 615, 100, 'Изменить', (*) => this.EditTrigger())
        this.Button(page, 532, 615, 95, 'Удалить', (*) => this.DeleteTrigger())
        this.Button(page, 639, 615, 110, 'Проверить', (*) => this.OpenTriggerTest())
        this.Button(page, 913, 615, 217, 'Диагностика конфига', (*) => this.Diagnostics())
        this.Button(page, 761, 615, 140, 'В избранное', this.ToggleFavorite.Bind(this))
        this.count := this.Label(page, 300, 675, 820, '', 9, '8F8F9B')
    }

    BuildBinds() {
        page := 'Бинды клавиш'
        this.Card(page, 272, 102, 884, 611)
        this.bindEmptyPanel := this.Card(page, 298, 173, 832, 416, '1B1B1E')
        this.bindList := this.Add(page, 'ListView', 'x298 y173 w832 h416 -Multi', ['Клавиши', 'Текст / действия', 'Режим'])
        this.bindList.OnEvent('DoubleClick', (*) => this.EditBind())
        this.bindEmptyIcon := Theme.Icon(this.window, 'x685 y280 w60 h55', 'keyboard', '9B86FF', '1B1B1E')
        this.pages[page].Push(this.bindEmptyIcon)
        this.bindEmptyTitle := this.Label(page, 460, 353, 510, 'Пока нет биндов', 16, 'EEEEF2', 600, 34)
        Theme.Opt(this.bindEmptyTitle, 'Center Background1B1B1E')
        this.bindEmptyHint := this.Label(page, 420, 405, 590, 'Назначь сочетание клавиш и добавь текст команды.`nНажми «Добавить бинд», чтобы создать первый.', 11, '9999A8', , 60)
        Theme.Opt(this.bindEmptyHint, 'Center Background1B1B1E')
        this.Button(page, 298, 615, 180, '+ Добавить бинд', (*) => this.EditBind(true), true)
        this.Button(page, 490, 615, 150, 'Изменить', (*) => this.EditBind())
        this.Button(page, 652, 615, 150, 'Удалить', (*) => this.DeleteBind())
    }

    BuildSettings() {
        page := 'Настройки'
        this.Card(page, 272, 102, 884, 611)
        this.Card(page, 298, 128, 832, 170, '19191B')
        this.Label(page, 322, 149, 760, 'Настройки ввода', 13, , 700)
        this.Label(page, 322, 199, 350, 'Клавиша открытия чата', 10, 'B8B8C0')
        this.chatKeyField := KeyPicker(this.window, 'x322 y230 w350 h40', this.chatKey)
        this.pages[page].Push(this.chatKeyField.control)
        this.Label(page, 702, 199, 390, 'Задержка открытия чата, мс', 10, 'B8B8C0')
        this.chatDelayField := this.RoundedInput(page, 702, 230, 404, 40, this.chatDelay, true)
        this.Card(page, 298, 322, 832, 136, '19191B')
        this.Label(page, 322, 344, 760, 'Профиль: ' this.profile, 13, , 700)
        this.Button(page, 322, 394, 240, 'Открыть папку профиля', (*) => Run(this.dir))
        this.Button(page, 298, 488, 404, 'Сохранить настройки', (*) => this.SaveSettings(), true)
        this.restartButton := this.Button(page, 718, 488, 412, '↻ Перезапустить биндер', this.Restart.Bind(this))
        this.triggerScope := this.Button(page, 298, 614, 404, 'Триггеры: ' (this.triggersEverywhere ? 'во всех приложениях' : 'только в игре'), this.ToggleTriggerScope.Bind(this))
        this.clicker.scopeButton := this.Button(page, 718, 614, 412, 'Кликер: ' (this.clicker.everywhere ? 'во всех приложениях' : 'только в игре'), this.clicker.ToggleScope.Bind(this.clicker))
        this.Button(page, 718, 550, 412, 'Быстрые ссылки', this.QuickLinks.Bind(this))
        this.Button(page, 298, 550, 404, 'Оформление', (*) => this.ShowPage('Оформление'))
    }

    BuildOverlayPage() {
        page := 'Оверлеи'
        this.Card(page, 272, 102, 884, 611)
        this.Card(page, 298, 127, 832, 218, '19191B')
        this.Button(page, 320, 145, 46, '▣', (*) => this.ShowPage('Репорты'), true, 46)
        this.Label(page, 384, 150, 240, 'Счётчик репортов', 12, , 700)
        this.overlayToggle := this.Button(page, 320, 205, 160, this.overlayEnabled ? '● Включён' : '○ Выключен', this.ToggleReportOverlay.Bind(this), false, 38)
        Theme.Select(this.overlayToggle, this.overlayEnabled)
        this.Button(page, 492, 205, 180, 'К репортам', (*) => this.ShowPage('Репорты'))
        this.moveButton := this.Button(page, 684, 205, 210, '✥ Переместить', this.MoveOverlays.Bind(this), true)
        this.Button(page, 906, 205, 200, '↻ Сброс', this.ResetOverlayPosition.Bind(this))
        this.Label(page, 320, 263, 600, 'Стиль оверлея', 9, 'A9A9B3', 600)
        this.classicButton := this.Button(page, 320, 290, 195, 'Классический', this.SetOverlayStyle.Bind(this, 'classic'), false, 36)
        this.compactButton := this.Button(page, 528, 290, 195, 'Компактные плашки', this.SetOverlayStyle.Bind(this, 'compact'), false, 36)
        Theme.Select(this.classicButton, this.overlayStyle = 'classic')
        Theme.Select(this.compactButton, this.overlayStyle = 'compact')
        this.Label(page, 298, 385, 600, 'Кастомные оверлеи', 13, , 700)
        this.Button(page, 946, 384, 184, '+ Создать оверлей', (*) => this.EditOverlay(true), true)
        this.customEmptyPanel := this.Card(page, 298, 461, 832, 155, '1B1B1E')
        this.customList := this.Add(page, 'ListView', 'x298 y461 w832 h155 -Multi -Hdr', ['', 'Название', 'Клавиши', 'Содержимое'])
        this.customList.OnEvent('DoubleClick', (*) => this.EditOverlay())
        this.customEmptyIcon := Theme.Icon(this.window, 'x695 y484 w38 h38', 'sparkles', 'A391ED', '1B1B1E')
        this.pages[page].Push(this.customEmptyIcon)
        this.customEmpty := this.Label(page, 335, 539, 750, 'Нет созданных оверлеев. Нажмите кнопку выше, чтобы добавить первый.', 10, '9999A5', , 55)
        Theme.Opt(this.customEmpty, 'Center Background1B1B1E')
        this.overlayActions := [
            this.Button(page, 298, 641, 160, 'Изменить', (*) => this.EditOverlay()),
            this.Button(page, 470, 641, 180, 'Показать / скрыть', (*) => this.SelectedOverlayToggle()),
            this.Button(page, 662, 641, 140, 'Удалить', this.DeleteOverlay.Bind(this))]
    }

    SelectedOverlayToggle() {
        index := this.customList.GetNext()
        if index
            this.ToggleCustomOverlay(index)
    }

    BuildReports() {
        page := 'Репорты'
        this.Card(page, 272, 102, 884, 611)
        this.Label(page, 298, 127, 700, 'Статистика репортов', 13, , 700)
        this.Card(page, 298, 175, 395, 100, '222224')
        caption := this.Label(page, 318, 190, 340, 'Сегодня / дневная норма', 10, 'B8B8C0')
        Theme.Opt(caption, 'Background222224')
        this.reportToday := this.Label(page, 318, 220, 340, '', 22, 'B49FFF', 700, 40)
        Theme.Opt(this.reportToday, 'Background222224')
        this.Card(page, 711, 175, 419, 100, '222224')
        caption := this.Label(page, 731, 190, 360, 'За текущую неделю', 10, 'B8B8C0')
        Theme.Opt(caption, 'Background222224')
        this.reportWeek := this.Label(page, 731, 220, 360, '', 22, 'FFFFFF', 700, 40)
        Theme.Opt(this.reportWeek, 'Background222224')
        this.reportProgress := this.Add(page, 'Progress', 'x298 y299 w832 h8 c8870FF Background303034', 0)
        this.reportHint := this.Label(page, 298, 320, 810, '', 9, 'A9A9B3')
        this.Label(page, 298, 346, 116, 'Норма в будни', 9, 'B8B8C0')
        this.weekdayNormField := this.RoundedInput(page, 298, 371, 112, 40, this.normWeekday, true)
        this.Label(page, 434, 346, 132, 'Норма в выходные', 9, 'B8B8C0')
        this.weekendNormField := this.RoundedInput(page, 434, 371, 112, 40, this.normWeekend, true)
        this.Button(page, 570, 373, 180, 'Сохранить', this.SaveNorm.Bind(this), false, 36)
        this.reportPlus := this.Button(page, 778, 373, 168, '+1 репорт', this.AdjustReports.Bind(this, 1), false, 36)
        this.reportMinus := this.Button(page, 962, 373, 168, '-1 репорт', this.AdjustReports.Bind(this, -1), false, 36)
        this.Button(page, 850, 423, 280, 'Время сброса счётчика', this.ReportClock.Bind(this), false, 32)
        this.Label(page, 298, 438, 540, 'История за последние 14 дней', 11, , 600)
        this.historyTiles := []
        loop 14 {
            index := A_Index - 1
            x := 298 + Mod(index, 7) * 120
            y := 475 + (index // 7) * 86
            tile := this.Card(page, x, y, 108, 74, index = 0 ? '292338' : '222224')
            date := this.Label(page, x + 12, y + 10, 84, '', 9, 'A8A8B5')
            count := this.Label(page, x + 12, y + 34, 84, '', 16, index = 0 ? 'B6A2FF' : 'EEEEF2', 600, 30)
            Theme.Opt(date, 'Background' (index = 0 ? '292338' : '222224'))
            Theme.Opt(count, 'Background' (index = 0 ? '292338' : '222224'))
            this.historyTiles.Push({date: date, count: count, panel: tile})
        }
        this.autoReportStatus := this.Label(page, 298, 675, 820, 'Автоподсчёт: ожидаю игру', 9, '8F8F9B')
    }

    ShowPage(name, *) {
        if this.switchingPage || this.refreshing {
            this.queuedPage := name
            return
        }
        previous := this.HasOwnProp('visiblePage') ? this.visiblePage : ''
        if previous = name
            return
        this.switchingPage := true
        visible := DllCall('GetWindowLongPtr', 'ptr', this.window.Hwnd, 'int', -16, 'ptr') & 0x10000000
        if visible
            DllCall('SendMessageW', 'ptr', this.window.Hwnd, 'uint', 0xB, 'uptr', 0, 'ptr', 0)
        try {
            SetTimer this.searchRefresh, 0
            if previous != '' {
                for control in this.pages[previous]
                    this.SetVisible(control, false)
            } else {
                for page, controls in this.pages {
                    if page != name {
                        for control in controls
                            this.SetVisible(control, false)
                    }
                }
            }
            this.currentPage := name
            this.visiblePage := name
            for control in this.pages[name]
                this.SetVisible(control, true)
            if this.nav.Has(previous)
                Theme.Select(this.nav[previous], false)
            if this.nav.Has(name)
                Theme.Select(this.nav[name], true)
            subtitles := Map('Основное', 'Установите базовые настройки конфига', 'Оверлеи', 'Настройка и управление оверлеями на экране',
                'Бинды клавиш', 'Создавайте сочетания для быстрого выполнения команд', 'Триггеры', 'Управление сокращениями и конфигами',
                'Кликер', 'Настройка автоматических нажатий мыши',
                'Массовые наказания', 'Очередь готовых команд с настраиваемой паузой',
                'Репорты', 'Дневная норма, история и статистика', 'Настройки', 'Настройки ввода и текущего профиля',
                'Правила', 'Правила сервера и поиск по разделам', 'Оформление', 'Тема, шрифт и прозрачность счётчика', 'Обновления', 'Проверка версии и загрузка обновлений', 'Change Log', 'История обновлений Binder by Hatiksu', 'Гайд', 'Как настроить и использовать Binder by Hatiksu', 'Команды при входе', 'Один бинд для выбранных команд')
            this.pageTitle.Text := name
            this.pageSubtitle.Text := subtitles[name]
            if name = 'Триггеры'
                this.Refresh()
            else
                this.EmptyStates()
            if name = 'Репорты' || name = 'Основное'
                this.UpdateStats()
            if name = 'Настройки' {
                this.UpdateGameStatus()
            }
        } finally {
            if visible {
                DllCall('SendMessageW', 'ptr', this.window.Hwnd, 'uint', 0xB, 'uptr', 1, 'ptr', 0)
                DllCall('RedrawWindow', 'ptr', this.window.Hwnd, 'ptr', 0, 'ptr', 0, 'uint', 0x85)
            }
            this.switchingPage := false
            if this.queuedPage != ''
                SetTimer this.pageDispatch, -1
        }
    }

    DispatchQueuedPage() {
        if this.switchingPage || this.refreshing
            return
        target := this.queuedPage
        this.queuedPage := ''
        if target != ''
            this.ShowPage(target)
    }

    ToggleFavoriteFilter(*) {
        this.favoriteOnly := !this.favoriteOnly
        Theme.Select(this.favoriteFilter, this.favoriteOnly)
        this.Refresh()
    }
    ToggleFavorite(*) {
        row := this.list.GetNext()
        if !row || row > this.rows.Length
            return
        key := this.rows[row].key
        if this.favorites.Has(key)
            this.favorites.Delete(key)
        else
            this.favorites[key] := true
        this.SaveFavorites()
        this.listSignature := ''
        this.Refresh()
    }

    SaveFavorites() {
        text := ''
        for key in this.favorites
            text .= key '`n'
        this.Write(this.dir '\favorites-' this.gender '.txt', text)
    }

    ClearSearch(*) {
        this.search.Value := ''
        this.search.Focus()
        this.Refresh()
    }

    Refresh() {
        if this.refreshing {
            SetTimer this.searchRefresh, -140
            return
        }
        this.refreshing := true
        try {
            SetTimer this.searchRefresh, 0
            this.searchPending := false
            needle := this.search.Value
            category := this.category.Text
            signature := this.configRevision '|' needle '|' category '|' this.favoriteOnly
            if !this.HasOwnProp('listSignature') || this.listSignature != signature {
                visible := DllCall('GetWindowLongPtr', 'ptr', this.list.Hwnd, 'int', -16, 'ptr') & 0x10000000
                SendMessage 0xB, 0, 0, this.list
                try {
                    this.list.Delete()
                    this.rows := []
                    drawRows := []
                    for item in TriggerIndex.Search(this.config.entries, needle, category, this.favorites, this.favoriteOnly) {
                        this.rows.Push(item)
                        drawRows.Push([(this.favorites.Has(item.key) ? '★ ' : '') item.key, item.text, item.category])
                        this.list.Add(, (this.favorites.Has(item.key) ? '★ ' : '') item.key, item.text, item.category)
                    }
                    this.Columns(this.list, [140, 480, 192])
                    Theme.SetListData(this.list, drawRows)
                    this.listSignature := signature
                } finally {
                    SendMessage 0xB, 1, 0, this.list
                    this.list.Visible := visible != 0
                    this.list.Redraw()
                }
            }
            bindings := ''
            for item in this.binds
                bindings .= item.key '`t' item.text '`t' (item.HasOwnProp('mode') ? item.mode : 'chat') '`n'
            if !this.HasOwnProp('bindSignature') || bindings != this.bindSignature {
                this.bindList.Delete()
                for item in this.binds
                    this.bindList.Add(, KeyLabel(item.key), item.text, item.HasOwnProp('mode') && item.mode = 'insert' ? 'Вставка' : 'Открыть чат')
                this.Columns(this.bindList, [180, 470, 162])
                this.bindSignature := bindings
            }
            this.count.Text := 'Показано: ' this.rows.Length ' из ' this.config.entries.Length ' • Набор: ' (this.gender = 'male' ? 'мужской' : 'женский') ' • Замечаний: ' this.config.problems.Length
            this.UpdateStats()
            this.EmptyStates()
        } finally {
            this.refreshing := false
            if this.queuedPage != '' && !this.switchingPage
                SetTimer this.pageDispatch, -1
        }
    }

    ScheduleSearch(*) {
        this.searchPending := true
        SetTimer this.searchRefresh, -140
    }
    RefreshSearch(*) {
        if DllCall('GetForegroundWindow', 'ptr') != this.window.Hwnd {
            this.searchPending := true
            return
        }
        this.Refresh()
    }
    WindowActivated(wp, lp, msg, hwnd) {
        if hwnd != this.window.Hwnd
            return
        if (wp & 0xFFFF) = 0 {
            SetTimer this.searchRefresh, 0
            Hotstring 'Reset'
        } else if this.searchPending
            SetTimer this.searchRefresh, -1
    }


    EmptyStates() {
        name := this.currentPage
        this.TableVisible(this.list, name = 'Триггеры' && this.rows.Length > 0)
        this.SetVisible(this.triggerEmpty, name = 'Триггеры' && this.rows.Length = 0)
        empty := name = 'Бинды клавиш' && this.binds.Length = 0
        this.TableVisible(this.bindList, name = 'Бинды клавиш' && !empty)
        for c in [this.bindEmptyPanel, this.bindEmptyIcon, this.bindEmptyTitle, this.bindEmptyHint]
            this.SetVisible(c, empty)
        empty := name = 'Оверлеи' && this.customOverlays.Length = 0
        this.TableVisible(this.customList, name = 'Оверлеи' && !empty)
        this.SetVisible(this.customEmptyPanel, empty)
        this.SetVisible(this.customEmpty, empty)
        this.SetVisible(this.customEmptyIcon, empty)
        for button in this.overlayActions
            this.SetVisible(button, name = 'Оверлеи' && !empty)
    }

    BuildChangelog() {
        page := 'Change Log'
        this.Card(page, 272, 102, 884, 611)
        this.Button(page, 298, 125, 144, '← На главную', (*) => this.ShowPage('Основное'))
        this.historyScroll := ScrollPage(this.window, 298, 180, 832, 507)
        for entry in this.history
            this.historyScroll.AddCard(entry.version, entry.lines, entry.version = this.version ? 'Текущая версия' : entry.date)
        this.historyScroll.Finish()
        this.pages[page].Push(this.historyScroll)
    }

    BuildGuide() {
        page := 'Гайд'
        this.Card(page, 272, 102, 884, 611)
        this.Button(page, 298, 125, 144, '← На главную', (*) => this.ShowPage('Основное'))
        this.guideScroll := ScrollPage(this.window, 298, 180, 832, 507)
        steps := [
            ['01 Профиль и персонаж', ['Выбери профиль в меню слева сверху. Каждый профиль хранит свои триггеры, бинды, оверлеи и статистику.', 'На главной выбери пол и заполни Discord-поля. Фракция и ESP настраиваются в «Командах при входе».']],
            ['02 Триггеры', ['Открой нужный чат, введи сокращение и нажми пробел. Например: .ку. Маркер {rep} отправит готовый ответ, а {enter}{rep} не отправит его дважды.', 'Кнопка «Проверить» открывает локальный чат без отправки сообщений наружу. В редакторах конфигов подстановка отключена, чтобы не мешать изменениям.']],
            ['03 Бинды клавиш', ['Нажми «Добавить бинд», затем поле клавиш и введи сочетание. Esc отменяет запись, Backspace очищает поле.', 'Для готовой фразы выбери режим вставки: текст появится в открытом поле без отправки. Для команд можно выбрать открытие чата и действия шаблона.']],
            ['04 Нормы и репорты', ['В разделе «Репорты» отдельно укажи нормы для будней и выходных и нажми «Сохранить». Суббота и воскресенье считаются выходными.', 'Маркер {rep} отправляет готовое сообщение в активном чате. Счётчик автоматически увеличивается после подтверждённого закрытия обращения.']],
            ['05 Оверлеи', ['Включи счётчик или создай плашку с текстом и изображением. Поддерживаются {today}, {week}, {norm} и Discord-поля.', 'Нажми «Переместить», перетащи плашки и нажми «Готово». Оверлеи рассчитаны на оконный режим игры или режим без рамки.']],
            ['06 Настройки игры', ['Окно игры определяется автоматически. В настройках можно изменить клавишу открытия чата и задержку для биндов.', 'Фракция, тип /esp и Discord-поля сохраняются в профиле и восстанавливаются после перезапуска. ESP и фракция выбираются только в «Командах при входе».']],
            ['07 Обновление', ['При запуске биндер автоматически проверяет обновления, устанавливает новую версию и перезапускается. На странице «Обновления» можно проверить версию вручную.', 'Сохрани папку data при обновлении: в ней находятся личные конфиги и статистика. Поддержка - по кнопке Discord на главной.']],
            ['08 Массовая выдача', ['Добавь готовые команды по одной на строку, задай паузу в секундах и сохрани клавишу. Затем нажми её в игре с закрытым чатом.', 'Повторное нажатие остановит выдачу после текущей команды. Следующий запуск продолжит с оставшихся строк. Список и отметки отправки сохраняются.']],
            ['09 Свои команды и кликер', ['В «Командах при входе» можно добавить свои строки для выполнения одним биндом.', 'Область работы кликера выбирается в настройках. В игровом режиме он останавливается при переключении в другое окно. Можно выбрать работу по нажатию или при удержании клавиши.']]]
        for step in steps
            this.guideScroll.AddCard(step[1], step[2])
        this.guideScroll.Finish()
        this.pages[page].Push(this.guideScroll)
    }
}
