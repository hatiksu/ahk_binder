class AdminTools {
    __New(app) {
        this.app := app
        this.event := IniRead(app.ini, 'Events', 'Name', 'Прятки')
        this.vehicle := 'Стрелы'
        this.vehicles := Map()
        for line in StrSplit(FileRead(Resources.Get('configs\event-vehicles.txt'), 'UTF-8'), '`n', '`r') {
            parts := StrSplit(line, '`t', , 2)
            if parts.Length = 2
                this.vehicles[parts[1]] := StrSplit(parts[2], '|')
        }
        this.commands := [
            ['/tp', '/tp [ID]', 'Телепорт к игроку'],
            ['/ctp', '/ctp [X] [Y] [Z]', 'Телепорт по координатам'],
            ['/specoff', '/specoff', 'Выйти из наблюдения'],
            ['/eventon', '/eventon', 'Открыть мероприятие'],
            ['/eventoff', '/eventoff', 'Закрыть мероприятие'],
            ['/veh', '/veh [модель]', 'Создать транспорт'],
            ['/rveh', '/rveh [модель] [цвет 1] [цвет 2]', 'Создать транспорт с параметрами'],
            ['/gw', '/gw [ID] [оружие] [патроны]', 'Выдать оружие'],
            ['/mute', '/mute [ID] [минуты] [причина]', 'Выдать мут'],
            ['/kick', '/kick [ID] [причина]', 'Отключить игрока от сервера'],
            ['/templeader', '/templeader [фракция]', 'Временные права лидера'],
            ['/esp', '/esp [1-3]', 'Включить выбранный тип ESP'],
            ['/gm', '/gm', 'Переключить режим GM'],
            ['/setweatherlocal', '/setweatherlocal extrasunny', 'Ясная погода для себя'],
            ['/togglesnow', '/togglesnow 0', 'Отключить снег для себя'],
            ['/advtoggle', '/advtoggle 0', 'Скрыть объявления'],
            ['/startfamtimer', '/startfamtimer [семья] [радиус] [минуты]', 'Запустить семейный таймер'],
            ['/listfamtimers', '/listfamtimers', 'Показать семейные таймеры'],
            ['/stopfamtimer', '/stopfamtimer [таймер]', 'Остановить семейный таймер'],
            ['/continuefamtimer', '/continuefamtimer [таймер]', 'Продолжить семейный таймер'],
            ['/deletefamtimer', '/deletefamtimer [таймер]', 'Удалить семейный таймер'],
            ['/feventon', '/feventon [семья]', 'Открыть семейное мероприятие'],
            ['/feventoff', '/feventoff [семья]', 'Закрыть семейное мероприятие']]
    }
    Build() {
        this.BuildEvents()
        this.BuildFamily()
        this.BuildReference()
    }
    BuildEvents() {
        app := this.app, page := 'Мероприятия'
        app.Card(page, 272, 102, 884, 611)
        app.Label(page, 298, 130, 824, 'Объявление мероприятия', 14, , 700)
        app.Label(page, 298, 185, 404, 'Мероприятие', 10, 'B8B8C0')
        this.eventButton := app.Button(page, 298, 216, 404, this.event ' ⌄', this.ChooseEvent.Bind(this))
        app.Label(page, 718, 185, 404, 'Призовой фонд, $', 10, 'B8B8C0')
        this.prize := app.RoundedInput(page, 718, 216, 404, 40, IniRead(app.ini, 'Events', 'Prize', '50000'), true)
        app.Button(page, 298, 282, 264, 'Подготовить объявление', this.Announcement.Bind(this), true)
        app.Button(page, 578, 282, 264, 'Открыть /event', (*) => this.Prepare(['/eventon']))
        app.Button(page, 858, 282, 264, 'Закрыть /event', (*) => this.Prepare(['/eventoff']))
        app.Card(page, 298, 376, 824, 246, '19191B')
        app.Label(page, 322, 400, 776, 'Расстановка транспорта', 14, , 700)
        this.vehicleButton := app.Button(page, 322, 458, 370, this.vehicle ' ⌄', this.ChooseVehicles.Bind(this))
        app.Button(page, 718, 458, 380, 'Подготовить команды', this.PrepareVehicles.Bind(this), true)
        this.vehicleInfo := app.Label(page, 322, 524, 776, '', 10, 'B8B8C0', , 52)
        this.UpdateVehicleInfo()
        this.eventStatus := app.Label(page, 298, 648, 824, '', 10, 'B8B8C0')
    }
    ChooseEvent(*) {
        selected := DarkDialog.Choice('Мероприятие', ['Прятки', 'Дерби', 'Вышибалы', 'Конкурс анекдотов', 'Битва экстрасенсов'], this.event)
        if selected != '' {
            this.event := selected
            this.eventButton.Text := selected ' ⌄'
            IniWrite selected, this.app.ini, 'Events', 'Name'
        }
    }
    Announcement(*) {
        try {
            prize := this.Positive(this.prize.Value, 'Призовой фонд', 1000000000)
            IniWrite prize, this.app.ini, 'Events', 'Prize'
            this.Prepare(['/o Уважаемые игроки! Начинается мероприятие «' this.event '». Призовой фонд: ' prize '$. Для участия введите /event.'])
        } catch as err
            this.eventStatus.Text := err.Message
    }
    ChooseVehicles(*) {
        choices := []
        for title in this.vehicles
            choices.Push(title)
        selected := DarkDialog.Choice('Расстановка транспорта', choices, this.vehicle)
        if selected != '' {
            this.vehicle := selected
            this.vehicleButton.Text := selected ' ⌄'
            this.UpdateVehicleInfo()
        }
    }
    UpdateVehicleInfo() {
        this.vehicleInfo.Text := 'Команд в шаблоне: ' this.vehicles[this.vehicle].Length '. Перед добавлением в очередь список можно изменить.'
    }
    PrepareVehicles(*) {
        this.Prepare(this.vehicles[this.vehicle])
    }
    Prepare(commands) {
        if this.app.mass.running {
            this.app.Notify('Сначала останови текущую выдачу.')
            return
        }
        previous := RTrim(this.app.mass.input.Value, '`r`n')
        this.app.mass.input.Value := previous (Trim(previous) = '' ? '' : '`r`n') this.app.Join(commands)
        this.app.ShowPage('Массовые наказания')
        this.app.mass.input.Focus()
    }
    static Positive(value, label, maximum := 999999) {
        if !RegExMatch(Trim(value), '^\d{1,10}$') || Number(value) < 1 || Number(value) > maximum
            throw ValueError(label ': укажи число от 1 до ' maximum '.')
        return Integer(value)
    }
    Positive(value, label, maximum := 999999) {
        return AdminTools.Positive(value, label, maximum)
    }
    BuildFamily() {
        app := this.app, page := 'Фам-таймеры'
        app.Card(page, 272, 102, 884, 611)
        app.Label(page, 298, 130, 824, 'Семейные таймеры и мероприятия', 14, , 700)
        this.familyFields := Map()
        fields := [['Family', 'ID семьи', ''], ['Radius', 'Радиус', '100'], ['Minutes', 'Время, мин.', '120'], ['Timer', 'ID таймера', '']]
        for index, field in fields {
            x := 298 + (index - 1) * 210
            app.Label(page, x, 193, 194, field[2], 10, 'B8B8C0')
            this.familyFields[field[1]] := app.RoundedInput(page, x, 226, 194, 40, IniRead(app.ini, 'FamilyTimers', field[1], field[3]), true)
        }
        actions := [['Начать таймер', 'start'], ['Список таймеров', 'list'], ['Остановить таймер', 'stop'], ['Продолжить таймер', 'continue'], ['Удалить таймер', 'delete'], ['Открыть фам-МП', 'on'], ['Закрыть фам-МП', 'off']]
        for index, action in actions
            app.Button(page, 298 + Mod(index - 1, 2) * 420, 312 + ((index - 1) // 2) * 64, 404, action[1], this.FamilyAction.Bind(this, action[2]), index = 1)
        this.familyStatus := app.Label(page, 298, 626, 824, '', 10, 'B8B8C0', , 48)
    }
    FamilyCommand(action) {
        if action = 'list'
            return '/listfamtimers'
        if action = 'start' || action = 'on' || action = 'off' {
            family := this.Positive(this.familyFields['Family'].Value, 'ID семьи')
            if action != 'start'
                return '/fevent' action ' ' family
            radius := this.Positive(this.familyFields['Radius'].Value, 'Радиус', 1000)
            minutes := this.Positive(this.familyFields['Minutes'].Value, 'Время', 1440)
            return '/startfamtimer ' family ' ' radius ' ' minutes
        }
        timer := this.Positive(this.familyFields['Timer'].Value, 'ID таймера')
        return '/' action 'famtimer ' timer
    }
    FamilyAction(action, *) {
        try {
            command := this.FamilyCommand(action)
            for name, field in this.familyFields
                IniWrite field.Value, this.app.ini, 'FamilyTimers', name
            this.Prepare([command])
        } catch as err
            this.familyStatus.Text := err.Message
    }
    BuildReference() {
        app := this.app, page := 'Памятка'
        app.Card(page, 272, 102, 884, 611)
        this.query := app.RoundedInput(page, 298, 130, 824, 40, '')
        SendMessage 0x1501, 1, StrPtr('Поиск команды или описания'), this.query
        this.query.OnEvent('Change', this.Search.Bind(this))
        this.reference := app.Add(page, 'ListView', 'x298 y200 w824 h300 -Multi', ['Команда', 'Описание'])
        app.Columns(this.reference, [220, 580])
        this.reference.OnEvent('ItemSelect', this.ShowCommand.Bind(this))
        this.syntax := app.Add(page, 'Edit', 'x298 y532 w824 h66 ReadOnly Background252527 cEEEEF2', '')
        app.Button(page, 298, 632, 264, 'Создать бинд', this.CreateBind.Bind(this), true)
        app.Button(page, 578, 632, 264, 'Одежда гос. организаций', (*) => Run('https://wiki.majestic-rp.ru/ru/clothes/male?filters=stateAllowed'))
        this.Search()
    }
    Search(*) {
        query := Trim(this.query.Value)
        this.reference.Delete()
        this.referenceRows := []
        for item in this.commands {
            if query = '' || InStr(item[1] ' ' item[3], query) || InStr(item[1] ' ' item[3], TriggerIndex.Layout(query)) {
                this.referenceRows.Push(item)
                this.reference.Add('', item[1], item[3])
            }
        }
        this.syntax.Value := ''
    }
    ShowCommand(control, row, selected) {
        if selected && row <= this.referenceRows.Length
            this.syntax.Value := this.referenceRows[row][2]
    }
    CreateBind(*) {
        row := this.reference.GetNext()
        if row
            this.app.Editor('Бинд клавиш', '', this.referenceRows[row][2] '{enter}', (key, text) => this.app.StoreBind(0, key, text), true)
    }
}
