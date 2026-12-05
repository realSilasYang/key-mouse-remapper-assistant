#Requires AutoHotkey v2.0 64-bit
#SingleInstance Off
#Warn All, StdOut

#Include ..\..\src\UI\UiScaleService.ahk

try {
    UiScaleAssert(UiScaleService.NormalizePercent(125) == 125,
        "A supported interface scale was rejected.")
    UiScaleAssert(UiScaleService.NormalizePercent("150%") == 150,
        "A percentage-form interface scale was rejected.")
    for invalidValue in [0, 99, 120, 201, "invalid", ""]
        UiScaleAssert(UiScaleService.NormalizePercent(invalidValue) == 100,
            "An unsupported interface scale did not use the safe default.")

    UiScaleService.Configure(125)
    UiScaleAssert(UiScaleService.GetPercent() == 125
            && UiScaleService.Scale(80) == 100
            && UiScaleService.ToDesign(100) == 80,
        "Interface scale geometry conversion is inconsistent.")
    scaledOptions := UiScaleService.ScaleShowOptions(
        "Center x120 y80 w640 h480 NoActivate")
    UiScaleAssert(InStr(scaledOptions, "x120")
            && InStr(scaledOptions, "y80")
            && InStr(scaledOptions, "w800")
            && InStr(scaledOptions, "h600"),
        "Window sizing scaled screen coordinates or missed dimensions.")

    scaleGui := Gui()
    scaleGui.SetFont("s10", "Segoe UI")
    scaleText := scaleGui.Add("Text", "x10 y10 w120 h24", "Scale probe")
    try {
        UiScaleService.Configure(100)
        baseHeight := UiScaleReadFontHeight(scaleText.Hwnd)
        UiScaleAssert(baseHeight != 0, "Could not read base control font height.")
        UiScaleService.Configure(125)
        UiScaleService.PrepareGui(scaleGui)
        height125 := UiScaleReadFontHeight(scaleText.Hwnd)
        UiScaleAssert(height125 == Round(baseHeight * 1.25),
            "PrepareGui did not apply 125% font scaling.")
        UiScaleService.Configure(150)
        UiScaleService.RefreshGuiFonts(scaleGui)
        height150 := UiScaleReadFontHeight(scaleText.Hwnd)
        UiScaleAssert(height150 == Round(baseHeight * 1.5),
            "RefreshGuiFonts did not rescale from base font at 150%.")
        UiScaleService.Configure(100)
        UiScaleService.RefreshGuiFonts(scaleGui)
        heightRestored := UiScaleReadFontHeight(scaleText.Hwnd)
        UiScaleAssert(heightRestored == baseHeight,
            "RefreshGuiFonts at 100% did not restore the unscaled base font.")
    } finally {
        scaleGui.Destroy()
    }
    FileAppend("PASS interface scale service`n", "*")
} catch as testError {
    FileAppend(testError.Message "`n" testError.Stack "`n", "**")
    ExitApp(1)
} finally {
    UiScaleService.Configure(100)
}
ExitApp(0)

UiScaleAssert(condition, message) {
    if !condition
        throw Error(message)
}

UiScaleReadFontHeight(hwnd) {
    fontHandle := SendMessage(0x0031, 0, 0, , hwnd)
    if !fontHandle
        return 0
    logFont := Buffer(92, 0)
    if DllCall("gdi32\GetObjectW", "Ptr", fontHandle, "Int", logFont.Size,
            "Ptr", logFont.Ptr, "Int") <= 0
        return 0
    return NumGet(logFont, 0, "Int")
}
