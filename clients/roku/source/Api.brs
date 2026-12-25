function NormaliseServerUrl(value as String) as String
    result = value.Trim()
    while result.Len() > 0 and result.Right(1) = "/"
        result = result.Left(result.Len() - 1)
    end while
    if result.Left(7) <> "http://" and result.Left(8) <> "https://"
        return ""
    end if
    return result
end function

function PublicIpv4Octets(hostname as String) as Dynamic
    parts = hostname.Split(".")
    if parts.Count() <> 4 then return invalid
    octets = []
    for each part in parts
        if part = "" or part.Len() > 3 then return invalid
        for i = 0 to part.Len() - 1
            code = Asc(part.Mid(i, 1))
            if code < 48 or code > 57 then return invalid
        end for
        n = part.ToInt()
        if n < 0 or n > 255 then return invalid
        octets.Push(n)
    end for
    first = octets[0]
    second = octets[1]
    third = octets[2]
    if first = 0 or first = 10 or first = 127 then return invalid
    if first = 100 and second >= 64 and second <= 127 then return invalid
    if first = 169 and second = 254 then return invalid
    if first = 172 and second >= 16 and second <= 31 then return invalid
    if first = 192 and second = 0 and (third = 0 or third = 2) then return invalid
    if first = 192 and second = 88 and third = 99 then return invalid
    if first = 192 and second = 168 then return invalid
    if first = 198 and (second = 18 or second = 19) then return invalid
    if first = 198 and second = 51 and third = 100 then return invalid
    if first = 203 and second = 0 and third = 113 then return invalid
    if first >= 224 then return invalid
    return octets
end function

function EncodedRelayOctets(hostname as String) as Dynamic
    lower = LCase(hostname)
    suffix = ".relay.playarr.app"
    if lower.Left(3) <> "v4-" or lower.Right(suffix.Len()) <> suffix then return invalid
    middle = lower.Mid(3, lower.Len() - 3 - suffix.Len())
    parts = middle.Split("-")
    if parts.Count() <> 4 then return invalid
    return PublicIpv4Octets(parts[0] + "." + parts[1] + "." + parts[2] + "." + parts[3])
end function

function ParseUrlParts(value as String) as Dynamic
    input = value.Trim()
    candidate = input
    if candidate.Left(7) <> "http://" and candidate.Left(8) <> "https://"
        if candidate.Left(2) = "//"
            candidate = "http:" + candidate
        else
            candidate = "http://" + candidate
        end if
    end if
    schemeEnd = candidate.Instr("://")
    if schemeEnd < 0 then return invalid
    scheme = LCase(candidate.Left(schemeEnd))
    if scheme <> "http" and scheme <> "https" then return invalid
    afterScheme = candidate.Mid(schemeEnd + 3)
    cutIdx = afterScheme.Len()
    for each sep in ["/", "?", "#"]
        idx = afterScheme.Instr(sep)
        if idx >= 0 and idx < cutIdx then cutIdx = idx
    end for
    authority = afterScheme.Left(cutIdx)
    rest = afterScheme.Mid(cutIdx)
    if rest = "/" then rest = ""
    atIdx = authority.Instr("@")
    if atIdx >= 0 then authority = authority.Mid(atIdx + 1)
    if authority = "" then return invalid
    host = authority
    port = ""
    colonIdx = authority.Instr(":")
    if colonIdx >= 0 and authority.Left(1) <> "["
        host = authority.Left(colonIdx)
        port = authority.Mid(colonIdx + 1)
    end if
    return {
        scheme: scheme
        host: host
        port: port
        rest: rest
    }
end function

function PublicIpv4RelayUrl(value as String, rememberedPorts = invalid as Dynamic) as String
    parts = ParseUrlParts(value)
    if parts = invalid then return value
    octets = EncodedRelayOctets(parts.host)
    if octets = invalid then octets = PublicIpv4Octets(parts.host)
    if octets = invalid then return value
    relayHost = "v4-" + octets[0].ToStr().Trim() + "-" + octets[1].ToStr().Trim() + "-" + octets[2].ToStr().Trim() + "-" + octets[3].ToStr().Trim() + ".relay.playarr.app"
    portSuffix = ""
    if parts.port <> ""
        portSuffix = ":" + parts.port
    else if rememberedPorts <> invalid and type(rememberedPorts) = "roAssociativeArray"
        if rememberedPorts[LCase(relayHost)] = "8484" then portSuffix = ":8484"
    end if
    return "https://" + relayHost + portSuffix + parts.rest
end function

function IsPortlessRelayUrl(value as String) as Boolean
    parts = ParseUrlParts(value)
    if parts = invalid then return false
    if parts.scheme <> "https" or parts.port <> "" then return false
    return EncodedRelayOctets(parts.host) <> invalid
end function

function RelayHostname(value as String) as String
    parts = ParseUrlParts(value)
    if parts = invalid then return ""
    return LCase(parts.host)
end function

function RelayFallbackUrl(value as String) as String
    parts = ParseUrlParts(value)
    if parts = invalid then return value
    if not IsPortlessRelayUrl(value) then return value
    return "https://" + LCase(parts.host) + ":8484" + parts.rest
end function

' Splits comma- or newline-separated input into an ordered, de-duplicated
' list of normalised server addresses, most-preferred (first entered) kept
' first. Entries that fail NormaliseServerUrl (missing scheme, blank) are
' dropped rather than rejecting the whole list, so one bad address doesn't
' block the rest.
function NormaliseServerUrlList(value as String) as Object
    raw = value.Replace(Chr(13), Chr(10)).Replace(",", Chr(10))
    result = []
    for each line in raw.Split(Chr(10))
        candidate = NormaliseServerUrl(line)
        if candidate <> ""
            isDuplicate = false
            for each existing in result
                if existing = candidate then isDuplicate = true
            end for
            if not isDuplicate then result.Push(candidate)
        end if
    end for
    return result
end function

function AbsoluteUrl(baseUrl as String, value as String) as String
    if value.Left(7) = "http://" or value.Left(8) = "https://" then return value
    if value.Left(1) <> "/" then value = "/" + value
    return baseUrl + value
end function

' Percent-encodes a string for use in a URL query component. Deliberately
' avoids roUrlTransfer.Escape(): roUrlTransfer is a MAIN|TASK-only component
' and MainScene.brs (and therefore this function, when called from the
' pairing poll on the render thread) runs on the Scene render thread, where
' CreateObject("roUrlTransfer") fails at runtime.
function UrlEncode(value as String) as String
    unreserved = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"
    result = ""
    for i = 0 to value.Len() - 1
        ch = value.Mid(i, 1)
        if unreserved.Instr(ch) >= 0
            result = result + ch
        else
            code = Asc(ch)
            hex = StrToHex(code)
            result = result + "%" + hex
        end if
    end for
    return result
end function

' Formats a byte value (0-255) as a two-digit uppercase hex string.
function StrToHex(value as Integer) as String
    digits = "0123456789ABCDEF"
    high = digits.Mid(Int(value / 16), 1)
    low = digits.Mid(value Mod 16, 1)
    return high + low
end function

function JsonString(value as Dynamic) as String
    if value = invalid then return ""
    if type(value) = "roString" or type(value) = "String" then return value
    return value.ToStr()
end function
