class TriggerIndex {
    static Layout(text) {
        latin := "qwertyuiop[]asdfghjkl;'zxcvbnm,./``"
        russian := 'йцукенгшщзхъфывапролджэячсмитьбю.ё'
        cyrillic := RegExMatch(text, '[А-Яа-яЁё]')
        source := cyrillic ? russian : latin
        target := cyrillic ? latin : russian
        result := ''
        for character in StrSplit(StrLower(text)) {
            position := InStr(source, character, true)
            result .= position ? SubStr(target, position, 1) : character
        }
        return result
    }
    static Registrations(entries, reserved := '') {
        result := [], used := Map()
        used.CaseSense := false
        if reserved != ''
            used[reserved] := true
        for item in entries {
            used[item.key] := true
            result.Push({key: item.key, item: item})
        }
        for item in entries {
            alias := this.Layout(item.key)
            if alias != item.key && !used.Has(alias) {
                used[alias] := true
                result.Push({key: alias, item: item})
            }
        }
        for item in entries {
            if !RegExMatch(item.text, '^/([A-Za-z][A-Za-z0-9_]*)', &command)
                continue
            alias := '/' this.Layout(command[1])
            if !used.Has(alias) && alias != '/' command[1] {
                used[alias] := true
                result.Push({key: alias, item: {text: '/' command[1] '{space}', options: ''}})
            }
        }
        return result
    }
    static Search(entries, query, category, favorites, favoriteOnly) {
        query := Trim(StrLower(query))
        queries := query = '' ? [] : [query, this.Layout(query)]
        buckets := []
        loop 7
            buckets.Push([])
        for item in entries {
            if favoriteOnly && !favorites.Has(item.key)
                continue
            if category != 'Все категории' && category != item.category
                continue
            rank := query = '' ? 1 : 8
            key := StrLower(item.key)
            plain := RegExReplace(key, '^[^\p{L}\p{N}]+')
            for term in queries {
                score := key = term || plain = term ? 1
                    : InStr(key, term) = 1 || InStr(plain, term) = 1 ? 2
                    : InStr(key, term) ? 3 : InStr(item.text, term) ? 4
                    : InStr(item.category, term) ? 5 : 8
                rank := Min(rank, score)
            }
            if rank <= buckets.Length
                buckets[rank].Push(item)
        }
        result := []
        for bucket in buckets
            for item in bucket
                result.Push(item)
        return result
    }
}
