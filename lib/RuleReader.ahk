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
    static IsHeading(line) {
        line := Trim(line)
        if SubStr(line, 1, 3) = '## '
            return true
        if StrLen(line) > 180 || line = '' || InStr(line, '|') || RegExMatch(line, '^[-*•]\s')
            return false
        if RegExMatch(line, '^\d+\.[ \t]+\S')
            return !RegExMatch(line, ':$')
        if RegExMatch(line, '^(Исключение|Примечание|Пояснение|Пример):')
            return false
        if StrLen(line) > 130 || RegExMatch(line, '[;,.!?@=]') || RegExMatch(line, '\s[-/]\s*\d')
            return false
        return RegExMatch(line, 'i)^(Введение$|Обще[еий] |Общие |Основные |Правила |Положение |Порядок |Методы |Захват |Судебная власть$|Green zone$|Red zone$|Government$|United States Secret Service$|FIB$|LSPD / LSCSD$|SA National Guard$|Weazel News$|Приложени[ея]|Территори[ия] |Военное положение$|Границы |Обязанности |Дипломатические )') != 0
    }
    static InlineRule(line) {
        line := this.Escape(line)
        line := RegExReplace(line, 'i)\|[^\r\n]*?(?=\s(?:Исключение|Примечание|Пояснение|Пример):|$)', '<span class="penalty">$0</span>')
        line := RegExReplace(line, 'i)^(Исключение|Примечание|Пояснение|Пример):[ \t]*', '<span class="label">$1:</span> ')
        return RegExReplace(line, 'i)[ \t]+(Исключение|Примечание|Пояснение|Пример):[ \t]*', '<br><span class="label">$1:</span> ')
    }
    static Format(text) {
        output := '', listing := false, infer := false
        for line in StrSplit(StrReplace(text, '`r'), '`n') {
            line := Trim(line)
            if line = ''
                continue
            heading := this.IsHeading(line)
            note := RegExMatch(line, '^(Исключение|Примечание|Пояснение|Пример):')
            bullet := RegExMatch(line, '^[-*•]\s+(.+)$', &item)
            if listing && note {
                output .= '<br>' this.InlineRule(line)
                continue
            }
            if heading {
                if listing
                    output .= '</li></ul>'
                listing := false, infer := false
                output .= '<h2 class="section-heading">' this.Escape(RegExReplace(line, '^## ')) '</h2>'
            } else if bullet || infer && !note {
                output .= listing ? '</li><li>' : '<ul class="rule-list"><li>'
                output .= this.InlineRule(bullet ? item[1] : line)
                listing := true
            } else {
                if listing
                    output .= '</li></ul>'
                listing := false
                output .= this.InlineRule(line) '<br>'
                infer := !note && RegExMatch(line, ':$')
            }
        }
        if listing
            output .= '</li></ul>'
        return output
    }
    static Html(topic, query, source) {
        html := '<!doctype html><html><head><meta http-equiv="X-UA-Compatible" content="IE=edge"><meta charset="utf-8"><style>body{margin:0;padding:12px 18px;background:#0b0b0c;color:#f2f2f2;font-family:' Theme.family ',sans-serif;font-size:' Round(15 * Theme.scale / 100) 'px;line-height:1.65}html{scrollbar-face-color:#38383a;scrollbar-track-color:#151516;scrollbar-arrow-color:#eee;scrollbar-highlight-color:#38383a;scrollbar-shadow-color:#151516}.section-heading{display:block;font-size:1.4em;font-weight:700;margin:20px 0 10px;line-height:1.35;color:#fff}.rule{margin:0 0 4px;word-wrap:break-word}.number{font-weight:600}.penalty,.label{color:#ff533c}.found{background:#201a19}.intro{font-size:17px;font-weight:600;margin:4px 0 8px}</style></head><body>'
        for index, block in Rules.Blocks(topic.text) {
            selected := query != '' && Rules.Matches(topic.short ' ' topic.title ' ' block.text, query)
            body := Trim(block.text)
            if InStr(body, block.number) = 1
                body := LTrim(SubStr(body, StrLen(block.number) + 1), '. `r`n`t')
            prefix := block.number = 'Введение' ? '' : '<span class="number">' this.Escape(block.number) '</span> '
            html .= '<div id="p' index '" class="rule' (selected ? ' found' : '') '">' prefix this.Format(body) '</div>'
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
