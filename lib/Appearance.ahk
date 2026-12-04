class Appearance {
    __New(app) {
        this.app := app
        this.theme := Theme.name
        this.font := Theme.family
        this.opacitySave := this.SaveOpacity.Bind(this)
        OnExit(this.SaveOpacity.Bind(this))
    }
    Build() {
        app := this.app, page := 'Оформление'
        app.pages[page] := []
        app.Card(page, 272, 102, 884, 611)
        app.Button(page, 298, 124, 180, '← К настройкам', (*) => app.ShowPage('Настройки'))
        app.Label(page, 298, 185, 360, 'Цветовая тема', 12, , 600)
        this.themeButton := app.Button(page, 298, 221, 394, this.theme ' ⌄', this.ChooseTheme.Bind(this))
        app.Label(page, 718, 185, 404, 'Шрифт', 12, , 600)
        this.fontButton := app.Button(page, 718, 221, 404, this.font ' ⌄', this.ChooseFont.Bind(this))
        app.Label(page, 298, 286, 394, 'Размер текста, %', 11)
        this.scaleField := app.RoundedInput(page, 298, 323, 180, 40, Theme.scale, true)
        app.Label(page, 718, 286, 404, 'Прозрачность счётчика репортов', 11)
        this.opacity := Theme.Add(app.window, 'Slider', 'x718 y323 w404 h40 Range35-100 ToolTip', this.ReadOpacity())
        Theme.Dark(this.opacity)
        app.pages[page].Push(this.opacity)
        this.opacityValue := app.Label(page, 718, 365, 404, this.opacity.Value '%', 10, 'B8B8C0')
        this.opacity.OnEvent('Change', this.UpdateOpacity.Bind(this))
        app.Card(page, 298, 398, 824, 118, '19191B')
        this.previewField := app.Label(page, 322, 424, 770, 'Binder by Hatiksu - пример текста', 12, , 600, 60)
        this.scaleField.OnEvent('Change', this.Preview.Bind(this))
        app.Button(page, 298, 552, 250, 'Применить', this.Save.Bind(this), true)
        app.Button(page, 566, 552, 250, 'Сбросить оформление', this.Reset.Bind(this))
        this.status := app.Label(page, 298, 620, 824, '', 10, 'B8B8C0', , 60)
    }
    UpdateOpacity(*) {
        value := this.opacity.Value
        this.opacityValue.Text := value '%'
        SetTimer this.opacitySave, -350
        for item in this.app.overlayWindows {
            if item.index = 0 && !this.app.overlayMoving
                WinSetTransColor '010203 ' Round(255 * value / 100), item.gui
        }
    }
    SaveOpacity(*) {
        if this.HasOwnProp('opacity') {
            SetTimer this.opacitySave, 0
            IniWrite this.opacity.Value, this.app.ini, 'Overlay', 'Opacity'
        }
    }
    ReadOpacity() {
        if this.HasOwnProp('opacity')
            return this.opacity.Value
        try return Max(35, Min(100, Integer(IniRead(this.app.ini, 'Overlay', 'Opacity', '100'))))
        catch
            return 100
    }
    ChooseTheme(*) {
        choices := []
        for name in Theme.palettes
            choices.Push(name)
        selected := DarkDialog.Choice('Цветовая тема', choices, this.theme)
        if selected != '' {
            this.theme := selected
            this.themeButton.Text := selected ' ⌄'
            this.Preview()
        }
    }
    ChooseFont(*) {
        selected := DarkDialog.Choice('Шрифт', ['Segoe UI', 'Arial', 'Tahoma', 'Verdana', 'Consolas'], this.font)
        if selected != '' {
            this.font := selected
            this.fontButton.Text := selected ' ⌄'
            this.Preview()
        }
    }
    Preview(*) {
        try {
            scale := Integer(this.scaleField.Value)
            if scale < 85 || scale > 120
                return
            this.previewField.SetFont('s' Round(12 * scale / 100, 1) ' w600 c' Theme.palettes[this.theme][2], this.font)
        }
    }
    Reset(*) {
        this.theme := 'Фиолетовая', this.font := 'Segoe UI'
        this.themeButton.Text := this.theme ' ⌄'
        this.fontButton.Text := this.font ' ⌄'
        this.scaleField.Value := 100
        this.opacity.Value := 100
        this.UpdateOpacity()
        this.Preview()
        this.status.Text := 'Нажми «Применить», чтобы сохранить стандартное оформление.'
    }
    Save(*) {
        if !RegExMatch(this.scaleField.Value, '^\d{2,3}$') || Integer(this.scaleField.Value) < 85 || Integer(this.scaleField.Value) > 120 {
            this.status.Text := 'Размер текста должен быть от 85 до 120%.'
            return
        }
        IniWrite this.theme, this.app.appIni, 'Appearance', 'Theme'
        IniWrite this.font, this.app.appIni, 'Appearance', 'Font'
        IniWrite this.scaleField.Value, this.app.appIni, 'Appearance', 'Scale'
        IniWrite this.opacity.Value, this.app.ini, 'Overlay', 'Opacity'
        this.app.Restart()
    }
}
