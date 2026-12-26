#Requires AutoHotkey v2.0

; Dynamic hotkey engine with per-mouse isolation, per-app (.exe) scope, and anti-stuck key release
class HotkeyEngine {
    config := ""
    devMgr := ""
    paused := false
    uiCapturing := false
    appHwnd := 0
    heldKeys := Map() ; mouseBtn ("XButton1"|"XButton2") -> target ahk key held down

    __New(configStore, deviceManager) {
        this.config := configStore
        this.devMgr := deviceManager
        this._RegisterHotkeys()
    }

    _RegisterHotkeys() {
        HotIf (*) => this.IsButtonActive(4)
        Hotkey "*XButton2", (*) => this._OnDown("XButton2", 4), "On"
        Hotkey "*XButton2 up", (*) => this._OnUp("XButton2"), "On"

        HotIf (*) => this.IsButtonActive(5)
        Hotkey "*XButton1", (*) => this._OnDown("XButton1", 5), "On"
        Hotkey "*XButton1 up", (*) => this._OnUp("XButton1"), "On"
        HotIf
    }

    _GetActiveCustomDevice() {
        if (this.paused || (this.uiCapturing && this.appHwnd && WinActive("ahk_id " this.appHwnd)))
            return ""

        useIso := Integer(this.config.settings["isolation"])
        if (useIso && this.devMgr.lastMouseId != "") {
            id := this.devMgr.lastMouseId
            if this.devMgr.connected.Has(id) && this.config.devices.Has(id) {
                d := this.config.devices[id]
                if (d.mode = "Custom")
                    return d
            }
            return ""
        }

        ; Fallback when isolation is off: first connected Custom device
        for id, _ in this.devMgr.connected {
            if this.config.devices.Has(id) && this.config.devices[id].mode = "Custom"
                return this.config.devices[id]
        }
        return ""
    }

    IsButtonActive(btnNum) {
        d := this._GetActiveCustomDevice()
        if !IsObject(d)
            return false

        target := (btnNum = 4) ? d.btn4 : d.btn5
        if (target = "" || target = "Mati" || target = "Mati (Default)")
            return false

        if (d.scope != "global" && d.scope != "") {
            if !WinActive("ahk_exe " d.scope)
                return false
        }
        return true
    }

    _OnDown(mouseBtn, btnNum) {
        d := this._GetActiveCustomDevice()
        if !IsObject(d)
            return
        spec := (btnNum = 4) ? d.btn4 : d.btn5
        ahkSpec := this._ToAhkSpec(spec)
        if (ahkSpec = "")
            return

        if (ahkSpec.isCombo) {
            SendInput ahkSpec.send
        } else {
            if !this.heldKeys.Has(mouseBtn) || this.heldKeys[mouseBtn] != ahkSpec.key {
                this.heldKeys[mouseBtn] := ahkSpec.key
                SendInput "{Blind}{" ahkSpec.key " down}"
            }
        }
    }

    _OnUp(mouseBtn) {
        if this.heldKeys.Has(mouseBtn) {
            k := this.heldKeys[mouseBtn]
            this.heldKeys.Delete(mouseBtn)
            SendInput "{Blind}{" k " up}"
        }
    }

    ReleaseAll() {
        for _, k in this.heldKeys {
            try SendInput "{" k " up}"
        }
        this.heldKeys.Clear()
    }

    _ToAhkSpec(label) {
        s := Trim(label)
        if (s = "" || s = "Mati" || s = "Mati (Default)")
            return ""

        ; Quick aliases
        switch s {
            case "Media Play/Pause": return { isCombo: true, send: "{Media_Play_Pause}" }
            case "Vol +": return { isCombo: true, send: "{Volume_Up}" }
            case "Vol -": return { isCombo: true, send: "{Volume_Down}" }
            case "Forward": return { isCombo: false, key: "XButton2" }
            case "Backward": return { isCombo: false, key: "XButton1" }
        }

        if (s != "+" && InStr(s, "+")) {
            parts := StrSplit(s, "+")
            mods := ""
            key := ""
            for p in parts {
                t := Trim(p)
                switch StrLower(t) {
                    case "ctrl", "lctrl", "control", "lcontrol": mods .= "^"
                    case "alt", "lalt": mods .= "!"
                    case "shift", "lshift": mods .= "+"
                    case "win", "lwin", "meta", "os": mods .= "#"
                    default: key := this._NormalizeKey(t)
                }
            }
            if (key = "")
                return ""
            return { isCombo: true, send: mods "{" key "}" }
        }

        return { isCombo: false, key: this._NormalizeKey(s) }
    }

    _NormalizeKey(k) {
        switch StrLower(k) {
            case "lshift", "shift": return "LShift"
            case "rshift": return "RShift"
            case "lctrl", "ctrl", "control", "lcontrol": return "LCtrl"
            case "rctrl", "rcontrol": return "RCtrl"
            case "lalt", "alt": return "LAlt"
            case "ralt": return "RAlt"
            case "meta", "os", "lwin", "win": return "LWin"
            case "rwin": return "RWin"
            case "space", " ": return "Space"
            case "enter", "return": return "Enter"
            case "esc", "escape": return "Escape"
            case "tab": return "Tab"
            case "backspace": return "Backspace"
            case "delete", "del": return "Delete"
            case "insert", "ins": return "Ins"
            case "pageup", "pgup": return "PgUp"
            case "pagedown", "pgdn": return "PgDn"
            case "arrowup", "up": return "Up"
            case "arrowdown", "down": return "Down"
            case "arrowleft", "left": return "Left"
            case "arrowright", "right": return "Right"
            case "contextmenu": return "AppsKey"
            default:
                if (StrLen(k) = 1)
                    return StrLower(k)
                return k
        }
    }
}
