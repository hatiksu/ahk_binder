class CommandLayout {
    __New(app) {
        this.app := app
        this.buffer := ''
        this.target := 0
        this.lastOriginal := ''
        this.hook := InputHook('V I1')
        this.hook.KeyOpt('{Space}{Enter}{Backspace}{Esc}{Tab}{Left}{Right}{Up}{Down}{Home}{End}{Delete}', 'N')
        this.hook.OnChar := this.Char.Bind(this)
        this.hook.OnKeyDown := this.Key.Bind(this)
        this.hook.Start()
        this.watchCallback := this.Watch.Bind(this)
        SetTimer this.watchCallback, 50
    }
    static Convert(text) {
        if !RegExMatch(text, '^/[А-Яа-яЁё][А-Яа-яЁё0-9_]*$')
            return text
        return '/' TriggerIndex.Layout(SubStr(text, 2))
    }
    Reset() {
        this.buffer := ''
        this.hook.KeyOpt('{Space}{Enter}', '-S')
    }
    Watch() {
        if this.buffer != '' && (!this.app.context() || WinExist('A') != this.target || GetKeyState('LButton', 'P') || GetKeyState('RButton', 'P') || GetKeyState('Ctrl', 'P') || GetKeyState('Alt', 'P'))
            this.Reset()
    }
    Char(hook, chars) {
        if !this.app.context() {
            this.Reset()
            return
        }
        if WinExist('A') != this.target
            this.Reset()
        for character in StrSplit(chars) {
            if character = '/' {
                this.buffer := '/', this.target := WinExist('A')
            } else if this.buffer != '' && RegExMatch(character, '^[А-Яа-яЁёA-Za-z0-9_]$')
                this.buffer .= character
            else
                this.Reset()
        }
        this.hook.KeyOpt('{Space}{Enter}', this.buffer != '' && CommandLayout.Convert(this.buffer) != this.buffer ? 'S' : '-S')
    }
    Key(hook, vk, sc) {
        if this.buffer = ''
            return
        if vk = 8 {
            this.buffer := SubStr(this.buffer, 1, -1)
            if this.buffer = '' || CommandLayout.Convert(this.buffer) = this.buffer
                this.hook.KeyOpt('{Space}{Enter}', '-S')
            return
        }
        if vk = 32 || vk = 13 {
            original := this.buffer, target := this.target
            translated := CommandLayout.Convert(original)
            suppressed := translated != original
            this.Reset()
            if !suppressed
                return
            this.lastOriginal := original
            previousLevel := A_SendLevel
            SendLevel 0
            try {
                if this.app.context() && WinExist('A') = target {
                    SendInput '{BS ' StrLen(original) '}'
                    TextInput.Put(translated, target)
                }
                SendInput vk = 13 ? '{Enter}' : '{Space}'
            } finally
                SendLevel previousLevel
        } else if vk = 27 || vk = 9 || vk = 46 || vk >= 33 && vk <= 40
            this.Reset()
    }
}
