class Clicker {
    __New(app) {
        this.app := app
        this.mode := IniRead(app.ini, 'Clicker', 'Mode', 'toggle') = 'hold' ? 'hold' : 'toggle'
        this.everywhere := IniRead(app.ini, 'Clicker', 'Everywhere', '0') = '1'
        this.keyContext := this.Allowed.Bind(this)
        this.running := false
        this.key := IniRead(app.ini, 'Clicker', 'Key', '')
        this.button := IniRead(app.ini, 'Clicker', 'Button', 'Left') = 'Right' ? 'Right' : 'Left'
        this.tickCallback := this.Tick.Bind(this)
        this.watchCallback := this.Watch.Bind(this)
    }
    Build() {
        app := this.app, page := 'Кликер'
        app.Card(page, 272, 102, 884, 611)
        app.Label(page, 298, 134, 810, 'Кнопка мыши', 13, , 700)
        this.left := app.Button(page, 298, 178, 200, 'Левая', this.Choose.Bind(this, 'Left'))
        this.right := app.Button(page, 514, 178, 200, 'Правая', this.Choose.Bind(this, 'Right'))
        app.Label(page, 298, 246, 600, 'Интервал между нажатиями, мс', 11)
        this.intervalField := app.RoundedInput(page, 298, 283, 240, 40, IniRead(app.ini, 'Clicker', 'Interval', '1000'))
        this.intervalField.OnEvent('LoseFocus', this.SaveInterval.Bind(this))
        app.Label(page, 298, 350, 810, 'Режим работы', 11)
        this.toggleMode := app.Button(page, 298, 386, 264, 'По нажатию', this.ChooseMode.Bind(this, 'toggle'))
        this.holdMode := app.Button(page, 578, 386, 264, 'Пока держу клавишу', this.ChooseMode.Bind(this, 'hold'))
        this.keyField := KeyPicker(app.window, 'x298 y470 w420 h40', this.key)
        app.pages[page].Push(this.keyField.control)
        app.Button(page, 738, 470, 210, 'Сохранить клавишу', this.SaveKey.Bind(this))
        this.status := app.Label(page, 298, 550, 824, 'Кликер остановлен', 11, 'B8B8C0', , 48)
        this.Choose(this.button)
        this.ChooseMode(this.mode)
        this.Register()
    }
    Allowed(*) {
        return this.everywhere || this.app.context()
    }
    ToggleScope(*) {
        this.Stop()
        this.everywhere := !this.everywhere
        IniWrite this.everywhere ? 1 : 0, this.app.ini, 'Clicker', 'Everywhere'
        this.scopeButton.Text := 'Кликер: ' (this.everywhere ? 'во всех приложениях' : 'только в игре')
    }
    ChooseMode(mode, *) {
        if this.running
            this.Stop()
        this.mode := mode
        IniWrite mode, this.app.ini, 'Clicker', 'Mode'
        Theme.Select(this.toggleMode, mode = 'toggle')
        Theme.Select(this.holdMode, mode = 'hold')
    }
    Choose(button, *) {
        this.button := button
        Theme.Select(this.left, button = 'Left')
        Theme.Select(this.right, button = 'Right')
        IniWrite button, this.app.ini, 'Clicker', 'Button'
    }
    static Interval(value) {
        if !RegExMatch(value, '^\d{2,5}$') || Integer(value) < 50 || Integer(value) > 60000
            throw ValueError('Укажи интервал от 50 до 60000 мс.')
        return Integer(value)
    }
    SaveInterval(*) {
        try {
            interval := Clicker.Interval(Trim(this.intervalField.Value))
            IniWrite interval, this.app.ini, 'Clicker', 'Interval'
            return interval
        } catch as err {
            this.status.Text := err.Message
            return 0
        }
    }
    SaveKey(*) {
        if this.SaveInterval()
            UtilityHotkey.Save(this)
    }
    Register() {
        UtilityHotkey.Register(this)
    }
    Toggle(*) {
        if this.mode = 'hold' {
            if this.running || this.key = ''
                return
            this.Start()
            if this.running {
                KeyWait RegExReplace(this.key, '^[~*$<>^!+#]+')
                this.Stop()
            }
            return
        }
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
        try interval := Clicker.Interval(Trim(this.intervalField.Value))
        catch as err {
            this.status.Text := err.Message
            return
        }
        if !this.Allowed() {
            this.status.Text := 'Кликер доступен только в игре.'
            return
        }
        if this.app.mass.running || this.app.entry.running {
            this.status.Text := 'Дождись завершения отправки команд.'
            return
        }
        this.interval := interval, this.activeButton := this.button
        IniWrite interval, this.app.ini, 'Clicker', 'Interval'
        this.running := true, this.count := 0
        this.status.Text := 'Кликер запущен.'
        SetTimer this.watchCallback, 100
        SetTimer this.tickCallback, -1
    }
    Stop(*) {
        SetTimer this.tickCallback, 0
        SetTimer this.watchCallback, 0
        this.running := false
        this.status.Text := 'Кликер остановлен'
    }
    Watch() {
        if this.running && !this.Allowed()
            this.Stop()
    }
    Tick() {
        if !this.Allowed() {
            this.Stop()
            return
        }
        if !this.running
            return
        try {
            SendEvent '{Click ' this.activeButton '}'
            this.count += 1
            if Mod(this.count, 10) = 1
                this.status.Text := 'Кликер работает. Интервал: ' this.interval ' мс.'
            SetTimer this.tickCallback, -this.interval
        } catch as err {
            this.Stop()
            this.status.Text := 'Кликер остановлен: ' err.Message
        }
    }
}
