class Resources {
    static standalone := false
    static AppDir := RegExMatch(A_ScriptDir, 'i)\\src$') ? SubStr(A_ScriptDir, 1, -4) : A_ScriptDir
    static root := this.AppDir
    static Get(path) {
        return this.root '\' StrReplace(path, '/', '\')
    }
    static Prepare() {
    }
}
