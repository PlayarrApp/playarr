' Pure helpers for phone-remote capability advertisement and honest event
' acknowledgements (docs/architecture/remote-control.md). Unsupported roles
' stay omitted so controllers never offer them.

function RemoteCapabilities(canNavigate as Boolean, canText as Boolean, canPlayback as Boolean, canInput as Boolean, canHandoff as Boolean) as Object
    caps = []
    if canNavigate then caps.Push("navigate")
    if canText then caps.Push("text")
    if canPlayback then caps.Push("playback")
    if canInput then caps.Push("input")
    if canHandoff then caps.Push("handoff")
    return caps
end function

function RemoteSupportsCapability(capabilities as Object, role as String) as Boolean
    if capabilities = invalid then return false
    for each item in capabilities
        if LCase(item) = LCase(role) then return true
    end for
    return false
end function

function BuildRegisterRemoteTargetBody(name as String, platform as String, capabilities as Object, fingerprint = "" as String) as Object
    body = {
        name: name
        platform: platform
        capabilities: capabilities
    }
    if fingerprint <> ""
        body.fingerprint = fingerprint
    end if
    return body
end function

function BuildRemoteAckBody(status as String, detail = "" as String) as Object
    body = {
        status: status
    }
    if status <> "ok" and detail <> ""
        body.detail = detail
    end if
    return body
end function

function BuildHandoffUnsupportedAck() as Object
    return BuildRemoteAckBody("unsupported", "handoff not supported")
end function
