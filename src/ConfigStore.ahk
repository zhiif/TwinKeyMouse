#Requires AutoHotkey v2.0

; Handles reading and writing TwinKeyMouse.ini (settings + per-device profiles)
class ConfigStore {
    filePath := ""
    settings := Map(
        "theme", "dark",
        "lang", "id",
        "autostart", 0,
        "isolation", 1,
        "runAsAdmin", 0,
        "pauseKey", "F8"
    )
    devices := Map() ; id -> {nama, mode, conn, scope, btn4, btn5}

    __New(baseDir) {
        DirCreate(baseDir "\data")
        this.filePath := baseDir "\data\TwinKeyMouse.ini"
        for legacy in [baseDir "\data\ShiftMouseApp.ini", baseDir "\ShiftMouseApp.ini"] {
            if FileExist(legacy) && !FileExist(this.filePath) {
                FileMove(legacy, this.filePath)
                break
            }
        }
        this.Load()
    }

    Load() {
        if !FileExist(this.filePath)
            return
        sections := StrSplit(IniRead(this.filePath), "`n", "`r")
        for sec in sections {
            if (sec = "")
                continue
            if (sec = "Settings") {
                this.settings["theme"] := IniRead(this.filePath, "Settings", "theme", "dark")
                this.settings["lang"] := IniRead(this.filePath, "Settings", "lang", "id")
                this.settings["autostart"] := Integer(IniRead(this.filePath, "Settings", "autostart", 0))
                this.settings["isolation"] := Integer(IniRead(this.filePath, "Settings", "isolation", 1))
                this.settings["runAsAdmin"] := Integer(IniRead(this.filePath, "Settings", "runAsAdmin", 0))
                this.settings["pauseKey"] := IniRead(this.filePath, "Settings", "pauseKey", "F8")
                continue
            }
            this.devices[sec] := {
                nama: IniRead(this.filePath, sec, "nama", sec),
                mode: IniRead(this.filePath, sec, "mode", "Driver"),
                conn: IniRead(this.filePath, sec, "conn", "USB / Dongle"),
                scope: IniRead(this.filePath, sec, "scope", "global"),
                btn4: IniRead(this.filePath, sec, "btn4", "LShift"),
                btn5: IniRead(this.filePath, sec, "btn5", "Mati")
            }
        }
    }

    SaveSettings() {
        for k, v in this.settings
            IniWrite(v, this.filePath, "Settings", k)
    }

    SaveDevice(id) {
        if !this.devices.Has(id)
            return
        d := this.devices[id]
        IniWrite(d.nama, this.filePath, id, "nama")
        IniWrite(d.mode, this.filePath, id, "mode")
        IniWrite(d.conn, this.filePath, id, "conn")
        IniWrite(d.scope, this.filePath, id, "scope")
        IniWrite(d.btn4, this.filePath, id, "btn4")
        IniWrite(d.btn5, this.filePath, id, "btn5")
    }

    DeleteDevice(id) {
        if this.devices.Has(id)
            this.devices.Delete(id)
        try IniDelete(this.filePath, id)
    }

    EnsureDevice(id, defaultName, connType) {
        if !this.devices.Has(id) {
            this.devices[id] := {
                nama: defaultName,
                mode: "Driver",
                conn: connType,
                scope: "global",
                btn4: "LShift",
                btn5: "Mati"
            }
            this.SaveDevice(id)
        } else if (this.devices[id].conn != connType && connType != "") {
            this.devices[id].conn := connType
            this.SaveDevice(id)
        }
    }

    CopyProfile(targetId, sourceId) {
        if !this.devices.Has(targetId) || !this.devices.Has(sourceId)
            return false
        src := this.devices[sourceId]
        dst := this.devices[targetId]
        dst.mode := "Custom"
        dst.scope := src.scope
        dst.btn4 := src.btn4
        dst.btn5 := src.btn5
        this.SaveDevice(targetId)
        return true
    }
}
