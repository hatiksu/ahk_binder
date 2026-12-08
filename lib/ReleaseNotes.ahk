class ReleaseNotes {
    __New(g, options) {
        this.host := g.AddActiveX(options, 'Shell.Explorer')
        this.browser := this.host.Value
        this.browser.Silent := true
        this.browser.Navigate('about:blank')
        this.text := ''
        this.Value := ''
    }
    Value {
        get => this.text
        set {
            this.text := value
            deadline := A_TickCount + 2000
            while this.browser.ReadyState != 4 && A_TickCount < deadline
                Sleep 10
            focus := DllCall('GetFocus', 'ptr')
            foreground := DllCall('GetForegroundWindow', 'ptr')
            document := this.browser.Document
            document.open()
            document.write(ReleaseNotes.Html(value))
            document.close()
            if focus && DllCall('IsWindow', 'ptr', focus) && foreground = DllCall('GetForegroundWindow', 'ptr') && DllCall('IsChild', 'ptr', this.host.Hwnd, 'ptr', DllCall('GetFocus', 'ptr'))
                DllCall('SetFocus', 'ptr', focus)
        }
    }
    static Inline(text) {
        text := RuleReader.Escape(text)
        text := RegExReplace(text, '\[([^\]]+)\]\(https?://[^)]+\)', '$1')
        text := RegExReplace(text, '\*\*(.+?)\*\*', '<strong>$1</strong>')
        return RegExReplace(text, Chr(96) '([^' Chr(96) ']+)' Chr(96), '<code>$1</code>')
    }
    static Html(text) {
        bg := Theme.MapColor('19191B'), foreground := Theme.MapColor('EEEEF2'), muted := Theme.MapColor('A9A9B3')
        output := '<!doctype html><html><head><meta http-equiv="X-UA-Compatible" content="IE=edge"><style>body{margin:0;padding:12px 16px;background:#' bg ';color:#' foreground ';font:15px/1.65 ' Theme.family ',sans-serif}p{margin:0 0 15px}h3{font-size:17px;margin:0 0 12px}ul{margin:0 0 15px;padding-left:22px}li{margin:0 0 8px}code{font-family:Consolas,monospace;color:#' Theme.MapColor('B7A5FF') '}html{scrollbar-face-color:#' Theme.MapColor('303033') ';scrollbar-track-color:#' bg ';scrollbar-arrow-color:#' foreground '}</style></head><body>'
        for paragraph in StrSplit(StrReplace(text, '`r'), '`n`n') {
            if RegExMatch(Trim(paragraph), 'i)^(?:Поддержка в Discord[.]?|\[Поддержка в Discord\]\(https://discord\.gg/[^)]+\)[.]?)$')
                continue
            if Trim(paragraph) = ''
                continue
            if RegExMatch(paragraph, '^#{1,6}\s+(.+)$', &heading)
                output .= '<h3>' this.Inline(heading[1]) '</h3>'
            else if RegExMatch(paragraph, '^[-*] ') {
                output .= '<ul>'
                for line in StrSplit(paragraph, '`n')
                    output .= '<li>' this.Inline(RegExReplace(line, '^[-*] ', '')) '</li>'
                output .= '</ul>'
            } else
                output .= '<p>' StrReplace(this.Inline(paragraph), '`n', '<br>') '</p>'
        }
        return output '</body></html>'
    }
}
