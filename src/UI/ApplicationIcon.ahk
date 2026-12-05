GetApplicationRootFilePath(relativePath) {
    relativePath := LTrim(String(relativePath), "\/")
    packagedPath := A_ScriptDir "\" relativePath
    if FileExist(packagedPath)
        return packagedPath
    SplitPath(A_LineFile, , &moduleDirectory)
    return moduleDirectory "\..\..\" relativePath
}

GetApplicationAssetPath(relativePath) {
    return GetApplicationRootFilePath("assets\" relativePath)
}

GetCanonicalPath(filePath) {
    try {
        Loop Files String(filePath), "F"
            return A_LoopFileFullPath
    }
    return String(filePath)
}

GetApplicationIconPath() {
    return GetApplicationAssetPath("app\key-mouse-remapper-assistant.ico")
}

GetApplicationUserModelId() {
    ; 不包含语言、版本或进程号，确保任务栏固定项和窗口分组跨升级稳定。
    return SystemIntegrationService.ApplicationUserModelId
}

ConfigureApplicationShellIdentity() {
    try result := DllCall(
        "shell32\SetCurrentProcessExplicitAppUserModelID",
        "WStr", GetApplicationUserModelId(), "Int")
    catch
        return false
    return result >= 0
}

GetApplicationIconMetrics() {
    smallSize := DllCall("user32\GetSystemMetrics", "Int", 49, "Int")
    largeSize := DllCall("user32\GetSystemMetrics", "Int", 11, "Int")
    return {
        Small: Max(16, smallSize),
        Large: Max(32, largeSize)
    }
}

GetOrLoadMasterApplicationIcons() {
    static masterIcons := Map()
    iconPath := GetApplicationIconPath()
    if !FileExist(iconPath)
        return {Small: 0, Large: 0}
    metrics := GetApplicationIconMetrics()
    result := {Small: 0, Large: 0}
    for iconSpec in [{Prop: "Small", Size: metrics.Small},
            {Prop: "Large", Size: metrics.Large}] {
        cacheKey := iconPath "|" iconSpec.Size
        masterHandle := masterIcons.Has(cacheKey) ? masterIcons[cacheKey] : 0
        if !masterHandle {
            imageType := 0
            try masterHandle := LoadPicture(iconPath,
                "Icon1 w" iconSpec.Size " h" iconSpec.Size, &imageType)
            catch
                masterHandle := 0
            if masterHandle
                masterIcons[cacheKey] := masterHandle
        }
        result.%iconSpec.Prop% := masterHandle
    }
    return result
}

WarmUpApplicationWindowIcons() {
    masters := GetOrLoadMasterApplicationIcons()
    return !!(masters.Small || masters.Large)
}

ApplyApplicationWindowIcon(hwnd) {
    if !hwnd
        return []
    masters := GetOrLoadMasterApplicationIcons()
    handles := []
    for iconSpec in [{Slot: 0, Master: masters.Small},
            {Slot: 1, Master: masters.Large}] {
        iconHandle := iconSpec.Master
            ? DllCall("user32\CopyIcon", "Ptr", iconSpec.Master, "Ptr") : 0
        if !iconHandle
            continue
        SendMessage(0x0080, iconSpec.Slot, iconHandle, , hwnd) ; WM_SETICON
        handles.Push(iconHandle)
    }
    return handles
}

ReleaseApplicationWindowIcons(handles) {
    if !IsObject(handles)
        return true
    failures := []
    initialHandleCount := handles.Length
    Loop initialHandleCount {
        index := initialHandleCount - A_Index + 1
        iconHandle := handles[index]
        if !iconHandle {
            handles.RemoveAt(index)
            continue
        }
        try {
            if DllCall("user32\DestroyIcon", "Ptr", iconHandle, "Int")
                handles.RemoveAt(index)
            else
                failures.Push("Win32 " A_LastError)
        } catch as iconError
            failures.Push(iconError.Message)
    }
    if failures.Length {
        message := ""
        for failure in failures
            message .= (message == "" ? "" : "；") failure
        throw Error("无法释放窗口图标：" message)
    }
    return true
}
