ApplyDarkWindow(hwnd) {
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    RegisterNativeWindowBackground(hwnd, UiThemeService.Color("Window"))
    if !IsThemeableWindow(hwnd)
        return true
    UiThemeService.ApplyProcessPreference()
    darkValue := UiThemeService.IsDark() ? 1 : 0
    titleApplied := false
    attributes := VerCompare(A_OSVersion, "10.0.18985") >= 0
        ? [20, 19] : [19, 20]
    for attribute in attributes {
        try titleApplied := DllCall("dwmapi\DwmSetWindowAttribute",
            "Ptr", hwnd, "Int", attribute, "Int*", darkValue,
            "Int", 4, "Int") >= 0
        if titleApplied
            break
    }
    modeAllowed := AllowDarkModeForWindow(hwnd, darkValue)
    ; 顶层窗口使用各自的 Gui.BackColor；原生子控件在各自入口设置主题。
    ; 仅在窗口已可见时触发整树重绘，避免隐藏构建阶段阻塞等待 DWM 垂直同步。
    if DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int")
        RedrawNativeTheme(hwnd, true)
    return titleApplied || modeAllowed
}

ApplyDarkListView(hwnd) {
    if !IsThemeableWindow(hwnd)
        return false
    themeApplied := ApplyDarkControl(hwnd, DarkExplorerThemeName())
    header := SendMessage(0x101F, 0, 0, , hwnd)
    if header {
        headerApplied := ApplyDarkControl(header, DarkItemsViewThemeName())
        themeApplied := themeApplied && headerApplied
    }
    colors := UiThemeService.GetPalette()
    SendMessage(0x1001, 0, ColorRef(colors.Surface), , hwnd)
    SendMessage(0x1024, 0, ColorRef(colors.Text), , hwnd)
    SendMessage(0x1026, 0, ColorRef(colors.Surface), , hwnd)
    RedrawNativeTheme(hwnd, true)
    return themeApplied
}

ApplyDarkControl(hwnd, themeName := "") {
    if !IsThemeableWindow(hwnd)
        return false
    if themeName == ""
        themeName := DarkExplorerThemeName()
    AllowDarkModeForWindow(hwnd, UiThemeService.IsDark())
    themeApplied := SetNativeWindowTheme(hwnd, themeName)
    ; SetWindowTheme 会同时改变边框、箭头和原生滚动条。仅在控件已可见时重绘
    ; 非客户区，避免隐藏创建期产生大量无效同步擦除。
    if DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int")
        RedrawNativeTheme(hwnd, true)
    return themeApplied
}

IsThemeableWindow(hwnd) {
    return hwnd && VerCompare(A_OSVersion, "10.0.17763") >= 0
        && DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
}

SetNativeWindowTheme(hwnd, themeName) {
    static appliedThemes := Map()
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    if appliedThemes.Has(hwnd) && appliedThemes[hwnd] == themeName
        return true
    if appliedThemes.Count >= 512 {
        staleHandles := []
        for trackedHwnd, _ in appliedThemes {
            if !DllCall("user32\IsWindow", "Ptr", trackedHwnd, "Int")
                staleHandles.Push(trackedHwnd)
        }
        for trackedHwnd in staleHandles
            appliedThemes.Delete(trackedHwnd)
    }
    themeApplied := false
    try themeApplied := DllCall("uxtheme\SetWindowTheme", "Ptr", hwnd,
        "Str", themeName, "Ptr", 0, "Int") == 0
    catch
        themeApplied := false
    if themeApplied
        appliedThemes[hwnd] := themeName
    return themeApplied
}

RedrawNativeTheme(hwnd, includeChildren := false) {
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    ; RDW_INVALIDATE | RDW_ERASE | RDW_FRAME，顶层窗口再包含 RDW_ALLCHILDREN。
    flags := 0x0405 | (includeChildren ? 0x0080 : 0)
    try return !!DllCall("user32\RedrawWindow", "Ptr", hwnd, "Ptr", 0,
        "Ptr", 0, "UInt", flags, "Int")
    catch
        return false
}

BeginStableWindowUpdate(hwnd) {
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    SendMessage(Win32.WM_SETREDRAW, 0, 0, , hwnd)
    return true
}

EndStableWindowUpdate(hwnd, eraseBackground := false) {
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    SendMessage(Win32.WM_SETREDRAW, 1, 0, , hwnd)
    return RedrawStableWindow(hwnd, eraseBackground)
}

RedrawStableWindow(hwnd, eraseBackground := false) {
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    flags := 0x0181 | (eraseBackground ? 0x0004 : 0)
    return !!DllCall("user32\RedrawWindow", "Ptr", hwnd, "Ptr", 0,
        "Ptr", 0, "UInt", flags, "Int")
}

SetPreparedWindowCloaked(hwnd, cloaked) {
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    cloakValue := cloaked ? 1 : 0
    try return DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd,
        "Int", 13, "Int*", cloakValue, "Int", 4, "Int") >= 0
    catch
        return false
}

CenterWindowOverOwner(hwnd, ownerHwnd) {
    if !hwnd || !ownerHwnd
            || EnvGet("KEY_MOUSE_REMAPPER_GUI_TEST_OFFSCREEN") == "1"
            || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
            || !DllCall("user32\IsWindow", "Ptr", ownerHwnd, "Int")
        return false
    windowRect := Buffer(16, 0)
    ownerRect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "Ptr", hwnd,
            "Ptr", windowRect.Ptr, "Int")
            || !DllCall("user32\GetWindowRect", "Ptr", ownerHwnd,
                "Ptr", ownerRect.Ptr, "Int")
        return false
    windowWidth := NumGet(windowRect, 8, "Int") - NumGet(windowRect, 0, "Int")
    windowHeight := NumGet(windowRect, 12, "Int") - NumGet(windowRect, 4, "Int")
    if windowWidth <= 0 || windowHeight <= 0
        return false
    monitor := DllCall("user32\MonitorFromWindow", "Ptr", ownerHwnd,
        "UInt", 2, "Ptr") ; MONITOR_DEFAULTTONEAREST
    monitorInfo := Buffer(40, 0)
    NumPut("UInt", 40, monitorInfo, 0)
    if !monitor || !DllCall("user32\GetMonitorInfoW", "Ptr", monitor,
            "Ptr", monitorInfo.Ptr, "Int")
        return false
    workLeft := NumGet(monitorInfo, 20, "Int")
    workTop := NumGet(monitorInfo, 24, "Int")
    workRight := NumGet(monitorInfo, 28, "Int")
    workBottom := NumGet(monitorInfo, 32, "Int")
    parentLeft := NumGet(ownerRect, 0, "Int")
    parentTop := NumGet(ownerRect, 4, "Int")
    parentRight := NumGet(ownerRect, 8, "Int")
    parentBottom := NumGet(ownerRect, 12, "Int")
    x := Round((parentLeft + parentRight - windowWidth) / 2)
    y := Round((parentTop + parentBottom - windowHeight) / 2)
    workWidth := Max(0, workRight - workLeft)
    workHeight := Max(0, workBottom - workTop)
    x := windowWidth >= workWidth ? workLeft
        : Max(workLeft, Min(x, workRight - windowWidth))
    y := windowHeight >= workHeight ? workTop
        : Max(workTop, Min(y, workBottom - windowHeight))
    return !!DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", 0,
        "Int", x, "Int", y, "Int", 0, "Int", 0,
        "UInt", 0x0015, "Int") ; SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE
}

PrepareStandbyWindow(guiObj, showOptions, prepareCallback := "",
        dynamicLayout := false) {
    if !IsObject(guiObj)
        return false
    try hwnd := guiObj.Hwnd
    catch
        return false
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    if EnvGet("KEY_MOUSE_REMAPPER_GUI_TEST_OFFSCREEN") == "1"
        showOptions .= " x-30000 y-30000"
    showOptions := UiScaleService.ScaleShowOptions(showOptions)
    UiScaleService.PrepareGui(guiObj, !dynamicLayout)
    guiObj.Show(showOptions " Hide")
    if IsObject(prepareCallback)
        prepareCallback.Call()
    UiScaleService.PrepareGui(guiObj, !dynamicLayout)
    return true
}

RevealStandbyWindow(guiObj, ownerGui := "") {
    if !IsObject(guiObj)
        return false
    try hwnd := guiObj.Hwnd
    catch
        return false
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    if DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int")
        return ActivatePreparedWindow(guiObj)
    isOffscreen := EnvGet("KEY_MOUSE_REMAPPER_GUI_TEST_OFFSCREEN") == "1"
    if !isOffscreen && IsObject(ownerGui) {
        try ownerHwnd := ownerGui.Hwnd
        catch
            ownerHwnd := 0
        if ownerHwnd
            CenterWindowOverOwner(hwnd, ownerHwnd)
    }
    cloaked := SetPreparedWindowCloaked(hwnd, true)
    try {
        DllCall("user32\ShowWindow", "Ptr", hwnd, "Int",
            isOffscreen ? 8 : 5, "Int") ; SW_SHOWNA : SW_SHOW
        if !isOffscreen {
            try DllCall("user32\SetForegroundWindow", "Ptr", hwnd, "Int")
            try DllCall("user32\SetActiveWindow", "Ptr", hwnd, "Ptr")
        }
        RedrawStableWindow(hwnd, true)
    } finally {
        if cloaked
            SetPreparedWindowCloaked(hwnd, false)
    }
    return true
}

ShowPreparedWindow(guiObj, showOptions, prepareCallback := "",
        dynamicLayout := false) {
    if !IsObject(guiObj)
        return false
    try hwnd := guiObj.Hwnd
    catch
        return false
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    isOffscreen := EnvGet("KEY_MOUSE_REMAPPER_GUI_TEST_OFFSCREEN") == "1"
    if isOffscreen
        showOptions .= " NA x-30000 y-30000"
    showOptions := UiScaleService.ScaleShowOptions(showOptions)
    if DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int") {
        return ActivatePreparedWindow(guiObj)
    }

    ; 标题栏主题与缩放尺寸必须在顶层窗口第一次可见前单次完成：
    ; 先隐藏预布局一次，让 Size 回调、居中定位和组合框高度按最终尺寸就绪，
    ; 再在 DWM Cloaked 状态下直接通过 ShowWindow 呈现并同步完成首帧绘制，
    ; 消除三重预布局与 AHK Gui.Show() 约 100ms 的前台激活等待。
    UiScaleService.PrepareGui(guiObj, !dynamicLayout)
    guiObj.Show(showOptions " Hide")
    if IsObject(prepareCallback)
        prepareCallback.Call()
    UiScaleService.PrepareGui(guiObj, !dynamicLayout)
    cloaked := SetPreparedWindowCloaked(hwnd, true)
    try {
        DllCall("user32\ShowWindow", "Ptr", hwnd, "Int",
            isOffscreen ? 8 : 5, "Int") ; SW_SHOWNA : SW_SHOW
        if !isOffscreen {
            try DllCall("user32\SetForegroundWindow", "Ptr", hwnd, "Int")
            try DllCall("user32\SetActiveWindow", "Ptr", hwnd, "Ptr")
        }
        RedrawStableWindow(hwnd, true)
    } finally {
        if cloaked
            SetPreparedWindowCloaked(hwnd, false)
    }
    return true
}

ActivatePreparedWindow(guiObj) {
    if !IsObject(guiObj)
        return false
    try hwnd := guiObj.Hwnd
    catch
        return false
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    if WindowHierarchy.RestoreChildFromTaskbar(hwnd)
        return true
    WindowHierarchy.PrepareChildRestore(hwnd)
    if WindowHierarchy.IsOwnerLocked(guiObj)
            && WindowHierarchy.ActivateTopOwned(guiObj)
        return true
    isOffscreen := EnvGet("KEY_MOUSE_REMAPPER_GUI_TEST_OFFSCREEN") == "1"
    DllCall("user32\ShowWindow", "Ptr", hwnd, "Int",
        isOffscreen ? 8 : 5, "Int")
    if !isOffscreen {
        try DllCall("user32\SetForegroundWindow", "Ptr", hwnd, "Int")
        try DllCall("user32\SetActiveWindow", "Ptr", hwnd, "Ptr")
    }
    return true
}

DarkExplorerThemeName() {
    return UiThemeService.IsDark() ? "DarkMode_Explorer" : "Explorer"
}

DarkItemsViewThemeName() {
    return UiThemeService.IsDark() ? "DarkMode_ItemsView" : "ItemsView"
}

EnableDarkProcessMode() {
    return UiThemeService.ApplyProcessPreference()
}

AllowDarkModeForWindow(hwnd, dark := true) {
    return UiThemeService.AllowDarkModeForWindow(hwnd, dark)
}

GetUxThemeFunction(ordinal) {
    return UiThemeService.GetUxThemeFunction(ordinal)
}

ColorRef(hexColor) {
    value := Integer("0x" hexColor)
    return ((value & 0xFF) << 16) | (value & 0xFF00) | ((value >> 16) & 0xFF)
}

RegisterNativeWindowBackground(hwnd, color) {
    return NativeWindowBackgroundRegistry.Register(hwnd, color)
}

UnregisterNativeWindowBackground(hwnd) {
    return NativeWindowBackgroundRegistry.Unregister(hwnd)
}

class NativeWindowBackgroundRegistry {
    static Windows := Map()
    static MessageRegistered := false
    static MessageCallback := ""
    static DestroyMessageCallback := ""

    static Register(hwnd, color) {
        if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
            return false
        normalizedColor := RegExReplace(String(color), "i)^(#|0x)", "")
        if !RegExMatch(normalizedColor, "i)^[0-9a-f]{6}$")
            return false
        if !this.Windows.Has(hwnd) {
            brush := this.CreateBrush(normalizedColor)
            if !brush
                return false
            if !this.EnsureMessageRegistration() {
                this.DeleteBrush(brush)
                return false
            }
            this.Windows[hwnd] := {Color: normalizedColor, Brush: brush}
        } else {
            state := this.Windows[hwnd]
            if StrLower(state.Color) != StrLower(normalizedColor) {
                brush := this.CreateBrush(normalizedColor)
                if !brush
                    return false
                previousBrush := state.Brush
                state.Color := normalizedColor
                state.Brush := brush
                this.DeleteBrush(previousBrush)
            }
        }
        return true
    }

    static Unregister(hwnd) {
        if !hwnd || !this.Windows.Has(hwnd)
            return false
        state := this.Windows[hwnd]
        this.DeleteBrush(state.Brush)
        this.Windows.Delete(hwnd)
        this.UnregisterMessageIfUnused()
        return true
    }

    static EnsureMessageRegistration() {
        if this.MessageRegistered
            return true
        this.MessageCallback := ObjBindMethod(this, "HandleEraseBackground")
        this.DestroyMessageCallback := ObjBindMethod(this,
            "HandleWindowDestroyed")
        eraseRegistered := false
        try {
            OnMessage(Win32.WM_ERASEBKGND, this.MessageCallback)
            eraseRegistered := true
            OnMessage(Win32.WM_NCDESTROY, this.DestroyMessageCallback)
            this.MessageRegistered := true
            return true
        } catch {
            if eraseRegistered
                try OnMessage(Win32.WM_ERASEBKGND,
                    this.MessageCallback, 0)
            this.MessageCallback := ""
            this.DestroyMessageCallback := ""
            return false
        }
    }

    static UnregisterMessageIfUnused() {
        if this.Windows.Count || !this.MessageRegistered
            return false
        try OnMessage(Win32.WM_ERASEBKGND, this.MessageCallback, 0)
        try OnMessage(Win32.WM_NCDESTROY,
            this.DestroyMessageCallback, 0)
        this.MessageRegistered := false
        this.MessageCallback := ""
        this.DestroyMessageCallback := ""
        return true
    }

    static HandleEraseBackground(deviceContext, lParam, message, hwnd) {
        if !deviceContext || !this.Windows.Has(hwnd)
            return
        state := this.Windows[hwnd]
        clientRect := Buffer(16, 0)
        if !DllCall("user32\GetClientRect", "Ptr", hwnd,
                "Ptr", clientRect, "Int")
            return
        DllCall("user32\FillRect", "Ptr", deviceContext, "Ptr",
            clientRect, "Ptr", state.Brush, "Int")
        return 1
    }

    static HandleWindowDestroyed(wParam, lParam, message, hwnd) {
        if !this.Windows.Has(hwnd)
            return
        state := this.Windows[hwnd]
        this.Windows.Delete(hwnd)
        this.DeleteBrush(state.Brush)
        if !this.Windows.Count
            SetTimer(ObjBindMethod(this,
                "UnregisterMessageIfUnused"), -1)
    }

    static CreateBrush(color) {
        return DllCall("gdi32\CreateSolidBrush", "UInt", ColorRef(color),
            "Ptr")
    }

    static DeleteBrush(brush) {
        if brush
            try DllCall("gdi32\DeleteObject", "Ptr", brush, "Int")
    }
}

GetComboBoxThemeHandles(comboHwnd) {
    handles := {Combo: comboHwnd, Item: 0, List: 0}
    if !comboHwnd || !DllCall("user32\IsWindow", "Ptr", comboHwnd, "Int")
        return handles
    comboInfo := Buffer(40 + 3 * A_PtrSize, 0)
    NumPut("UInt", comboInfo.Size, comboInfo, 0)
    if !DllCall("user32\GetComboBoxInfo", "Ptr", comboHwnd,
            "Ptr", comboInfo, "Int")
        return handles
    returnedCombo := NumGet(comboInfo, 40, "Ptr")
    handles.Combo := returnedCombo ? returnedCombo : comboHwnd
    handles.Item := NumGet(comboInfo, 40 + A_PtrSize, "Ptr")
    handles.List := NumGet(comboInfo, 40 + 2 * A_PtrSize, "Ptr")
    return handles
}

GetComboBoxDisplayPadding() {
    static padding := Chr(0x2002)
    return padding
}

AddComboBoxDisplayPadding(items) {
    paddedItems := []
    padding := GetComboBoxDisplayPadding()
    for item in items
        paddedItems.Push(padding String(item) padding)
    return paddedItems
}

PopulateComboBoxItemsFast(dropDown, paddedItems, selectedIndex := 0) {
    if !IsObject(dropDown) || !dropDown.Hwnd
        return false
    hwnd := dropDown.Hwnd
    SendMessage(Win32.WM_SETREDRAW, 0, 0, , hwnd)
    try {
        dropDown.Delete()
        itemCount := IsObject(paddedItems) ? paddedItems.Length : 0
        if itemCount > 16
            SendMessage(0x0155, itemCount, itemCount * 40, , hwnd) ; CB_INITSTORAGE
        if itemCount > 0 {
            for item in paddedItems
                DllCall("user32\SendMessageW", "Ptr", hwnd,
                    "UInt", 0x0143, "Ptr", 0, "WStr", String(item), "Ptr") ; CB_ADDSTRING
            if selectedIndex >= 1 && selectedIndex <= itemCount
                SendMessage(0x014E, selectedIndex - 1, 0, , hwnd) ; CB_SETCURSEL
        }
    } finally {
        SendMessage(Win32.WM_SETREDRAW, 1, 0, , hwnd)
        if DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int")
            RedrawNativeTheme(hwnd, false)
    }
    return true
}

SyncComboBoxOwnerDrawHeights(comboHwnd) {
    if !comboHwnd || !DllCall("user32\IsWindow", "Ptr", comboHwnd, "Int")
        return false
    style := DllCall("user32\GetWindowLongPtrW", "Ptr", comboHwnd,
        "Int", -16, "Ptr")
    if !(style & 0x0010) ; CBS_OWNERDRAWFIXED
        return false
    dpi := UiScaleService.GetEffectiveDpi(comboHwnd)
    lineHeight := Round(16 * dpi / 96)
    hdc := DllCall("user32\GetDC", "Ptr", comboHwnd, "Ptr")
    if hdc {
        fontHandle := SendMessage(0x0031, 0, 0, , comboHwnd) ; WM_GETFONT
        previousFont := fontHandle ? DllCall("gdi32\SelectObject", "Ptr",
            hdc, "Ptr", fontHandle, "Ptr") : 0
        textMetrics := Buffer(60, 0)
        try {
            if DllCall("gdi32\GetTextMetricsW", "Ptr", hdc,
                    "Ptr", textMetrics, "Int")
                lineHeight := Max(1, NumGet(textMetrics, 0, "Int"))
        } finally {
            if previousFont
                DllCall("gdi32\SelectObject", "Ptr", hdc,
                    "Ptr", previousFont, "Ptr")
            DllCall("user32\ReleaseDC", "Ptr", comboHwnd, "Ptr", hdc)
        }
    }
    selectionHeight := Max(18, lineHeight + Max(2, Round(2.5 * dpi / 96)))
    itemHeight := Max(18, lineHeight + Max(2, Round(2.0 * dpi / 96)))
    if SendMessage(0x0154, -1, 0, , comboHwnd) != selectionHeight ; CB_GETITEMHEIGHT
        SendMessage(0x0153, -1, selectionHeight, , comboHwnd) ; CB_SETITEMHEIGHT
    if SendMessage(0x0154, 0, 0, , comboHwnd) != itemHeight
        SendMessage(0x0153, 0, itemHeight, , comboHwnd)

    ; CBS_OWNERDRAWFIXED 下 comctl32 忽略 CB_SETMINVISIBLE，且 AHK Move()
    ; 读取 GetWindowRect（闭合高度）回写 MoveWindow 会把 CBS_NOINTEGRALHEIGHT
    ; 组合框的展开总高度压成闭合高度（列表仅剩 1px）。显式同步展开总高度。
    if style & 0x0400 { ; CBS_NOINTEGRALHEIGHT
        maxRows := DarkComboBoxListThemeRegistry.GetMaxRows(comboHwnd)
        itemCount := Max(1, SendMessage(0x0146, 0, 0, , comboHwnd)) ; CB_GETCOUNT
        visibleRows := Max(1, Min(itemCount, maxRows))
        windowRect := Buffer(16, 0)
        if DllCall("user32\GetWindowRect", "Ptr", comboHwnd,
                "Ptr", windowRect.Ptr, "Int") {
            comboWidth := Max(1, NumGet(windowRect, 8, "Int")
                - NumGet(windowRect, 0, "Int"))
            droppedHeight := selectionHeight + visibleRows * itemHeight
                + Max(4, Round(6 * dpi / 96))
            droppedRect := Buffer(16, 0)
            SendMessage(0x0152, 0, droppedRect.Ptr, , comboHwnd) ; CB_GETDROPPEDCONTROLRECT
            currentDroppedHeight := NumGet(droppedRect, 12, "Int")
                - NumGet(droppedRect, 4, "Int")
            if Abs(currentDroppedHeight - droppedHeight) > 2
                DllCall("user32\SetWindowPos", "Ptr", comboHwnd, "Ptr", 0,
                    "Int", 0, "Int", 0, "Int", comboWidth,
                    "Int", droppedHeight, "UInt", 0x0016, "Int") ; SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE
        }
    }
    return true
}

class DarkComboBoxListThemeRegistry {
    static ListHandles := Map()
    static ComboHandles := Map()
    static ComboMaxRows := Map()
    static MessageRegistered := false
    static MessageCallback := ""
    static StaticColorCallback := ""
    static DrawItemCallback := ""
    static BackgroundColorRef := 0
    static TextColorRef := 0

    static SetMaxRows(comboHwnd, maxRows) {
        if comboHwnd && maxRows > 0
            this.ComboMaxRows[comboHwnd] := Integer(maxRows)
    }

    static GetMaxRows(comboHwnd) {
        return comboHwnd && this.ComboMaxRows.Has(comboHwnd)
            ? this.ComboMaxRows[comboHwnd] : 12
    }

    static Register(listHwnd, comboHwnd) {
        if !comboHwnd || !DllCall("user32\IsWindow", "Ptr", comboHwnd, "Int")
            return false
        hasValidList := listHwnd
            && DllCall("user32\IsWindow", "Ptr", listHwnd, "Int")
        if hasValidList
            this.ListHandles[listHwnd] := comboHwnd
        this.ComboHandles[comboHwnd] := hasValidList ? listHwnd : 0
        if !this.MessageRegistered {
            this.MessageCallback := ObjBindMethod(this, "HandleListColor")
            this.StaticColorCallback := ObjBindMethod(this, "HandleComboColor")
            this.DrawItemCallback := ObjBindMethod(this, "HandleDrawItem")
            listColorReg := false
            staticColorReg := false
            editColorReg := false
            try {
                OnMessage(0x0134, this.MessageCallback) ; WM_CTLCOLORLISTBOX
                listColorReg := true
                OnMessage(0x0138, this.StaticColorCallback) ; WM_CTLCOLORSTATIC
                staticColorReg := true
                OnMessage(0x0133, this.StaticColorCallback) ; WM_CTLCOLOREDIT
                editColorReg := true
                OnMessage(0x002B, this.DrawItemCallback) ; WM_DRAWITEM
                this.MessageRegistered := true
            } catch as registrationError {
                if editColorReg
                    try OnMessage(0x0133, this.StaticColorCallback, 0)
                if staticColorReg
                    try OnMessage(0x0138, this.StaticColorCallback, 0)
                if listColorReg
                    try OnMessage(0x0134, this.MessageCallback, 0)
                this.MessageCallback := ""
                this.StaticColorCallback := ""
                this.DrawItemCallback := ""
                if hasValidList && this.ListHandles.Has(listHwnd)
                    this.ListHandles.Delete(listHwnd)
                if this.ComboHandles.Has(comboHwnd)
                    this.ComboHandles.Delete(comboHwnd)
                throw registrationError
            }
        }
        return true
    }

    static Unregister(listHwnd, comboHwnd := 0) {
        if listHwnd && this.ListHandles.Has(listHwnd) {
            if !comboHwnd
                comboHwnd := this.ListHandles[listHwnd]
            this.ListHandles.Delete(listHwnd)
        }
        if comboHwnd && this.ComboHandles.Has(comboHwnd) {
            mappedList := this.ComboHandles[comboHwnd]
            if mappedList && this.ListHandles.Has(mappedList)
                this.ListHandles.Delete(mappedList)
            this.ComboHandles.Delete(comboHwnd)
        }
        if comboHwnd && this.ComboMaxRows.Has(comboHwnd)
            this.ComboMaxRows.Delete(comboHwnd)
        this.UnregisterMessageIfUnused()
    }

    static UnregisterMessageIfUnused() {
        if this.ListHandles.Count || this.ComboHandles.Count
                || !this.MessageRegistered
            return false
        staleMaxRows := []
        for trackedCombo, _ in this.ComboMaxRows {
            if !DllCall("user32\IsWindow", "Ptr", trackedCombo, "Int")
                staleMaxRows.Push(trackedCombo)
        }
        for trackedCombo in staleMaxRows
            this.ComboMaxRows.Delete(trackedCombo)
        if IsObject(this.MessageCallback)
            try OnMessage(0x0134, this.MessageCallback, 0)
        if IsObject(this.StaticColorCallback) {
            try OnMessage(0x0138, this.StaticColorCallback, 0)
            try OnMessage(0x0133, this.StaticColorCallback, 0)
        }
        if IsObject(this.DrawItemCallback)
            try OnMessage(0x002B, this.DrawItemCallback, 0)
        this.MessageCallback := ""
        this.StaticColorCallback := ""
        this.DrawItemCallback := ""
        this.MessageRegistered := false
        return true
    }

    static HandleComboColor(deviceContext, targetHwnd, *) {
        if !this.ComboHandles.Has(targetHwnd)
            return
        if !DllCall("user32\IsWindow", "Ptr", targetHwnd, "Int") {
            this.Unregister(0, targetHwnd)
            return
        }
        style := DllCall("user32\GetWindowLongPtrW", "Ptr", targetHwnd,
            "Int", -16, "Ptr")
        if !(style & 0x0010) ; CBS_OWNERDRAWFIXED
            return
        ; 返回空画刷保留 DarkMode_CFD / CFD 绘制的完整闭合底色，避免文字区与右侧箭头分裂成双色块。
        return DllCall("gdi32\GetStockObject", "Int", 5, "Ptr")
    }

    static HandleListColor(deviceContext, listHwnd, *) {
        if this.ComboHandles.Has(listHwnd)
            return this.HandleComboColor(deviceContext, listHwnd)
        if !this.ListHandles.Has(listHwnd)
            return
        comboHwnd := this.ListHandles[listHwnd]
        currentHandles := GetComboBoxThemeHandles(comboHwnd)
        if !DllCall("user32\IsWindow", "Ptr", listHwnd, "Int")
                || currentHandles.List != listHwnd {
            this.ListHandles.Delete(listHwnd)
            this.UnregisterMessageIfUnused()
            return
        }
        colors := UiThemeService.GetPalette()
        this.BackgroundColorRef := ColorRef(colors.Surface)
        this.TextColorRef := ColorRef(colors.Text)
        DllCall("gdi32\SetTextColor", "Ptr", deviceContext,
            "UInt", this.TextColorRef)
        DllCall("gdi32\SetBkColor", "Ptr", deviceContext,
            "UInt", this.BackgroundColorRef)
        DllCall("gdi32\SetDCBrushColor", "Ptr", deviceContext,
            "UInt", this.BackgroundColorRef)
        return DllCall("gdi32\GetStockObject", "Int", 18, "Ptr")
    }

    static HandleDrawItem(wParam, lParam, *) {
        if !lParam || NumGet(lParam, 0, "UInt") != 3 ; ODT_COMBOBOX
            return
        hwndOffset := A_PtrSize == 8 ? 24 : 20
        comboHwnd := NumGet(lParam, hwndOffset, "Ptr")
        if !comboHwnd || !this.ComboHandles.Has(comboHwnd)
            return
        if !DllCall("user32\IsWindow", "Ptr", comboHwnd, "Int") {
            this.Unregister(0, comboHwnd)
            return
        }
        itemId := NumGet(lParam, 8, "Int")
        itemState := NumGet(lParam, 16, "UInt")
        hdc := NumGet(lParam, hwndOffset + A_PtrSize, "Ptr")
        if !hdc
            return
        rcOffset := hwndOffset + 2 * A_PtrSize
        isComboEdit := (itemState & 0x1000) != 0 ; ODS_COMBOBOXEDIT
        isSelected := (itemState & 0x0001) != 0 ; ODS_SELECTED
        isDisabled := (itemState & 0x0004) != 0 ; ODS_DISABLED
        colors := UiThemeService.GetPalette()
        isDark := UiThemeService.IsDark()

        if !isComboEdit {
            bgHex := isSelected
                ? UiThemeService.Color(isDark ? "TabActive" : "MenuHover")
                : colors.Surface
            fgHex := isDisabled ? colors.DisabledText
                : (isSelected && isDark
                    ? UiThemeService.Color("TabActiveText") : colors.Text)
            dcBrush := DllCall("gdi32\GetStockObject", "Int", 18, "Ptr")
            DllCall("gdi32\SetDCBrushColor", "Ptr", hdc,
                "UInt", ColorRef(bgHex))
            DllCall("user32\FillRect", "Ptr", hdc,
                "Ptr", lParam + rcOffset, "Ptr", dcBrush, "Int")
        } else {
            fgHex := isDisabled ? colors.DisabledText : colors.Text
        }

        if itemId < 0
            return 1

        textLen := SendMessage(0x0149, itemId, 0, , comboHwnd) ; CB_GETLBTEXTLEN
        if textLen <= 0
            return 1
        textBuffer := Buffer((textLen + 1) * 2, 0)
        if SendMessage(0x0148, itemId, textBuffer.Ptr, , comboHwnd) < 0 ; CB_GETLBTEXT
            return 1
        itemText := Trim(StrGet(textBuffer, "UTF-16"),
            GetComboBoxDisplayPadding())
        if itemText == ""
            return 1

        left := NumGet(lParam, rcOffset, "Int")
        top := NumGet(lParam, rcOffset + 4, "Int")
        right := NumGet(lParam, rcOffset + 8, "Int")
        bottom := NumGet(lParam, rcOffset + 12, "Int")
        dpi := UiScaleService.GetEffectiveDpi(comboHwnd)
        padX := Max(5, Round((isComboEdit ? 6 : 8) * dpi / 96))
        textRect := Buffer(16, 0)
        NumPut("Int", left + padX, "Int", top,
            "Int", Max(left + padX, right - padX), "Int", bottom, textRect)

        fontHandle := SendMessage(0x0031, 0, 0, , comboHwnd) ; WM_GETFONT
        previousFont := fontHandle ? DllCall("gdi32\SelectObject", "Ptr",
            hdc, "Ptr", fontHandle, "Ptr") : 0
        previousBkMode := DllCall("gdi32\SetBkMode", "Ptr", hdc,
            "Int", 1, "Int") ; TRANSPARENT
        previousTextColor := DllCall("gdi32\SetTextColor", "Ptr", hdc,
            "UInt", ColorRef(fgHex), "UInt")
        try {
            ; DT_SINGLELINE(0x20) | DT_VCENTER(0x04) | DT_NOPREFIX(0x0800) | DT_END_ELLIPSIS(0x8000)
            DllCall("user32\DrawTextW", "Ptr", hdc, "WStr", itemText,
                "Int", -1, "Ptr", textRect, "UInt", 0x8824, "Int")
        } finally {
            DllCall("gdi32\SetTextColor", "Ptr", hdc,
                "UInt", previousTextColor, "UInt")
            if previousBkMode
                DllCall("gdi32\SetBkMode", "Ptr", hdc,
                    "Int", previousBkMode, "Int")
            if previousFont
                DllCall("gdi32\SelectObject", "Ptr", hdc,
                    "Ptr", previousFont, "Ptr")
        }
        return 1
    }
}

ApplyDarkComboBoxTheme(comboHwnd, maxVisibleRows := 0) {
    handles := GetComboBoxThemeHandles(comboHwnd)
    if !handles.Combo || !DllCall("user32\IsWindow", "Ptr",
            handles.Combo, "Int")
        return false
    if maxVisibleRows > 0
        DarkComboBoxListThemeRegistry.SetMaxRows(handles.Combo, maxVisibleRows)
    SyncComboBoxOwnerDrawHeights(handles.Combo)
    applied := ApplyDarkControl(handles.Combo,
        UiThemeService.GetComboThemeName())
    RemoveComboBoxBorder(handles.Combo)
    if handles.Item
        ApplyDarkControl(handles.Item, UiThemeService.GetComboThemeName())
    DarkComboBoxListThemeRegistry.Register(handles.List, handles.Combo)
    if handles.List
        ApplyDarkControl(handles.List, DarkExplorerThemeName())
    return applied
}

RemoveComboBoxBorder(comboHwnd) {
    if !comboHwnd || !DllCall("user32\IsWindow", "Ptr", comboHwnd, "Int")
        return false
    style := DllCall("user32\GetWindowLongPtrW", "Ptr", comboHwnd,
        "Int", -16, "Ptr")
    exStyle := DllCall("user32\GetWindowLongPtrW", "Ptr", comboHwnd,
        "Int", -20, "Ptr")
    borderlessStyle := style & ~0x00800000
    borderlessExStyle := exStyle & ~(0x00000001 | 0x00000200 | 0x00020000)
    changed := false
    if borderlessStyle != style {
        DllCall("user32\SetWindowLongPtrW", "Ptr", comboHwnd,
            "Int", -16, "Ptr", borderlessStyle, "Ptr")
        changed := true
    }
    if borderlessExStyle != exStyle {
        DllCall("user32\SetWindowLongPtrW", "Ptr", comboHwnd,
            "Int", -20, "Ptr", borderlessExStyle, "Ptr")
        changed := true
    }
    if changed
        DllCall("user32\SetWindowPos", "Ptr", comboHwnd, "Ptr", 0,
            "Int", 0, "Int", 0, "Int", 0, "Int", 0,
            "UInt", 0x0237, "Int")
    return true
}

UnregisterDarkComboBoxTheme(comboHwnd) {
    handles := GetComboBoxThemeHandles(comboHwnd)
    DarkComboBoxListThemeRegistry.Unregister(handles.List, handles.Combo)
}

SetEditMargins(hwnd, left, right) {
    if !hwnd
        return false
    marginDpi := UiScaleService.GetEffectiveDpi(hwnd)
    leftPixels := Max(4, Round(left * marginDpi / 96))
    rightPixels := Max(4, Round(right * marginDpi / 96))
    packed := (rightPixels << 16) | (leftPixels & 0xFFFF)
    SendMessage(Win32.EM_SETMARGINS, 0x3, packed, , hwnd)
    return true
}

GetCenteredSingleLineEditHeight(outerHeight) {
    ; 单行 Edit 只保持接近系统原生的文字高度。把一个接近外框高度的
    ; Edit 居中并不会居中文字，反而会让原生文字基线明显偏上。
    return Min(Max(1, outerHeight), Min(22, Max(18, outerHeight - 6)))
}

AddCenteredSingleLineEdit(guiObj, x, y, width, outerHeight,
    backgroundColor, textColor, value := "") {
    innerHeight := GetCenteredSingleLineEditHeight(outerHeight)
    innerY := y + Floor((outerHeight - innerHeight) / 2)
    background := guiObj.Add("Text", "x" x " y" y " w" width
        " h" outerHeight " +0x04000000 Background" backgroundColor)
    inputEdit := guiObj.Add("Edit", "x" x " y" innerY " w" width
        " h" innerHeight " Background" backgroundColor " c" textColor
        " -E0x200", value)
    ; Build the backing surface first so it participates in the initial paint,
    ; then explicitly put the Edit above it for native mouse selection.
    DllCall("user32\SetWindowPos", "Ptr", inputEdit.Hwnd, "Ptr", 0,
        "Int", 0, "Int", 0, "Int", 0, "Int", 0,
        "UInt", 0x0213, "Int")
    SetEditMargins(inputEdit.Hwnd, 8, 8)
    background.OnEvent("Click",
        PlaceSingleLineEditCaretAtPointer.Bind(inputEdit))
    return {Background: background, Edit: inputEdit}
}

SetMultilineEditPadding(hwnd, left := 8, top := 5, right := 8,
        bottom := 5) {
    if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    clientRect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "Ptr", hwnd, "Ptr", clientRect,
            "Int")
        return false
    windowDpi := UiScaleService.GetEffectiveDpi(hwnd)
    leftPx := Max(1, Round(left * windowDpi / 96))
    topPx := Max(1, Round(top * windowDpi / 96))
    rightPx := Max(1, Round(right * windowDpi / 96))
    bottomPx := Max(1, Round(bottom * windowDpi / 96))
    width := NumGet(clientRect, 8, "Int")
    height := NumGet(clientRect, 12, "Int")
    NumPut("Int", leftPx, "Int", topPx,
        "Int", Max(leftPx + 1, width - rightPx),
        "Int", Max(topPx + 1, height - bottomPx), clientRect)
    SendMessage(Win32.EM_SETRECT, 0, clientRect.Ptr, , hwnd)
    return true
}

GetMultilineEditLineMetrics(hwnd, visibleLines := 2,
        horizontalPadding := 8, verticalPadding := 6, dpi := 0) {
    if !hwnd || visibleLines < 1
            || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return ""
    if !dpi
        dpi := UiScaleService.GetEffectiveDpi(hwnd)
    deviceContext := DllCall("user32\GetDC", "Ptr", hwnd, "Ptr")
    if !deviceContext
        return ""
    fontHandle := SendMessage(Win32.WM_GETFONT, 0, 0, , hwnd)
    previousFont := fontHandle ? DllCall("gdi32\SelectObject", "Ptr",
        deviceContext, "Ptr", fontHandle, "Ptr") : 0
    textMetrics := Buffer(60, 0)
    try {
        if !DllCall("gdi32\GetTextMetricsW", "Ptr", deviceContext,
                "Ptr", textMetrics, "Int")
            return ""
        lineHeight := Max(1, NumGet(textMetrics, 0, "Int"))
    } finally {
        if previousFont
            DllCall("gdi32\SelectObject", "Ptr", deviceContext,
                "Ptr", previousFont, "Ptr")
        DllCall("user32\ReleaseDC", "Ptr", hwnd, "Ptr", deviceContext)
    }
    horizontalPaddingPx := Max(1,
        Round(horizontalPadding * dpi / 96))
    verticalPaddingPx := Max(1, Round(verticalPadding * dpi / 96))
    clientHeightPx := lineHeight * visibleLines + verticalPaddingPx * 2
    editHeightDip := Max(1, Round(clientHeightPx * 96 / dpi))
    return {
        Dpi: dpi,
        VisibleLines: visibleLines,
        LineHeightPx: lineHeight,
        HorizontalPaddingPx: horizontalPaddingPx,
        VerticalPaddingPx: verticalPaddingPx,
        ClientHeightPx: clientHeightPx,
        EditHeightDip: editHeightDip,
        OuterHeightDip: editHeightDip + 2
    }
}

ApplyMultilineEditLineMetrics(hwnd, metrics) {
    if !hwnd || !IsObject(metrics)
            || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
        return false
    clientRect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "Ptr", hwnd, "Ptr", clientRect,
            "Int")
        return false
    width := NumGet(clientRect, 8, "Int")
    height := NumGet(clientRect, 12, "Int")
    leftPx := metrics.HorizontalPaddingPx
    rightPx := metrics.HorizontalPaddingPx
    topPx := metrics.VerticalPaddingPx
    bottomPx := Min(height - metrics.VerticalPaddingPx,
        topPx + metrics.LineHeightPx * metrics.VisibleLines)
    NumPut("Int", leftPx, "Int", topPx, "Int",
        Max(leftPx + 1, width - rightPx), "Int",
        Max(topPx + 1, bottomPx), clientRect)
    SendMessage(Win32.EM_SETRECT, 0, clientRect.Ptr, , hwnd)
    return true
}

SetMultilineEditVisibleLines(hwnd, visibleLines := 2,
        horizontalPadding := 8, verticalPadding := 6, dpi := 0) {
    metrics := GetMultilineEditLineMetrics(hwnd, visibleLines,
        horizontalPadding, verticalPadding, dpi)
    return IsObject(metrics)
        && ApplyMultilineEditLineMetrics(hwnd, metrics)
}

AddPaddedMultilineEdit(guiObj, x, y, width, outerHeight,
        backgroundColor, textColor, value := "") {
    background := guiObj.Add("Text", "x" x " y" y " w" width
        " h" outerHeight " +0x04000000 Background" backgroundColor)
    inputEdit := guiObj.Add("Edit", "x" x " y" (y + 1) " w" width
        " h" Max(1, outerHeight - 2) " Multi WantReturn -VScroll -HScroll"
        " Background" backgroundColor " c" textColor " -E0x200", value)
    DllCall("user32\SetWindowPos", "Ptr", inputEdit.Hwnd, "Ptr", 0,
        "Int", 0, "Int", 0, "Int", 0, "Int", 0,
        "UInt", 0x0213, "Int")
    SetMultilineEditPadding(inputEdit.Hwnd)
    background.OnEvent("Click",
        PlaceMultilineEditCaretAtPointer.Bind(inputEdit))
    return {Background: background, Edit: inputEdit}
}

MovePaddedMultilineEdit(inputControl, x, y, width, outerHeight) {
    inputControl.Background.Move(x, y, width, outerHeight)
    inputControl.Edit.Move(x, y + 1, width, Max(1, outerHeight - 2))
    SetMultilineEditPadding(inputControl.Edit.Hwnd)
}

PlaceSingleLineEditCaretAtPointer(editControl, *) {
    PlaceEditCaretAtPointer(editControl, false)
}

PlaceMultilineEditCaretAtPointer(editControl, *) {
    PlaceEditCaretAtPointer(editControl, true)
}

PlaceEditCaretAtPointer(editControl, usePointerY := false) {
    if !editControl || !editControl.Hwnd
        return
    cursorPoint := Buffer(8, 0)
    if !DllCall("user32\GetCursorPos", "Ptr", cursorPoint, "Int")
            || !DllCall("user32\ScreenToClient", "Ptr", editControl.Hwnd,
                "Ptr", cursorPoint, "Int")
        return
    pointerY := usePointerY ? NumGet(cursorPoint, 4, "Int") : ""
    PlaceEditCaretAtClientPoint(editControl,
        NumGet(cursorPoint, 0, "Int"), pointerY)
}

PlaceEditCaretAtClientPoint(editControl, pointerX, pointerY := "") {
    if !editControl || !editControl.Hwnd
        return false
    clientRect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "Ptr", editControl.Hwnd,
            "Ptr", clientRect, "Int")
        return false
    clientWidth := NumGet(clientRect, 8, "Int")
    clientHeight := NumGet(clientRect, 12, "Int")
    if clientWidth <= 0 || clientHeight <= 0
        return false
    pointerX := Max(0, Min(Integer(pointerX), clientWidth - 1))
    pointerY := pointerY == "" ? Floor(clientHeight / 2)
        : Max(0, Min(Integer(pointerY), clientHeight - 1))
    packedPoint := (pointerX & 0xFFFF) | ((pointerY & 0xFFFF) << 16)
    try {
        ControlFocus(editControl)
        characterIndex := SendMessage(Win32.EM_CHARFROMPOS, 0,
            packedPoint, , editControl.Hwnd) & 0xFFFF
        SendMessage(Win32.EM_SETSEL, characterIndex, characterIndex, ,
            editControl.Hwnd)
        return true
    }
    return false
}
