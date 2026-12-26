' Live events client helpers for GET /api/v1/events (docs/architecture/live-events.md).
'
' Platform capability note (Roku BrightScript):
' Roku's roUrlTransfer buffers HTTP responses until the server closes the connection and
' exposes no streaming HTTPS line/byte reader suitable for long-lived text/event-stream
' sockets. roStreamSocket has no built-in TLS/system CA bundle verification for arbitrary
' operator HTTPS hosts. Per docs/architecture/live-events.md, this client therefore runs
' the documented 60-second TV fallback polling loop while signed in and foregrounded,
' refreshing the active screen in place via acceptHomeRailsRefresh(). The pure SSE parser, header
' builder, status classifier, and backoff helpers below match the shared client contract
' so a future batched/short-lived response or Roku runtime addition can plug straight in.

function LiveEventsPath(afterSeq = 0 as Integer) as String
    if afterSeq > 0
        return "/api/v1/events?after=" + afterSeq.ToStr().Trim()
    end if
    return "/api/v1/events"
end function

function LiveEventsPollIntervalSec() as Integer
    return 60
end function

function LiveEventsBackoffMs(attempt as Integer, randomVal as Double) as Integer
    minMs = 1000
    maxMs = 30000
    exp = attempt - 1
    if exp < 0 then exp = 0
    if exp > 20 then exp = 20
    base = minMs
    for i = 1 to exp
        base = base * 2
        if base >= maxMs
            base = maxMs
            exit for
        end if
    end for
    r = randomVal
    if r < 0.0 then r = 0.0
    if r > 1.0 then r = 1.0
    return Int(base * (0.75 + 0.25 * r))
end function

function LiveEventsIsEventStream(statusCode as Integer, contentType as String) as Boolean
    if statusCode <> 200 then return false
    if contentType = "" then return false
    semi = contentType.Instr(";")
    mime = contentType
    if semi >= 0 then mime = contentType.Left(semi)
    return LCase(mime.Trim()) = "text/event-stream"
end function

function LiveEventsIsTransientStatus(statusCode as Integer) as Boolean
    if statusCode = 401 or statusCode = 403 or statusCode = 408 or statusCode = 425 or statusCode = 429 then return true
    return statusCode >= 500
end function

function LiveEventsHeaders(lastEventId as String) as Object
    headers = {
        Accept: "text/event-stream"
        "Cache-Control": "no-cache"
    }
    if lastEventId <> "" and lastEventId <> "0"
        headers["Last-Event-ID"] = lastEventId
    end if
    return headers
end function

function LiveEventsMapArea(eventType as String, entity as String, id as String, changed as Object) as Object
    isBulk = false
    if changed <> invalid and type(changed) = "roArray"
        for each entry in changed
            if entry = "bulk" then isBulk = true
        end for
    end if
    isWildcard = (entity = "*" or id = "" or isBulk)
    key = id
    if isWildcard then key = ""

    if eventType = "watch" then return [{ area: "progress", key: key }]
    if eventType = "library" then return [{ area: "catalog", key: key }]
    if eventType = "calendar" then return [{ area: "calendar", key: key }]
    if eventType = "playlist" then return [{ area: "playlists", key: key }]
    if eventType = "watchlist" then return [{ area: "watchlist", key: key }]
    if eventType = "download" then return [{ area: "downloads", key: key }]
    if eventType = "household" then return [{ area: "household", key: key }]
    if eventType = "account"
        if entity = "server_group" then return [{ area: "serverGroup", key: "" }]
        return [
            { area: "account", key: "" }
            { area: "household", key: "" }
            { area: "catalog", key: "" }
        ]
    end if
    if eventType = "admin" then return [{ area: "admin", key: key }]
    return []
end function

function LiveEventsParseSse(rawText as String) as Object
    normalised = rawText.Replace(Chr(13) + Chr(10), Chr(10)).Replace(Chr(13), Chr(10))
    lines = normalised.Split(Chr(10))
    frames = []
    currentEvent = "message"
    currentId = ""
    dataLines = []

    for each line in lines
        if line = ""
            if dataLines.Count() > 0
                joined = ""
                for i = 0 to dataLines.Count() - 1
                    if i > 0 then joined = joined + Chr(10)
                    joined = joined + dataLines[i]
                end for
                frames.Push({ id: currentId, event: currentEvent, data: joined })
            end if
            currentEvent = "message"
            currentId = ""
            dataLines = []
        else if line.Left(1) <> ":"
            colonIdx = line.Instr(":")
            field = line
            value = ""
            if colonIdx >= 0
                field = line.Left(colonIdx)
                value = line.Mid(colonIdx + 1)
                if value.Left(1) = " " then value = value.Mid(1)
            end if
            if field = "event"
                currentEvent = value
            else if field = "id"
                if value.Instr(Chr(0)) < 0 then currentId = value
            else if field = "data"
                dataLines.Push(value)
            end if
        end if
    end for

    if dataLines.Count() > 0
        joined = ""
        for i = 0 to dataLines.Count() - 1
            if i > 0 then joined = joined + Chr(10)
            joined = joined + dataLines[i]
        end for
        frames.Push({ id: currentId, event: currentEvent, data: joined })
    end if
    return frames
end function

function LiveEventsNewState() as Object
    return {
        mode: "poll"
        intervalSec: LiveEventsPollIntervalSec()
        lastEventId: ""
        attempt: 0
        active: false
    }
end function
