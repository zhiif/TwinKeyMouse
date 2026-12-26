#Requires AutoHotkey v2.0

; Lightweight self-contained WebView2 wrapper for AutoHotkey v2 (x64)
; Loads EmbeddedBrowserWebView.dll directly from installed Microsoft Edge WebView2 Runtime.
class WebView2Host {
    gui := ""
    dll := 0
    env := 0
    controller := 0
    webview := 0
    onMsgCallback := ""
    onReadyCallback := ""
    pendingUrl := ""
    _callbacks := []

    __New(guiObj, userDataDir, onReady := "", onMessage := "") {
        this.gui := guiObj
        this.onReadyCallback := onReady
        this.onMsgCallback := onMessage
        this._InitEnvironment(userDataDir)
    }

    _FindRuntimeDll() {
        base := "C:\Program Files (x86)\Microsoft\EdgeWebView\Application"
        if !DirExist(base)
            base := "C:\Program Files\Microsoft\EdgeWebView\Application"
        arch := A_PtrSize = 8 ? "x64" : "x86"
        Loop Files base "\*", "D" {
            candidate := A_LoopFileFullPath "\EBWebView\" arch "\EmbeddedBrowserWebView.dll"
            if FileExist(candidate)
                return candidate
        }
        return ""
    }

    _MakeHandler(fn) {
        ; Minimal IUnknown + Invoke(this, arg1, arg2) COM object
        cb := CallbackCreate(fn, "F", 3)
        qi := CallbackCreate((thisPtr, riid, ppv) => (NumPut("Ptr", thisPtr, ppv), 0), "F", 3)
        addRef := CallbackCreate((thisPtr) => 1, "F", 1)
        rel := CallbackCreate((thisPtr) => 1, "F", 1)

        vt := Buffer(4 * A_PtrSize)
        NumPut("Ptr", qi, "Ptr", addRef, "Ptr", rel, "Ptr", cb, vt)

        obj := Buffer(A_PtrSize)
        NumPut("Ptr", vt.Ptr, obj)

        this._callbacks.Push(cb, qi, addRef, rel, vt, obj)
        return obj.Ptr
    }

    _InitEnvironment(userDataDir) {
        dllPath := this._FindRuntimeDll()
        if (dllPath = "")
            throw Error("Microsoft Edge WebView2 Runtime tidak ditemukan.")

        this.dll := DllCall("LoadLibraryW", "Str", dllPath, "Ptr")
        if !this.dll
            throw Error("Gagal memuat EmbeddedBrowserWebView.dll")

        DirCreate(userDataDir)
        handler := this._MakeHandler((thisPtr, hr, envPtr) => this._OnEnvCreated(hr, envPtr))
        hr := DllCall(dllPath "\CreateWebViewEnvironmentWithOptionsInternal",
            "Int", 1,
            "Int", 0,
            "Str", userDataDir,
            "Ptr", 0,
            "Ptr", handler,
            "Int")
        if (hr != 0)
            throw Error("CreateWebViewEnvironmentWithOptionsInternal gagal: " hr)
    }

    _OnEnvCreated(hr, envPtr) {
        if (hr != 0 || !envPtr)
            return
        this.env := envPtr
        ComCall(1, this.env) ; AddRef
        handler := this._MakeHandler((thisPtr, hr2, ctrlPtr) => this._OnControllerCreated(hr2, ctrlPtr))
        ComCall(3, this.env, "Ptr", this.gui.Hwnd, "Ptr", handler) ; CreateCoreWebView2Controller
    }

    _OnControllerCreated(hr, ctrlPtr) {
        if (hr != 0 || !ctrlPtr)
            return
        this.controller := ctrlPtr
        ComCall(1, this.controller) ; AddRef

        wvPtr := 0
        ComCall(25, this.controller, "Ptr*", &wvPtr) ; get_CoreWebView2
        this.webview := wvPtr
        ComCall(1, this.webview) ; AddRef

        ; Configure settings: disable default context menu & zoom control
        settings := 0
        ComCall(3, this.webview, "Ptr*", &settings) ; get_Settings
        if (settings) {
            ComCall(14, settings, "Int", 0) ; put_AreDefaultContextMenusEnabled(false)
            ComCall(18, settings, "Int", 0) ; put_IsZoomControlEnabled(false)
            ComCall(2, settings) ; Release
        }

        ; Subscribe to WebMessageReceived (vtable index 34)
        token := 0
        msgHandler := this._MakeHandler((thisPtr, sender, args) => this._OnWebMessage(args))
        ComCall(34, this.webview, "Ptr", msgHandler, "Int64*", &token) ; add_WebMessageReceived

        ; Fit to GUI client area
        this.FitToGui()
        ComCall(4, this.controller, "Int", 1) ; put_IsVisible(true)

        if (this.pendingUrl != "") {
            this.Navigate(this.pendingUrl)
            this.pendingUrl := ""
        }
        if (this.onReadyCallback)
            (this.onReadyCallback)()
    }

    _OnWebMessage(args) {
        if (!args || !this.onMsgCallback)
            return
        strPtr := 0
        ComCall(4, args, "Ptr*", &strPtr) ; get_WebMessageAsJson
        if (strPtr) {
            msg := StrGet(strPtr, "UTF-16")
            DllCall("Ole32\CoTaskMemFree", "Ptr", strPtr)
            (this.onMsgCallback)(msg)
        }
    }

    FitToGui() {
        if !this.controller
            return
        rc := Buffer(16, 0)
        DllCall("GetClientRect", "Ptr", this.gui.Hwnd, "Ptr", rc)
        w := NumGet(rc, 8, "Int")
        h := NumGet(rc, 12, "Int")
        ; tagRECT is 4x Int32 passed by value on x64? In COM put_Bounds takes RECT (16 bytes -> 2x Int64 on x64)
        if (A_PtrSize = 8) {
            r1 := (w << 32) | 0
            r2 := h
            ; Wait: x64 Windows ABI passes >8-byte struct by reference!
            ComCall(6, this.controller, "Ptr", rc.Ptr)
        } else {
            ComCall(6, this.controller, "Int", 0, "Int", 0, "Int", w, "Int", h)
        }
    }

    Navigate(url) {
        if !this.webview {
            this.pendingUrl := url
            return
        }
        ComCall(5, this.webview, "Str", url) ; Navigate
    }

    PostJson(jsonStr) {
        if !this.webview
            return
        ComCall(32, this.webview, "Str", jsonStr) ; PostWebMessageAsJson (vtable index 32)
    }

    Close() {
        if this.controller {
            ComCall(24, this.controller) ; Close
            ComCall(2, this.controller)
            this.controller := 0
        }
        if this.webview {
            ComCall(2, this.webview)
            this.webview := 0
        }
        if this.env {
            ComCall(2, this.env)
            this.env := 0
        }
    }
}
