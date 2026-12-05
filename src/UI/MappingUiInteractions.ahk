class MappingUiInteractions {
    static SubclassId := 0x524D50
    static ClickMessage := 0x8052

    __New(guiObj, parentColor, svgRenderer := "") {
        this.Gui := guiObj
        this.Controls := Map()
        this.AttachedHwnds := Map()
        this.HoveredHwnd := 0
        this.PressedHwnd := 0
        this.PendingButtonClicks := Map()
        this.TextInputTargets := Map()
        this.FocusSinkHwnd := 0
        this.HandCursor := 0
        this.TextCursor := 0
        this.ArrowCursor := 0
        this.PointerFeedbackFrozen := false
        this.Disposed := false
        this.WheelPropagationGuard := ""
        this.Painter := RoundedButtonPainter(parentColor)
        this.SvgRenderer := IsObject(svgRenderer) ? svgRenderer : ""
        this.Tooltip := ""
        this.SubclassMethod := ""
        this.SubclassCallback := 0
        this.DrawCallback := ""
        this.ClickCallback := ""
        this.PointerDownCallback := ""
        try {
            this.WheelPropagationGuard :=
                WindowWheelPropagationGuard.ForOwnedWindow(this.Gui)
            this.SubclassMethod := ObjBindMethod(this, "SubclassProc")
            this.SubclassCallback := CallbackCreate(this.SubclassMethod, "", 6)
            this.DrawCallback := ObjBindMethod(this, "OnDrawItem")
            this.ClickCallback := ObjBindMethod(this, "OnDeferredClick")
            this.PointerDownCallback := ObjBindMethod(this,
                "OnGlobalPointerDown")
            OnMessage(0x002B, this.DrawCallback)
            OnMessage(MappingUiInteractions.ClickMessage, this.ClickCallback)
            OnMessage(Win32.WM_LBUTTONDOWN, this.PointerDownCallback)
            OnMessage(Win32.WM_LBUTTONDBLCLK, this.PointerDownCallback)
        } catch as registrationError {
            try this.Dispose()
            throw registrationError
        }
    }

    RegisterButton(control, normalColor, callback,
        hoverColor := "", pressedColor := "", multiline := false,
        textColor := "") {
        hwnd := control.Hwnd
        if !hwnd || !this.Painter.Ready
            return false
        try control.SetFont("norm bold",
            LocalizationService.GetLanguageSystemUiFontName())
        ; Text 控件默认会把鼠标命中透传给父窗口。SS_NOTIFY(0x100)
        ; 必须在子类化前启用，否则自绘成功但永远收不到按下/松开消息。
        try control.Opt("+0x100 +0x10000") ; SS_NOTIFY | WS_TABSTOP
        catch
            return false
        if textColor == ""
            textColor := MappingWindow.Colors.Text
        if hoverColor == ""
            hoverColor := this.AdjustInteractiveColor(normalColor,
                textColor)
        if pressedColor == ""
            pressedColor := this.AdjustInteractiveColor(hoverColor,
                textColor, 0.08)
        state := {
            Kind: "button", Control: control, Callback: callback,
            Normal: normalColor, Hover: hoverColor, Pressed: pressedColor,
            Current: normalColor, TextColor: textColor,
            Multiline: multiline, Interactive: true,
            TextAlign: "center", TextInsetDip: 6,
            RadiusDip: RoundedButtonPainter.RadiusDip,
            KeyboardGeneration: 0, SuppressNextActivation: false,
            TooltipText: ""
        }
        this.Controls[hwnd] := state
        if !this.Attach(hwnd) || !this.EnableOwnerDraw(control) {
            this.Detach(hwnd)
            ControlAccessibilityService.ClearButton(hwnd)
            this.Controls.Delete(hwnd)
            return false
        }
        ControlAccessibilityService.RegisterButton(hwnd, Tr("按下"))
        this.Redraw(hwnd)
        return true
    }

    SetButtonTooltip(control, text) {
        try hwnd := control.Hwnd
        catch
            return false
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        state.TooltipText := String(text)
        if state.TooltipText != ""
            this.EnsureTooltip()
        else if IsObject(this.Tooltip)
                && (this.HoveredHwnd == hwnd
                    || this.Tooltip.PendingHwnd == hwnd
                    || this.Tooltip.VisibleHwnd == hwnd)
            this.HideTooltip()
        return true
    }

    EnsureTooltip() {
        if !IsObject(this.Tooltip)
            this.Tooltip := DarkTooltipWindow(this.Gui)
        return this.Tooltip
    }

    HideTooltip() {
        if IsObject(this.Tooltip)
            this.Tooltip.Hide()
    }

    RegisterIconSurface(control, backgroundColor, iconColor := "") {
        hwnd := control.Hwnd
        if !hwnd || !this.Painter.Ready
            return false
        if iconColor == ""
            iconColor := MappingWindow.Colors.Hint
        state := {
            Kind: "icon", Control: control,
            Normal: backgroundColor, Hover: backgroundColor,
            Pressed: backgroundColor, Current: backgroundColor,
            TextColor: iconColor, TextInsetDip: 0,
            Multiline: false, Interactive: false
        }
        this.Controls[hwnd] := state
        if !this.Attach(hwnd) || !this.EnableOwnerDraw(control) {
            this.Detach(hwnd)
            this.Controls.Delete(hwnd)
            return false
        }
        this.Redraw(hwnd)
        return true
    }

    RegisterContainerSurface(control, backgroundColor, borderColor := "",
            borderWidthDip := 1.5, radiusDip := 6) {
        hwnd := control.Hwnd
        if !hwnd || !this.Painter.Ready
            return false
        try control.Opt("+Disabled")
        state := {
            Kind: "container", Control: control,
            Normal: backgroundColor, Hover: backgroundColor,
            Pressed: backgroundColor, Current: backgroundColor,
            TextColor: "", TextInsetDip: 0,
            Multiline: false, Interactive: false,
            BorderColor: borderColor,
            BorderWidthDip: borderWidthDip,
            RadiusDip: radiusDip
        }
        this.Controls[hwnd] := state
        if !this.Attach(hwnd) || !this.EnableOwnerDraw(control) {
            this.Detach(hwnd)
            this.Controls.Delete(hwnd)
            return false
        }
        this.Redraw(hwnd)
        return true
    }

    SetContainerAppearance(control, backgroundColor, borderColor := "") {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "container"
            return false
        state.Normal := backgroundColor
        state.Current := backgroundColor
        state.Hover := backgroundColor
        state.Pressed := backgroundColor
        if borderColor != ""
            state.BorderColor := borderColor
        this.Redraw(hwnd)
        return true
    }

    RegisterDashedDivider(control, backgroundColor, lineColor,
            dashWidthDip, dashGapDip, dashHeightDip) {
        hwnd := control.Hwnd
        if !hwnd || !this.Painter.Ready
            return false
        state := {
            Kind: "divider", Control: control,
            BackgroundColor: backgroundColor, LineColor: lineColor,
            DashWidthDip: dashWidthDip, DashGapDip: dashGapDip,
            DashHeightDip: dashHeightDip
        }
        this.Controls[hwnd] := state
        if !this.EnableOwnerDraw(control) {
            this.Controls.Delete(hwnd)
            return false
        }
        this.Redraw(hwnd)
        return true
    }

    RegisterHandCursor(control) {
        return this.RegisterCursorControl(control, "hand")
    }

    RegisterTextCursor(control) {
        return this.RegisterCursorControl(control, "text")
    }

    RegisterTextInput(inputControl, hitTarget := "", cursorKind := "text",
            hideCaret := false) {
        try inputHwnd := inputControl.Hwnd
        catch
            return false
        if !inputHwnd
            return false
        this.Controls[inputHwnd] := {
            Kind: "text", Control: inputControl, TextInput: true,
            CursorKind: cursorKind, FocusCount: 0,
            HideCaret: !!hideCaret
        }
        this.TextInputTargets[inputHwnd] := inputHwnd
        if !this.Attach(inputHwnd) {
            this.Controls.Delete(inputHwnd)
            this.TextInputTargets.Delete(inputHwnd)
            return false
        }
        if IsObject(hitTarget) {
            try hitTargetHwnd := hitTarget.Hwnd
            catch {
                this.Detach(inputHwnd)
                this.Controls.Delete(inputHwnd)
                this.TextInputTargets.Delete(inputHwnd)
                return false
            }
            if !hitTargetHwnd || !this.RegisterTextCursor(hitTarget) {
                this.Detach(inputHwnd)
                this.Controls.Delete(inputHwnd)
                this.TextInputTargets.Delete(inputHwnd)
                return false
            }
            this.TextInputTargets[hitTargetHwnd] := inputHwnd
        }
        return true
    }

    EnableHiddenVerticalWheelScroll(inputControl, linesPerNotch := 2,
            afterScroll := "") {
        try hwnd := inputControl.Hwnd
        catch
            return false
        if !hwnd || !this.Controls.Has(hwnd)
            return false
        if afterScroll != "" && !IsObject(afterScroll)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "text"
            return false
        state.HiddenWheelScrollLines := Max(1, Integer(linesPerNotch))
        state.WheelDelta := 0
        state.AfterWheelScroll := IsObject(afterScroll) ? afterScroll : ""
        return true
    }

    SuppressTextInputWheelScroll(inputControl) {
        try hwnd := inputControl.Hwnd
        catch
            return false
        if !hwnd || !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "text"
            return false
        state.SuppressWheelScroll := true
        return true
    }

    RegisterFocusRedirect(control, targetControl) {
        try hwnd := control.Hwnd
        catch
            return false
        try targetHwnd := targetControl.Hwnd
        catch
            return false
        if !hwnd || !targetHwnd
            return false
        this.Controls[hwnd] := {
            Kind: "focusRedirect", Control: control, TargetHwnd: targetHwnd
        }
        this.TextInputTargets[hwnd] := targetHwnd
        if this.Attach(hwnd)
            return true
        this.Controls.Delete(hwnd)
        this.TextInputTargets.Delete(hwnd)
        return false
    }

    SetFocusSink(control) {
        try hwnd := control.Hwnd
        catch
            return false
        if !hwnd
            return false
        this.FocusSinkHwnd := hwnd
        return true
    }

    RegisterCursorControl(control, cursorKind) {
        hwnd := control.Hwnd
        if !hwnd
            return false
        this.Controls[hwnd] := {Kind: cursorKind, Control: control}
        if this.Attach(hwnd)
            return true
        this.Controls.Delete(hwnd)
        return false
    }

    Attach(hwnd) {
        attached := !!DllCall("comctl32\SetWindowSubclass", "Ptr", hwnd,
            "Ptr", this.SubclassCallback, "UPtr", MappingUiInteractions.SubclassId,
            "UPtr", 0, "Int")
        if attached
            this.AttachedHwnds[hwnd] := true
        return attached
    }

    Detach(hwnd) {
        if !hwnd || !this.SubclassCallback || !this.AttachedHwnds.Has(hwnd)
            return true
        if !DllCall("user32\IsWindow", "Ptr", hwnd, "Int") {
            this.AttachedHwnds.Delete(hwnd)
            return true
        }
        detached := false
        try detached := !!DllCall("comctl32\RemoveWindowSubclass", "Ptr", hwnd,
            "Ptr", this.SubclassCallback, "UPtr", MappingUiInteractions.SubclassId,
            "Int")
        if detached
            this.AttachedHwnds.Delete(hwnd)
        return detached
    }

    EnableOwnerDraw(control) {
        hwnd := control.Hwnd
        style := DllCall("user32\GetWindowLongW", "Ptr", hwnd, "Int", -16, "Int")
        ownerDrawStyle := (style & ~0x1F) | 0x0D
        if ownerDrawStyle != style {
            DllCall("kernel32\SetLastError", "UInt", 0)
            previousStyle := DllCall("user32\SetWindowLongW", "Ptr", hwnd,
                "Int", -16, "Int", ownerDrawStyle, "Int")
            if !previousStyle && A_LastError
                return false
            DllCall("user32\SetWindowPos", "Ptr", hwnd, "Ptr", 0,
                "Int", 0, "Int", 0, "Int", 0, "Int", 0,
                "UInt", 0x0037, "Int")
        }
        return true
    }

    OnDrawItem(wParam, lParam, msg, hwnd) {
        if this.Disposed || !lParam
            return
        itemHwndOffset := A_PtrSize == 8 ? 24 : 20
        itemHwnd := NumGet(lParam, itemHwndOffset, "Ptr")
        if !this.Controls.Has(itemHwnd)
            return
        state := this.Controls[itemHwnd]
        if state.Kind != "button" && state.Kind != "icon"
                && state.Kind != "container" && state.Kind != "divider"
            return
        hdcOffset := itemHwndOffset + A_PtrSize
        rectOffset := hdcOffset + A_PtrSize
        hdc := NumGet(lParam, hdcOffset, "Ptr")
        width := NumGet(lParam, rectOffset + 8, "Int")
            - NumGet(lParam, rectOffset, "Int")
        height := NumGet(lParam, rectOffset + 12, "Int")
            - NumGet(lParam, rectOffset + 4, "Int")
        drawn := this.Painter.Draw(hdc, width, height, state)
        if drawn
            return 1
    }

    SubclassProc(hwnd, message, wParam, lParam, subclassId, referenceData) {
        try {
            if message == 0x0082 { ; WM_NCDESTROY
                this.RemoveControl(hwnd)
                if this.Disposed && !this.AttachedHwnds.Count
                    SetTimer(ObjBindMethod(this,
                        "ReleaseSubclassCallbackIfUnused"), -1)
                return this.DefSubclassProc(hwnd, message, wParam, lParam)
            }
            if !this.Controls.Has(hwnd)
                return this.DefSubclassProc(hwnd, message, wParam, lParam)
            state := this.Controls[hwnd]
            if state.Kind == "button" && state.HasOwnProp("Preflight")
                    && (message == 0x0200 || message == 0x0201
                        || message == 0x0203 || message == Win32.WM_KEYDOWN)
                state.Preflight.Call()
            switch message {
                case Win32.WM_SETFOCUS:
                    if state.Kind == "focusRedirect" {
                        this.MoveKeyboardFocus(state.TargetHwnd)
                        return 0
                    }
                    if state.HasOwnProp("TextInput") && state.TextInput {
                        state.FocusCount += 1
                        result := this.DefSubclassProc(hwnd, message,
                            wParam, lParam)
                        this.EnsureTextInputCaret(hwnd)
                        if state.HideCaret
                            this.HideTextInputCaret(hwnd)
                        return result
                    }
                case Win32.WM_KILLFOCUS:
                    if state.HasOwnProp("TextInput") && state.TextInput {
                        result := this.DefSubclassProc(hwnd, message,
                            wParam, lParam)
                        try DllCall("user32\HideCaret", "Ptr", hwnd, "Int")
                        try DllCall("user32\DestroyCaret", "Int")
                        return result
                    }
                case 0x0200:
                    if state.Kind == "button" && state.Interactive
                        this.UpdateHover(hwnd)
                case 0x02A3:
                    if state.Kind == "button"
                        this.HandleMouseLeave(hwnd)
                case 0x0201, 0x0203:
                    if state.Kind == "focusRedirect" {
                        this.MoveKeyboardFocus(state.TargetHwnd)
                        return 0
                    }
                    if state.Kind == "icon" || state.Kind == "container"
                        return 0
                    if state.Kind == "text" && state.HideCaret {
                        result := this.DefSubclassProc(hwnd, message,
                            wParam, lParam)
                        this.HideTextInputCaret(hwnd)
                        return result
                    }
                    if state.Kind != "text"
                        this.MoveKeyboardFocus(hwnd)
                    if state.Kind == "button" {
                        if !state.Interactive
                            return 0
                        if state.HasOwnProp("PointerDownHandler")
                                && IsObject(state.PointerDownHandler)
                                && state.PointerDownHandler.Call(hwnd)
                            return 0
                        this.BeginPress(hwnd)
                        return 0
                    }
                case 0x0202:
                    if state.Kind == "focusRedirect" {
                        this.MoveKeyboardFocus(state.TargetHwnd)
                        return 0
                    }
                    if state.Kind == "header" {
                        if this.IsClientPointInside(hwnd, lParam)
                            this.QueueClick(hwnd)
                        return 0
                    }
                    if state.Kind == "text" && state.HideCaret {
                        result := this.DefSubclassProc(hwnd, message,
                            wParam, lParam)
                        this.HideTextInputCaret(hwnd)
                        return result
                    }
                    if state.Kind == "button" {
                        if !state.Interactive
                            return 0
                        this.EndPress(hwnd, lParam)
                        return 0
                    }
                case Win32.WM_MOUSEWHEEL:
                    if state.Kind == "focusRedirect" {
                        SendMessage(Win32.WM_MOUSEWHEEL, wParam, lParam, ,
                            state.TargetHwnd)
                        return 0
                    }
                    if state.HasOwnProp("SuppressWheelScroll")
                            && state.SuppressWheelScroll
                        return 0
                    if state.HasOwnProp("HiddenWheelScrollLines") {
                        wheelDelta := (wParam >> 16) & 0xFFFF
                        if wheelDelta & 0x8000
                            wheelDelta -= 0x10000
                        state.WheelDelta += wheelDelta
                        wheelNotches := state.WheelDelta >= 0
                            ? Floor(state.WheelDelta / 120)
                            : Ceil(state.WheelDelta / 120)
                        if wheelNotches {
                            state.WheelDelta -= wheelNotches * 120
                            SendMessage(0x00B6, 0,
                                -wheelNotches
                                    * state.HiddenWheelScrollLines, , hwnd)
                            if IsObject(state.AfterWheelScroll)
                                state.AfterWheelScroll.Call()
                        }
                        return 0
                    }
                case Win32.WM_KEYDOWN:
                    if state.Kind == "button" && state.Interactive
                            && (wParam == 0x0D || wParam == 0x20) {
                        ; bit 30 表示按键此前已按下；屏蔽自动重复，单次键盘操作
                        ; 与鼠标抬起一样只执行一次并保留 50ms 反馈。
                        if !(lParam & 0x40000000)
                            this.ActivateButtonFromKeyboard(hwnd)
                        return 0
                    }
                case 0x007B, 0x0301: ; WM_CONTEXTMENU / WM_COPY
                    if state.Kind == "header" || state.Kind == "focusRedirect"
                        return 0
                case 0x0020:
                    if state.Kind == "icon" || state.Kind == "container"
                        return this.DefSubclassProc(hwnd, message,
                            wParam, lParam)
                    if DllCall("user32\IsWindowEnabled", "Ptr", hwnd, "Int")
                            && (state.Kind != "button" || state.Interactive) {
                        cursorKind := state.HasOwnProp("CursorKind")
                            ? state.CursorKind : state.Kind
                        cursorKind := state.Kind == "text"
                                && (this.IsScrollBarHitTestCode(lParam)
                                    || this.IsPointerOverTextInputScrollBar(
                                        hwnd))
                            ? "arrow" : cursorKind
                        this.SetCursor(cursorKind)
                        return 1
                    }
                case 0x001F:
                    if this.PressedHwnd == hwnd
                        this.CancelPress()
                case 0x0215:
                    if this.PressedHwnd == hwnd
                        this.CancelPress(false)
            }
        } catch {
            ; 原生窗口过程边界不允许 AHK 异常向外传播。
        }
        return this.DefSubclassProc(hwnd, message, wParam, lParam)
    }

    DefSubclassProc(hwnd, message, wParam, lParam) {
        return DllCall("comctl32\DefSubclassProc", "Ptr", hwnd,
            "UInt", message, "Ptr", wParam, "Ptr", lParam, "Ptr")
    }

    UpdateHover(hwnd) {
        if this.PointerFeedbackFrozen
            return
        if !this.Controls.Has(hwnd)
            return
        state := this.Controls[hwnd]
        if this.PressedHwnd {
            if this.PressedHwnd != hwnd
                return
            inside := this.IsPointerInside(hwnd)
            this.HoveredHwnd := inside ? hwnd : 0
            state.Current := inside ? state.Pressed : state.Normal
            this.Redraw(hwnd)
            return
        }
        if this.HoveredHwnd == hwnd
            return
        this.RestoreHovered()
        this.HoveredHwnd := hwnd
        state.Current := state.Hover
        this.TrackMouseLeave(hwnd)
        this.Redraw(hwnd)
        if state.TooltipText != ""
            this.EnsureTooltip().Schedule(hwnd, state.TooltipText)
        else
            this.HideTooltip()
    }

    HandleMouseLeave(hwnd) {
        if this.PointerFeedbackFrozen
            return
        if !this.Controls.Has(hwnd)
            return
        state := this.Controls[hwnd]
        if this.PressedHwnd == hwnd {
            if !this.IsPointerInside(hwnd) {
                this.HideTooltip()
                this.HoveredHwnd := 0
                state.Current := state.Normal
                this.Redraw(hwnd)
            }
            return
        }
        if this.HoveredHwnd == hwnd {
            this.HideTooltip()
            this.HoveredHwnd := 0
            state.Current := state.Normal
            this.Redraw(hwnd)
        }
    }

    BeginPress(hwnd) {
        if !this.Controls.Has(hwnd)
            return
        if this.PressedHwnd && this.PressedHwnd != hwnd
            this.CancelPress()
        this.HideTooltip()
        state := this.Controls[hwnd]
        this.PressedHwnd := hwnd
        this.HoveredHwnd := hwnd
        state.Current := state.Pressed
        this.TrackMouseLeave(hwnd)
        this.Redraw(hwnd)
        DllCall("user32\SetCapture", "Ptr", hwnd, "Ptr")
    }

    EndPress(hwnd, lParam) {
        if this.PressedHwnd != hwnd
            return
        this.PressedHwnd := 0
        inside := this.IsClientPointInside(hwnd, lParam)
        if DllCall("user32\GetCapture", "Ptr") == hwnd
            DllCall("user32\ReleaseCapture", "Int")
        if !this.Controls.Has(hwnd)
            return
        state := this.Controls[hwnd]
        if !inside {
            this.HideTooltip()
            this.HoveredHwnd := 0
            state.Current := state.Normal
            this.Redraw(hwnd)
            return
        }
        this.HoveredHwnd := hwnd
        state.Current := state.Hover
        this.TrackMouseLeave(hwnd)
        this.Redraw(hwnd)
        this.QueueClick(hwnd)
    }

    EnsureTextInputCaret(hwnd) {
        if !hwnd || DllCall("user32\GetFocus", "Ptr") != hwnd
            return false
        clientRect := Buffer(16, 0)
        if !DllCall("user32\GetClientRect", "Ptr", hwnd,
                "Ptr", clientRect, "Int")
            return false
        clientHeight := NumGet(clientRect, 12, "Int")
        formatRect := Buffer(16, 0)
        SendMessage(0x00B2, 0, formatRect.Ptr, , hwnd) ; EM_GETRECT
        formatLeft := NumGet(formatRect, 0, "Int")
        formatTop := NumGet(formatRect, 4, "Int")
        textLength := SendMessage(0x000E, 0, 0, , hwnd) ; WM_GETTEXTLENGTH
        caretHeight := this.GetTextInputCaretHeight(hwnd, clientHeight)
        try DllCall("user32\HideCaret", "Ptr", hwnd, "Int")
        try DllCall("user32\DestroyCaret", "Int")
        if !DllCall("user32\CreateCaret", "Ptr", hwnd, "Ptr", 0,
                "Int", 1, "Int", caretHeight, "Int")
            return false
        selectionStart := Buffer(4, 0)
        selectionEnd := Buffer(4, 0)
        SendMessage(Win32.EM_GETSEL, selectionStart.Ptr,
            selectionEnd.Ptr, , hwnd)
        characterIndex := NumGet(selectionEnd, 0, "UInt")
        packedPosition := SendMessage(0x00D6, characterIndex, 0, , hwnd)
        caretX := packedPosition & 0xFFFF
        caretY := (packedPosition >> 16) & 0xFFFF
        if caretX & 0x8000
            caretX -= 0x10000
        if caretY & 0x8000
            caretY -= 0x10000
        if !textLength || (packedPosition & 0xFFFFFFFF) == 0xFFFFFFFF
                || caretX < formatLeft || caretY < formatTop {
            caretX := formatLeft
            caretY := formatTop
        }
        DllCall("user32\SetCaretPos", "Int", Max(0, caretX),
            "Int", Max(0, caretY), "Int")
        return !!DllCall("user32\ShowCaret", "Ptr", hwnd, "Int")
    }

    HideTextInputCaret(hwnd) {
        if !hwnd || DllCall("user32\GetFocus", "Ptr") != hwnd
            return false
        info := Buffer(72, 0)
        NumPut("UInt", info.Size, info, 0)
        threadId := DllCall("user32\GetWindowThreadProcessId", "Ptr", hwnd,
            "Ptr", 0, "UInt")
        if DllCall("user32\GetGUIThreadInfo", "UInt", threadId, "Ptr", info,
                "Int") && (!(NumGet(info, 4, "UInt") & 0x00000001)
                    || NumGet(info, 48, "Ptr") != hwnd)
            return true
        return !!DllCall("user32\HideCaret", "Ptr", hwnd, "Int")
    }

    GetTextInputCaretHeight(hwnd, clientHeight) {
        style := DllCall("user32\GetWindowLongW", "Ptr", hwnd,
            "Int", -16, "Int")
        if !(style & 0x0004) ; ES_MULTILINE
            return Max(1, clientHeight - 4)
        deviceContext := DllCall("user32\GetDC", "Ptr", hwnd, "Ptr")
        if !deviceContext
            return Max(1, Min(clientHeight - 2, 18))
        fontHandle := SendMessage(Win32.WM_GETFONT, 0, 0, , hwnd)
        previousFont := fontHandle ? DllCall("gdi32\SelectObject", "Ptr",
            deviceContext, "Ptr", fontHandle, "Ptr") : 0
        textMetrics := Buffer(60, 0)
        try {
            if DllCall("gdi32\GetTextMetricsW", "Ptr", deviceContext,
                    "Ptr", textMetrics, "Int")
                return Max(1, Min(clientHeight - 2,
                    NumGet(textMetrics, 0, "Int")))
            return Max(1, Min(clientHeight - 2, 18))
        } finally {
            if previousFont
                DllCall("gdi32\SelectObject", "Ptr", deviceContext,
                    "Ptr", previousFont, "Ptr")
            DllCall("user32\ReleaseDC", "Ptr", hwnd,
                "Ptr", deviceContext)
        }
    }

    OnGlobalPointerDown(wParam, lParam, msg, hwnd) {
        if this.Disposed || !hwnd || !this.Gui || !this.Gui.Hwnd
            return
        rootHwnd := DllCall("user32\GetAncestor", "Ptr", hwnd,
            "UInt", 2, "Ptr") ; GA_ROOT
        if rootHwnd != this.Gui.Hwnd
            return
        ; Clicking the real client background must remove keyboard focus from
        ; child controls even when the focused child is not an Edit control.
        if hwnd == this.Gui.Hwnd {
            this.HideTooltip()
            focusTarget := this.GetFocusSinkHwnd(this.Gui.Hwnd)
            this.MoveKeyboardFocus(focusTarget)
            return
        }
        if this.IsTextInputTarget(hwnd)
            return
        focusedHwnd := DllCall("user32\GetFocus", "Ptr")
        if !this.IsTextInputTarget(focusedHwnd)
            return
        focusTarget := this.GetFocusSinkHwnd(
            hwnd != this.Gui.Hwnd ? hwnd : this.Gui.Hwnd)
        DllCall("user32\SetFocus", "Ptr", focusTarget, "Ptr")
    }

    GetFocusSinkHwnd(fallbackHwnd) {
        focusTarget := this.FocusSinkHwnd
        if !focusTarget || !DllCall("user32\IsWindow", "Ptr", focusTarget,
                "Int") || !DllCall("user32\IsWindowEnabled", "Ptr",
                focusTarget, "Int")
            return fallbackHwnd
        return focusTarget
    }

    IsTextInputTarget(hwnd) {
        if !hwnd || !this.TextInputTargets.Has(hwnd)
            return false
        targetHwnd := this.TextInputTargets[hwnd]
        if DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
                && DllCall("user32\IsWindow", "Ptr", targetHwnd, "Int")
            return true
        this.TextInputTargets.Delete(hwnd)
        return false
    }

    QueueClick(hwnd) {
        if this.Controls.Has(hwnd)
                && this.Controls[hwnd].Kind == "button" {
            state := this.Controls[hwnd]
            if state.SuppressNextActivation {
                state.SuppressNextActivation := false
                if this.PendingButtonClicks.Has(hwnd)
                    this.PendingButtonClicks.Delete(hwnd)
                return false
            }
            if this.PendingButtonClicks.Has(hwnd)
                return
            this.PendingButtonClicks[hwnd] := true
        }
        if !DllCall("user32\PostMessageW", "Ptr", this.Gui.Hwnd,
                "UInt", MappingUiInteractions.ClickMessage, "Ptr", hwnd,
                "Ptr", 0, "Int")
            SetTimer(ObjBindMethod(this, "RunQueuedClick", hwnd), -1)
        return true
    }

    SuppressNextButtonActivation(hwnd) {
        if this.Disposed || !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        state.SuppressNextActivation := true
        return true
    }

    ScheduleSuppressedButtonActivationReset(delayMs := 100) {
        if this.Disposed
            return false
        delayMs := Max(1, Integer(delayMs))
        SetTimer(ObjBindMethod(this, "ResetSuppressedButtonActivations"),
            -delayMs)
        return true
    }

    ResetSuppressedButtonActivations(*) {
        if this.Disposed
            return false
        for hwnd, state in this.Controls {
            if state.Kind == "button"
                    && state.HasOwnProp("SuppressNextActivation")
                state.SuppressNextActivation := false
        }
        return true
    }

    IsClientPointInside(hwnd, lParam) {
        clientRect := Buffer(16, 0)
        if !DllCall("user32\GetClientRect", "Ptr", hwnd, "Ptr", clientRect, "Int")
            return false
        x := lParam & 0xFFFF
        y := (lParam >> 16) & 0xFFFF
        if x & 0x8000
            x -= 0x10000
        if y & 0x8000
            y -= 0x10000
        return x >= 0 && y >= 0
            && x < NumGet(clientRect, 8, "Int")
            && y < NumGet(clientRect, 12, "Int")
    }

    OnDeferredClick(wParam, lParam, msg, hwnd) {
        if this.Disposed || hwnd != this.Gui.Hwnd
            return
        this.RunQueuedClick(wParam)
        return 0
    }

    RunQueuedClick(hwnd, *) {
        if this.PendingButtonClicks.Has(hwnd)
            this.PendingButtonClicks.Delete(hwnd)
        this.RunClick(hwnd)
    }

    RunClick(hwnd, *) {
        if this.Disposed || !this.Controls.Has(hwnd)
            return
        state := this.Controls[hwnd]
        if state.Kind == "button" && !state.Interactive
            return
        if state.Kind == "button"
            && DllCall("user32\IsWindowEnabled", "Ptr", hwnd, "Int") {
            this.MoveKeyboardFocus(hwnd)
            state.Callback.Call()
        }
    }

    ActivateButtonFromKeyboard(hwnd) {
        if this.Disposed || !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button" || !state.Interactive
            return false
        state.KeyboardGeneration++
        generation := state.KeyboardGeneration
        state.Current := state.Pressed
        this.Redraw(hwnd)
        this.QueueClick(hwnd)
        SetTimer(ObjBindMethod(this, "ResetKeyboardFeedback", hwnd,
            generation), -50)
        return true
    }

    ResetKeyboardFeedback(hwnd, generation, *) {
        if this.Disposed || !this.Controls.Has(hwnd)
            return
        state := this.Controls[hwnd]
        if state.Kind != "button" || state.KeyboardGeneration != generation
            return
        state.Current := !this.PointerFeedbackFrozen
                && state.Interactive && this.IsPointerInside(hwnd)
            ? state.Hover : state.Normal
        this.Redraw(hwnd)
    }

    SetTextNoErase(control, text) {
        text := String(text)
        if control.Text == text
            return false
        DllCall("user32\SendMessageW", "Ptr", control.Hwnd,
            "UInt", 0x000B, "UPtr", 0, "Ptr", 0, "Ptr") ; WM_SETREDRAW
        try control.Text := text
        finally DllCall("user32\SendMessageW", "Ptr", control.Hwnd,
            "UInt", 0x000B, "UPtr", 1, "Ptr", 0, "Ptr")
        this.Redraw(control.Hwnd) ; RDW_INVALIDATE | RDW_NOERASE | RDW_UPDATENOW
        return true
    }

    MoveKeyboardFocus(hwnd) {
        if hwnd && DllCall("user32\GetFocus", "Ptr") != hwnd
            DllCall("user32\SetFocus", "Ptr", hwnd, "Ptr")
    }

    CancelPress(releaseCapture := true) {
        this.HideTooltip()
        hwnd := this.PressedHwnd
        this.PressedHwnd := 0
        if !hwnd
            return
        if this.Controls.Has(hwnd) {
            state := this.Controls[hwnd]
            state.Current := state.Normal
            this.Redraw(hwnd)
        }
        if this.HoveredHwnd == hwnd
            this.HoveredHwnd := 0
        if releaseCapture && DllCall("user32\GetCapture", "Ptr") == hwnd
            DllCall("user32\ReleaseCapture", "Int")
    }

    RestoreHovered() {
        this.HideTooltip()
        hwnd := this.HoveredHwnd
        this.HoveredHwnd := 0
        if hwnd && this.Controls.Has(hwnd) {
            state := this.Controls[hwnd]
            if state.Kind == "button" {
                state.Current := state.Normal
                this.Redraw(hwnd)
            }
        }
    }

    SetPointerFeedbackFrozen(frozen := true) {
        frozen := !!frozen
        if this.PointerFeedbackFrozen == frozen
            return false
        if frozen {
            this.PointerFeedbackFrozen := true
            this.HideTooltip()
            if this.PressedHwnd
                this.CancelPress()
            ; A resize loop can begin while the pointer is still over a button,
            ; or while a delayed keyboard feedback timer has left another
            ; button highlighted. Normalize every owner-draw button before the
            ; first geometry transaction so no stale surface follows the move.
            this.NormalizeButtonFeedback()
            return true
        }
        this.PointerFeedbackFrozen := false
        return this.RestorePointerFeedback()
    }

    NormalizeButtonFeedback() {
        this.HoveredHwnd := 0
        changed := false
        for hwnd, state in this.Controls {
            if state.Kind != "button"
                continue
            if state.Current == state.Normal
                continue
            state.Current := state.Normal
            this.Redraw(hwnd)
            changed := true
        }
        return changed
    }

    RestorePointerFeedback() {
        if this.Disposed || this.PressedHwnd
            return false
        point := Buffer(8, 0)
        if !DllCall("user32\GetCursorPos", "Ptr", point, "Int")
            return false
        this.RestoreHovered()
        cursorX := NumGet(point, 0, "Int")
        cursorY := NumGet(point, 4, "Int")
        for hwnd, state in this.Controls {
            if state.Kind != "button" || !state.Interactive
                continue
            if !this.IsPointInsideWindow(hwnd, cursorX, cursorY)
                continue
            this.HoveredHwnd := hwnd
            state.Current := state.Hover
            this.TrackMouseLeave(hwnd)
            this.Redraw(hwnd)
            if state.TooltipText != ""
                this.EnsureTooltip().Schedule(hwnd, state.TooltipText)
            return true
        }
        return false
    }

    IsPointInsideWindow(hwnd, x, y) {
        rect := Buffer(16, 0)
        if !hwnd || !DllCall("user32\GetWindowRect", "Ptr", hwnd,
                "Ptr", rect, "Int")
            return false
        return x >= NumGet(rect, 0, "Int")
            && x < NumGet(rect, 8, "Int")
            && y >= NumGet(rect, 4, "Int")
            && y < NumGet(rect, 12, "Int")
    }

    SetButtonColor(control, normalColor) {
        return this.SetButtonAppearance(control, normalColor)
    }

    SetButtonPreflight(control, callback) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd) || !IsObject(callback)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        state.Preflight := callback
        return true
    }

    SetButtonPointerDownHandler(control, callback) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd) || !IsObject(callback)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        state.PointerDownHandler := callback
        return true
    }

    SetButtonAppearance(control, normalColor, textColor := "",
            interactive := true, hoverColor := "", pressedColor := "") {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        resolvedTextColor := textColor != "" ? textColor : state.TextColor
        resolvedHover := interactive
            ? (hoverColor != "" ? hoverColor
                : this.AdjustInteractiveColor(normalColor,
                    resolvedTextColor))
            : normalColor
        resolvedPressed := interactive
            ? (pressedColor != "" ? pressedColor
                : this.AdjustInteractiveColor(resolvedHover,
                    resolvedTextColor, 0.08))
            : normalColor
        interactive := !!interactive
        appearanceChanged := state.Normal != normalColor
            || state.Hover != resolvedHover
            || state.Pressed != resolvedPressed
            || state.TextColor != resolvedTextColor
            || state.Interactive != interactive
        if !appearanceChanged
            return false
        textColorChanged := state.TextColor != resolvedTextColor
        state.Normal := normalColor
        state.Hover := resolvedHover
        state.Pressed := resolvedPressed
        state.Interactive := interactive
        if textColorChanged {
            state.TextColor := resolvedTextColor
            this.RefreshAutomaticIconTint(state)
        }
        if !state.Interactive {
            if this.PressedHwnd == hwnd
                this.CancelPress()
            if this.HoveredHwnd == hwnd {
                this.HideTooltip()
                this.HoveredHwnd := 0
            }
        }
        state.Current := this.PressedHwnd == hwnd ? state.Pressed
            : (this.HoveredHwnd == hwnd ? state.Hover : state.Normal)
        this.Redraw(hwnd)
        return true
    }

    SetButtonTextLayout(control, alignment := "center", insetDip := 6,
            radiusDip := RoundedButtonPainter.RadiusDip) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        alignment := StrLower(Trim(String(alignment)))
        if alignment != "left" && alignment != "center"
                && alignment != "right"
            return false
        try {
            insetDip := Max(0, insetDip + 0)
            radiusDip := Max(1, radiusDip + 0)
        } catch {
            return false
        }
        state.TextAlign := alignment
        state.TextInsetDip := insetDip
        state.RadiusDip := radiusDip
        this.Redraw(hwnd)
        return true
    }

    SetButtonBorder(control, borderColor := "", borderWidthDip := 1.5) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button" && state.Kind != "container" && state.Kind != "icon"
            return false
        state.BorderColor := borderColor
        state.BorderWidthDip := borderWidthDip
        this.Redraw(hwnd)
        return true
    }

    SetButtonRasterTextAlignment(control, enabled := true) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        state.RasterTextAlignment := !!enabled
        this.Redraw(hwnd)
        return true
    }

    SetButtonClearMark(control, sizeDip := 20, strokeDip := 2) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        try {
            state.ClearMarkSizeDip := Max(4, sizeDip + 0)
            state.ClearMarkStrokeDip := Max(1, strokeDip + 0)
        } catch {
            return false
        }
        this.Redraw(hwnd)
        return true
    }

    SetButtonLeadingTextSlot(control, slotDip := 20, gapDip := 4,
            visualSizeDip := 10) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "button"
            return false
        try {
            slotDip := Max(1, slotDip + 0)
            gapDip := Max(0, gapDip + 0)
            visualSizeDip := Max(6, visualSizeDip + 0)
        } catch {
            return false
        }
        state.LeadingTextSlotDip := slotDip
        state.LeadingTextGapDip := gapDip
        state.LeadingTextVisualSizeDip := visualSizeDip
        this.Redraw(hwnd)
        return true
    }

    SetParentColor(color) {
        this.Painter.SetParentColor(color)
        if IsObject(this.Tooltip)
            this.Tooltip.InvalidateTheme()
    }

    SetDashedDividerAppearance(control, backgroundColor, lineColor) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "divider"
            return false
        state.BackgroundColor := backgroundColor
        state.LineColor := lineColor
        this.Redraw(hwnd)
        return true
    }

    SetControlSvgIcon(control, svgPath, sizeDip := 14, gapDip := 7,
            tintColor := "none") {
        image := this.BuildControlSvgImage(control, svgPath, sizeDip, gapDip,
            tintColor)
        if !IsObject(image)
            return false
        state := this.Controls[control.Hwnd]
        state.ButtonImage := image
        this.Redraw(control.Hwnd)
        return true
    }

    BuildControlSvgImage(control, svgPath, sizeDip := 14, gapDip := 7,
            tintColor := "none") {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd) || !IsObject(this.SvgRenderer)
            return 0
        state := this.Controls[hwnd]
        if (state.Kind != "button" && state.Kind != "icon")
                || !FileExist(svgPath)
            return 0
        windowDpi := UiScaleService.GetEffectiveDpi(hwnd)
        targetPixels := Max(1, Round(sizeDip * windowDpi / 96))
        snapshot := this.SvgRenderer.RenderFile(svgPath, windowDpi,
            Max(32, Min(256, targetPixels * 2)))
        if !snapshot
            return 0
        tintMode := StrLower(Trim(String(tintColor)))
        resolvedTint := tintMode == "auto" ? state.TextColor : tintColor
        displaySnapshot := tintMode == "none"
            ? snapshot : this.TintIconSnapshot(snapshot, resolvedTint)
        if !displaySnapshot
            return 0
        return {
            Width: displaySnapshot.Width, Height: displaySnapshot.Height,
            Pixels: displaySnapshot.Pixels, SizeDip: sizeDip,
            GapDip: gapDip, SourcePath: svgPath,
            SourceSnapshot: snapshot, TintMode: tintMode,
            TintColor: resolvedTint
        }
    }

    SetIconSurfaceAppearance(control, backgroundColor, iconColor := "") {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        if state.Kind != "icon"
            return false
        state.Normal := backgroundColor
        state.Hover := backgroundColor
        state.Pressed := backgroundColor
        state.Current := backgroundColor
        if iconColor != "" {
            state.TextColor := iconColor
            this.RefreshAutomaticIconTint(state)
        }
        this.Redraw(hwnd)
        return true
    }

    SetButtonSvgIcon(control, svgPath, sizeDip := 14, gapDip := 7,
            tintColor := "none") {
        return this.SetControlSvgIcon(control, svgPath, sizeDip, gapDip,
            tintColor)
    }

    SetControlTrailingSvgIcon(control, svgPath, sizeDip := 14, gapDip := 7,
            tintColor := "none") {
        image := this.BuildControlSvgImage(control, svgPath, sizeDip, gapDip,
            tintColor)
        if !IsObject(image)
            return false
        state := this.Controls[control.Hwnd]
        state.TrailingButtonImage := image
        this.Redraw(control.Hwnd)
        return true
    }

    SetButtonTrailingSvgIcon(control, svgPath, sizeDip := 14, gapDip := 7,
            tintColor := "none") {
        return this.SetControlTrailingSvgIcon(control, svgPath, sizeDip,
            gapDip, tintColor)
    }

    SetControlLucideIcon(control, iconName, sizeDip := 14, gapDip := 7,
            tintColor := "none") {
        iconName := String(iconName)
        if iconName == "" || InStr(iconName, "\") || InStr(iconName, "/")
            return false
        return this.SetControlSvgIcon(control, GetApplicationAssetPath(
            "ui-icons\lucide\" iconName), sizeDip, gapDip, tintColor)
    }

    SetButtonLucideIcon(control, iconName, sizeDip := 14, gapDip := 7,
            tintColor := "none") {
        return this.SetControlLucideIcon(control, iconName, sizeDip, gapDip,
            tintColor)
    }

    SetControlTrailingLucideIcon(control, iconName, sizeDip := 14,
            gapDip := 7, tintColor := "none") {
        iconName := String(iconName)
        if iconName == "" || InStr(iconName, "\") || InStr(iconName, "/")
            return false
        return this.SetControlTrailingSvgIcon(control, GetApplicationAssetPath(
            "ui-icons\lucide\" iconName), sizeDip, gapDip, tintColor)
    }

    SetButtonTrailingLucideIcon(control, iconName, sizeDip := 14,
            gapDip := 7, tintColor := "none") {
        return this.SetControlTrailingLucideIcon(control, iconName, sizeDip,
            gapDip, tintColor)
    }

    SetButtonLucideIcons(control, leadingIconName, trailingIconName,
            sizeDip := 14, gapDip := 7, leadingTintColor := "none",
            trailingTintColor := "none") {
        if !this.Controls.Has(control.Hwnd)
                || this.Controls[control.Hwnd].Kind != "button"
            return false
        leadingIconName := String(leadingIconName)
        trailingIconName := String(trailingIconName)
        if leadingIconName == "" || trailingIconName == ""
                || InStr(leadingIconName, "\") || InStr(leadingIconName, "/")
                || InStr(trailingIconName, "\") || InStr(trailingIconName, "/")
            return false
        leadingImage := this.BuildControlSvgImage(control,
            GetApplicationAssetPath("ui-icons\lucide\" leadingIconName),
            sizeDip, gapDip, leadingTintColor)
        trailingImage := this.BuildControlSvgImage(control,
            GetApplicationAssetPath("ui-icons\lucide\" trailingIconName),
            sizeDip, gapDip, trailingTintColor)
        if !IsObject(leadingImage) || !IsObject(trailingImage)
            return false
        state := this.Controls[control.Hwnd]
        state.ButtonImage := leadingImage
        state.TrailingButtonImage := trailingImage
        this.Redraw(control.Hwnd)
        return true
    }

    ClearControlIcon(control) {
        hwnd := control.Hwnd
        if !this.Controls.Has(hwnd)
            return false
        state := this.Controls[hwnd]
        cleared := false
        for propertyName in ["ButtonImage", "TrailingButtonImage"] {
            if state.HasOwnProp(propertyName) {
                state.DeleteProp(propertyName)
                cleared := true
            }
        }
        if !cleared
            return false
        this.Redraw(hwnd)
        return true
    }

    ClearButtonIcon(control) => this.ClearControlIcon(control)

    RefreshAutomaticIconTint(state) {
        refreshed := false
        for propertyName in ["ButtonImage", "TrailingButtonImage"] {
            if !state.HasOwnProp(propertyName)
                continue
            image := state.%propertyName%
            if !image.HasOwnProp("TintMode") || image.TintMode != "auto"
                continue
            tinted := this.TintIconSnapshot(image.SourceSnapshot,
                state.TextColor)
            if !tinted
                continue
            image.Width := tinted.Width
            image.Height := tinted.Height
            image.Pixels := tinted.Pixels
            image.TintColor := state.TextColor
            refreshed := true
        }
        return refreshed
    }

    WarmUpSvgIcon(svgPath, sizeDip, dpi, tintColors := "") {
        if !IsObject(this.SvgRenderer) || !FileExist(svgPath)
            return false
        targetPixels := Max(1, Round(sizeDip * dpi / 96))
        snapshot := this.SvgRenderer.RenderFile(svgPath, dpi,
            Max(32, Min(256, targetPixels * 2)))
        if !snapshot
            return false
        if IsObject(tintColors) {
            for tintColor in tintColors {
                mode := StrLower(Trim(String(tintColor)))
                if mode != "" && mode != "none" && mode != "auto"
                    this.TintIconSnapshot(snapshot, tintColor)
            }
        } else if tintColors != "" {
            mode := StrLower(Trim(String(tintColors)))
            if mode != "none" && mode != "auto"
                this.TintIconSnapshot(snapshot, tintColors)
        }
        return true
    }

    TintIconSnapshot(snapshot, color) {
        normalized := Trim(String(color))
        if SubStr(normalized, 1, 1) == "#"
            normalized := SubStr(normalized, 2)
        if StrLower(SubStr(normalized, 1, 2)) == "0x"
            normalized := SubStr(normalized, 3)
        if !RegExMatch(normalized, "i)^[0-9a-f]{6}$")
            return 0
        colorKey := StrUpper(normalized)
        if IsObject(snapshot) {
            if !snapshot.HasOwnProp("TintedVariants")
                snapshot.TintedVariants := Map()
            else if snapshot.TintedVariants.Has(colorKey)
                return snapshot.TintedVariants[colorKey]
        }
        value := Integer("0x" colorKey)
        red := (value >> 16) & 0xFF
        green := (value >> 8) & 0xFF
        blue := value & 0xFF
        opaquePixel := 0xFF000000 | (red << 16) | (green << 8) | blue
        pixelCount := snapshot.Width * snapshot.Height
        pixels := Buffer(pixelCount * 4, 0)
        srcPtr := snapshot.Pixels.Ptr
        dstPtr := pixels.Ptr
        Loop pixelCount {
            offset := (A_Index - 1) * 4
            srcPixel := NumGet(srcPtr + offset, "UInt")
            alpha := srcPixel >>> 24
            if !alpha
                continue
            if alpha == 255 {
                NumPut("UInt", opaquePixel, dstPtr + offset)
                continue
            }
            b := (blue * alpha + 127) // 255
            g := (green * alpha + 127) // 255
            r := (red * alpha + 127) // 255
            NumPut("UInt", (alpha << 24) | (r << 16) | (g << 8) | b,
                dstPtr + offset)
        }
        tinted := {Width: snapshot.Width, Height: snapshot.Height,
            Pixels: pixels}
        if IsObject(snapshot) && snapshot.HasOwnProp("TintedVariants") {
            if snapshot.TintedVariants.Count >= 32
                snapshot.TintedVariants.Clear()
            snapshot.TintedVariants[colorKey] := tinted
        }
        return tinted
    }

    LightenColor(color, ratio := 0.12) {
        value := Integer("0x" color)
        red := Round(((value >> 16) & 0xFF) * (1 - ratio) + 255 * ratio)
        green := Round(((value >> 8) & 0xFF) * (1 - ratio) + 255 * ratio)
        blue := Round((value & 0xFF) * (1 - ratio) + 255 * ratio)
        return Format("{:02X}{:02X}{:02X}", red, green, blue)
    }

    AdjustInteractiveColor(backgroundColor, textColor, ratio := 0.12) {
        if UiThemeService.IsDark() || !this.IsLightColor(textColor)
            return this.LightenColor(backgroundColor, ratio)
        return this.DarkenColor(backgroundColor, 1 - ratio)
    }

    IsLightColor(color) {
        value := Integer("0x" color)
        red := (value >> 16) & 0xFF
        green := (value >> 8) & 0xFF
        blue := value & 0xFF
        return red * 299 + green * 587 + blue * 114 >= 160000
    }

    DarkenColor(color, factor := 0.86) {
        value := Integer("0x" color)
        red := Round(((value >> 16) & 0xFF) * factor)
        green := Round(((value >> 8) & 0xFF) * factor)
        blue := Round((value & 0xFF) * factor)
        return Format("{:02X}{:02X}{:02X}", red, green, blue)
    }

    SetCursor(kind) {
        if kind == "text" {
            if !this.TextCursor
                this.TextCursor := DllCall("user32\LoadCursor", "Ptr", 0,
                    "Ptr", Win32.IDC_IBEAM, "Ptr")
            cursor := this.TextCursor
        } else if kind == "focusRedirect" || kind == "arrow" {
            if !this.ArrowCursor
                this.ArrowCursor := DllCall("user32\LoadCursor", "Ptr", 0,
                    "Ptr", Win32.IDC_ARROW, "Ptr")
            cursor := this.ArrowCursor
        } else {
            if !this.HandCursor
                this.HandCursor := DllCall("user32\LoadCursor", "Ptr", 0,
                    "Ptr", 32649, "Ptr")
            cursor := this.HandCursor
        }
        if cursor
            DllCall("user32\SetCursor", "Ptr", cursor)
    }

    IsScrollBarHitTestCode(lParam) {
        hitTestCode := lParam & 0xFFFF
        return hitTestCode == Win32.HTHSCROLL
            || hitTestCode == Win32.HTVSCROLL
    }

    GetVisibleScrollBarRectangle(hwnd, objectId) {
        if !hwnd || !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
            return ""
        scrollBarInfo := Buffer(60, 0)
        NumPut("UInt", scrollBarInfo.Size, scrollBarInfo, 0)
        if !DllCall("user32\GetScrollBarInfo", "Ptr", hwnd, "Int",
                objectId, "Ptr", scrollBarInfo, "Int")
            return ""
        state := NumGet(scrollBarInfo, 36, "UInt")
        if state & (Win32.STATE_SYSTEM_INVISIBLE
                | Win32.STATE_SYSTEM_OFFSCREEN)
            return ""
        left := NumGet(scrollBarInfo, 4, "Int")
        top := NumGet(scrollBarInfo, 8, "Int")
        right := NumGet(scrollBarInfo, 12, "Int")
        bottom := NumGet(scrollBarInfo, 16, "Int")
        if right <= left || bottom <= top
            return ""
        return {Left: left, Top: top, Right: right, Bottom: bottom}
    }

    PointInsideScreenRectangle(x, y, rectangle) {
        return IsObject(rectangle)
            && x >= rectangle.Left && x < rectangle.Right
            && y >= rectangle.Top && y < rectangle.Bottom
    }

    IsPointerOverTextInputScrollBar(editHwnd, cursorX?, cursorY?) {
        if !editHwnd || !DllCall("user32\IsWindow", "Ptr", editHwnd,
                "Int")
            return false
        if !IsSet(cursorX) || !IsSet(cursorY) {
            cursorPoint := Buffer(8, 0)
            if !DllCall("user32\GetCursorPos", "Ptr", cursorPoint, "Int")
                return false
            cursorX := NumGet(cursorPoint, 0, "Int")
            cursorY := NumGet(cursorPoint, 4, "Int")
        }
        horizontalBar := this.GetVisibleScrollBarRectangle(editHwnd,
            Win32.OBJID_HSCROLL)
        if this.PointInsideScreenRectangle(cursorX, cursorY, horizontalBar)
            return true
        verticalBar := this.GetVisibleScrollBarRectangle(editHwnd,
            Win32.OBJID_VSCROLL)
        if this.PointInsideScreenRectangle(cursorX, cursorY, verticalBar)
            return true
        if IsObject(horizontalBar) && IsObject(verticalBar) {
            cornerRectangle := {
                Left: verticalBar.Left,
                Top: horizontalBar.Top,
                Right: verticalBar.Right,
                Bottom: horizontalBar.Bottom
            }
            return this.PointInsideScreenRectangle(cursorX, cursorY,
                cornerRectangle)
        }
        return false
    }

    IsPointerInside(hwnd) {
        point := Buffer(8, 0)
        rect := Buffer(16, 0)
        if !DllCall("user32\GetCursorPos", "Ptr", point, "Int")
            || !DllCall("user32\GetWindowRect", "Ptr", hwnd, "Ptr", rect, "Int")
            return false
        x := NumGet(point, 0, "Int")
        y := NumGet(point, 4, "Int")
        return x >= NumGet(rect, 0, "Int") && x < NumGet(rect, 8, "Int")
            && y >= NumGet(rect, 4, "Int") && y < NumGet(rect, 12, "Int")
    }

    TrackMouseLeave(hwnd) {
        size := A_PtrSize == 8 ? 24 : 16
        tracking := Buffer(size, 0)
        NumPut("UInt", size, tracking, 0)
        NumPut("UInt", 0x00000002, tracking, 4)
        NumPut("Ptr", hwnd, tracking, 8)
        try DllCall("user32\TrackMouseEvent", "Ptr", tracking)
    }

    Redraw(hwnd) {
        if hwnd && DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
            DllCall("user32\RedrawWindow", "Ptr", hwnd,
                "Ptr", 0, "Ptr", 0, "UInt", 0x0121, "Int")
    }

    RemoveControl(hwnd) {
        if IsObject(this.Tooltip)
                && (this.Tooltip.PendingHwnd == hwnd
                    || this.Tooltip.VisibleHwnd == hwnd)
            this.HideTooltip()
        if this.PressedHwnd == hwnd
            this.PressedHwnd := 0
        if this.HoveredHwnd == hwnd
            this.HoveredHwnd := 0
        if this.Controls.Has(hwnd)
            this.Controls.Delete(hwnd)
        if this.TextInputTargets.Has(hwnd)
            this.TextInputTargets.Delete(hwnd)
        if this.PendingButtonClicks.Has(hwnd)
            this.PendingButtonClicks.Delete(hwnd)
        ControlAccessibilityService.ClearButton(hwnd)
        if this.AttachedHwnds.Has(hwnd)
            this.AttachedHwnds.Delete(hwnd)
    }

    Dispose() {
        cleanup := CleanupCollector("界面交互服务")
        if !this.Disposed {
            this.Disposed := true
            cleanup.Run("取消按压状态", () => this.CancelPress())
            drawReleased := cleanup.Run("注销绘制消息",
                () => OnMessage(0x002B, this.DrawCallback, 0))
            clickReleased := cleanup.Run("注销点击消息", () => OnMessage(
                MappingUiInteractions.ClickMessage, this.ClickCallback, 0))
            pointerDownReleased := cleanup.Run("注销按下消息", () =>
                OnMessage(Win32.WM_LBUTTONDOWN,
                    this.PointerDownCallback, 0))
            pointerDoubleReleased := cleanup.Run("注销双击消息", () =>
                OnMessage(Win32.WM_LBUTTONDBLCLK,
                    this.PointerDownCallback, 0))
            if drawReleased
                this.DrawCallback := ""
            if clickReleased
                this.ClickCallback := ""
            if pointerDownReleased && pointerDoubleReleased
                this.PointerDownCallback := ""
            if IsObject(this.Tooltip)
                    && cleanup.Run("释放工具提示",
                        () => this.Tooltip.Dispose())
                this.Tooltip := ""
            if IsObject(this.WheelPropagationGuard)
                    && cleanup.Run("释放滚轮传播边界",
                        () => this.WheelPropagationGuard.Dispose())
                this.WheelPropagationGuard := ""
            for controlHwnd, state in this.Controls {
                if state.Kind == "button"
                    cleanup.Run("清理按钮辅助功能", ObjBindMethod(
                        ControlAccessibilityService, "ClearButton",
                        controlHwnd))
            }
            this.Controls.Clear()
            this.TextInputTargets.Clear()
            this.PendingButtonClicks.Clear()
            this.FocusSinkHwnd := 0
            if IsObject(this.Painter)
                    && cleanup.Run("关闭按钮绘制器",
                        () => this.Painter.Shutdown())
                this.Painter := ""
            this.SvgRenderer := ""
            this.Gui := ""
        }
        attachedHwnds := []
        for hwnd, attachmentState in this.AttachedHwnds
            attachedHwnds.Push(hwnd)
        for hwnd in attachedHwnds {
            if !this.Detach(hwnd)
                cleanup.Failures.Push("移除控件子类：Win32 " A_LastError)
        }
        if !this.AttachedHwnds.Count
            cleanup.Run("释放子类回调",
                () => this.ReleaseSubclassCallbackIfUnused())
        else
            cleanup.Failures.Push("仍有 " this.AttachedHwnds.Count
                " 个控件子类未移除")
        cleanup.Complete()
        return true
    }

    ReleaseSubclassCallbackIfUnused(*) {
        if this.AttachedHwnds.Count || !this.SubclassCallback
            return false
        CallbackFree(this.SubclassCallback)
        this.SubclassCallback := 0
        this.SubclassMethod := ""
        return true
    }
}
