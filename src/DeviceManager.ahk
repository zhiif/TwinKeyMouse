#Requires AutoHotkey v2.0

; Enumerates mice via Windows Raw Input and tracks which mouse handle sent the last input
class DeviceManager {
    config := ""
    connected := Map()     ; id -> true
    handleToId := Map()    ; hDevice -> id
    lastMouseId := ""
    lastSignature := "-"
    onInputPress := ""     ; callback(btnNum, deviceId)

    __New(configStore, onInputPress := "") {
        this.config := configStore
        this.onInputPress := onInputPress
    }

    RegisterRawInput(hwnd) {
        ; RIDEV_INPUTSINK (0x00000100) receives mouse input even when window is unfocused
        rid := Buffer(A_PtrSize = 8 ? 16 : 12, 0)
        NumPut("UShort", 1, rid, 0)     ; usUsagePage = Generic Desktop
        NumPut("UShort", 2, rid, 2)     ; usUsage = Mouse
        NumPut("UInt", 0x00000100, rid, 4) ; dwFlags = RIDEV_INPUTSINK
        NumPut("Ptr", hwnd, rid, 8)
        DllCall("RegisterRawInputDevices", "Ptr", rid, "UInt", 1, "UInt", rid.Size)
    }

    HandleWmInput(wParam, lParam) {
        sz := 0
        hdrSize := A_PtrSize = 8 ? 24 : 16
        DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", 0, "UInt*", &sz, "UInt", hdrSize)
        if !sz
            return
        buf := Buffer(sz, 0)
        if (DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", buf, "UInt*", &sz, "UInt", hdrSize) < 0)
            return

        dwType := NumGet(buf, 0, "UInt")
        if (dwType != 0) ; 0 = RIM_TYPEMOUSE
            return

        hDevice := NumGet(buf, 8, "Ptr")
        if this.handleToId.Has(hDevice)
            this.lastMouseId := this.handleToId[hDevice]

        ; Check side button flags in RAWMOUSE (offset hdrSize + 4)
        usButtonFlags := NumGet(buf, hdrSize + 4, "UShort")
        if (this.onInputPress) {
            if (usButtonFlags & 0x0040) ; RI_MOUSE_BUTTON_4_DOWN (XButton1 / Backward)
                (this.onInputPress)(5, this.lastMouseId)
            if (usButtonFlags & 0x0100) ; RI_MOUSE_BUTTON_5_DOWN (XButton2 / Forward)
                (this.onInputPress)(4, this.lastMouseId)
        }
    }

    Scan() {
        itemSize := A_PtrSize * 2
        count := 0
        DllCall("GetRawInputDeviceList", "Ptr", 0, "UInt*", &count, "UInt", itemSize)
        if !count
            return false

        buf := Buffer(count * itemSize, 0)
        n := DllCall("GetRawInputDeviceList", "Ptr", buf, "UInt*", &count, "UInt", itemSize, "Int")
        if (n < 0)
            return false

        newConn := Map()
        newHandles := Map()
        sig := ""

        Loop n {
            pos := (A_Index - 1) * itemSize
            if (NumGet(buf, pos + A_PtrSize, "UInt") != 0)
                continue
            hDev := NumGet(buf, pos, "Ptr")
            path := this._GetDevicePath(hDev)
            if !RegExMatch(path, "i)VID[_&]([0-9A-F]+).*?PID[_&]([0-9A-F]+)", &m)
                continue

            id := StrUpper(m[1] "-" m[2])
            connType := this._DetectConnType(path)

            if !this.config.devices.Has(id) {
                prodName := this._GetProductName(path, id, connType)
                if RegExMatch(prodName, "i)\bkeyboard\b")
                    continue
                this.config.EnsureDevice(id, prodName, connType)
            } else {
                this.config.EnsureDevice(id, "", connType)
            }

            newHandles[hDev] := id

            if !newConn.Has(id) {
                newConn[id] := true
                sig .= id "|"
            }
        }

        this.handleToId := newHandles
        this.connected := newConn
        changed := (sig != this.lastSignature)
        this.lastSignature := sig
        return changed
    }

    _DetectConnType(path) {
        if RegExMatch(path, "i)(BTHENUM|BTHLE|00001812|VID&02)")
            return "Bluetooth"
        return "USB / Dongle"
    }

    _GetDevicePath(hDev) {
        len := 0
        DllCall("GetRawInputDeviceInfoW", "Ptr", hDev, "UInt", 0x20000007, "Ptr", 0, "UInt*", &len)
        if !len
            return ""
        buf := Buffer(len * 2, 0)
        DllCall("GetRawInputDeviceInfoW", "Ptr", hDev, "UInt", 0x20000007, "Ptr", buf, "UInt*", &len)
        return StrGet(buf, "UTF-16")
    }

    _GetProductName(path, id, connType) {
        name := ""
        h := DllCall("CreateFileW", "Str", path, "UInt", 0, "UInt", 3, "Ptr", 0, "UInt", 3, "UInt", 0, "Ptr", 0, "Ptr")
        if (h != -1) {
            buf := Buffer(512, 0)
            if DllCall("hid\HidD_GetProductString", "Ptr", h, "Ptr", buf, "UInt", 508, "Char")
                name := Trim(StrGet(buf, "UTF-16"))
            DllCall("CloseHandle", "Ptr", h)
        }
        if (name != "")
            return name
        return (connType = "Bluetooth" ? "Bluetooth Mouse " : "Mouse ") id
    }
}
