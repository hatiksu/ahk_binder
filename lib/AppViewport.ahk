class AppViewport {
    __New(g, width := 1180, height := 746) {
        this.gui := g
        this.hwnd := g.Hwnd
        g.Opt('+0x300000')
        this.dpi := A_ScreenDPI / 96
        this.fullWidth := Round(width * this.dpi)
        this.fullHeight := Round(height * this.dpi)
        this.x := 0, this.y := 0
        this.maxX := 0, this.maxY := 0
        this.updating := false
        this.positions := Map()
        this.Capture()
        this.scrollCallback := this.Scroll.Bind(this)
        this.wheelCallback := this.Wheel.Bind(this)
        OnMessage(0x114, this.scrollCallback)
        OnMessage(0x115, this.scrollCallback)
        OnMessage(0x20A, this.wheelCallback)
        this.sizeCallback := this.Size.Bind(this)
        g.OnEvent('Size', this.sizeCallback)
        Theme.Dark(g)
    }
    Dispose() {
        OnMessage(0x114, this.scrollCallback, 0)
        OnMessage(0x115, this.scrollCallback, 0)
        OnMessage(0x20A, this.wheelCallback, 0)
        this.gui.OnEvent('Size', this.sizeCallback, 0)
    }
    Capture() {
        child := DllCall('GetWindow', 'ptr', this.hwnd, 'uint', 5, 'ptr')
        while child {
            rect := Buffer(16)
            DllCall('GetWindowRect', 'ptr', child, 'ptr', rect)
            DllCall('MapWindowPoints', 'ptr', 0, 'ptr', this.hwnd, 'ptr', rect, 'uint', 2)
            this.positions[child] := [NumGet(rect, 0, 'int'), NumGet(rect, 4, 'int')]
            child := DllCall('GetWindow', 'ptr', child, 'uint', 2, 'ptr')
        }
    }
    WorkArea() {
        monitor := DllCall('MonitorFromWindow', 'ptr', DllCall('GetForegroundWindow', 'ptr'), 'uint', 2, 'ptr')
        info := Buffer(40)
        NumPut('uint', 40, info)
        if !DllCall('GetMonitorInfoW', 'ptr', monitor, 'ptr', info)
            return {left: 0, top: 0, right: A_ScreenWidth, bottom: A_ScreenHeight}
        return {left: NumGet(info, 20, 'int'), top: NumGet(info, 24, 'int'), right: NumGet(info, 28, 'int'), bottom: NumGet(info, 32, 'int')}
    }
    Show(area := 0, hidden := false) {
        if !area
            area := this.WorkArea()
        width := Max(1, Min(this.fullWidth, area.right - area.left - 32))
        height := Max(1, Min(this.fullHeight, area.bottom - area.top - 32))
        this.gui.Show('Hide w' Floor(width / this.dpi) ' h' Floor(height / this.dpi))
        this.Update()
        rect := Buffer(16)
        DllCall('GetWindowRect', 'ptr', this.hwnd, 'ptr', rect)
        outerWidth := NumGet(rect, 8, 'int') - NumGet(rect, 0, 'int')
        outerHeight := NumGet(rect, 12, 'int') - NumGet(rect, 4, 'int')
        x := area.left + Max(0, Floor((area.right - area.left - outerWidth) / 2))
        y := area.top + Max(0, Floor((area.bottom - area.top - outerHeight) / 2))
        DllCall('SetWindowPos', 'ptr', this.hwnd, 'ptr', 0, 'int', x, 'int', y, 'int', 0, 'int', 0, 'uint', 0x15)
        if !hidden
            this.gui.Show()
    }
    Size(g, state, width, height) {
        if state != -1
            this.Update()
    }
    Bar(axis, total, page, position) {
        info := Buffer(28, 0)
        NumPut('uint', 28, 'uint', 7, 'int', 0, 'int', total - 1, 'uint', Max(1, page), 'int', position, info)
        DllCall('SetScrollInfo', 'ptr', this.hwnd, 'int', axis, 'ptr', info, 'int', true)
    }
    Update() {
        if this.updating
            return
        this.updating := true
        try {
            loop 3 {
                rect := Buffer(16)
                DllCall('GetClientRect', 'ptr', this.hwnd, 'ptr', rect)
                this.width := NumGet(rect, 8, 'int'), this.height := NumGet(rect, 12, 'int')
                this.maxX := Max(0, this.fullWidth - this.width)
                this.maxY := Max(0, this.fullHeight - this.height)
                this.Bar(0, this.fullWidth, this.width, Min(this.x, this.maxX))
                this.Bar(1, this.fullHeight, this.height, Min(this.y, this.maxY))
            }
            this.SetOffset(this.x, this.y)
        } finally
            this.updating := false
    }
    SetOffset(x, y) {
        this.x := Max(0, Min(this.maxX, Round(x)))
        this.y := Max(0, Min(this.maxY, Round(y)))
        batch := DllCall('BeginDeferWindowPos', 'int', this.positions.Count, 'ptr')
        for hwnd, position in this.positions {
            if DllCall('IsWindow', 'ptr', hwnd)
                batch := DllCall('DeferWindowPos', 'ptr', batch, 'ptr', hwnd, 'ptr', 0, 'int', position[1] - this.x, 'int', position[2] - this.y, 'int', 0, 'int', 0, 'uint', 0x15, 'ptr')
            if !batch
                throw OSError(A_LastError, , 'Не удалось прокрутить окно')
        }
        if batch
            DllCall('EndDeferWindowPos', 'ptr', batch)
        this.Bar(0, this.fullWidth, this.width, this.x)
        this.Bar(1, this.fullHeight, this.height, this.y)
        DllCall('RedrawWindow', 'ptr', this.hwnd, 'ptr', 0, 'ptr', 0, 'uint', 0x85)
    }
    Scroll(wp, lp, msg, hwnd) {
        if hwnd != this.hwnd || lp
            return
        axis := msg = 0x114 ? 0 : 1
        current := axis = 0 ? this.x : this.y
        page := axis = 0 ? this.width : this.height
        command := wp & 65535
        switch command {
            case 0: current -= Round(36 * this.dpi)
            case 1: current += Round(36 * this.dpi)
            case 2: current -= Max(1, page - 40)
            case 3: current += Max(1, page - 40)
            case 4, 5:
                info := Buffer(28, 0)
                NumPut('uint', 28, 'uint', 16, info)
                DllCall('GetScrollInfo', 'ptr', hwnd, 'int', axis, 'ptr', info)
                current := NumGet(info, 24, 'int')
            case 6: current := 0
            case 7: current := axis = 0 ? this.maxX : this.maxY
        }
        this.SetOffset(axis = 0 ? current : this.x, axis = 1 ? current : this.y)
        return 0
    }
    Wheel(wp, lp, msg, hwnd) {
        if hwnd != this.hwnd && DllCall('GetParent', 'ptr', hwnd, 'ptr') != this.hwnd
            return
        if hwnd != this.hwnd {
            className := WinGetClass(hwnd)
            if className = 'SysListView32' || className = 'Edit' && (DllCall('GetWindowLongPtr', 'ptr', hwnd, 'int', -16, 'ptr') & 4)
                return
        }
        delta := (wp >> 16) & 65535
        if delta >= 32768
            delta -= 65536
        horizontal := (wp & 4) || !this.maxY
        if horizontal && !this.maxX || !horizontal && !this.maxY
            return
        step := delta / 120 * 70 * this.dpi
        this.SetOffset(this.x - (horizontal ? step : 0), this.y - (horizontal ? 0 : step))
        return 0
    }
}
