class SettingsWindow {
    static CompactWidth := 520
    static ExpandedWidth := 680
    static ClientHeight := 420
    static TabIconSize := 14
    static TabIconGap := 6
    static TabHorizontalPadding := 8
    static TabTextSlack := 4
    static SparseMenuTopOffset := 24
    static FontDropDownRows := 12
    static AIConnectionStatusGap := 24
    static AIConnectionStatusRightMargin := 12
    static AIConnectionStatusTop := 48
    static AIConnectionStatusBottom := 296
    __New(ownerWindow, initialTab := 1, prebuildAllTabs := false,
            standby := false) {
        this.OwnerWindow := ownerWindow
        this.App := ownerWindow.App
        initialTab := Integer(initialTab)
        if initialTab < 1 || initialTab > 5
            throw ValueError("设置窗口初始选项卡无效。")
        this.InitialTab := initialTab
        this.Standby := !!standby
        this.PrebuildAllTabs := !!prebuildAllTabs || this.Standby
        this.Gui := ""
        this.OwnerLease := ""
        this.IconHandles := []
        this.Interactions := ""
        this.Disposed := false
        this.Original := ownerWindow.App.Settings
        this.AIPromptDraft := this.Original.HasOwnProp("AIPrompt")
            ? this.Original.AIPrompt : AIService.DefaultGeneratePrompt
        this.AIOptimizePromptDraft := this.Original.HasOwnProp(
            "AIOptimizePrompt") ? this.Original.AIOptimizePrompt
                : AIService.DefaultOptimizePrompt
        this.AISystemPromptDraft := this.Original.HasOwnProp("AISystemPrompt")
            ? this.Original.AISystemPrompt : AIService.DefaultSystemPrompt
        this.TabButtons := []
        this.TabButtonPages := []
        this.TabControls := []
        this.TabBuilt := []
        this.TabAligned := []
        this.ActiveTab := 0
        this.FontDropDownCommandHandler := ObjBindMethod(this,
            "OnFontDropDownCommand")
        this.FontDropDownCommandRegistered := false
        this.FontRefreshInProgress := false
        this.FontDropDownTopIndex := 0
        this.LoadedFontCacheRef := ""
        this.ShortcutFeedbackTimer := 0
        this.ShortcutFeedbackGeneration := 0
        this.AIConnectionStatusColorName := "Muted"
        this.StartupTaskButtonReady := false
        this.SelectableTextControls := []
        this.AIConnectionRequestId := 0
        this.AIConnectionTestBusy := false
        this.ValidationStatusColorName := "Error"
        try {
            this.Build()
            if this.Standby
                PrepareStandbyWindow(this.Gui,
                    "w" this.WindowWidth " h" this.WindowHeight,
                    ObjBindMethod(this, "PrepareWindow"))
        } catch as buildError {
            try this.Dispose(false)
            throw buildError
        }
    }

    Build() {
        colors := UiThemeService.GetPalette()
        fontName := LocalizationService.GetUiFontName()
        isCompact := LocalizationService.UsesCompactLayout()
        this.WindowWidth := isCompact
            ? SettingsWindow.CompactWidth : SettingsWindow.ExpandedWidth
        this.WindowHeight := SettingsWindow.ClientHeight
        this.Gui := Gui("+Owner" this.OwnerWindow.Gui.Hwnd
            " +OwnDialogs -MinimizeBox -MaximizeBox", Tr("键鼠重映射小助手设置"))
        this.IconHandles := ApplyApplicationWindowIcon(this.Gui.Hwnd)
        if !this.Standby {
            this.OwnerLease := WindowHierarchy.Acquire(this.OwnerWindow.Gui,
                this.Gui.Hwnd)
            if !this.OwnerLease
                throw Error("无法建立设置窗口层级。")
        }
        this.Gui.BackColor := colors.Window
        this.Gui.MarginX := 0
        this.Gui.MarginY := 0
        this.Gui.SetFont("norm s10 c" colors.Text, fontName)
        this.Interactions := MappingUiInteractions(this.Gui, colors.Window,
            this.OwnerWindow.App.SvgRenderer)

        Loop 5 {
            this.TabControls.Push([])
            this.TabBuilt.Push(false)
            this.TabAligned.Push(false)
        }
        this.Gui.SetFont("norm s10 c"
            UiThemeService.Color("TabText"), fontName)
        tabLabels := [Tr("显示"), Tr("启动"), Tr("AI 设置"),
            Tr("设备过滤驱动"), Tr("按键可视化")]
        tabIcons := ["monitor.svg", "power.svg",
            "pencil-sparkles.svg", "keyboard.svg", "captions.svg"]
        tabGap := 8
        this.Gui.SetFont("s10 bold",
            LocalizationService.GetLanguageSystemUiFontName())
        this.TabMeasureFontSpec := this.CreateTabMeasureFontSpec()
        tabWidths := this.GetTabButtonWidths(tabLabels)
        tabGroupWidth := tabGap * (tabLabels.Length - 1)
        for tabWidth in tabWidths
            tabGroupWidth += tabWidth
        this.WindowWidth := Max(this.WindowWidth, tabGroupWidth + 30)
        tabX := Floor((this.WindowWidth - tabGroupWidth) / 2)
        for tabIndex, tabLabel in tabLabels {
            this.CreateTabButton(tabIndex, tabX, tabWidths[tabIndex],
                tabLabel, tabIcons[tabIndex], this.GetTabIconColor(tabIndex))
            tabX += tabWidths[tabIndex] + tabGap
        }
        this.Gui.Add("Text", "x15 y46 w" (this.WindowWidth - 30)
            " h1 Background" colors.Divider)

        contentX := isCompact ? 30 : 40
        contentRight := this.WindowWidth - contentX
        contentWidth := contentRight - contentX
        this.Layout := {
            IsCompact: isCompact, FontName: fontName,
            WindowWidth: this.WindowWidth, ContentX: contentX,
            ContentRight: contentRight, ContentWidth: contentWidth
        }
        this.ValidationStatus := this.Gui.Add("Text", "x25 y352 w"
            (this.WindowWidth - 50) " h18 Center 0x200 BackgroundTrans c"
                colors.Error, "")
        actionGroupX := Floor((this.WindowWidth - 170) / 2)
        this.SaveButton := this.AddActionButton(actionGroupX, 376,
            Tr("保存"), colors.Save, colors.ButtonText,
            ObjBindMethod(this, "Save"))
        this.CancelButton := this.AddActionButton(actionGroupX + 90, 376,
            Tr("取消"), colors.Toolbar, colors.ToolbarText,
            ObjBindMethod(this, "RequestClose"))
        this.Gui.OnEvent("Close", ObjBindMethod(this, "RequestClose"))
        this.Gui.OnEvent("Escape", ObjBindMethod(this, "RequestClose"))
        this.SwitchTab(this.InitialTab)
        if this.PrebuildAllTabs {
            for tabIdx in [1, 2, 3, 4, 5] {
                if !this.TabBuilt[tabIdx] {
                    this.EnsureTabBuilt(tabIdx)
                    for ctrl in this.TabControls[tabIdx]
                        try ctrl.Visible := false
                }
            }
            if this.TabBuilt[2]
                this.RefreshStartupTaskStatus()
        }
    }

    BuildInterceptionTab() {
        pageIndex := 4
        layout := this.Layout
        colors := UiThemeService.GetPalette()
        this.Gui.SetFont("norm s10 c" colors.Text, layout.FontName)
        panelWidth := Min(layout.IsCompact ? 320 : 420,
            layout.ContentWidth)
        panelX := Floor((layout.WindowWidth - panelWidth) / 2)
        this.InterceptionStatusLabel := this.AddTabControl(pageIndex,
            this.AddSelectableMenuText(pageIndex, panelX, 70,
                Tr("驱动状态："), panelWidth, 22))
        this.InterceptionStatus := this.AddTabControl(pageIndex,
            this.Gui.Add("Edit", "x" panelX " y100 w" panelWidth
                " h66 ReadOnly Multi Wrap -TabStop -VScroll -HScroll"
                " -Border -E0x200 Background" colors.Window " c"
                colors.Text, ""))
        ApplyDarkControl(this.InterceptionStatus.Hwnd)
        if !this.Interactions.RegisterTextInput(this.InterceptionStatus)
            throw Error("无法注册 Interception 状态文本交互。")
        buttonGap := 10
        buttonTextPadding := 40
        detectButtonWidth := this.MeasureControlTextWidth(
            this.InterceptionStatusLabel, Tr("重新检测"))
            + buttonTextPadding
        installButtonWidth := this.MeasureControlTextWidth(
            this.InterceptionStatusLabel, Tr("安装驱动"))
            + buttonTextPadding
        uninstallButtonWidth := this.MeasureControlTextWidth(
            this.InterceptionStatusLabel, Tr("卸载驱动"))
            + buttonTextPadding
        maximumButtonWidth := Floor((panelWidth - buttonGap) / 2)
        detectButtonWidth := Min(maximumButtonWidth, detectButtonWidth)
        installButtonWidth := Min(maximumButtonWidth,
            Max(installButtonWidth, uninstallButtonWidth))
        buttonGroupWidth := detectButtonWidth + installButtonWidth + buttonGap
        buttonX := Floor((layout.WindowWidth - buttonGroupWidth) / 2)
        this.InterceptionDetectButton := this.AddTabControl(pageIndex,
            this.AddActionButton(buttonX, 182, Tr("重新检测"), colors.Toolbar,
                colors.ToolbarText, ObjBindMethod(this, "RefreshInterceptionStatus"),
                detectButtonWidth, 30))
        this.InterceptionInstallButton := this.AddTabControl(pageIndex,
            this.AddActionButton(buttonX + detectButtonWidth + buttonGap, 182,
                Tr("安装驱动"), colors.Primary,
                colors.ButtonText, ObjBindMethod(this, "ManageInterceptionDriver"),
                installButtonWidth, 30))
        reminderWidth := this.MeasureControlTextWidth(
            this.InterceptionStatusLabel, Tr("启动时自动检测并提醒")) + 28
        reminderX := Floor((layout.WindowWidth - reminderWidth) / 2) - 10
        this.InterceptionReminderCheck := this.AddTabControl(pageIndex,
            this.Gui.Add("CheckBox", "x" reminderX " y230 w"
                reminderWidth " h26 c"
                colors.Text,
                Tr("启动时自动检测并提醒")))
        this.InterceptionReminderCheck.Value :=
            (this.Original.HasOwnProp("CheckInterceptionOnStartup")
                ? this.Original.CheckInterceptionOnStartup : true) ? 1 : 0
        ApplyDarkControl(this.InterceptionReminderCheck.Hwnd)
        this.Interactions.RegisterHandCursor(this.InterceptionReminderCheck)
        this.TabBuilt[pageIndex] := true
        this.RefreshInterceptionStatus()
    }

    RefreshInterceptionStatus(*) {
        if this.Disposed
            return false
        if !this.App.HasOwnProp("Interception")
                || !IsObject(this.App.Interception) {
            this.InterceptionStatus.Value := Tr("不可用")
            this.Interactions.SetTextNoErase(this.InterceptionInstallButton,
                Tr("安装驱动"))
            this.Interactions.SetButtonAppearance(this.InterceptionInstallButton,
                UiThemeService.Color("Primary"),
                UiThemeService.Color("ButtonText"), false)
            this.InterceptionInstallButton.Enabled := false
            return false
        }
        status := this.App.Interception.GetStatus()
        code := status.Get("code", "unknown")
        available := status.Get("available", false)
        this.InterceptionStatus.Value := Tr("{1}`r`n状态：{2}`r`n{3}",
            available ? Tr("已就绪") : Tr("不可用"), code,
            status.Get("message", ""))
        actionEnabled := this.App.Interception.CanInstallDriver()
            && (available || code != "restart_required")
        actionText := available ? Tr("卸载驱动") : Tr("安装驱动")
        actionColor := available ? UiThemeService.Color("DangerButton")
            : UiThemeService.Color("Primary")
        this.Interactions.SetTextNoErase(this.InterceptionInstallButton,
            actionText)
        this.Interactions.SetButtonAppearance(this.InterceptionInstallButton,
            actionColor, UiThemeService.Color("ButtonText"), actionEnabled)
        this.InterceptionInstallButton.Enabled := actionEnabled
        return status
    }

    ManageInterceptionDriver(*) {
        if this.Disposed
            return false
        status := this.App.Interception.GetStatus()
        result := status.Get("available", false)
            ? this.App.OfferInterceptionDriverUninstallation(this.Gui)
            : this.App.OfferInterceptionDriverInstallation(this.Gui)
        this.RefreshInterceptionStatus()
        return result
    }

    BuildStartupTab() {
        pageIndex := 2
        layout := this.Layout
        colors := UiThemeService.GetPalette()
        this.Gui.SetFont("norm s10 c" colors.Text, layout.FontName)
        this.ShortcutLabel := this.AddSelectableMenuText(pageIndex,
            layout.ContentX, 62, Tr("桌面与开始菜单快捷方式"))
        this.StartupTaskLabel := this.AddSelectableMenuText(pageIndex,
            layout.ContentX, 98, Tr("开机自动启动（计划任务）"))
        UiScaleService.GetControlDesignPos(this.ShortcutLabel, , ,
            &shortcutLabelWidth)
        UiScaleService.GetControlDesignPos(this.StartupTaskLabel, , ,
            &taskLabelWidth)
        integrationLabelWidth := Max(shortcutLabelWidth, taskLabelWidth)
        integrationGap := 18
        integrationButtonWidth := 72
        integrationGroupWidth := integrationLabelWidth + integrationGap
            + integrationButtonWidth
        integrationGroupX := Max(15,
            Floor((layout.WindowWidth - integrationGroupWidth) / 2))
        integrationActionX := integrationGroupX + integrationLabelWidth
            + integrationGap
        UiScaleService.MoveControl(this.ShortcutLabel, integrationGroupX)
        UiScaleService.MoveControl(this.StartupTaskLabel,
            integrationGroupX)
        this.ShortcutButton := this.AddTabControl(pageIndex,
            this.AddActionButton(integrationActionX, 58, Tr("创建"),
                colors.Toolbar, colors.ToolbarText,
                ObjBindMethod(this, "CreateShortcuts"), 72, 28))
        this.ShortcutLabel.SetFont("norm s10", layout.FontName)
        this.StartupTaskLabel.SetFont("norm s10", layout.FontName)
        this.ShortcutButton.SetFont("norm s10", layout.FontName)
        this.ShortcutFeedback := this.AddSelectableMenuText(pageIndex,
            integrationActionX, 62, Tr("创建成功！"), 1, 20, "Center")
        this.ShortcutFeedback.SetFont("norm s10", layout.FontName)
        UiScaleService.GetControlDesignPos(this.ShortcutFeedback, , ,
            &shortcutFeedbackWidth)
        shortcutFeedbackX := integrationActionX
            + Floor((integrationButtonWidth - shortcutFeedbackWidth) / 2)
        shortcutFeedbackX := Max(integrationActionX - integrationGap + 4,
            Min(shortcutFeedbackX,
                layout.ContentRight - shortcutFeedbackWidth))
        UiScaleService.MoveControl(this.ShortcutFeedback, shortcutFeedbackX, ,
            shortcutFeedbackWidth)
        this.ShortcutFeedback.Visible := false
        this.Interactions.SetButtonLucideIcon(this.ShortcutButton,
            "square-plus.svg", 14, 6,
            UiThemeService.ButtonIconColor(colors.DisplayIcon))
        this.StartupTaskButton := this.AddTabControl(pageIndex,
            this.AddActionButton(integrationActionX, 94, "…", colors.Toolbar,
                colors.ToolbarText, ObjBindMethod(this, "ToggleStartupTask"),
                72, 28))
        this.StartupTaskButton.SetFont("norm s10", layout.FontName)
        this.Interactions.SetButtonLucideIcon(this.StartupTaskButton,
            "loader-circle.svg", 14, 6,
            UiThemeService.ButtonIconColor(colors.DisplayIcon))
        this.Interactions.SetButtonAppearance(this.StartupTaskButton,
            colors.Toolbar, colors.ToolbarText, false)
        runAsAdministratorText := Tr("以管理员身份运行")
        checkUpdatesText := Tr("启动时检查小助手更新")
        showAtStartupText := Tr("启动时显示主窗口")
        runAsAdministratorWidth := this.MeasureControlTextWidth(
            this.ShortcutLabel, runAsAdministratorText) + 34
        checkUpdatesWidth := this.MeasureControlTextWidth(
            this.ShortcutLabel, checkUpdatesText) + 34
        showAtStartupWidth := this.MeasureControlTextWidth(
            this.ShortcutLabel, showAtStartupText) + 34
        startupGroupWidth := Min(layout.ContentWidth,
            Max(runAsAdministratorWidth, checkUpdatesWidth,
                showAtStartupWidth))
        runAsAdministratorWidth := Min(runAsAdministratorWidth,
            startupGroupWidth)
        checkUpdatesWidth := Min(checkUpdatesWidth, startupGroupWidth)
        showAtStartupWidth := Min(showAtStartupWidth, startupGroupWidth)
        startupGroupX := Floor((layout.WindowWidth - startupGroupWidth) / 2)
        startupGroupX := Max(layout.ContentX,
            Min(startupGroupX, layout.ContentRight - startupGroupWidth))
        this.RunAsAdministratorCheck := this.AddTabControl(pageIndex,
            this.Gui.Add("CheckBox", "x" startupGroupX " y144 w"
                runAsAdministratorWidth " h24 c" colors.Text,
                runAsAdministratorText))
        this.RunAsAdministratorCheck.Value :=
            this.Original.RunAsAdministrator ? 1 : 0
        this.CheckUpdatesOnStartupCheck := this.AddTabControl(pageIndex,
            this.Gui.Add("CheckBox", "x" startupGroupX " y176 w"
                checkUpdatesWidth " h24 c" colors.Text, checkUpdatesText))
        this.CheckUpdatesOnStartupCheck.Value :=
            this.Original.CheckUpdatesOnStartup ? 1 : 0
        this.ShowAtStartupCheck := this.AddTabControl(pageIndex,
            this.Gui.Add("CheckBox", "x" startupGroupX
                " y208 w" showAtStartupWidth " h24 c" colors.Text,
                showAtStartupText))
        this.ShowAtStartupCheck.Value := this.Original.ShowAtStartup ? 1 : 0
        for checkControl in [this.RunAsAdministratorCheck,
                this.CheckUpdatesOnStartupCheck, this.ShowAtStartupCheck] {
            ApplyDarkControl(checkControl.Hwnd)
            this.Interactions.RegisterHandCursor(checkControl)
        }
        this.ApplySparseMenuTopSpacing(pageIndex)
        this.TabBuilt[pageIndex] := true
    }

    BuildAppearanceTab() {
        pageIndex := 1
        layout := this.Layout
        colors := UiThemeService.GetPalette()
        this.Gui.SetFont("norm s10 c" colors.Text, layout.FontName)
        menuControlWidth := layout.ContentRight
            - Floor(layout.WindowWidth / 2) - 12
        this.LanguageIcon := this.AddMenuIcon(pageIndex, 68,
            "languages.svg", colors.LanguageIcon)
        this.LanguageLabel := this.AddMenuLabel(pageIndex, 68,
            Tr("界面语言："))
        languageLabels := []
        this.LanguageValues := []
        selectedLanguage := 1
        for index, choice in LocalizationService.GetLanguageChoices() {
            languageLabels.Push(choice.Label)
            this.LanguageValues.Push(choice.Code)
            if choice.Code == this.Original.UiLanguage
                selectedLanguage := index
        }
        this.LanguageDropDown := this.AddTabControl(pageIndex,
            this.AddDropDown(0, 92, menuControlWidth,
                languageLabels, selectedLanguage))

        this.FontIcon := this.AddMenuIcon(pageIndex, 136,
            "type.svg", colors.FontIcon)
        this.FontLabel := this.AddMenuLabel(pageIndex, 136,
            Tr("界面内容字体："))
        installedFonts := LocalizationService.GetInstalledUiFontNames()
        cachedPaddedFonts := LocalizationService.GetPaddedInstalledUiFontLabels(
            GetComboBoxDisplayPadding())
        padding := GetComboBoxDisplayPadding()
        this.FontValues := ["auto"]
        this.FontValues.Capacity := installedFonts.Length + 1
        paddedFontLabels := [padding Tr("跟随语言默认（{1}）",
            LocalizationService.GetLanguageDefaultUiFontName()) padding]
        paddedFontLabels.Capacity := cachedPaddedFonts.Length + 1
        selectedFontIndex := 1
        targetFontLower := StrLower(this.Original.UiFont)
        for idx, installedFont in installedFonts {
            this.FontValues.Push(installedFont)
            paddedFontLabels.Push(cachedPaddedFonts[idx])
            if StrLower(installedFont) == targetFontLower
                selectedFontIndex := this.FontValues.Length
        }
        this.LoadedFontCacheRef := LocalizationService.InstalledUiFonts
        this.FontDropDown := this.AddTabControl(pageIndex,
            this.AddDropDownPadded(0, 160, menuControlWidth,
                paddedFontLabels, selectedFontIndex,
                SettingsWindow.FontDropDownRows))
        OnMessage(Win32.WM_COMMAND, this.FontDropDownCommandHandler)
        this.FontDropDownCommandRegistered := true

        this.ThemeIcon := this.AddMenuIcon(pageIndex, 204,
            "palette.svg", colors.ThemeIcon)
        this.ThemeLabel := this.AddMenuLabel(pageIndex, 204,
            Tr("主题："))
        this.ThemeValues := ["auto", "light", "dark"]
        themeLabels := [Tr("跟随系统"), Tr("浅色"), Tr("深色")]
        selectedTheme := 1
        for index, value in this.ThemeValues {
            if value == this.Original.Theme
                selectedTheme := index
        }
        this.ThemeDropDown := this.AddTabControl(pageIndex,
            this.AddDropDown(0, 228, menuControlWidth,
                themeLabels, selectedTheme))

        this.ScaleIcon := this.AddMenuIcon(pageIndex, 272,
            "sliders-horizontal.svg", colors.DisplayIcon)
        this.ScaleLabel := this.AddMenuLabel(pageIndex, 272,
            Tr("界面缩放："))
        this.ScaleValues := UiScaleService.SupportedPercents.Clone()
        scaleLabels := []
        selectedScale := 1
        for index, value in this.ScaleValues {
            scaleLabels.Push(value "%")
            if value == (this.Original.HasOwnProp("UiScalePercent")
                    ? this.Original.UiScalePercent : 100)
                selectedScale := index
        }
        this.ScaleDropDown := this.AddTabControl(pageIndex,
            this.AddDropDown(0, 296, menuControlWidth,
                scaleLabels, selectedScale))
        if this.ActiveTab != 0
            this.AlignAppearanceTabControls()
        this.ApplySparseMenuTopSpacing(pageIndex)
        this.TabBuilt[pageIndex] := true
    }

    BuildKeystrokeOsdTab() {
        pageIndex := 5
        layout := this.Layout
        colors := UiThemeService.GetPalette()
        this.Gui.SetFont("norm s10 c" colors.Text, layout.FontName)

        ; Row 1: 基准对齐 (3x3 Grid) & X/Y 轴偏移
        this.OsdGridHeaderLabel := this.AddMenuLabel(pageIndex, 62, Tr("基准对齐"))
        gridBorderColor := UiThemeService.IsDark() ? "3E4756" : "CBD5E1"
        this.OsdGridContainer := this.Gui.Add("Text", "x0 y0 w86 h86 +0x04000000 +Disabled Background" colors.Window)
        this.AddTabControl(pageIndex, this.OsdGridContainer)
        this.Interactions.RegisterContainerSurface(this.OsdGridContainer, colors.Window, gridBorderColor, 1.5, 6)

        this.OsdGridPositions := [
            ["top-left", "top-center", "top-right"],
            ["center-left", "center", "center-right"],
            ["bottom-left", "bottom-center", "bottom-right"]
        ]
        this.OsdPositionValues := ["bottom-left", "bottom-center", "bottom-right",
            "center-left", "center", "center-right",
            "top-left", "top-center", "top-right"]
        currentPos := this.Original.HasOwnProp("KeystrokeOsdPosition")
            ? this.Original.KeystrokeOsdPosition : "bottom-left"
        this.SelectedOsdPosition := currentPos
        this.OsdGridButtons := []
        this.OsdGridCells := Map()

        for rowIdx, row in this.OsdGridPositions {
            for colIdx, pos in row {
                btn := this.Gui.Add("Text", "x0 y0 w24 h24 +0x04000000 Center 0x200", "")
                this.AddTabControl(pageIndex, btn)
                this.Interactions.RegisterButton(btn, colors.Window,
                    ObjBindMethod(this, "OnOsdCellClick", pos))
                this.Interactions.SetButtonTextLayout(btn, "center", 0, 4)
                this.OsdGridButtons.Push(btn)
                this.OsdGridCells[pos] := btn
            }
        }

        ; Place container behind buttons (HWND_BOTTOM = 1) and buttons in front (HWND_TOP = 0)
        DllCall("user32\SetWindowPos", "Ptr", this.OsdGridContainer.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013)
        for btn in this.OsdGridButtons
            DllCall("user32\SetWindowPos", "Ptr", btn.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013)

        this.UpdateOsdGridAppearance()

        curOffsetX := this.Original.HasOwnProp("KeystrokeOsdOffsetX")
            ? this.Original.KeystrokeOsdOffsetX
            : (this.Original.HasOwnProp("KeystrokeOsdOffsetRight")
                ? this.Original.KeystrokeOsdOffsetRight - (this.Original.HasOwnProp("KeystrokeOsdOffsetLeft") ? this.Original.KeystrokeOsdOffsetLeft : 0) : 0)
        curOffsetY := this.Original.HasOwnProp("KeystrokeOsdOffsetY")
            ? this.Original.KeystrokeOsdOffsetY
            : (this.Original.HasOwnProp("KeystrokeOsdOffsetDown")
                ? this.Original.KeystrokeOsdOffsetDown - (this.Original.HasOwnProp("KeystrokeOsdOffsetUp") ? this.Original.KeystrokeOsdOffsetUp : 0) : 0)

        this.OsdOffsetXLabel := this.AddMenuLabel(pageIndex, 56, Tr("X 轴偏移"))
        this.OsdOffsetXStepper := SettingsWindow.OsdStepperControl(this,
            pageIndex, 0, 74, 198, curOffsetX,
            ObjBindMethod(this, "OnOsdOffsetChange"))

        this.OsdOffsetYLabel := this.AddMenuLabel(pageIndex, 106, Tr("Y 轴偏移"))
        this.OsdOffsetYStepper := SettingsWindow.OsdStepperControl(this,
            pageIndex, 0, 126, 198, curOffsetY,
            ObjBindMethod(this, "OnOsdOffsetChange"))

        ; Compatibility aliases
        this.OsdPositionDropDown := this.OsdGridContainer
        this.OsdPositionPresetLabel := this.OsdGridHeaderLabel
        this.OsdOffsetHeaderLabel := this.OsdOffsetXLabel
        this.OsdOffsetUpLabel := this.OsdOffsetYLabel
        this.OsdOffsetDownLabel := this.OsdOffsetYLabel
        this.OsdOffsetLeftLabel := this.OsdOffsetXLabel
        this.OsdOffsetRightLabel := this.OsdOffsetXLabel
        this.OsdOffsetUpInput := this.OsdOffsetYStepper
        this.OsdOffsetDownInput := this.OsdOffsetYStepper
        this.OsdOffsetLeftInput := this.OsdOffsetXStepper
        this.OsdOffsetRightInput := this.OsdOffsetXStepper

        ; Row 2: 字体大小 & 停留时长（秒）
        this.OsdFontSizeLabel := this.AddMenuLabel(pageIndex, 172, Tr("字体大小 (pt)："))
        currentFontSize := this.Original.HasOwnProp("KeystrokeOsdFontSize")
            ? this.Original.KeystrokeOsdFontSize : 12
        this.OsdFontSizeInput := this.AddSettingsEdit(pageIndex,
            0, 192, 142, String(currentFontSize), , 26)
        ApplyDarkControl(this.OsdFontSizeInput.Edit.Hwnd)
        if !this.Interactions.RegisterTextInput(this.OsdFontSizeInput.Edit,
                this.OsdFontSizeInput.Background)
            throw Error("无法注册按键可视化字体大小输入框交互。")

        this.OsdDisplayTimeLabel := this.AddMenuLabel(pageIndex, 172, Tr("停留时长（秒）："))
        currentTime := this.Original.HasOwnProp("KeystrokeOsdDisplayTimeMs")
            ? this.Original.KeystrokeOsdDisplayTimeMs : 1000
        currentTimeSec := (currentTime == 1000) ? "1.0"
            : String(Round(currentTime / 1000, 1))
        this.OsdDisplayTimeInput := this.AddSettingsEdit(pageIndex,
            0, 192, 142, currentTimeSec, , 26)
        ApplyDarkControl(this.OsdDisplayTimeInput.Edit.Hwnd)
        if !this.Interactions.RegisterTextInput(this.OsdDisplayTimeInput.Edit,
                this.OsdDisplayTimeInput.Background)
            throw Error("无法注册按键可视化停留时长输入框交互。")

        ; Row 3: 配色方案
        this.OsdColorPresetLabel := this.AddMenuLabel(pageIndex, 228, Tr("配色方案："))
        this.OsdColorPresets := [
            {Name: Tr("深灰经典"), Bg: "2e3032", Text: "b3aea8"},
            {Name: Tr("纯黑高亮"), Bg: "000000", Text: "ffffff"},
            {Name: Tr("暗夜深蓝"), Bg: "1a1b26", Text: "7aa2f7"},
            {Name: Tr("极简浅色"), Bg: "e2e8f0", Text: "0f172a"},
            {Name: Tr("翠绿终端"), Bg: "0d1117", Text: "39d353"},
            {Name: Tr("自定义"), Bg: "", Text: ""}
        ]
        presetLabels := []
        for p in this.OsdColorPresets
            presetLabels.Push(p.Name)
        currentBg := this.Original.HasOwnProp("KeystrokeOsdBgColor")
            ? StrLower(this.Original.KeystrokeOsdBgColor) : "2e3032"
        currentText := this.Original.HasOwnProp("KeystrokeOsdTextColor")
            ? StrLower(this.Original.KeystrokeOsdTextColor) : "b3aea8"
        selectedPresetIndex := this.OsdColorPresets.Length
        Loop this.OsdColorPresets.Length - 1 {
            p := this.OsdColorPresets[A_Index]
            if StrLower(p.Bg) == currentBg && StrLower(p.Text) == currentText {
                selectedPresetIndex := A_Index
                break
            }
        }
        this.OsdColorPresetDropDown := this.AddTabControl(pageIndex,
            this.AddDropDown(0, 248, 300, presetLabels, selectedPresetIndex))
        this.OsdColorPresetDropDown.OnEvent("Change",
            ObjBindMethod(this, "OnOsdColorPresetChange"))

        ; Row 4: 背景色 & 文字色
        this.OsdBgColorLabel := this.AddMenuLabel(pageIndex, 284, Tr("背景色："))
        this.OsdBgColorInput := this.AddSettingsEdit(pageIndex,
            0, 304, 142, currentBg, , 26)
        this.OsdTextColorLabel := this.AddMenuLabel(pageIndex, 284, Tr("文字色："))
        this.OsdTextColorInput := this.AddSettingsEdit(pageIndex,
            0, 304, 142, currentText, , 26)
        this.OsdUpdatingColors := false
        this.OsdBgColorInput.Edit.OnEvent("Change",
            ObjBindMethod(this, "OnOsdCustomColorChange"))
        this.OsdTextColorInput.Edit.OnEvent("Change",
            ObjBindMethod(this, "OnOsdCustomColorChange"))
        for input in [this.OsdBgColorInput, this.OsdTextColorInput] {
            ApplyDarkControl(input.Edit.Hwnd)
            if !this.Interactions.RegisterTextInput(input.Edit, input.Background)
                throw Error("无法注册按键可视化颜色输入框交互。")
        }

        ; Row 5: 按键可视化效果预览
        this.OsdPreviewButton := this.AddTabControl(pageIndex,
            this.AddActionButton(0, 340, Tr("按键可视化效果预览"), colors.Toolbar,
                colors.ToolbarText, ObjBindMethod(this, "PreviewKeystrokeOsd"),
                300, 26))

        this.AlignKeystrokeOsdTabControls()
        this.ApplySparseMenuTopSpacing(pageIndex)
        this.TabBuilt[pageIndex] := true
    }

    GetOsdPositionDisplayName(pos) {
        switch pos {
            case "top-left": return Tr("左上角")
            case "top-center": return Tr("中上")
            case "top-right": return Tr("右上角")
            case "center-left": return Tr("左中")
            case "center": return Tr("屏幕中央")
            case "center-right": return Tr("右中")
            case "bottom-left": return Tr("左下角")
            case "bottom-center": return Tr("中下")
            case "bottom-right": return Tr("右下角")
            default: return Tr("左下角")
        }
    }

    OnOsdCellClick(pos, *) {
        if this.Disposed
            return
        this.SelectedOsdPosition := pos
        this.UpdateOsdGridAppearance()
    }

    OnOsdOffsetChange(val := 0, *) {
    }

    UpdateOsdGridAppearance() {
        if this.Disposed || !this.HasOwnProp("OsdGridCells")
            return
        isDark := UiThemeService.IsDark()
        colors := UiThemeService.GetPalette()
        activeCol := isDark ? "3B82F6" : "0F6CBD"
        activeBg := isDark ? "202E42" : "DBEAFE"
        normalBg := isDark ? "354152" : "CBD5E1"
        mutedTextCol := isDark ? "8B9BB0" : "64748B"
        gridBorderColor := isDark ? "3E4756" : "CBD5E1"

        for row in this.OsdGridPositions {
            for pos in row {
                if !this.OsdGridCells.Has(pos)
                    continue
                btn := this.OsdGridCells[pos]
                if pos == this.SelectedOsdPosition {
                    btn.Text := "●"
                    btn.SetFont("s11 bold")
                    this.Interactions.SetButtonAppearance(btn, activeBg, activeCol)
                    this.Interactions.SetButtonBorder(btn, activeCol, 1.5)
                } else {
                    btn.Text := ""
                    btn.SetFont("s11 norm")
                    this.Interactions.SetButtonAppearance(btn, normalBg, mutedTextCol)
                    this.Interactions.SetButtonBorder(btn, "", 0)
                }
                this.Interactions.Redraw(btn.Hwnd)
            }
        }
    }

    OnOsdColorPresetChange(*) {
        if this.Disposed || !this.HasOwnProp("OsdColorPresets")
            return
        idx := this.OsdColorPresetDropDown.Value
        if idx < 1 || idx >= this.OsdColorPresets.Length
            return
        preset := this.OsdColorPresets[idx]
        this.OsdUpdatingColors := true
        try {
            this.OsdBgColorInput.Edit.Value := preset.Bg
            this.OsdTextColorInput.Edit.Value := preset.Text
        } finally this.OsdUpdatingColors := false
    }

    OnOsdCustomColorChange(*) {
        if this.Disposed || (this.HasOwnProp("OsdUpdatingColors") && this.OsdUpdatingColors)
            return
        curBg := AppSettingsService.NormalizeColor(this.OsdBgColorInput.Edit.Value, "")
        curText := AppSettingsService.NormalizeColor(this.OsdTextColorInput.Edit.Value, "")
        matchedIndex := this.OsdColorPresets.Length
        Loop this.OsdColorPresets.Length - 1 {
            preset := this.OsdColorPresets[A_Index]
            if StrLower(preset.Bg) == curBg && StrLower(preset.Text) == curText {
                matchedIndex := A_Index
                break
            }
        }
        if this.OsdColorPresetDropDown.Value != matchedIndex
            this.OsdColorPresetDropDown.Value := matchedIndex
    }

    ParseDisplayTimeMs(value) {
        text := RegExReplace(Trim(String(value)), "(?i)\s*(?:s|sec|秒|ms|毫秒)?$")
        if !RegExMatch(text, "^\d+(?:\.\d+)?$")
            throw ValueError(Tr("“{1}”必须是 {2} 到 {3} 之间的数值。",
                Tr("停留时长（秒）"), "0.2", "10.0"))
        try num := Float(text)
        catch
            throw ValueError(Tr("“{1}”必须是 {2} 到 {3} 之间的数值。",
                Tr("停留时长（秒）"), "0.2", "10.0"))
        ms := (num > 30) ? Round(num) : Round(num * 1000)
        if ms < 200 || ms > 10000
            throw ValueError(Tr("“{1}”必须是 {2} 到 {3} 之间的数值。",
                Tr("停留时长（秒）"), "0.2", "10.0"))
        return ms
    }

    ParseOffsetInteger(value, fieldName) {
        text := Trim(String(value))
        if text == ""
            return 0
        return this.ParseRangedInteger(text, fieldName, -1000, 1000)
    }

    PreviewKeystrokeOsd(*) {
        if this.Disposed
            return false
        position := this.SelectedOsdPosition
        offsetX := this.OsdOffsetXStepper.Value
        offsetY := this.OsdOffsetYStepper.Value

        rawFont := RegExReplace(Trim(this.OsdFontSizeInput.Edit.Value), "(?i)\s*pt$")
        fontSize := RegExMatch(rawFont, "^\d+$") ? Integer(rawFont) : 12
        if fontSize < 8 || fontSize > 72
            fontSize := 12
        normBg := AppSettingsService.NormalizeColor(this.OsdBgColorInput.Edit.Value, "2e3032")
        normText := AppSettingsService.NormalizeColor(this.OsdTextColorInput.Edit.Value, "b3aea8")
        try displayTimeMs := this.ParseDisplayTimeMs(this.OsdDisplayTimeInput.Edit.Value)
        catch
            displayTimeMs := 1000
        previewConfig := {
            Position: position,
            OffsetX: offsetX,
            OffsetY: offsetY,
            OffsetUp: offsetY < 0 ? -offsetY : 0,
            OffsetDown: offsetY > 0 ? offsetY : 0,
            OffsetLeft: offsetX < 0 ? -offsetX : 0,
            OffsetRight: offsetX > 0 ? offsetX : 0,
            FontSize: fontSize,
            BgColor: normBg,
            TextColor: normText,
            DisplayTimeMs: displayTimeMs
        }
        if IsObject(this.App.KeystrokeOsd)
            this.App.KeystrokeOsd.Preview(previewConfig)
        return true
    }

    BuildAITab() {
        layout := this.Layout
        colors := UiThemeService.GetPalette()
        this.Gui.SetFont("norm s10 c" colors.Text, layout.FontName)
        inputWidth := layout.ContentRight
            - Floor(layout.WindowWidth / 2) - 12
        editButtonWidth := 80
        testButtonWidth := layout.IsCompact ? 96 : 132
        fields := [
            {Name: "AIAddressLabel", Text: Tr("API 地址："), Y: 56},
            {Name: "AIKeyLabel", Text: Tr("API 密钥："), Y: 118},
            {Name: "AIModelLabel", Text: Tr("模型名称："), Y: 180},
            {Name: "AITimeoutLabel", Text: Tr("请求超时（秒）："), Y: 242},
            {Name: "AIPromptsLabel", Text: Tr("提示词："), Y: 322}
        ]
        for field in fields
            this.%field.Name% := this.AddMenuLabel(3, field.Y, field.Text)
        this.AIAddressInput := this.AddSettingsEdit(3, 0, 80,
            inputWidth, this.Original.AIAddress)
        this.AIKeyInput := this.AddSettingsEdit(3, 0, 142,
            inputWidth, this.Original.AIKey)
        this.AIModelInput := this.AddSettingsEdit(3, 0, 204,
            inputWidth, this.Original.AIModel)
        this.AITimeoutInput := this.AddSettingsEdit(3, 0, 266,
            96, this.Original.AITimeoutS, "Number")
        for input in [this.AIAddressInput, this.AIKeyInput,
                this.AIModelInput, this.AITimeoutInput] {
            ApplyDarkControl(input.Edit.Hwnd)
            if !this.Interactions.RegisterTextInput(input.Edit,
                    input.Background)
                throw Error("无法注册 AI 设置输入框交互。")
        }
        this.AITestConnectionButton := this.AddActionButton(0, 266,
            Tr("测试连接"), colors.Toolbar, colors.ToolbarText,
            ObjBindMethod(this, "TestAIConnection"), testButtonWidth, 30)
        testButtonWidth := Min(layout.ContentWidth - 108,
            this.MeasureRequiredIconButtonWidth(
                this.AITestConnectionButton, [Tr("测试连接")],
                testButtonWidth))
        UiScaleService.MoveControl(this.AITestConnectionButton, , ,
            testButtonWidth)
        this.AddTabControl(3, this.AITestConnectionButton)
        this.AIConnectionStatus := this.AddTabControl(3,
            this.Gui.Add("Edit", "x0 y266 w1 h30 ReadOnly Multi Wrap"
                " -TabStop -Border -VScroll -HScroll -E0x200 Background"
                colors.Window " c" colors.Muted, ""))
        ApplyDarkControl(this.AIConnectionStatus.Hwnd)
        if !this.Interactions.RegisterTextInput(this.AIConnectionStatus)
            throw Error("无法注册 AI 连接测试结果复制交互。")
        this.AIParametersDivider := this.AddTabControl(3,
            this.Gui.Add("Text", "x" layout.ContentX " y308 w"
                layout.ContentWidth " h1 Background" colors.Divider))
        this.AIPromptsButton := this.AddActionButton(0, 319,
            Tr("编辑"), colors.Toolbar, colors.ToolbarText,
            ObjBindMethod(this, "EditAIPrompts"), editButtonWidth, 26)
        this.AddTabControl(3, this.AIPromptsButton)
        this.AlignAITabControls()
        this.ApplySparseMenuTopSpacing(3)
        this.TabBuilt[3] := true
    }

    ApplySparseMenuTopSpacing(index) {
        if index < 1 || index > this.TabControls.Length
            return false
        controls := this.TabControls[index]
        if controls.Length == 0
            return false
        top := 0
        bottom := 0
        for controlIndex, control in controls {
            UiScaleService.GetControlDesignPos(control, , &controlY, ,
                &controlHeight)
            if controlIndex == 1 || controlY < top
                top := controlY
            bottom := Max(bottom, controlY + controlHeight)
        }
        if bottom - top >= Floor(this.WindowHeight / 2)
            return false
        for control in controls {
            UiScaleService.GetControlDesignPos(control, , &controlY)
            UiScaleService.MoveControl(control, ,
                controlY + SettingsWindow.SparseMenuTopOffset)
        }
        return true
    }

    MoveSettingsInput(input, x, width := 0, y := "", height := 0) {
        UiScaleService.GetControlDesignPos(input.Background, , &inputY,
            &currentWidth, &inputHeight)
        if width <= 0
            width := currentWidth
        if y == ""
            y := inputY
        if height <= 0
            height := inputHeight
        UiScaleService.GetControlDesignPos(input.Edit, , , , &editHeight)
        if height != inputHeight
            editHeight := GetCenteredSingleLineEditHeight(height)
        UiScaleService.MoveControl(input.Background, x, y, width,
            height)
        UiScaleService.MoveControl(input.Edit, x,
            y + Floor((height - editHeight) / 2),
            width, editHeight)
        return true
    }

    GetActualClientWidth() {
        width := this.WindowWidth
        try this.Gui.GetClientPos(,, &clientWidth)
        catch
            clientWidth := 0
        if clientWidth > 0
            width := UiScaleService.IsPrepared(this.Gui)
                ? UiScaleService.ToDesign(clientWidth) : clientWidth
        return width
    }

    AlignAppearanceTabControls() {
        if !this.HasOwnProp("LanguageLabel")
            return false
        iconSlotWidth := 28
        labels := [this.LanguageLabel, this.FontLabel, this.ThemeLabel,
            this.ScaleLabel]
        UiScaleService.GetControlDesignPos(this.LanguageDropDown, , ,
            &languageWidth)
        UiScaleService.GetControlDesignPos(this.FontDropDown, , , &fontWidth)
        UiScaleService.GetControlDesignPos(this.ThemeDropDown, , ,
            &themeWidth)
        UiScaleService.GetControlDesignPos(this.ScaleDropDown, , ,
            &scaleWidth)
        itemWidths := [languageWidth, fontWidth, themeWidth, scaleWidth]
        for label in labels
            itemWidths.Push(this.MeasureControlTextWidth(label, label.Text)
                + iconSlotWidth + 2)
        layout := this.AlignMenuColumn(labels, itemWidths)
        for spec in [
                {Icon: this.LanguageIcon, Label: this.LanguageLabel},
                {Icon: this.FontIcon, Label: this.FontLabel},
                {Icon: this.ThemeIcon, Label: this.ThemeLabel},
                {Icon: this.ScaleIcon, Label: this.ScaleLabel}] {
            UiScaleService.MoveControl(spec.Icon, layout.X)
            UiScaleService.MoveControl(spec.Label,
                layout.X + iconSlotWidth, ,
                this.GetSelectableTextWidth(spec.Label))
        }
        UiScaleService.MoveControl(this.LanguageDropDown, layout.X)
        UiScaleService.MoveControl(this.FontDropDown, layout.X)
        UiScaleService.MoveControl(this.ThemeDropDown, layout.X)
        UiScaleService.MoveControl(this.ScaleDropDown, layout.X)
        return true
    }

    AlignKeystrokeOsdTabControls() {
        if !this.HasOwnProp("OsdGridHeaderLabel")
            return false
        clientWidth := this.GetActualClientWidth()
        columnWidth := 300
        columnX := Max(this.Layout.ContentX, Floor((clientWidth - columnWidth) / 2))

        ; Row 1: 基准对齐 (3x3 Grid) & X/Y 轴偏移
        gridWidth := 86
        gridHeight := 86
        gapCol := 16
        steppersX := columnX + gridWidth + gapCol
        steppersWidth := columnWidth - gridWidth - gapCol ; 198

        UiScaleService.MoveControl(this.OsdGridHeaderLabel, columnX, 56, gridWidth, 16)
        UiScaleService.MoveControl(this.OsdGridContainer, columnX, 74, gridWidth, gridHeight)

        cellSize := 24
        cellGap := 3
        pad := 4
        DllCall("user32\SetWindowPos", "Ptr", this.OsdGridContainer.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013)
        for rowIdx, row in this.OsdGridPositions {
            for colIdx, pos in row {
                if this.OsdGridCells.Has(pos) {
                    btn := this.OsdGridCells[pos]
                    cellX := columnX + pad + (colIdx - 1) * (cellSize + cellGap)
                    cellY := 74 + pad + (rowIdx - 1) * (cellSize + cellGap)
                    UiScaleService.MoveControl(btn, cellX, cellY, cellSize, cellSize)
                    DllCall("user32\SetWindowPos", "Ptr", btn.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x0013)
                }
            }
        }

        UiScaleService.MoveControl(this.OsdOffsetXLabel, steppersX, 56, steppersWidth, 16)
        this.OsdOffsetXStepper.Move(steppersX, 74, steppersWidth, 26)

        UiScaleService.MoveControl(this.OsdOffsetYLabel, steppersX, 106, steppersWidth, 16)
        this.OsdOffsetYStepper.Move(steppersX, 126, steppersWidth, 26)

        ; Row 2: 字体大小 (pt) & 停留时长（秒）
        gap2 := 16
        halfWidth := Floor((columnWidth - gap2) / 2) ; 142
        xRightHalf := columnX + halfWidth + gap2

        UiScaleService.MoveControl(this.OsdFontSizeLabel, columnX, 172, halfWidth, 16)
        this.MoveSettingsInput(this.OsdFontSizeInput, columnX, halfWidth, 192, 26)

        UiScaleService.MoveControl(this.OsdDisplayTimeLabel, xRightHalf, 172, halfWidth, 16)
        this.MoveSettingsInput(this.OsdDisplayTimeInput, xRightHalf, halfWidth, 192, 26)

        ; Row 3: 配色方案
        UiScaleService.MoveControl(this.OsdColorPresetLabel, columnX, 228,
            this.GetSelectableTextWidth(this.OsdColorPresetLabel), 16)
        UiScaleService.MoveControl(this.OsdColorPresetDropDown, columnX, 248, columnWidth)

        ; Row 4: 背景色 & 文字色
        UiScaleService.MoveControl(this.OsdBgColorLabel, columnX, 284, halfWidth, 16)
        this.MoveSettingsInput(this.OsdBgColorInput, columnX, halfWidth, 304, 26)

        UiScaleService.MoveControl(this.OsdTextColorLabel, xRightHalf, 284, halfWidth, 16)
        this.MoveSettingsInput(this.OsdTextColorInput, xRightHalf, halfWidth, 304, 26)

        ; Row 5: 按键可视化效果预览
        previewText := Tr("按键可视化效果预览")
        buttonPadding := 28
        previewButtonWidth := Min(columnWidth,
            this.MeasureControlTextWidth(this.OsdPreviewButton, previewText) + buttonPadding)
        previewButtonX := columnX + Floor((columnWidth - previewButtonWidth) / 2)
        UiScaleService.MoveControl(this.OsdPreviewButton, previewButtonX, 340, previewButtonWidth, 26)

        this.UpdateOsdGridAppearance()
        return true
    }

    AlignAITabControls() {
        if !this.HasOwnProp("AIAddressLabel")
            return false
        clientWidth := this.GetActualClientWidth()
        labels := [this.AIAddressLabel, this.AIKeyLabel, this.AIModelLabel,
            this.AITimeoutLabel]
        UiScaleService.GetControlDesignPos(this.AIAddressInput.Background,
            , , &wideInputWidth)
        UiScaleService.GetControlDesignPos(this.AITestConnectionButton,
            , , &testButtonWidth)
        timeoutRowWidth := 96 + 12 + testButtonWidth
        layout := this.AlignMenuColumn(labels,
            [wideInputWidth, timeoutRowWidth], clientWidth)
        this.MoveSettingsInput(this.AIAddressInput, layout.X,
            wideInputWidth)
        this.MoveSettingsInput(this.AIKeyInput, layout.X, wideInputWidth)
        this.MoveSettingsInput(this.AIModelInput, layout.X, wideInputWidth)
        this.MoveSettingsInput(this.AITimeoutInput, layout.X, 96)
        testButtonX := layout.X + 108
        UiScaleService.MoveControl(this.AITestConnectionButton, testButtonX)
        statusX := testButtonX + testButtonWidth
            + SettingsWindow.AIConnectionStatusGap
        statusWidth := Max(1,
            clientWidth - SettingsWindow.AIConnectionStatusRightMargin
                - statusX)
        UiScaleService.MoveControl(this.AIConnectionStatus, statusX, 266,
            statusWidth, 30)
        this.LayoutAIConnectionStatus(this.AIConnectionStatus.Text)
        promptLabelWidth := this.GetSelectableTextWidth(
            this.AIPromptsLabel)
        promptRowWidth := promptLabelWidth + 12 + 80
        promptRowX := Max(this.Layout.ContentX,
            Floor((clientWidth - promptRowWidth) / 2))
        UiScaleService.MoveControl(this.AIPromptsLabel, promptRowX, ,
            promptLabelWidth)
        UiScaleService.MoveControl(this.AIPromptsButton,
            promptRowX + promptLabelWidth + 12)
        return true
    }

    EditAIPrompts(*) {
        if this.Disposed
            return false
        editor := AIPromptsEditor(this, this.AIPromptDraft,
            this.AIOptimizePromptDraft, this.AISystemPromptDraft)
        result := editor.Show()
        if result.Accepted {
            this.AIPromptDraft := result.GeneratePrompt
            this.AIOptimizePromptDraft := result.OptimizePrompt
            this.AISystemPromptDraft := result.SystemPrompt
        }
        return result.Accepted
    }

    TestAIConnection(*) {
        if this.Disposed || this.AIConnectionTestBusy
            return false
        try settings := this.GetAIConnectionSettings()
        catch as validationError {
            this.SetAIConnectionStatus(validationError.Message, "Error")
            return false
        }
        if !IsObject(this.App.AIService) {
            this.SetAIConnectionStatus(Tr("AI 服务尚未初始化。"), "Error")
            return false
        }
        this.AIConnectionTestBusy := true
        this.RefreshAIConnectionTestButton()
        this.SetAIConnectionStatus(Tr("正在测试 AI 连接…"), "Muted")
        try result := this.App.AIService.TestConnection(settings,
            ObjBindMethod(this, "HandleAIConnectionTestResult"))
        catch as requestError {
            this.AIConnectionTestBusy := false
            this.RefreshAIConnectionTestButton()
            this.SetAIConnectionStatus(this.FormatAIConnectionFailure(
                requestError.Message), "Error")
            return false
        }
        if !result.Ok {
            this.AIConnectionTestBusy := false
            this.RefreshAIConnectionTestButton()
            this.SetAIConnectionStatus(this.FormatAIConnectionFailure(
                result.Message), "Error")
            return false
        }
        this.AIConnectionRequestId := result.RequestId
        return true
    }

    GetAIConnectionSettings() {
        address := Trim(String(this.AIAddressInput.Edit.Value))
        model := Trim(String(this.AIModelInput.Edit.Value))
        if address == ""
            throw ValueError(Tr("请填写 API 地址。"))
        if model == ""
            throw ValueError(Tr("请填写模型名称。"))
        return {
            AIAddress: address,
            AIKey: Trim(String(this.AIKeyInput.Edit.Value)),
            AIModel: model,
            AITimeoutS: this.ParseRangedInteger(
                this.AITimeoutInput.Edit.Value,
                Tr("请求超时（秒）"), 1, AIService.MaximumTimeoutS)
        }
    }

    HandleAIConnectionTestResult(ok, message, successfulAddress,
            requestId, *) {
        if this.Disposed || requestId != this.AIConnectionRequestId
            return false
        this.AIConnectionRequestId := 0
        this.AIConnectionTestBusy := false
        this.RefreshAIConnectionTestButton()
        if !ok {
            this.SetAIConnectionStatus(this.FormatAIConnectionFailure(message),
                "Error")
            return false
        }
        this.SetAIConnectionStatus(Tr("AI 连接测试成功。"), "Success")
        return true
    }

    FormatAIConnectionFailure(message) {
        return Tr("AI 连接测试失败：{1}",
            AIService.DescribeConnectionFailure(message))
    }

    SetAIConnectionStatus(message, colorName := "Error") {
        if this.Disposed || !this.HasOwnProp("AIConnectionStatus")
            return false
        this.AIConnectionStatusColorName := colorName
        this.AIConnectionStatus.SetFont("c"
            this.ResolveAIConnectionStatusColor(colorName),
            LocalizationService.GetUiFontName())
        UiScaleService.RefreshGuiFonts(this.Gui)
        this.AIConnectionStatus.Text := String(message)
        this.LayoutAIConnectionStatus(message)
        return true
    }

    LayoutAIConnectionStatus(message) {
        if !this.HasOwnProp("AIConnectionStatus")
                || !this.AIConnectionStatus
            return false
        UiScaleService.GetControlDesignPos(this.AIConnectionStatus,
            &statusX, , &statusWidth)
        statusWidth := Max(1, statusWidth)
        SetMultilineEditPadding(this.AIConnectionStatus.Hwnd, 1, 2, 1, 2)
        textHeight := message == "" ? 0
            : this.Interactions.Painter.MeasureTextHeight(
                this.AIConnectionStatus, message, Max(1, statusWidth - 2))
        if message != "" {
            wrappedLineCount := Max(1, SendMessage(0x00BA, 0, 0, ,
                this.AIConnectionStatus.Hwnd)) ; EM_GETLINECOUNT
            lineHeight := this.Interactions.Painter.MeasureTextHeight(
                this.AIConnectionStatus, "中Ag", Max(1, statusWidth - 2))
            textHeight := Max(textHeight, wrappedLineCount * lineHeight)
        }
        requiredHeight := message == "" ? 30 : Max(30, textHeight + 4)
        maximumHeight := SettingsWindow.AIConnectionStatusBottom
            - SettingsWindow.AIConnectionStatusTop
        statusHeight := Min(maximumHeight, requiredHeight)
        UiScaleService.MoveControl(this.AIConnectionStatus, statusX,
            SettingsWindow.AIConnectionStatusBottom - statusHeight,
            statusWidth, statusHeight)
        if statusHeight == 30 && message != "" {
            verticalPadding := Max(1,
                Floor((statusHeight - textHeight) / 2))
            SetMultilineEditPadding(this.AIConnectionStatus.Hwnd, 1,
                verticalPadding, 1, verticalPadding)
        } else
            SetMultilineEditPadding(this.AIConnectionStatus.Hwnd, 1, 2, 1, 2)
        return true
    }

    ResolveAIConnectionStatusColor(colorName) {
        colors := UiThemeService.GetPalette()
        return colors.HasOwnProp(colorName)
            ? colors.%colorName% : colors.Text
    }

    RefreshAIConnectionTestButton() {
        if !this.HasOwnProp("AITestConnectionButton")
                || !this.AITestConnectionButton
            return false
        colors := UiThemeService.GetPalette()
        this.Interactions.SetButtonAppearance(this.AITestConnectionButton,
            colors.Toolbar, colors.ToolbarText,
            !this.AIConnectionTestBusy)
        return true
    }

    SetValidationMessage(message, colorName := "Error") {
        this.ValidationStatusColorName := colorName
        this.ValidationStatus.SetFont("c" UiThemeService.Color(colorName),
            LocalizationService.GetUiFontName())
        UiScaleService.RefreshGuiFonts(this.Gui)
        this.ValidationStatus.Text := String(message)
        return true
    }

    GetTabButtonWidths(tabLabels) {
        tabWidths := []
        for tabLabel in tabLabels
            tabWidths.Push(this.MeasureTabLabelWidth(tabLabel)
                + SettingsWindow.TabIconSize
                + SettingsWindow.TabIconGap
                + SettingsWindow.TabHorizontalPadding * 2
                + SettingsWindow.TabTextSlack)
        return tabWidths
    }

    CreateTabMeasureFontSpec() {
        referenceFont := SendMessage(0x0031, 0, 0, , this.Gui.Hwnd)
        fontSpec := Buffer(92, 0)
        ; The parent GUI has no WM_GETFONT handle until a child inherits it.
        if referenceFont
            DllCall("gdi32\GetObjectW", "Ptr", referenceFont,
                "Int", fontSpec.Size, "Ptr", fontSpec.Ptr, "Int")
        pointSize := 10
        dpi := UiScaleService.GetEffectiveDpi(this.Gui.Hwnd)
        NumPut("Int", -Max(1, Round(pointSize * dpi / 72)), fontSpec, 0)
        NumPut("Int", 700, fontSpec, 16)
        StrPut(LocalizationService.GetLanguageSystemUiFontName(),
            fontSpec.Ptr + 28, 32, "UTF-16")
        return fontSpec
    }

    MeasureTabLabelWidth(text) {
        deviceContext := DllCall("user32\GetDC", "Ptr", this.Gui.Hwnd,
            "Ptr")
        if !deviceContext
            return StrLen(String(text)) * 12
        fontHandle := DllCall("gdi32\CreateFontIndirectW", "Ptr",
            this.TabMeasureFontSpec.Ptr, "Ptr")
        previousFont := fontHandle ? DllCall("gdi32\SelectObject", "Ptr",
            deviceContext, "Ptr", fontHandle, "Ptr") : 0
        extent := Buffer(8, 0)
        try {
            text := String(text)
            if !DllCall("gdi32\GetTextExtentPoint32W", "Ptr",
                    deviceContext, "Str", text, "Int", StrLen(text),
                    "Ptr", extent, "Int")
                return StrLen(text) * 12
            return Ceil(NumGet(extent, 0, "Int") * 96
                / UiScaleService.GetEffectiveDpi(this.Gui.Hwnd))
        } finally {
            if previousFont
                DllCall("gdi32\SelectObject", "Ptr", deviceContext,
                    "Ptr", previousFont, "Ptr")
            if fontHandle
                DllCall("gdi32\DeleteObject", "Ptr", fontHandle)
            DllCall("user32\ReleaseDC", "Ptr", this.Gui.Hwnd,
                "Ptr", deviceContext)
        }
    }

    MeasureTextWidth(text) {
        deviceContext := DllCall("user32\GetDC", "Ptr", this.Gui.Hwnd,
            "Ptr")
        if !deviceContext
            return StrLen(String(text)) * 12
        fontHandle := DllCall("gdi32\CreateFontW", "Int", -13,
            "Int", 0, "Int", 0, "Int", 0, "Int", 700,
            "UInt", 0, "UInt", 0, "UInt", 0, "UInt", 1,
            "UInt", 0, "UInt", 0, "UInt", 0, "UInt", 0,
            "Str", LocalizationService.GetLanguageSystemUiFontName(),
            "Ptr")
        previousFont := fontHandle ? DllCall("gdi32\SelectObject", "Ptr",
            deviceContext, "Ptr", fontHandle, "Ptr") : 0
        extent := Buffer(8, 0)
        try {
            text := String(text)
            if !DllCall("gdi32\GetTextExtentPoint32W", "Ptr",
                    deviceContext, "Str", text, "Int", StrLen(text),
                    "Ptr", extent, "Int")
                return StrLen(text) * 12
            dpi := UiScaleService.GetEffectiveDpi(this.Gui.Hwnd)
            return Ceil(NumGet(extent, 0, "Int") * 96 / dpi)
        } finally {
            if previousFont
                DllCall("gdi32\SelectObject", "Ptr", deviceContext,
                    "Ptr", previousFont, "Ptr")
            if fontHandle
                DllCall("gdi32\DeleteObject", "Ptr", fontHandle)
            DllCall("user32\ReleaseDC", "Ptr", this.Gui.Hwnd,
                "Ptr", deviceContext)
        }
    }

    CreateTabButton(index, x, width, text, iconName, iconColor := "none") {
        button := this.Gui.Add("Text", "x" x " y12 w" width
            " h30 Center 0x200 Background" UiThemeService.Color("Tab")
                " c" UiThemeService.Color("TabText"), text)
        this.TabButtons.Push(button)
        this.TabButtonPages.Push(index)
        this.Interactions.RegisterButton(button, UiThemeService.Color("Tab"),
            ObjBindMethod(this, "SwitchTab", index), "", "", false,
            UiThemeService.Color("TabText"))
        this.Interactions.SetButtonTextLayout(button, "center",
            SettingsWindow.TabHorizontalPadding)
        if this.ActiveTab != 0
            this.Interactions.SetButtonLucideIcon(button, iconName,
                SettingsWindow.TabIconSize, SettingsWindow.TabIconGap, iconColor)
        return button
    }

    GetTabIconName(pageIndex) {
        switch pageIndex {
            case 1: return "monitor.svg"
            case 2: return "power.svg"
            case 3: return "pencil-sparkles.svg"
            case 4: return "keyboard.svg"
            case 5: return "captions.svg"
        }
        return ""
    }

    GetTabIconColor(pageIndex, active := false) {
        if active && !UiThemeService.IsDark()
            return UiThemeService.Color("TabActiveText")
        switch pageIndex {
            case 1: return UiThemeService.Color("DisplayIcon")
            case 2: return UiThemeService.Color("StartupIcon")
            case 3: return UiThemeService.Color("AI")
            case 4: return UiThemeService.Color("CodeType")
            case 5: return UiThemeService.Color("KeystrokeOsdIcon")
        }
        return UiThemeService.Color("TabText")
    }

    ApplyTabButtonAppearance(buttonIndex, button, active) {
        pageIndex := this.TabButtonPages[buttonIndex]
        this.Interactions.SetButtonAppearance(button,
            UiThemeService.Color(active ? "TabActive" : "Tab"),
            UiThemeService.Color(active ? "TabActiveText" : "TabText"),
            true)
        iconName := this.GetTabIconName(pageIndex)
        if iconName != ""
            this.Interactions.SetButtonLucideIcon(button, iconName,
                SettingsWindow.TabIconSize, SettingsWindow.TabIconGap,
                this.GetTabIconColor(pageIndex, active))
        return true
    }

    AddTabControl(index, control) {
        this.TabControls[index].Push(control)
        if UiScaleService.IsPrepared(this.Gui)
            UiScaleService.PrepareGui(this.Gui)
        if this.ActiveTab && index != this.ActiveTab
            try control.Visible := false
        return control
    }

    AddMenuLabel(index, y, text, alignment := "Left") {
        text := RegExReplace(RTrim(String(text)), "[:：]$")
        return this.AddSelectableMenuText(index, 0, y, text, 1, 20, alignment)
    }

    AddSelectableMenuText(index, x, y, text, width := 1, height := 20,
            alignment := "Left") {
        colors := UiThemeService.GetPalette()
        control := this.Gui.Add("Edit", "x" x " y" y " w" width
            " h" height " " alignment
            " ReadOnly -TabStop -Border -E0x200 -VScroll -HScroll"
            " Background" colors.Window " c" colors.Text, String(text))
        if UiScaleService.IsPrepared(this.Gui)
            UiScaleService.PrepareGui(this.Gui)
        ApplyDarkControl(control.Hwnd)
        if !this.Interactions.RegisterTextInput(control, "", "arrow")
            throw Error("无法注册可选择菜单文字。")
        if width <= 1
            UiScaleService.MoveControl(control, , ,
                this.MeasureControlTextWidth(control, control.Text) + 2)
        this.SelectableTextControls.Push(control)
        return index > 0 ? this.AddTabControl(index, control) : control
    }

    AddMenuIcon(index, y, iconName, iconColor) {
        colors := UiThemeService.GetPalette()
        icon := this.AddTabControl(index, this.Gui.Add("Text",
            "x0 y" y " w20 h20 Background" colors.Window, ""))
        if !this.Interactions.RegisterIconSurface(icon, colors.Window,
                iconColor)
            throw Error("无法注册设置菜单图标。")
        if !this.Interactions.SetControlLucideIcon(icon, iconName, 18, 0,
                iconColor)
            throw Error("无法加载设置菜单图标：" iconName)
        return icon
    }

    AlignMenuColumn(labels, itemWidths, clientWidth := 0) {
        if !IsObject(labels) || labels.Length == 0
            return false
        if clientWidth <= 0
            clientWidth := this.GetActualClientWidth()
        menuWidth := 1
        for label in labels
            menuWidth := Max(menuWidth,
                this.MeasureControlTextWidth(label, label.Text) + 2)
        if IsObject(itemWidths) {
            for itemWidth in itemWidths
                menuWidth := Max(menuWidth, itemWidth)
        }
        menuWidth := Min(menuWidth,
            clientWidth - this.Layout.ContentX * 2)
        menuX := Max(this.Layout.ContentX,
            Floor((clientWidth - menuWidth) / 2))
        for label in labels
            UiScaleService.MoveControl(label, menuX, ,
                this.GetSelectableTextWidth(label), 20)
        return {X: menuX, Width: menuWidth}
    }

    GetSelectableTextWidth(control) {
        return Max(1, this.MeasureControlTextWidth(control, control.Text) + 2)
    }

    AddDropDown(x, y, width, labels, selectedIndex, rows := 0) {
        return this.AddDropDownPadded(x, y, width,
            AddComboBoxDisplayPadding(labels), selectedIndex, rows)
    }

    AddDropDownPadded(x, y, width, paddedLabels, selectedIndex, rows := 0) {
        colors := UiThemeService.GetPalette()
        rowOptions := rows > 0 ? " r" rows : ""
        dropDown := this.Gui.Add("DropDownList", "x" x " y" y " w" width
            rowOptions " +0x0210 c" colors.Text " -Border -E0x200", [])
        PopulateComboBoxItemsFast(dropDown, paddedLabels, selectedIndex)
        ApplyDarkComboBoxTheme(dropDown.Hwnd, rows)
        return dropDown
    }

    AddSettingsEdit(index, x, y, width, value, extraOptions := "", height := 30) {
        colors := UiThemeService.GetPalette()
        input := AddCenteredSingleLineEdit(this.Gui, x, y, width, height,
            colors.Input, colors.Text, value)
        if extraOptions != ""
            input.Edit.Opt(extraOptions)
        this.AddTabControl(index, input.Background)
        this.AddTabControl(index, input.Edit)
        return input
    }

    AddActionButton(x, y, text, color, textColor, callback,
            width := 80, height := 28) {
        button := this.Gui.Add("Text", "x" x " y" y " w" width " h"
            height " Center 0x200 Background" color " c" textColor, text)
        button.SetFont("s10 bold",
            LocalizationService.GetLanguageSystemUiFontName())
        pressedColor := this.Interactions.DarkenColor(color)
        if !this.Interactions.RegisterButton(button, color, callback,
                "", pressedColor, false, textColor)
            button.OnEvent("Click", callback)
        return button
    }

    MeasureRequiredIconButtonWidth(control, texts, minimumWidth,
            iconSizeDip := 0, gapDip := 0) {
        requiredWidth := minimumWidth
        for text in texts {
            textWidth := this.MeasureControlTextWidth(control, text)
            requiredWidth := Max(requiredWidth, textWidth + iconSizeDip
                + gapDip + 20)
        }
        return requiredWidth
    }

    MeasureControlTextWidth(control, text) {
        deviceContext := DllCall("user32\GetDC", "Ptr", control.Hwnd, "Ptr")
        if !deviceContext
            return StrLen(String(text)) * 12
        fontHandle := SendMessage(0x0031, 0, 0, , control.Hwnd) ; WM_GETFONT
        previousFont := fontHandle ? DllCall("gdi32\SelectObject", "Ptr",
            deviceContext, "Ptr", fontHandle, "Ptr") : 0
        extent := Buffer(8, 0)
        try {
            text := String(text)
            if !DllCall("gdi32\GetTextExtentPoint32W", "Ptr",
                    deviceContext, "Str", text, "Int", StrLen(text),
                    "Ptr", extent, "Int")
                return StrLen(text) * 12
            windowDpi := UiScaleService.GetDesignMeasurementDpi(control.Hwnd)
            return Ceil(NumGet(extent, 0, "Int") * 96 / windowDpi)
        } finally {
            if previousFont
                DllCall("gdi32\SelectObject", "Ptr", deviceContext,
                    "Ptr", previousFont, "Ptr")
            DllCall("user32\ReleaseDC", "Ptr", control.Hwnd,
                "Ptr", deviceContext)
        }
    }

    EnsureTabBuilt(index) {
        if index < 1 || index > this.TabBuilt.Length
            return false
        if this.TabBuilt[index]
            return true
        switch index {
            case 1: this.BuildAppearanceTab()
            case 2: this.BuildStartupTab()
            case 3: this.BuildAITab()
            case 4: this.BuildInterceptionTab()
            case 5: this.BuildKeystrokeOsdTab()
            default: return false
        }
        if UiScaleService.IsPrepared(this.Gui)
            UiScaleService.PrepareGui(this.Gui)
        return this.TabBuilt[index]
    }

    SuspendTabRedraw() {
        transaction := {Active: false, Hwnd: 0}
        if this.Disposed || !this.Gui
            return transaction
        hwnd := this.Gui.Hwnd
        if !DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int")
            return transaction
        transaction.Hwnd := hwnd
        transaction.Active := true
        try SendMessage(Win32.WM_SETREDRAW, 0, 0, , hwnd)
        catch as suspendError {
            this.ResumeTabRedraw(transaction)
            throw suspendError
        }
        return transaction
    }

    ResumeTabRedraw(transaction) {
        if !IsObject(transaction) || !transaction.Active
            return
        transaction.Active := false
        hwnd := transaction.Hwnd
        if !DllCall("user32\IsWindow", "Ptr", hwnd, "Int")
            return
        SendMessage(Win32.WM_SETREDRAW, 1, 0, , hwnd)
        DllCall("user32\RedrawWindow", "Ptr", hwnd, "Ptr", 0,
            "Ptr", 0, "UInt", Win32.RDW_LAYOUT_REFRESH, "Int")
    }

    SwitchTab(index, *) {
        if index < 1 || index > this.TabControls.Length
            return false
        if this.ActiveTab == index
            return true
        redrawTransaction := this.SuspendTabRedraw()
        try {
            if !this.EnsureTabBuilt(index)
                return false
            previousTab := this.ActiveTab
            if previousTab >= 1 && previousTab <= this.TabControls.Length {
                for control in this.TabControls[previousTab]
                    try control.Visible := false
                for control in this.TabControls[index] {
                    controlVisible := true
                    if this.HasOwnProp("ShortcutFeedback")
                            && control == this.ShortcutFeedback
                        controlVisible := !!this.ShortcutFeedbackTimer
                    else if this.HasOwnProp("ShortcutButton")
                            && control == this.ShortcutButton
                        controlVisible := !this.ShortcutFeedbackTimer
                    try control.Visible := controlVisible
                }
            } else {
                for tabIndex, controls in this.TabControls {
                    visible := tabIndex == index
                    for control in controls {
                        controlVisible := visible
                        if this.HasOwnProp("ShortcutFeedback")
                                && control == this.ShortcutFeedback
                            controlVisible := visible
                                && !!this.ShortcutFeedbackTimer
                        else if this.HasOwnProp("ShortcutButton")
                                && control == this.ShortcutButton
                            controlVisible := visible
                                && !this.ShortcutFeedbackTimer
                        try control.Visible := controlVisible
                    }
                }
            }
            for buttonIndex, button in this.TabButtons {
                pageIdx := this.TabButtonPages[buttonIndex]
                if previousTab > 0 && pageIdx != previousTab && pageIdx != index
                    continue
                this.ApplyTabButtonAppearance(buttonIndex, button,
                    pageIdx == index)
            }
            this.ActiveTab := index
            if index == 1 && !this.TabAligned[1] {
                this.AlignAppearanceTabControls()
                this.TabAligned[1] := true
            } else if index == 3 && !this.TabAligned[3] {
                this.AlignAITabControls()
                this.TabAligned[3] := true
            } else if index == 5 && !this.TabAligned[5] {
                this.AlignKeystrokeOsdTabControls()
                this.TabAligned[5] := true
            } else if index == 4 {
                this.RefreshInterceptionStatus()
            }
            if index == 2
                this.RefreshStartupTaskStatus()
            showActions := true
            this.SaveButton.Visible := showActions
            this.CancelButton.Visible := showActions
            this.ValidationStatus.Visible := showActions
            return true
        } finally this.ResumeTabRedraw(redrawTransaction)
    }

    Show(targetTab := 0) {
        if this.Disposed
            return false
        if this.Standby {
            if !this.OwnerLease {
                this.OwnerLease := WindowHierarchy.Acquire(
                    this.OwnerWindow.Gui, this.Gui.Hwnd)
                if !this.OwnerLease
                    throw Error("无法建立设置窗口层级。")
            }
            this.Standby := false
            this.SyncFromLatestSettings(targetTab > 0
                ? targetTab : this.InitialTab)
            return RevealStandbyWindow(this.Gui, this.OwnerWindow.Gui)
        }
        if targetTab >= 1 && targetTab <= 5 && targetTab != this.ActiveTab
            this.SwitchTab(targetTab)
        return ShowPreparedWindow(this.Gui,
            "w" this.WindowWidth " h" this.WindowHeight,
            ObjBindMethod(this, "PrepareWindow"))
    }

    SyncFromLatestSettings(targetTab := 1) {
        if this.Disposed
            return false
        this.Original := this.OwnerWindow.App.Settings
        this.AIPromptDraft := this.Original.HasOwnProp("AIPrompt")
            ? this.Original.AIPrompt : AIService.DefaultGeneratePrompt
        this.AIOptimizePromptDraft := this.Original.HasOwnProp(
            "AIOptimizePrompt") ? this.Original.AIOptimizePrompt
                : AIService.DefaultOptimizePrompt
        this.AISystemPromptDraft := this.Original.HasOwnProp("AISystemPrompt")
            ? this.Original.AISystemPrompt : AIService.DefaultSystemPrompt
        this.SetValidationMessage("", "Error")

        if this.TabBuilt[1] {
            selectedLanguage := 1
            for idx, code in this.LanguageValues {
                if code == this.Original.UiLanguage {
                    selectedLanguage := idx
                    break
                }
            }
            this.LanguageDropDown.Value := selectedLanguage
            if !IsObject(LocalizationService.InstalledUiFonts)
                    || this.LoadedFontCacheRef
                        != LocalizationService.InstalledUiFonts
                this.RefreshFontDropDown()
            selectedFont := 1
            targetFontLower := StrLower(this.Original.UiFont)
            for idx, fontVal in this.FontValues {
                if StrLower(fontVal) == targetFontLower {
                    selectedFont := idx
                    break
                }
            }
            this.FontDropDown.Value := selectedFont
            selectedTheme := 1
            for idx, themeVal in this.ThemeValues {
                if themeVal == this.Original.Theme {
                    selectedTheme := idx
                    break
                }
            }
            this.ThemeDropDown.Value := selectedTheme
            selectedScale := 1
            curScale := this.Original.HasOwnProp("UiScalePercent")
                ? this.Original.UiScalePercent : 100
            for idx, scaleVal in this.ScaleValues {
                if scaleVal == curScale {
                    selectedScale := idx
                    break
                }
            }
            this.ScaleDropDown.Value := selectedScale
        }
        if this.TabBuilt[2] {
            this.RunAsAdministratorCheck.Value :=
                this.Original.RunAsAdministrator ? 1 : 0
            this.CheckUpdatesOnStartupCheck.Value :=
                this.Original.CheckUpdatesOnStartup ? 1 : 0
            this.ShowAtStartupCheck.Value :=
                this.Original.ShowAtStartup ? 1 : 0
            this.RefreshStartupTaskStatus()
        }
        if this.TabBuilt[3] {
            this.AIAddressInput.Edit.Value := this.Original.AIAddress
            this.AIKeyInput.Edit.Value := this.Original.AIKey
            this.AIModelInput.Edit.Value := this.Original.AIModel
            this.AITimeoutInput.Edit.Value := String(this.Original.AITimeoutS)
            this.SetAIConnectionStatus("", "Muted")
        }
        if this.TabBuilt[4] {
            this.InterceptionReminderCheck.Value :=
                (this.Original.HasOwnProp("CheckInterceptionOnStartup")
                    ? this.Original.CheckInterceptionOnStartup : true) ? 1 : 0
            this.RefreshInterceptionStatus()
        }
        if this.TabBuilt[5] {
            this.SelectedOsdPosition := this.Original.HasOwnProp("KeystrokeOsdPosition")
                ? this.Original.KeystrokeOsdPosition : "bottom-left"
            this.UpdateOsdGridAppearance()
            curOffsetX := this.Original.HasOwnProp("KeystrokeOsdOffsetX")
                ? this.Original.KeystrokeOsdOffsetX : 0
            curOffsetY := this.Original.HasOwnProp("KeystrokeOsdOffsetY")
                ? this.Original.KeystrokeOsdOffsetY : 0
            this.OsdOffsetXStepper.SetValue(curOffsetX)
            this.OsdOffsetYStepper.SetValue(curOffsetY)
            curFontSize := this.Original.HasOwnProp("KeystrokeOsdFontSize")
                ? this.Original.KeystrokeOsdFontSize : 12
            this.OsdFontSizeInput.Edit.Value := String(curFontSize)
            curTime := this.Original.HasOwnProp("KeystrokeOsdDisplayTimeMs")
                ? this.Original.KeystrokeOsdDisplayTimeMs : 1000
            this.OsdDisplayTimeInput.Edit.Value := (curTime == 1000) ? "1.0"
                : String(Round(curTime / 1000, 1))
            curBg := this.Original.HasOwnProp("KeystrokeOsdBgColor")
                ? StrLower(this.Original.KeystrokeOsdBgColor) : "2e3032"
            curText := this.Original.HasOwnProp("KeystrokeOsdTextColor")
                ? StrLower(this.Original.KeystrokeOsdTextColor) : "b3aea8"
            this.OsdUpdatingColors := true
            try {
                this.OsdBgColorInput.Edit.Value := curBg
                this.OsdTextColorInput.Edit.Value := curText
            } finally this.OsdUpdatingColors := false
            this.OnOsdCustomColorChange()
        }
        if targetTab >= 1 && targetTab <= 5 && targetTab != this.ActiveTab
            this.SwitchTab(targetTab)
        return true
    }

    PrepareWindow(*) {
        this.ApplyNativeThemes()
        this.CenterOverOwner()
        if this.TabBuilt[1] {
            this.AlignAppearanceTabControls()
            this.TabAligned[1] := true
        }
        if this.TabBuilt[3] {
            this.AlignAITabControls()
            this.TabAligned[3] := true
        }
        if this.TabBuilt[5] {
            this.AlignKeystrokeOsdTabControls()
            this.TabAligned[5] := true
        }
        return true
    }

    CenterOverOwner(*) {
        if this.Disposed || EnvGet("KEY_MOUSE_REMAPPER_GUI_TEST_OFFSCREEN")
                == "1"
            return true
        windowRect := Buffer(16, 0)
        ownerRect := Buffer(16, 0)
        if !DllCall("user32\GetWindowRect", "Ptr", this.Gui.Hwnd,
                "Ptr", windowRect.Ptr, "Int")
                || !DllCall("user32\GetWindowRect", "Ptr",
                    this.OwnerWindow.Gui.Hwnd, "Ptr", ownerRect.Ptr, "Int")
            return false
        windowWidth := NumGet(windowRect, 8, "Int")
            - NumGet(windowRect, 0, "Int")
        windowHeight := NumGet(windowRect, 12, "Int")
            - NumGet(windowRect, 4, "Int")
        if windowWidth <= 0 || windowHeight <= 0
            return false

        monitor := DllCall("user32\MonitorFromWindow", "Ptr",
            this.OwnerWindow.Gui.Hwnd, "UInt", 2, "Ptr")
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
        position := SettingsWindow.CalculateCenteredPosition(windowWidth,
            windowHeight, parentLeft, parentTop, parentRight, parentBottom,
            workLeft, workTop, workRight, workBottom)
        return !!DllCall("user32\SetWindowPos", "Ptr", this.Gui.Hwnd,
            "Ptr", 0, "Int", position.X, "Int", position.Y,
            "Int", 0, "Int", 0,
            "UInt", 0x0015, "Int")
    }

    static CalculateCenteredPosition(windowWidth, windowHeight,
            parentLeft, parentTop, parentRight, parentBottom,
            workLeft, workTop, workRight, workBottom) {
        x := Round((parentLeft + parentRight - windowWidth) / 2)
        y := Round((parentTop + parentBottom - windowHeight) / 2)
        workWidth := Max(0, workRight - workLeft)
        workHeight := Max(0, workBottom - workTop)
        x := windowWidth >= workWidth ? workLeft
            : Max(workLeft, Min(x, workRight - windowWidth))
        y := windowHeight >= workHeight ? workTop
            : Max(workTop, Min(y, workBottom - windowHeight))
        return {X: x, Y: y}
    }

    ApplyNativeThemes(*) {
        if this.Disposed
            return false
        ApplyDarkWindow(this.Gui.Hwnd)
        this.ApplyComboBoxThemes()
        for controlName in ["EscapeCancelCheck", "EventAutoScrollCheck",
                "RunAsAdministratorCheck", "CheckUpdatesOnStartupCheck",
                "ShowAtStartupCheck", "InterceptionReminderCheck"] {
            if this.HasOwnProp(controlName) && this.%controlName%
                ApplyDarkControl(this.%controlName%.Hwnd)
        }
        for inputName in ["EventCapacityInput", "AIAddressInput",
                "AIKeyInput", "AIModelInput", "AITimeoutInput",
                "OsdFontSizeInput", "OsdBgColorInput", "OsdTextColorInput",
                "OsdDisplayTimeInput", "OsdOffsetXStepper",
                "OsdOffsetYStepper"] {
            if this.HasOwnProp(inputName) && IsObject(this.%inputName%)
                ApplyDarkControl(this.%inputName%.Edit.Hwnd)
        }
        if this.HasOwnProp("AIConnectionStatus") && this.AIConnectionStatus
            ApplyDarkControl(this.AIConnectionStatus.Hwnd)
        return true
    }

    ApplyAppearance() {
        if this.Disposed
            return false
        BeginStableWindowUpdate(this.Gui.Hwnd)
        try {
            colors := UiThemeService.GetPalette()
            fontName := LocalizationService.GetUiFontName()
            systemFont := LocalizationService.GetLanguageSystemUiFontName()
            this.Gui.Title := Tr("键鼠重映射小助手设置")
            this.Gui.BackColor := colors.Window
            this.Gui.SetFont("norm s10 c" colors.Text, fontName)
            this.Interactions.SetParentColor(colors.Window)

            for controlHwnd, control in this.Gui {
                try UiScaleService.GetControlDesignPos(control, , ,
                    &controlWidth, &controlHeight)
                catch
                    continue
                if controlWidth == 1 || controlHeight == 1
                    try control.Opt("Background" colors.Divider)
            }

            textControls := ["ShortcutLabel", "StartupTaskLabel",
                "ShortcutFeedback", "LanguageLabel", "FontLabel",
                "ThemeLabel", "ScaleLabel", "EventCapacityLabel",
                "EscapeCancelCheck",
                "EventAutoScrollCheck", "CheckUpdatesOnStartupCheck",
                "RunAsAdministratorCheck", "ShowAtStartupCheck",
                "InterceptionReminderCheck",
                "AIAddressLabel", "AIKeyLabel",
                "AIModelLabel", "AITimeoutLabel", "AIPromptsLabel"]
            for controlName in textControls {
                if this.HasOwnProp(controlName) && this.%controlName%
                    this.%controlName%.SetFont("c" colors.Text, fontName)
            }
            for control in this.SelectableTextControls {
                control.Opt("Background" colors.Window " c" colors.Text)
                control.SetFont("c" colors.Text, fontName)
                ApplyDarkControl(control.Hwnd)
            }
            for spec in [
                    {Name: "LanguageIcon",
                        Icon: "languages.svg", Color: colors.LanguageIcon},
                    {Name: "FontIcon", Icon: "type.svg",
                        Color: colors.FontIcon},
                    {Name: "ThemeIcon", Icon: "palette.svg",
                        Color: colors.ThemeIcon},
                    {Name: "ScaleIcon", Icon: "sliders-horizontal.svg",
                        Color: colors.DisplayIcon}] {
                if this.HasOwnProp(spec.Name) && this.%spec.Name% {
                    this.Interactions.SetIconSurfaceAppearance(
                        this.%spec.Name%, colors.Window, spec.Color)
                    this.Interactions.SetControlLucideIcon(
                        this.%spec.Name%, spec.Icon, 18, 0, spec.Color)
                }
            }
            this.ValidationStatus.SetFont("c"
                UiThemeService.Color(this.ValidationStatusColorName),
                fontName)
            if this.HasOwnProp("AIConnectionStatus")
                    && this.AIConnectionStatus {
                this.AIConnectionStatus.Opt("Background" colors.Window)
                this.AIConnectionStatus.SetFont("c"
                    this.ResolveAIConnectionStatusColor(
                        this.AIConnectionStatusColorName), fontName)
                ApplyDarkControl(this.AIConnectionStatus.Hwnd)
            }
            if this.HasOwnProp("AIConnectionStatus")
                    && this.AIConnectionStatus
                this.LayoutAIConnectionStatus(this.AIConnectionStatus.Text)
            for dropDownName in ["LanguageDropDown", "FontDropDown",
                    "ThemeDropDown", "ScaleDropDown",
                    "OsdColorPresetDropDown"] {
                if this.HasOwnProp(dropDownName) && this.%dropDownName%
                    this.%dropDownName%.Opt("c" colors.Text)
            }
            for inputName in ["AIAddressInput", "AIKeyInput", "AIModelInput",
                    "AITimeoutInput", "OsdFontSizeInput", "OsdBgColorInput",
                    "OsdTextColorInput", "OsdDisplayTimeInput"] {
                if this.HasOwnProp(inputName) && IsObject(this.%inputName%) {
                    this.%inputName%.Background.Opt("Background" colors.Input)
                    this.%inputName%.Edit.Opt("Background" colors.Input
                        " c" colors.Text)
                    this.%inputName%.Edit.SetFont("c" colors.Text, fontName)
                }
            }
            for stepperName in ["OsdOffsetXStepper", "OsdOffsetYStepper"] {
                if this.HasOwnProp(stepperName) && IsObject(this.%stepperName%)
                    this.%stepperName%.ApplyAppearance(colors, fontName)
            }

            if this.TabBuilt[4] && IsObject(this.InterceptionStatus) {
                this.InterceptionStatus.Opt("Background" colors.Window
                    " c" colors.Text)
                this.InterceptionStatus.SetFont("c" colors.Text, fontName)
                ApplyDarkControl(this.InterceptionStatus.Hwnd)
            }

            for buttonIndex, button in this.TabButtons {
                active := this.TabButtonPages[buttonIndex] == this.ActiveTab
                this.ApplyTabButtonAppearance(buttonIndex, button, active)
                button.SetFont("s10 bold", systemFont)
            }
            buttonSpecs := [
                {Name: "ShortcutButton", Color: colors.Toolbar,
                    TextColor: colors.ToolbarText, Interactive: true},
                {Name: "StartupTaskButton", Color: colors.Toolbar,
                    TextColor: colors.ToolbarText,
                    Interactive: this.StartupTaskButtonReady},
                {Name: "OsdPreviewButton", Color: colors.Toolbar,
                    TextColor: colors.ToolbarText, Interactive: true},
                {Name: "AIPromptsButton", Color: colors.Toolbar,
                    TextColor: colors.ToolbarText, Interactive: true},
                {Name: "AITestConnectionButton", Color: colors.Toolbar,
                    TextColor: colors.ToolbarText,
                    Interactive: !this.AIConnectionTestBusy},
                {Name: "InterceptionDetectButton", Color: colors.Toolbar,
                    TextColor: colors.ToolbarText, Interactive: true},
                {Name: "InterceptionInstallButton", Color: colors.Primary,
                    TextColor: colors.ButtonText,
                    Interactive: this.HasOwnProp("InterceptionInstallButton")
                        && this.InterceptionInstallButton.Enabled},
                {Name: "SaveButton", Color: colors.Save,
                    TextColor: colors.ButtonText, Interactive: true},
                {Name: "CancelButton", Color: colors.Toolbar,
                    TextColor: colors.ToolbarText, Interactive: true}
            ]
            for spec in buttonSpecs {
                if !this.HasOwnProp(spec.Name) || !this.%spec.Name%
                    continue
                button := this.%spec.Name%
                if spec.Name == "AIPromptsButton"
                    this.Interactions.SetTextNoErase(button, Tr("编辑"))
                else if spec.Name == "AITestConnectionButton"
                    this.Interactions.SetTextNoErase(button, Tr("测试连接"))
                this.Interactions.SetButtonAppearance(button, spec.Color,
                    spec.TextColor, spec.Interactive)
                button.SetFont("s10 bold", systemFont)
            }

            UiScaleService.RefreshGuiFonts(this.Gui)
            Loop this.TabAligned.Length
                this.TabAligned[A_Index] := false
            if this.TabBuilt[1] {
                this.AlignAppearanceTabControls()
                this.TabAligned[1] := true
            }
            if this.TabBuilt[3] {
                this.AlignAITabControls()
                this.TabAligned[3] := true
            }
            if this.TabBuilt[5] {
                gridBorderColor := UiThemeService.IsDark() ? "3E4756" : "CBD5E1"
                if this.HasOwnProp("OsdGridContainer") && this.OsdGridContainer
                    this.Interactions.SetContainerAppearance(this.OsdGridContainer, colors.Window, gridBorderColor)
                this.AlignKeystrokeOsdTabControls()
                this.UpdateOsdGridAppearance()
                this.TabAligned[5] := true
            }
            if this.TabBuilt[4]
                this.RefreshInterceptionStatus()
            this.ApplyNativeThemes()
            this.Gui.BackColor := colors.Window
        } finally EndStableWindowUpdate(this.Gui.Hwnd, true)
        return true
    }

    ApplyComboBoxThemes() {
        for dropDownName in ["LanguageDropDown", "FontDropDown",
                "ThemeDropDown", "ScaleDropDown",
                "OsdColorPresetDropDown"] {
            if this.HasOwnProp(dropDownName) && this.%dropDownName%
                ApplyDarkComboBoxTheme(this.%dropDownName%.Hwnd,
                    dropDownName == "FontDropDown"
                        ? SettingsWindow.FontDropDownRows : 0)
        }
    }

    OnFontDropDownCommand(wParam, lParam, *) {
        ; 只处理字体控件的展开和关闭通知，避免其它下拉框触发字体枚举。
        if this.Disposed || !this.FontDropDownCommandRegistered
            || !this.FontDropDown || lParam != this.FontDropDown.Hwnd
            return
        notificationCode := (wParam >> 16) & 0xFFFF
        if notificationCode == Win32.CBN_CLOSEUP {
            this.CaptureFontDropDownTopIndex()
            return
        }
        if notificationCode != Win32.CBN_DROPDOWN
            return
        ; 仅当系统字体变更（WM_FONTCHANGE）或外部缓存失效时才重新枚举刷新，
        ; 常规点击直接零延迟展开已预加载的字体列表。
        if !IsObject(LocalizationService.InstalledUiFonts)
                || this.LoadedFontCacheRef
                    != LocalizationService.InstalledUiFonts
            this.RefreshFontDropDown()
        this.RestoreFontDropDownTopIndex()
    }

    CaptureFontDropDownTopIndex() {
        if !this.FontDropDown
            return this.FontDropDownTopIndex
        topIndex := SendMessage(Win32.CB_GETTOPINDEX, 0, 0,
            this.FontDropDown.Hwnd)
        if topIndex >= 0
            this.FontDropDownTopIndex := topIndex
        return this.FontDropDownTopIndex
    }

    RestoreFontDropDownTopIndex() {
        if !this.FontDropDown || !this.FontValues.Length
            return false
        topIndex := Max(0, Min(this.FontDropDownTopIndex,
            this.FontValues.Length - 1))
        SendMessage(Win32.CB_SETTOPINDEX, topIndex, 0,
            this.FontDropDown.Hwnd)
        return true
    }

    RefreshFontDropDown(*) {
        if this.Disposed || this.FontRefreshInProgress
            return false
        this.FontRefreshInProgress := true
        try {
            selectedFontValue := "auto"
            selectedIndex := this.FontDropDown.Value
            if selectedIndex >= 1 && selectedIndex <= this.FontValues.Length
                selectedFontValue := this.FontValues[selectedIndex]
            LocalizationService.RefreshInstalledUiFontNames()
            defaultFontName := LocalizationService
                .GetLanguageDefaultUiFontName()
            refreshedFonts := LocalizationService.GetInstalledUiFontNames()
            fontLabels := [Tr("跟随语言默认（{1}）", defaultFontName)]
            refreshedValues := ["auto"]
            refreshedSelection := 1
            for installedFont in refreshedFonts {
                refreshedValues.Push(installedFont)
                fontLabels.Push(installedFont)
                if StrLower(installedFont) == StrLower(selectedFontValue)
                    refreshedSelection := refreshedValues.Length
            }
            UnregisterDarkComboBoxTheme(this.FontDropDown.Hwnd)
            this.FontValues := refreshedValues
            this.LoadedFontCacheRef := LocalizationService.InstalledUiFonts
            PopulateComboBoxItemsFast(this.FontDropDown,
                AddComboBoxDisplayPadding(fontLabels), refreshedSelection)
            ApplyDarkComboBoxTheme(this.FontDropDown.Hwnd,
                SettingsWindow.FontDropDownRows)
            return true
        } finally this.FontRefreshInProgress := false
    }

    ParseRangedInteger(value, fieldName, minimum, maximum) {
        text := Trim(String(value))
        if !RegExMatch(text, "^\d+$")
            throw ValueError(Tr("“{1}”必须是 {2} 到 {3} 之间的整数。",
                fieldName, minimum, maximum))
        try parsedNumber := Integer(text)
        catch
            throw ValueError(Tr("“{1}”必须是 {2} 到 {3} 之间的整数。",
                fieldName, minimum, maximum))
        if parsedNumber < minimum || parsedNumber > maximum
            throw ValueError(Tr("“{1}”必须是 {2} 到 {3} 之间的整数。",
                fieldName, minimum, maximum))
        return parsedNumber
    }

    GetCandidate() {
        uiLanguage := this.Original.UiLanguage
        uiFont := this.Original.UiFont
        theme := this.Original.Theme
        uiScalePercent := this.Original.HasOwnProp("UiScalePercent")
            ? this.Original.UiScalePercent : 100
        showAtStartup := this.Original.ShowAtStartup
        runAsAdministrator := this.Original.RunAsAdministrator
        checkUpdatesOnStartup := this.Original.CheckUpdatesOnStartup
        if this.TabBuilt[1] {
            uiLanguage := this.LanguageValues[this.LanguageDropDown.Value]
            uiFont := this.FontValues[this.FontDropDown.Value]
            theme := this.ThemeValues[this.ThemeDropDown.Value]
            uiScalePercent := this.ScaleValues[this.ScaleDropDown.Value]
        }
        if this.TabBuilt[2] {
            showAtStartup := this.ShowAtStartupCheck.Value != 0
            runAsAdministrator := this.RunAsAdministratorCheck.Value != 0
            checkUpdatesOnStartup :=
                this.CheckUpdatesOnStartupCheck.Value != 0
        }
        checkInterceptionOnStartup := this.Original.HasOwnProp(
            "CheckInterceptionOnStartup")
                ? this.Original.CheckInterceptionOnStartup : true
        if this.TabBuilt[4]
            checkInterceptionOnStartup :=
                this.InterceptionReminderCheck.Value != 0
        keystrokeOsdPosition := this.Original.HasOwnProp("KeystrokeOsdPosition")
            ? this.Original.KeystrokeOsdPosition
            : AppSettingsService.DefaultKeystrokeOsdPosition
        keystrokeOsdOffsetX := this.Original.HasOwnProp("KeystrokeOsdOffsetX")
            ? this.Original.KeystrokeOsdOffsetX
            : AppSettingsService.DefaultKeystrokeOsdOffsetX
        keystrokeOsdOffsetY := this.Original.HasOwnProp("KeystrokeOsdOffsetY")
            ? this.Original.KeystrokeOsdOffsetY
            : AppSettingsService.DefaultKeystrokeOsdOffsetY
        keystrokeOsdOffsetUp := this.Original.HasOwnProp("KeystrokeOsdOffsetUp")
            ? this.Original.KeystrokeOsdOffsetUp
            : AppSettingsService.DefaultKeystrokeOsdOffsetUp
        keystrokeOsdOffsetDown := this.Original.HasOwnProp("KeystrokeOsdOffsetDown")
            ? this.Original.KeystrokeOsdOffsetDown
            : AppSettingsService.DefaultKeystrokeOsdOffsetDown
        keystrokeOsdOffsetLeft := this.Original.HasOwnProp("KeystrokeOsdOffsetLeft")
            ? this.Original.KeystrokeOsdOffsetLeft
            : AppSettingsService.DefaultKeystrokeOsdOffsetLeft
        keystrokeOsdOffsetRight := this.Original.HasOwnProp("KeystrokeOsdOffsetRight")
            ? this.Original.KeystrokeOsdOffsetRight
            : AppSettingsService.DefaultKeystrokeOsdOffsetRight
        keystrokeOsdFontSize := this.Original.HasOwnProp("KeystrokeOsdFontSize")
            ? this.Original.KeystrokeOsdFontSize
            : AppSettingsService.DefaultKeystrokeOsdFontSize
        keystrokeOsdBgColor := this.Original.HasOwnProp("KeystrokeOsdBgColor")
            ? this.Original.KeystrokeOsdBgColor
            : AppSettingsService.DefaultKeystrokeOsdBgColor
        keystrokeOsdTextColor := this.Original.HasOwnProp("KeystrokeOsdTextColor")
            ? this.Original.KeystrokeOsdTextColor
            : AppSettingsService.DefaultKeystrokeOsdTextColor
        keystrokeOsdDisplayTimeMs := this.Original.HasOwnProp("KeystrokeOsdDisplayTimeMs")
            ? this.Original.KeystrokeOsdDisplayTimeMs
            : AppSettingsService.DefaultKeystrokeOsdDisplayTimeMs

        if this.TabBuilt[5] {
            keystrokeOsdPosition := this.SelectedOsdPosition
            keystrokeOsdOffsetX := this.ParseOffsetInteger(this.OsdOffsetXStepper.Edit.Value, Tr("X 轴偏移"))
            keystrokeOsdOffsetY := this.ParseOffsetInteger(this.OsdOffsetYStepper.Edit.Value, Tr("Y 轴偏移"))
            keystrokeOsdOffsetUp := keystrokeOsdOffsetY < 0 ? -keystrokeOsdOffsetY : 0
            keystrokeOsdOffsetDown := keystrokeOsdOffsetY > 0 ? keystrokeOsdOffsetY : 0
            keystrokeOsdOffsetLeft := keystrokeOsdOffsetX < 0 ? -keystrokeOsdOffsetX : 0
            keystrokeOsdOffsetRight := keystrokeOsdOffsetX > 0 ? keystrokeOsdOffsetX : 0
            rawFont := RegExReplace(Trim(this.OsdFontSizeInput.Edit.Value), "(?i)\s*pt$")
            keystrokeOsdFontSize := this.ParseRangedInteger(rawFont, Tr("字体大小"), 8, 72)
            normBg := AppSettingsService.NormalizeColor(this.OsdBgColorInput.Edit.Value, "")
            if normBg == ""
                throw ValueError(Tr("背景色格式无效（支持 16 进制如 #2E3032 或 RGB 如 46,48,50）。"))
            normText := AppSettingsService.NormalizeColor(this.OsdTextColorInput.Edit.Value, "")
            if normText == ""
                throw ValueError(Tr("文字色格式无效（支持 16 进制如 #FFFFFF 或 RGB 如 255,255,255）。"))
            keystrokeOsdBgColor := normBg
            keystrokeOsdTextColor := normText
            keystrokeOsdDisplayTimeMs := this.ParseDisplayTimeMs(this.OsdDisplayTimeInput.Edit.Value)
        }
        aiAddress := this.Original.AIAddress
        aiKey := this.Original.AIKey
        aiModel := this.Original.AIModel
        aiTimeout := this.Original.AITimeoutS
        if this.TabBuilt[3] {
            aiAddress := this.AIAddressInput.Edit.Value
            aiKey := this.AIKeyInput.Edit.Value
            aiModel := this.AIModelInput.Edit.Value
            aiTimeout := this.ParseRangedInteger(this.AITimeoutInput.Edit.Value,
                Tr("请求超时（秒）"), 1, AIService.MaximumTimeoutS)
        }
        enableKeystrokeOsd := (IsObject(this.App)
            && this.App.HasOwnProp("Settings")
            && IsObject(this.App.Settings)
            && this.App.Settings.HasOwnProp("EnableKeystrokeOsd"))
                ? !!this.App.Settings.EnableKeystrokeOsd
                : (this.Original.HasOwnProp("EnableKeystrokeOsd")
                    ? !!this.Original.EnableKeystrokeOsd : false)
        return {
            UiLanguage: uiLanguage, UiFont: uiFont, Theme: theme,
            UiScalePercent: uiScalePercent,
            ShowAtStartup: showAtStartup,
            RunAsAdministrator: runAsAdministrator,
            CheckUpdatesOnStartup: checkUpdatesOnStartup,
            EnableKeystrokeOsd: enableKeystrokeOsd,
            CheckInterceptionOnStartup: checkInterceptionOnStartup,
            EscapeCancelsRecording: this.Original.EscapeCancelsRecording,
            EventBufferCapacity: this.Original.EventBufferCapacity,
            EventViewerAutoScroll: this.Original.EventViewerAutoScroll,
            KeystrokeOsdPosition: keystrokeOsdPosition,
            KeystrokeOsdOffsetX: keystrokeOsdOffsetX,
            KeystrokeOsdOffsetY: keystrokeOsdOffsetY,
            KeystrokeOsdOffsetUp: keystrokeOsdOffsetUp,
            KeystrokeOsdOffsetDown: keystrokeOsdOffsetDown,
            KeystrokeOsdOffsetLeft: keystrokeOsdOffsetLeft,
            KeystrokeOsdOffsetRight: keystrokeOsdOffsetRight,
            KeystrokeOsdFontSize: keystrokeOsdFontSize,
            KeystrokeOsdBgColor: keystrokeOsdBgColor,
            KeystrokeOsdTextColor: keystrokeOsdTextColor,
            KeystrokeOsdDisplayTimeMs: keystrokeOsdDisplayTimeMs,
            AIAddress: aiAddress, AIKey: aiKey, AIModel: aiModel,
            AITimeoutS: aiTimeout, AIPrompt: this.AIPromptDraft,
            AIOptimizePrompt: this.AIOptimizePromptDraft,
            AISystemPrompt: this.AISystemPromptDraft
        }
    }

    Save(*) {
        if this.Disposed
            return false
        this.SetValidationMessage("", "Error")
        try candidate := this.GetCandidate()
        catch as validationError {
            this.SetValidationMessage(validationError.Message, "Error")
            return false
        }
        if this.OwnerWindow.App.SaveSettings(candidate) {
            this.Dispose()
            return true
        }
        try this.SetValidationMessage(this.OwnerWindow.Status.Text, "Error")
        return false
    }

    CreateShortcuts(*) {
        if this.Disposed
            return false
        result := this.App.CreateApplicationShortcuts(this.Gui)
        if !result
            return false
        this.ShortcutButton.Visible := false
        this.ShortcutFeedback.Visible := this.ActiveTab == 2
        this.ShortcutFeedbackGeneration++
        generation := this.ShortcutFeedbackGeneration
        if this.ShortcutFeedbackTimer
            try SetTimer(this.ShortcutFeedbackTimer, 0)
        this.ShortcutFeedbackTimer := ObjBindMethod(this,
            "RestoreShortcutButton", generation)
        SetTimer(this.ShortcutFeedbackTimer, -3000)
        return true
    }

    RestoreShortcutButton(generation, *) {
        if this.Disposed || generation != this.ShortcutFeedbackGeneration
            return
        this.ShortcutFeedbackTimer := 0
        this.ShortcutFeedback.Visible := false
        this.ShortcutButton.Visible := this.ActiveTab == 2
    }

    ToggleStartupTask(*) {
        if this.Disposed
            return false
        result := this.App.ToggleStartupTask(this.Gui,
            this.RunAsAdministratorCheck.Value != 0)
        if !result
            return false
        this.RefreshStartupTaskStatus()
        return true
    }

    RefreshStartupTaskStatus() {
        if this.Disposed || !this.TabBuilt[2]
            return false
        state := this.App.GetStartupTaskState(
            this.RunAsAdministratorCheck.Value != 0)
        if !IsObject(state) || state.Status == "error" {
            this.StartupTaskButtonReady := false
            this.Interactions.SetTextNoErase(this.StartupTaskButton,
                Tr("不可用"))
            this.Interactions.SetButtonLucideIcon(this.StartupTaskButton,
                "triangle-alert.svg", 14, 6,
                UiThemeService.ButtonIconColor(
                    UiThemeService.Color("Warning")))
            this.Interactions.SetButtonAppearance(this.StartupTaskButton,
                UiThemeService.Color("Toolbar"),
                UiThemeService.Color("ToolbarText"), false)
            this.StartupTaskButton.Visible := this.ActiveTab == 2
            return false
        }
        if state.Status == "missing" {
            buttonText := Tr("开启")
            iconName := "play.svg"
        } else if state.Status == "owned" {
            buttonText := Tr("关闭")
            iconName := "power.svg"
        } else if state.Status == "switch" {
            buttonText := Tr("切换")
            iconName := "repeat-2.svg"
        } else {
            buttonText := Tr("冲突")
            iconName := "triangle-alert.svg"
        }
        this.Interactions.SetTextNoErase(this.StartupTaskButton, buttonText)
        lightIconColor := state.Status == "missing"
            ? UiThemeService.Color("StatusEnabledIcon")
            : (state.Status == "owned" ? UiThemeService.Color("Danger")
                : (state.Status == "switch"
                    ? UiThemeService.Color("RulesEventIcon")
                    : UiThemeService.Color("Warning")))
        this.Interactions.SetButtonLucideIcon(this.StartupTaskButton,
            iconName, 14, 6,
            UiThemeService.ButtonIconColor(lightIconColor))
        this.StartupTaskButtonReady := true
        this.Interactions.SetButtonAppearance(this.StartupTaskButton,
            UiThemeService.Color("Toolbar"),
            UiThemeService.Color("ToolbarText"), true)
        ; Updating text/icon can cause a hidden owner-drawn control to repaint.
        ; Reassert page visibility after the startup-task refresh.
        this.StartupTaskButton.Visible := this.ActiveTab == 2
        return true
    }


    RequestClose(*) {
        this.Dispose()
    }

    Activate() {
        if this.Disposed
            return
        return ActivatePreparedWindow(this.Gui)
    }

    Dispose(activateOwner := true) {
        if this.Disposed
            return
        this.Disposed := true
        cleanup := CleanupCollector("设置窗口")
        if this.ShortcutFeedbackTimer {
            cleanup.Run("停止快捷方式反馈计时器",
                () => SetTimer(this.ShortcutFeedbackTimer, 0))
            this.ShortcutFeedbackTimer := 0
        }
        if this.AIConnectionRequestId && IsObject(this.App.AIService) {
            requestId := this.AIConnectionRequestId
            this.AIConnectionRequestId := 0
            cleanup.Run("取消 AI 连接测试",
                () => this.App.AIService.Cancel(requestId))
        }
        if this.FontDropDownCommandRegistered {
            if cleanup.Run("注销字体下拉框消息", () =>
                    OnMessage(Win32.WM_COMMAND,
                        this.FontDropDownCommandHandler, 0))
                this.FontDropDownCommandRegistered := false
        }
        for dropDownName in ["LanguageDropDown", "FontDropDown",
                "ThemeDropDown", "ScaleDropDown",
                "OsdColorPresetDropDown"] {
            if this.HasOwnProp(dropDownName) && this.%dropDownName% {
                dropDown := this.%dropDownName%
                cleanup.Run("注销下拉框主题",
                    UnregisterDarkComboBoxTheme.Bind(dropDown.Hwnd))
            }
        }
        closeContext := ""
        if this.OwnerLease {
            try {
                closeContext := WindowHierarchy.Release(this.OwnerLease)
                this.OwnerLease := ""
            } catch as ownerError {
                cleanup.Failures.Push("释放父窗口关系：" ownerError.Message)
            }
        }
        if IsObject(this.Interactions)
                && cleanup.Run("释放交互服务",
                    () => this.Interactions.Dispose())
            this.Interactions := ""
        if IsObject(this.Gui)
                && cleanup.Run("销毁窗口", () => this.Gui.Destroy())
            this.Gui := ""
        if cleanup.Run("释放窗口图标",
                () => ReleaseApplicationWindowIcons(this.IconHandles))
            this.IconHandles := []
        this.TabButtons := []
        this.TabButtonPages := []
        this.TabControls := []
        this.TabBuilt := []
        this.SelectableTextControls := []
        this.ShortcutLabel := ""
        this.ShortcutButton := ""
        this.ShortcutFeedback := ""
        this.StartupTaskLabel := ""
        this.StartupTaskButton := ""
        this.RunAsAdministratorCheck := ""
        this.CheckUpdatesOnStartupCheck := ""
        this.ShowAtStartupCheck := ""
        this.EscapeCancelCheck := ""
        this.OsdPositionPresetLabel := ""
        this.OsdPositionDropDown := ""
        this.OsdOffsetHeaderLabel := ""
        this.OsdOffsetUpLabel := ""
        this.OsdOffsetUpInput := ""
        this.OsdOffsetDownLabel := ""
        this.OsdOffsetDownInput := ""
        this.OsdOffsetLeftLabel := ""
        this.OsdOffsetLeftInput := ""
        this.OsdOffsetRightLabel := ""
        this.OsdOffsetRightInput := ""
        this.OsdFontSizeLabel := ""
        this.OsdFontSizeInput := ""
        this.OsdColorPresetLabel := ""
        this.OsdColorPresetDropDown := ""
        this.OsdBgColorLabel := ""
        this.OsdBgColorInput := ""
        this.OsdTextColorLabel := ""
        this.OsdTextColorInput := ""
        this.OsdDisplayTimeLabel := ""
        this.OsdDisplayTimeInput := ""
        this.OsdPreviewButton := ""
        this.LanguageIcon := ""
        this.FontIcon := ""
        this.ThemeIcon := ""
        if !this.FontDropDownCommandRegistered
            this.FontDropDownCommandHandler := ""
        cleanup.Run("通知父窗口",
            () => this.OwnerWindow.OnSettingsClosed(this))
        if activateOwner
            cleanup.Run("恢复父窗口", () =>
                WindowHierarchy.CompleteClose(closeContext))
        cleanup.Complete()
        return true
    }

    class OsdStepperControl {
        __New(settingsWindow, pageIndex, x, y, width, initialValue, onValueChange, minVal := -200, maxVal := 200) {
            this.SettingsWindow := settingsWindow
            this.OnValueChange := onValueChange
            this.MinVal := minVal
            this.MaxVal := maxVal
            this.Value := Integer(initialValue)
            this.Updating := false

            colors := UiThemeService.GetPalette()
            isDark := UiThemeService.IsDark()
            h := 26
            btnW := 24
            padX := 6

            ; 1. Outer container background
            this.Background := settingsWindow.Gui.Add("Text", "x" x " y" y " w" width " h" h " +0x04000000 +Disabled Background" colors.Input)
            settingsWindow.AddTabControl(pageIndex, this.Background)
            borderColor := isDark ? "3A414E" : "CBD5E1"
            settingsWindow.Interactions.RegisterContainerSurface(this.Background, colors.Input, borderColor, 1, 13)

            ; 2. Minus button
            this.BtnMinus := settingsWindow.Gui.Add("Text", "x" (x + 2) " y" (y + 2) " w" btnW " h" (h - 4) " Center 0x200 Background" colors.Input " c" colors.Text, "—")
            this.BtnMinus.SetFont("s10 bold")
            settingsWindow.AddTabControl(pageIndex, this.BtnMinus)
            settingsWindow.Interactions.RegisterButton(this.BtnMinus, colors.Input, ObjBindMethod(this, "OnMinusClick"))
            settingsWindow.Interactions.SetButtonTextLayout(this.BtnMinus, "center", 0, 10)

            ; 3. Plus button
            this.BtnPlus := settingsWindow.Gui.Add("Text", "x" (x + width - btnW - 2) " y" (y + 2) " w" btnW " h" (h - 4) " Center 0x200 Background" colors.Input " c" colors.Text, "+")
            this.BtnPlus.SetFont("s10 bold")
            settingsWindow.AddTabControl(pageIndex, this.BtnPlus)
            settingsWindow.Interactions.RegisterButton(this.BtnPlus, colors.Input, ObjBindMethod(this, "OnPlusClick"))
            settingsWindow.Interactions.SetButtonTextLayout(this.BtnPlus, "center", 0, 10)

            ; 4. Center Edit
            editX := x + btnW + padX
            editW := width - (btnW + padX) * 2
            editH := 18
            editY := y + Floor((h - editH) / 2) - 2
            this.Edit := settingsWindow.Gui.Add("Edit", "x" editX " y" editY " w" editW " h" editH " Center Background" colors.Input " c" colors.Text " -Border -E0x200", String(this.Value))
            settingsWindow.AddTabControl(pageIndex, this.Edit)
            ApplyDarkControl(this.Edit.Hwnd)
            settingsWindow.Interactions.RegisterTextInput(this.Edit, this.Background)
            this.Edit.OnEvent("Change", ObjBindMethod(this, "OnEditChange"))
            this.Edit.OnEvent("LoseFocus", ObjBindMethod(this, "OnEditLoseFocus"))

            ; 5. Track bar
            trackX := x + btnW + 4
            trackW := width - (btnW + 4) * 2
            trackY := y + h - 5
            trackBgColor := isDark ? "3A414E" : "CBD5E1"
            trackFillColor := isDark ? "3B82F6" : "0F6CBD"

            this.TrackBg := settingsWindow.Gui.Add("Text", "x" trackX " y" trackY " w" trackW " h2 Background" trackBgColor)
            settingsWindow.AddTabControl(pageIndex, this.TrackBg)

            this.TrackFill := settingsWindow.Gui.Add("Text", "x" trackX " y" trackY " w1 h2 Background" trackFillColor)
            settingsWindow.AddTabControl(pageIndex, this.TrackFill)

            this.TrackX := trackX
            this.TrackY := trackY
            this.TrackW := trackW

            this.UpdateTrack()
        }

        OnMinusClick(*) {
            step := GetKeyState("Shift", "P") ? 5 : 1
            this.SetValue(this.Value - step)
        }

        OnPlusClick(*) {
            step := GetKeyState("Shift", "P") ? 5 : 1
            this.SetValue(this.Value + step)
        }

        SetValue(val) {
            val := Max(-1000, Min(Integer(val), 1000))
            this.Value := val
            this.Updating := true
            try this.Edit.Value := String(val)
            finally this.Updating := false
            this.UpdateTrack()
            if IsObject(this.OnValueChange)
                this.OnValueChange(val)
        }

        OnEditChange(*) {
            if this.Updating
                return
            text := Trim(this.Edit.Value)
            if text == "" || text == "-" || text == "+"
                return
            if RegExMatch(text, "^[+-]?\d+$") {
                val := Integer(text)
                this.Value := Max(-1000, Min(val, 1000))
                this.UpdateTrack()
                if IsObject(this.OnValueChange)
                    this.OnValueChange(this.Value)
            }
        }

        OnEditLoseFocus(*) {
            text := Trim(this.Edit.Value)
            if !RegExMatch(text, "^[+-]?\d+$")
                this.Edit.Value := String(this.Value)
        }

        UpdateTrack() {
            val := this.Value
            minVal := this.MinVal
            maxVal := this.MaxVal
            clamped := Max(minVal, Min(val, maxVal))
            ratio := (clamped - minVal) / (maxVal - minVal)
            fillW := Max(1, Round(this.TrackW * ratio))
            UiScaleService.MoveControl(this.TrackFill, this.TrackX, this.TrackY, fillW, 2)
        }

        Move(x, y, width, h := 26) {
            btnW := 24
            padX := 6
            UiScaleService.MoveControl(this.Background, x, y, width, h)
            UiScaleService.MoveControl(this.BtnMinus, x + 2, y + 2, btnW, h - 4)
            UiScaleService.MoveControl(this.BtnPlus, x + width - btnW - 2, y + 2, btnW, h - 4)

            editX := x + btnW + padX
            editW := width - (btnW + padX) * 2
            editH := 18
            editY := y + Floor((h - editH) / 2) - 1
            UiScaleService.MoveControl(this.Edit, editX, editY, editW, editH)

            trackX := x + btnW + 4
            trackW := width - (btnW + 4) * 2
            trackY := y + h - 5
            this.TrackX := trackX
            this.TrackY := trackY
            this.TrackW := trackW

            UiScaleService.MoveControl(this.TrackBg, trackX, trackY, trackW, 2)
            this.UpdateTrack()
        }

        ApplyAppearance(colors, fontName) {
            isDark := UiThemeService.IsDark()
            borderColor := isDark ? "3A414E" : "CBD5E1"
            trackBgColor := isDark ? "3A414E" : "CBD5E1"
            trackFillColor := isDark ? "3B82F6" : "0F6CBD"
            this.Background.Opt("Background" colors.Input)
            this.SettingsWindow.Interactions.SetContainerAppearance(
                this.Background, colors.Input, borderColor)
            this.SettingsWindow.Interactions.SetButtonAppearance(
                this.BtnMinus, colors.Input, colors.Text, true)
            this.SettingsWindow.Interactions.SetButtonAppearance(
                this.BtnPlus, colors.Input, colors.Text, true)
            this.BtnMinus.SetFont("s10 bold", fontName)
            this.BtnPlus.SetFont("s10 bold", fontName)
            this.Edit.Opt("Background" colors.Input " c" colors.Text)
            this.Edit.SetFont("c" colors.Text, fontName)
            ApplyDarkControl(this.Edit.Hwnd)
            this.TrackBg.Opt("Background" trackBgColor)
            this.TrackFill.Opt("Background" trackFillColor)
        }
    }
}

class AIPromptsEditor {
    static WindowWidth := 620
    static WindowHeight := 440

    __New(ownerWindow, generatePrompt, optimizePrompt, systemPrompt) {
        this.OwnerWindow := ownerWindow
        this.GeneratePrompt := String(generatePrompt)
        this.OptimizePrompt := String(optimizePrompt)
        this.SystemPrompt := String(systemPrompt)
        this.ActivePromptTab := 0
        this.PromptTabButtons := []
        this.Accepted := false
        this.Disposed := false
        this.OwnerLease := ""
        this.IconHandles := []
        this.Gui := ""
        this.Interactions := ""
        try this.Build()
        catch as buildError {
            try this.Dispose(false)
            throw buildError
        }
    }

    Build() {
        colors := UiThemeService.GetPalette()
        this.Gui := Gui("+Owner" this.OwnerWindow.Gui.Hwnd
            " +OwnDialogs -MinimizeBox -MaximizeBox", Tr("AI 提示词"))
        this.IconHandles := ApplyApplicationWindowIcon(this.Gui.Hwnd)
        this.OwnerLease := WindowHierarchy.Acquire(this.OwnerWindow.Gui,
            this.Gui.Hwnd)
        if !this.OwnerLease
            throw Error("无法建立 AI 提示词窗口层级。")
        this.Gui.BackColor := colors.Window
        this.Gui.MarginX := 0
        this.Gui.MarginY := 0
        this.Gui.SetFont("s11 c" colors.Text,
            LocalizationService.GetUiFontName())
        this.Interactions := MappingUiInteractions(this.Gui, colors.Window,
            this.OwnerWindow.App.SvgRenderer)

        tabLabels := [Tr("生成"), Tr("优化"), Tr("系统说明")]
        tabWidth := 160
        tabGap := 8
        tabGroupWidth := tabWidth * tabLabels.Length
            + tabGap * (tabLabels.Length - 1)
        tabX := Floor((AIPromptsEditor.WindowWidth - tabGroupWidth) / 2)
        tabColor := UiThemeService.Color("Tab")
        tabTextColor := UiThemeService.Color("TabText")
        for index, label in tabLabels {
            tabButton := this.Gui.Add("Text", "x" tabX " y14 w" tabWidth
                " h30 Center 0x200 Background" tabColor " c"
                    tabTextColor, label)
            tabButton.SetFont("s10 bold",
                LocalizationService.GetLanguageSystemUiFontName())
            if !this.Interactions.RegisterButton(tabButton, tabColor,
                    ObjBindMethod(this, "SwitchPromptTab", index), "", "",
                    false, tabTextColor)
                throw Error("无法注册 AI 提示词标签交互。")
            this.PromptTabButtons.Push(tabButton)
            tabX += tabWidth + tabGap
        }
        this.GenerateEdit := this.Gui.Add("Edit",
            "x16 y56 w588 h316 Multi WantTab Wrap VScroll -HScroll"
                . " -TabStop"
                . " -Border -E0x200 Background"
                . colors.Input " c" colors.Text,
            this.GeneratePrompt)
        this.OptimizeEdit := this.Gui.Add("Edit",
            "x16 y56 w588 h316 Multi WantTab Wrap VScroll -HScroll"
                . " -TabStop -Border -E0x200 Background"
                . colors.Input " c" colors.Text,
            this.OptimizePrompt)
        this.SystemEdit := this.Gui.Add("Edit",
            "x16 y56 w588 h316 Multi WantTab Wrap VScroll -HScroll"
                . " -TabStop -Border -E0x200 Background"
                . colors.Input " c" colors.Text,
            this.SystemPrompt)
        for editControl in [this.GenerateEdit, this.OptimizeEdit,
                this.SystemEdit] {
            SetEditMargins(editControl.Hwnd, 10, 10)
            SendMessage(0x00C5, 0, 0, ,
                editControl.Hwnd) ; EM_SETLIMITTEXT: native maximum
            SendMessage(Win32.EM_SETSEL, 0, 0, , editControl.Hwnd)
            ApplyDarkControl(editControl.Hwnd)
            if !this.Interactions.RegisterTextInput(editControl)
                throw Error("无法注册 AI 提示词输入区交互。")
        }

        this.Status := this.Gui.Add("Text",
            "x132 y395 w288 h24 BackgroundTrans c" colors.Error, "")
        this.ResetButton := this.AddButton(16, 388, 104, Tr("恢复默认"),
            colors.Toolbar, colors.ToolbarText,
            ObjBindMethod(this, "ResetToDefault"))
        this.SaveButton := this.AddButton(432, 388, 80, Tr("保存"),
            colors.Save, colors.ButtonText, ObjBindMethod(this, "Save"))
        this.CancelButton := this.AddButton(524, 388, 80, Tr("取消"),
            colors.Toolbar, colors.ToolbarText,
            ObjBindMethod(this, "Cancel"))
        this.Interactions.SetButtonLucideIcon(this.ResetButton,
            "repeat-2.svg", 14, 6,
            UiThemeService.ButtonIconColor(colors.DisplayIcon))
        this.Gui.OnEvent("Close", ObjBindMethod(this, "Cancel"))
        this.Gui.OnEvent("Escape", ObjBindMethod(this, "Cancel"))
        this.SwitchPromptTab(1)
    }

    AddButton(x, y, width, text, color, textColor, callback) {
        button := this.Gui.Add("Text", "x" x " y" y " w" width
            " h32 Center 0x200 Background" color " c" textColor, text)
        button.SetFont("s10 bold",
            LocalizationService.GetLanguageSystemUiFontName())
        if !this.Interactions.RegisterButton(button, color, callback,
                "", "", false, textColor)
            button.OnEvent("Click", callback)
        return button
    }

    Show() {
        if this.Disposed
            return {Accepted: false, GeneratePrompt: this.GeneratePrompt,
                OptimizePrompt: this.OptimizePrompt,
                SystemPrompt: this.SystemPrompt}
        hwnd := this.Gui.Hwnd
        shown := ShowPreparedWindow(this.Gui, "Center w" AIPromptsEditor.WindowWidth
            " h" AIPromptsEditor.WindowHeight,
            ObjBindMethod(this, "ApplyNativeThemes"))
        if shown
            this.ReleaseEditorFocus()
        WinWaitClose("ahk_id " hwnd)
        return {Accepted: this.Accepted, GeneratePrompt: this.GeneratePrompt,
            OptimizePrompt: this.OptimizePrompt,
            SystemPrompt: this.SystemPrompt}
    }

    ApplyNativeThemes(*) {
        ApplyDarkWindow(this.Gui.Hwnd)
        ApplyDarkControl(this.GenerateEdit.Hwnd)
        ApplyDarkControl(this.OptimizeEdit.Hwnd)
        ApplyDarkControl(this.SystemEdit.Hwnd)
        return true
    }

    ReleaseEditorFocus() {
        DllCall("user32\SetFocus", "Ptr",
            this.PromptTabButtons[this.ActivePromptTab].Hwnd, "Ptr")
        return true
    }

    SwitchPromptTab(index, *) {
        if this.Disposed || index < 1 || index > 3
            return false
        hwnd := this.Gui.Hwnd
        stabilize := DllCall("user32\IsWindowVisible", "Ptr", hwnd, "Int")
        if stabilize
            BeginStableWindowUpdate(hwnd)
        try {
            this.GenerateEdit.Visible := index == 1
            this.OptimizeEdit.Visible := index == 2
            this.SystemEdit.Visible := index == 3
            for buttonIndex, button in this.PromptTabButtons {
                active := buttonIndex == index
                this.Interactions.SetButtonAppearance(button,
                    UiThemeService.Color(active ? "TabActive" : "Tab"),
                    UiThemeService.Color(active
                        ? "TabActiveText" : "TabText"), true)
            }
            this.ActivePromptTab := index
            this.Status.Text := ""
        } finally {
            if stabilize
                EndStableWindowUpdate(hwnd)
        }
        return true
    }

    ResetToDefault(*) {
        if this.Disposed
            return false
        switch this.ActivePromptTab {
            case 1: this.GenerateEdit.Value := AIService.DefaultGeneratePrompt
            case 2: this.OptimizeEdit.Value := AIService.DefaultOptimizePrompt
            case 3: this.SystemEdit.Value := AIService.DefaultSystemPrompt
        }
        this.Status.Text := ""
        return true
    }

    Save(*) {
        if this.Disposed
            return false
        generatePrompt := Trim(this.GenerateEdit.Value)
        optimizePrompt := Trim(this.OptimizeEdit.Value)
        systemPrompt := Trim(this.SystemEdit.Value)
        if generatePrompt == "" {
            this.SwitchPromptTab(1)
            this.Status.Text := Tr("生成提示词不能为空。")
            return false
        }
        if optimizePrompt == "" {
            this.SwitchPromptTab(2)
            this.Status.Text := Tr("优化提示词不能为空。")
            return false
        }
        if systemPrompt == "" {
            this.SwitchPromptTab(3)
            this.Status.Text := Tr("系统说明不能为空。")
            return false
        }
        this.GeneratePrompt := generatePrompt
        this.OptimizePrompt := optimizePrompt
        this.SystemPrompt := systemPrompt
        this.Accepted := true
        this.Dispose()
        return true
    }

    Cancel(*) {
        this.Accepted := false
        this.Dispose()
        return true
    }

    Dispose(activateOwner := true) {
        if this.Disposed
            return
        this.Disposed := true
        cleanup := CleanupCollector("AI 提示词窗口")
        closeContext := ""
        if this.OwnerLease {
            try {
                closeContext := WindowHierarchy.Release(this.OwnerLease)
                this.OwnerLease := ""
            } catch as ownerError {
                cleanup.Failures.Push("释放父窗口关系：" ownerError.Message)
            }
        }
        if IsObject(this.Interactions)
                && cleanup.Run("释放交互服务",
                    () => this.Interactions.Dispose())
            this.Interactions := ""
        if IsObject(this.Gui)
                && cleanup.Run("销毁窗口", () => this.Gui.Destroy())
            this.Gui := ""
        if cleanup.Run("释放窗口图标",
                () => ReleaseApplicationWindowIcons(this.IconHandles))
            this.IconHandles := []
        if activateOwner
            cleanup.Run("恢复父窗口", () =>
                WindowHierarchy.CompleteClose(closeContext))
        cleanup.Complete()
        return true
    }
}
