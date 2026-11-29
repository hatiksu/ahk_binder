class Resources {
    static standalone := false
    static root := A_ScriptDir
    static Get(path) {
        return this.root '\' StrReplace(path, '/', '\')
    }
    static Prepare() {
    }
}
