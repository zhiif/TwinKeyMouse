#Requires AutoHotkey v2.0
#SingleInstance Force

;@Ahk2Exe-SetName TwinKey Mouse Uninstaller
;@Ahk2Exe-SetDescription TwinKey Mouse Uninstaller
;@Ahk2Exe-SetVersion 1.0.4.0
;@Ahk2Exe-SetProductVersion 1.0.4.0
;@Ahk2Exe-SetCompanyName Silentia Labs
;@Ahk2Exe-SetCopyright Copyright © 2026 Silentia Labs
;@Ahk2Exe-SetOrigFilename uninstall.exe

#Include "..\lib\WebView2.ahk"
#Include "..\src\Json.ahk"

silent := (A_Args.Length && A_Args[1] = "/S")
if (silent) {
    PerformUninstall(false, false)
    SelfDeleteAndExit()
}

global uninstallDone := false
global tempRoot := A_Temp "\TwinKeyMouseUninst_" A_TickCount
DirCreate(tempRoot)

if (A_IsCompiled) {
    FileInstall("uninstaller.html", tempRoot "\uninstaller.html", 1)
    FileInstall("..\assets\logo.png", tempRoot "\logo.png", 1)
    FileInstall("..\assets\logo.ico", tempRoot "\logo.ico", 1)
} else {
    FileCopy(A_ScriptDir "\uninstaller.html", tempRoot "\uninstaller.html", 1)
    FileCopy(A_ScriptDir "\..\assets\logo.png", tempRoot "\logo.png", 1)
    FileCopy(A_ScriptDir "\..\assets\logo.ico", tempRoot "\logo.ico", 1)
}

if FileExist(tempRoot "\logo.ico")
    TraySetIcon(tempRoot "\logo.ico")

global app := Gui("-Caption -Border", "Uninstall TwinKey Mouse")
app.BackColor := "09090b"
app.OnEvent("Close", (*) => CleanupAndExit())
app.OnEvent("Size", (g, minMax, w, h) => (minMax != -1 && IsSet(wv) ? wv.FitToGui() : 0))

DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", app.Hwnd, "Int", 20, "Int*", 1, "Int", 4)
DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", app.Hwnd, "Int", 33, "Int*", 2, "Int", 4)

global wv := WebView2Host(app, tempRoot "\wv2", OnReady, OnMsg)
wv.Navigate("file:///" StrReplace(tempRoot "\uninstaller.html", "\", "/"))
OnExit((*) => CleanupTemp())
app.Show("w640 h440")

OnReady() {
    wv.PostJson(Json.Stringify(Map("type", "init", "installDir", A_ScriptDir)))
}

OnMsg(jsonStr) {
    global uninstallDone
    msg := Json.Parse(jsonStr)
    if !(msg is Map) || !msg.Has("action")
        return

    switch msg["action"] {
        case "ready":
            OnReady()
        case "drag":
            DllCall("ReleaseCapture")
            PostMessage(0x0112, 0xF012, 0, app.Hwnd)
        case "min":
            app.Minimize()
        case "close", "finish":
            CleanupAndExit()
        case "uninstall":
            deleteData := msg.Has("deleteData") ? Integer(msg["deleteData"]) : 0
            try {
                PerformUninstall(deleteData != 0, true)
                uninstallDone := true
                wv.PostJson(Json.Stringify(Map("type", "done", "deletedData", deleteData ? 1 : 0)))
            } catch as e {
                wv.PostJson(Json.Stringify(Map("type", "error", "message", "Uninstall gagal: " e.Message)))
            }
    }
}

SendProg(pct, label, log) {
    wv.PostJson(Json.Stringify(Map("type", "progress", "pct", pct, "label", label, "log", log)))
    Sleep(180)
}

PerformUninstall(deleteData, withUi) {
    if (withUi)
        SendProg(15, "Menutup TwinKey Mouse...", "▸ Memeriksa proses TwinKeyMouse.exe...")
    Loop 5 {
        if ProcessExist("TwinKeyMouse.exe") {
            try ProcessClose("TwinKeyMouse.exe")
            Sleep(250)
        } else {
            break
        }
    }

    if (withUi)
        SendProg(35, "Menghapus shortcut...", "▸ Menghapus shortcut Start Menu, Desktop, & Startup...")
    try FileDelete(A_Startup "\TwinKey Mouse.lnk")
    try FileDelete(A_Desktop "\TwinKey Mouse.lnk")
    startMenuDir := A_Programs "\TwinKey Mouse"
    if DirExist(startMenuDir)
        try DirDelete(startMenuDir, true)

    if (withUi)
        SendProg(55, "Membersihkan registry Windows...", "▸ Menghapus entri Windows Settings → Apps...")
    try RegDeleteKey("HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\TwinKeyMouse")

    if (withUi)
        SendProg(75, "Menghapus cache runtime...", "▸ Menghapus cache aset di %LocalAppData%\TwinKeyMouse...")
    appLocalDir := EnvGet("LOCALAPPDATA") "\TwinKeyMouse"
    runtimeDir := appLocalDir "\runtime"
    if DirExist(runtimeDir)
        try DirDelete(runtimeDir, true)

    if (withUi)
        SendProg(90, "Menghapus file aplikasi...", "▸ Menghapus TwinKeyMouse.exe & dokumen...")
    for f in ["TwinKeyMouse.exe", "BACA-SAYA.txt", "license.txt"] {
        p := A_ScriptDir "\" f
        if FileExist(p)
            try FileDelete(p)
    }

    if (deleteData) {
        if (withUi)
            SendProg(95, "Menghapus pengaturan & data pengguna...", "▸ Menghapus folder data & konfigurasi...")
        dataDir := A_ScriptDir "\data"
        if DirExist(dataDir)
            try DirDelete(dataDir, true)
        if DirExist(appLocalDir)
            try DirDelete(appLocalDir, true)
    } else if (DirExist(appLocalDir)) {
        try DirDelete(appLocalDir, false)
    }

    if (withUi)
        SendProg(100, "Selesai!", "✓ TwinKey Mouse berhasil dihapus!")
}

CleanupTemp() {
    global tempRoot
    if IsSet(wv)
        try wv.Close()
    if DirExist(tempRoot)
        try DirDelete(tempRoot, true)
}

SelfDeleteAndExit() {
    cmd := 'cmd.exe /c ping -n 2 127.0.0.1 >nul & del /f /q "' A_ScriptFullPath '" & rmdir "' A_ScriptDir '"'
    try Run(cmd, A_Temp, "Hide")
    ExitApp()
}

CleanupAndExit() {
    global uninstallDone
    CleanupTemp()
    if (uninstallDone)
        SelfDeleteAndExit()
    ExitApp()
}
