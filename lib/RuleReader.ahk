class RuleReader {
    __New() {
        this.gui := Gui('-Caption +Border +Resize +MinSize760x500', 'Правила - Binder by Hatiksu')
        Theme.Window(this.gui)
        this.title := Theme.Add(this.gui, 'Text', 'x28 y22 w850 h40 BackgroundTrans', '')
        Theme.Font(this.title, 's16 w700')
        this.title.OnEvent('Click', (*) => PostMessage(0xA1, 2, 0, , this.gui))
        this.close := Theme.Button(this.gui, 'x934 y22 w38 h32', '×')
        this.close.OnEvent('Click', (*) => this.gui.Hide())
        this.gui.OnEvent('Close', (*) => this.gui.Hide())
        this.gui.OnEvent('Escape', (*) => this.gui.Hide())
        this.host := this.gui.AddActiveX('x20 y78 w960 h602', 'Shell.Explorer')
        this.browser := this.host.Value
        this.browser.Silent := true
        this.browser.Navigate('about:blank')
        this.gui.OnEvent('Size', this.Resize.Bind(this))
    }
    Resize(g, state, width, height) {
        if state = -1
            return
        this.host.Move(20, 78, width - 40, height - 98)
        this.close.Move(width - 66, 22)
        this.title.Move(, , width - 115)
    }
    static Escape(text) {
        return StrReplace(StrReplace(StrReplace(StrReplace(text, '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;')
    }
    static Html(topic, query, source) {
        bg := Theme.MapColor('1D1D1F'), card := Theme.MapColor('222224'), edge := Theme.MapColor('424245')
        accent := Theme.MapColor('B7A5FF'), text := Theme.MapColor('EEEEF2'), muted := Theme.MapColor('A9A9B3')
        html := '<!doctype html><html><head><meta http-equiv="X-UA-Compatible" content="IE=edge"><meta charset="utf-8"><style>body{margin:0;padding:22px 26px;background:#' bg ';color:#' text ';font-family:' Theme.family ',sans-serif;font-size:' Round(15 * Theme.scale / 100) 'px;line-height:1.7}html{scrollbar-face-color:#' card ';scrollbar-track-color:#' bg ';scrollbar-arrow-color:#' text ';scrollbar-highlight-color:#' edge ';scrollbar-shadow-color:#' bg '}h1{font-size:26px;margin:0 0 10px}p{margin:0;white-space:pre-wrap;word-wrap:break-word}.meta{color:#' muted ';font-size:12px;margin-bottom:24px}.card{background:#' card ';border:1px solid #' edge ';border-radius:12px;padding:22px 26px;margin-bottom:16px}.number{color:#' accent ';font-size:21px;font-weight:bold;margin-bottom:12px}.selected{border:2px solid #' accent '}mark{background:#' accent ';color:#111;padding:1px 3px;border-radius:3px}</style></head><body><div class="meta">' this.Escape(source) '</div>'
        for index, block in Rules.Blocks(topic.text) {
            selected := query != '' && Rules.Matches(topic.short ' ' topic.title ' ' block.text, query)
            body := Trim(block.text)
            if InStr(body, block.number) = 1
                body := LTrim(SubStr(body, StrLen(block.number) + 1), '. `r`n`t')
            html .= '<div id="p' index '" class="card' (selected ? ' selected' : '') '"><div class="number">' this.Escape(block.number) '</div><p>' this.Escape(body) '</p></div>'
        }
        return html '</body></html>'
    }
    Open(topic, query, position, source) {
        this.title.Text := topic.title
        deadline := A_TickCount + 2000
        while this.browser.ReadyState != 4 && A_TickCount < deadline
            Sleep 10
        document := this.browser.Document
        document.open()
        document.write(RuleReader.Html(topic, query, source))
        document.close()
        this.gui.Show((this.HasOwnProp('shown') ? '' : 'w1000 h700') (A_Args.Length && A_Args[1] = '--check' ? ' Hide' : ''))
        this.shown := true
        SetTimer this.ScrollTo.Bind(this, topic.text, position), -100
    }
    ScrollTo(text, position) {
        if position <= 0
            return
        try {
            for index, block in Rules.Blocks(text)
                if block.position = position {
                    this.browser.Document.getElementById('p' index).scrollIntoView(true)
                    break
                }
        }

    }
}
