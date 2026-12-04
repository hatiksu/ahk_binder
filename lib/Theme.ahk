class Theme {
    static items := Map()
    static proc := 0
    static panels := []
    static rowImages := []
    static listColumns := Map()
    static listData := Map()

    static palettes := Map('Фиолетовая', ['765DFF', 'B7A5FF', '302848'], 'Синяя', ['397DD1', '9AC7FF', '20354E'], 'Зелёная', ['287D64', '9CDEC5', '203B32'], 'Янтарная', ['9C641F', 'F5CF92', '403321'])
    static name := 'Фиолетовая'
    static family := 'Segoe UI'
    static scale := 100
    static Configure(ini) {
        name := IniRead(ini, 'Appearance', 'Theme', 'Фиолетовая')
        this.name := this.palettes.Has(name) ? name : 'Фиолетовая'
        family := IniRead(ini, 'Appearance', 'Font', 'Segoe UI')
        this.family := InStr('|Segoe UI|Arial|Tahoma|Verdana|Consolas|', '|' family '|') ? family : 'Segoe UI'
        try this.scale := Max(85, Min(120, Integer(IniRead(ini, 'Appearance', 'Scale', '100'))))
        catch
            this.scale := 100
    }
    static surfaces := Map('Фиолетовая', ['1D1926', '17141F', '282232', '221D2D', '352D42', '4A405A', 'F0EBFA', 'B5A8C7', '231E2E'], 'Синяя', ['141E2D', '101824', '1F2D41', '192638', '2D405B', '405A78', 'EDF3FC', 'A4B6CE', '1A283B'], 'Зелёная', ['15231D', '101C17', '20352B', '1A2C24', '2C493A', '426652', 'EAF5EE', 'A4C0AF', '1B2E24'], 'Янтарная', ['271F17', '1E1812', '362B20', '2D231A', '4C3B29', '6B5339', 'FAF0E5', 'CABAAB', '2E241A'])
    static Options(options) {
        position := 1
        while RegExMatch(options, 'i)(?:Background|(?<![\w])c)([0-9a-f]{6})(?=\s|$)', &match, position) {
            color := this.MapColor(match[1])
            options := SubStr(options, 1, match.Pos(1) - 1) color SubStr(options, match.Pos(1) + 6)
            position := match.Pos + match.Len
        }
        return options
    }
    static Add(g, type, options := '', value := '') {
        control := g.Add(type, this.Options(options), value)
        if type = 'Text' && InStr(options, 'BackgroundTrans') {
            control.GetPos(&x, &y, &width, &height)
            panelCount := this.panels.Length
            loop panelCount {
                index := panelCount - A_Index + 1
                panel := this.panels[index]
                try hwnd := panel.Hwnd
                catch {
                    this.panels.RemoveAt(index)
                    continue
                }
                if !DllCall('IsWindow', 'ptr', hwnd) || panel.Gui.Hwnd != g.Hwnd
                    continue
                panel.GetPos(&px, &py, &pw, &ph)
                if x >= px && y >= py && x + width <= px + pw && y + height <= py + ph {
                    control.Opt('Background' this.MapColor(this.items[panel.Hwnd].color))
                    break
                }
            }
        }
        return control
    }
    static Opt(control, options) {
        control.Opt(this.Options(options))
    }
    static MapColor(color) {
        color := StrUpper(color)
        surface := this.surfaces[this.name]
        groups := ['|1D1D1F|', '|1B1B1D|1B1B1E|', '|19191B|19191F|222224|242427|1C1C1F|', '|171719|161618|18181A|252527|', '|303033|303034|3A3A3E|', '|333335|343436|424245|45454F|', '|EEEEF2|EAEAEF|DEDEE7|E6E6ED|', '|A9A9B1|A9A9B3|B8B8C0|8F8F9B|9999A8|9999A5|9393A2|', '|202023|']
        for index, group in groups
            if InStr(group, '|' color '|')
                return surface[index]
        palette := this.palettes[this.name]
        if color = '765DFF' || color = '876FFF' || color = '8870FF' || color = '9B85FF'
            return palette[1]
        if InStr('|B7A5FF|B9A5FF|B49FFF|A695EC|AA96FF|B2A4DC|D8C9FF|D8D0FF|B7A4FF|A99AFF|B6A2FF|', '|' StrUpper(color) '|')
            return palette[2]
        if color = '302848' || color = '50416F' || color = '292338'
            return palette[3]
        return color
    }
    static Font(control, options := '', family := '') {
        if RegExMatch(options, '(?:^|\s)s(\d+(?:\.\d+)?)', &size)
            options := SubStr(options, 1, size.Pos(1) - 1) Round(Number(size[1]) * this.scale / 100, 1) SubStr(options, size.Pos(1) + size.Len(1))
        if RegExMatch(options, '(?:^|\s)c([0-9A-Fa-f]{6})', &color)
            options := StrReplace(options, color[1], this.MapColor(color[1]))
        control.SetFont(options, family = '' ? this.family : family)
    }

    static TextFits(control) {
        dc := DllCall('GetDC', 'ptr', control.Hwnd, 'ptr')
        font := DllCall('SendMessageW', 'ptr', control.Hwnd, 'uint', 0x31, 'uptr', 0, 'ptr', 0, 'ptr')
        previous := DllCall('SelectObject', 'ptr', dc, 'ptr', font, 'ptr')
        size := Buffer(8)
        DllCall('GetTextExtentPoint32W', 'ptr', dc, 'str', control.Text, 'int', StrLen(control.Text), 'ptr', size)
        DllCall('SelectObject', 'ptr', dc, 'ptr', previous)
        DllCall('ReleaseDC', 'ptr', control.Hwnd, 'ptr', dc)
        bounds := Buffer(16)
        DllCall('GetClientRect', 'ptr', control.Hwnd, 'ptr', bounds)
        return NumGet(size, 0, 'int') + 6 <= NumGet(bounds, 8, 'int') && NumGet(size, 4, 'int') <= NumGet(bounds, 12, 'int')
    }
    static FitBrand(control) {
        loop 17 {
            this.Font(control, 's' (15 - (A_Index - 1) * 0.5) ' w700 italic')
            if this.TextFits(control)
                break
        }
    }

    static Button(g, options, text, color := '303033') {
        c := g.AddButton(options ' +0x4000000', text)
        c.SetFont('w600')
        return this.Attach(c, color, false)
    }

    static Panel(g, options, color) {
        c := Theme.Add(g, 'Text', options ' +0x4000000', '')
        this.panels.Push(c)
        return this.Attach(c, color, true)
    }

    static Icon(g, options, name, tint := 'AA96FF', background := '1D1D1F') {
        c := Theme.Add(g, 'Text', options ' +0x4000000', '')
        this.Attach(c, background, true)
        this.items[c.Hwnd].decoration := name
        this.items[c.Hwnd].tint := tint
        return c
    }

    static Restack() {
        panelCount := this.panels.Length
        loop panelCount {
            index := panelCount - A_Index + 1
            c := this.panels[index]
            try hwnd := c.Hwnd
            catch {
                this.panels.RemoveAt(index)
                continue
            }
            if DllCall('IsWindow', 'ptr', hwnd)
                DllCall('SetWindowPos', 'ptr', hwnd, 'ptr', 1, 'int', 0, 'int', 0, 'int', 0, 'int', 0, 'uint', 0x13)
        }
    }

    static Attach(c, color, panel) {
        if !this.proc
            this.proc := CallbackCreate(this.Subclass.Bind(this), '', 6)
        this.items[c.Hwnd] := {control: c, color: color, selected: false, panel: panel, hover: false}
        this.items[c.Hwnd].nav := false
        if !DllCall('comctl32\SetWindowSubclass', 'ptr', c.Hwnd, 'ptr', this.proc, 'uptr', 1, 'uptr', 0)
            throw Error('Не удалось создать элемент интерфейса')
        return c
    }

    static Color(hex) {
        n := Integer('0x' this.MapColor(hex))
        return ((n & 255) << 16) | (n & 65280) | ((n >> 16) & 255)
    }

    static Subclass(hwnd, msg, wp, lp, id, data) {
        Critical 100
        if !this.items.Has(hwnd)
            return DllCall('comctl32\DefSubclassProc', 'ptr', hwnd, 'uint', msg, 'uptr', wp, 'ptr', lp, 'ptr')
        item := this.items[hwnd]
        if item.HasOwnProp('keyPicker') {
            picker := item.keyPicker
            if (msg = 0x100 || msg = 0x104) && picker.active {
                scan := (lp >> 16) & 255
                if lp & 0x1000000
                    scan |= 256
                picker.KeyDown(wp, scan)
                return 0
            }
            if msg = 8 && picker.active
                picker.Cancel()
        }
        if msg = 0xF {
            this.Paint(hwnd, item)
            return 0
        }
        if msg = 0x14
            return 1
        if msg = 0x200 && !item.panel && !item.hover {
            item.hover := true
            track := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
            NumPut('uint', track.Size, 'uint', 2, 'ptr', hwnd, track)
            DllCall('TrackMouseEvent', 'ptr', track)
            DllCall('InvalidateRect', 'ptr', hwnd, 'ptr', 0, 'int', false)
        }
        if msg = 0x2A3 {
            item.hover := false
            DllCall('InvalidateRect', 'ptr', hwnd, 'ptr', 0, 'int', false)
        }
        if msg = 0x82 {
            DllCall('comctl32\RemoveWindowSubclass', 'ptr', hwnd, 'ptr', this.proc, 'uptr', id)
            this.items.Delete(hwnd)
            panelCount := this.panels.Length
            loop panelCount {
                index := panelCount - A_Index + 1
                if this.panels[index] = item.control
                    this.panels.RemoveAt(index)
            }
        }
        result := DllCall('comctl32\DefSubclassProc', 'ptr', hwnd, 'uint', msg, 'uptr', wp, 'ptr', lp, 'ptr')
        if msg = 0xC && !item.panel
            DllCall('RedrawWindow', 'ptr', hwnd, 'ptr', 0, 'ptr', 0, 'uint', 0x101)
        if msg = 7 || msg = 8 || msg = 0x201 || msg = 0x202 || msg = 0xF3
            DllCall('InvalidateRect', 'ptr', hwnd, 'ptr', 0, 'int', false)
        return result
    }

    static Paint(hwnd, item) {
        paint := Buffer(A_PtrSize = 8 ? 72 : 64, 0)
        dc := DllCall('BeginPaint', 'ptr', hwnd, 'ptr', paint, 'ptr')
        saved := DllCall('SaveDC', 'ptr', dc, 'int')
        rect := Buffer(16)
        DllCall('GetClientRect', 'ptr', hwnd, 'ptr', rect)
        w := NumGet(rect, 8, 'int'), h := NumGet(rect, 12, 'int')
        if item.HasOwnProp('decoration') {
            background := DllCall('CreateSolidBrush', 'uint', this.Color(item.color), 'ptr')
            DllCall('FillRect', 'ptr', dc, 'ptr', rect, 'ptr', background)
            DllCall('DeleteObject', 'ptr', background)
            size := Min(w, h) - 4
            Icons.Draw(dc, item.decoration, (w - size) / 2, (h - size) / 2, size, item.tint)
            DllCall('RestoreDC', 'ptr', dc, 'int', saved)
            DllCall('EndPaint', 'ptr', hwnd, 'ptr', paint)
            return
        }
        state := item.panel ? 0 : DllCall('SendMessageW', 'ptr', hwnd, 'uint', 0xF2, 'uptr', 0, 'ptr', 0, 'ptr')
        fill := item.selected ? '302848' : item.color
        edge := item.selected ? '8870FF' : (item.panel ? '343436' : '424245')
        if item.HasOwnProp('inputFrame') {
            fill := item.color
            edge := item.selected ? '9B85FF' : '45454F'
        }
        if item.nav {
            fill := item.selected ? '161618' : item.color
            edge := fill
        }
        if item.hover && !item.selected
            fill := item.color = '765DFF' ? '876FFF' : '3A3A3E'
        if state & 4
            fill := '50416F'
        if state & 8
            edge := 'A99AFF'
        base := DllCall('CreateSolidBrush', 'uint', this.Color('1D1D1F'), 'ptr')
        DllCall('FillRect', 'ptr', dc, 'ptr', rect, 'ptr', base)
        brush := DllCall('CreateSolidBrush', 'uint', this.Color(fill), 'ptr')
        pen := DllCall('CreatePen', 'int', 0, 'int', 1, 'uint', this.Color(edge), 'ptr')
        oldBrush := DllCall('SelectObject', 'ptr', dc, 'ptr', brush, 'ptr')
        oldPen := DllCall('SelectObject', 'ptr', dc, 'ptr', pen, 'ptr')
        DllCall('RoundRect', 'ptr', dc, 'int', 0, 'int', 0, 'int', w, 'int', h, 'int', 12, 'int', 12)
        if !item.panel {
            font := DllCall('SendMessageW', 'ptr', hwnd, 'uint', 0x31, 'uptr', 0, 'ptr', 0, 'ptr')
            DllCall('SelectObject', 'ptr', dc, 'ptr', font)
            DllCall('SetBkMode', 'ptr', dc, 'int', 1)
            DllCall('SetTextColor', 'ptr', dc, 'uint', this.Color(item.selected && !item.nav ? 'B7A5FF' : 'EEEEF2'))
            textBuffer := Buffer((DllCall('GetWindowTextLengthW', 'ptr', hwnd) + 1) * 2)
            DllCall('GetWindowTextW', 'ptr', hwnd, 'ptr', textBuffer, 'int', textBuffer.Size // 2)
            rawText := StrGet(textBuffer)
            icon := Icons.Decode(rawText)
            if item.HasOwnProp('keyPicker') && icon.name = ''
                icon := {name: 'keyboard', label: rawText, trailing: false}
            if item.nav && InStr(rawText, 'Репорты')
                icon := {name: 'reports', label: 'Репорты', trailing: false}
            if icon.name != '' {
                size := Round((w < 38 ? 15 : 18) * A_ScreenDPI / 96)
                gap := Round(9 * A_ScreenDPI / 96)
                measured := Buffer(8, 0)
                DllCall('GetTextExtentPoint32W', 'ptr', dc, 'str', icon.label, 'int', StrLen(icon.label), 'ptr', measured)
                total := size + (icon.label = '' ? 0 : gap + NumGet(measured, 0, 'int'))
                start := item.nav || icon.trailing ? Round(14 * A_ScreenDPI / 96) : Max(8, (w - total) / 2)
                Icons.Draw(dc, icon.name, start, (h - size) / 2, size, item.selected ? 'B9A5FF' : (item.color = '765DFF' ? 'FFFFFF' : 'BCBAC9'))
                if icon.label != '' {
                    NumPut('int', Round(start + size + gap), rect, 0)
                    NumPut('int', w - Round((icon.trailing ? 34 : 10) * A_ScreenDPI / 96), rect, 8)
                    DllCall('DrawTextW', 'ptr', dc, 'str', icon.label, 'int', -1, 'ptr', rect, 'uint', 0x8824)
                }
                if icon.trailing
                    Icons.Draw(dc, 'chevron', w - 27 * A_ScreenDPI / 96, (h - size) / 2, size, '8C899C')
            } else
                DllCall('DrawTextW', 'ptr', dc, 'ptr', textBuffer, 'int', -1, 'ptr', rect, 'uint', 0x825)
        }
        DllCall('SelectObject', 'ptr', dc, 'ptr', oldBrush)
        DllCall('SelectObject', 'ptr', dc, 'ptr', oldPen)
        DllCall('RestoreDC', 'ptr', dc, 'int', saved)
        DllCall('DeleteObject', 'ptr', base)
        DllCall('DeleteObject', 'ptr', brush)
        DllCall('DeleteObject', 'ptr', pen)
        DllCall('EndPaint', 'ptr', hwnd, 'ptr', paint)
    }

    static Select(c, selected, color := '') {
        item := this.items[c.Hwnd]
        if item.selected = selected && (color = '' || item.color = color)
            return
        item.selected := selected
        if color != ''
            item.color := color
        c.Redraw()
    }

    static Dark(c) {
        DllCall('uxtheme\SetWindowTheme', 'ptr', c.Hwnd, 'str', 'DarkMode_Explorer', 'ptr', 0)
    }

    static SingleLine(c) {
        style := DllCall('GetWindowLongPtr', 'ptr', c.Hwnd, 'int', -16, 'ptr')
        DllCall('SetWindowLongPtr', 'ptr', c.Hwnd, 'int', -16, 'ptr', style & ~0x200004, 'ptr')
        DllCall('ShowScrollBar', 'ptr', c.Hwnd, 'int', 1, 'int', false)
        DllCall('SetWindowPos', 'ptr', c.Hwnd, 'ptr', 0, 'int', 0, 'int', 0, 'int', 0, 'int', 0, 'uint', 0x37)
        this.Dark(c)
    }

    static Window(g) {
        g.BackColor := this.MapColor('1D1D1F')
        this.Font(g, 's10 cEAEAEF')
        dark := Buffer(4, 0)
        NumPut('int', 1, dark)
        DllCall('dwmapi\DwmSetWindowAttribute', 'ptr', g.Hwnd, 'uint', 20, 'ptr', dark, 'uint', 4)
        corner := Buffer(4, 0)
        NumPut('uint', 2, corner)
        DllCall('dwmapi\DwmSetWindowAttribute', 'ptr', g.Hwnd, 'uint', 33, 'ptr', corner, 'uint', 4)
    }

    static List(c, columns) {
        SendMessage 0x1036, 1, 0, c
        images := DllCall('comctl32\ImageList_Create', 'int', 1, 'int', Round(36 * A_ScreenDPI / 96), 'uint', 0x20, 'int', 1, 'int', 1, 'ptr')
        c.SetImageList(images, 1)
        this.rowImages.Push(images)
        this.listColumns[c.Hwnd] := columns
        if this.listData.Has(c.Hwnd)
            this.listData.Delete(c.Hwnd)
        c.OnNotify(-12, this.ListDraw.Bind(this))
    }

    static SetListData(c, rows) {
        this.listData[c.Hwnd] := rows
    }

    static ListDraw(c, notification) {
        Critical 100
        stageOffset := A_PtrSize = 8 ? 24 : 12
        stage := NumGet(notification, stageOffset, 'uint')
        if stage = 1 {
            dc := NumGet(notification, A_PtrSize = 8 ? 32 : 16, 'ptr')
            this.PaintList(c, dc)
            return 4
        }
    }

    static ListMessage(c, message, wp := 0, lp := 0) {
        return DllCall('SendMessageW', 'ptr', c.Hwnd, 'uint', message, 'uptr', wp, 'ptr', lp, 'ptr')
    }

    static ListText(c, row, column) {
        text := Buffer(65536, 0)
        item := Buffer(A_PtrSize = 8 ? 88 : 60, 0)
        NumPut('int', column, item, 8)
        NumPut('ptr', text.Ptr, item, A_PtrSize = 8 ? 24 : 20)
        NumPut('int', text.Size // 2, item, A_PtrSize = 8 ? 32 : 24)
        this.ListMessage(c, 0x1073, row, item.Ptr)
        return StrGet(text)
    }

    static PaintList(c, dc) {
        saved := DllCall('SaveDC', 'ptr', dc, 'int')
        bounds := Buffer(16)
        DllCall('GetClientRect', 'ptr', c.Hwnd, 'ptr', bounds)
        width := NumGet(bounds, 8, 'int')
        brushes := []
        for color in ['1C1C1F', '202023', '302848']
            brushes.Push(DllCall('CreateSolidBrush', 'uint', this.Color(color), 'ptr'))
        DllCall('FillRect', 'ptr', dc, 'ptr', bounds, 'ptr', brushes[1])
        font := DllCall('SendMessageW', 'ptr', c.Hwnd, 'uint', 0x31, 'uptr', 0, 'ptr', 0, 'ptr')
        DllCall('SelectObject', 'ptr', dc, 'ptr', font)
        DllCall('SetBkMode', 'ptr', dc, 'int', 1)
        top := this.ListMessage(c, 0x1027)
        visible := this.ListMessage(c, 0x1028) + 1
        cached := this.listData.Get(c.Hwnd, 0)
        count := cached ? cached.Length : this.ListMessage(c, 0x1004)
        widths := []
        loop this.listColumns[c.Hwnd]
            widths.Push(this.ListMessage(c, 0x101D, A_Index - 1))
        offset := DllCall('GetScrollPos', 'ptr', c.Hwnd, 'int', 0)
        loop Min(visible, count - top) {
            row := top + A_Index - 1
            rect := Buffer(16, 0)
            this.ListMessage(c, 0x100E, row, rect.Ptr)
            y := NumGet(rect, 4, 'int'), bottom := NumGet(rect, 12, 'int')
            NumPut('int', 0, rect, 0)
            NumPut('int', width, rect, 8)
            selected := this.ListMessage(c, 0x102C, row, 2) & 2
            brush := selected ? brushes[3] : brushes[1 + Mod(row, 2)]
            DllCall('FillRect', 'ptr', dc, 'ptr', rect, 'ptr', brush)
            DllCall('SetTextColor', 'ptr', dc, 'uint', this.Color(selected ? 'CDBFFF' : 'DEDEE7'))
            x := -offset
            for column, cellWidth in widths {
                text := cached ? cached[row + 1][column] : this.ListText(c, row, column - 1)
                NumPut('int', x + 14, 'int', y, 'int', x + cellWidth - 12, 'int', bottom, rect)
                DllCall('DrawTextW', 'ptr', dc, 'str', text, 'int', -1, 'ptr', rect, 'uint', 0x8824)
                x += cellWidth
            }
        }
        DllCall('RestoreDC', 'ptr', dc, 'int', saved)
        for brush in brushes
            DllCall('DeleteObject', 'ptr', brush)
    }
}
