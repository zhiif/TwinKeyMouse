#Requires AutoHotkey v2.0

; Minimal, reliable JSON helper for AutoHotkey v2
class Json {
    static Stringify(val) {
        if IsObject(val) {
            if val is Array {
                out := "["
                for i, item in val
                    out .= (i > 1 ? "," : "") this.Stringify(item)
                return out "]"
            }
            if val is Map {
                out := "{"
                first := true
                for k, v in val {
                    out .= (first ? "" : ",") this.Stringify(String(k)) ":" this.Stringify(v)
                    first := false
                }
                return out "}"
            }
            ; Plain object
            out := "{"
            first := true
            for k, v in val.OwnProps() {
                out .= (first ? "" : ",") this.Stringify(String(k)) ":" this.Stringify(v)
                first := false
            }
            return out "}"
        }
        if (val is Integer || val is Float)
            return String(val)
        s := String(val)
        s := StrReplace(s, "\", "\\")
        s := StrReplace(s, '"', '\"')
        s := StrReplace(s, "`r", "\r")
        s := StrReplace(s, "`n", "\n")
        s := StrReplace(s, "`t", "\t")
        return '"' s '"'
    }

    static Parse(str) {
        pos := 1
        len := StrLen(str)
        return this._ParseVal(str, &pos, len)
    }

    static _SkipWs(str, &pos, len) {
        while (pos <= len) {
            ch := SubStr(str, pos, 1)
            if (ch = " " || ch = "`t" || ch = "`r" || ch = "`n")
                pos++
            else
                break
        }
    }

    static _ParseVal(str, &pos, len) {
        this._SkipWs(str, &pos, len)
        if (pos > len)
            return ""
        ch := SubStr(str, pos, 1)
        if (ch = "{")
            return this._ParseObj(str, &pos, len)
        if (ch = "[")
            return this._ParseArr(str, &pos, len)
        if (ch = '"')
            return this._ParseStr(str, &pos, len)
        if (SubStr(str, pos, 4) = "true") {
            pos += 4
            return true
        }
        if (SubStr(str, pos, 5) = "false") {
            pos += 5
            return false
        }
        if (SubStr(str, pos, 4) = "null") {
            pos += 4
            return ""
        }
        if RegExMatch(SubStr(str, pos), "^-?\d+(?:\.\d+)?", &m) {
            pos += StrLen(m[0])
            return InStr(m[0], ".") ? Float(m[0]) : Integer(m[0])
        }
        return ""
    }

    static _ParseStr(str, &pos, len) {
        pos++ ; skip opening quote
        out := ""
        while (pos <= len) {
            ch := SubStr(str, pos, 1)
            pos++
            if (ch = '"')
                return out
            if (ch = "\") {
                esc := SubStr(str, pos, 1)
                pos++
                switch esc {
                    case '"', "\", "/": out .= esc
                    case "n": out .= "`n"
                    case "r": out .= "`r"
                    case "t": out .= "`t"
                    case "u":
                        hex := SubStr(str, pos, 4)
                        pos += 4
                        out .= Chr(Integer("0x" hex))
                    default: out .= esc
                }
            } else {
                out .= ch
            }
        }
        return out
    }

    static _ParseObj(str, &pos, len) {
        pos++ ; skip {
        obj := Map()
        this._SkipWs(str, &pos, len)
        if (SubStr(str, pos, 1) = "}") {
            pos++
            return obj
        }
        while (pos <= len) {
            this._SkipWs(str, &pos, len)
            k := this._ParseStr(str, &pos, len)
            this._SkipWs(str, &pos, len)
            if (SubStr(str, pos, 1) = ":")
                pos++
            v := this._ParseVal(str, &pos, len)
            obj[k] := v
            this._SkipWs(str, &pos, len)
            ch := SubStr(str, pos, 1)
            pos++
            if (ch = "}")
                break
        }
        return obj
    }

    static _ParseArr(str, &pos, len) {
        pos++ ; skip [
        arr := []
        this._SkipWs(str, &pos, len)
        if (SubStr(str, pos, 1) = "]") {
            pos++
            return arr
        }
        while (pos <= len) {
            arr.Push(this._ParseVal(str, &pos, len))
            this._SkipWs(str, &pos, len)
            ch := SubStr(str, pos, 1)
            pos++
            if (ch = "]")
                break
        }
        return arr
    }
}
