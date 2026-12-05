; resvg 动态库的 SVG 位图渲染边界。
; 负责锁定 DLL 的加载、Unicode 路径读取、目标尺寸渲染和返回位图所有权；
; 初始化失败可由调用方回退到 Shell 图标路径，关闭后不允许再次使用已释放接口。

class SvgRenderLibrary {
    static MaximumInputBytes := 16 * 1024 * 1024
    static MaximumRenderSize := 2048
    static MaximumCacheEntries := 128
    static MaximumCacheBytes := 32 * 1024 * 1024

    __New(libraryPath) {
        this.LibraryPath := libraryPath
        this.ModuleHandle := 0
        this.Options := 0
        this.FontsLoaded := false
        this.Functions := Map()
        this.LoadAttempted := false
        this.Rendering := false
        this.RenderCache := Map()
        this.RenderCache.CaseSense := "Off"
        this.CanonicalPathCache := Map()
        this.CanonicalPathCache.CaseSense := "Off"
        this.RenderCacheBytes := 0
        this.RenderCacheClock := 0
    }

    EnsureLoaded() {
        if this.ModuleHandle && this.Options
            return true
        if this.LoadAttempted
            return false
        this.LoadAttempted := true
        if !FileExist(this.LibraryPath) || DirExist(this.LibraryPath)
            return false

        moduleHandle := DllCall("kernel32\LoadLibraryExW",
            "WStr", this.LibraryPath, "Ptr", 0, "UInt", 0x00000900, "Ptr")
        if !moduleHandle
            moduleHandle := DllCall("kernel32\LoadLibraryW",
                "WStr", this.LibraryPath, "Ptr")
        if !moduleHandle
            return false

        requiredExports := [
            "resvg_options_create",
            "resvg_options_set_resources_dir",
            "resvg_options_set_dpi",
            "resvg_options_load_system_fonts",
            "resvg_options_destroy",
            "resvg_parse_tree_from_data",
            "resvg_is_image_empty",
            "resvg_get_image_size",
            "resvg_render",
            "resvg_tree_destroy"
        ]
        resolvedFunctions := Map()
        for exportName in requiredExports {
            functionAddress := DllCall("kernel32\GetProcAddress",
                "Ptr", moduleHandle, "AStr", exportName, "Ptr")
            if !functionAddress {
                DllCall("kernel32\FreeLibrary", "Ptr", moduleHandle)
                return false
            }
            resolvedFunctions[exportName] := functionAddress
        }

        options := DllCall(resolvedFunctions["resvg_options_create"], "Ptr")
        if !options {
            DllCall("kernel32\FreeLibrary", "Ptr", moduleHandle)
            return false
        }

        this.ModuleHandle := moduleHandle
        this.Options := options
        this.FontsLoaded := false
        this.Functions := resolvedFunctions
        return true
    }

    EnsureSystemFontsLoaded(svgData) {
        if this.FontsLoaded || !this.Options
                || !this.Functions.Has("resvg_options_load_system_fonts")
            return true
        try svgText := StrGet(svgData, svgData.Size, "UTF-8")
        catch
            svgText := ""
        if !InStr(svgText, "<text") && !InStr(svgText, "<tspan")
            return true
        try DllCall(this.Functions["resvg_options_load_system_fonts"],
            "Ptr", this.Options)
        this.FontsLoaded := true
        return true
    }

    RenderFile(filePath, dpi, renderSize) {
        try sourceSize := FileGetSize(filePath)
        catch
            return 0
        if sourceSize <= 0 || sourceSize > SvgRenderLibrary.MaximumInputBytes
            return 0
        try renderSize := Integer(renderSize)
        catch
            return 0
        renderSize := Max(1, Min(SvgRenderLibrary.MaximumRenderSize,
            renderSize))
        try dpi := Float(dpi)
        catch
            dpi := 96.0
        dpi := Max(24.0, Min(960.0, dpi))
        try modifiedTime := FileGetTime(filePath, "M")
        catch
            modifiedTime := ""
        cacheKey := this.BuildRenderCacheKey(filePath, sourceSize,
            modifiedTime, dpi, renderSize)
        cachedSnapshot := this.GetCachedSnapshot(cacheKey)
        if cachedSnapshot
            return cachedSnapshot
        if this.Rendering
            return 0

        previousCritical := A_IsCritical
        Critical("On")
        this.Rendering := true
        renderTree := 0
        try {
            if !this.EnsureLoaded()
                return 0
            try svgData := FileRead(filePath, "RAW")
            catch
                return 0
            if !this.IsValidSourceBuffer(svgData, sourceSize)
                return 0
            this.EnsureSystemFontsLoaded(svgData)

            SplitPath(filePath, , &resourceDirectory)
            resourceDirectoryUtf8 := this.EncodeUtf8(resourceDirectory)
            DllCall(this.Functions["resvg_options_set_resources_dir"],
                "Ptr", this.Options, "Ptr", resourceDirectoryUtf8.Ptr)
            DllCall(this.Functions["resvg_options_set_dpi"],
                "Ptr", this.Options, "Float", dpi)
            parseResult := DllCall(
                this.Functions["resvg_parse_tree_from_data"],
                "Ptr", svgData.Ptr, "UPtr", svgData.Size,
                "Ptr", this.Options, "Ptr*", &renderTree, "Int")
            if parseResult != 0 || !renderTree
                return 0
            if DllCall(this.Functions["resvg_is_image_empty"],
                "Ptr", renderTree, "Char")
                return 0

            packedSize := DllCall(this.Functions["resvg_get_image_size"],
                "Ptr", renderTree, "Int64")
            sizeBytes := Buffer(8, 0)
            NumPut("Int64", packedSize, sizeBytes, 0)
            sourceWidth := NumGet(sizeBytes, 0, "Float")
            sourceHeight := NumGet(sizeBytes, 4, "Float")
            if sourceWidth <= 0 || sourceHeight <= 0
                || sourceWidth > 1000000 || sourceHeight > 1000000
                return 0

            aspectRatio := sourceWidth / sourceHeight
            if aspectRatio >= 1 {
                outputWidth := renderSize
                outputHeight := Max(1, Round(renderSize / aspectRatio))
            } else {
                outputHeight := renderSize
                outputWidth := Max(1, Round(renderSize * aspectRatio))
            }
            scale := Min(outputWidth / sourceWidth,
                outputHeight / sourceHeight)
            translateX := (outputWidth - sourceWidth * scale) / 2
            translateY := (outputHeight - sourceHeight * scale) / 2
            transform := Buffer(24, 0)
            NumPut("Float", scale, transform, 0)
            NumPut("Float", 0.0, transform, 4)
            NumPut("Float", 0.0, transform, 8)
            NumPut("Float", scale, transform, 12)
            NumPut("Float", translateX, transform, 16)
            NumPut("Float", translateY, transform, 20)
            pixels := Buffer(outputWidth * outputHeight * 4, 0)
            ; Windows x64 ABI 对 24 字节的按值结构参数传入指向调用方副本的
            ; 指针；AHK 的 Ptr 参数与 resvg_transform 在此 ABI 下完全对应。
            DllCall(this.Functions["resvg_render"],
                "Ptr", renderTree, "Ptr", transform.Ptr,
                "UInt", outputWidth, "UInt", outputHeight,
                "Ptr", pixels.Ptr)

            visiblePixels := 0
            pixelsPtr := pixels.Ptr
            Loop outputWidth * outputHeight {
                pixelOffset := (A_Index - 1) * 4
                rgba := NumGet(pixelsPtr + pixelOffset, "UInt")
                if !(rgba & 0xFF000000)
                    continue
                visiblePixels++
                bgra := (rgba & 0xFF00FF00)
                    | ((rgba & 0xFF) << 16)
                    | ((rgba >> 16) & 0xFF)
                NumPut("UInt", bgra, pixelsPtr + pixelOffset)
            }
            if !visiblePixels
                return 0
            ; resvg 输出预乘 RGBA；交换红蓝通道后即为 WIC 所需的预乘 BGRA。
            snapshot := {
                Width: outputWidth,
                Height: outputHeight,
                Pixels: pixels
            }
            this.StoreCachedSnapshot(cacheKey, snapshot)
            return snapshot
        } catch {
            return 0
        } finally {
            if renderTree && this.Functions.Has("resvg_tree_destroy")
                try DllCall(this.Functions["resvg_tree_destroy"],
                    "Ptr", renderTree)
            this.Rendering := false
            Critical(previousCritical ? previousCritical : "Off")
        }
    }

    IsValidSourceBuffer(svgData, expectedSize) {
        if Type(svgData) != "Buffer"
            return false
        actualSize := svgData.Size
        return actualSize > 0
            && actualSize <= SvgRenderLibrary.MaximumInputBytes
            && actualSize == expectedSize
    }

    EncodeUtf8(value) {
        requiredBytes := StrPut(String(value), "UTF-8")
        encoded := Buffer(requiredBytes, 0)
        StrPut(String(value), encoded, "UTF-8")
        return encoded
    }

    BuildRenderCacheKey(filePath, sourceSize, modifiedTime, dpi,
        renderSize) {
        rawKey := String(filePath)
        if this.CanonicalPathCache.Has(rawKey) {
            normalizedPath := this.CanonicalPathCache[rawKey]
        } else {
            try normalizedPath := GetCanonicalPath(rawKey)
            catch
                normalizedPath := StrLower(rawKey)
            if this.CanonicalPathCache.Count >= 256
                this.CanonicalPathCache.Clear()
            this.CanonicalPathCache[rawKey] := normalizedPath
        }
        return normalizedPath "|" sourceSize "|" modifiedTime "|"
            . Format("{:.3f}", dpi) "|" renderSize
    }

    GetCachedSnapshot(cacheKey) {
        if !this.RenderCache.Has(cacheKey)
            return 0
        entry := this.RenderCache[cacheKey]
        this.RenderCacheClock++
        entry.LastUsed := this.RenderCacheClock
        return entry.Snapshot
    }

    StoreCachedSnapshot(cacheKey, snapshot) {
        snapshotBytes := snapshot.Width * snapshot.Height * 4
        if snapshotBytes <= 0
            || snapshotBytes > SvgRenderLibrary.MaximumCacheBytes
            return false
        if this.RenderCache.Has(cacheKey) {
            previousEntry := this.RenderCache[cacheKey]
            this.RenderCacheBytes -= previousEntry.Bytes
        }
        this.RenderCacheClock++
        this.RenderCache[cacheKey] := {
            Snapshot: snapshot,
            Bytes: snapshotBytes,
            LastUsed: this.RenderCacheClock
        }
        this.RenderCacheBytes += snapshotBytes
        this.TrimRenderCache()
        return true
    }

    TrimRenderCache() {
        while this.RenderCache.Count > SvgRenderLibrary.MaximumCacheEntries
            || this.RenderCacheBytes > SvgRenderLibrary.MaximumCacheBytes {
            oldestKey := ""
            oldestUse := 0
            for cacheKey, entry in this.RenderCache {
                if oldestKey == "" || entry.LastUsed < oldestUse {
                    oldestKey := cacheKey
                    oldestUse := entry.LastUsed
                }
            }
            if oldestKey == ""
                break
            oldestEntry := this.RenderCache[oldestKey]
            this.RenderCacheBytes -= oldestEntry.Bytes
            this.RenderCache.Delete(oldestKey)
        }
    }

    Shutdown(*) {
        cleanup := CleanupCollector("SVG 渲染器")
        if this.Options && this.Functions.Has("resvg_options_destroy") {
            if cleanup.Run("释放渲染选项", () => DllCall(
                    this.Functions["resvg_options_destroy"],
                    "Ptr", this.Options))
                this.Options := 0
        } else
            this.Options := 0
        if this.ModuleHandle {
            if cleanup.Run("释放渲染模块", () =>
                    this.ReleaseModule())
                this.ModuleHandle := 0
        }
        if !this.ModuleHandle
            this.Functions := Map()
        this.Rendering := false
        this.FontsLoaded := false
        this.RenderCache.Clear()
        this.CanonicalPathCache.Clear()
        this.RenderCacheBytes := 0
        this.RenderCacheClock := 0
        cleanup.Complete()
        return true
    }

    ReleaseModule() {
        if !DllCall("kernel32\FreeLibrary", "Ptr", this.ModuleHandle, "Int")
            throw OSError(A_LastError, "无法释放 SVG 渲染模块。")
        return true
    }
}
