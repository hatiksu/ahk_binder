class RulesPanel {
    __New(rules, g, options) {
        this.rules := rules
        this.host := g.AddActiveX(options, 'Shell.Explorer')
        this.browser := this.host.Value
        this.browser.Silent := true
        this.browser.Navigate('about:blank')
        ComObjConnect(this.browser, this)
    }
    TitleChange(title, *) {
        if RegExMatch(title, '^rule:(\d+)$', &match) {
            row := Integer(match[1])
            if row >= 1 && row <= this.rules.rows.Length && row != this.rules.currentRow {
                this.rules.currentRow := row
                SetTimer this.rules.Read.Bind(this.rules), -1
            }
        }
    }
    static Highlight(html, query) {
        pattern := ''
        for term in StrSplit(Trim(query), ' ') {
            if StrLen(term) < 2
                continue
            escaped := ''
            for char in StrSplit(RuleReader.Escape(term))
                escaped .= (InStr('\.^$|?*+()[]{}', char) ? '\' : '') char
            pattern .= (pattern = '' ? '' : '|') escaped
        }
        if pattern = ''
            return html
        result := '', position := 1
        while RegExMatch(html, '(<[^>]+>)|([^<]+)', &match, position) {
            result .= match[1] != '' ? match[1] : RegExReplace(match[2], 'i)(' pattern ')', '<span class="hit">$0</span>')
            position := match.Pos + match.Len
        }
        return result
    }
    Render() {
        r := this.rules
        focus := DllCall('GetFocus', 'ptr')
        foreground := DllCall('GetForegroundWindow', 'ptr')
        queryText := r.query.Value
        caretStart := Buffer(4), caretEnd := Buffer(4)
        if focus = r.query.Hwnd
            SendMessage 0xB0, caretStart.Ptr, caretEnd.Ptr, r.query
        this.navOffset := 0
        if this.HasOwnProp('lastQuery') && this.lastQuery = r.query.Value
            try this.navOffset := this.browser.Document.getElementById('navigation').scrollTop
        this.lastQuery := r.query.Value
        bg := Theme.MapColor('19191B'), card := Theme.MapColor('222224'), ink := Theme.MapColor('EEEEF2'), muted := Theme.MapColor('A9A9B3'), accent := Theme.MapColor('B7A5FF'), border := Theme.MapColor('333335')
        html := '<!doctype html><html><head><meta http-equiv="X-UA-Compatible" content="IE=edge"><style>*{box-sizing:border-box}html,body{height:100%;margin:0;overflow:hidden}body{background:#' bg ';color:#' ink ';font:' Round(14 * Theme.scale / 100) 'px/1.6 ' Theme.family ',sans-serif}a{color:inherit;text-decoration:none}.nav{position:absolute;left:0;top:0;bottom:0;width:28%;height:100%;overflow:auto;padding-right:12px;border-right:1px solid #' border '}.nav a{display:block;padding:12px;margin:0 0 7px;border-radius:8px;word-wrap:break-word;background:#' card '}.nav a:hover,.nav a.active{background:#' Theme.MapColor('302848') ';color:#' accent '}.group-title{font-size:12px;font-weight:bold;padding:12px 10px 8px;opacity:.75}.result-title{font-weight:600}.nav small{display:block;color:#' muted ';font-size:11px;margin-top:5px}.reader{position:absolute;left:31%;right:0;top:0;bottom:0;height:100%;overflow:auto;padding:0 20px 30px}.title{font-size:22px;line-height:1.35;margin:0 0 12px}.section-heading{font-size:19px;margin:24px 0 12px;line-height:1.4}.rule{padding:14px 12px;border-left:3px solid transparent;border-bottom:1px solid #' border ';word-wrap:break-word}.number{display:inline-block;color:#' accent ';font-weight:bold;font-size:16px;margin:0 8px 6px 0}.rule-list{margin:12px 0;padding-left:24px}.rule-list li{margin:4px 0}.penalty,.label{color:#ff857a}.found{background:#' card ';border-left-color:#' accent ';border-radius:6px}.muted{color:#' muted '}select{width:100%;background:#' card ';color:#' ink ';border:1px solid #' border ';padding:8px;margin:0 0 16px}.hit{background:#' Theme.MapColor('302848') ';color:#' accent '}html{scrollbar-face-color:#' border ';scrollbar-track-color:#' bg ';scrollbar-arrow-color:#' muted '}</style></head><body><div id="navigation" class="nav">'
        previousTopic := 0
        for row, entry in r.rows {
            topic := r.catalog[entry.index]
            numbered := entry.HasOwnProp('number')
            if numbered && previousTopic != entry.index
                html .= '<div class="group-title">' RuleReader.Escape(topic.title) '</div>'
            previousTopic := entry.index
            label := numbered ? entry.number : topic.title
            html .= '<a href="#" class="' (row = r.currentRow ? 'active' : '') '" onclick="document.title=' Chr(39) 'rule:' row Chr(39) ';return false">'
            html .= '<span class="result-title">' RuleReader.Escape(label) '</span>'
            if numbered {
                snippet := Trim(RegExReplace(RegExReplace(entry.text, '(?m)^## ', ''), '^\s*\d+(?:\.\d+)+[.)]?\s*', ''))
                html .= '<small>' RuleReader.Escape(SubStr(RegExReplace(snippet, '\s+', ' '), 1, 150)) '...</small>'
            }
            html .= '</a>'
        }
        html .= '</div><div id="reader" class="reader">'
        target := ''
        if r.rows.Length {
            entry := r.rows[r.currentRow], topic := r.catalog[entry.index]
            html .= '<h1 class="title">' RuleReader.Escape(topic.title) '</h1><select id="chapters" onchange="if(this.value)document.getElementById(this.value).scrollIntoView(true)"><option value="">Перейти к главе</option></select>'
            for index, block in Rules.Blocks(topic.text) {
                found := entry.HasOwnProp('number') && Trim(r.query.Value) != '' && Rules.Matches(topic.short ' ' topic.title ' ' block.text, Trim(r.query.Value))
                if block.position = entry.position
                    target := 'p' index
                html .= '<div id="p' index '" class="rule' (found ? ' found' : '') '">'
                body := Trim(block.text)
                if block.number != 'Введение' && InStr(body, block.number) = 1 {
                    html .= '<div class="number">' RuleReader.Escape(block.number) '</div>'
                    body := LTrim(SubStr(body, StrLen(block.number) + 1), '. `r`n`t')
                }
                html .= RulesPanel.Highlight(RuleReader.Format(body), r.query.Value) '</div>'
            }
        } else
            html .= '<h1 class="title">Ничего не найдено</h1><p class="muted">Попробуй другое слово или номер пункта, например 5.10 ОПП.</p>'
        html .= '</div><script>var hs=document.getElementById("reader").getElementsByTagName("h2"),sel=document.getElementById("chapters");if(sel){if(!hs.length)sel.style.display="none";for(var i=0;i<hs.length;i++){hs[i].id="chapter"+i;var o=document.createElement("option");o.value=hs[i].id;o.text=hs[i].innerText;sel.add(o);}}</script></body></html>'
        deadline := A_TickCount + 2000
        while this.browser.ReadyState != 4 && A_TickCount < deadline
            Sleep 10
        document := this.browser.Document
        document.open()
        document.write(html)
        document.close()
        currentFocus := DllCall('GetFocus', 'ptr')
        if focus = r.query.Hwnd && foreground = DllCall('GetForegroundWindow', 'ptr') && (currentFocus = focus || DllCall('IsChild', 'ptr', this.host.Hwnd, 'ptr', currentFocus) || !currentFocus) {
            DllCall('SetFocus', 'ptr', focus)
            if r.query.Value = queryText
                SendMessage 0xB1, NumGet(caretStart, 0, 'uint'), NumGet(caretEnd, 0, 'uint'), r.query
        }
        this.target := target
        SetTimer this.Scroll.Bind(this), -100
    }
    Scroll() {
        try {
            this.browser.Document.getElementById('navigation').scrollTop := this.navOffset
            if this.target != ''
                this.browser.Document.getElementById(this.target).scrollIntoView(true)
        }
    }
}
