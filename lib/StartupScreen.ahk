class StartupScreen {
    __New(title, detail) {
        this.gui := Gui('-Caption +Border +AlwaysOnTop +ToolWindow', 'Binder by Hatiksu')
        Theme.Window(this.gui)
        this.gui.AddPicture('Background' this.gui.BackColor ' x10 y10 w64 h64', Resources.Get('assets\Binder.ico'))
        heading := Theme.Add(this.gui, 'Text', 'x80 y26 w368 h36', title)
        Theme.Font(heading, 's16 w700')
        this.detail := Theme.Add(this.gui, 'Text', 'x24 y84 w424 h42', detail)
        bar := this.gui.AddProgress('x24 y142 w424 h5 +0x8 c765DFF Background303033')
        SendMessage 0x40A, 1, 25, bar
        this.gui.Show('Hide w472 h174')
        DllCall('AnimateWindow', 'ptr', this.gui.Hwnd, 'uint', 120, 'uint', 0x80000)
        this.gui.Show('NoActivate')
    }
    Close() {
        DllCall('AnimateWindow', 'ptr', this.gui.Hwnd, 'uint', 120, 'uint', 0x90000)
        this.gui.Destroy()
    }
}
