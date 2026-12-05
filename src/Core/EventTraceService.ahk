class EventTraceService {
    static DefaultCapacity := 1000
    static MaximumCapacity := 10000
    static MaximumTextLength := 4096
    static MaximumEntryTextCharacters := 16 * 1024
    static MaximumDepth := 12
    static MaximumDataItems := 512
    static DefaultDiagnosticLogMaxBytes := 262144
    static PersistentLifecycleEvents := Map(
        "system:startup", true,
        "system:shutdown", true,
        "system:power_suspend", true,
        "system:power_resume", true,
        "system:session_lock", true,
        "system:session_unlock", true,
        "system:watchdog_time_gap", true,
        "system:forced_restart_failed", true,
        "input:capture_timeout_stopped", true,
        "input:capture_stop_failed", true,
        "runtime:script_rule_failed", true)

    __New(capacity := EventTraceService.DefaultCapacity) {
        this.Capacity := this.NormalizeCapacity(capacity)
        this.Buffer := []
        this.StartIndex := 1
        this.Count := 0
        this.NextSequence := 1
        this.Subscribers := Map()
        this.NextSubscriptionId := 1
        this.DroppedCount := 0
        this.PublicationQueue := []
        this.PublicationQueueHead := 1
        this.Publishing := false
        this.DiagnosticLogPath := ""
        this.DiagnosticLogMaxBytes := EventTraceService
            .DefaultDiagnosticLogMaxBytes
        this.ProcessId := DllCall("kernel32\GetCurrentProcessId", "UInt")
    }

    ConfigureDiagnosticLog(filePath,
            maxBytes := EventTraceService.DefaultDiagnosticLogMaxBytes) {
        this.DiagnosticLogPath := Trim(String(filePath))
        this.DiagnosticLogMaxBytes := Max(4096, Integer(maxBytes))
        return this.DiagnosticLogPath != ""
    }

    Record(category, eventName, fields := "") {
        entry := this.NormalizeEntry(category, eventName, fields)
        shouldPublish := false
        previousCritical := A_IsCritical
        Critical("On")
        try {
            entry.Sequence := this.NextSequence++
            if this.Count < this.Capacity {
                this.Buffer.Push(entry)
                this.Count++
            } else {
                entry.EvictedSequence := this.Buffer[this.StartIndex].Sequence
                this.Buffer[this.StartIndex] := entry
                this.StartIndex := Mod(this.StartIndex, this.Capacity) + 1
                this.DroppedCount++
            }
            if this.Subscribers.Count || this.Publishing {
                this.PublicationQueue.Push(entry)
                if !this.Publishing {
                    this.Publishing := true
                    shouldPublish := true
                }
            }
        } finally Critical(previousCritical ? previousCritical : "Off")
        if shouldPublish
            this.DrainPublicationQueue()
        if this.DiagnosticLogPath != ""
            this.PersistDiagnosticEntryIfNeeded(entry)
        return this.CloneEntry(entry)
    }

    ShouldPersistDiagnosticEntry(entry) {
        outcome := StrLower(entry.Outcome)
        if outcome == "error" || outcome == "warning" || outcome == "forced"
            return true
        key := entry.Category ":" entry.Event
        if EventTraceService.PersistentLifecycleEvents.Has(key)
            return true
        if key == "system:runtime_activation_recovery"
                && Type(entry.Data) == "Map"
                && entry.Data.Get("reason", "") == "time_gap"
            return true
        return false
    }

    PersistDiagnosticEntryIfNeeded(entry) {
        if this.DiagnosticLogPath == ""
                || !this.ShouldPersistDiagnosticEntry(entry)
            return false
        try {
            SplitPath(this.DiagnosticLogPath, , &parentDir)
            if parentDir != "" && !DirExist(parentDir)
                DirCreate(parentDir)
            if FileExist(this.DiagnosticLogPath)
                    && FileGetSize(this.DiagnosticLogPath)
                        >= this.DiagnosticLogMaxBytes
                FileMove(this.DiagnosticLogPath,
                    this.DiagnosticLogPath ".prev", 1)
            record := Map(
                "pid", this.ProcessId,
                "seq", entry.Sequence,
                "ts", entry.Timestamp,
                "local", FormatTime(, "yyyy-MM-dd HH:mm:ss"),
                "cat", entry.Category,
                "event", entry.Event,
                "outcome", entry.Outcome
            )
            if entry.RuleId != ""
                record["rule"] := entry.RuleId
            if entry.Source != ""
                record["source"] := entry.Source
            if entry.Detail != ""
                record["detail"] := entry.Detail
            if Type(entry.Data) == "Map" && entry.Data.Count
                record["data"] := entry.Data
            line := JsonCodec.Stringify(record, false, true) "`r`n"
            fileObj := FileOpen(this.DiagnosticLogPath, "a", "UTF-8-RAW")
            if !IsObject(fileObj)
                return false
            try fileObj.Write(line)
            finally fileObj.Close()
            return true
        } catch {
            return false
        }
    }

    DrainPublicationQueue() {
        try {
            loop {
                previousCritical := A_IsCritical
                Critical("On")
                try {
                    if this.PublicationQueueHead
                            > this.PublicationQueue.Length {
                        this.PublicationQueue := []
                        this.PublicationQueueHead := 1
                        this.Publishing := false
                        return
                    }
                    entry := this.PublicationQueue[this.PublicationQueueHead]
                    this.PublicationQueue[this.PublicationQueueHead] := ""
                    this.PublicationQueueHead++
                } finally Critical(previousCritical
                    ? previousCritical : "Off")
                this.Publish(entry)
            }
        } catch as publicationError {
            previousCritical := A_IsCritical
            Critical("On")
            try {
                if this.PublicationQueueHead > this.PublicationQueue.Length {
                    this.PublicationQueue := []
                    this.PublicationQueueHead := 1
                }
                this.Publishing := false
            }
            finally Critical(previousCritical ? previousCritical : "Off")
            throw publicationError
        }
    }

    NormalizeEntry(category, eventName, fields) {
        textCharacters := 0
        category := this.NormalizeRequiredText(category, "事件类别",
            &textCharacters)
        eventName := this.NormalizeRequiredText(eventName, "事件名称",
            &textCharacters)
        normalizedFields := this.NormalizeFields(fields, &textCharacters)
        return {
            Sequence: 0,
            EvictedSequence: 0,
            Timestamp: FormatTime(A_NowUTC, "yyyy-MM-dd'T'HH:mm:ss")
                . "." Format("{:03}", A_MSec) "Z",
            Tick: A_TickCount,
            Category: category,
            Event: eventName,
            Source: normalizedFields.Source,
            RuleId: normalizedFields.RuleId,
            Outcome: normalizedFields.Outcome,
            Detail: normalizedFields.Detail,
            Data: normalizedFields.Data
        }
    }

    NormalizeFields(fields, &textCharacters) {
        result := {Source: "", RuleId: "", Outcome: "", Detail: "",
            Data: Map()}
        if fields == ""
            return result
        if !IsObject(fields)
            throw TypeError("事件字段必须是对象。")
        for propertyName in ["Source", "RuleId", "Outcome", "Detail"] {
            if fields.HasOwnProp(propertyName) {
                fieldText := this.LimitText(fields.%propertyName%)
                this.AddTextCharacters(fieldText, &textCharacters)
                result.%propertyName% := fieldText
            } else if Type(fields) == "Map" && fields.Has(propertyName) {
                fieldText := this.LimitText(fields[propertyName])
                this.AddTextCharacters(fieldText, &textCharacters)
                result.%propertyName% := fieldText
            }
        }
        if fields.HasOwnProp("Data")
            result.Data := this.CloneJsonValueWithBudget(fields.Data,
                &textCharacters)
        else if Type(fields) == "Map" && fields.Has("Data")
            result.Data := this.CloneJsonValueWithBudget(fields["Data"],
                &textCharacters)
        return result
    }

    Snapshot(category := "", minimumSequence := 0) {
        category := Trim(String(category))
        if Type(minimumSequence) != "Integer" || minimumSequence < 0
            throw ValueError("最小事件序号必须是非负整数。")
        pending := []
        previousCritical := A_IsCritical
        Critical("On")
        try {
            Loop this.Count {
                bufferIndex := Mod(this.StartIndex - 2 + A_Index,
                    this.Capacity) + 1
                entry := this.Buffer[bufferIndex]
                if entry.Sequence < minimumSequence
                    continue
                if category != "" && entry.Category != category
                    continue
                pending.Push(entry)
            }
        } finally Critical(previousCritical ? previousCritical : "Off")
        result := []
        for entry in pending
            result.Push(this.CloneEntry(entry))
        return result
    }

    Clear() {
        previousCritical := A_IsCritical
        Critical("On")
        try {
            clearedCount := this.Count
            this.Buffer := []
            this.StartIndex := 1
            this.Count := 0
            return clearedCount
        } finally Critical(previousCritical ? previousCritical : "Off")
    }

    SetCapacity(capacity) {
        capacity := this.NormalizeCapacity(capacity)
        previousCritical := A_IsCritical
        Critical("On")
        try {
            if capacity == this.Capacity
                return false
            entries := []
            Loop this.Count {
                bufferIndex := Mod(this.StartIndex - 2 + A_Index,
                    this.Capacity) + 1
                entries.Push(this.Buffer[bufferIndex])
            }
            removedCount := Max(0, entries.Length - capacity)
            if removedCount
                entries.RemoveAt(1, removedCount)
            this.Capacity := capacity
            this.Buffer := entries
            this.StartIndex := 1
            this.Count := entries.Length
            this.DroppedCount += removedCount
            return true
        } finally Critical(previousCritical ? previousCritical : "Off")
    }

    NormalizeCapacity(capacity) {
        if Type(capacity) != "Integer"
            throw TypeError("事件缓冲区容量必须是整数。")
        if capacity < 1 || capacity > EventTraceService.MaximumCapacity
            throw ValueError("事件缓冲区容量必须在 1 到 "
                EventTraceService.MaximumCapacity " 之间。")
        return capacity
    }

    Subscribe(callback) {
        if !IsObject(callback)
            throw TypeError("事件订阅回调无效。")
        previousCritical := A_IsCritical
        Critical("On")
        try {
            subscriptionId := this.NextSubscriptionId++
            this.Subscribers[subscriptionId] := callback
            return subscriptionId
        } finally Critical(previousCritical ? previousCritical : "Off")
    }

    Unsubscribe(subscriptionId) {
        previousCritical := A_IsCritical
        Critical("On")
        try {
            if !this.Subscribers.Has(subscriptionId)
                return false
            this.Subscribers.Delete(subscriptionId)
            return true
        } finally Critical(previousCritical ? previousCritical : "Off")
    }

    Publish(entry) {
        pending := []
        previousCritical := A_IsCritical
        Critical("On")
        try {
            for subscriptionId, callback in this.Subscribers
                pending.Push({Id: subscriptionId, Callback: callback})
        } finally Critical(previousCritical ? previousCritical : "Off")
        staleSubscriptions := []
        for pendingSubscription in pending {
            if !this.HasSubscription(pendingSubscription.Id)
                continue
            try pendingSubscription.Callback.Call(this.CloneEntry(entry))
            catch
                staleSubscriptions.Push(pendingSubscription.Id)
        }
        for subscriptionId in staleSubscriptions
            this.Unsubscribe(subscriptionId)
    }

    HasSubscription(subscriptionId) {
        previousCritical := A_IsCritical
        Critical("On")
        try return this.Subscribers.Has(subscriptionId)
        finally Critical(previousCritical ? previousCritical : "Off")
    }

    ExportJsonLines(filePath, category := "") {
        filePath := CrossProcessWriteLock.NormalizePath(filePath)
        directory := ""
        SplitPath(filePath, , &directory)
        if directory != "" && !DirExist(directory)
            DirCreate(directory)
        writeLease := CrossProcessWriteLock.Acquire(filePath)
        temporaryPath := filePath ".tmp-" A_TickCount "-"
            . Format("{:08X}", Random(0, 0xFFFFFFFF))
        output := ""
        try {
            output := FileOpen(temporaryPath, "w", "UTF-8-RAW")
            if !IsObject(output)
                throw Error("无法创建事件导出文件。")
            for entry in this.Snapshot(category)
                output.Write(JsonCodec.Stringify(this.EntryToMap(entry),
                    false, true) "`n")
            output.Close()
            output := ""
            FileMove(temporaryPath, filePath, 1)
        } catch as exportError {
            if IsObject(output)
                try output.Close()
            if FileExist(temporaryPath)
                try FileDelete(temporaryPath)
            throw exportError
        } finally writeLease.Release()
        return filePath
    }

    EntryToMap(entry) {
        return Map(
            "sequence", entry.Sequence,
            "timestamp", entry.Timestamp,
            "tick", entry.Tick,
            "category", entry.Category,
            "event", entry.Event,
            "source", entry.Source,
            "rule_id", entry.RuleId,
            "outcome", entry.Outcome,
            "detail", entry.Detail,
            "data", this.CloneJsonValue(entry.Data))
    }

    CloneEntry(entry) {
        return {
            Sequence: entry.Sequence,
            EvictedSequence: entry.HasOwnProp("EvictedSequence")
                ? entry.EvictedSequence : 0,
            Timestamp: entry.Timestamp,
            Tick: entry.Tick,
            Category: entry.Category,
            Event: entry.Event,
            Source: entry.Source,
            RuleId: entry.RuleId,
            Outcome: entry.Outcome,
            Detail: entry.Detail,
            Data: this.CloneJsonValue(entry.Data)
        }
    }

    NormalizeRequiredText(value, label, &textCharacters) {
        text := Trim(this.LimitText(value))
        if text == ""
            throw ValueError(label "不能为空。")
        this.AddTextCharacters(text, &textCharacters)
        return text
    }

    AddTextCharacters(text, &textCharacters) {
        textCharacters += StrLen(text)
        if textCharacters > EventTraceService.MaximumEntryTextCharacters
            throw ValueError("单个事件文本总量超过上限。")
    }

    LimitText(value) {
        if IsObject(value)
            throw TypeError("事件文本字段不能是对象。")
        text := String(value)
        if StrLen(text) > EventTraceService.MaximumTextLength
            text := SubStr(text, 1,
                EventTraceService.MaximumTextLength - 1) "…"
        return text
    }

    CloneJsonValue(value) {
        textCharacters := 0
        return this.CloneJsonValueWithBudget(value, &textCharacters)
    }

    CloneJsonValueWithBudget(value, &textCharacters) {
        itemCount := 0
        return this.CloneJsonValueNode(value, 0, &itemCount,
            &textCharacters)
    }

    CloneJsonValueNode(value, depth, &itemCount, &textCharacters) {
        if depth > EventTraceService.MaximumDepth
            throw ValueError("事件数据嵌套层级过深。")
        itemCount++
        if itemCount > EventTraceService.MaximumDataItems
            throw ValueError("事件数据元素数量超过上限。")
        valueType := Type(value)
        if valueType == "Map" {
            result := Map()
            for key, item in value {
                normalizedKey := this.LimitText(key)
                this.AddTextCharacters(normalizedKey, &textCharacters)
                result[normalizedKey] := this.CloneJsonValueNode(item,
                    depth + 1, &itemCount, &textCharacters)
            }
            return result
        }
        if valueType == "Array" {
            result := []
            for item in value
                result.Push(this.CloneJsonValueNode(item, depth + 1,
                    &itemCount, &textCharacters))
            return result
        }
        if value is JsonBoolean
            return JsonBoolean(value.Value)
        if value is JsonNull
            return JsonNull()
        if IsObject(value)
            throw TypeError("事件数据只能包含 JSON 兼容值。")
        if valueType == "String" {
            normalizedText := this.LimitText(value)
            this.AddTextCharacters(normalizedText, &textCharacters)
            return normalizedText
        }
        if valueType == "Float" && (value != value
                || Abs(value) > 1.7976931348623157e308)
            throw ValueError("事件数据不支持非有限数字。")
        if valueType != "Integer" && valueType != "Float"
            throw TypeError("事件数据只能包含 JSON 兼容值。")
        return value
    }
}
