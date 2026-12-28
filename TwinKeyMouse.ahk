#Requires AutoHotkey v2.0
#SingleInstance Force

;@Ahk2Exe-SetName TwinKey Mouse
;@Ahk2Exe-SetDescription TwinKey Mouse — Side-Button Remapper
;@Ahk2Exe-SetVersion 1.0.4.0
;@Ahk2Exe-SetProductVersion 1.0.4.0
;@Ahk2Exe-SetCompanyName Silentia Labs
;@Ahk2Exe-SetCopyright Copyright © 2026 Silentia Labs
;@Ahk2Exe-SetOrigFilename TwinKeyMouse.exe

#Include "%A_ScriptDir%\lib\WebView2.ahk"
#Include "%A_ScriptDir%\src\Json.ahk"
#Include "%A_ScriptDir%\src\ConfigStore.ahk"
#Include "%A_ScriptDir%\src\DeviceManager.ahk"
#Include "%A_ScriptDir%\src\HotkeyEngine.ahk"

; Globals
global APP_VERSION := "1.0.4"
global UPDATE_API_URL := "https://silentialabs.my.id/software/TwinKeyMouse/version.json"
global FALLBACK_UPDATE_URL := "https://silentialabs.my.id/software/TwinKeyMouse/"
global assetRoot := InitAssetRoot()
global cfg := ConfigStore(A_ScriptDir)

InitAssetRoot() {
    if !A_IsCompiled
        return A_ScriptDir
    root := EnvGet("LOCALAPPDATA") "\TwinKeyMouse\runtime"
    DirCreate(root "\assets")
    DirCreate(root "\ui")
    FileInstall("assets\logo.ico", root "\assets\logo.ico", 1)
    FileInstall("assets\logo.png", root "\assets\logo.png", 1)
    FileInstall("assets\creator.gif", root "\assets\creator.gif", 1)
    FileInstall("assets\silentialabs.png", root "\assets\silentialabs.png", 1)
    FileInstall("ui\index.html", root "\ui\index.html", 1)
    return root
}

; Optional Run as Administrator elevation if enabled in Settings
if (Integer(cfg.settings["runAsAdmin"]) && !A_IsAdmin) {
    try {
        args := (A_Args.Length && A_Args[1] = "/tray") ? "/tray" : ""
        Run '*RunAs "' A_ScriptFullPath '" ' args
        ExitApp()
    }
}

global devMgr := DeviceManager(cfg, OnRawMouseButton)
global engine := HotkeyEngine(cfg, devMgr)
global lastActiveHwnd := 0

; Tray setup
if FileExist(assetRoot "\assets\logo.ico")
    TraySetIcon(assetRoot "\assets\logo.ico")

A_TrayMenu.Delete()
A_TrayMenu.Add("Buka", (*) => ShowMainWindow())
A_TrayMenu.Add("Stop / Lanjut (F8)", (*) => TogglePause())
A_TrayMenu.Add("Tampilkan yang disembunyikan", (*) => ShowAllHidden())
A_TrayMenu.Add("Tentang", (*) => ShowAboutWindow())
A_TrayMenu.Add()
A_TrayMenu.Add("Keluar", (*) => ExitClean())
A_TrayMenu.Default := "Buka"

; Main Window (Frameless / Custom Title Bar, Fixed 920 x 560)
global app := Gui("-Caption -Border", "TwinKey Mouse")
engine.appHwnd := app.Hwnd
app.BackColor := "000000"
app.OnEvent("Close", (*) => (engine.uiCapturing := false, app.Hide()))
app.OnEvent("Size", (g, minMax, w, h) => (minMax != -1 && IsSet(wv) ? wv.FitToGui() : 0))

DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", app.Hwnd, "Int", 20, "Int*", 1, "Int", 4)
DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", app.Hwnd, "Int", 33, "Int*", 2, "Int", 4) ; Rounded corners on Win11

; Embed WebView2
global wv := WebView2Host(app, A_ScriptDir "\data\webview2", OnWebViewReady, OnWebMessage)
uiUrl := "file:///" StrReplace(assetRoot "\ui\index.html", "\", "/")
wv.Navigate(uiUrl)

; Raw Input & Safety Hooks
devMgr.RegisterRawInput(app.Hwnd)
OnMessage(0x00FF, (wParam, lParam, *) => devMgr.HandleWmInput(wParam, lParam))
OnExit((*) => ExitClean(false))

devMgr.Scan()
SetTimer(PeriodicTick, 1000)
SetTimer(WatchActiveWindow, 200)

; Global Pause Hotkey (F8)
F8:: TogglePause()

if !(A_Args.Length && A_Args[1] = "/tray")
    app.Show("w920 h560")

; ---------------- Functions ----------------

ShowMainWindow() {
    app.Show("w920 h560")
    PushStateToUi()
}

ShowAboutWindow() {
    ShowMainWindow()
    wv.PostJson(Json.Stringify(Map("type", "navigate", "page", "about")))
}

OnWebViewReady() {
    PushStateToUi()
}

PeriodicTick() {
    if devMgr.Scan()
        PushStateToUi()
}

WatchActiveWindow() {
    global lastActiveHwnd
    hwnd := WinActive("A")
    if (hwnd != lastActiveHwnd) {
        lastActiveHwnd := hwnd
        engine.ReleaseAll()
    }
}

TogglePause() {
    engine.paused := !engine.paused
    if (engine.paused)
        engine.ReleaseAll()
    A_IconTip := "TwinKey Mouse: " (engine.paused ? "Stop" : "Aktif")
    PushStateToUi()
}

ShowAllHidden() {
    for id, d in cfg.devices {
        if (d.mode = "Sembunyi") {
            d.mode := "Driver"
            cfg.SaveDevice(id)
        }
    }
    PushStateToUi()
}

OnRawMouseButton(btnNum, devId) {
    if !DllCall("IsWindowVisible", "Ptr", app.Hwnd)
        return
    if (engine.uiCapturing && WinActive("ahk_id " app.Hwnd)) {
        payload := Map("type", "buttonPress", "button", btnNum, "deviceId", devId)
        wv.PostJson(Json.Stringify(payload))
    }
}

PushStateToUi() {
    if !IsSet(wv)
        return
    devList := []
    for id, d in cfg.devices {
        devList.Push(Map(
            "id", id,
            "name", d.nama,
            "mode", d.mode,
            "conn", d.conn,
            "scope", d.scope,
            "btn4", d.btn4,
            "btn5", d.btn5,
            "connected", devMgr.connected.Has(id)
        ))
    }
    state := Map(
        "type", "state",
        "paused", engine.paused,
        "isAdmin", A_IsAdmin ? true : false,
        "settings", cfg.settings,
        "devices", devList
    )
    wv.PostJson(Json.Stringify(state))
}

OnWebMessage(jsonStr) {
    msg := Json.Parse(jsonStr)
    if !(msg is Map) || !msg.Has("action")
        return

    act := msg["action"]
    switch act {
        case "ready":
            PushStateToUi()

        case "windowDrag":
            DllCall("ReleaseCapture")
            PostMessage(0x0112, 0xF012, 0, app.Hwnd) ; WM_SYSCOMMAND + SC_MOVE

        case "windowMinimize":
            app.Minimize()

        case "windowClose":
            engine.uiCapturing := false
            app.Hide()

        case "openUrl":
            url := msg.Has("url") ? Trim(msg["url"]) : ""
            if RegExMatch(url, "^https?://")
                try Run(url)

        case "togglePause":
            TogglePause()

        case "setCapturing":
            engine.uiCapturing := msg.Has("value") ? !!msg["value"] : false
            if (engine.uiCapturing)
                engine.ReleaseAll()

        case "setMode":
            id := msg["id"]
            if cfg.devices.Has(id) {
                cfg.devices[id].mode := msg["mode"]
                cfg.SaveDevice(id)
                engine.ReleaseAll()
                PushStateToUi()
            }

        case "rename":
            id := msg["id"]
            newName := Trim(msg["name"])
            if (cfg.devices.Has(id) && newName != "") {
                cfg.devices[id].nama := newName
                cfg.SaveDevice(id)
                PushStateToUi()
            }

        case "hide":
            id := msg["id"]
            if cfg.devices.Has(id) {
                cfg.devices[id].mode := "Sembunyi"
                cfg.SaveDevice(id)
                engine.ReleaseAll()
                PushStateToUi()
            }

        case "showAllHidden":
            ShowAllHidden()

        case "delete":
            id := msg["id"]
            if !devMgr.connected.Has(id) {
                cfg.DeleteDevice(id)
                PushStateToUi()
            }

        case "copyProfile":
            if cfg.CopyProfile(msg["targetId"], msg["sourceId"])
                PushStateToUi()

        case "resetMapping":
            id := msg["id"]
            if cfg.devices.Has(id) {
                cfg.devices[id].btn4 := "Mati"
                cfg.devices[id].btn5 := "Mati"
                cfg.devices[id].scope := "global"
                cfg.SaveDevice(id)
                engine.ReleaseAll()
                PushStateToUi()
            }

        case "setMapping":
            id := msg["id"]
            btn := Integer(msg["button"])
            val := msg["value"]
            if cfg.devices.Has(id) {
                if (btn = 4)
                    cfg.devices[id].btn4 := val
                else if (btn = 5)
                    cfg.devices[id].btn5 := val
                cfg.devices[id].mode := "Custom"
                cfg.SaveDevice(id)
                engine.ReleaseAll()
                PushStateToUi()
            }

        case "setScope":
            id := msg["id"]
            if cfg.devices.Has(id) {
                cfg.devices[id].scope := msg["scope"]
                cfg.SaveDevice(id)
                engine.ReleaseAll()
                PushStateToUi()
            }

        case "browseExe":
            id := msg["id"]
            app.Opt("+OwnDialogs")
            picked := FileSelect(3, "", "Pilih Aplikasi (.exe)", "Program (*.exe)")
            if (picked != "" && cfg.devices.Has(id)) {
                SplitPath(picked, &exeName)
                cfg.devices[id].scope := exeName
                cfg.SaveDevice(id)
                PushStateToUi()
            }

        case "listRunningApps":
            apps := []
            seen := Map()
            for hwnd in WinGetList() {
                try {
                    title := WinGetTitle(hwnd)
                    exe := WinGetProcessName(hwnd)
                    if (title != "" && exe != "" && exe != "TwinKeyMouse.exe" && !seen.Has(exe)) {
                        seen[exe] := true
                        apps.Push(Map("exe", exe, "title", SubStr(title, 1, 45)))
                    }
                }
            }
            wv.PostJson(Json.Stringify(Map("type", "runningApps", "apps", apps)))

        case "saveSettings":
            s := msg["settings"]
            if (s is Map) {
                for k, v in s
                    cfg.settings[k] := v
                cfg.SaveSettings()
                SyncAutostart(Integer(cfg.settings["autostart"]))
                PushStateToUi()
            }

        case "restartAsAdmin":
            try {
                Run '*RunAs "' A_ScriptFullPath '"'
                ExitClean()
            }

        case "checkUpdate":
            CheckForUpdates()

        case "downloadAndUpdate":
            dlUrl := msg.Has("downloadUrl") ? Trim(String(msg["downloadUrl"])) : ""
            DownloadAndUpdate(dlUrl)
    }
}

CheckForUpdates() {
    global APP_VERSION, UPDATE_API_URL, FALLBACK_UPDATE_URL
    try {
        http := ComObject("WinHttp.WinHttpRequest.5.1")
        http.SetTimeouts(4000, 4000, 4000, 5000)
        http.Open("GET", UPDATE_API_URL, false)
        http.SetRequestHeader("User-Agent", "TwinKeyMouse/" APP_VERSION)
        http.SetRequestHeader("Accept", "application/json")
        http.Send()

        if (http.Status = 200) {
            data := Json.Parse(http.ResponseText)
            rawVer := (data is Map && data.Has("version")) ? data["version"] : ((data is Map && data.Has("tag_name")) ? data["tag_name"] : "")
            if (rawVer != "") {
                latest := LTrim(Trim(String(rawVer)), "vV")
                url := data.Has("url") ? String(data["url"]) : (data.Has("html_url") ? String(data["html_url"]) : FALLBACK_UPDATE_URL)
                dlUrl := data.Has("downloadUrl") ? String(data["downloadUrl"]) : ""
                if (latest != "" && VerCompare(latest, APP_VERSION) > 0) {
                    wv.PostJson(Json.Stringify(Map("type", "updateResult", "status", "available", "current", APP_VERSION, "latest", latest, "url", url, "downloadUrl", dlUrl)))
                    return
                }
                wv.PostJson(Json.Stringify(Map("type", "updateResult", "status", "latest", "current", APP_VERSION, "url", url)))
                return
            }
        }
    }
    wv.PostJson(Json.Stringify(Map("type", "updateResult", "status", "unavailable", "current", APP_VERSION, "url", FALLBACK_UPDATE_URL)))
}

DownloadAndUpdate(downloadUrl) {
    global APP_VERSION, FALLBACK_UPDATE_URL
    if !RegExMatch(downloadUrl, "^https?://") {
        wv.PostJson(Json.Stringify(Map("type", "updateDownloadStatus", "status", "error", "url", FALLBACK_UPDATE_URL)))
        return
    }
    Loop Files, A_Temp "\TwinKeyMouse-Setup-*.exe"
        try FileDelete(A_LoopFileFullPath)
    tmpExe := A_Temp "\TwinKeyMouse-Setup-" A_TickCount ".exe"
    try {
        wv.PostJson(Json.Stringify(Map("type", "updateDownloadStatus", "status", "downloading")))
        http := ComObject("WinHttp.WinHttpRequest.5.1")
        http.SetTimeouts(5000, 10000, 15000, 60000)
        http.Open("GET", downloadUrl, false)
        http.SetRequestHeader("User-Agent", "TwinKeyMouse/" APP_VERSION)
        http.Send()

        if (http.Status = 200) {
            stream := ComObject("ADODB.Stream")
            stream.Type := 1
            stream.Open()
            stream.Write(http.ResponseBody)
            stream.SaveToFile(tmpExe, 2)
            stream.Close()

            if (FileExist(tmpExe) && FileGetSize(tmpExe) > 100000) {
                f := FileOpen(tmpExe, "r")
                b1 := f.ReadUChar()
                b2 := f.ReadUChar()
                f.Close()
                if (b1 = 0x4D && b2 = 0x5A) {
                    wv.PostJson(Json.Stringify(Map("type", "updateDownloadStatus", "status", "installing")))
                    Sleep(150)
                    Run('"' tmpExe '" /autoupdate /dir="' A_ScriptDir '"')
                    Sleep(300)
                    ExitClean(true)
                    return
                }
            }
        }
    }
    if FileExist(tmpExe)
        try FileDelete(tmpExe)
    wv.PostJson(Json.Stringify(Map("type", "updateDownloadStatus", "status", "error", "url", FALLBACK_UPDATE_URL)))
}

SyncAutostart(enable) {
    lnk := A_Startup "\TwinKey Mouse.lnk"
    if (enable) {
        icon := FileExist(assetRoot "\assets\logo.ico") ? assetRoot "\assets\logo.ico" : ""
        try FileCreateShortcut(A_ScriptFullPath, lnk, A_ScriptDir, "/tray", "TwinKey Mouse", icon)
    } else {
        if FileExist(lnk)
            try FileDelete(lnk)
    }
}

ExitClean(doExit := true) {
    engine.ReleaseAll()
    if IsSet(wv)
        wv.Close()
    if (doExit)
        ExitApp()
}
